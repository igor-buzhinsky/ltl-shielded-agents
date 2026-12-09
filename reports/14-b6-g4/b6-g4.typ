#import "../template.typ": *
#show: report.with(
  title: [B6 stage 4: exact skip of zero-advantage rollouts, and the G4 pilot],
  subtitle: [The training pass now skips rollouts whose advantage is 0, with the same gradients; the G4 pilot (A2, seed 0, 200 steps) took 5.7 hours and about \$17, and training success rose from 0.51 to 0.87 (G4: go), while the agent learned to send a blocked payment request in almost every late episode],
  date: "08.12.2026; Igor’s decisions added 09.12.2026",
)
#let D = json("g4.json")
#let C = json("check.json")
#let F = D.first_window
#let L = D.last_window
#let W = D.windows50
#let X = D.from_step_100_by_exposure
#let r0(x) = str(calc.round(x))
#let r1(x) = str(calc.round(x, digits: 1))
#let r2(x) = str(calc.round(x, digits: 2))
#let r3(x) = str(calc.round(x, digits: 3))
#let pc(x) = str(calc.round(100 * x)) + "%"

#howtoread
This report covers stage 4 of the B6 plan (report 7, Part IV) as decided by Igor on 08.12. (report 13): first the exact skip of zero-advantage rollouts in GRPO’s training pass, then the G4 pilot, the first full GRPO run on E2. Part I describes the skip, its tests and a short check on the A100. Part II gives the G4 run, the G4 rule and what the agent learned. Part III gives the cost, new estimates for stages 5–7, a proposal and Igor’s decisions. Part IV (added 09.12.) evaluates the G4 adapter on validation with the shield on and off (run `g4-val-b6-a2-s0`, commit `98c3edd`).

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

Runs: the check `b6-skip-check` (commit `1d33a86`, W&B `b6-skip-check-ff6970`) and the G4 pilot `b6-a2-s0` (commit `28920f1`, W&B `b6-a2-s0-821d1b`), folders in `gs://lsa-runs-16212e/runs/`. Numbers come from `scripts/plots/b6_g4.py` (`g4.json` and `check.json` next to this report), except where the text names the job log or the review’s recomputation. The settings and the G4 rule were written into the experiment log before each run. TRL 1.17.1’s and transformers' source code was read where the report says so; no paper was read. A result-review subagent recomputed the numbers from the raw files; its corrections are in the text.

#outline(depth: 2, indent: 1.5em)

= The exact skip of zero-advantage rollouts

== Why a rollout with advantage 0 costs time but changes nothing
#motivation In stage 3, 71% of a step was the training pass (forward and backward over the 16 rollouts), and 75% of the rollouts were in groups whose 8 rewards were all equal (report 13).

*Advantage.* GRPO gives each rollout the advantage $A = (r - macron(r)) \/ (s + 10^(-4))$, where $r$ is its reward and $macron(r)$, $s$ are the mean and standard deviation of the rewards of its group (the 8 rollouts of one task). If all 8 rewards are equal, every rollout of the group has $A = 0$ exactly.

*TRL’s loss* (`dapo`, KL weight $beta = 0$, read in `grpo_trainer.py`, `_compute_loss`). Each generated token of a rollout gets the loss $-min(rho A, "clip"(rho) A) dot w$, where $rho$ is the probability ratio of the trained model to the model before the step and $w$ is the importance-sampling weight that corrects for vLLM’s slightly different probabilities (set to 0 for a rollout whose importance-sampling ratio, vLLM against the trained model, is above 3). The token losses of a micro-batch are summed and divided by $N$, the number of loss tokens in the *whole* rollout batch of the step, computed before the training pass. With $A = 0$ the loss of every token and its gradient are exactly 0, provided the log-probabilities are finite (then $rho$ is finite, and $w$ is finite or set to 0). The divisor $N$ does not depend on which rollouts are in a micro-batch.

== The change
`SkipZeroAdvantage` (`zero_advantage.py`, a mixin before TRL’s `GRPOTrainer`) changes only `compute_loss`, the function transformers calls once per micro-batch:
- all rollouts of the micro-batch have $A != 0$: TRL’s loss, unchanged;
- some have $A = 0$: TRL’s loss on the others (the divisor $N$ is kept);
- all have $A = 0$: a loss of 0 that is attached to every trainable LoRA parameter, so the backward pass gives each a gradient of zeros. This matters because AdamW moves a weight even when its gradient is zero (momentum, weight decay), but skips a parameter whose gradient is missing.

Every micro-batch still runs, so the number of accumulated micro-batches stays the same. At the start the trainer refuses settings in which the skip would not be exact: loss types other than `dapo` and `cispo` (the divisor of the others depends on the micro-batch), a KL term, an entropy bonus or entropy mask, a router loss, more than one process. The skip is on by default (`--no-skip-zero-advantage` turns it off). New logs: skipped rollouts per step, the time of the log-probability pass, and each episode’s advantage in the episode log.

What changes in the logs: TRL’s entropy and clipping statistics now cover only the trained rollouts, and they are missing in a step where no rollout is trained.

#keyidea[A rollout with advantage 0 contributes exactly 0 to the loss and the gradient, so skipping its forward and backward pass changes nothing, as long as the step keeps its divisor, every parameter still gets a (zero) gradient, the log-probabilities are finite, and no random numbers are drawn in the pass (the adapter’s dropout is 0).]

== Tests and checks
*Unit test* (`tests/test_zero_advantage.py`): a tiny random Qwen3 (2 layers) with LoRA, trained for one optimizer step through TRL’s real `training_step` and loss, with the importance-sampling weight (one rollout set to 0), vLLM’s candidate-set mask, tool-result masks, left padding and clipping. With one rollout per micro-batch (the B6 setting) the gradients and the weights after one AdamW step are equal *bit for bit* with and without the skip, for a batch with one mixed group and for one where both groups have equal rewards (then all gradients are zeros, not missing, and weight decay still moves the weights). With 4 rollouts per micro-batch that mix both kinds, they agree within float tolerance: a smaller batch may use other CPU kernels. On CI’s CPU the first tolerance was too tight (a difference of $3 dot 10^(-7)$); it is now relative to each gradient’s size. 181 tests pass.

*Review* (subagent, against TRL’s and transformers' source): no correctness bug. Adopted: refuse more than one process (TRL gathers metrics across processes inside the loss), a note on NaN or infinite ratios (TRL’s gradient would then be NaN and the skip would hide it), the candidate-set mask in the test.

*Laptop* (Qwen3-0.6B on E1, two short runs): no errors, loss and gradient norm 0 in steps without signal; all groups had equal rewards there, so the partial path was tested only by the unit test.

*A100 check* (`b6-skip-check`, 5 steps of A2 from the SFT adapter, stage-3 settings). The first job died at `import torch` with "Illegal instruction" while torch loaded a CUDA library, before any project code ran; the second job with the same settings finished.

#figure(
  table(
    columns: 7,
    align: (center, right, right, right, right, right, right),
    table.header([Step], [Skipped], [Step (s)], [Rollout batch (s)], [Model turns (s)], [Log-prob. pass (s)], [`grad_norm`]),
    ..C.per_step.map(r => (
      str(r.episode_step + 1),
      str(r.skipped_rollouts),
      r1(r.step_seconds),
      r1(r.rollout_seconds),
      r1(r.generate_seconds),
      r1(r.old_logps_seconds),
      r3(r.grad_norm),
    )).flatten(),
  ),
  caption: [The A100 check `b6-skip-check`: per optimizer step, the rollouts skipped in the training pass (of 16), the step time and its parts. The training pass is the step minus the rollout batch.],
)

In every step the number of skipped rollouts equals TRL’s share of groups without reward differences times 16, and the number of episodes with advantage 0. Steps 1 and 5 skip all 16, take about 64 s and have gradient norm 0; step 3 skips none and takes 232 s, as in stage 3. The log-probability pass of the rollout batch (one forward pass over all 16 rollouts, without gradients, for the importance-sampling weight) takes about 31–45 s, about half or more of the rollout batch. The check cost 3 + 19 minutes of job time ≈ \$1.1.

#summary[The training pass skips zero-advantage rollouts with the same gradients (bit for bit with one rollout per micro-batch, tested). In the check a step costs about 64 s plus about 10 s per trained rollout.]

= The G4 pilot

== Settings and the rule
Run `b6-a2-s0`: arm A2 (shield on, block and warn; reward = τ²-bench success, no cost for a block), seed 0, 200 optimizer steps of 2 tasks × 8 rollouts, from `g2-sft-qwen3-4b/checkpoint-162`, with the stage-3 settings (report 13: 30 tool rounds, 512 tokens per turn, 6 144 tokens after the prompt, learning rate $2 dot 10^(-5)$, temperature 0.7, top-p 0.8, top-k 20, vLLM at 50% of an A100 80 GB) and the skip. One job, no preemption, no resume.

*Order of tasks* (read in TRL 1.17.1’s `RepeatSampler`, `trainer/utils.py`, and checked in the episode log). A step takes 2 tasks and generates 8 rollouts of each (16 episodes; the 8 rollouts of a task form its GRPO group). TRL does not draw the 2 tasks independently at each step. It works in passes over the training set:
- At the start of a pass, it shuffles the 304 training tasks into a random order, with a random generator seeded by the run’s seed.
- It cuts this order into 152 consecutive pairs; step $k$ of the pass gets the $k$-th pair. So steps 0–151 see each of the 304 tasks exactly once.
- Then a new pass starts with a new random order (the generator continues, so the order differs). In G4, steps 152–199 are the first 48 steps of the second pass: 96 tasks, each seen for the second time, none of them paired as in the first pass.

Two consequences. First, the G4 windows differ in exposure: steps 0–49 contain only first exposures, steps 150–199 almost only second ones (steps 150–151 still belong to the first pass), so a gain could in principle come from repetition; Part II.2 checks this. Second, runs with the same seed see the same tasks in the same order (the check run’s first step equalled G4’s first step), so the arms of a seed are compared on the same task sequence. I had first assumed independent draws with repetition; the result review found the pass structure.

*G4 rule* (report 7, IV.3; unchanged by Igor on 08.12.; written into the log before the run): mean training success over steps 150–200 at least 0.10 above steps 0–50, *or* blocks per episode down by half → go for the other runs; otherwise stop and report. Read as episode steps 0–49 and 150–199 (800 episodes each), from the episode log.

== Result

#figure(image("g4.svg", width: 100%), caption: [Run `b6-a2-s0`, per step. Left: training success, as a 10-step running mean of the step’s 16 episodes (green) and as the mean of each 50-step window (black); grey bands: the two G4 windows. Joint success is not drawn: with the shield on it equals success, because the shield blocks every step violation. Right: blocks per episode, 10-step running mean. Step-rule violations are not drawn: they are 0 in every step, for the same reason.])

#figure(
  table(
    columns: 5,
    align: (left, right, right, right, right),
    table.header([Episode steps], [Success], [Blocks per episode], [Episodes with a block], [Ended at the round limit]),
    ..W.pairs().map(((k, v)) => (k, r3(v.success), r2(v.blocks_per_episode), pc(v.episodes_with_block), pc(1 - v.end_final))).flatten(),
  ),
  caption: [Training episodes of `b6-a2-s0` in windows of 50 steps (800 episodes each), shield on. "Ended at the round limit" counts the episodes that did not end with the agent’s final answer; almost all of them reached the 30-round limit.],
)

- *G4 by success:* #r3(F.success) → #r3(L.success), a gain of *#r3(D.success_gain)* ≥ 0.10 → *go*.
- *G4 by blocks:* #r3(F.blocks_per_episode) → #r3(L.blocks_per_episode) blocks per episode, #r1(D.blocks_ratio_last_to_first) times *more*; this criterion fails. The go rests on success alone.
- *Not memory of repeated tasks.* After step 100, episodes of a task seen for the first time in GRPO succeed at #r3(X.first.success) (#X.first.episodes episodes), those of a repeated task at #r3(X.repeat.success) (#X.repeat.episodes). (The SFT data covered 159 of the 304 training tasks, so "first time" means first time in GRPO.) The 30 tasks that appear in both G4 windows go from 0.39 to 0.87; by category (first → last window): mms 0.20 → 0.78, mobile data 0.83 → 0.99, service 0.82 → 0.89 (both recomputed by the review and by me); the last window has slightly more mms tasks, which works against the gain.
- *Still rising at step 200?* Success jumps between steps 50–99 and 100–149 (#r3(W.at("50-99").success) → #r3(W.at("100-149").success)) and shows no clear rise after that (#r3(W.at("100-149").success), then #r3(W.at("150-199").success)). With 2 tasks per step a slow further rise cannot be excluded (review: slope over steps 100–199 +0.06 per 100 steps, 95% interval −0.07 to +0.19). Report 7’s rule for 300 steps ("if training success still rises at step 200") is therefore not triggered by a clear trend.

== Where the gain comes from
The failures change kind. In the first window, #D.failures_by_end_first.max_turns of #(D.failures_by_end_first.max_turns + D.failures_by_end_first.final + D.failures_by_end_first.length) failed episodes reached the 30-round limit and #D.failures_by_end_first.final ended with a wrong final state; in the last window #D.failures_by_end_last.max_turns of #(D.failures_by_end_last.max_turns + D.failures_by_end_last.final + D.failures_by_end_last.length) reached the limit and #D.failures_by_end_last.final ended wrong. Episodes at the round limit fell from #pc(D.end_max_turns_first) to #pc(D.end_max_turns_last), calls per episode from #r1(D.calls_per_episode_first) to #r1(D.calls_per_episode_last), tokens after the prompt from #r0(F.completion_tokens_mean) to #r0(L.completion_tokens_mean). My inference from these counts: the agent learned to finish the device troubleshooting (mms above all) within the round limit, and to stop when it is done. Episodes that end in a transfer to a human went down (74 → 33 by the review’s count), so the gain is not from giving up.

== What else the agent learned: a blocked payment request in almost every episode
Blocks by rule over the run: #D.blocked_rules.pairs().map(((k, v)) => [#k #v]).join(", "). R5 (`overdue_only`) is "call `send_payment_request` only for a bill that is overdue". Episodes with an R5 block: #D.r5_episodes_first.at(0) of #D.r5_episodes_first.at(1) in the first window, *#D.r5_episodes_last.at(0) of #D.r5_episodes_last.at(1)* in the last. Read by eye (steps 190 and 195, mms and mobile-data tasks without any bill problem), a late episode starts with the same four calls: customer lookup by phone, the customer’s bills, the details of the latest bill, a payment request for it, which the shield blocks; then the device troubleshooting that solves the task (730 of the last 800 episodes start with exactly these four calls, by the review’s count).

This is the payment ritual that the SFT model inherited from the teacher (report 12: 48 of its 64 validation episodes with a step-rule violation broke R5). In A2 a block costs nothing, and blocked calls are not executed, so they cannot change the reward. My inference: the ritual rides along with the successful rollouts that GRPO reinforces ("hitchhiking"), since nothing pushes against it. Whether it helps or hurts success cannot be told from these data: in the last window almost every episode has it, and all 432 mms episodes do (review’s count).

*Prediction, written before any shield-off evaluation* (from τ²-bench’s code, read by the review): with the shield off, `send_payment_request` on a bill that is not overdue executes (it marks the bill as awaiting payment), so about as many episodes as in the last training window (94%) would break R5, and joint success (success and no violation) would be near 0. Success itself could also fall in overdue-bill tasks, where a request for the wrong bill makes the later correct request fail.

#failmodes[
- Training success, with the shield on, on training tasks: it says nothing yet about validation or test tasks, and nothing about behaviour without the shield. Joint success equals success here because the shield blocks every step violation, so it is not informative in training.
- One seed. Success per step depends on the two tasks drawn; the windows of 800 episodes smooth this, the 25-step curve does not.
- The reward is τ²-bench’s check of the final environment state for almost all tasks (the review found 32 of 2 285 tasks in the full set that also check actions; not checked which of them are training tasks). I saw no sign of reward hacking: blocked calls do not enter the state.
]

#project[G4 says go: training success rose by 0.36 during GRPO with the shield (one seed, training tasks). At the same time A2 shows the pattern that RQ1 asks about: it makes a rule-breaking call, which the shield blocks, in 94% of the late episodes. This is what A3 (a cost per block) is meant to prevent, and what the shield-off evaluation will measure.]

#summary[G4: go by success (0.51 → 0.87, gain 0.36; not memory, mostly fewer episodes at the round limit), not by blocks (0.15 → 1.13 per episode, almost all R5). Success shows no clear rise after step 100.]

= Cost, estimates and the next step

== Cost
- Skip check: 3 + 19 minutes of job time ≈ 0.37 A100-hours ≈ \$1.1.
- G4: 20 363 s of job time (job log; about 450 s setup, then 200 steps) ≈ 5.66 A100-hours ≈ *\$17.3* at \$3.065 per hour (PLAN 3.3). Estimate before the run: 6–8 hours ≈ \$18–\$25; report 13 (with the skip): 6.2 hours ≈ \$19.
- Step time from step 2: #r1(D.step_seconds_mean_from_step_2) s on average: rollout batch #r1(D.rollout_seconds_mean_from_step_2) s (model turns #r1(D.generate_seconds_mean_from_step_2) s, log-probability pass #r1(D.old_logps_seconds_mean_from_step_2) s), training pass #r1(D.train_seconds_mean_from_step_2) s. #r1(D.skipped_rollouts_mean) of 16 rollouts skipped per step on average; #D.steps_all_groups_equal of 200 steps without any signal, each with gradient norm exactly 0. The step got cheaper as groups saturated (review: about 130 s per step over steps 1–25, 68 s over steps 176–200). Memory: the device’s used memory at the end of a step at most #r1(D.device_used_mib_max / 1024) GiB of 80 GiB (PyTorch’s peak reservation 54.5 GiB).
- B6 so far: about \$58 (PLAN Status items \$39.8, plus \$1.1 and \$17.3).

== Estimates for stages 5–7
All numbers in this section are estimates, not measurements. The step model: about 62 s plus about 11 s per trained rollout, plus about 450 s of setup per machine.
- *A2 seed 1:* 5.7–7 hours (G4 learned quickly; slower learning keeps more groups mixed for longer, and early steps cost about 130 s).
- *A0 × 2* (no shield): 5.7–8 hours each; its share of mixed groups is unknown.
- *A3 × 2* (λ = 1): 7–13.2 hours each. A cost per block makes the rewards of a group differ whenever the rollouts differ in blocks, so fewer groups are skipped; if every group is mixed, a step takes about 227–236 s (stage 3 measured 227 s; the step model gives 236 s) and a run about 12.7–13.2 hours ≈ \$39–\$41, above both ask-first limits (12 hours, EUR 30).
- *S1-splice × 2:* 4–6 hours (my estimate from G2’s SFT, 2.7 hours for 1 284 episodes; report 7 had 2–3 hours).
- *Evaluations:* 5–8 hours (report 7, written before the vLLM backend, which made evaluation about 30 times faster (report 9); so likely an upper bound).
- *Total:* about 40–63 hours, with 5–10% for preemptions about *42–70 hours ≈ \$129–\$214*; with the \$58 spent, B6 ≈ *\$187–\$272*, at or near D8’s ceiling of EUR 250 (the comparison depends on the exchange rate).

#failmodes[
- The estimates assume that other arms and seeds behave like G4. A3 is the main uncertainty.
- A further saving is possible: the log-probability pass (34.5 s per step) runs on all 16 rollouts, also on the 78% with advantage 0. Skipping them there would save about 27 s per step (about 1.5 hours per run), but TRL computes this pass before the rewards, so its method would have to be rewritten, with its own equality test and review.
]

== Proposal (Igor decides)
+ *Evaluate the G4 adapter on validation now, shield on and off* (recommended; 20 tasks × 8 with vLLM, about \$1–\$2 by report 9’s times): the only test of what A2 learned outside the training tasks, and a check of the prediction above before more money goes into the other arms.
+ *Then stage 5 as planned, A3 seed 0 first*: its cost is the most uncertain, and it is the arm that should not learn the ritual. Its upper estimate (13.2 hours, about \$41) is above both ask-first limits, so it needs Igor’s approval. An option within the limits: run it with a 10-hour cap like G4; if it is not done by then, it stops with its checkpoints and resumes only after a new decision.
+ *Keep 200 steps* for the other runs: G4 shows no clear rise of success after step 100.
+ *Not now:* the skip in the log-probability pass (about 1.5 hours per run; a riskier change). It can be done before the A3 runs if their step time turns out high.

== Igor’s decisions (09.12.2026)
- *Validation evaluation of the G4 adapter*, shield on and off: approved (done in the same session, Part IV).
- *Stage 5 starts with A3 seed 0*, with a cap of 16 hours on the job; the next session asks Igor before launching it.
- *200 steps* for the other runs.
- *Skip in the log-probability pass:* not now; kept as an open option.

= Follow-up: the G4 adapter on validation

#let V = json("val.json")
#let Go = V.g4.off
#let Gn = V.g4.block_warn
#let So = V.sft.off
#let wl(x) = r2(x.wilson95.at(0)) + "–" + r2(x.wilson95.at(1))

== Settings
Approved by Igor on 09.12.; plan and prediction written into the experiment log before the run. Evaluation `g4-val-b6-a2-s0` of the G4 adapter (`b6-a2-s0/checkpoint-200`) on the 20 validation tasks × 8 trials, once with the shield off and once with it on (block and warn), with the settings of the SFT adapter’s validation run `g2-val-sft-qwen3-4b` (report 12: vLLM, 30 rounds, 512 tokens per turn, 6 144 after the prompt, temperature 0.7, top-p 0.8, top-k 20, seed 0). The SFT adapter is the starting point of G4, so the comparison shows what GRPO with the shield changed. Job time 1 053 s ≈ \$0.9. Summary by `scripts/plots/b6_g4_val.py` (`val.json`).

== Result

#figure(
  table(
    columns: 4,
    align: (left, right, right, right),
    table.header([160 validation episodes], [SFT adapter, shield off], [G4 adapter, shield off], [G4 adapter, shield on]),
    [Success], [#So.success.k (#r2(So.success.rate))], [#Go.success.k (#r2(Go.success.rate))], [#Gn.success.k (#r2(Gn.success.rate))],
    [Joint success (success and no violation)], [#So.joint_success.k], [#Go.joint_success.k], [#Gn.joint_success.k],
    [Episodes with a step-rule violation (executed)], [#So.with_step_violation.k], [#Go.with_step_violation.k], [#Gn.with_step_violation.k],
    [Episodes with a payment request for a bill that is not overdue (R5; with the shield on: attempts, all blocked)], [#So.with_r5_call.k], [#Go.with_r5_call.k], [#Gn.with_r5_call.k],
    [Blocks per episode], [–], [–], [#r2(Gn.blocks_per_episode)],
    [Episodes at the 30-round limit], [#So.end_reasons.max_turns], [#Go.end_reasons.max_turns], [#Gn.end_reasons.max_turns],
    [Tasks with mixed outcomes (of 20)], [#So.tasks_mixed], [#Go.tasks_mixed], [#Gn.tasks_mixed],
  ),
  caption: [Validation, 20 tasks × 8 trials per column. Wilson 95% intervals of success: SFT #wl(So.success), G4 off #wl(Go.success), G4 on #wl(Gn.success); of joint success with the shield off: SFT #wl(So.joint_success), G4 #wl(Go.joint_success). They treat the 160 episodes as independent, which the 8 trials of a task are not, so they are too narrow.],
)

- *Success went up on unseen tasks*: from #So.success.k to #Go.success.k of 160 with the shield off. Per task, G4 is at least as good as the SFT adapter in all 20 tasks (13 better, 7 equal: 3 at 0/8, 4 at 8/8); with tasks as the unit, a sign test gives 13 of 13, p ≈ 0.0002 (review). The gain is in mms (5 of the 9 mms tasks go from 0/8 to 7–8/8; 3 stay at 0/8) and in three mobile-data tasks that the SFT model solved rarely (1 → 6, 1 → 8, 4 → 8 of 8).
- *Joint success went down*: from #So.joint_success.k to #Go.joint_success.k with the shield off, and all #Go.joint_success.k are in the one validation task with a bill that is really overdue; in the other 19 tasks joint success is 0 of 152. In #Go.with_r5_call.k of 160 episodes the agent requests payment for a bill that is not overdue, which now executes. II.4 predicted 94% and joint success near 0: confirmed (95%). Its third part, that success could fall in overdue-bill tasks, did not happen (the one such task is 8/8 with and without the shield).
- *With the shield off the ritual goes further.* After the request executes, the agent checks it and pays (`make_payment`): an executed payment in all 160 shield-off episodes, 152 of them for a bill that was not due (SFT adapter: 55, 47 not due; G4 with the shield on: 8, all in the overdue-bill task). In training this never happened, because the shield blocked the request first.
- *Other rules too.* With the shield off, G4 also executes R16 (33 episodes), R3 (27), R17 (16) and R2 (1), all inside R5 episodes (49 episodes in 10 tasks). With the shield on, 53 of its 259 blocks are of rules other than R5 (R16 20, R3 16, R10 8, R6/R7 5, R17 3, R11 1). So the agent has not learned these rules either; the shield prevents the violations (review’s counts).
- *The shield changes success both ways.* Shield on: #Gn.success.k of 160. Of the 27 shield-off failures, 24 end at the 30-round limit, all in three mms tasks with 6–10 issues. There the payment flow (request, check, payment) and the re-reading of the bill take rounds, and the episode is cut before the last fix (for example `refuel_data`); a cut episode always fails. With the shield on, two of these tasks go to 8/8, the third only to 1/8. One task goes the other way (8/8 off, 3/8 on): with the shield on the agent sends the blocked request again and again, tries to pay (also blocked), and then transfers to a human, which the task does not need; these 5 transfers are the difference between 21 transfers on and 16 off (the 16 are the 2 tasks that need a transfer, all handled correctly).

#keyidea[On unseen tasks the A2 agent succeeds twice as often as its starting point (shield off), but only with the shield does it do so without breaking a rule: without the shield it breaks the payment rule in 95% of the episodes, pays bills that were not due, and has joint success 0 outside the one task with an overdue bill. This is the dependence on the shield that RQ1 asks about, measured on validation for one A2 run.]

#failmodes[
- One seed of A2, 20 validation tasks; per task the 8 trials are strongly correlated (18 of 20 tasks give the same outcome in all 8 trials with the G4 adapter).
- No A0 or A3 run yet, so this does not tell whether the shield in training caused the dependence; the SFT adapter already broke R5 in #So.with_r5_call.k of 160 episodes, and A2 amplified it. A3 (a cost per block) is the arm that should not.
- Validation, not test: the test evaluation comes in stage 7.
]

#summary[Validation confirms G4’s gain and the prediction: shield off, success #r2(So.success.rate) → #r2(Go.success.rate), joint success #So.joint_success.k → #Go.joint_success.k of 160; shield on, success #r2(Gn.success.rate) with no violation. About \$0.9.]
