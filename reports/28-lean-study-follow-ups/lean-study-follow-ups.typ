#import "../template.typ": *
#show: report.with(
  title: [The Lean study of the shield: findings about our code and what is left to do],
  subtitle: [Draft. What the Lean study is, the ten points it raised about the study code, the status of each, and the remaining steps],
  date: "22.12.2026",
)

#show figure: set block(breakable: true)

#howtoread
This report answers two questions. What did the Lean study of the shield find about the code of this repository, and what is the status of each finding? What is left to do?

Part I says what the Lean study is and what it shows. Part II goes through its ten findings about our code, in four groups. Part III gives the status of all of them in one table, what was done when the Lean study was copied into this repository, and the list of remaining steps.

*This is a draft*: finding 9 is open and the last steps of Part III.3 are not done. The Lean study is in the directory `lean/` of this repository (Part III.2). "Lean report n" is a report of the Lean study (`lean/reports/`)\; the other reports are those of this repository.

Marks. *Measured*: a number from a script that I ran on the logged runs on 21. and 22.12.2026\; the commit and the logs are named. *By reading*: found by reading code, not run. *From the Lean study*: taken from its reports and its plan, not checked again here. *Inference*: my reading. Red boxes hold warnings, blue boxes key ideas, orange boxes limits, green boxes what follows for the project, gray boxes summaries. No training or evaluation run was made for this report. No literature is used.

#outline(depth: 2, indent: 1.5em)

= What the Lean study is

== The object and the method

#motivation The shield decides which tool calls run, and its counters give the numbers "blocks" and "executed violations" of the paper. The Lean study checks this code against a written definition of what the rules mean.

*The object* is the Python code of `src/ltl_shielded_agents/shield/` (`formulas.py`, `monitor.py`, `shield.py`, `wrapper.py`) and the rule patterns of `envs/e2_rules.py`.

*The method* has three layers (from the Lean study):

+ *A trusted definition.* The syntax of past-time LTL and its textbook semantics on a finite trace, written in Lean 4: "formula φ holds at position i of trace tr". Nothing is proved about this definition\; it is what the rest is compared with.
+ *Lean models and proofs.* For the monitor, the rule patterns and the shield protocol there is one Lean function per Python function, written by reading the Python code. Theorems say that the models agree with the definition.
+ *Tests of the models against the Python code.* The Lean models are compiled to a program. Generated inputs, all small inputs, and the logged E2 episodes go through both the Python code and this program, and the outputs are compared.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    node((0, 0), 3.0, 1.2, "sem", [Semantics of\ past-time LTL], frame: greyframe, back: greyback)
    node((5.2, 0), 3.2, 1.7, "model", [Lean models:\ monitor, patterns,\ shield])
    node((10.4, 0), 3.0, 1.2, "py", [Python code\ `shield/`], frame: okframe, back: okback)
    node((10.4, -2.6), 3.0, 1.2, "logs", [Logged E2\ episodes], frame: greyframe, back: greyback)
    line("sem.east", "model.west", mark: (start: ">", end: ">", fill: black, scale: 0.8))
    content((2.6, 0.45), [proved])
    line("model.east", "py.west", mark: (start: ">", end: ">", fill: black, scale: 0.8))
    content((7.8, 0.45), [tested])
    line("logs.north", "py.south", mark: (start: ">", end: ">", fill: black, scale: 0.8))
    content((11.9, -1.3), [replayed])
    line("logs.west", (5.2, -2.6), "model.south", mark: (start: ">", end: ">", fill: black, scale: 0.8))
    content((6.6, -2.25), [replayed])
  }),
  [The three kinds of links. A proof ties a Lean model to the semantics. A test ties the Python code to a Lean model on the tested inputs. The replay runs the logged episodes again through the Python code and through the model and compares both with the logs.],
)

#warning[
  A proof of the Lean study shows a property of a *Lean model* of the Python code. The model is tied to the Python code by reading and by tests. So the correct sentence is "the model is proved, and the code agrees with the model on all tested inputs", not "the Python code is verified".
]

== What it shows

All of the following is from the Lean study (its plan and Lean report 5, Part X). I did not run its proofs or its tests in this session.

#figure(
  table(
    columns: (0.9fr, 2.3fr, 0.8fr),
    align: left,
    table.header([*Step*], [*Result*], [*Where*]),
    [Semantics], [Syntax and semantics of past-time LTL on finite traces\; twelve laws proved.], [Lean report 1],
    [Monitor, theorem T1], [After any non-empty trace, the monitor's value of every formula equals the semantics at the last position.], [Lean report 2],
    [Rule patterns], [`precedence`, `absence_after`, `at_most`, `response_end` and E2's `paid` and `check_request_before_pay`, each described in first-order terms and proved.], [Lean report 3],
    [Shield protocol, T2 to T5], [T2: with the shield on, every step rule holds at every position of the executed trace. T3: a call is blocked exactly when appending it would violate a step rule. T4: a blocked or failed call leaves the state unchanged. T5: with the shield off, `executed_violations` equals the number of violating positions.], [Lean report 4],
    [Tests against the Python code], [No difference found: 20,000 generated cases per generated comparison\; all small formulas on all small traces\; the shield methods in any order.], [Lean report 5],
    [Replay of the logged E2 runs], [All 46,064 logged E2 episodes (1,060,988 calls through the shield), run with the code at commit `43aabd9`, not with the commit of each run: the model equals the Python shield and the logged counters. No difference.], [Lean report 5, Part IX],
  ),
  caption: [The steps of the Lean study and their results (from the Lean study). In all, 123 theorems, none with an open proof.],
)

#keyidea[
  For the logged E2 runs, two statements that the paper relies on now rest on proved and tested parts, not only on reading the code: with the shield on, no executed call broke a step rule\; with the shield off, the logged number of executed violations is the number of positions of the executed trace where a step rule is false. This is an inference of the Lean study (Lean report 5, Part IX.4). It holds under the trusted items below, and for the executed trace as the shield defines it.
]

#failmodes[
  - *What stays trusted* (from the Lean study, Lean report 5, Part X\; the main items): the definition of the semantics\; what an atom means (the Python method `holds`)\; how `rule_formulas` builds 21 of the 23 rules of E2 (not modeled\; the replay takes the formulas from Python)\; that the models match the code outside the tested inputs\; that `wrapper` is the only caller of the shield and every episode gets a new shield\; and that a tool which raises an error changed nothing. The last point is Part II.2 of this report.
  - *Only E2 was replayed.* The E1 runs were not.
  - *The executed trace* is "the calls that the shield treats as executed". The theorems are about this trace.
]

#summary[
  The Lean study gives a proved reference for the monitor, the rule patterns and the shield protocol, and tests that the Python code agrees with it. It found no difference between the Python code and the proved models on any tested input, including all logged E2 episodes. It did find ten points about our code where a docstring says something else than the code, or where an assumption is not checked. Part II is about these.
]

= The ten findings about our code

The Lean study kept a list of points about this repository. It does not record what was done about them\; this report does. The list has ten entries. I group them: seven docstrings (II.1), the assumption about failed calls with its possible check (II.2), the shared VPN object of τ²-bench (II.3), and one more docstring that is still open (II.4).

== Seven docstrings that said something else than the code <docstrings>

#motivation A docstring that is wrong does not change a number. But it is what a reader, or an agent, takes as the meaning of a counter.

All seven were about `shield/formulas.py` and `shield/shield.py`. They are fixed in commit `43aabd9` ("Shield docstrings: say exactly what the code does"). The commit changes docstrings only: the parsed code of the four changed files, with the docstrings removed, is the same before and after (checked by script). The four checks of the repository passed (194 tests).

#figure(
  table(
    columns: (1.0fr, 1.6fr, 1.7fr),
    align: left,
    table.header([*Where*], [*What was wrong*], [*Now*]),
    [`at_most`], [The summary "p holds at most k times so far" is true for the rule at every step, not for the formula at one step. "(and later ones)" could be read as "all later steps".], [The formula is false at a step exactly when p holds there and has held at k or more earlier steps. At a step without p it is true.],
    [`ShieldStats.calls`], ["Executed and blocked": failed calls are counted too.], [Names all three: executed, blocked and failed.],
    [`ShieldStats.`\ `harmful_executed`], [The code also requires a tool in `spec.writes`.], [Says so.],
    [`propose`, `executed`, `failed`], [After an accepted `propose` the caller calls `executed`, or `failed` if the tool raised. A blocked `propose` in between keeps the pending call.], [Says so\; `executed` and `failed` name the `AttributeError` without a pending call.],
    [`Shield.reset`], [Does not clear a pending call.], [Says so. The code is unchanged (see below).],
    [`Shield.failed`,\ `CallRecord.failed`], ["A failed call had no effect" was written as a fact. It is an assumption about the tools. The record keeps its list `violated`.], [Says that a failed call is treated as a call without effect, that this is an assumption about the tools, and that the shield does not check it.],
    [`Shield.`\ `end_violations`], [Did not mention the empty trace.], [Points to `Monitor.end_violations`.],
  ),
  caption: [The seven docstring findings and the new text (commit `43aabd9`).],
)

The review of the commit (one subagent, 22.12.2026\; its report is not kept in the repository) found each new sentence true of the code. For `at_most` it compared the sentence with the formula's value on all traces of up to eight steps for k from 0 to 3: no mismatch. It also found four places outside the list that repeated the old wording\; they are fixed in the same commit: the module docstring of `shield.py`, `EpisodeScore.calls` and `EpisodeScore.harmful_executed` in `envs/e1.py`, and `ToolError` in `envs/e2_telecom.py`. Two neighboring fields, `CallRecord.changed_state` and `ShieldStats.executed_violations`, now say "ran without an error".

*Two choices.* (1) For `Shield.reset` the Lean study names a code change as an option (clear the pending call). I changed only the docstring: the case cannot be reached through `wrapper`, and a code change would make the Lean model differ from the code. (2) `at_most` is used once in the study, as `at_most(1, send_message)` in E1, as a step rule, enforced when the shield is on. With the shield off, each further `send_message` counts as one executed violation, as the new docstring says. The code is unchanged, so no number depends on the old wording.

#summary[Seven docstrings are fixed, with no change of code. No number of the paper is touched.]

== The assumption "a failed call had no effect" <failed>

#motivation The executed trace leaves out a call whose tool raised an error. This is right only if such a call changed nothing. Neither the shield nor `wrapper` checks it. If it were false in a run, a call could change the state and count neither as executed nor as a violation.

*What the Lean study found* (by reading τ²-bench at the pinned commit `033bf08`\; Lean report 4, Part II.9). With arguments of the right types, no telecom tool changes a database and then returns an error on the data that E2 loads. With a wrongly typed argument, two phone tools do: `set_apn_settings` with an argument that is not an object, and `set_network_mode_preference` with an argument that is neither a string nor `null`. Both store the value first and fail afterwards. One rule of E2 is triggered by `set_apn_settings`.

*Confirmed by running* (22.12.2026\; tests in `tests/test_e2_telecom.py`). `set_apn_settings` with a string and `set_network_mode_preference` with a number raise a tool error, the hash of the phone database changes, and the shield records a failed call: no counter counts the call, and no rule sees it. After such a `set_apn_settings` call, `toggle_data` fails in the same way after its own change. One more case, seen when I tried the calls: `set_network_mode_preference` with `null` changes the phone database and returns the text "Failed to set network mode" without an error. This call counts as executed, so the assumption holds for it, but the answer misleads the agent.

*The question for this repository:* did a logged run contain such a call?

*Check 1: a scan of the logs* (measured\; commit `d8163ca`). I paired every tool call in the text logs of the E2 runs with its response: the nine GRPO training runs, the teacher collection, and all validation and test runs, 1,057,471 calls in 82 logs. For the two tools, the two zero-shot validation references were scanned too.

#figure(
  table(
    columns: (1.4fr, 0.6fr, 1.0fr, 1.6fr),
    align: (left, right, left, left),
    table.header([*Tool*], [*Calls*], [*Argument types*], [*Responses*]),
    [`set_apn_settings`], [3,970], [all objects], [all success],
    [`set_network_mode_preference`], [22,873], [all strings], [22,843 success, 30 blocked by the shield],
  ),
  caption: [Every call of the two tools in the logged E2 runs. Neither has a failed call.],
)

The 4,794 other failed calls in the 82 logs are of four kinds: a tool name that does not exist (about 4,226), arguments that do not fit the signature (40), "Customer with ID ... not found" (80), and `resume_line` on a line that is not suspended (448). The first two never reach a tool. For the last two I read the τ²-bench code: the test comes before the first change.

*Check 2: a replay with database hashes* (measured on 22.12.2026 with `scripts/e2_replay_hashes.py`\; the first run, on 21.12.2026 at commit `d8163ca`, gave the same result for the calls with a logged result). The scan reads texts. The replay runs the calls again. For each logged episode it builds a fresh E2 environment with the shield mode of the episode and sends the calls that ran, in their order. Around each call it takes τ²-bench's two database hashes, the same ones that `_run_tool` compares.

#figure(
  table(
    columns: (1.6fr, 0.8fr, 1.0fr),
    align: (left, right, right),
    table.header([*Calls*], [*Number*], [*Changed a hash*]),
    [Executed], [1,052,286], [270,219],
    [Blocked by the shield], [8,157], [0],
    [Failed (error result)], [4,862], [0],
    [*All* (46,064 episodes, 84 logs)], [*1,065,305*], [],
  ),
  caption: [The replay of all logged E2 episodes. 1,065,244 calls have a logged result, and every replayed result equals it. The other 61 calls ran in the last turn of an episode that ended at the token limit\; their results were not logged, so only their hashes are tested.],
)

The 84 logs are the 82 of the scan plus the two zero-shot validation references\; their 68 failed calls are the difference between 4,862 and 4,794.

#keyidea[
  In the logged E2 runs, no failed call and no blocked call changed a database. So for these runs the executed trace is "everything that had an effect", and the E2 numbers of the paper (executed violations, compliance, joint success) stand as they are. The two tools remain a property of the code that the models never triggered.
]

#failmodes[
  - *The hashes* cover what τ²-bench keeps in its two databases. A change outside them would not be seen.
  - *Today's code.* The replay used the code at `d8163ca`, not the commit of each run. Every result agrees with the logs.
  - *E2 only.* For E1 the Lean study says, by reading, that every `raise` comes before the change. This was not checked again.
  - *A third unknown path* of the kind "changed, then error" would have to be among the four error forms above (for the 82 logs\; the 68 failed calls of the two other logs are covered by the replay only).
]

*The possible assertion.* The Lean study proposes an assertion in `_run_tool`: if the response is an error, the two hashes are unchanged. I advise against it in this form (inference from reading `wrapper.py` and `rollout.py`): an `AssertionError` is an `Exception`, so `wrapper` would catch it, call `shield.failed()`, and TRL would turn it into an error result. The run would go on, and nobody would see it. An exception that really stops the run would let one malformed model output end a training job of several hours.

#project[
  Decisions of 22.12.2026 (Igor): no sentence about this in the paper (it is long already)\; no assertion\; the cheaper steps are done in its place.
  - *Check scripts in `scripts/`:* `e2_replay_hashes.py` (the replay above\; exit status 1 if a failed or blocked call changed a database or a result differs from the log), `e2_failed_calls.py` (the scan of Check 1), with the shared reader `e2_text_logs.py`. Run the replay on the logs of every new E2 run.
  - *Tests:* typical tool errors change no database\; the two known calls change the state and fail. If τ²-bench or `_run_tool` changes this, a test fails.
  - *Docstring of `_run_tool`:* names the exception and the script.
  If new E2 runs are planned, a counter "error and hash changed" in the episode record would show the case during the run\; it changes nothing the agent sees.
]

#summary[The assumption is false for E2 in general: two tools, with wrongly typed arguments (shown by tests). Measured: it is true for every logged E2 call. No result is affected.]

== The shared VPN object of τ²-bench <vpn>

#motivation E2 builds a new τ²-bench environment for every episode. If one environment could change what the next one sees, episodes of one process would not be independent.

*The finding* (from the Lean study, by reading). In τ²-bench's `user_tools.py`, `connect_vpn` stores the class-level object `default_vpn_details` in the device. The setup function `break_vpn`, which some tasks call before the episode, then sets the performance of this very object to "poor".

*Is it real?* (measured with `scripts/e2_vpn_check.py`.) In one process: a fresh environment, `connect_vpn`, speed test: the VPN is "excellent", 220 Mbps. Then `break_vpn` in another environment. Then a fresh environment again: the VPN is "poor", 22 Mbps. The class attribute stays "poor" for the rest of the process.

*Where it can matter* (inference from the code). A task whose setup calls `break_vpn` has a poor VPN anyway. The leak changes something only when the agent itself calls `connect_vpn` in another task, after a `break_vpn` task has run in the process, and only through the speed of mobile data.

*The logs* (measured\; the same 84 logs, 46,064 episodes). `check_vpn_status` shows a poor VPN 7,515 times, always in a task with `bad_vpn` in its id (the 128 tasks whose setup calls `break_vpn`)\; so such tasks are common. The agent called `connect_vpn` in 207 episodes, none of them such a task:

#figure(
  table(
    columns: (2.2fr, 1fr),
    align: (left, right),
    table.header([*Runs*], [*Episodes with `connect_vpn`*]),
    [Teacher collection (Qwen3-14B, `g2-collect-14b-fp8-0` to `-3`)], [194],
    [Zero-shot Qwen3-14B: validation reference, test], [5, 5],
    [Zero-shot Qwen3-8B, test], [1],
    [Training of shield, block cost: seed 1 (`b6-a3-s1`), seed 2 (`b6-a3-s2`)], [1, 1],
    [Validation and test of any trained adapter], [0],
  ),
  caption: [Where the agent called `connect_vpn` in the logged E2 runs.],
)

*Replay of the 207 episodes in two ways* (measured, step 3 of the same script): with the shared object as τ²-bench defines it, and as it is after a `break_vpn`.

- In 206 episodes both replays give exactly the logged tool results and the same success and joint success. In most of them the speed test fails for another reason, or the agent disconnects the VPN again. The agent saw the same texts either way.
- In 1 episode the log fits only the leaked state: `b6-a3-s2`, training step 107, a mobile-data task. After `connect_vpn` the speed test shows 27.50 Mbps five times, and the episode ends at the round limit with reward 0. With a clean VPN the same calls reach the state that τ²-bench counts as solved.

#keyidea[
  The leak is real. It reached one logged episode: one of the 3,200 training rollouts of shield, block cost, seed 2, which probably lost its reward. No validation or test number of a trained adapter is touched (no `connect_vpn` call there), no zero-shot row, and not the choice of the teacher episodes for the SFT start (same scores both ways). The training statistics of `b6-a3-s2` include this one rollout as logged.
]

#failmodes[
  - *"Probably lost its reward"*: with a clean VPN the agent would have seen other speed test results and might have acted differently. This cannot be replayed.
  - *Only this path.* Other class-level objects of τ²-bench that a setup function changes were not searched for.
  - *The replay scores* do not know that an episode was cut at the round limit. They are compared between the two replays only.
]

#project[
  Decision of 22.12.2026 (Igor): no fix now\; it stays an option *if more E2 runs are made*. The fix would be in our code: each new environment gets its own copy of the object (by reading, a few lines and a test\; not tried). Reasons against doing it now: no E2 run is planned\; after the fix the code would no longer reproduce one logged episode\; and E2 would differ from τ²-bench as published. A report to the authors of τ²-bench is a separate option\; whether a newer commit already fixes it was not checked.
]

#summary[The leak exists and affected one training rollout of 3,200 in one run. No validation or test number changes. A fix is kept as an option for new E2 runs.]

== The docstring of `end_reason`: open <endreason>

#motivation The end reason decides how an episode is scored and which calls count as run.

This is the ninth entry of the list. It came from the last step of the Lean study (Lean report 5, Part IX.2), and *it is not investigated here yet* (Igor, 22.12.2026: postponed).

*The finding* (from the Lean study). The docstring of `end_reason` in `train.py` says that when the token budget is used up, "the rollout ends with an assistant turn whose calls were not run". For the end reason `length` the calls were run, and only their results were dropped: the logged counter `calls` includes them, and the replay agrees with the logs only if they are run. The sentence fits the end reason `max_turns`. In the logged E2 runs, 66 of 46,064 episodes end with `length`\; in 61 of them the last turn has such a call, one each.

*What I confirmed in this session:* only that the docstring has this sentence at commit `43aabd9`.

*What is open:*
- to confirm the reading in `rollout.py` and in TRL's loop\;
- to fix the docstring\;
- to check whether any analysis script or any text of ours relied on "calls not run" for these episodes. With 61 calls in 66 episodes of 46,064 the possible effect on a number is small, but it is not measured.

#summary[Of the ten findings, findings 1 to 8 change no number\; the VPN object is checked and its fix kept as an option\; `end_reason` is open.]

= Status and what is left to do

== The status of the ten findings

#figure(
  table(
    columns: (0.25fr, 1.5fr, 1.0fr, 1.6fr),
    align: left,
    table.header([*No.*], [*Finding*], [*Status*], [*Effect on results*]),
    [1], [`at_most` docstring], [Fixed, `43aabd9`], [None (docstring)],
    [2], [`ShieldStats.calls` docstring], [Fixed, `43aabd9`], [None (docstring)],
    [3], [`ShieldStats.harmful_executed` docstring], [Fixed, `43aabd9`], [None (docstring)],
    [4], [`propose`, `executed`, `failed` docstrings], [Fixed, `43aabd9`], [None (docstring)],
    [5], [`Shield.reset` keeps a pending call], [Docstring fixed, `43aabd9`\; code unchanged by choice], [None (not reachable through `wrapper`)],
    [6], ["A failed call had no effect" is an assumption], [Docstring fixed, `43aabd9`\; checked on all logged E2 calls], [None: 0 of 4,862 failed calls changed a database],
    [7], [`Shield.end_violations` docstring], [Fixed, `43aabd9`], [None (docstring)],
    [8], [Possible assertion in `_run_tool`], [No assertion (Igor). In its place: check scripts in `scripts/` and tests], [None],
    [9], [`end_reason` docstring in `train.py`], [*Open*, postponed], [Not measured\; at most 66 of 46,064 episodes concerned],
    [10], [Shared VPN object of τ²-bench], [Checked\; fix only if new E2 runs], [One training rollout of `b6-a3-s2`\; no validation or test number],
  ),
  caption: [The ten findings of the Lean study about this repository, in the order of its list.],
)

== What was done at the integration

The Lean study was copied into `lean/` on 22.12.2026. The commits, in their order:

#figure(
  table(
    columns: (0.5fr, 3fr),
    align: left,
    table.header([*Commit*], [*What*]),
    [`426f8d9`], [`lean/` added: models, proofs, differential tests, five reports. `AGENTS.md` and the README name the directory. `AGENTS.md` says to run `lean/scripts/difftest.sh` when the shield code changes.],
    [`7252ba4`], [The 19 Python files of `lean/` follow the black and ruff rules. CI and pre-commit run black and ruff on `lean/` too.],
    [`43aabd9`], [The docstring fixes of Part II.1.],
    [`7eca9c7`], [Commit ids in `lean/` that point into this repository's history.],
    [`4c69dbd`], [The check scripts move from `lean/` to `scripts/`\; tests for failed calls\; the docstring of `_run_tool`.],
  ),
  caption: [The commits of the integration. They are local until Igor pushes them.],
)

*The audit before the commit* (one subagent, on all 62 files and the text and metadata of the five PDFs): no secret, no local path or user name, no cost or cloud data, no data of third parties. Each PDF has the same text as a fresh build of its source. From the new place, `lean/scripts/check.sh` passes (123 theorems, none open) and `lean/scripts/difftest.sh` passes (18 tests).

*Three changes to the Lean study at the copy.* (1) Its two test scripts failed whenever a file outside `lean/` was changed or new. They now compare the state of these files before and after the run. (2) Inside `lean/`, its reports are called "Lean report n", because both report folders have the numbers 1 to 5. (3) Two commit ids were replaced by the ids of the same code in this repository's history.

*The lint commit* changed no logic: apart from imports, the parsed code of the 19 files is the same without docstrings. The differential tests passed after it, and five scripts of `lean/reports/4-shield-protocol/` gave the same output before and after.

== What is left to do

In the order I would do it.

+ *Finding 9* (`end_reason`): confirm, fix the docstring, check the analysis scripts (Part II.4).
+ *Decide whether CI builds the Lean proofs* (Igor). Now it does not\; the README says so. CI covers the Python files of `lean/` with black and ruff only.
+ *Only if new E2 runs are planned:* the VPN fix with its test, as a named change in the experiment log\; and the counter "error and hash changed" in the episode record.
+ *Optional* (Igor): report the VPN object to the authors of τ²-bench.
+ *When the shield code changes again:* run `lean/scripts/difftest.sh`. It passed with the docstring fixes in place.
+ *To finish this report:* the Status in `docs/PLAN.md` and an entry in the experiment log.

Not planned: a change of the paper (Igor, 22.12.2026), and a replay of the E1 runs.

#failmodes[
  - *What I did not check.* The results of the Lean study in Part I are taken from its reports and its plan. I did not build its proofs or run its tests.
  - *Which runs the numbers come from.* The checks of Parts II.2 and II.3 were first run from a temporary folder on 21. and 22.12.2026. The scripts are now in `scripts/`, rewritten in the style of the repository, and all of them were run again from there on all 84 logs on 22.12.2026, with the same counts. The record of the first runs is `lean/reports/4-shield-protocol/trace_scan/trace_scan_results.txt`.
  - *The logs are local.* The scans read the text logs of the run folders on the laptop (`runs/`).
]

#summary[
  The Lean study found no difference between the shield's Python code and the proved models on any tested input. Of its ten findings about this repository, seven docstrings are fixed, the assumption about failed calls is checked on every logged E2 call and holds there, and the VPN leak is real but reached one training rollout. Through findings 1 to 8 and 10, no validation or test number of the paper changes. The effect of finding 9 (`end_reason`) is not measured yet\; at most 66 of 46,064 episodes are concerned. The Lean study is now in `lean/`. Open: finding 9, and one option kept for new E2 runs (the VPN fix).
]
