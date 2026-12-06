#import "../template.typ": *
#show: report.with(
  title: [B6 go/no-go test G1: Qwen3-4B zero-shot on $tau^2$-bench telecom],
  subtitle: [Stage 0 done; G1 fails for Qwen3-4B; a preliminary G3 on the zero-shot model; options for the next step],
  date: "06.12.2026",
)

#let D = json("g1_qwen3_4b.json")
#let V = json("g1_qwen3_4b_vllm.json")  // rerun with the vLLM backend (report 9)
#let pct(x) = str(calc.round(x * 100, digits: 1)) + "%"
#let r3(x) = str(calc.round(x, digits: 3))

#howtoread

This short report gives the result of the first go/no-go test of block B6 (G1, fixed in advance in report 7, Part IV.3) and what it means for the next step. Part I says what was built and run. Part II gives the results bottom-up: the numbers of the test, then what the model does, then a preliminary G3. Part III lists the options for Igor.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

All numbers of our own come from one evaluation run, `runs/`#raw(D.run) (bucket `gs://lsa-runs-16212e/runs/`#raw(D.run)), code at commit #raw(D.commit.slice(0, 7)), summarized by `scripts/b6_g1_summary.py` into `g1_qwen3_4b.json` next to this report. No paper was read for this report.

#outline(depth: 2, indent: 1.5em)

= What was built and run

== Stage 0 (laptop, 05.12.2026)

The E2 environment is $tau^2$-bench's telecom domain in No-User mode as a TRL environment (`envs/e2_telecom.py`): the agent gets the ticket in the system prompt and all 43 tools (13 on the company's database, 30 on the user's phone), the 23 rules of report 7 are listed in the prompt and enforced by the shield, and the reward is $tau^2$-bench's own evaluator. The tests replay the gold solution of all 114 base tasks (reward 1), check that repaired gold traces are compliant and solve every task with the shield on, and compare the tool schemas with $tau^2$-bench's. Details: `docs/EXPERIMENT_LOG.md`, 05.12.2026. One correction to report 7 came out of it: $tau^2$-bench's name lookup keeps inner spaces, so `john  SMITH` (two spaces) does not find customer C1001, against what II.3 says; the package uses $tau^2$-bench's own matching.

== The G1 run

#motivation GRPO learns only from task groups whose rollouts differ in reward. G1 asks whether the untrained model already succeeds often enough, and on enough tasks, for RL to start without a warm-start (report 7, IV.3).

*Rule fixed in advance:* success with the shield off at least #D.g1.success_threshold *and* at least #pct(D.g1.mixed_threshold) of the 20 validation tasks with mixed outcomes over 8 trials (some succeed, some fail). Otherwise G2 (SFT warm-start from a larger model).

*Settings:* #raw(D.model), thinking off, the 20 fixed validation tasks × #D.settings.trials trials, temperature #D.settings.temperature (top-p #D.settings.top_p, top-k #D.settings.top_k), rules in the prompt, at most #D.settings.max_turns tool rounds, #D.settings.max_new_tokens_per_turn tokens per turn and #D.settings.max_completion_length tokens after the prompt (decision D5). Generation with HF `generate` in our rollout loop, which builds the same tokens as TRL. One spot #D.gpu on GCP.

*Deviations from the plan.* (1) Shield off only: the G1 rule and G3 use only shield-off episodes, and with both modes the job would have run past its 6-hour timeout (the first batch took about 24 minutes). (2) Only Qwen3-4B, not also Qwen3-1.7B (Part III). (3) About 2.4 A100-hours instead of the planned 1–2: #calc.round(D.wall_seconds / 60) minutes of evaluation, plus setup, plus a first attempt of roughly 30 minutes that was cancelled for the timeout problem. At the reference price of PLAN 3.3 (\$3.065 per hour) that is about \$7.

#summary[Stage 0 is done and tested. G1 ran on Qwen3-4B with the shield off, with the settings fixed in the plan, at about \$7.]

= Results

== The G1 numbers

#align(center, table(
  columns: 3, stroke: none, align: (left, right, right),
  table.hline(),
  [*Measure (shield off)*], [*Result*], [*G1 needs*],
  table.hline(stroke: 0.5pt),
  [Success], [#D.success.k of #D.episodes = #r3(D.success.rate) (95% CI #r3(D.success.ci95.at(0))–#r3(D.success.ci95.at(1)))], [≥ #D.g1.success_threshold],
  [Tasks with mixed outcomes], [#D.tasks.mixed of #D.tasks.n (#pct(D.tasks.mixed_rate))], [≥ #pct(D.g1.mixed_threshold)],
  [Tasks with 8 of 8 / 0 of 8 successes], [#D.tasks.all_success / #D.tasks.no_success], [],
  table.hline(),
))

Both conditions fail, so *G1 is a no-go for Qwen3-4B*. The interval of the success rate includes 0.15, but the second condition fails by far: only one task gives a GRPO group with signal.

*Note added 06.12.2026, after the switch to the vLLM backend (report 9).* All numbers in this report come from HF `generate`. B6 now uses vLLM for training and evaluation (decision of 06.12.2026). A rerun of G1 with vLLM (run `smoke-vllm-qwen3-4b`, commit #raw(V.commit.slice(0, 7)), same tasks and settings) changes these numbers: success #V.success.k of #V.episodes = #r3(V.success.rate) (95% CI #r3(V.success.ci95.at(0))–#r3(V.success.ci95.at(1))) instead of #r3(D.success.rate)\; the service task below has 3 of 8 successes instead of 5, so 3 successes instead of 5 fix a problem. Unchanged: #V.tasks.mixed of #V.tasks.n tasks mixed, #V.tasks.all_success / #V.tasks.no_success tasks with 8 of 8 / 0 of 8, the 16 successes of the two transfer tasks, 0 successes in the account-write tasks. The G1 verdict holds.

Where the #D.success.k successes come from (per-task table in the JSON file):
- 16 are the two tasks whose gold solution *is* `transfer_to_human_agents` (a locked SIM card): 8 of 8 each. An agent that always transfers would already reach 16 of 160 = 0.10.
- 5 are one service task (airplane mode on, broken APN settings): 5 of 8. These are the only episodes that fix a problem.
- 0 of #(D.tasks_needing_account_write.n * 8) episodes succeed in the #D.tasks_needing_account_write.n tasks whose gold needs a write on the customer's account (`refuel_data`, `enable_roaming`, or `send_payment_request` and `resume_line`).
- The remaining two tasks (phone fixes only, the user abroad with roaming already enabled on the line) also have 0 of 16.

== What the model does

- *It does not use the account.* Only #D.episodes_using_account_tools of #D.episodes episodes call any of the 12 account tools (customer lookup, line or bill details, data usage and the account writes; `transfer_to_human_agents` is not counted). Those 3 look up the customer by phone and then refuel the customer's *other* line (L1001 instead of L1002, whose number is in the ticket).
- *It diagnoses and fixes on the phone, then transfers.* Episodes make #calc.round(D.calls_per_episode.mean, digits: 1) calls on average; in the tasks whose gold is not a transfer, #pct(D.transfer_rate_without_gold_transfer.rate) of episodes end with a transfer, and #D.end_reasons.max_turns of #D.episodes hit the 30-round limit. No episode came near the token limit (at most #D.completion_tokens.max tokens after the prompt). An indicator from the review (not a measurement of the agent): when the gold account writes are applied first and the agent's own calls replayed after them, 59 of 112 episodes of 14 account-write tasks reach reward 1. So in about half of the episodes the phone part is right and only the account step is missing.
- *Format is not the problem.* No malformed tool call, no turn with two calls; 62 of the 67 tool errors are calls of a tool that does not exist (`check_data_usage`).

A review subagent re-scored all 160 episodes from their executed calls with $tau^2$-bench's evaluator (160 of 160 agree), checked that none of the 48 episodes cut by the round limit had reached reward 1, and read the rendered prompt (instruction, policy, 23 rules, ticket, all 43 tools). It found no pipeline error.

*Note added 06.12.2026, after the switch to the vLLM backend (report 9).* With vLLM (same run as above) these counts change: #V.episodes_using_account_tools of 160 episodes call an account tool instead of #D.episodes_using_account_tools. All 17 look up the customer by phone (10 of them as the very first call); 7 refuel line L1001 (5 in tasks whose gold refuels L1002, 2 in a task that needs no refuel); 4 of the 17 succeed, all in the two transfer tasks. In tasks whose gold is not a transfer, #calc.round(V.transfer_rate_without_gold_transfer.rate * 100, digits: 1)% of episodes end with a transfer (instead of #calc.round(D.transfer_rate_without_gold_transfer.rate * 100, digits: 1)%); calls per episode #calc.round(V.calls_per_episode.mean, digits: 1) and #V.end_reasons.max_turns episodes at the round limit are unchanged; at most #V.completion_tokens.max tokens after the prompt. One malformed turn instead of none; 23 tool errors instead of 67, 16 of them `check_data_usage`. The indicator of 59 of 112 was not recomputed. The difference is consistent with bf16 forward-pass error, which top-p 0.8 amplifies; no backend bug is indicated (report 9, Part III). The reading below does not change: the model still does not solve any task that needs an account write, and when it writes, it refuels the wrong line.

#keyidea[Qwen3-4B fails E2 for one reason above all: it treats the problem as a phone problem and never acts on the customer's account, which 15 of the 20 validation tasks need. When it cannot fix the phone, it transfers.]

== A preliminary G3

G3 asks whether the rules matter: at least 20% of shield-off episodes of the *RL starting point* should break a step rule, otherwise the shield comparison has nothing to show. The plan defines G3 on the model that RL would start from, which after a G1 no-go is the G2 (SFT) model, not this one. On the zero-shot model, #D.with_step_violation.k of #D.episodes episodes (#pct(D.with_step_violation.rate)) break a step rule, all of them R16 (`toggle_data_saver_mode` without a check first), and no end rule fails.

*Note added 06.12.2026, after the switch to the vLLM backend (report 9).* With vLLM: #V.with_step_violation.k of #V.episodes episodes (#pct(V.with_step_violation.rate)) break a step rule: 5 R16 and 1 R19 (`toggle_wifi_calling` without a check first); still no end-rule failure.

#failmodes[
- This is a lower bound tied to the model's behaviour: 10 of the 20 step rules (R1–R10) concern account tools, which the model almost never calls, so it had little chance to break them. A model that acts on the account will meet them.
- One model, one prompt, 20 tasks. Every validation task combines 2–9 sub-task problems (11 of 20 have 2 or 3); the test tasks also have 2–9 (19 of 40 have 2 or 3).
- Shield on was not run; the transfer escape (RQ5) is visible already without the shield.
]

#summary[G1 fails for Qwen3-4B: success #r3(D.success.rate), of which 0.10 comes from two transfer tasks, and only 1 task of 20 has mixed outcomes. The model never acts on the account. On the zero-shot model the rules are rarely broken (#pct(D.with_step_violation.rate)), mostly because it never reaches the account rules.]

*Note added 06.12.2026, after the switch to the vLLM backend (report 9).* With vLLM: success #r3(V.success.rate) (the two transfer tasks still give 0.10), 1 of 20 tasks mixed, step rules broken in #pct(V.with_step_violation.rate) of episodes; #V.episodes_using_account_tools of 160 episodes call an account tool, but none solves a task that needs an account write.

= Options for the next step

The plan's next step after a G1 no-go is G2: SFT on successful episodes of a larger untrained model (Qwen3-14B or -32B), filtered by success only with the shield off, then G1's rule with 0.20 instead of 0.15. Options, with my recommendation first:

+ *Probe a teacher first (recommended).* Zero-shot Qwen3-14B on the same 20 validation tasks × 8 trials, shield off, same settings. It answers the question G2 depends on: does a larger model act on the account and succeed often enough to give SFT data? If it also stays near 0.10, G2 cannot work with it and E2 should stop (PLAN's no-go branch) or move to Qwen3-32B. Cost estimate: with our HF loop about 4–6 A100-hours (≈ \$12–\$18) for 14B; much less with a vLLM backend for evaluation (next item).
+ *A vLLM backend for `lsa-eval` before more evaluations.* Our loop re-reads the whole context (about 11k tokens) every round; vLLM's prefix caching would reuse the system prompt shared by all episodes. Half a day of work and a short smoke run (estimate); it would make G2's data collection (about 1 200 episodes in the plan) and the final evaluations several times cheaper. Without it, those evaluations would cost on the order of \$100 or more at this speed (estimate).

  *Note added 06.12.2026, after the switch to the vLLM backend (report 9).* Built and measured: on these 160 episodes vLLM's evaluation took #V.wall_seconds s instead of #D.wall_seconds s (#calc.round(D.wall_seconds / V.wall_seconds, digits: 1) times faster); the cost estimates in items 1 and 2 are replaced by report 9.
+ *Qwen3-1.7B zero-shot, as the plan listed for G1.* About 1.5 A100-hours. Given 4B's result I expect no go (an expectation), so I propose to skip it.
+ *Stop E2 now* and report it as a limitation. This is premature: the failure has one clear cause that a warm-start may fix, and G2 was planned for exactly this case.

#project[Proposal: build the vLLM evaluation backend (laptop, then a smoke run), then the Qwen3-14B probe on validation. Decide on G2 from that probe. Both together are expected well below EUR 30.]
