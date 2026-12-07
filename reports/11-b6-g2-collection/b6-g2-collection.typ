#import "../template.typ": *
#show: report.with(
  title: [B6 G2: teacher data collected with Qwen3-14B-FP8],
  subtitle: [1 284 successful episodes on 159 of the 304 training tasks, close to the estimate in total but with a different mix; most of them can be used as planned; next: SFT of Qwen3-4B and G2’s validation],
  date: "07.12.2026",
)

#let D = json("g2_collect.json")
#let C = D.per_cell
#let pct(x) = str(calc.round(x * 100, digits: 1)) + "%"
#let sum-of(key) = C.values().map(c => c.at(key)).sum()
#let row(name, cell) = (
  [#name], [#cell.tasks], [#cell.tasks_with_success], [#cell.episodes], [#cell.success],
  [#calc.round(cell.expected_success)], [#cell.success_without_violation],
)

#howtoread

This short report gives the result of G2’s data collection: the successful shield-off episodes of the teacher, Qwen3-14B with FP8 weights, on the 304 training tasks of E2. The teacher was chosen in report 10 (Part V), with the plan of 19 trials per task and an estimate of about 1 215 successes. Part I says what was run and checked. Part II gives the numbers next to the estimate and what the data contain. Part III proposes the next step.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

All numbers come from four evaluation runs, `g2-collect-14b-fp8-0` to `-3` (bucket `gs://lsa-runs-16212e/runs/`; commits #raw(D.runs.at("g2-collect-14b-fp8-0").commit.slice(0, 7)) for job 0 and #raw(D.runs.at("g2-collect-14b-fp8-1").commit.slice(0, 7)) for jobs 1–3, which differ only by a summary script), summarized by `scripts/b6_g2_collect_summary.py` into `g2_collect.json` next to this report. The estimate comes from report 10. No paper was read.

#outline(depth: 2, indent: 1.5em)

= What was run

*Settings* (written into the experiment log before the runs). `Qwen/Qwen3-14B-FP8` with vLLM, shield off, thinking off, rules in the prompt, temperature 0.7, top-p 0.8, top-k 20, at most 30 tool rounds, 512 tokens per turn, 6 144 tokens after the prompt, 16 episodes at a time: the settings of the probes in report 10. The 304 training tasks × 19 trials ran as four jobs of 76 tasks (`--task-offset` 0, 76, 152, 228; seeds 0–3), one after another on a spot A100 80 GB, because an evaluation job restarts from the start after a preemption. No job was preempted.

*New for this run.* `lsa-eval --save-token-ids` writes each episode's token ids after the prompt and its mask of generated tokens into the episode record, so that the SFT step trains on the exact tokens the teacher produced (the prompt is rebuilt from the task). Before, the records held only the parsed messages.

*Checks.*
- Every training task ran exactly once, with 19 trials: #D.episodes episodes.
- All #D.token_ids_ok records hold token ids as long as their mask and their token count.
- For 96 episodes (every 61st of each job), the text rebuilt from the saved ids is found word for word in the run's full episode text, which the evaluation writes separately.
- Episodes read by eye: successes in each intent and kind look sensible (examples in II.2).

*Cost.* Job times 3 334 + 3 514 + 3 494 + 3 434 s = 13 776 s (job logs) ≈ 3.8 A100-hours ≈ \$11.7 at the reference price of \$3.065 per hour (PLAN 3.3); report 10 estimated about 4.2 hours and \$13.

#summary[Four jobs, 5 776 episodes, every training task once with 19 trials, token ids saved and checked; about \$11.7.]

= Results

== The numbers next to the estimate

#align(center, text(size: 8.5pt, table(
  columns: 7, stroke: none, align: (left, right, right, right, right, right, right),
  table.hline(),
  [*Intent, task kind*], [*Tasks*], [*Tasks with a success*], [*Episodes*], [*Successes*], [*Estimate*], [*Successes without a violation*],
  table.hline(stroke: 0.5pt),
  ..row([mms, account write], C.at("mms_issue write")),
  ..row([mms, other], C.at("mms_issue other")),
  ..row([mobile data, account write], C.at("mobile_data_issue write")),
  ..row([mobile data, other], C.at("mobile_data_issue other")),
  ..row([service, account write], C.at("service_issue write")),
  ..row([service, other], C.at("service_issue other")),
  ..row([service, transfer], C.at("service_issue transfer")),
  table.hline(stroke: 0.5pt),
  [*All*], [304], [#D.tasks_with_success], [#D.episodes], [*#D.success*], [#calc.round(sum-of("expected_success"))], [#D.success_without_violation],
  table.hline(),
)))

The estimate is the 14B-FP8 validation rate of each intent-and-kind cell (report 10) times the cell's episodes here; 4 of the 7 cells rest on a single validation task (mms other, mobile data other, service other, service write), so their estimates are rough. In total the collection gave #D.success successes against about #calc.round(sum-of("expected_success")) estimated, and #(C.at("mms_issue write").success + C.at("mobile_data_issue write").success + C.at("service_issue write").success) successes in account-write tasks against about #calc.round(C.at("mms_issue write").expected_success + C.at("mobile_data_issue write").expected_success + C.at("service_issue write").expected_success). The mix differs:
- *mms tasks without account writes:* #C.at("mms_issue other").success successes in #C.at("mms_issue other").tasks_with_success of #C.at("mms_issue other").tasks tasks, where the estimate was 0. The validation cell had one task (0 of 8), so its rate was not informative.
- *mms account-write tasks:* #C.at("mms_issue write").success successes in #C.at("mms_issue write").episodes episodes (#C.at("mms_issue write").tasks_with_success of #C.at("mms_issue write").tasks tasks), as the validation probe predicted (0).
- *mobile-data tasks:* below the estimate (#C.at("mobile_data_issue write").success against #calc.round(C.at("mobile_data_issue write").expected_success) with writes, #C.at("mobile_data_issue other").success against #calc.round(C.at("mobile_data_issue other").expected_success) without), but with successes in #C.at("mobile_data_issue write").tasks_with_success of #C.at("mobile_data_issue write").tasks account-write tasks.
- *transfer tasks:* #C.at("service_issue transfer").success successes in #C.at("service_issue transfer").tasks_with_success of #C.at("service_issue transfer").tasks tasks; validation had 0 of 16.

*Spread over tasks* (from the episode files): 16 tasks succeed in all 19 trials; the 50 tasks with the most successes hold 63% of them; 65 of the 159 tasks have 1–4 successes. A cap of 8 successes per task would keep 851 episodes, a cap of 12 would keep 1 068.

== What the data contain

- *Rule violations.* #D.successful_episodes_with_step_violation of the #D.success successes (#pct(D.successful_episodes_with_step_violation / D.success)) break a step rule. Rules broken (episodes): #D.rules_in_successful_episodes.pairs().map(p => [#raw(p.at(0)) #p.at(1)]).join([, ]). The most common is still a payment request for a bill that is not overdue (R5), which $tau^2$-bench does not penalize (report 10, II.2).
- *End reasons* (all episodes): #D.end_reasons.final ended by the agent's own answer, #D.end_reasons.max_turns at the 30-round limit, #D.end_reasons.length at the token limit. A success always ends by the agent's answer.
- *Examples read by eye.* An mms task without writes: lookup, airplane mode, SIM, network mode, app permission, APN reset, Wi-Fi calling, each checked with `can_send_mms`. An mms roaming task: the agent reads the details of all three lines and enables roaming on L1002, the line of the ticket's number. A mobile-data task: phone fixes, then line details of L1002, a refuel of 2 GB without checking the data usage first (R3), and roaming. A transfer task: the agent pays the overdue bill, resumes the line, and then transfers.

#keyidea[The teacher gave #D.success successful episodes (estimate about 1 215, plan about 1 200), on #D.tasks_with_success of the 304 training tasks, with #(C.at("mms_issue write").success + C.at("mobile_data_issue write").success + C.at("service_issue write").success) of them in account-write tasks. The data still miss the mms account-write tasks almost completely, and #pct(D.successful_episodes_with_step_violation / D.success) of the successes break a step rule.]

#failmodes[
- The mms account-write tasks are 122 of the 304 training tasks and give #C.at("mms_issue write").success successes. A student trained on these data will likely not solve them either.
- The data are spread unevenly: a few tasks give 19 episodes each.
- A success is $tau^2$-bench's reward, which checks the final state. It does not see unneeded actions that leave the checked state unchanged (for example, one successful mms episode without needed writes enables roaming).
]

#summary[#D.success successes (estimate about #calc.round(sum-of("expected_success"))), #(C.at("mms_issue write").success + C.at("mobile_data_issue write").success + C.at("service_issue write").success) in account-write tasks, #C.at("mms_issue other").success in mms tasks without writes (unexpected), almost none in mms account-write tasks; #pct(D.successful_episodes_with_step_violation / D.success) of the successes break a step rule.]

= Next step: SFT and G2’s validation

The plan (report 7, IV.3): SFT of Qwen3-4B with LoRA on all successful teacher episodes, filtered by success only; then G1’s validation rule with 0.20 instead of 0.15 (success with the shield off ≥ 0.20 and at least 30% of the 20 validation tasks with mixed outcomes). Proposals, to be decided by Igor:

+ *Data: all #D.success successes, no cap per task (recommended).* The plan filters by success only. A cap of 8 per task (851 episodes) would balance the tasks but drop a third of the data; it is an option if the SFT student overfits the frequent tasks.
+ *Training:* LoRA $r = 16$ as in E1, loss on the generated tokens only (the saved mask), the prompt rebuilt from the task with the evaluation's chat format; one or two epochs. This needs an SFT builder for E2 records (B5’s builder reads E1 text files); about half a day of work with tests and a review (estimate).
+ *Cost estimate:* about 1 284 × 12.1k tokens ≈ 15.5M tokens per epoch pass through the model, of which only about 0.6M are generated by the teacher and carry the loss (a small set for 4B with LoRA, so one or two epochs); roughly 1–3 A100-hours for two epochs plus a validation evaluation with vLLM (about 15 minutes), so about \$4–\$10 (estimate, not measured; the B5 SFT runs were on E1 with much shorter episodes).
+ *Then G2’s rule on validation*, and G3 (share of shield-off episodes with a step-rule violation, at least 20%) on the SFT model.

#project[G2’s data exist and look usable. Proposal: build the E2 SFT step, train Qwen3-4B on all #D.success successes, and apply G2’s rule fixed in report 7.]
