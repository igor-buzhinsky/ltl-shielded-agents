#import "../template.typ": *
#show: report.with(
  title: [The Lean study of the shield: findings about our code and what is left to do],
  subtitle: [What the Lean study is, the ten points it raised about the study code, the status of each, and one more point found on the way: calls counted from episode texts that did not run],
  date: "23.12.2026",
)

#show figure: set block(breakable: true)

#howtoread
This report answers two questions. What did the Lean study of the shield find about the code of this repository, and what is the status of each finding? What is left to do?

Part I says what the Lean study is and what it shows. Part II goes through its ten findings about our code, in four groups\; the last group (II.4) also holds a point that the Lean study did not list, and what was changed for it. Part III gives the status of all findings in one table, what was done when the Lean study was copied into this repository, and the list of remaining steps.

All ten findings are closed or decided. For the point of Part II.4, Igor chose the changes on 23.12.2026\; they are made. The Lean study is in the directory `lean/` of this repository (Part III.2). "Lean report n" is a report of the Lean study (`lean/reports/`)\; the other reports are those of this repository.

Marks. *Measured*: a number from a script that I ran on the logged runs on 21. to 23.12.2026\; the commit and the logs are named. *By reading*: found by reading code, not run. *From the Lean study*: taken from its reports and its plan, not checked again here. *Inference*: my reading. Red boxes hold warnings, blue boxes key ideas, orange boxes limits, green boxes what follows for the project, gray boxes summaries. No training or evaluation run was made for this report. No literature is used.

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

All of the following is from the Lean study (its plan and Lean report 5, Part X). On 22.12.2026 I ran its checks again from `lean/`, with the study code of commit `bac06d9`: the build with the axiom audit (`scripts/check.sh`: 123 theorems, none open\; run in the console, its output is not kept), the differential tests (`scripts/difftest.sh`: 18 tests pass), the full replay of the logged E2 runs (`scripts/replay_e2.sh`: 46,064 episodes, 0 differences) and the mutation check (24 changed Lean models and 18 changed Python files, each with one deliberate error: the tests fail on all 42).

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

The Lean study kept a list of points about this repository. It does not record what was done about them\; this report does. The list has ten entries. I group them: seven docstrings (II.1), the assumption about failed calls with its possible check (II.2), the shared VPN object of τ²-bench (II.3), and one more docstring, about the end of an episode (II.4). Checking the last one led to a point that is not in the list: text searches that count calls which did not run.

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
  For new E2 runs, a counter "error and hash changed" in the episode record would show the case during the run\; it changes nothing the agent sees. Not done now (Igor, 22.12.2026), like the VPN fix of Part II.3.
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
  Decision of 22.12.2026 (Igor): nothing is done now. New E2 runs are not planned, but they are not excluded\; the fix stays an option for them. The fix would be in our code: each new environment gets its own copy of the object (by reading, a few lines and a test\; not tried). Reasons against doing it now: no E2 run is planned\; after the fix the code would no longer reproduce one logged episode\; and E2 would differ from τ²-bench as published.
]

#summary[The leak exists and affected one training rollout of 3,200 in one run. No validation or test number changes. A fix is kept as an option for new E2 runs.]

== The docstring of `end_reason`, and which last-turn calls ran <endreason>

#motivation The end reason decides how an episode is scored and which calls of its last turn count as run. Our text logs do not show this by themselves: a last turn with a call looks the same whether the call ran or not.

This is the ninth entry of the list (Lean report 5, Part IX.2).

*The finding* (from the Lean study). The docstring of `end_reason` in `train.py` said that when the token budget is used up, "the rollout ends with an assistant turn whose calls were not run". For the end reason `length` the calls were run, and only their results were dropped. The sentence fits the end reason `max_turns`.

*Three ways an episode ends* (by reading\; labels as in `rollout.Rollout.end_reason`):
- `final`: the agent writes a turn without a tool call.
- `max_turns`: the round limit is reached (E2: 30 rounds). The agent has written one more turn with a call.
- `length`: the token budget of the episode is used up. Either a turn was cut before its end, or the results of the last calls did not fit.

*Confirmed by reading* (22.12.2026), for training and for evaluation separately.
- *Training*: TRL 1.17.1, `_tool_call_loop` in `trl/trainer/grpo_trainer.py`. In each round the loop first runs every tool call of the turn and appends the result messages. Only then it builds the token ids and tests the length. If the completion is too long, it deletes the result messages of this round again, and the rollout leaves the loop. The tools have run by then. The round limit is the loop condition: when it is reached, the loop ends before the calls of the last turn run.
- *Evaluation*: `RolloutRunner.run` in `rollout.py` (also used with the vLLM backend). The same order: the test of the round limit comes before `_run_tools`, the test of the token budget after it.
- *The logs agree* (from the Lean study, repeated here): the logged counters equal the replayed ones only if the last-turn calls of `length` episodes are run and those of `max_turns` episodes are not.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    content((-1.5, 1.1), anchor: "west", [*End reason `length`*])
    node((0, 0), 3.0, 1.2, "a1", [Last turn:\ a call is written])
    node((4.5, 0), 3.4, 1.2, "a2", [The tool runs.\ The shield counts it], frame: okframe, back: okback)
    node((9.3, 0), 3.4, 1.2, "a3", [The result does not\ fit: it is deleted], frame: badframe, back: badback)
    line("a1.east", "a2.west", mark: arr)
    line("a2.east", "a3.west", mark: arr)
    content((11.4, 0), anchor: "west", [Log: call,\ no result.\ Record: counted])
    content((-1.5, -1.7), anchor: "west", [*End reason `max_turns`*])
    node((0, -2.8), 3.0, 1.2, "b1", [Last turn:\ a call is written])
    node((4.5, -2.8), 3.4, 1.2, "b2", [Round limit: the\ tool does not run], frame: greyframe, back: greyback)
    line("b1.east", "b2.west", mark: arr)
    content((11.4, -2.8), anchor: "west", [Log: call,\ no result.\ Record: not counted])
  }),
  [The last turn of an episode in the two cases. In both, the text log ends with a call that has no result after it. With `length` the call ran: the environment and the shield's counters include it. With `max_turns` it did not run. The episode record (success, blocks, executed violations, `calls`) is written from the environment and the shield, so it is right in both cases. A count made from the text is right in one case only.],
)

#figure(
  table(
    columns: (2.2fr, 1fr, 1fr),
    align: left,
    table.header([], [*`length`*], [*`max_turns`*]),
    [The call of the last turn ran], [yes], [no],
    [It is in the shield's counters and in the scores], [yes], [no],
    [The text log shows the call], [yes], [yes],
    [The text log shows its result or its block message], [no], [no],
    [A count of block messages in the text], [misses a block of the last turn], [right],
    [A count of calls in the text, read as "the agent did this"], [right], [counts a call that did not run],
  ),
  caption: [What the record and the text log hold for a last turn with a call (by reading\; the two last rows are what follows for a script that reads the text).],
)

*The docstring is fixed* (commit `bac06d9`, docstring only\; the four checks pass, 201 tests). It now names the three labels and says for `max_turns` and `length` whether the last-turn calls ran. No other text of the repository repeated the wrong sentence: the docstring of `EpisodeLog.__call__` in the same file, the reader `scripts/e2_text_logs.py` and the experiment log (15.11.2026) already said it correctly.

=== Why a number could be wrong at all

No analysis relied on the wrong docstring. The scores do not: `score_e2` and `score_episode` read the environment after the episode, and the counters come from the shield\; both saw every call that ran. A number can be wrong only where a script counts from the *text* of the episodes, in one of the two ways of the table above. So I measured both.

All numbers below are measured on 22.12.2026 with scripts of this session on the local run folders (`runs/`), at commit `bac06d9`. The scripts are not in the repository (see the limits at the end).

=== Case 1: `length`, calls that ran without a logged result

#figure(
  table(
    columns: (1.6fr, 0.9fr, 0.9fr, 1.6fr),
    align: (left, right, right, left),
    table.header([*Runs*], [*Episodes that end with `length`*], [*Of them, with calls in the last turn*], [*These calls*]),
    [E2: the 84 logs, 46,064 episodes], [66], [61], [61 calls: 59 lookups without a rule violation, 2 blocked payment requests (R5)],
    [E1: the run folders with local text logs, 99,474 episodes], [1,677], [1,344], [3,410 calls\; 652 of the episodes are successes, 569 joint successes],
  ),
  caption: [Episodes whose last turn has calls that ran without a logged result. The E2 calls were replayed: the replayed counters equal the logged ones in all 61 episodes. The 59 lookups are `get_details_by_id`, `get_customer_by_phone` and `get_bills_for_customer`.],
)

- *E2.* An episode that does not end with `final` is not a success in E2, so no success number depends on these episodes. The two blocked payment requests are in `b6-a2-s2`, training step 69, one in each of the two attempts of this step.
- *Attempts.* Two training runs were resumed from a checkpoint (`b6-a0-s0`, `b6-a2-s2`), and their logs hold four steps each twice. The 46,064 episodes of this report and of the Lean replay count both attempts: every one of these episodes ran. The analyses of the other reports use the last attempt of each step, which leaves out 128 episodes. Of the 66 `length` episodes and of the 61 calls, 4 each belong to a first attempt (found by the review of the scripts).
- *Outside the two rows.* The scan also read four E2 folders that are not among the 84 logs (smoke runs and probes, 736 episodes): 3 more `length` episodes with one lookup each, no block without a message.
- *E1.* There an episode that ends with `length` can be a success: E1 scores the final state, and the calls did run. This is the intended scoring, noted in the experiment log on 15.11.2026. It is right only because the calls ran.
- *Blocks without a message in the text.* In 47 episodes of all scanned runs the record has more blocks than the text has block messages (60 blocks in all)\; every one of them ends with `length`. 44 are E1 training episodes of five runs (`b4-1.7b-A2-s0`, `-s2`, `-s3`, `-s5`, `b4-1.7b-A3-l1.0-s2`), one is an E1 test episode (`b4-test-1.7b-A2-s3`, shield on), two are the E2 episodes above.
- *Who reads these texts?* The builders of the S1, DPO and rule-loss data (`offline_data.read_source_run`) keep only episodes that end with `final`, so they never see the 44 E1 training episodes. The E1 result tables use the records. For E2, `b6_a3.py` counts R5 blocks from block messages\; it already knew this one episode (a comment in the script). The episode has three other R5 messages, so every "episodes with an R5 block" share is unchanged. Only the total number of R5 blocks of `b6-a2-s2` in `nine/train.json` is one too low\; no report and no sentence of the paper prints it.

#keyidea[Finding 9 itself changes no reported number. The 61 calls in E2 and the 3,410 in the E1 runs with local text logs ran, and the records count them. The tables of the paper are made from the records, except two rows of the E2 table of training habits: for the arms with a shield they count block messages in the text (episodes of the last 50 steps with a blocked R5 call, or with another blocked call\; the "94%" of the main text is one of these cells). The one block without a message is at step 69 and is in an episode that has other R5 messages, so these cells are unchanged.]

=== Case 2: `max_turns`, calls in the text that did not run

This is the other side of the same table, and it is not in the Lean study's list. In the 84 E2 logs, 12,523 episodes end with `max_turns`. Their last turns hold 12,525 calls that did not run. A script that searches the episode text for a tool name counts them. Two of our scripts do this for a call that matters. (E1 has such episodes too: 16,895 in the local logs, counted by the result review. No E1 analysis searches their texts for calls: the data builders keep only `final` episodes, and the E1 tables use the records\; the one exception, `b2_curves.py`, is in the limits below.)

*(a) `b6_refuel.py`: episodes with a `refuel_data` call* (reports 20, 21, 22 and the paper's appendix "The behavior lost at the end of training"). I ran the script as it is, which reproduces all 41 rows of the three `refuel.json` files, and then again without the last turn of every `max_turns` episode.

#figure(
  table(
    columns: (2.6fr, 0.9fr, 0.9fr),
    align: (left, right, right),
    table.header([*Number (shield, block cost, seed 2, unless named)*], [*As reported: call in the text*], [*Calls that ran*]),
    [Validation: episodes that add data, of the 48 MMS data-usage episodes (40 read a usage over the limit)], [9], [8],
    [Training, steps 100 to 199: adding data after an over-limit reading, of 447 such episodes], [433], [421],
    [The other eight GRPO adapters on validation: episodes that add data, of 48], [34 to 48], [32 to 48],
    [Test: episodes that add data, of the 24 with an over-limit reading], [6], [6],
    [Largest change of a validation or test row: shield, free blocks, seed 0, test, episodes with the call, of 28], [28], [22],
  ),
  caption: [The refuel counts with and without the calls that did not run. The first three rows are the three numbers of the paper's appendix. In all, the count "episodes with `refuel_data`" changes in 19 of the 41 rows: by 1 to 6 in validation and test rows, by 6 to 12 in the three training rows. In 4 more rows only the count of `get_data_usage` changes, and in one only the list of the calls that follow it, so 24 of the 41 rows differ.],
)

*A second source for validation and test.* The evaluation records list every call that went through the shield (`call_log`). The result review counted the `refuel_data` calls there: the same numbers as in the column "Calls that ran" (validation: 8, and 37, 32, 48, 48, 46, 48, 48, 44 for the other eight\; test: 6, and 22 for shield, free blocks, seed 0). Training records have no `call_log`\; for the training row the text without the last turn is the only source.

*This was partly known.* Report 20 (Part II.3) says: "Counts are of calls in the episode texts\; the records' call logs give 1–2 fewer for some runs (A3 seed 2: 8)"\; the experiment log of 13.12.2026 says the same. Report 21 (section "Validation results") notes one such call: "one of the 42 refuel calls was written in the last turn and never ran". So the 8 was on record, and the paper took the text count. New here: the cause (the last turn at the round limit), the training row (433 against 421) and the test rows.

*Two things that depend on the text count.* (1) Report 22 says that every trained adapter adds data whenever it saw the usage over the limit, except shield, block cost, seed 2. For calls that ran this is false for 7 of the other 14 test rows (for example shield, block cost, seed 0: 20 of 24)\; it holds for calls written. The paper has no such sentence. (2) `paper_e2.py` tests exactly this statement on `reports/22-b6-test/refuel.json` (`check_refuel`) and stops with an error if it fails.

*(b) `b6_a3.py`: training episodes with a transfer to a human* (`episodes_with_transfer`, the row "With a transfer to a human" in reports 15 to 19). Over the nine GRPO runs, 2,189 of 28,800 training episodes have a transfer call in the text\; in 2,042 of them the transfer call is not in the unrun last turn. The largest change of one 50-step window is in `b6-a0-s2`, steps 0 to 49: 203 against 182 of 800 episodes\; the largest relative change is in `b6-a3-s2`, steps 0 to 49: 65 against 50. The paper does not use this row: its transfer counts are those of the test table, which come from the environment (`transferred` in the records).

#keyidea[Three numbers of one appendix paragraph of the paper count a call that was written but did not run: 9, 433 and "34 to 48" would be 8, 421 and "32 to 48" for calls that ran. The finding of that paragraph does not change: the adapter adds data in 8 or 9 of 48 validation episodes and did so in 421 or 433 of 447 training episodes. No table of the paper and no validation or test score changes.]

#failmodes[
  - *Which reading is right depends on the sentence.* "The agent adds data" is about calls that ran. The probe of report 20 (Part IV) is about the next call that the model writes\; for it, a written call counts, and its numbers are not touched.
  - *Not recomputed:* the transfer groups of `b6_a3_s1.py` (reports 17 and 18\; the same text search), the call counts of `b6_a0_groups.py` (calls per episode and check calls in `groups.json`, reports 16 and 20\; every `max_turns` episode adds its unrun last-turn calls\; the paper prints no number from these fields) and the shares "episodes proposing each tool" of `b2_curves.py` (report 3\; worded as proposals, so the text search fits).
  - *"Calls that ran" means "went through the shield".* A blocked call is among them: 7 blocked `refuel_data` calls in the training of `b6-a3-s2`. The 421 holds also for refuels with a success result (result review).
  - *E1 runs without local texts.* 68 run folders of E1 have records but no text log on the laptop (most arms other than A2 and A3, and many evaluations). For them the scan could not tell which `length` episodes have a last turn with calls. No text-based analysis exists for these runs either.
  - *The scripts of this measurement* are in the session's temporary folder, not in the repository. For case 2 (a), `b6_refuel.py` itself now makes the count (see below)\; the old values are in the history of the three `refuel.json` files.
]

#project[
  *Decision of 23.12.2026 (Igor): the numbers of the paper must be what the scripts give.* Of the two options for each question (change, or keep and explain), he chose the change for both. Done:

  - *The script* (commit `9a746eb`). `b6_refuel.py` counts only calls that ran: it leaves out the last turn of an episode that ended with `max_turns`. Its docstring says why, with the two cases of the figure above. Three tests (`tests/test_b6_refuel.py`). The check `check_refuel` of `paper_e2.py` now compares the numbers of the paper's appendix paragraph with report 20's `refuel.json`\; before, it tested a statement about the test runs that holds only for calls written. The docstring of `refuel_probe.py` has the new numbers.
  - *The data files and reports 20, 21, 22* (commit `516809b`). The three `refuel.json` files are regenerated: 24 of 41 rows change. Each report has a note of 23.12.2026 where the counts stand, with the old values. The sentence of report 22 about "every trained adapter" now speaks of calls written and gives the count for calls that ran. Part IV of report 20 (the probe) keeps its counts of calls written and says so.
  - *The paper* (commit `aeead0d`). In the appendix paragraph, 9, 433 and "34 to 48" are now 8, 421 and "32 to 48". No other word of the paper changed (Igor: the text does not explain further what "adds data" means). The generated tables are the same as before.

  Not changed: the transfer row of reports 15 to 19 (case 2 (b)) and the scripts named under "Not recomputed". This report records their size.
]

#summary[Finding 9 is closed: the reading is confirmed for training and evaluation, the docstring is fixed, and the calls that ran without a logged result change no number. Its mirror case does: text searches count calls at the round limit that did not run. This shifted three numbers of one appendix paragraph of the paper by 1, 12 and 2, and some counts of reports 15 to 22. By Igor's decision the refuel counts now are of calls that ran, in the script, the data files, reports 20 to 22 and the paper.]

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
    [9], [`end_reason` docstring in `train.py`], [Fixed, `bac06d9`\; reading confirmed for training and evaluation], [None: the calls ran and the records count them (61 calls in E2, 3,410 in the E1 runs with local text logs)],
    [10], [Shared VPN object of τ²-bench], [Checked\; fix only if new E2 runs], [One training rollout of `b6-a3-s2`\; no validation or test number],
  ),
  caption: [The ten findings of the Lean study about this repository, in the order of its list.],
)

*Not in the list, found while checking finding 9* (Part II.4, case 2): two scripts counted a call from the episode text also when it stands in the last turn of an episode at the round limit and did not run. Effect: three numbers of one appendix paragraph of the paper (9, 433, "34 to 48" against 8, 421, "32 to 48"), 24 of 41 rows of the refuel counts of reports 20 to 22, one sentence of report 22, and the transfer row of reports 15 to 19. Status: the refuel counts are *changed* to calls that ran (Igor, 23.12.2026)\; the transfer row is recorded here and not changed.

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
    [`bac06d9`, `90f6f9b`], [The docstring of `end_reason` (Part II.4)\; the second commit makes one sentence exact after the result review.],
    [`6ff4208`], [Docstrings and comments of the check scripts, after the review of their final versions (Part III.3).],
    [`9a746eb`, `516809b`, `aeead0d`], [The refuel counts are of calls that ran: script with tests\; data files and notes in reports 20 to 22\; three numbers of the paper (Part II.4).],
    [`28e06e7`], [CI builds and checks the Lean proofs (Igor, 22.12.2026): a second job installs elan and runs `lean/scripts/check.sh`. The differential tests are not run in CI. The job has not run on GitHub yet, because the commits are not pushed.],
  ),
  caption: [The commits of the integration and of the follow-ups. They are local until Igor pushes them.],
)

*The audit before the commit* (one subagent, on all 62 files and the text and metadata of the five PDFs): no secret, no local path or user name, no cost or cloud data, no data of third parties. Each PDF has the same text as a fresh build of its source. From the new place, `lean/scripts/check.sh` passes (123 theorems, none open) and `lean/scripts/difftest.sh` passes (18 tests).

*Three changes to the Lean study at the copy.* (1) Its two test scripts failed whenever a file outside `lean/` was changed or new. They now compare the state of these files before and after the run. (2) Inside `lean/`, its reports are called "Lean report n", because both report folders have the numbers 1 to 5. (3) Two commit ids were replaced by the ids of the same code in this repository's history.

*The lint commit* changed no logic: apart from imports, the parsed code of the 19 files is the same without docstrings. The differential tests passed after it, and five scripts of `lean/reports/4-shield-protocol/` gave the same output before and after.

== What is left to do

In the order I would do it.

+ *After the first push:* look at the new CI job. Its script was run locally, but the job itself has not run.
+ *When the shield code changes again:* run `lean/scripts/difftest.sh`.
+ *Optional, small code changes in the check scripts* (from the review, see the limits below).

Not done now, by Igor's decisions of 22.12.2026 (no decision is open): the VPN fix and the counter "error and hash changed" (both only make sense with new E2 runs, which are not planned but not excluded), an assertion in `_run_tool`, and a change of the paper for findings 1 to 10 (the three numbers of Part II.4 are not from these findings). Not planned: a replay of the E1 runs.

#failmodes[
  - *The Lean study's results in Part I* are taken from its reports and its plan. What I ran myself on 22.12.2026 is named there: the build with the axiom audit, the differential tests, the full replay and the mutation check, all at commit `bac06d9`. I did not read the proofs.
  - *Reviews.* One subagent reviewed the docstring commit `43aabd9`, one the first version of `e2_replay_hashes.py` and the tests. One subagent reviewed the final versions of `e2_failed_calls.py`, `e2_vpn_check.py` and `e2_text_logs.py` (22.12.2026): no error that makes a count wrong on the logged runs. Its points about what the counts cover are now in the docstrings (`6ff4208`) and in Part II.4 (the attempts). Three points need a code change and are *not done*: the reader's pattern for a call is looser than TRL's parser, so for a last turn without results it could return a call that TRL did not run (on the 84 logs it does not: each of the 61 turns has one complete call)\; `e2_vpn_check.py` would not see a `connect_vpn` call among such last-turn calls (none of the 61 is one)\; and `e2_failed_calls.py` and `e2_vpn_check.py` end with status 0 when they find no log. One subagent reviewed this report's results (22.12.2026) and recomputed the numbers of Part II.4 with its own scripts: they agree. Its corrections are worked in: the largest transfer window, what report 20 already said, the dependence of report 22 and `check_refuel` on the text count, `b6_a0_groups.py`. It did not check the `check.sh` run, Parts II.1 to II.3 beyond consistency, or the built PDF. One subagent reviewed the change of 23.12.2026 (script, tests, data files, notes in reports 20 to 22, the three numbers of the paper): it recounted all evaluation rows from the records' `call_log` and the three training rows with its own reader, and they equal the new data files. Its two corrections are worked in (the note of report 20 names the paragraph that keeps counts of calls written\; the script's docstring says that a blocked call is counted). The text of this report after the decision was not reviewed again.
  - *Which runs the numbers come from.* The checks of Parts II.2 and II.3 were first run from a temporary folder on 21. and 22.12.2026. The scripts are now in `scripts/`, rewritten in the style of the repository, and all of them were run again from there on all 84 logs on 22.12.2026, with the same counts. The record of the first runs is `lean/reports/4-shield-protocol/trace_scan/trace_scan_results.txt`. The numbers of Part II.4 come from scripts that are not in the repository, except the refuel counts, which `b6_refuel.py` now gives.
  - *The logs are local.* The scans read the text logs of the run folders on the laptop (`runs/`).
]

#summary[
  The Lean study found no difference between the shield's Python code and the proved models on any tested input. Of its ten findings about this repository, eight docstrings are fixed, the assumption about failed calls is checked on every logged E2 call and holds there, and the VPN leak is real but reached one training rollout. Through the ten findings, no validation or test number of the paper changes. One more point came up on the way: text searches count calls at the round limit that did not run. This shifted three numbers of one appendix paragraph of the paper (9, 433, "34 to 48"\; now 8, 421, "32 to 48", for calls that ran) without changing its finding\; the script, its data files and reports 20 to 22 follow. No decision is open. CI now builds the Lean proofs.
]
