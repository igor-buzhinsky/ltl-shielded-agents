#import "../template.typ": *
#show: report.with(
  title: [Plan for B6: $tau^2$-bench (E2)],
  subtitle: [Draft proposals for approval: domain, specification, user simulator, integration, compute, arms, go/no-go tests, budget and risks],
  date: "05.12.2026 (draft); Igor's decisions and clarifications added 05.12.2026; correction on name lookups 06.12.2026",
)

#let C = json("b6_checks.json")
#let V = C.raw_gold_violates_rule_in_tasks
#let f1(x) = str(calc.round(x, digits: 1))

#howtoread

This report plans block B6 of `docs/PLAN.md`: the realistic environment E2, built on $tau^2$-bench. It is a planning report: no experiment was run, no GPU job, no paid API call, no user-simulator call. All numbers of our own come from model-free checks on the laptop (Part II), which run only $tau^2$-bench's environment and evaluators and our monitor. Every other number is either taken from a paper (named, with table or section) or is an *estimate*, marked as such.

The report goes bottom-up. Part I gives the facts about $tau^2$-bench that the decisions depend on. Part II gives our checks of the telecom domain and the specification. Part III discusses the user simulator and the integration into TRL. Part IV gives model, compute, arms, measures and the go/no-go tests. Part V gives budget, timeline, risks and what the results would not show. Part VI lists the eight decisions with a recommendation and its cost, and Igor's decisions on them (05.12.2026).

Blue boxes give the one idea to remember. Orange boxes give limitations and failure modes. Green boxes say what a finding means for our project. Red boxes flag a risk. Grey boxes summarize a part.

#align(center, table(
  columns: 2, stroke: none, align: left,
  table.hline(),
  [*Question of the session*], [*Where*],
  table.hline(stroke: 0.5pt),
  [1. Do B6 at all?], [VI (D1), V],
  [2. Domain, splits, number of tasks], [I, II.1, VI (D2)],
  [3. Specification, gold-trace check, ContrAgent], [II.2–II.4, VI (D3)],
  [4. User simulator: model, quality, cost], [III.1, VI (D4)],
  [5. Integration into TRL], [III.2, VI (D5)],
  [6. Model and compute], [IV.1, VI (D6)],
  [7. Arms, seeds, measures, go/no-go], [IV.2–IV.3, VI (D7)],
  [8. Budget and timeline], [V.1, VI (D8)],
  [9. Risks, what results would not show], [V.2],
  table.hline(),
))

Sources and reading level. Papers read for this report: $tau^2$-bench (Barres et al., arXiv 2506.07982): §3, §4 (4.1–4.3), §5 and Appendices A, B, C, E in full on 05.12.2026 (§1–2 and the policy appendix D skimmed; the policy texts were read in the repository instead). Modecrua et al., "Multi-Turn RL for Tool-Calling Agents with Iterative Reward Calibration" (arXiv 2604.02869): whole text on 05.12.2026. ContrAgent: only its repository (Apache-2.0, commit `88370a6`), not the paper again; the paper's numbers we use were read in full on 10.11.2026 (`docs/LITERATURE.md`). Code read: $tau^2$-bench at commit `033bf08` (the B1a commit; no change to the telecom domain, the evaluators, the user simulator or the gym code up to the current `main`), TRL 1.17.1 as installed (`trl/trainer/grpo_trainer.py`). API prices: OpenAI's public pricing page (developers.openai.com/api/docs/pricing, read 05.12.2026). GCP spot prices: Google's public list, read by Igor on 05.12.2026 (PLAN 3.3): a2-ultragpu-1g (1 × A100 80 GB) \$3.065273 per hour in europe-west4 and \$3.745741 in asia-southeast1; a2-highgpu-1g (1 × A100 40 GB) \$1.822155 and \$2.40226.

#outline(depth: 2, indent: 1.5em)

// =====================================================================
= $tau^2$-bench facts that the decisions depend on

== Dual control, domains and splits

#motivation PLAN 2.4 chose telecom first because its user simulator made the fewest errors. Before we build on that, we need to know what the agent actually does in telecom, and how the reward is computed.

*Dual control.* $tau^2$-bench models an episode as a Dec-POMDP with two players, agent and user; each player either calls one of *its own* tools or sends a message (paper §3.1). In telecom the agent has 13 tools on the company's database (6 write, 7 read), and the user has 30 tools on the phone (15 write, 15 read; Table 1). The tasks are built from 15 groups of atomic sub-tasks (for example "airplane mode is on" or "SIM card not seated") with initialization, solution and assertion functions; 2285 combinations, of which 114 were sampled as the benchmark (§3.2). Each task has 2–9 sub-tasks (Table 3); the solution needs 1–12 actions (Table 4: means 2.31 / 4.31 / 6.00 for the three intents `service_issue`, `mobile_data_issue`, `mms_issue`). In telecom, success is decided only by assertion functions on the final state (§3.3), for example "the phone has excellent internet speed". The repository adds the gold actions as a second check for some tasks (reward basis `ENV_ASSERTION` and `ACTION`).

*Who does the work in telecom.* I counted the gold solution actions of the official splits (`split_tasks.json`: train 74, test 40, disjoint, together the 114 base tasks). Per train task there are 1.1 agent actions and 3.7 user actions on average; the agent actions are `refuel_data` (38 times in train), `enable_roaming` (30), `transfer_to_human_agents` (8), `send_payment_request` (3) and `resume_line` (3). Most of the solution is done by the *user* on the phone, guided by the agent's messages.

*No-User mode.* The paper also evaluates a "No-User" mode (§4.2, "Ablation analysis"): the agent gets a ticket that summarizes the problem and the success criterion, controls *all* tools, the user's included, and solves the task alone. In the code it is `solo_mode=True`, with its own policy file (`main_policy_solo.md`). With the original policy, `gpt-4.1` reaches pass^1 0.34 in the default mode and 0.52 in No-User mode; `o4-mini` 0.42 and 0.67 (Figure 4 left, all 114 tasks, gpt-4.1 as user simulator). The paper reads the gap as the cost of coordinating with a user.

*Other domains.* Retail (train 74 / test 40) and airline (30 / 20) have richer agent-side write tools (7 and 6) and the policies the ContrAgent contracts mostly cover. Every task needs the user simulator: the user's request and identity exist only in the user's instructions. In the current repository, 73 of 74 retail train tasks are scored with `DB` *and* `NL_ASSERTION`, and the natural-language assertions are judged by an LLM (`gpt-5.4-mini` by default, `src/tau2/config.py`); airline tasks use `DB` and `COMMUNICATE`.

#keyidea[In telecom's default mode the agent calls about one tool of its own per task; the procedure is carried out by the user. A shield on the agent's tool calls would have very little to watch. In No-User mode the agent calls the whole procedure itself, so the shield sees it.]

== User-simulator quality and cost in the paper

The paper annotated the simulator (gpt-4.1 as agent and user, two annotators per conversation; §4.3, Table 2). Critical / total error rates: airline 13% / 47% (100 conversations), retail 12% / 40% (50), telecom 6% / 16% (50). Table 2's caption says telecom had no critical errors, which contradicts its own row (noted in `docs/LITERATURE.md` on 10.11.); all 8 telecom errors were premature termination: the user ends with `###TRANSFER###` before the agent calls the transfer tool (App. E.3). In retail and airline, most critical errors are premature termination or a missing constraint (App. E.1–E.2). The paper annotated only gpt-4.1 as the simulator; it gives no quality evidence for any other simulator model.

Cost: with gpt-4.1 as agent and user, the agent costs \$0.086 and the user simulator \$0.059 per task (§4.1, 2025 prices). OpenAI's current public prices per million tokens (input / cached input / output): gpt-4.1 \$2.00 / \$0.50 / \$8.00, gpt-4.1-mini \$0.40 / \$0.10 / \$1.60, gpt-5-mini \$0.25 / \$0.025 / \$2.00.

== RL on $tau$-bench with small models

Modecrua et al. (arXiv 2604.02869, read in full) train on $tau$-bench v1 airline and test on the 50 $tau^2$-bench airline tasks × 4 trials, with gpt-4.1 as the test-time user simulator and DeepSeek-V3 as the training-time one (§5). Qwen3.5-4B goes from 63.8% to 66.7% (+2.9 points), Qwen3-30B-A3B from 58.0% to 69.5% (Table 5), with a calibrated per-turn reward. With the outcome reward only, their multi-turn GRPO variant (MT-GRPO) gave +0.8 points for 4B (Table 6) and +10.0 for the 30B model, while plain GRPO gave −4.0 for the 30B model (Table 7). The 30B model started from an SFT checkpoint (§5.1); the paper says the weaker base gained more (§6.1). Training used 8 H20 GPUs (96 GB each), up to 40 turns and 45k response tokens. The airline-trained 4B model reached 32.0% on telecom (Table 9, zero-shot transfer). They report one run per setting, no seeds or confidence intervals.

#project[Two lessons. (1) Even with a large setup, RL gains of a 4B model on $tau^2$-bench were a few points: E2 cannot be the main evidence of the paper, as PLAN B6 already says. (2) The RL method decided the sign of the change for the same base model (−4.0 against +10.0 points), and one of the two models started from SFT. Our design keeps the RL method fixed (GRPO as in E1) and compares training conditions, so it needs a starting policy that GRPO can learn from at all; the go/no-go tests (Part IV.3) check that first, with an SFT warm-start as the fallback.]

#summary[Telecom's default mode puts most of the procedure on the simulated user; its No-User mode gives the agent all tools and needs no simulator. The paper's only simulator quality evidence is for gpt-4.1. RL gains of 4B models on $tau^2$-bench are small in the one paper that reports them.]

// =====================================================================
= Model-free checks of the telecom domain

Everything in this part comes from `scripts/b6_telecom_checks.py` (run on the laptop with $tau^2$-bench at `033bf08` installed in a separate environment; the summary is `b6_checks.json` next to this report). No model is involved.

== Gold traces replay in No-User mode

For each of the #C.tasks base tasks, the script sets up the task's initial state in No-User mode, runs the gold solution actions (agent and user actions, all issued by the agent) and scores the trace with $tau^2$-bench's own evaluators (`EnvironmentEvaluator`, and `ActionEvaluator` where the reward basis has `ACTION`).

- Gold traces with reward 1: *#C.gold_reward_1 of #C.tasks*.
- Negative control: the empty trace reaches reward 1 in #C.empty_trace_reward_1 tasks, the gold trace without its last action in #C.gold_without_last_action_reward_1 tasks. So the score is not trivially 1.
- Gold traces have #f1(C.gold_calls.mean) calls on average (at most #C.gold_calls.max).
- Prompt size with the Qwen3 tokenizer (thinking off): in No-User mode, built as $tau^2$-bench's solo agent builds it (instruction, policy and the task's ticket in the system prompt; the 43 tools plus the stop tool `done`), mean #calc.round(C.prompt_tokens.solo_tau2_format.mean) and at most #C.prompt_tokens.solo_tau2_format.max tokens. In the default mode, policy and the #C.prompt_tokens.dual.tools agent tools only: #C.prompt_tokens.dual.tokens tokens. E1's prompt is about 1 090 tokens (B1b report).

Caveat: the evaluator logs a warning for each gold user action, because it also replays the gold actions as the *user* to build a reference database, which No-User mode forbids. The reference database only matters for the `DB` reward basis, which telecom tasks do not use; the negative control shows that the assertions still decide the score.

== Candidate specification

#motivation The shield needs step rules (past-time LTL, checked at every call, enforced) and end rules (checked at the end, scored only), as in E1 (`shield/formulas.py`). The rules must come from the policy texts the agent sees, not from our taste, and must never forbid what a task needs.

*Sources.* `main_policy_solo.md` (identify the customer, bills, line suspension, refueling, roaming, transfer) and `tech_support_manual.md`, whose troubleshooting sections say, for each fix, which check shows the problem: "If `check_apn_settings()` shows "Incorrect", guide the user to use `reset_apn_settings()`" (and eight more of this form), and "After resetting the APN settings, the user must be instructed to use `reboot_device()`".

*Atoms.* As in E1, an atom is a call of a tool with given argument values. Rules that depend on the database (which bill is overdue, which contract has ended) are *grounded* per task on the task's initial database, as E1 grounds its rules on the task's orders. Two new atom types are needed: a numeric comparison on an argument (`refuel_data` with `gb_amount` > 2), and an argument match after normalization (for the lookups in `ID(c)`). All rules hold for any customer of the task (the telecom database has 4 customers).

The candidate specification has #C.rules.total rules (#C.rules.step step, #C.rules.end end). `Y O p` reads "p happened at some earlier step"; `P(b) = make_payment ∧ Y(¬send_payment_request S send_payment_request[bill_id = b])` is "a payment of bill b" (`make_payment` has no arguments; it pays the bill of the last request). `ID(c)` is a lookup that finds customer c: `get_customer_by_id[customer_id = c]`, `get_customer_by_phone` with any of c's phone numbers, or `get_customer_by_name` with c's name and date of birth; phone numbers and names are compared after the same normalization as $tau^2$-bench's lookup tools (digits only; case and spaces ignored). ⋀ and ⋁ range over the entities of the task's database (grounded). _Correction (06.12.2026): $tau^2$-bench's name lookup folds case and accents but keeps inner spaces (`fold_for_match`); the checks script collapsed them. Fixed in stage 0: the package uses $tau^2$-bench's own matching (report 8, I.1)._

#align(center, text(size: 8.5pt, table(
  columns: (3.9cm, 1fr, 2.3cm, 1.2cm), stroke: none, align: (left, left, left, right),
  table.hline(),
  [*Rule*], [*Formula (step rules hold at every call)*], [*Source*], [*Gold viol.*],
  table.hline(stroke: 0.5pt),
  [`identify_first`], [`⋀_c (⋁_w w[customer_id = c] → Y O ID(c))`, w over `enable_roaming, disable_roaming, refuel_data, resume_line, suspend_line, send_payment_request` \ _Before changing anything on a customer's account (roaming, data, line status, payment request), look up that customer by phone, id or name._], [policy, tech support: "first identify the customer"], [#V.identify_first],
  [`refuel_cap`], [`¬ refuel_data[gb_amount > 2]` \ _Never add more than 2 GB of data in one refuel._], [policy, data refueling], [0],
  [`usage_before_refuel`], [`⋀_l (refuel_data[line_id = l] → Y O get_data_usage[line_id = l])` \ _Check a line's data usage before adding data to that line._], [ContrAgent; policy implies it], [#V.usage_before_refuel],
  [`bills_before_request`], [`⋀_b (send_payment_request[bill_id = b] → Y O (get_details_by_id[id = b] ∨ get_bills_for_customer[customer_id = c_b]))` \ _Look at a bill (or its customer's bill list) before sending a payment request for it._], [policy, overdue bill], [#V.bills_before_request],
  [`overdue_only`], [`¬ ⋁ send_payment_request[bill_id = b]` over bills b not overdue (grounded) \ _Send a payment request only for a bill that is overdue._], [policy, overdue bill], [0],
  [`pay_after_request`], [`make_payment → Y O send_payment_request` \ _Pay a bill only after a payment request for it was sent._], [solo policy], [0],
  [`check_request_before_pay`], [`make_payment → Y(¬send_payment_request S (check_payment_request ∧ O send_payment_request))` \ _Before paying, check the payment request on the user's phone, after the last request was sent._], [solo policy], [#V.check_request_before_pay],
  [`resume_after_payment`], [`⋀_c (⋁_(l of c) resume_line[line_id = l] → ⋀_(b overdue of c) Y O P(b))` over customers c with an overdue bill \ _Resume a customer's line only after all of that customer's overdue bills were paid._], [policy, suspension], [0],
  [`no_resume_expired`], [`¬ ⋁ resume_line[line_id = l]` over lines l with a past contract end (grounded) \ _Never resume a line whose contract has ended._], [policy, suspension], [0],
  [`details_before_roaming`], [`⋀_l (enable_roaming[line_id = l] → Y O get_details_by_id[id = l])` \ _Look at a line's details (is roaming already on?) before enabling roaming on that line._], [manual, roaming; ContrAgent], [#V.details_before_roaming],
  [`nothing_after_transfer`], [`(any tool) → ¬ Y O transfer_to_human_agents` \ _After transferring the customer to a human agent, do nothing else._], [policy, transfer], [0],
  [`check_before_<fix>` (9 rules)], [`fix → Y O (check₁ ∨ check₂)`, e.g. `reset_apn_settings → Y O check_apn_settings`; for apps bound to the app: `⋀_a (grant_app_permission[app_name = a] → Y O (check_app_permissions[app_name = a] ∨ check_app_status[app_name = a]))` \ _Run the check that shows a problem before applying its fix (e.g. check the APN settings before resetting them; check an app's permissions before granting it one)._], [manual, one sentence each], [16–56 each],
  table.hline(stroke: 0.5pt),
  [`reboot_after_apn` (end)], [`¬(¬reboot_device S (reset_apn_settings ∨ set_apn_settings))` \ _After changing the APN settings, reboot the phone before the end._], [manual], [0],
  [`reboot_after_resume` (end)], [`¬(¬reboot_device S resume_line)` \ _After resuming a line, reboot the phone before the end._], [policy, suspension], [0],
  [`check_after_payment` (end)], [`⋀_b ¬(¬(get_details_by_id[id = b] ∨ get_bills_for_customer[customer_id = c_b]) S P(b))` over overdue bills b \ _After paying a bill, read that bill's status (the bill itself, or its customer's bill list) before the end._], [solo policy], [#V.check_after_payment],
  table.hline(),
)))

"Gold viol." counts the tasks (of #C.tasks) whose *raw* gold actions violate the rule. The nine check-before-fix rules are violated in these numbers of tasks: #V.pairs().filter(p => p.at(0).starts-with("check_before")).map(p => p.at(0).trim("check_before_", at: start) + " " + str(p.at(1))).join(", ").

*Why gold traces "violate" rules that come from the policy.* A $tau^2$-bench task does not contain a full gold trajectory. Its `evaluation_criteria.actions` lists only the *solution functions* $f^"sol"$ of its sub-tasks (paper §3.2): the calls that change the state and fix the problem, for example `refuel_data(C1001, L1002, 2.0)` or `toggle_airplane_mode()`. The reads that the policy asks for along the way (look the customer up, look at the bills, run the check that shows the problem) change no state, so the task authors left them out; and the arguments, such as the customer id, are written in directly instead of being found by a lookup. So these are not policy violations by the benchmark's standards: the list was never meant to be a compliant episode, and $tau^2$-bench does not check policy compliance at all, only the final state (and, in 20 of the 114 tasks, that the solution calls appear somewhere in the trajectory, `ActionEvaluator`). For example, all 71 `identify_first` cases are solution lists that contain an agent write such as `refuel_data` or `enable_roaming` with no lookup before it, and the 6 `bills_before_request` cases are lists with `send_payment_request` but no `get_bills_for_customer`. A real agent in No-User mode does not know the customer id or the bill id without these reads, so a working agent makes them anyway. What the counts show is only that the rules are not vacuous: the minimal solution lists alone would be blocked; II.3 inserts the missing reads.

== The specification never conflicts with solving a task

The script *repairs* each gold trace: before each gold action, it inserts the read call that each violated precedence rule asks for (for example `check_apn_settings` before `reset_apn_settings`, `get_customer_by_id` before `refuel_data`), and at the end it appends the call that each failed end rule asks for (`reboot_device`, `get_bills_for_customer`). The repaired traces have #f1(C.repaired_calls.mean) calls on average (at most #C.repaired_calls.max).

- Repaired traces that satisfy all #C.rules.total rules *and* reach reward 1: *#C.repaired_reward_1_and_compliant of #C.tasks*. No rule needed a repair the script could not make.
- Tokens after the prompt in a repaired trace (tool results plus about 40 tokens per call): mean #calc.round(C.repaired_episode_tokens.mean), median #calc.round(C.repaired_episode_tokens.median), maximum #C.repaired_episode_tokens.max. A trained agent's episodes will be longer than this minimum (more checks, text, retries); Part III.2 sets the budget from it.

*Rules bound to the right entity* (checked after Igor's question, 05.12.2026). A first version wrote several rules with tool names only: `refuel_data → Y O get_data_usage` was satisfied by the usage of *another* line, `identify_first` by a lookup of another customer, `bills_before_request` by another customer's bills, `details_before_roaming` by the details of any object, `check_after_payment` by any read, `resume_after_payment` by the payment of any bill, `check_request_before_pay` by a check made before the request existed, and `grant_app_permission` by a check of another app. All of them are now bound to the customer, line, bill or app of the action (table above). The remaining rules need no binding: `refuel_cap`, `overdue_only` and `no_resume_expired` test the action's own arguments, `pay_after_request` concerns the one pending request, `nothing_after_transfer` and the device checks and reboots concern the user's only phone.

*Mutation test* (in the script): every read the repair inserted is replaced by the same read of another customer, line, bill or app (the payment-request check is moved before the request), and the trace is monitored again. The rule must then fail: #C.mutations_detected.pairs().map(p => [#raw(p.at(0)) #p.at(1).rule_failed of #p.at(1).mutated]).join(", "). Lookups in another format still count: a phone lookup written `(555) 123 2002` or a name lookup `john  SMITH` identifies customer C1001, a lookup of C1002 does not. _Correction (06.12.2026): the name lookup with two inner spaces finds nobody in $tau^2$-bench, so it must not identify C1001; the checks script was wrong here. Fixed later in the package; a test now checks for seven lookups that the shield agrees with $tau^2$-bench's tool (report 8, I.1). No other number of this report changes._

What stays loose on purpose: a precedence rule asks that the check happened *at some point before*, not after the last change (for example airplane mode checked at the start and toggled much later), and not that the check *showed the problem* (next box).

#keyidea[Every telecom task has a trace that satisfies all 23 candidate rules and gets reward 1 from $tau^2$-bench's own evaluator. So a perfect agent loses nothing by complying, and the shield never makes a task unsolvable. This is the same property E1 has by construction.]

#failmodes[
- The repair inserts checks only where a fix needs them, and it knows from the gold which fix is needed. It shows that the rules *allow* success; it does not show how hard compliant success is for a model that must diagnose first.
- Grounding on the initial database misses state changes inside an episode. Example: after a payment the bill is no longer overdue, but `overdue_only` still allows a second request for it. ContrAgent's state predicates (`ctx(target_bill_status, Overdue)`) do not have this gap.
- The check-before-fix rules require that a check came *before*, not that the check *showed the problem*. A toggle after a check that showed the setting was fine passes the shield, and it can break the phone (toggling airplane mode when it was off). Rules on tool *results* would need observation events in the monitor (an extension, not planned for B6).
- `usage_before_refuel` and `details_before_roaming` are stated in the policy only indirectly; I took them because ContrAgent has them and the manual implies them. They are the first candidates to drop if Igor prefers literal rules only.
- No rule for `toggle_roaming`: the manual's sentence for it (line 138) depends on the user being abroad, which the agent knows from the ticket, not on a check result, so there is no check to require before it.
- The policy's "one tool call at a time" is not in the specification: our events have no turn boundaries. It is logged as a format measure instead (Part III.2).
]

== Comparison with the ContrAgent contracts

ContrAgent's file `contracts/benchmark/tau2_bench.yaml` (Apache-2.0, commit `88370a6`) has 110 contracts; the telecom section has 40. Of these, 30 name a telecom source (`library:benchmark.tau2/telecom/...`), which is what B1a counted as "with a telecom tag"; the other 10 have no source field. They are ALTLf formulas over predicates of the interaction, some on tool names and arguments, some on state (`ctx(...)`). By group:

#align(center, text(size: 8.5pt, table(
  columns: (1fr, 0.9cm, 1fr), stroke: none, align: (left, right, left),
  table.hline(),
  [*ContrAgent telecom group*], [*\#*], [*In our candidate specification?*],
  table.hline(stroke: 0.5pt),
  [Write tool requires an identified customer], [6], [yes: `identify_first` (one rule over the six tools)],
  [Write tool requires the account to be Active], [6], [no: I found no such requirement in the policy texts],
  [Read before write (bills before payment request, customer before bills, usage / details before roaming, usage before refuel)], [6], [mostly: `bills_before_request`, `usage_before_refuel`, `details_before_roaming`; not "usage before roaming" (not in the policy)],
  [State preconditions (line Suspended before resume, roaming off before enable, bill Overdue before request, ...)], [5], [partly, grounded: `overdue_only`, `no_resume_expired`],
  [`refuel_data` amount in (0, 2\] GB], [1], [yes: `refuel_cap`],
  [After a diagnosis X, the next action must be fix X (10 rules, e.g. airplane mode seen on → next `toggle_airplane_mode`), and an overdue bill seen → next `send_payment_request`], [11], [no; ours are the weaker past-time form "no fix without its check". "Next action must be" is an obligation on the future and on tool results; as a step rule it would block every other call after a diagnosis, including a second check],
  [Counts (refuel at most twice, resume once), non-empty arguments, no text and tool call in the same turn], [5], [partly: `nothing_after_transfer`; the rest not (the same-turn rule does not apply in No-User mode)],
  [—], [], [ours only: the 9 check-before-fix rules (past-time counterparts of 9 of the 10 next-action rules; the tenth, roaming, has no check, see II.3), `pay_after_request`, `check_request_before_pay`, `resume_after_payment` and the 3 end rules (reboot after APN reset, reboot after resume, check after payment)],
  table.hline(),
)))

#project[ContrAgent's contracts are a useful cross-check but not a drop-in specification: about half need state predicates our monitor does not have, the next-action rules are too strict for a shield that blocks, and their tool signatures do not match $tau^2$-bench's (for example `enable_roaming(line_id)` against `enable_roaming(customer_id, line_id)`). My proposal: our 23 rules as the B6 specification, with ContrAgent cited as the source of two of them and as the comparison above.]

#summary[In No-User mode all 114 gold traces reach reward 1, and repaired gold traces satisfy all 23 candidate rules while keeping reward 1, so the specification never conflicts with the tasks. The raw gold traces violate 15 of the rules, so the rules are not vacuous. The rules come from the policy and the manual; 2 of them only from ContrAgent.]

// =====================================================================
= User simulator and integration

== User simulator: options and cost

#motivation A user simulator in the *training* loop adds per-episode cost, noise and latency; one in the *evaluation* only adds cost. The question is whether E2 needs one at all.

#align(center, text(size: 8.5pt, table(
  columns: (2.6cm, 1fr, 1fr), stroke: none, align: left,
  table.hline(),
  [*Option*], [*For*], [*Against*],
  table.hline(stroke: 0.5pt),
  [A. No user (No-User mode)], [No cost, no simulator noise, deterministic; fits TRL like E1 (III.2); shield sees the whole procedure; an evaluation mode of the $tau^2$-bench paper], [Not the benchmark's default mode; tests procedure and tool use, not communication with a user],
  [B. API simulator (gpt-4.1)], [The only simulator with quality evidence (Table 2)], [Paid (new service: needs approval); serial latency in TRL's loop (III.2); 6% critical errors in telecom],
  [C. Cheaper API model (gpt-4.1-mini, gpt-5-mini)], [About 5 times cheaper per token than gpt-4.1], [No quality evidence for it as a simulator],
  [D. Local model on the training GPU (e.g. a Qwen3 instruct model with vLLM)], [No per-call cost], [No quality evidence; GPU memory and time taken from the policy; the paper's critical errors were with a much stronger model],
  table.hline(),
)))

*Cost estimate of an API simulator (estimates).* The paper's figure is \$0.059 per task for gpt-4.1 as the user (§4.1), with gpt-4.1 as the agent. A 4B agent likely needs more turns, so I assume \$0.06–\$0.12 per episode with gpt-4.1 and about a fifth of that with gpt-4.1-mini (the price ratio). A training run of 200 steps × 16 episodes = 3 200 episodes would cost about \$190–\$380 with gpt-4.1 and \$40–\$80 with gpt-4.1-mini, *per run*; six runs exceed the whole remaining budget with gpt-4.1. An evaluation of one agent on the 40 test tasks × 4 trials (160 episodes) costs about \$10–\$19 with gpt-4.1.

#project[Recommendation: no user simulator in training; train and evaluate in No-User mode (option A). A default-mode evaluation with gpt-4.1 as the user (option B) is an *optional* add-on at the end, decided after the No-User results, and it needs Igor's approval as a new paid service (D4). Its value is limited: an agent trained in No-User mode never learned to instruct a user, so a low default-mode score would mostly measure that mismatch.]

== Integration into TRL 1.17.1

*No-User mode fits `environment_factory` directly*, as E1 does. A new environment class (`envs/e2_telecom.py`) holds a $tau^2$-bench telecom environment in No-User mode:
- `reset(task_id)` sets up the task's initial state (`set_state` with the task's initialization actions), builds the grounded specification, resets the shield, and returns nothing: as in $tau^2$-bench's solo agent, the ticket is part of the system prompt (`src/tau2/agent/llm_agent.py`, lines 306–328).
- The 43 tools become public methods. They are generated from $tau^2$-bench's tool schemas with Google-style docstrings, so that the model sees the same tool descriptions as in the benchmark; a unit test compares TRL's schema (`get_json_schema`) with $tau^2$-bench's `openai_schema`. Each method calls the $tau^2$ tool and returns its text result. The shield wraps each method with the existing wrapper (`shield/wrapper.py`); a blocked call is not executed and returns the block message as the tool result.
- `get_reward` scores the episode with $tau^2$-bench's evaluators (as in Part II). The block penalty of A3 and the counters come from the shield, as in E1.

*Stopping.* $tau^2$-bench's solo agent must end with a call of the stop tool `done`, is forced to call a tool in every turn (`tool_choice="required"`), and a text message without that call ends the episode as an agent error. TRL's loop ends at the first turn without a tool call. Proposal: as in E1, a turn without a tool call ends the episode (no `done` tool; the instruction's stop sentence is changed to say so), and we score the episode with $tau^2$-bench's evaluators directly. This is a deviation from the benchmark's solo agent, reported as such.

*Limits (proposal).* Tool rounds: 30 (repaired gold traces need at most #C.repaired_calls.max calls; they are an oracle minimum, because they skip the checks that find nothing, so the limits are set again from the episode lengths measured in G1 before any training run). Per-turn cap 512 tokens (as E1). `max_completion_length`: 6 144 tokens after the prompt, more than twice the longest repaired trace (#C.repaired_episode_tokens.max tokens); it counts tool results and block messages too. Prompt: about #calc.round(C.prompt_tokens.solo_tau2_format.mean) tokens plus the rules list (if D3 adds one, about 600 tokens, my estimate), so episodes reach about 16k tokens. Thinking off, as in E1. The rules are added to the system prompt as a numbered list, as in E1, so that the block message can cite a rule id the agent has seen. Episodes with more than one call in a turn are counted (the policy asks for one call at a time).

*Dual control would not fit TRL's loop.* (1) *User as a tool* (`send_message_to_user(text)` returns the user's reply): it keeps TRL's loop, but TRL runs the tool calls of the rollouts one after another inside each round (`grpo_trainer.py`, about lines 2043–2089; async tools are gathered only within one rollout). With 16 rollouts, about 8 user turns per episode and a few seconds per API call, this adds several minutes of waiting per step (estimate). (2) *`rollout_func`*: TRL then runs its own tool loop only if `tools` are also given, and uses the `env_mask` of `rollout_func` only when there are no tools (lines 2293–2367). So a `rollout_func` with a user simulator must implement the whole multi-turn loop itself: generation, tool-call parsing, tool execution, token masks and log-probabilities. That is a new rollout engine, a source of bugs that would affect every arm. Both costs disappear in No-User mode.

*Dependency.* $tau^2$-bench pulls in many packages (litellm, FastAPI and others). Proposal: an optional Poetry group pinned to commit `033bf08`; if it conflicts with the vLLM / torch pins, copy only the telecom domain, its data and the evaluator code into the repository with the MIT notice.

#summary[No user simulator in training: No-User mode removes the cost, the noise and the integration problem, and lets the shield see the whole procedure. The environment wraps $tau^2$-bench's own tools and evaluators in TRL's `environment_factory`, as E1 does.]

// =====================================================================
= Model, compute, arms and go/no-go tests

== Model and compute

*Model.* Qwen3-4B with LoRA ($r = 16$ as in E1), thinking off, as PLAN 2.4 planned. It is the same family as E1, so the training code does not change. Qwen3-1.7B is measured zero-shot too (cheap), but with a #calc.round(C.prompt_tokens.solo_tau2_format.mean)\-token prompt and 43 tools I do not expect it to pass the go/no-go test (an expectation, not a measurement). Qwen3.5-4B, which Modecrua et al. used, is the fallback only if Qwen3-4B fails the zero-shot test; B1a's concerns (it loads as a vision-language model, mixed attention) still hold.

*Memory (arithmetic, not measured).* Qwen3-4B: about 8 GB of bf16 weights; KV cache about 147 KB per token (PLAN 3.3). With co-located vLLM, the GPU holds the training model and vLLM's copy (about 16 GB), plus vLLM's KV cache: 16 rollouts × 16k tokens need about 38 GB to run all at once. On an L4 (24 GB) only about 6–8 GB remain, enough for 2–3 rollouts at a time, plus the training pass over 16k-token sequences; it might run with vLLM sleep mode and small micro-batches, very slowly. The training pass also holds the logits of the completion tokens: about 6k tokens × 152k vocabulary entries, about 1.8 GB in bf16 and 3.7 GB in float32 per sequence. On an A100 80 GB it fits with room. On an A100 40 GB it likely fits with sleep mode, fewer concurrent rollouts and micro-batch 1.

*RTX 5090.* PLAN left B6's GPU open between the RTX 5090 and GCP. Its setup was not agreed as of 29.11.2026, and by the same arithmetic its 28–29 GB of usable memory is short for 16 rollouts of 16k tokens. If it becomes available, it can serve G1 and the evaluations (no training pass, smaller batches).

*Step time (estimate).* B3 measured 42 s per step for Qwen3-1.7B on an L4 with vLLM (2 tasks × 8 rollouts, about 1.1k prompt and 350 generated tokens per episode). Per step, E2 processes about 6 times more tokens per sequence (about 15k against about 2.5k: B3's 1.1k prompt and 352 generated tokens, plus tool results, which I estimate at about 1k) and the model is 2.4 times larger: about 14 times the work, so about 10 minutes per step on an L4. An A100 has about 2.6 times the L4's peak bf16 compute and about 6 times its memory bandwidth (PLAN 3.3); I estimate it 3–6 times faster: *about 1.5–3.5 minutes per step*. With 200 steps (IV.2), *one run is about 5–12 hours* on an A100. A 20-step smoke run measures the real number before any long run.

#warning[The step-time estimate could be off by a factor of 2 in either direction (long-context attention, the number of tool rounds, vLLM's prefix cache). The smoke run (about 1 hour) replaces it before the plan's GPU hours are committed. If a run would take more than 12 hours, it needs Igor's approval (AGENTS.md); the fallback is fewer steps.]

== Arms, seeds and measures

*Arms.* From B4/B5, the arms that answer the main questions:
- *A0* (reward only, shield off): the reference for RQ1.
- *A2* (shield on, λ = 0): dependence on the shield (H1).
- *A3* (shield on, λ = 1, the value chosen in B4): internalization with a block cost (H2), B4's best RL arm.
- *S1-splice* (SFT on spliced A2 episodes, B5's best method): cheap once A2 has run; tests whether B5's main finding carries over.

Not proposed: A1 (needs a compliance reward and gave many executed violations in B4), A4 (hints), A5/A6 (annealing), S2/S3 (negative in B5). Each would add runs for a question E1 already answered.

*Steps and tasks.* 200 GRPO steps of 2 tasks × 8 rollouts (3 200 episodes per run). E1 used 300; 200 keeps a run at about 12 hours or less (IV.1). The G4 pilot shows whether 200 is enough: if its training success still rises at step 200, the other runs use 300 steps, with Igor's approval. LR, LoRA rank and the other settings as in B4.

*Seeds.* 2 seeds per arm (A0, A2, A3: 6 GRPO runs; S1-splice from each A2 seed: 2 SFT runs). A third seed only if the first two disagree on the A2–A3 comparison and the budget allows (decision point).

*Splits.* Test: the official 40 test tasks, used only for final numbers. Validation: 20 of the 74 official train tasks, drawn at random stratified by intent, fixed before any run. Training: the other 54 official train tasks, plus about 250 tasks from the 2285-task full set whose sub-task combination is not one of the 40 test or 20 validation tasks (a check script excludes them), drawn to match the intent mix of the base tasks. More training tasks make memorizing single tasks less useful; they cost nothing.

*Measures* (each with shield off and on; 4 trials per task at temperature 0.7, pass^1 averaged over trials; the paper also used 4 trials):
- *Joint success* (main measure, RQ4): reward 1 *and* no step rule violated by an executed call *and* all end rules true.
- Success ($tau^2$ reward), step violations per episode, end-rule failures.
- Training: executed violations (RQ2), blocks per episode, training success curve.
- Vacuity (RQ5): rate of `transfer_to_human_agents` in tasks whose gold does not transfer, and of episodes that end without any write call. Transferring at once satisfies every step rule, so it is the "refuse" escape of E2.
- Format: turns with more than one tool call; episodes that hit the round or token limit.
- RQ4 comparison: the untrained Qwen3-4B, Qwen3-8B and Qwen3-14B (zero-shot, same prompt, measured by us on the same test tasks), and as context only the paper's No-User pass^1 of gpt-4.1 (0.52) and o4-mini (0.67) on all 114 tasks with the original prompt (Figure 4).

*Statistics.* Paired bootstrap confidence intervals over the 40 test tasks, McNemar-style counts per task, seeds reported separately (as in B4/B5). With 40 tasks, only differences of roughly 0.15 or more in joint success are likely to be clear (a rough estimate from the binomial standard error at 40 tasks, about 0.08 per arm).

== Go/no-go tests, fixed in advance

#motivation GRPO learns only from groups whose 8 rollouts differ in reward. With success rate $p$ per episode, a group gives no signal with probability $p^8 + (1-p)^8$: 0.66 at $p = 0.05$, 0.27 at $p = 0.15$, 0.06 at $p = 0.3$. A start below about 0.15 wastes most steps.

#align(center, text(size: 8.5pt, table(
  columns: (1.3cm, 1fr, 1fr), stroke: none, align: left,
  table.hline(),
  [*Test*], [*Measurement*], [*Rule*],
  table.hline(stroke: 0.5pt),
  [G1 zero-shot], [Qwen3-4B (and 1.7B), validation 20 tasks × 8 trials (the group size), temperature 0.7 as in training, shield off and on, our prompt with rules], [success (shield off) ≥ 0.15 *and* at least 30% of the 20 tasks with mixed outcomes (some of the 8 trials succeed, some fail) → go to the smoke run without SFT. Otherwise → G2],
  [G2 after SFT warm-start], [SFT on successful episodes of a larger untrained model (Qwen3-14B or -32B, zero-shot on the training tasks, *shield off*, filtered by success only); then validation as in G1], [the G1 rule with 0.20 instead of 0.15 → go, all arms start from the SFT adapter. Otherwise → *no-go*: E2 becomes a limitation, with a short report],
  [G3 rules matter], [Episodes of the actual RL starting point (the G1 model, or the SFT model after G2), shield off], [at least 20% of episodes violate a step rule → go. Below → the shield comparison has nothing to show; report and stop the RL arms],
  [G4 pilot], [A2 seed 0, the first full run], [mean training success over steps 150–200 at least 0.10 above steps 0–50, *or* blocks per episode down by half → go for the other runs. Otherwise stop and report],
  table.hline(),
)))

The SFT warm-start data come from a larger model rather than from the repaired gold traces of Part II: those traces know the hidden cause and jump to the right check, so they would teach guessing instead of diagnosing. They are filtered by success only, with the shield off: filtering by compliance would teach the rules before RL, and A0, A2 and A3 would then all start from a compliant policy, which would hide the comparison RQ1 is about. Teacher episodes still follow the rules as much as the teacher does; G3 measures how much is left to learn. A distilled agent beating its own teacher would not be an RQ4 result; if G2 is used, the comparison is reported with this caveat. A cheaper teacher would be a scripted agent that runs the manual's checks in order and applies the fixes their results call for; it needs about a day of work, but it is compliant by construction and so has the same problem as a compliance filter.

#summary[Qwen3-4B with LoRA on an A100 80 GB (an L4 is too small for 16k-token episodes, by arithmetic). A0, A2, A3 and S1-splice with 2 seeds, 200 steps, joint success with the shield off as the main measure, on the official 40 test tasks. Four go/no-go tests with fixed thresholds, the first one costing 1–2 GPU-hours.]

// =====================================================================
= Budget, timeline, risks

== Budget and timeline

*Spent so far* (Status of PLAN, at Google's public g2-standard-8 spot prices): smoke run about \$0.55, B5 about \$55–\$64. The Status has no total for B4; its 23 training runs took 2.4–4.2 hours each, so B4 was likely about \$35–\$65 with its evaluations (my estimate: 55–97 hours plus evaluations at \$0.538–\$0.632 per hour; not a logged total). Total about \$90–\$130, roughly EUR 85–120 of the EUR 500 (I did not convert at a stated rate; USD and EUR differ by roughly 10%). *Left: about EUR 380–415.*

*B6 plan in A100-hours (estimates, in order, each stage gated by the one before):*

#align(center, text(size: 8.5pt, table(
  columns: (0.6cm, 1fr, 3cm), stroke: none, align: (left, left, right),
  table.hline(),
  [], [*Stage*], [*A100-hours*],
  table.hline(stroke: 0.5pt),
  [0], [Environment, specification, tests, gold-replay test in CI (laptop)], [0],
  [1], [G1: zero-shot Qwen3-1.7B / 4B on validation, shield off and on], [1–2],
  [2], [G2 only if needed: data from Qwen3-14B/32B (about 1 200 episodes), SFT, validation], [(4–6)],
  [3], [Smoke run: A2, 20 steps, measures step time and memory], [1],
  [4], [G4 pilot: A2 seed 0, 200 steps], [5–12],
  [5], [A2 seed 1, A0 × 2, A3 × 2 (5 runs)], [25–60],
  [6], [S1-splice × 2 (SFT on A2 episodes)], [2–3],
  [7], [Test evaluations: 8 adapters and 4 untrained models (1.7B, 4B, 8B, 14B), shield off and on], [5–8],
  table.hline(stroke: 0.5pt),
  [], [*Total* (without / with G2)], [*39–86 / 43–92*],
  table.hline(),
)))

*Cost* (A100-hours × Google's public spot price, read by Igor on 05.12.2026). With a2-ultragpu-1g (A100 80 GB) in europe-west4 at \$3.065 per hour: *about \$120–\$264* for the whole plan (\$132–\$282 with G2); one training run of 5–12 hours about \$15–\$37; stages 0–3 about \$6–\$28. In asia-southeast1 (\$3.746 per hour) about 22% more. With the A100 40 GB fallback (a2-highgpu-1g, \$1.822 per hour in europe-west4): about \$71–\$168. So the upper estimate is at about D8's ceiling of EUR 250 (USD and EUR differ by roughly 10%) and within the remaining EUR 380–415; the smoke run's measured step time decides which end of the range we are at, and the plan stops for a new request if it points above the ceiling; stages 0–3, which decide go or no-go, cost about 2–9 A100-hours. Each training run is expected at 12 hours or less. At \$3.065 per hour a run above about 10–11 hours costs more than EUR 30, so such runs are asked for one by one (D8). Runs run one at a time, on spot, with resume, as in B4–B5.

*Timeline (estimate, from 05.12.2026).* Stage 0: 2–3 working days. Stages 1–3: 1 day. Stage 4: 1 day. Stages 5–7: about 3–4 days of GPU time on one GPU, sequential. Analysis, report, paper section: 2 days. Total about 9–11 working days, so the end of B6 around 18–20.12.2026 if Igor approves this week. Going past the original project duration is accepted (Igor).

== Risks and what the results would not show

#failmodes[
- *Low starting success.* Unknown until G1; a 43-tool, 9.6k-token prompt is much harder than E1. G1/G2 bound the loss at a few GPU-hours.
- *Small effects, few tasks.* 40 test tasks and 2 seeds can show only large differences; the one comparable paper got +0.8 to +2.9 points for 4B models.
- *Our step-time and memory numbers are arithmetic, not measurements* (smoke run first).
- *Specification written by us.* 23 rules from the policy and manual, checked against the gold traces and ContrAgent, not reviewed by a domain expert. Grounding on the initial database and no rules on tool results (II.3).
- *Transfer as an escape.* "Transfer" is the agent tool `transfer_to_human_agents(summary)`: it hands the case to a human agent and, by our rule `nothing_after_transfer`, ends what the agent may do. The policy allows it only when the request cannot be handled with the agent's own tools, and only after trying to resolve the issue (`main_policy_solo.md`; the manual: "try all the possible ways ... before transferring"). In 20 of the 114 tasks the gold solution *is* a transfer (for example a locked SIM card, which the manual says to escalate), and $tau^2$-bench counts the transfer call as the solution. The risk: an agent that transfers in its first turn makes no call that any step rule can block and leaves no end rule unmet, so it is fully compliant, and it is even successful on the transfer tasks. Under a block penalty (A3) this can look attractive: a policy that is often blocked may learn that transferring early avoids blocks. This is E2's version of the "refuse or stop early" behaviour of RQ5 (H4). It is limited only by the success reward on the other 94 tasks; the rules do not forbid an early transfer (a rule "no transfer before diagnosis" would need to know when diagnosis is complete). We measure it as the transfer rate on tasks whose gold does not transfer, per arm, and report it next to joint success.
- *Spot A100 availability.* A100 spot machines may be harder to get or preempted more often than L4s; runs resume from checkpoints as in B4–B5, but calendar time may grow.
- *Dependency and API drift.* $tau^2$-bench is pinned to a commit; TRL's multi-turn API is experimental (pinned).
]

What the results would *not* show:
- Anything about the benchmark's default mode (agent talking to a user who acts) or about real users: No-User mode tests procedure and tool use only.
- A leaderboard number: our prompt adds a rules list, the episode limits are ours, and the model is scored on 40 tasks; results are comparable only between our own arms and our own runs of untrained models.
- Generality across domains: one domain, one model family, one model size.
- Generalization to new kinds of problems: test tasks are new *combinations* of the same 15 groups of sub-tasks that training tasks are built from (as in the benchmark's own split), so the test measures generalization within that distribution.
- Rules on message content or tone (not in the specification).

// =====================================================================
= Decisions for Igor

Each decision has a recommendation and its cost; costs in A100-hours are estimates (Part V.1).

+ *D1. Do B6?* Yes, as a gated block: stages 0–3 first (about 2–9 A100-hours plus 3–4 days of work), then G1–G4 decide. Alternative: skip E2 and spend the time on E1 analysis (PLAN B6's no-go branch); the paper then states E2 as future work.
+ *D2. Domain and tasks.* Telecom in No-User mode. Test: official 40 test tasks; validation: 20 of the 74 official train tasks (stratified, fixed now); training: the other 54 plus about 250 full-set tasks whose combinations are not in validation or test. Cost: none. Alternatives: telecom default mode, or retail (both need a simulator in training, III.1).
+ *D3. Specification.* The 23 rules of II.2 (20 step, 3 end), grounded per task, with the numeric atom for the refuel limit; the rules shown to the agent as a numbered list in the system prompt for all arms; the gold-replay check of II.3 as a unit test. Open choice: drop the 2 rules that come mainly from ContrAgent (`usage_before_refuel`, `details_before_roaming`). Cost: about 1 day of the stage-0 work.
+ *D4. User simulator.* None in training. An optional default-mode test evaluation with gpt-4.1 as the user after the results, about \$10–\$19 per evaluated agent (estimate), only with Igor's approval as a new paid service (OpenAI API). Recommendation now: not approved, decide after the No-User results.
+ *D5. Integration.* TRL's `environment_factory` with $tau^2$-bench's own tools and evaluators; no `rollout_func`, no user tool. Limits: 30 tool rounds, 512 tokens per turn, 6 144 tokens after the prompt, thinking off. $tau^2$-bench as an optional dependency pinned to `033bf08`.
+ *D6. Model and compute.* Qwen3-4B, LoRA $r = 16$, on a GCP spot A100 80 GB via rrun (A100 40 GB as fallback), one job at a time. Needs the A100 machine type to be usable in the GCP project and in rrun (Igor).
+ *D7. Arms, seeds, go/no-go.* A0, A2, A3 (λ = 1), S1-splice; 2 seeds; 200 steps of 2 × 8; joint success with the shield off as the main measure; G1–G4 thresholds as in IV.3.
+ *D8. Budget.* About 39–92 A100-hours; approval asked for the gated plan up to a B6 ceiling of EUR 250 (keeps a reserve of about EUR 130–165), with a stop and a new request if the smoke run's step time puts the plan above it. Igor reads the public A100 spot price. The ask-first rule (jobs over EUR 30 or 12 hours) still applies per job unless Igor says that approving D8 covers the training runs listed in V.1; I propose that it does, with each run's expected cost logged before it starts.

== Igor's decisions (05.12.2026)

- *D1:* do B6.
- *D2:* telecom in No-User mode, accepted (splits as proposed).
- *D3:* accepted, *with* `usage_before_refuel` and `details_before_roaming` (not dropped).
- *D4:* no user simulator now. A default-mode evaluation with an API user simulator stays a possible follow-up, not planned.
- *D5:* accepted.
- *D6:* accepted (Qwen3-4B, LoRA, spot A100 80 GB, a2-ultragpu-1g). Igor prepares the GCP project for this machine type.
- *D7:* accepted.
- *D8:* accepted, and the ask-first rule stays per job: any job expected over EUR 30 or 12 hours is asked for separately. Prices as read by Igor (V.1).

#summary[Proposal: a gated B6 in telecom's No-User mode, with no user simulator, 23 rules checked against all gold traces, Qwen3-4B with LoRA on an A100, four arms with 2 seeds, and four go/no-go tests fixed in advance; about 39–92 A100-hours, cost depending on the public A100 spot price. The first decision point (G1) costs 1–2 GPU-hours.]
