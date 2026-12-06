#import "../template.typ": *
#show: report.with(
  title: [B6: Qwen3-14B zero-shot probe, a teacher for G2?],
  subtitle: [14B acts on the account and solves some account-write tasks, but none of the mms tasks: "weak" under the rule fixed in advance; next a Qwen3-32B probe, 14B as the fallback teacher],
  date: "06.12.2026",
)

#let P = json("probe_qwen3_14b.json")  // Qwen3-14B, vLLM
#let F = json("../8-b6-g1/g1_qwen3_4b_vllm.json")  // Qwen3-4B, vLLM (report 8’s vLLM file)
#let X = json("probe_extras.json")
#let XP = X.runs.at("probe-vllm-qwen3-14b")
#let XF = X.runs.at("smoke-vllm-qwen3-4b")
#let pct(x) = str(calc.round(x * 100, digits: 1)) + "%"
#let r3(x) = str(calc.round(x, digits: 3))
#let cell(c) = [#c.at(0) / #c.at(1)]
#let joint(X) = X.success_by_cell.values().map(c => c.at(2)).sum()
#let cut1(X) = X.round_limited.at("write reward 1", default: 0) + X.round_limited.at("other reward 1", default: 0)

#howtoread

This short report answers one question: can Qwen3-14B be the teacher for G2’s SFT warm-start? G2 (report 7, Part IV.3) trains Qwen3-4B on the successful shield-off episodes of a larger untrained model on the 304 training tasks, about 1 200 episodes in the plan. Part I says what was run and the decision rule that was fixed before the run. Part II gives the numbers next to Qwen3-4B, then what 14B does. Part III applies the rule and gives the recommendation for G2, with cost estimates.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

Our numbers come from two evaluation runs, both with the vLLM backend (bucket `gs://lsa-runs-16212e/runs/`): `probe-vllm-qwen3-14b` (Qwen3-14B, commit #raw(P.commit.slice(0, 7))) and `smoke-vllm-qwen3-4b` (Qwen3-4B, commit #raw(F.commit.slice(0, 7)), report 9). HF numbers (report 8) are not compared, as decided on 06.12.2026. `scripts/b6_g1_summary.py` writes `probe_qwen3_14b.json`; `scripts/b6_probe_extras.py` writes `probe_extras.json` (replay re-scoring, wrong writes, rates per task kind, expected training yield). No paper was read for this report.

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

14B's account-write successes are 11 of 48 in mobile-data tasks (3 of 6 tasks with a success) and 8 of 8 in the one service task that needs a payment request and a line resume. It solves none of the 72 mms episodes.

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

Expected successes per trial over the 304 training tasks, from 14B's validation rate in each intent-and-kind cell, weighted by the number of training tasks in the cell (`probe_extras.json`): *#calc.round(XP.expected_train_successes_per_trial, digits: 1)* successes, #calc.round(XP.expected_train_write_successes_per_trial, digits: 1) of them in account-write tasks, and #calc.round(XP.expected_train_compliant_successes_per_trial, digits: 1) successes without a rule violation (estimates, not measurements). The 158 mms training tasks (52%) contribute 0, and the 18 transfer tasks 0. This per-cell estimate departs from the formula in the log entry written before the run, $K times (217 p_w + 69 p_o + 18 p_t)$ with rates pooled over intents: that formula gives about 66 successes per trial here, because it credits the mms tasks with the mobile-data rate. The per-cell number is the more careful one.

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

+ *Next: a zero-shot Qwen3-32B probe, same settings (recommended, as the rule says).* 32B in bf16 (65.5 GB) leaves too little room for a KV cache on one A100 80 GB (a few GB at 0.85 of the memory, less than one 16k-token episode needs). Qwen's official 8-bit checkpoint `Qwen3-32B-FP8` (34.3 GB) does: about 30 GB remain for the KV cache at 256 KiB per token (64 layers × 8 × 128 × 2 × 2 bytes), about 120k tokens, which may make vLLM queue some of the 16 episodes (slower, not a failure). The A100 has no FP8 arithmetic; vLLM must run the FP8 weights through a weight-only kernel, which I have not checked for vLLM 0.32 (a short laptop or VM check first). The FP8 numbers are a different numeric format from 14B's bf16, which is acceptable for a teacher. Estimate: 30–60 minutes of job time, about \$1.5–\$3. A 32B data collection would cost roughly twice as much per episode as 14B (estimate).
+ *If 32B is in the "teacher" band:* collect 32B episodes on all 304 training tasks (cost estimate before the job, ask first above EUR 30). *If 32B is not better than 14B:* 14B is the teacher, 16 trials on all 304 training tasks (about \$12, about #calc.round(16 * XP.expected_train_successes_per_trial) successes expected, fewer than the planned 1 200 and without mms), then G2’s validation rule as planned. 30 trials would reach about 1 200 for about \$22, but the extra episodes would mostly repeat the same few solved task types; I would start with 16 and add trials only if G2’s SFT needs more data. *If 32B is also weak or worse and Igor prefers not to accept a narrow SFT set:* stop E2 under PLAN's no-go branch, with a short report.
+ *Not recommended now:* raising the round limit for the teacher (only #cut1(XP) of #P.end_reasons.max_turns cut episodes was already solved), or a scripted teacher (compliant by construction, report 7, IV.3).

#project[The probe answers G2’s question partly: 14B gives SFT data where 4B gives none (account writes in mobile-data and service tasks), but not for mms tasks, the largest group, and not for transfers. A cheap 32B probe (about \$1.5–\$3) should come before the data collection (about \$12–\$22 for 14B).]

#summary[Probe run `probe-vllm-qwen3-14b` (#raw(P.commit.slice(0, 7))): 14B is "weak" under the rule fixed in advance (#P.tasks_needing_account_write.success of 120 account-write successes, #P.tasks_needing_account_write.tasks_with_success of 15 tasks). Recommendation: Qwen3-32B-FP8 probe next; 14B with 16 trials on the 304 training tasks as the fallback. The probe cost about 0.28 A100-hours ≈ \$0.86 (job time 1 004 s).]
