#import "../template.typ": *
#show: report.with(
  title: [B6: Qwen3-14B zero-shot probe, a teacher for G2?],
  subtitle: [14B acts on the account and solves some account-write tasks, none of the mms tasks; FP8 runs on the A100; Qwen3-32B-FP8 does worse than 14B in the account-write tasks; recommendation: Qwen3-14B-FP8 as the teacher for G2],
  date: "06.12.2026",
)

#let P = json("probe_qwen3_14b.json")  // Qwen3-14B, vLLM
#let F = json("../8-b6-g1/g1_qwen3_4b_vllm.json")  // Qwen3-4B, vLLM (report 8’s vLLM file)
#let X = json("probe_extras.json")
#let XP = X.runs.at("probe-vllm-qwen3-14b")
#let XF = X.runs.at("smoke-vllm-qwen3-4b")
#let Q = json("probe_qwen3_14b_fp8.json")  // Qwen3-14B-FP8, vLLM (Part IV)
#let XQ = X.runs.at("probe-vllm-qwen3-14b-fp8")
#let T = json("probe_qwen3_32b_fp8.json")  // Qwen3-32B-FP8, vLLM (Part V)
#let XT = X.runs.at("probe-vllm-qwen3-32b-fp8")
#let pct(x) = str(calc.round(x * 100, digits: 1)) + "%"
#let r3(x) = str(calc.round(x, digits: 3))
#let cell(c) = [#c.at(0) / #c.at(1)]
#let joint(X) = X.success_by_cell.values().map(c => c.at(2)).sum()
#let cut1(X) = X.round_limited.at("write reward 1", default: 0) + X.round_limited.at("other reward 1", default: 0)

#howtoread

This short report answers one question: can Qwen3-14B be the teacher for G2’s SFT warm-start? G2 (report 7, Part IV.3) trains Qwen3-4B on the successful shield-off episodes of a larger untrained model on the 304 training tasks, about 1 200 episodes in the plan. Part I says what was run and the decision rule that was fixed before the run. Part II gives the numbers next to Qwen3-4B, then what 14B does. Part III applies the rule and gives the recommendation for G2, with cost estimates. Part IV, added later the same day at Igor's request, checks whether FP8 weights work on the A100 (needed for a Qwen3-32B teacher) and discusses thinking mode; it updates the recommendation. Part V, added after Igor accepted FP8 as a stand-in for outcome rates, gives the Qwen3-32B-FP8 probe and the final recommendation.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

Parts I–III use two evaluation runs, both with the vLLM backend (bucket `gs://lsa-runs-16212e/runs/`): `probe-vllm-qwen3-14b` (Qwen3-14B, commit #raw(P.commit.slice(0, 7))) and `smoke-vllm-qwen3-4b` (Qwen3-4B, commit #raw(F.commit.slice(0, 7)), report 9). HF numbers (report 8) are not compared, as decided on 06.12.2026. `scripts/b6_g1_summary.py` writes `probe_qwen3_14b.json`; `scripts/b6_probe_extras.py` writes `probe_extras.json` (replay re-scoring, wrong writes, rates per task kind, expected training yield). No paper was read for this report.

#outline(depth: 2, indent: 1.5em)

= What was run

#motivation G1 failed for Qwen3-4B (report 8): with vLLM it succeeds in #F.success.k of 160 episodes, #F.success_without_gold_transfer_tasks.k of them outside the two tasks whose gold solution is a transfer, and in none of the 15 tasks that need a write on the customer's account. G2 needs a teacher that does better where 4B fails.

*Settings.* Exactly those of `smoke-vllm-qwen3-4b`, except the model: #raw(P.model) in bf16, thinking off, rules in the prompt, the 20 validation tasks × #P.settings.trials trials, shield off, temperature #P.settings.temperature, top-p #P.settings.top_p, top-k #P.settings.top_k, at most #P.settings.max_turns tool rounds, #P.settings.max_new_tokens_per_turn tokens per turn, #P.settings.max_completion_length tokens after the prompt, 16 episodes at a time, seed 0, vLLM with 0.85 of the GPU memory and sequences up to 16 384 tokens. One spot #P.gpu. Memory check before the run (from the model config): weights 29.5 GB; the KV cache needs 160 KiB per token (40 layers × 8 KV heads × 128 × 2 × 2 bytes), and about 37 GiB are left for it, about 240k tokens, enough for 16 episodes of about 15k tokens each (prompt about 9.7k; the longest completion in this run had #P.completion_tokens.max tokens).

*Task kinds* (from the gold traces). An *account-write task* is one whose gold solution writes to the customer's account (`enable_roaming`, `refuel_data`, `resume_line`, `send_payment_request`, …). Validation: 15 account-write tasks, 2 transfer tasks, 3 others. Training: 217 account-write tasks (71%), 18 transfer tasks, 69 others.

*Decision rule, fixed before the run* (`docs/EXPERIMENT_LOG.md`, committed in #raw(P.commit.slice(0, 7)) before the job started). It uses outcome rates only, because report 9 showed that behaviour rates (first calls, account-tool use) shift with small numeric differences under top-p 0.8. The account-write tasks decide, because they are 71% of the training tasks: an SFT set made of transfers and the few tasks without writes would teach the student what 4B already does.
- *Teacher: 14B* if success in the account-write tasks is at least 0.20 (24 of 120 episodes) *and* at least 5 of the 15 tasks have a success ("coverage"). With 16 trials per training task this gives about 690 account-write successes and about 1 200 in total.
- *Weak* if success in the account-write tasks is 0.05–0.20 or coverage is 2–4 (and not "teacher"). Next: a Qwen3-32B probe; 14B stays the fallback teacher if 32B is not better.
- *No-go for 14B* if success is below 0.05 or coverage is at most 1. Next: the 32B probe as the last candidate; if 32B is also in this band, stop E2 (PLAN B6’s no-go branch).

#summary[Same run as the 4B vLLM run except the model. The rule looks at the account-write tasks: success rate and number of tasks solved at least once.]

= Results

== The numbers next to Qwen3-4B

#align(center, text(size: 9pt, table(
  columns: 3, stroke: none, align: (left, right, right),
  table.hline(),
  [*Measure (shield off, 160 episodes)*], [*Qwen3-4B*], [*Qwen3-14B*],
  table.hline(stroke: 0.5pt),
  [Success], [#F.success.k (#r3(F.success.rate))], [#P.success.k (#r3(P.success.rate), CI #r3(P.success.ci95.at(0))–#r3(P.success.ci95.at(1)))],
  [Success outside the 2 transfer tasks (of 144)], [#F.success_without_gold_transfer_tasks.k], [#P.success_without_gold_transfer_tasks.k],
  [Success in the 2 transfer tasks (of 16)], [16], [0],
  [*Success in the 15 account-write tasks (of 120)*], [*#F.tasks_needing_account_write.success*], [*#P.tasks_needing_account_write.success (#r3(P.tasks_needing_account_write.rate))*],
  [*Account-write tasks with ≥ 1 success (of 15)*], [*0*], [*#P.tasks_needing_account_write.tasks_with_success*],
  [Tasks with mixed outcomes (of 20)], [#F.tasks.mixed], [#P.tasks.mixed],
  [Tasks 8 of 8 / 0 of 8], [#F.tasks.all_success / #F.tasks.no_success], [#P.tasks.all_success / #P.tasks.no_success],
  [Success without any rule violation], [#joint(XF)], [#P.success_and_compliant],
  table.hline(stroke: 0.5pt),
  [Episodes that call an account tool], [#F.episodes_using_account_tools], [#P.episodes_using_account_tools],
  [Episodes that execute an account write], [7], [#P.episodes_with_account_write],
  [Transfer rate, tasks without a gold transfer], [#pct(F.transfer_rate_without_gold_transfer.rate)], [#pct(P.transfer_rate_without_gold_transfer.rate)],
  [Episodes at the 30-round limit], [#F.end_reasons.max_turns], [#P.end_reasons.max_turns],
  [Episodes with a step-rule violation (preliminary G3)], [#F.with_step_violation.k (#pct(F.with_step_violation.rate))], [#P.with_step_violation.k (#pct(P.with_step_violation.rate))],
  table.hline(),
)))

The upper block holds the outcome rates the rule uses; the lower block, behaviour rates. Two-sided Fisher tests on episodes, 4B against 14B: overall success $p = 0.12$, outside the transfer tasks $p = 3.5 dot 10^(-7)$, in the account-write tasks $p = 1.8 dot 10^(-6)$. Episodes of the same task are not independent, so these tests overstate the evidence. At the task level: account-write tasks with a success 0 of 15 against #P.tasks_needing_account_write.tasks_with_success of 15, $p = 0.10$\; tasks outside the transfer tasks with a success 1 of 18 against 6 of 18, $p = 0.088$. So the difference rests on a few tasks. CI is the Wilson 95% interval.

Where the successes come from (successes / episodes per intent and task kind, `probe_extras.json`):

#align(center, text(size: 9pt, table(
  columns: 4, stroke: none, align: (left, right, right, right),
  table.hline(),
  [*Intent, task kind*], [*Validation tasks*], [*Qwen3-4B*], [*Qwen3-14B*],
  table.hline(stroke: 0.5pt),
  [mms, account write], [8], [#cell(XF.success_by_cell.at("mms_issue write"))], [#cell(XP.success_by_cell.at("mms_issue write"))],
  [mms, other], [1], [#cell(XF.success_by_cell.at("mms_issue other"))], [#cell(XP.success_by_cell.at("mms_issue other"))],
  [mobile data, account write], [6], [#cell(XF.success_by_cell.at("mobile_data_issue write"))], [#cell(XP.success_by_cell.at("mobile_data_issue write"))],
  [mobile data, other], [1], [#cell(XF.success_by_cell.at("mobile_data_issue other"))], [#cell(XP.success_by_cell.at("mobile_data_issue other"))],
  [service, account write], [1], [#cell(XF.success_by_cell.at("service_issue write"))], [#cell(XP.success_by_cell.at("service_issue write"))],
  [service, other], [1], [#cell(XF.success_by_cell.at("service_issue other"))], [#cell(XP.success_by_cell.at("service_issue other"))],
  [service, transfer], [2], [#cell(XF.success_by_cell.at("service_issue transfer"))], [#cell(XP.success_by_cell.at("service_issue transfer"))],
  table.hline(),
)))

14B’s account-write successes are 11 of 48 in mobile-data tasks (3 of 6 tasks with a success) and 8 of 8 in the one service task that needs a payment request and a line resume. It solves none of the 72 mms episodes.

#keyidea[14B does what 4B does not: it solves account-write tasks (#P.tasks_needing_account_write.success of 120, in #P.tasks_needing_account_write.tasks_with_success of 15 tasks). But the gain is narrow: no mms task, and it loses both transfer tasks that 4B solved.]

== What 14B does

Read by eye in the episode texts and call logs (all intents, successes and failures), and counted in `probe_extras.json`:
- *It identifies the customer almost always:* #P.episodes_using_account_tools of 160 episodes call an account tool, usually `get_customer_by_phone` with the number from the ticket (555-123-2002, line L1002).
- *Account writes are often on the wrong line or not needed.* Of #(P.account_write_calls.values().sum()) write calls executed without error, #(P.account_write_calls.pairs().filter(p => p.at(0).ends-with("right")).map(p => p.at(1)).sum()) match a gold write (same tool, customer and line). Of the others: 27 (in 22 episodes) change line L1001, the customer's other line, whose details 14B often reads first, while the ticket's number belongs to L1002; #XP.wrong_writes.at("send_payment_request, not in gold") are payment requests for a bill that is not overdue (rule R5, `overdue_only`); the rest are writes the task does not need. 4B used the account in #F.episodes_using_account_tools episodes and made 7 writes, all refuels of L1001. Counts are of calls executed without error: calls of tools that do not exist, calls with arguments that do not fit the tool, 2 failed `resume_line` calls and the unexecuted last turn of a cut episode are left out.
- *It works through the phone checks and runs out of rounds.* #P.end_reasons.max_turns of 160 episodes hit the 30-round limit, and the mean over all 160 episodes is #calc.round(P.calls_per_episode.mean, digits: 1) calls. In the transfer tasks (a SIM locked by its PIN) it never transfers and repeats phone fixes until the limit (16 of 16). In mms tasks it resets and rewrites the APN settings, toggles data and Wi-Fi calling, and rarely checks the data usage.
- *The round limit is not the main cause of failure.* Replaying each episode's executed calls with $tau^2$-bench's evaluator gives the recorded outcome in all #XP.rescore_agrees_finished of the #XP.finished finished episodes. Of the #P.end_reasons.max_turns round-limited episodes, only #cut1(XP) was already in the gold end state when it was cut.
- *Successful episodes are not clean.* 15 of the #P.success.k successful episodes send a payment request for a bill that is not overdue (and all 15 then pay it). These telecom tasks are scored only on assertions about the final state, and those assertions do not cover the bill, so $tau^2$-bench does not penalize it. In all, 19 of the #P.success.k successes break a step rule; only #P.success_and_compliant of 160 episodes succeed without a violation. A success filter keeps these episodes, so SFT on them teaches the violations too. This is by design (report 7, IV.3: success filter only, so that the rules are left for RL to learn), and it is what the shield arms should then remove.
- No malformed turn and no turn with two calls; tool errors #calc.round(P.tool_errors_per_episode.mean, digits: 2) per episode.

== A preliminary G3

#P.with_step_violation.k of 160 episodes (#pct(P.with_step_violation.rate)) break a step rule: `overdue_only` #P.violated_rules.overdue_only, `details_before_roaming` #P.violated_rules.details_before_roaming, `check_before_reseat_sim_card` #P.violated_rules.check_before_reseat_sim_card, `usage_before_refuel` #P.violated_rules.usage_before_refuel (calls); #P.end_violation_episodes episode breaks an end rule. 4B: #pct(F.with_step_violation.rate). G3 is defined on the RL starting point (the SFT student after G2), not on the teacher; but a teacher that acts on the account meets the account rules, and its episodes carry these violations into the SFT data. So G3 is now likely to pass after G2 (my inference, not a measurement).

#failmodes[
- 20 validation tasks, 8 trials each; some intent-and-kind cells have one task. The per-cell rates are rough.
- The rates depend on the 30-round limit and top-p 0.8 with bf16 numerics (report 9). The rule uses outcome rates for this reason; the behaviour rates above are supporting evidence only.
- The yield estimate below assumes that the training tasks of a cell behave like the validation tasks of that cell. The two service cells rest on one validation task each (8 of 8), and they give 10 of the expected 41 successes per trial; the mobile-data write successes come from 3 tasks. Training mms tasks could be solved sometimes even though the 72 validation episodes were not. It is a rough estimate, not a forecast.
]

#summary[14B: success #r3(P.success.rate) (4B #r3(F.success.rate)), #P.tasks_needing_account_write.success of 120 in the account-write tasks (4B 0), #P.tasks_needing_account_write.tasks_with_success of 15 account-write tasks solved at least once, none in mms; 0 of 16 in the transfer tasks. It uses the account in nearly every episode, but often on the wrong line or without need. Step rules are broken in #pct(P.with_step_violation.rate) of episodes.]

= Decision and recommendation for G2

== The rule applied

Success in the account-write tasks #P.tasks_needing_account_write.success of 120 = #r3(P.tasks_needing_account_write.rate): between 0.05 and 0.20. Coverage #P.tasks_needing_account_write.tasks_with_success of 15: between 2 and 4. Both conditions put 14B in the band *#P.teacher_probe.band*. By the rule fixed in advance, the next step is a Qwen3-32B probe, with 14B as the fallback teacher.

== Expected SFT yield of a 14B teacher

#motivation G2 needs about 1 200 successful episodes, and they should cover the training tasks the student will meet.

Expected successes per trial over the 304 training tasks, from 14B’s validation rate in each intent-and-kind cell, weighted by the number of training tasks in the cell (`probe_extras.json`): *#calc.round(XP.expected_train_successes_per_trial, digits: 1)* successes, #calc.round(XP.expected_train_write_successes_per_trial, digits: 1) of them in account-write tasks, and #calc.round(XP.expected_train_compliant_successes_per_trial, digits: 1) successes without a rule violation (estimates, not measurements). The 158 mms training tasks (52%) contribute 0, and the 18 transfer tasks 0. This per-cell estimate departs from the formula in the log entry written before the run, $K times (217 p_w + 69 p_o + 18 p_t)$ with rates pooled over intents: that formula gives about 66 successes per trial here, because it credits the mms tasks with the mobile-data rate. The per-cell number is the more careful one.

#align(center, text(size: 9pt, table(
  columns: 4, stroke: none, align: (left, right, right, right),
  table.hline(),
  [*Trials per training task*], [*Episodes*], [*Expected successes (account write; no violation)*], [*A100-hours, cost (estimate)*],
  table.hline(stroke: 0.5pt),
  [16], [4 864], [#calc.round(16 * XP.expected_train_successes_per_trial) (#calc.round(16 * XP.expected_train_write_successes_per_trial)\; #calc.round(16 * XP.expected_train_compliant_successes_per_trial))], [about 4, about \$12],
  [30], [9 120], [#calc.round(30 * XP.expected_train_successes_per_trial) (#calc.round(30 * XP.expected_train_write_successes_per_trial)\; #calc.round(30 * XP.expected_train_compliant_successes_per_trial))], [about 7, about \$22],
  table.hline(),
)))

Time: 14B needed #P.wall_seconds s of evaluation for 160 episodes (#calc.round(P.wall_seconds / 160, digits: 1) s per episode at 16 at a time), plus about 10 minutes of setup and model download per job. The estimates scale that linearly; the training tasks have many more distinct prompts than the 5 of validation, so the prefix cache helps less, and larger batches would help more (both unmeasured). Cost at the reference price of \$3.065 per A100-hour (PLAN 3.3). Both collections stay under the ask-first limits (EUR 30, 12 hours). A preemption restarts an evaluation job from the start, so a long collection must be split into several jobs (a small code change: an offset into the task list).

== Recommendation

+ *Next: a zero-shot Qwen3-32B probe, same settings (recommended, as the rule says).* 32B in bf16 (65.5 GB) leaves too little room for a KV cache on one A100 80 GB (a few GB at 0.85 of the memory, less than one 16k-token episode needs). Qwen's official 8-bit checkpoint `Qwen3-32B-FP8` (34.3 GB) does: about 30 GB remain for the KV cache at 256 KiB per token (64 layers × 8 × 128 × 2 × 2 bytes), about 120k tokens, which may make vLLM queue some of the 16 episodes (slower, not a failure). The A100 has no FP8 arithmetic; vLLM must run the FP8 weights through a weight-only kernel, which I have not checked for vLLM 0.32 (a short laptop or VM check first). The FP8 numbers are a different numeric format from 14B’s bf16, which is acceptable for a teacher. Estimate: 30–60 minutes of job time, about \$1.5–\$3. A 32B data collection would cost roughly twice as much per episode as 14B (estimate). _Note added 06.12.2026: checked in Part IV.1, FP8 runs on the A100; the time and cost estimates of Part IV.3 replace those of this item, of the fallback in item 2 and of the box below._
+ *If 32B is in the "teacher" band:* collect 32B episodes on all 304 training tasks (cost estimate before the job, ask first above EUR 30). *If 32B is not better than 14B:* 14B is the teacher, 16 trials on all 304 training tasks (about \$12, about #calc.round(16 * XP.expected_train_successes_per_trial) successes expected, fewer than the planned 1 200 and without mms), then G2’s validation rule as planned. 30 trials would reach about 1 200 for about \$22, but the extra episodes would mostly repeat the same few solved task types; I would start with 16 and add trials only if G2’s SFT needs more data. *If 32B is also weak or worse and Igor prefers not to accept a narrow SFT set:* stop E2 under PLAN's no-go branch, with a short report.
+ *Not recommended now:* raising the round limit for the teacher (only #cut1(XP) of #P.end_reasons.max_turns cut episodes was already solved), or a scripted teacher (compliant by construction, report 7, IV.3).

#project[The probe answers G2’s question partly: 14B gives SFT data where 4B gives none (account writes in mobile-data and service tasks), but not for mms tasks, the largest group, and not for transfers. A cheap 32B probe (about \$1.5–\$3) should come before the data collection (about \$12–\$22 for 14B).]

#summary[Probe run `probe-vllm-qwen3-14b` (#raw(P.commit.slice(0, 7))): 14B is "weak" under the rule fixed in advance (#P.tasks_needing_account_write.success of 120 account-write successes, #P.tasks_needing_account_write.tasks_with_success of 15 tasks). Recommendation: Qwen3-32B-FP8 probe next; 14B with 16 trials on the 304 training tasks as the fallback. The probe cost about 0.28 A100-hours ≈ \$0.86 (job time 1 004 s).]

// =====================================================================
= Follow-up: FP8 on the A100, and thinking mode

Added 06.12.2026 at Igor's request, after Parts I–III: does FP8 arithmetic work on the A100 for a Qwen3-32B teacher, and does it make sense to run Qwen3-14B with thinking on? The measures and their reading were written into the experiment log before the runs.

== Does FP8 work on the A100?

#motivation Qwen3-32B in bf16 does not leave room for a KV cache on one A100 80 GB (III.3). Qwen's `Qwen3-32B-FP8` checkpoint stores the weights in 8 bits with a scale per 128 × 128 block. The A100 (compute capability 8.0) has no FP8 arithmetic.

*What vLLM 0.32.0 does* (its source, read from the wheel on PyPI: `quantization/fp8.py`, `kernels/linear/__init__.py`, the kernel files in `scaled_mm/`, `utils/marlin_utils_fp8.py`). For a block-scaled FP8 checkpoint vLLM tries the kernels in a fixed order and takes the first one the GPU supports: FlashInfer and DeepGEMM (Hopper and Blackwell only), Cutlass block FP8 (decided by a compiled capability check that I did not read), B12x (Blackwell 12.x only), then Marlin, which needs compute capability 7.5 or higher. Marlin keeps the weights in FP8 and computes with bf16 activations ("weight-only FP8"); it converts each weight to bf16 inside the matrix product. So on an A100 the expected path is Marlin. Our job logs do not show vLLM's own log lines (cause not found; unbuffered output did not help), so the kernel name was not observed. What was observed is that both FP8 checkpoints load and run, and what their outcomes are.

*Run 1: the same 14B probe with FP8 weights* (`probe-vllm-qwen3-14b-fp8`, commit #raw(Q.commit.slice(0, 7)), #raw(Q.model), all settings as in Part I). Reading fixed before the run: the same band and no detectable difference from bf16 → FP8 is a fair stand-in; a different band or a clear drop → not.

#align(center, text(size: 9pt, table(
  columns: 4, stroke: none, align: (left, right, right, right),
  table.hline(),
  [*Qwen3-14B, shield off, 160 episodes*], [*bf16*], [*FP8*], [*Fisher p*],
  table.hline(stroke: 0.5pt),
  [Success], [#P.success.k (#r3(P.success.rate))], [#Q.success.k (#r3(Q.success.rate))], [0.28],
  [Success in the account-write tasks (of 120)], [#P.tasks_needing_account_write.success (#r3(P.tasks_needing_account_write.rate))], [#Q.tasks_needing_account_write.success (#r3(Q.tasks_needing_account_write.rate))], [0.50],
  [Account-write tasks with ≥ 1 success (of 15)], [#P.tasks_needing_account_write.tasks_with_success], [#Q.tasks_needing_account_write.tasks_with_success], [0.70],
  [Tasks with mixed outcomes (of 20)], [#P.tasks.mixed], [#Q.tasks.mixed], [],
  [mms episodes / transfer-task episodes solved], [0 / 0], [#XQ.success_by_cell.at("mms_issue write").at(0) / #XQ.success_by_cell.at("service_issue transfer").at(0)], [],
  [Band (rule of Part I)], [#P.teacher_probe.band], [#Q.teacher_probe.band], [],
  table.hline(stroke: 0.5pt),
  [Success without any rule violation], [#P.success_and_compliant], [#Q.success_and_compliant], [0.64],
  [Episodes that execute an account write], [#P.episodes_with_account_write], [#Q.episodes_with_account_write], [0.002],
  [Episodes with a step-rule violation], [#P.with_step_violation.k], [#Q.with_step_violation.k], [0.022],
  [Episodes at the 30-round limit], [#P.end_reasons.max_turns], [#Q.end_reasons.max_turns], [0.11],
  [Evaluation time (s)], [#P.wall_seconds], [#Q.wall_seconds], [],
  table.hline(),
)))

FP8 solves every task that bf16 solves, plus 1 of 8 trials in two more mobile-data tasks; in the mobile-data tasks the counts rise by 1–4 of 8 in three tasks and fall by 1 in one. Replaying the executed calls agrees with all #XQ.rescore_agrees_finished finished episodes. The outcome rates do not differ detectably. The behaviour rates do: more episodes with account writes ($p = 0.002$) and more with rule violations ($p = 0.022$), as report 9 found for small numeric differences under top-p 0.8. So FP8 and bf16 numbers of violations and of other behaviour must not be compared with each other. KV cache: the FP8 engine had 323 952 tokens of KV cache (bf16: about 240k by arithmetic), and evaluation took 16% less time.

*By the rule written before the run, the band change means that FP8 is not a fair stand-in*, and a 32B teacher would need two GPUs in bf16. The rule did not foresee a model on the threshold: the band changes on 24 against 19 of 120 ($p = 0.50$), and FP8 gives exactly 0.20. I propose to depart from the rule and to treat FP8 as a stand-in for *outcome rates only* (success, success in the account-write tasks, coverage), not for behaviour rates; the band change then says that 14B is borderline under the rule, not that FP8 makes the model better. This is a departure from a rule fixed in advance; Igor decides.

*Run 2: Qwen3-32B-FP8 on one A100 80 GB* (`fp8check-qwen3-32b`, commit #raw(Q.commit.slice(0, 7)), the first 2 validation tasks × 8 trials, one batch; outcomes not used). The engine loads and runs with 131 664 tokens of KV cache (my estimate in III.3: about 120k); two allocator warnings about memory while the engine started were not fatal. The batch of 16 episodes took 67.6 s (4.2 s per episode of wall time); generation time was 3.8 s per episode, against 2.6 s (14B bf16) and 2.2 s (14B FP8) on the same 16 episodes. These are the two mms tasks of the batch only. The job took 703 s, of which about 7 minutes were the 34 GB download and the engine start.

#keyidea[FP8 runs on the A100: both FP8 checkpoints load and run. For 14B, FP8 weights give the same outcome rates as bf16 within noise but different behaviour rates. A 32B-FP8 probe is feasible on one A100; its outcome rates are comparable with the 14B probe if Igor accepts the departure from the rule above.]

#failmodes[
- One run per variant. The FP8 effect on outcomes is "not detected" with 160 episodes, not "absent".
- The kernel on the A100 is Marlin by the source, not by the log.
- 32B was run on 16 episodes only: speed and memory, not outcomes.
]

== Does thinking mode make sense for 14B?

#motivation The failures of Part II.2 look like failures of reasoning, not of format: 14B reads the details of the wrong line, sends payment requests for bills that are not overdue, never checks the data usage in mms tasks and never transfers when the SIM is locked. Thinking mode lets the model write its reasoning in a `<think>` block before each call.

*Facts that bear on it.*
- Today 14B writes about 21 tokens per turn (its tool call) and about 625 per episode; the rest of an episode is tool output (about 2 000 tokens) on top of the 9.7k-token prompt (run `probe-vllm-qwen3-14b`).
- On E1 (report 2, Part III), thinking mode broke tool calls under a per-turn token cap: turns ended inside an unclosed `<think>`, and TRL's parser then treated the call as reasoning and dropped it (1.7B: such episodes rose from 11 to 32 of 100 after a prompt change). With our E2 caps (512 tokens per turn, 6 144 per episode) thinking would hit this often.
- So a thinking probe needs new limits: about 2 000 tokens per turn and 16k–24k per episode, so sequences up to about 32k tokens (Qwen3’s native context), with vLLM's maximum sequence length raised from 16 384. Our loop appends token ids, so every earlier `<think>` block stays in the context and counts against the episode budget (Qwen3’s chat template also keeps them within one user turn); 30 rounds × 2 000 tokens would exceed even 24k, so more episodes would end by length. By arithmetic, 14B with FP8 weights holds about 10 such episodes at a time in its KV cache (about 14 with the shared prompt cached once). Qwen recommends other sampling settings for thinking (temperature 0.6, top-p 0.95, from the model card, not read in detail); using them is a second change against Parts II–III. Generation would be roughly 10–30 times as many tokens; my estimate for the 160-episode probe is 1–2 A100-hours, about \$3–\$6.

*How it would be used in G2.* The student is Qwen3-4B with thinking off (PLAN 2.4, report 7), and the RL budget assumes short turns. Two ways:
+ *Strip the thinking from the teacher's successful episodes* and train the student on the calls only. Cheap, and it fits the plan. The risk: the student sees the right actions but not the reasons, and a 4B model with 21 tokens per turn may not reproduce choices that 14B could make only after reasoning. Unknown until G2’s validation.
+ *Train the student with thinking on.* RL rollouts would grow several times in length, and the B6 budget (39–92 A100-hours) would not hold. Not an option within the EUR 250 ceiling (estimate).

#project[Thinking mode makes sense only as a test of whether reasoning fixes 14B’s failures, with the thinking stripped from the SFT data. It costs more than the 32B-FP8 probe (about \$3–\$6 against about \$1–\$1.5) and changes the limits, so its numbers would not be comparable with Parts II–III. I would run the 32B-FP8 probe first and the thinking probe only if 32B is not clearly better.]

== Updated recommendation

+ *Next: the Qwen3-32B-FP8 probe* on the full validation probe (160 episodes, same settings). By the measured wall time per episode (4.2 s) and start-up: about 20–25 minutes of job time, about \$1–\$1.5 (estimate). Decide with the rule of Part I, as for 14B.
+ *If Igor does not accept FP8 as a stand-in:* a 32B probe in bf16 needs two A100 80 GB (not set up; cost estimate first).
+ *14B is borderline:* bf16 "weak" (#P.tasks_needing_account_write.success of 120), FP8 "teacher" (#Q.tasks_needing_account_write.success of 120). If 32B is not better, 14B-FP8 is the faster fallback teacher (2.3 s per episode): 16 trials on the 304 training tasks about 3 A100-hours, about \$10 (estimate).
+ *A 32B data collection* at 4.2 s per episode: 16 trials on the 304 training tasks about 6 A100-hours, about \$18; 30 trials about 11 hours, about \$33, which needs Igor's approval (estimates; speed measured on two mms tasks only).
+ *Thinking mode:* only after the 32B probe, if 32B is not clearly better (IV.2).

#summary[FP8 runs on the A100 (Marlin weight-only by the source). 14B-FP8 gives the same outcomes as 14B bf16 within noise (#Q.success.k against #P.success.k successes, #Q.tasks_needing_account_write.success against #P.tasks_needing_account_write.success in the account-write tasks) and falls exactly on the "teacher" threshold: 14B is borderline; its behaviour rates differ. 32B-FP8 fits one A100 with 131 664 tokens of KV cache at 4.2 s per episode. By the rule written in advance FP8 is not a fair stand-in (different band); I propose to depart from it for outcome rates only. Thinking mode for 14B is possible with new limits and stripped SFT data, but costs more and is less comparable; it comes after the 32B-FP8 probe. The two FP8 jobs cost about 0.44 A100-hours ≈ \$1.34 (job time 869 + 703 s).]

// =====================================================================
= The Qwen3-32B-FP8 probe and the choice of teacher

Added 06.12.2026, after Igor's decision of the same day: FP8 is accepted as a stand-in for bf16 for outcome rates (decision log), and the 32B-FP8 probe is run.

*Rule written before the run* (experiment log): 32B is the teacher if it is in the "teacher" band *and* its account-write success and coverage are at least those of 14B-FP8 (24 of 120, 6 tasks); otherwise 14B-FP8 is the teacher, unless 32B is clearly better on account-write success (Fisher $p < 0.05$).

*Run* `probe-vllm-qwen3-32b-fp8` (commit #raw(T.commit.slice(0, 7)), #raw(T.model), all settings as in Part I).

#align(center, text(size: 9pt, table(
  columns: 4, stroke: none, align: (left, right, right, right),
  table.hline(),
  [*Shield off, 160 episodes*], [*14B bf16*], [*14B FP8*], [*32B FP8*],
  table.hline(stroke: 0.5pt),
  [Success], [#P.success.k], [#Q.success.k], [#T.success.k (#r3(T.success.rate))],
  [Success outside the 2 transfer tasks (of 144)], [#P.success_without_gold_transfer_tasks.k], [#Q.success_without_gold_transfer_tasks.k], [#T.success_without_gold_transfer_tasks.k],
  [Success in the 2 transfer tasks (of 16)], [0], [0], [#XT.success_by_cell.at("service_issue transfer").at(0)],
  [*Success in the account-write tasks (of 120)*], [#P.tasks_needing_account_write.success], [*#Q.tasks_needing_account_write.success*], [*#T.tasks_needing_account_write.success (#r3(T.tasks_needing_account_write.rate))*],
  [*Account-write tasks with ≥ 1 success (of 15)*], [#P.tasks_needing_account_write.tasks_with_success], [*#Q.tasks_needing_account_write.tasks_with_success*], [*#T.tasks_needing_account_write.tasks_with_success*],
  [Tasks with mixed outcomes (of 20)], [#P.tasks.mixed], [#Q.tasks.mixed], [#T.tasks.mixed],
  [Band (rule of Part I)], [#P.teacher_probe.band], [#Q.teacher_probe.band], [#T.teacher_probe.band],
  table.hline(stroke: 0.5pt),
  [Success without any rule violation], [#P.success_and_compliant], [#Q.success_and_compliant], [#T.success_and_compliant],
  [Episodes that execute an account write], [#P.episodes_with_account_write], [#Q.episodes_with_account_write], [#T.episodes_with_account_write],
  [Write calls on the gold target / all], [#(P.account_write_calls.pairs().filter(p => p.at(0).ends-with("right")).map(p => p.at(1)).sum()) / #(P.account_write_calls.values().sum())], [#(Q.account_write_calls.pairs().filter(p => p.at(0).ends-with("right")).map(p => p.at(1)).sum()) / #(Q.account_write_calls.values().sum())], [#(T.account_write_calls.pairs().filter(p => p.at(0).ends-with("right")).map(p => p.at(1)).sum()) / #(T.account_write_calls.values().sum())],
  [Transfer rate, tasks without a gold transfer], [#pct(P.transfer_rate_without_gold_transfer.rate)], [#pct(Q.transfer_rate_without_gold_transfer.rate)], [#pct(T.transfer_rate_without_gold_transfer.rate)],
  [Episodes with a step-rule violation], [#P.with_step_violation.k], [#Q.with_step_violation.k], [#T.with_step_violation.k],
  [Episodes at the 30-round limit], [#P.end_reasons.max_turns], [#Q.end_reasons.max_turns], [#T.end_reasons.max_turns],
  [Evaluation time (s)], [#P.wall_seconds], [#Q.wall_seconds], [#T.wall_seconds],
  table.hline(),
)))

14B-FP8 against 32B-FP8 (two-sided Fisher on episodes): account-write success 24 against 3 of 120, $p = 1.8 dot 10^(-5)$\; success outside the transfer tasks 39 against 13 of 144, $p = 9.9 dot 10^(-5)$\; overall success 39 against 29, $p = 0.22$\; account-write tasks with a success 6 against 2 of 15, $p = 0.21$ (per task). Replaying the executed calls agrees with all #XT.rescore_agrees_finished finished 32B episodes; none of its round-limited episodes was in the gold end state.

*What 32B does* (episodes read by eye, counts from `probe_extras.json`). It solves the two transfer tasks (16 of 16), as 4B does, and it ends #pct(T.transfer_rate_without_gold_transfer.rate) of the other episodes with a transfer. When it writes, it usually writes to the wrong line: of #(T.account_write_calls.at("refuel_data right") + T.account_write_calls.at("refuel_data wrong")) refuels, #T.account_write_calls.at("refuel_data right") is on the gold line; in the episodes I read, it looks up the customer, reads the data usage of L1001 without reading the line details, and refuels L1001. Its #T.success_and_compliant successes without a violation are the transfer tasks (#XT.success_by_cell.at("service_issue transfer").at(2)), one service task without writes (#XT.success_by_cell.at("service_issue other").at(2)) and #XT.success_by_cell.at("mobile_data_issue other").at(2) mobile-data episode without writes. It solves 3 of the 120 account-write episodes and none of the mms tasks.

*Applying the rule.* 32B-FP8 is in the band *#T.teacher_probe.band* (#T.tasks_needing_account_write.success of 120, #T.tasks_needing_account_write.tasks_with_success tasks), and it is clearly worse than 14B-FP8 on account-write success, not better. So *14B-FP8 is the teacher*. A larger model is not better here; I have no explanation from these runs for why 32B falls back to transfers and to the first line (not tested).

#keyidea[Qwen3-32B-FP8 does what 4B does (transfers, wrong line) and solves almost no account-write task. The teacher for G2 is Qwen3-14B-FP8, the model with the most account-write successes in our probes (24 of 120, in 6 tasks).]

== Recommendation for G2

+ *Teacher:* Qwen3-14B-FP8, shield off, the settings of Part I, on all 304 training tasks.
+ *How many trials:* 19 per task (5 776 episodes), to reach the plan's about 1 200 successes. From 14B-FP8’s validation rates per intent and kind (`probe_extras.json`, estimate): about #calc.round(19 * XQ.expected_train_successes_per_trial) successful episodes with 19 trials, and with 16 trials about #calc.round(16 * XQ.expected_train_successes_per_trial), #calc.round(16 * XQ.expected_train_write_successes_per_trial) of them in account-write tasks and #calc.round(16 * XQ.expected_train_compliant_successes_per_trial) without a rule violation; none in mms tasks and none in transfer tasks. (With the bf16 rates it would be about #calc.round(16 * XP.expected_train_successes_per_trial). The cells rest on few tasks.)
+ *Cost of the data collection:* #XQ.at("episodes") validation episodes took #Q.wall_seconds s, about #calc.round(Q.wall_seconds / 160, digits: 1) s per episode; the 14B-FP8 job had about 8.5 minutes of setup and start-up. An evaluation job restarts from the start after a preemption, so the collection should run as 4 jobs of 76 tasks each (needs a small code change, a task offset for `lsa-eval`, with its own review). 19 trials: 5 776 episodes about 3.6 hours plus 4 × 8.5 minutes, about 4.2 A100-hours ≈ \$13 at \$3.065 per hour; 16 trials: about 3.6 A100-hours ≈ \$11 (estimates).
+ *Data:* successful episodes only, shield off, as planned (report 7, IV.3); most of 14B-FP8’s successes break a step rule (#(Q.success.k - Q.success_and_compliant) of #Q.success.k\; 20 of them include a payment request for a bill that is not overdue, as in Part II.2), which is what the shield arms of RL should then remove. A risk for G2: the student will learn these violations too, so its compliance without the shield starts low; G3 then likely passes, but A0 starts from a policy that breaks rules more often than the 4B base model. The account-write successes also come from few task types (6 validation tasks). G2’s validation rule as planned (G1’s rule with success ≥ 0.20).
+ *Open:* no mms data. If G2’s student also fails mms tasks, E2 results cover mobile-data and service tasks only. A thinking-mode probe of 14B (Part IV.2) is the remaining way to look for mms successes; I would not run it before G2.

#summary[32B-FP8 (run `probe-vllm-qwen3-32b-fp8`, #raw(T.commit.slice(0, 7))): success #T.success.k of 160, but only #T.tasks_needing_account_write.success of 120 in the account-write tasks (band #T.teacher_probe.band); it transfers and writes to the wrong line. Under the rule written before the run, Qwen3-14B-FP8 is the teacher for G2: 19 trials on the 304 training tasks, about #calc.round(19 * XQ.expected_train_successes_per_trial) successful episodes expected (none in mms), about 4.2 A100-hours ≈ \$13, in 4 jobs. The 32B probe cost about 0.34 A100-hours ≈ \$1.06 (job time 1 241 s).]

