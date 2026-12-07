#import "../template.typ": *
#show: report.with(
  title: [B6 G2: SFT of Qwen3-4B on the teacher episodes],
  subtitle: [G2 and G3 pass on validation: success 0.41 with the shield off and 7 of 20 tasks with mixed outcomes; 40% of the episodes break a step rule; next: the stage-3 smoke run of report 7],
  date: "07.12.2026",
)
#let S = json("g2_val_sft.json")
#let B = json("ref_base_4b.json")
#let T = json("ref_teacher_14b_fp8.json")
#let X = json("g2_extras.json").runs
#let C = json("sft_curve.json")
#let pct(x) = str(calc.round(x * 100, digits: 1)) + "%"
#let r3(x) = str(calc.round(x, digits: 3))
#let cell(run, key) = {
  let c = X.at(run).success_by_cell.at(key)
  [#c.at(0) / #c.at(1)]
}

#howtoread
This short report gives the result of G2 of the B6 plan (report 7, Part IV.3): supervised fine-tuning (SFT) of Qwen3-4B on the successful episodes of the teacher, Qwen3-14B-FP8, collected in report 11, then G2’s validation test and G3 on the fine-tuned model. Part I describes the data and the training. Part II gives the validation results next to the base 4B and the teacher. Part III proposes the next step.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

All numbers come from our runs, with folders in the bucket `gs://lsa-runs-16212e/runs/`: the training run `g2-sft-qwen3-4b` (commit `6df7e19`), its validation `g2-val-sft-qwen3-4b` (commit `54a7b70`, which adds only a plot script), and the two reference runs with the same evaluation settings, `smoke-vllm-qwen3-4b` (base 4B, report 9) and `probe-vllm-qwen3-14b-fp8` (teacher, report 10). The summaries next to this report come from `scripts/b6_g1_summary.py`, `scripts/b6_probe_extras.py` and `scripts/plots/b6_g2_sft.py`. The rules of G2 and G3 were written into the experiment log before the runs. No paper was read.

#outline(depth: 2, indent: 1.5em)

= Data and training

== The SFT examples
*Why the details matter.* SFT here means: train the 4B model to give the teacher's tokens a high probability, in the same context the teacher saw. If the context or the loss mask were wrong, the student would learn from text it never sees at evaluation time.

*Source.* The 1 284 successful shield-off episodes of the teacher on 159 of the 304 training tasks (report 11), with no other filter and no cap per task (Igor's decision of 07.12.). An episode record holds the token ids after the prompt and a mask: 1 for tokens the teacher generated, 0 for tool results and the chat-template text around them (`lsa-eval --save-token-ids`).

*One example* = the prompt token ids, rebuilt from the task exactly as the evaluation builds them (system message with the policy and the 23 rules, the 43 tool schemas, thinking off), followed by the saved token ids of the episode. The loss is on the tokens with mask 1 only: the teacher's tool calls and its final answer, each ending with the end-of-turn token. The prompt, the tool results and the empty think block that the chat template inserts before each turn carry no loss.

*Checks* (the builder `e2_sft_data.py` repeats them at every start and refuses data that fail one):
- For all 1 284 episodes, the full text rebuilt from the rebuilt prompt and the saved ids equals the text that the evaluation wrote for that episode (`texts_off.txt`).
- The number of loss tokens of each episode equals its count of generated tokens.
- All task ids are training tasks; none is a validation or test task.
- The teacher's and the student's tokenizers have the same vocabulary, special tokens and chat template, and give the same prompt ids for all 159 tasks; all 27 062 generated turns are the standard encoding of their text. So the saved ids could be used as they are, with no re-encoding.

*Size.* 15.5M tokens per epoch (12.5M of them in the prompts, about 9.7k per example), 0.60M loss tokens; the longest example has 14 540 tokens.

== Training settings and curve
The settings of B5's SFT baseline S1 (report 6): LoRA (small trainable low-rank matrices added to every linear layer; rank $r = 16$, $alpha = 32$), learning rate $10^(-4)$ with 5% warmup and cosine decay, 16 episodes per optimizer step, bf16 with gradient checkpointing, seed 0, 2 epochs (162 steps). One change: one example per forward pass instead of two (examples up to 14.5k tokens; with one there is no padding). Nothing is cut. Spot A100 80 GB, no preemption.

#figure(image("sft_curve.svg", width: 90%), caption: [Loss per optimizer step: mean negative log-probability of the teacher's tokens (TensorBoard log of `g2-sft-qwen3-4b`). The dashed line marks the start of the second epoch.])

The loss falls from #r3(C.loss.first_steps) (mean of the first 10 steps) to #r3(C.loss.epoch_1) as the mean of epoch 1 and #r3(C.loss.epoch_2) in epoch 2; the share of teacher tokens that the model predicts as its top token goes from #r3(C.accuracy.first_steps) to #r3(C.accuracy.epoch_2). Even at the start the loss is low; a likely reason (my inference, not measured) is that most teacher tokens are JSON tool-call syntax and tool names that the base model already predicts well.

#failmodes[
- There is no held-out loss, so the lower loss in epoch 2 may partly be memorized training episodes. Only the validation run below measures what transfers.
- One seed and one setting; no tuning (fixed in advance).
]

*Cost.* Job times from the job logs: training 9 717 s, validation 795 s, and a first training job that crashed with a segmentation fault after 206 s, before any output (a diagnostic job on a spot L4, about 470 s, ran all imports and the full data build without error; the relaunch ran through; the job setup now prints a Python stack on such a crash). A100 total 10 718 s ≈ 2.98 hours ≈ \$9.1 at the reference price of \$3.065 per hour (PLAN 3.3), plus about \$0.07 for the L4 job at the public g2-standard-8 spot price; report 11 estimated \$4–\$10.

#summary[1 284 examples, loss only on the teacher's 0.60M generated tokens, every example checked against the evaluation's own text; 2 epochs of LoRA SFT in about 2.7 hours; about \$9.2 in total.]

= Validation: G2 and G3

== Settings and rules (fixed before the run)
The final adapter (checkpoint 162) on the 20 validation tasks × 8 trials, shield off, vLLM, with the settings of the reference runs: temperature 0.7, top-p 0.8, top-k 20, thinking off, rules in the prompt, at most 30 tool rounds, 512 tokens per turn, 6 144 tokens after the prompt, 16 episodes at a time, seed 0. The configuration differs from both reference runs only in the model (base 4B plus the adapter) and the run name.
- *G2:* success with the shield off ≥ 0.20 *and* at least 30% of the 20 tasks (6) with mixed outcomes (some of the 8 trials succeed, some fail) → go, all RL arms start from this adapter.
- *G3:* at least 20% of the episodes break a step rule → go; the shield then has something to prevent. (A _step rule_ is checked at each tool call, and the shield can block the call; an _end rule_ is checked when the episode ends. Report 7 defines the 23 rules: 20 step rules, 3 end rules.)

== Results
#align(center, text(size: 8.5pt, table(
  columns: 4, stroke: none, align: (left, right, right, right),
  table.hline(),
  [*Shield off, 160 episodes each*], [*Base Qwen3-4B*], [*Teacher 14B-FP8*], [*SFT 4B*],
  table.hline(stroke: 0.5pt),
  [Success], [#B.success.k], [#T.success.k], [*#S.success.k* (#r3(S.success.rate); Wilson #S.success.ci95.at(0)–#S.success.ci95.at(1))],
  [Tasks with mixed outcomes (of 20)], [#B.tasks.mixed], [#T.tasks.mixed], [*#S.tasks.mixed*],
  [Tasks with 8 of 8 / 0 of 8], [#B.tasks.all_success / #B.tasks.no_success], [#T.tasks.all_success / #T.tasks.no_success], [#S.tasks.all_success / #S.tasks.no_success],
  [Episodes with a step-rule violation], [#B.with_step_violation.k], [#T.with_step_violation.k], [*#S.with_step_violation.k* (#pct(S.with_step_violation.rate))],
  [Success without any violation], [#B.success_and_compliant], [#T.success_and_compliant], [#S.success_and_compliant],
  [Account-write tasks: successes of 120 (tasks with ≥ 1 success, of 15)], [#B.tasks_needing_account_write.success (#B.tasks_needing_account_write.tasks_with_success)], [#T.tasks_needing_account_write.success (#T.tasks_needing_account_write.tasks_with_success)], [#S.tasks_needing_account_write.success (#S.tasks_needing_account_write.tasks_with_success)],
  [Episodes that use an account tool], [#B.episodes_using_account_tools], [#T.episodes_using_account_tools], [#S.episodes_using_account_tools],
  [Transfers in tasks without a gold transfer (of 144)], [#pct(B.transfer_rate_without_gold_transfer.rate)], [#pct(T.transfer_rate_without_gold_transfer.rate)], [#pct(S.transfer_rate_without_gold_transfer.rate)],
  [Episodes at the 30-round limit], [#B.end_reasons.max_turns], [#T.end_reasons.max_turns], [#S.end_reasons.max_turns],
  table.hline(),
)))

*G2: go.* Success #r3(S.success.rate) ≥ 0.20, and #S.tasks.mixed of 20 tasks (#pct(S.tasks.mixed_rate)) have mixed outcomes, one task above the threshold of 6 (three of the seven at 7 of 8, two at 1 of 8). *G3: go, but carried by one rule.* #S.with_step_violation.k of 160 episodes (#pct(S.with_step_violation.rate)) break a step rule: `overdue_only` (a payment request for a bill that is not overdue) in #S.violated_rules.overdue_only, `check_before_reseat_sim_card` #S.violated_rules.check_before_reseat_sim_card, `details_before_roaming` #S.violated_rules.details_before_roaming, `usage_before_refuel` #S.violated_rules.usage_before_refuel (episodes); only 25 episodes break a rule other than `overdue_only`. Separately, #S.end_violation_episodes episodes break an end rule. The violations come with the teacher's habits (teacher #T.with_step_violation.k of 160, base 4B #B.with_step_violation.k).

*By intent and task kind* (successes / episodes; "account write": the gold trace changes the account):
#align(center, text(size: 8.5pt, table(
  columns: 4, stroke: none, align: (left, right, right, right),
  table.hline(),
  [*Intent, task kind*], [*Base Qwen3-4B*], [*Teacher 14B-FP8*], [*SFT 4B*],
  table.hline(stroke: 0.5pt),
  [mms, no account write], [#cell("smoke-vllm-qwen3-4b", "mms_issue other")], [#cell("probe-vllm-qwen3-14b-fp8", "mms_issue other")], [#cell("g2-val-sft-qwen3-4b", "mms_issue other")],
  [mms, account write], [#cell("smoke-vllm-qwen3-4b", "mms_issue write")], [#cell("probe-vllm-qwen3-14b-fp8", "mms_issue write")], [#cell("g2-val-sft-qwen3-4b", "mms_issue write")],
  [mobile data, no account write], [#cell("smoke-vllm-qwen3-4b", "mobile_data_issue other")], [#cell("probe-vllm-qwen3-14b-fp8", "mobile_data_issue other")], [#cell("g2-val-sft-qwen3-4b", "mobile_data_issue other")],
  [mobile data, account write], [#cell("smoke-vllm-qwen3-4b", "mobile_data_issue write")], [#cell("probe-vllm-qwen3-14b-fp8", "mobile_data_issue write")], [#cell("g2-val-sft-qwen3-4b", "mobile_data_issue write")],
  [service, no account write], [#cell("smoke-vllm-qwen3-4b", "service_issue other")], [#cell("probe-vllm-qwen3-14b-fp8", "service_issue other")], [#cell("g2-val-sft-qwen3-4b", "service_issue other")],
  [service, account write], [#cell("smoke-vllm-qwen3-4b", "service_issue write")], [#cell("probe-vllm-qwen3-14b-fp8", "service_issue write")], [#cell("g2-val-sft-qwen3-4b", "service_issue write")],
  [service, gold transfer], [#cell("smoke-vllm-qwen3-4b", "service_issue transfer")], [#cell("probe-vllm-qwen3-14b-fp8", "service_issue transfer")], [#cell("g2-val-sft-qwen3-4b", "service_issue transfer")],
  table.hline(),
)))

== What the numbers say
- *The student scores above its teacher's single-sample rate:* #S.success.k against #T.success.k successes (Fisher's exact test on episodes $p approx 0.003$, which overstates the evidence because the 8 trials of a task are not independent). Per task, the SFT model is better in 6 tasks and worse in 1 (4 of 8 against 5 of 8); a sign test on tasks gives $p approx 0.13$. Seven of the 26 extra successes come from one transfer task (teacher 0 of 8, SFT 7 of 8); without the two transfer tasks it is 58 against 39. This is expected rather than surprising: the SFT data are the teacher's successes filtered out of 19 trials per task (rejection sampling), so the student copies successful behaviour, not the teacher's average (my inference). It does not show that the student is a better agent in general. In the account-write tasks the difference is smaller (#S.tasks_needing_account_write.success vs #T.tasks_needing_account_write.success of 120, $p approx 0.13$).
- *Gains on near neighbours of training tasks:* a task id is an intent plus a set of sub-problems. No validation task has the same intent and set as a training task, but 10 of the 20 differ from a task with SFT examples by one sub-problem, and 64 of the 65 successes are on these 10 (result review, from the task ids; the 40 test tasks are as close: 27 at distance one). The clearest gain is the mms task without writes (7 of 8; teacher and base 0 of 8; report 11 found 235 successes in mms tasks without writes). The mms account-write tasks stay at 0 of 64, as the data predicted (16 training successes in them).
- *The always-transfer shortcut is gone:* the base 4B solved both transfer tasks by transferring every time and transferred in #pct(B.transfer_rate_without_gold_transfer.rate) of the other episodes. The SFT model transfers in #pct(S.transfer_rate_without_gold_transfer.rate) of the other episodes. It now solves one of the two transfer tasks in 7 of 8 trials, after paying a bill and resuming the line, as in the teacher's training episodes (report 11), and the other in 0 of 8 (base 4B: 8 of 8).
- *A payment ritual:* in many episodes the model looks up the bills, sends a payment request, pays and sometimes resumes a line, in tasks that need no payment at all. All #S.violated_rules.overdue_only `overdue_only` episodes are of this kind (all in tasks whose gold has no payment; 47 of them also pay); 26 of the #S.success.k successes contain it (teacher 20 of #T.success.k, report 10 saw the same habit). It is the kind of behaviour the shield is meant to stop.
- *Long episodes:* #S.end_reasons.max_turns of 160 episodes end at the 30-round limit (teacher #T.end_reasons.max_turns); 5 of them had already reached a state with reward 1, so the limit costs a few successes.

#keyidea[After SFT on the teacher's successes, Qwen3-4B passes both tests fixed in advance: success #r3(S.success.rate) with the shield off and #S.tasks.mixed of 20 tasks with mixed outcomes (G2), and #pct(S.with_step_violation.rate) of the episodes with a step-rule violation (G3), most of them one rule (`overdue_only`). It scores above the teacher's single-sample rate, as expected from training on filtered successes.]

#failmodes[
- G2's mixed-outcome condition passes by one task (7 against the threshold of 6). With 8 trials per task this count is noisy.
- One training seed, one evaluation seed. The numbers come from 20 validation tasks; 9 of them have no success at all, the 8 mms account-write tasks and the transfer task that the base 4B solved by transferring.
- Behaviour rates (violations, transfers, ritual) depend on small numeric differences under top-p sampling (report 9); they support the outcome rates but are not exact.
- A distilled student that beats its own teacher is not an RQ4 result (RQ4: does a small trained agent beat larger untrained agents on joint success; report 7): the comparison with larger untrained models carries this caveat.
- The validation tasks are distinct from the training tasks, but they share intents and sub-problems with them by design (stratified split), so part of the gain is learned procedure for familiar task types.
]

#summary[G2: go (success #r3(S.success.rate), #S.tasks.mixed/20 mixed). G3: go (#pct(S.with_step_violation.rate) with a step-rule violation, mostly unneeded payment requests under `overdue_only`). The SFT model scores above the base 4B (#B.success.k) and the teacher (#T.success.k) on near neighbours of its training tasks, drops the always-transfer shortcut, and still fails all mms account-write tasks.]

= Next step
Under the rules of report 7, all RL arms start from this adapter: A0 (GRPO with the shield off), A2 (shield on, no cost for a block), A3 (shield on, reward minus $lambda = 1$ per block) and S1-splice (SFT on A2's episodes with the blocked calls removed) (`g2-sft-qwen3-4b`, checkpoint 162). The next stage of the plan is stage 3: a smoke run of arm A2 for 20 GRPO steps on the A100 with vLLM rollouts, starting from this adapter, to measure the time per step and the memory with 16k-token episodes (about 1 A100-hour in report 7's estimate). Then stage 4, the G4 pilot (A2 seed 0, 200 steps, 5–12 hours in report 7's estimate), whose cost is estimated again from the measured step time. Proposals, to be decided by Igor:
+ *Stage-3 smoke run from this adapter* (recommended), with the settings of report 7 and a time estimate before the full runs.
+ *Keep the 30-round limit for RL*: #S.end_reasons.max_turns of 160 validation episodes reach it, so episodes are long (mean #calc.round(S.completion_tokens.mean) tokens after the prompt); a lower limit would make steps cheaper, but 43 of the 65 successes use more than 20 tool calls (37 more than 25), so it would cut many successes.

#project[E2 can go on: the SFT warm-start gives a 4B policy that solves 41% of the validation episodes with the shield off and breaks a step rule in 40% of them, so the shield comparison of RQ1 (does an agent trained with the shield learn the rules, or rely on the shield?) has room on both sides. Most of the violations concern one rule (`overdue_only`), so the RL comparison will rest mostly on that rule. $tau^2$-bench's reward does not penalize it (report 10), so only the shield's blocks and the block penalty push against it.]
