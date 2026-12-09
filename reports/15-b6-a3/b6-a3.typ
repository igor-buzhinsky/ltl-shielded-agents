#import "../template.typ": *
#show: report.with(
  title: [B6 stage 5: A3 seed 0 (shield on, cost 1 per block)],
  subtitle: [With a cost per blocked call, GRPO did not learn the payment ritual that A2 learned. On validation without the shield the A3 adapter reaches joint success 124 of 160 (A2: 8, SFT adapter: 29) with success not clearly different from A2’s (127 vs 133), but lower training success. The run took 6.3 hours, about \$19],
  date: "09.12.2026; Igor’s decisions added the same day",
)
#let T = json("train.json")
#let V = json("val.json")
#let A2 = T.A2
#let A3 = T.A3
// Fixed number of decimals (calc.round drops trailing zeros).
#let fx(x, d) = {
  let s = str(calc.round(x, digits: d))
  if not s.contains(".") { s += "." }
  let k = s.len() - s.position(".") - 1
  s + "0" * (d - k)
}
#let r1(x) = fx(x, 1)
#let r2(x) = fx(x, 2)
#let r3(x) = fx(x, 3)
#let pc(x) = fx(100 * x, 1) + "%"
#let pc2(x) = fx(100 * x, 2) + "%"

#howtoread
This report covers the first run of stage 5 of the B6 plan (report 7, Part IV), as Igor decided on 09.12. (report 14): arm A3, seed 0, from the SFT adapter, 200 steps, with a 16-hour job cap. The key question is whether A3 avoids the payment ritual that A2 learned (report 14: a blocked payment request in 94% of late training episodes), and what that costs in success. Part I gives the settings, the checks before the run and the training run next to A2. Part II evaluates the final adapter on validation with the shield on and off, next to the SFT adapter and the A2 adapter. Part III gives the cost, new estimates for the rest of B6 and a proposal for the order of the next runs.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

Runs: `b6-a3-s0` (commit `a7424b4`, W&B `b6-a3-s0-f3d235`) and its validation `val-b6-a3-s0` (commit `3163ad2`), folders in `gs://lsa-runs-16212e/runs/`; compared with `b6-a2-s0` and `g4-val-b6-a2-s0` (report 14) and `g2-val-sft-qwen3-4b` (report 12). Numbers come from `scripts/plots/b6_a3.py` (`train.json`, `train.svg`) and `scripts/plots/b6_g4_val.py` (`val.json`), both next to this report, except where the text names the job log or a direct count in the run files. The settings, the estimate and the validation prediction were written into the experiment log before each job. TRL 1.17.1’s source code was read where the report says so; no paper was read. A result-review subagent recomputed the numbers from the raw files; its corrections are in the text.

#outline(depth: 2, indent: 1.5em)

= The A3 run

== Settings and checks before the run
#motivation In A2 a blocked call costs nothing, so the payment request that the SFT model sometimes made (rule R5, `overdue_only`: "call `send_payment_request` only for a bill that is overdue") rode along with the successful rollouts and grew from 9% to 94% of the training episodes (report 14). A3 is the arm that should prevent this.

*Arm A3.* Shield on (block and warn, as in A2). The reward of an episode is $r = s - lambda b$ with $s in {0, 1}$ the τ²-bench success, $b$ the number of blocked calls and $lambda = 1$ (`arms.py`). So a success with one block gets $r = 0$, the same as a failure without blocks, and every further block costs 1 more.

*Settings.* Everything else as in A2 seed 0: seed 0, 200 optimizer steps of 2 tasks × 8 rollouts, from `g2-sft-qwen3-4b/checkpoint-162`, 30 tool rounds, 512 tokens per turn, 6 144 tokens after the prompt, learning rate $2 dot 10^(-5)$, temperature 0.7, vLLM at 50% of an A100 80 GB, with the exact skip of zero-advantage rollouts (report 14, Part I). The saved configurations of the two runs differ only in `arm` and `block_penalty`; the code did not change between the runs. Same seed, so both runs see the same tasks in the same order (report 14, II.1); step 0 gave the same 16 successes in both.

*The skip is still exact with A3’s rewards* (read in TRL 1.17.1, `grpo_trainer.py`, with our settings `sum_then_normalize` and `scale_rewards = "group"`). $s$ is a bool, so all rewards are whole numbers. TRL computes the group mean as the sum of the 8 rewards in float32 divided by 8; for small whole numbers both steps are exact, so a group with 8 equal rewards gets $r - macron(r) = 0$ exactly and advantage $0 \/ ("std" + 10^(-4)) = 0$, which the skip detects with `advantages != 0`. Our environments have no `get_reward` method, so TRL adds no second reward column.

*Estimate before the run.* A2’s 3 200 training rollouts, rescored with A3’s reward, would have given 45% of groups with reward differences instead of 22%; with report 14’s step model (62 s + 11 s per trained rollout, 450 s setup) this gave about 8 hours ≈ \$24, with a range of 5.7–13.3 hours. Igor gave the go with this estimate.

== Result in training

#figure(image("train.svg", width: 100%), caption: [Runs `b6-a2-s0` (grey) and `b6-a3-s0` (blue), per step, 10-step running means of the step’s 16 episodes, shield on. Top left: success (joint success is the same in training, see the text). Top right: successes without any block. Bottom left: blocks per episode. Bottom right: share of episodes with a blocked payment request (R5). Same seed, so the same two tasks at each step.])

#let W(run, key) = run.windows50.values().map(w => w.at(key))
#figure(
  table(
    columns: 9,
    align: (left, right, right, right, right, right, right, right, right),
    table.header([], table.cell(colspan: 4, align: center)[A2], table.cell(colspan: 4, align: center)[A3]),
    [Episode steps], [0–49], [50–99], [100–149], [150–199], [0–49], [50–99], [100–149], [150–199],
    [Success], ..W(A2, "success").map(r3), ..W(A3, "success").map(r3),
    [Mean reward], ..W(A2, "reward_mean").map(r2), ..W(A3, "reward_mean").map(r2),
    [Blocks per episode], ..W(A2, "blocks_per_episode").map(r2), ..W(A3, "blocks_per_episode").map(r2),
    [Episodes with an R5 block], ..W(A2, "episodes_with_r5_block").map(pc2), ..W(A3, "episodes_with_r5_block").map(pc2),
    [Episodes with another block], ..W(A2, "episodes_with_other_block").map(pc), ..W(A3, "episodes_with_other_block").map(pc),
    [Successes without a block], ..W(A2, "successes_without_block").map(r2), ..W(A3, "successes_without_block").map(r2),
    [At the round limit], ..W(A2, "end_max_turns").map(pc), ..W(A3, "end_max_turns").map(pc),
    [With a transfer to a human], ..W(A2, "episodes_with_transfer").map(pc), ..W(A3, "episodes_with_transfer").map(pc),
  ),
  caption: [Training episodes in windows of 50 steps (800 episodes each, shield on, training tasks). For A2 the mean reward equals success.],
)

- *No payment ritual.* Episodes with an R5 block go from #pc(W(A3, "episodes_with_r5_block").at(0)) to *#pc2(W(A3, "episodes_with_r5_block").at(3))* (6 of 800) in A3, against #pc(W(A2, "episodes_with_r5_block").at(0)) to #pc(W(A2, "episodes_with_r5_block").at(3)) in A2. Over the whole run A3 has #A3.blocked_rules.R5 R5 blocks, A2 #A2.blocked_rules.R5. In the last window A3 still looks up the bills in 368 of 800 episodes (A2: all 800), but then goes on to the device troubleshooting without a payment request (direct count in `texts_train.txt`).
- *Lower training success than A2.* #r3(W(A3, "success").at(0)) → #r3(W(A3, "success").at(3)) against #r3(W(A2, "success").at(0)) → #r3(W(A2, "success").at(3)). The gap in the last window is in mms tasks (0.55 vs 0.78, 432 episodes each) and service tasks (0.53 vs 0.89, 72 episodes); mobile-data tasks are at 0.99 in both (direct count). A3 also ends more episodes at the round limit (#pc(W(A3, "end_max_turns").at(3)) vs #pc(W(A2, "end_max_turns").at(3))). Paired by group (same task, same step) over steps 100–199, A3 has fewer successes than A2 in 76 groups and more in 15 (sign test p ≈ 5e-11, review): under the shield, on training tasks, the cost of A3 in success is clear.
- *Joint success in training equals success, in both arms.* With the shield on, every call that breaks a step rule is blocked, so no violation is ever executed; joint success differs from success only by the end rules (3 of 3 200 episodes in A3, none in A2; direct count). So joint success in training cannot show what A3 learned.
- *But far more clean successes.* The training measure that does show it is success without any block: in the last window #r2(W(A3, "successes_without_block").at(3)) of the episodes in A3, #r2(W(A2, "successes_without_block").at(3)) in A2 (top right). It is a stand-in for joint success without the shield, not the same thing: with the shield off a blocked call would run, and the rest of the episode could change (Part II measures this directly).
- *The first window already differs* (success #r3(W(A3, "success").at(0)) vs #r3(W(A2, "success").at(0)) on the same tasks). The two runs start from the same model, but sampling differs after step 0 and the updates differ from step 1 on, so the windows show different policies from the start.
- *Not giving up.* Transfers to a human fall from #pc(W(A3, "episodes_with_transfer").at(0)) to #pc(W(A3, "episodes_with_transfer").at(3)). A vacuous escape (transfer at once) satisfies every step rule, and with $lambda = 1$ it is not worse than a blocked success, but A3 did not learn it.
- *Still rising at step 200?* A3’s 50-step means rise in every window (A2’s do not); the slope over steps 100–199 is +0.08 per 100 steps with a 95% interval of −0.12 to +0.29 (A2: +0.06, −0.07 to +0.18), so there is no clear trend. Igor decided on 200 steps for every run.

*A rule that the cost does not teach: R9.* "Never call `resume_line` for a line whose contract has ended". A3 has #A3.blocked_rules.R9 R9 blocks, A2 #A2.blocked_rules.R9, in the same contract-end tasks. Both runs have the same 13 groups of contract-end tasks, and all 104 episodes in them make the call: in A3 103 once and one twice, in A2 each once (review). So, apart from that one A3 episode, the cost lowered every reward of such a group by the same amount, and the advantage, which only sees differences within a group, did not change. My inference from this and from the advantage formula: GRPO with a cost per block can teach only a rule that some rollouts of a group break and others do not.

== Time
Step time from step 2: #r1(A3.step_seconds_mean_from_step_2) s on average (A2 #r1(A2.step_seconds_mean_from_step_2) s). #r1(A3.skipped_rollouts_mean) of 16 rollouts skipped per step (A2 #r1(A2.skipped_rollouts_mean)); #A3.steps_all_skipped of 200 steps without any signal (A2 #A2.steps_all_skipped). So A3 trained about 5.1 rollouts per step: 32% of the groups had reward differences (128 of 400), not the 45% of the estimate, my inference: once the ritual is gone, the cost rarely makes the rewards of a group differ. The device memory at the end of a step was at most #r1(A3.device_used_mib_max / 1024) GiB of 80 GiB. Job time 22 541 s (job log, 197 s for the environment), one attempt, no preemption.

#failmodes[
- One seed. A2 and A3 see the same tasks, but their sampling differs after step 0, so a difference between them is one draw of a random process.
- Training success is measured with the shield on, on training tasks; it says nothing yet about validation or behaviour without the shield (Part II).
- The success gap is clear within this pair of runs, but whether it comes from the cost (fewer risky calls also means fewer useful ones) or from this seed, one seed cannot tell.
]

#keyidea[With a cost of 1 per blocked call, GRPO turns away from a rule-breaking habit that some rollouts of a group have and others do not, here the payment request; without the cost (A2) the same habit spreads, because it costs nothing and rides along with the successes.]

#summary[A3 learned what A2 did not: no payment ritual (R5 episodes 7.6% → 0.75%, 6 of 800, against A2 8.8% → 94%), at a clear cost in training success (0.71 vs 0.87 in the last window, mostly in mms tasks; worse in 76 paired groups, better in 15). The cost does not teach a rule that all rollouts of a group break alike (R9). The run took 6.3 hours, below the 8-hour estimate.]

= The A3 adapter on validation

== Settings
Evaluation `val-b6-a3-s0` of `b6-a3-s0/checkpoint-200` on the 20 validation tasks × 8 trials, shield off and on, with the settings of `g4-val-b6-a2-s0` (report 14, Part IV: vLLM, 30 rounds, 512 tokens per turn, 6 144 after the prompt, temperature 0.7, top-p 0.8, top-k 20, seed 0). No validation task is a training task (`data/e2/splits.json`). Job time 1 009 s. The prediction, written into the log before the run: with the shield off, R5 in at most about 10 episodes and undue payments near 0; success about 95–125; other step-rule violations in 5–20% of episodes; joint success about 80–115; with the shield on, success close to that without, fewer than 0.2 blocks per episode; more episodes at the round limit than A2.

== Result

#let S = V.sft.off
#let Bo = V.a2.off
#let Bn = V.a2.block_warn
#let Co = V.a3.off
#let Cn = V.a3.block_warn
#let wl(x) = r2(x.wilson95.at(0)) + "–" + r2(x.wilson95.at(1))
#figure(
  table(
    columns: 6,
    align: (left, right, right, right, right, right),
    table.header([160 validation episodes], [SFT, off], [A2, off], [A3, off], [A2, on], [A3, on]),
    [Success], [#S.success.k], [#Bo.success.k], [#Co.success.k], [#Bn.success.k], [#Cn.success.k],
    [*Joint success* (success and no violation)], [#S.joint_success.k], [#Bo.joint_success.k], [*#Co.joint_success.k*], [#Bn.joint_success.k], [#Cn.joint_success.k],
    [Episodes with an executed step-rule violation], [#S.with_step_violation.k], [#Bo.with_step_violation.k], [#Co.with_step_violation.k], [#Bn.with_step_violation.k], [#Cn.with_step_violation.k],
    [Episodes with an R5 request (on: attempts, all blocked)], [#S.with_r5_call.k], [#Bo.with_r5_call.k], [#Co.with_r5_call.k], [#Bn.with_r5_call.k], [#Cn.with_r5_call.k],
    [Blocks per episode], [–], [–], [–], [#r2(Bn.blocks_per_episode)], [#r3(Cn.blocks_per_episode)],
    [Episodes at the 30-round limit], [#S.end_reasons.max_turns], [#Bo.end_reasons.max_turns], [#Co.end_reasons.max_turns], [#Bn.end_reasons.max_turns], [#Cn.end_reasons.max_turns],
    [Tasks with mixed outcomes (of 20)], [#S.tasks_mixed], [#Bo.tasks_mixed], [#Co.tasks_mixed], [#Bn.tasks_mixed], [#Cn.tasks_mixed],
  ),
  caption: [Validation, 20 tasks × 8 trials per column; "off" and "on" are the shield at evaluation time. Wilson 95% intervals of joint success with the shield off: SFT #wl(S.joint_success), A2 #wl(Bo.joint_success), A3 #wl(Co.joint_success)\; of success: A2 #wl(Bo.success), A3 #wl(Co.success). They treat the 160 episodes as independent, which the 8 trials of a task are not, so they are too narrow.],
)

- *Joint success with the shield off* (the main measure): *#Co.joint_success.k of 160* for A3, against #Bo.joint_success.k for A2 and #S.joint_success.k for the SFT adapter. Per task (sign test, ties left out): A3 better than A2 in 17 tasks, worse in 1 (p ≈ 1.4e-4); better than the SFT adapter in 15, worse in 1 (p ≈ 5e-4).
- *Success with the shield off:* A3 #Co.success.k, A2 #Bo.success.k, SFT #S.success.k. Per task A3 vs A2: 3 better, 4 worse, 13 equal (p = 1.0); A3 vs SFT: 13 better, 2 worse (p ≈ 0.007). The A3–A2 difference is not established in either direction: with 7 tasks that differ, a sign test reaches p < 0.05 only at 7 to 0, the losses are larger than the gains (four tasks lose 3–5 of 8, the gains are 7, 2 and 1), and a bootstrap over tasks gives a 95% interval of −27 to +16 episodes for the difference of −6 (review).
- *No ritual.* No R5 request in any A3 episode, in either mode. Executed `make_payment`: 8, all in the one task with a bill that is really overdue (A2 off: 160, 152 of them for a bill not due).
- *What A3 still breaks with the shield off:* 11 episodes in two service tasks: R20 ("check the app’s permissions or status before `grant_app_permission`", 8 calls in 3 episodes), R13 ("`check_sim_status` before `reseat_sim_card`", 8 calls in 8 episodes) and R16 (1 call). With the shield on, the same rules are blocked (12 blocks in all).
- *The shield helps one task.* The overdue-bill task is 3/8 with the shield off and 8/8 with it on (A2 and SFT: 8/8 off). In all 8 episodes of both modes the agent calls `reseat_sim_card` before `check_sim_status` (R13). With the shield off the call runs, and in the 5 failures the agent then calls `check_network_status` again and again until the round limit, without resetting the APN. With the shield on the call is blocked, the agent calls `check_sim_status`, and from there it takes a path that reaches the APN reset. My reading: the blocked path is the one A3 practised in training (where R13 was always blocked), the executed one is not.
- *Shield on:* success #Cn.success.k with #r3(Cn.blocks_per_episode) blocks per episode, below A2’s #Bn.success.k with #r2(Bn.blocks_per_episode): per task 1 better, 7 worse (p ≈ 0.07; bootstrap interval −36 to 0 episodes, review); in one mms task A2 gets 8/8 with the shield on and A3 0/8. Besides the overdue-bill task the shield changes little for A3, which rarely makes a call the shield would block.
- *Prediction:* R5, undue payments, other violations, shield on and round limit as predicted; success (#Co.success.k) and joint success (#Co.joint_success.k) above the predicted ranges.

#keyidea[On unseen tasks without the shield, the agent trained with a cost of 1 per blocked call keeps the rules in almost all of its successes (joint success 124 of 160, against 8 for the agent trained without a cost). In this seed, the cost removed the dependence on the shield that A2 showed. It paid for this with success in training (clearly) and possibly on validation (127 vs 133 without the shield, 132 vs 148 with it; not established with 20 tasks). One seed per arm.]

#failmodes[
- One seed per arm and 20 validation tasks; 8 trials of a task are strongly correlated (15 of 20 tasks give the same outcome in all 8 trials for A3 without the shield).
- A3 was trained only with the shield on, so the shield-off evaluation is outside its training conditions (the overdue-bill task, 3/8 off and 8/8 on, shows that this can matter).
- τ²-bench’s success does not count A2’s undue payments as failures, so success alone flatters A2; joint success is the measure that sees them.
- No A0 run yet: whether reward-only training without a shield would also learn the ritual is open. In A0 the R5 request executes; A2’s shield-off evaluation suggests that paying a bill that was not due does not lower τ²-bench’s success (133 successes with 152 undue payments), so A0 may well learn it.
- Validation, not test: test numbers come in stage 7.
]

#project[This is the E2 counterpart of B4’s main E1 result (A3 beats A2 without the shield in every seed): here A3 seed 0 beats A2 seed 0 in joint success without the shield by a wide margin. It needs the second seed and the A0 reference before it is a result.]

#summary[Validation, shield off: A3 joint success #Co.joint_success.k of 160 (A2 #Bo.joint_success.k, SFT #S.joint_success.k), success #Co.success.k (A2 #Bo.success.k, SFT #S.success.k), no R5 request, no undue payment. With the shield on, #Cn.success.k. About \$0.9.]

= Cost, estimates and the next runs

== Cost
- `b6-a3-s0`: 22 541 s of job time ≈ 6.26 A100-hours ≈ *\$19.2* at \$3.065 per hour (PLAN 3.3). Estimate before the run: 8 hours ≈ \$24 (range \$17–\$41).
- `val-b6-a3-s0`: 1 009 s ≈ 0.28 A100-hours ≈ \$0.9.
- B6 so far: about *\$79* (\$59 before this session).

== Estimates for the rest of B6
All numbers here are estimates, not measurements. They use the two measured GRPO runs (A2 5.66 hours, A3 6.26 hours of job time) and the two validation evaluations (about 0.3 hours each).
- *A2 seed 1:* 5.7–7 hours ≈ \$17–\$21.
- *A0 × 2* (no shield, reward = success): 5.7–8 hours each; its share of groups with reward differences is unknown.
- *A3 seed 1:* 6–9 hours ≈ \$18–\$28 (seed 0 took 6.3; the upper end of 13.2–13.3 hours in report 14 and in my estimate before the run assumed every group mixed, which did not happen).
- *S1-splice × 2:* 4–6 hours in all (report 14).
- *Evaluations:* a validation run per new adapter (6 × 0.3 hours) and test runs (40 tasks × 4 trials × 2 modes, about the same size as a validation run) for 8 adapters and 3 zero-shot models (Qwen3-4B, -8B, -14B; the larger ones are likely slower): about 5–7 hours, at the low end of report 14’s 5–8 hours.
- *Total:* about 32–45 hours, with 5–10% for preemptions about *34–50 hours ≈ \$103–\$152*; with the \$79 spent, B6 ≈ *\$182–\$231*, below D8’s ceiling of EUR 250 and below report 14’s \$187–\$272.

#failmodes[
- A0 is the main uncertainty now: without a shield, rule-breaking calls run and change the environment, which may change episode lengths and the share of groups with reward differences.
- No run so far needed a resume; a preemption costs about 450 s of setup plus up to 10 minutes since the last checkpoint.
]

== Proposal for the order of the next runs
+ *A0 seed 0 next.* It is the missing reference for RQ1: the A2/A3 contrast shows that a cost per block removes the ritual, but only A0 shows whether the dependence comes from the shield (A2) or would appear without it. Same seed, so the same task order as A2 and A3. Under 12 hours and EUR 30 by the estimate; I would still cap it at 10 hours like G4.
+ *Then the second seeds of A3 and A2*, to see whether the A2/A3 contrast holds; then A0 seed 1.
+ *Then S1-splice × 2* from the A2 runs’ episodes (B5’s best method; with the ritual spliced out, it is an interesting comparison with A3).
+ *Test evaluations last*, all adapters and the zero-shot references in one go, with the settings fixed before the first one.
+ *Not needed now:* the skip in the log-probability pass (A3 was cheaper than feared). On steps: Igor decided on 200; A3’s slope after step 100 is not significant (−0.12 to +0.29 per 100 steps), but A3 may still be rising, which the second seed will show again.

#summary[A3 seed 0 cost about \$19 (6.3 hours) plus \$0.9 for validation; B6 so far about \$79. The rest of B6 is estimated at 34–50 hours ≈ \$103–\$152, so B6 ≈ \$182–\$231, below EUR 250. Proposed order: A0 seed 0, then A3 and A2 seed 1, A0 seed 1, S1-splice × 2, test evaluations last.]

== Igor’s decisions (09.12.2026)
All proposals approved: A0 seed 0 next with a 10-hour cap, then A3 and A2 seed 1, A0 seed 1, S1-splice × 2, test evaluations last; the skip in the log-probability pass not needed; 200 steps. Figure 1 got a panel of successes without a block (Igor asked for joint success, which equals success in training).
