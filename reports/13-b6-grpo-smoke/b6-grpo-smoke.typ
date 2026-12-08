#import "../template.typ": *
#show: report.with(
  title: [B6 stage 3: GRPO smoke run on E2 from the SFT adapter],
  subtitle: [`lsa-train` runs E2 from a starting adapter; 20 steps of A2 on a spot A100 80 GB take 227 s per step, with at most 55 GiB of the 80 GiB in use at the end of a step; the G4 pilot would take about 12.7 hours, and the rest of B6 would pass the budget ceiling unless the training pass gets cheaper],
  date: "08.12.2026; Igor's decisions added 08.12.2026",
)
#let D = json("smoke.json")
#let P = D.per_step
#let r0(x) = str(calc.round(x))
#let r1(x) = str(calc.round(x, digits: 1))
#let r2(x) = str(calc.round(x, digits: 2))
#let gib(x) = r1(x / 1024)

#howtoread
This short report gives stage 3 of the B6 plan (report 7, Part IV, "Budget and timeline"): a 20-step GRPO smoke run of arm A2 on E2, starting from the G2 SFT adapter (report 12), to measure the time per step and the memory before any long run. Part I describes the code changes in `lsa-train`. Part II gives the run and the measurements. Part III estimates the cost of the G4 pilot and of the rest of B6 from the measured step time and proposes the next step.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

All numbers come from the run `b6-smoke-a2` (commit `de5a290`; folder `gs://lsa-runs-16212e/runs/b6-smoke-a2/`, W&B run `b6-smoke-a2-88a2bd`), summarized by `scripts/plots/b6_smoke.py` into `smoke.json` next to this report. The settings were written into the experiment log before the run. TRL 1.17.1's source was read where the report says so; no paper was read.

#outline(depth: 2, indent: 1.5em)

= Code: `lsa-train` for E2 with a starting adapter

== What changed
#motivation Until now `lsa-train` knew only E1 and always started from a new LoRA adapter. All B6 RL arms start from the G2 SFT adapter (Igor, 07.12.), and they must see exactly the prompt that the evaluation and the SFT data use, or the comparison with the evaluation numbers breaks.

- *`--env e2`*: the 304 training tasks of `data/e2/splits.json`; the environment is `E2TelecomEnvironment` (τ²-bench telecom in No-User mode, with the shield in its tool methods) as TRL's `environment_factory`; the dataset rows come from the same function as the evaluation's prompt (rules in the system prompt, thinking off).
- *Success at a limit.* An E2 episode that ends at the 30-round limit or the token limit is not a success, as in τ²-bench and in `lsa-eval`.
- *`--init-adapter`*: loads the adapter with `PeftModel.from_pretrained(..., is_trainable=True)` on the bf16 base model and trains it further; it is not merged. The run records the adapter's folder, rank, alpha and the SHA-256 of its weights, and refuses to resume with another adapter.
- *Prompt check.* On every step the trainer compares TRL's prompt tokens of every rollout with the tokens the evaluation builds for the same task (`ChatFormat.prompt_ids`), and stops on a difference. At the start it checks that the longest prompt (9 711 tokens) plus the 6 144-token budget fits vLLM's model length of 16 384; otherwise TRL would end episodes earlier than the evaluation does.
- *Measurements* logged per step: time of the rollout batch and of the model's turns within it, peak memory, the share of rollouts that TRL's importance-sampling correction drops, and the length of each episode.
- *Jobs*: `LSA_INIT_RUN=<run>/checkpoint-<step>` pulls the run folder from the bucket and passes that checkpoint.

== What was checked before the paid run
*Read in TRL 1.17.1's source.* TRL's KL weight β is 0 by default; then a PEFT model passed in gets no frozen reference copy of its adapter (`grpo_trainer.py`, lines 526–551). So a checkpoint holds one adapter, and on resume transformers loads it into the trained adapter. vLLM gets the merged adapter before the first generation (TRL syncs the weights when the step counter differs from the last synced step, which starts at $-1$), so step 0 already samples from the SFT model.

*Laptop* (Qwen3-0.6B with HF generation, tiny limits, 4 GB GPU): a run with a new adapter and a run from its adapter both train; the prompt check passed on every rollout; a run stopped after step 1 resumed to step 2. After transformers' resume load, all 392 LoRA tensors equal the checkpoint's weights (tested with perturbed weights in the checkpoint), all trainable. 176 tests pass. A review subagent found no correctness bug; it led to one small fix (the fit check now skips a model length of 0, "the model's maximum").

*On the A100* the job log shows the adapter `g2-sft-qwen3-4b/checkpoint-162` with the same SHA-256 as the laptop copy, and the run hit one spot preemption: the second machine resumed from the checkpoint after the 12th step and finished, so the resume path ran for real (the 13th step ran twice; the run keeps the second one).

#summary[`lsa-train --env e2 --init-adapter ...` trains GRPO on E2 from the SFT adapter, with the evaluation's prompt checked on every step and resume tested on the laptop and by a real preemption.]

= The smoke run

== Settings
Arm A2 (shield on, block and warn; reward = τ²-bench success, no cost for a block), seed 0, 20 optimizer steps, each with 2 tasks × 8 rollouts (the GRPO group of a task is its 8 rollouts). Limits as in the evaluation and report 12: 30 tool rounds, 512 tokens per turn, 6 144 tokens after the prompt. Learning rate $2 dot 10^(-5)$, constant; temperature 0.7, top-p 0.8, top-k 20; TRL's defaults for the loss (`dapo`: the token losses are summed and divided by the number of generated tokens in the step) and for the importance-sampling correction (below). vLLM in the training process ("colocate"), bf16, 50% of the GPU, model length 16 384. One departure from B4: one rollout per forward and backward pass instead of 8 (16k-token sequences); the work per step is the same. Spot A100 80 GB.

== Time per step
#figure(image("smoke.svg", width: 100%), caption: [Left: seconds per optimizer step, split into the model's turns in vLLM, the rest of the rollout batch (tool calls, scoring, the log-probability pass over the 16 episodes), and the training pass (forward and backward over the 16 episodes, optimizer step). Right: success rate and blocks per episode of the step's 16 rollouts. Run `b6-smoke-a2`.])

Steps 2–20 take *#r0(D.step_seconds_mean_from_step_2) s* on average (range #r0(D.step_seconds_min_max_from_step_2.at(0))–#r0(D.step_seconds_min_max_from_step_2.at(1)) s; with step 1, 226 s):
- rollout batch #r0(D.rollout_seconds_mean_from_step_2) s, of which the model's turns in vLLM, with the weight sync into vLLM, take only #r0(D.generate_seconds_mean_from_step_2) s;
- training pass #r0(D.train_seconds_mean_from_step_2) s, that is #r0(100 * D.train_seconds_mean_from_step_2 / D.step_seconds_mean_from_step_2)% of the step.

Before the first step, each machine spends about 440 s on setup (environment install about 205 s, then loading the model and starting vLLM).

#keyidea[The training pass, not generation, is the cost: about 160 s per step for 16 forward and backward passes over sequences of about 12–16k tokens, three quarters of which are the prompt. vLLM generates the 16 episodes in about 23 s.]

== Memory
*Estimate* (from the Qwen3-4B configuration, written before the run): KV cache 147 456 bytes per token; 8.0 GB of weights for each of the two copies (training model and vLLM); LoRA about 0.5 GB with gradients and optimizer state; vLLM's 50% share about 40 GB, of which about 28 GB KV cache (about 190k tokens; 16 episodes of 15.9k tokens need 37.7 GB without and about 17.4 GB with prefix sharing); the training pass about 4–12 GB per sequence.

*Measured:* PyTorch's peak reservation #gib(D.peak_reserved_mib_max) GiB (training and vLLM, which runs in the same process); the device's used memory at the end of a step at most #gib(D.device_used_mib_max) GiB of 80 GiB. No out-of-memory event. vLLM's own log lines (its KV-cache size) are not in the job log, so the KV capacity was not measured.

== Episodes, rewards, blocks
#let E = D.end_reasons
- *#D.episodes episodes*, success #r2(D.success) (with the shield on, on training tasks), #r2(D.blocks_per_episode) blocks per episode, #r0(100 * D.episodes_with_block)% of the episodes with at least one block. Blocks by rule: #D.blocked_rules.pairs().map(((k, v)) => [#k #v]).join(", ") (R5 = a payment request only for an overdue bill, the "payment ritual" of report 12; R10 = line details before enabling roaming; R13 = SIM status before reseating the SIM).
- *Length:* #r0(D.completion_tokens.mean) tokens after the prompt on average (median #r0(D.completion_tokens.median), longest #D.completion_tokens.max); end reasons: #E.final final answer, #E.max_turns at the 30-round limit, #E.length at the token limit.
- *Importance sampling.* vLLM's and the trained model's token probabilities differ slightly (bf16). TRL corrects with the ratio of the two over the whole episode and drops a rollout from the loss if the ratio is above 3 (`sequence_mask`, its default). Over long episodes this could drop many rollouts; it dropped #r0(D.is_masked_share_mean * D.episodes) of #D.episodes (#r1(100 * D.is_masked_share_mean)%).
- *Groups without signal.* GRPO learns only from a group whose 8 rewards differ. #r0(100 * D.zero_std_share_mean)% of the rollouts were in groups where all 8 succeeded or all 8 failed, and in #D.all_groups_without_variance_steps of the 20 steps both groups were so, which makes the gradient exactly 0 (`grad_norm` 0 in those steps). On validation, 7 of 20 tasks had mixed outcomes (report 12, shield off); that rate predicts about 65% and about 8.5 such steps, somewhat fewer than seen here; the conditions differ (shield on here, 40 other tasks) and the counts are noisy.
- *Read by eye* (first step, `[service_issue]lock_sim_card_pin|overdue_bill_suspension|unseat_sim_card`, all 8 rollouts succeed): phone checks, SIM reseat, account lookup by phone, bills, payment request, payment, line details, `resume_line`, reboot, more checks, then a transfer for the PIN-locked SIM, which the task needs. This is the behaviour of the SFT model on validation (report 12).

#failmodes[
- 20 steps and one seed: the success and block numbers describe the starting policy on 40 tasks, not learning. Success per step depends mostly on which two tasks were drawn.
- The step time depends on the episode lengths, which may change during training (for example, fewer round-limited episodes would shorten them).
- The device memory was read at the end of each step, not at its peak inside the step; PyTorch's peak reservation covers both training and vLLM but not memory outside PyTorch's allocator.
]

== Cost of this run
Job times from the job log: at most 5 715 s over both attempts (one preemption; the 13th step ran twice) ≈ 1.59 A100-hours ≈ *\$4.9* at the reference price of \$3.065 per hour (PLAN 3.3); report 7 estimated about 1 hour.

#summary[227 s per step, 71% of it in the training pass; at most 55 GiB of 80 GiB; 3% of rollouts dropped by importance sampling; 75% of the rollouts in groups without reward differences; the rollouts look like the SFT model's. About \$4.9.]

= Cost of G4 and of the rest of B6, and the next step

== Estimate at the measured step time
All numbers in this section are estimates from the smoke run, not measurements. An hour costs \$3.065 (PLAN 3.3).
- *G4 pilot* (A2 seed 0, 200 steps): 200 × 227 s ≈ 12.6 h, plus setup ≈ *12.7 hours ≈ \$39*, more with preemptions (each costs the setup and up to 10 minutes of steps since the last checkpoint). Report 7 estimated 5–12 hours. This is above both ask-first limits (12 hours, EUR 30).
- *Stages 4–7* (G4, 5 more GRPO runs, S1-splice × 2, test evaluations): 6 × 12.7 h ≈ 76 h of GRPO, S1-splice about 4–6 h (my estimate from G2's SFT, 2.7 h for 1 284 episodes; report 7 had 2–3 h), evaluations 5–8 h (report 7, not measured again): about 85–90 h, with 5–10% for preemptions about *90–99 hours ≈ \$275–\$304*. With the \$40 that B6 has spent so far (including this run), B6 would cost about \$315–\$345, above D8's ceiling of EUR 250. Report 7 says that the plan then stops for a new decision.

== Where the time goes, and an exact saving
With TRL's loss and β = 0, a rollout whose advantage is 0 (every rollout of a group in which all 8 rewards are equal) contributes exactly 0 to the loss and to the gradient: its token losses are the advantage times a ratio. It still costs a full forward and backward pass of about 10 s. It matters only through the divisor of the loss (the number of generated tokens in the step), which TRL computes before the training pass. So the training pass can skip these rollouts and keep the divisor, and the update stays exactly the same. To keep the optimizer exactly the same in steps where every rollout is skipped, the skipped pass must still give zero gradients (not missing ones), because Adam moves the weights by its momentum even with a zero gradient. So the skip goes inside the loss computation of a forward-and-backward pass and removes no pass from the step, so that the gradient-accumulation count and the divisor stay the same. Exactness needs finite log-probabilities (with an infinite ratio, 0 times infinity would make the step NaN today; with the skip it would not) and holds because the adapter's dropout is 0, so no random numbers change.

*Estimate:* the rollouts with a nonzero advantage held 27.5% of the step's tokens, so the training pass would fall from about 162 s to about 44 s, and a step from about 227 s to about 110 s. The log-probability pass of the rollout batch could skip the same rollouts too; that is not counted here. Then G4 ≈ 6.2 hours ≈ \$19; stages 4–7 ≈ 48–56 hours ≈ \$148–\$172; B6 in total ≈ \$188–\$212, within the ceiling. The saving is smaller for A3, whose block penalty makes rewards within a group differ more often; it also changes if the share of mixed groups changes during training. Not a change of method: the same gradients, logged numbers aside (entropy and clipping statistics would cover only the rollouts that are trained).

#failmodes[
- The saving is my estimate from one 20-step run; the share of groups without signal at the start (75%) may not hold.
- The skip must be tested: on the laptop, the gradient of a step with and without it must be equal (to floating-point precision).
- Other speed-ups (two rollouts per pass, a smaller vLLM share) are possible with the about 25 GiB of free memory, but each needs its own measurement, and none removes the wasted passes.
]

== Proposal (Igor decides)
+ *Implement the exact skip of zero-advantage rollouts in the training pass* (recommended): about half a day on the laptop, with a test that the gradients are equal with and without it, a review, and a short check on the A100 (a few steps, about \$1). Then the G4 pilot as planned (A2 seed 0, 200 steps, 2 × 8, from checkpoint 162), at an estimated 6–7 hours and about \$20.
+ *Alternative: G4 now without the change*: about 12.7 hours and \$39, which needs Igor's approval (over 12 hours and EUR 30); the rest of B6 would then need a decision on the budget (about \$315–\$345 in total against EUR 250) or fewer runs (for example one seed for A0).
+ *Keep 2 tasks × 8 rollouts and 200 steps for G4*, as fixed in report 7. With 75% of the groups without signal, only about one group in two steps teaches anything; more tasks per step would give more signal per step but cost proportionally more time. G4's rule (training success over steps 150–200 at least 0.10 above steps 0–50, or blocks per episode halved) stays as written.

#project[The pipeline works on E2 from the SFT adapter, and the step-0 behaviour matches the SFT model. The cost, not the method, is the open point: without a cheaper training pass, the B6 plan does not fit its budget.]

== Igor's decisions (08.12.2026)
- *Exact skip:* accepted. The training pass skips the rollouts with zero advantage, with the same gradients; first a laptop test that the gradients are equal with and without the skip, a review and a short check on the A100.
- *G4 settings:* 2 tasks × 8 rollouts and 200 steps, as fixed in report 7; G4's rule unchanged.
