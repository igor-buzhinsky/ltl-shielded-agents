# Plan: Lean proofs for the past-time LTL shield

"The study repository" in this file means the rest of this repository: the Lean work was a
repository of its own while the entries below were written.

## Status

| Step | State | Where |
|---|---|---|
| M0. Setup | done 14.12.2026 | Lean 4.36.0 (elan), Lake project `LtlShield`, no Mathlib |
| M1. Syntax and semantics | done 15.12.2026: all 12 laws proved, no `sorry` | `LtlShield/Formula.lean`, `Semantics.lean`, `Laws.lean`; Lean report 1 |
| M2. Monitor, structural version; theorem T1 | done 17.12.2026: T1 proved (`run_correct`, `check_after_run`), no `sorry` | `LtlShield/Monitor.lean`, `MonitorCorrect.lean`; Lean report 2 |
| M4. Rule patterns | done 19.12.2026: all 35 theorems proved, no `sorry` | `LtlShield/Patterns.lean`, `Count.lean`, `PatternsCorrect.lean`; Lean report 3 |
| M3. Shield protocol; theorems T2-T5 | done 21.12.2026: T2-T5 and all 66 theorems proved, no `sorry`; statements accepted by Igor on 21.12.2026 | `LtlShield/Shield.lean`, `ShieldSteps.lean`, `ShieldCorrect.lean`, `ShieldExample.lean`; Lean report 4 |
| M6. Differential tests against the Python code | done 21.12.2026: no difference found; 20,000 generated cases per generated comparison (seed 20261221; 1,613 to 12,567 distinct; `check_request_before_pay`: one case), 36 of 37 mutants caught; no file of `LtlShield/` changed | `tests/lean/Difftest.lean`, `tests/difftest/`, `scripts/difftest.sh`; Lean report 5 |
| Follow-ups of Lean report 5, Part VII | 2b (shield methods one by one) and 3a (all small formulas and traces): done 22.12.2026, no difference found; 2a (replay of the logged E2 episodes through the Python shield and the Lean model): done 22.12.2026 at study commit `43aabd9`, all 46,064 episodes (1,060,988 calls through the shield), no difference between Python shield, model and logs; 1a, 1b, 3c: not planned | `tests/difftest/test_methods.py`, `test_exhaustive.py`, `replay_e2.py`, `scripts/replay_e2.sh`; Lean report 5, Parts VIII and IX |
| M5. Array refinement (stretch) | dropped (Igor, 22.12.2026) | |

Python code modelled: study repository at commit `81e9ef8` (15.12.2026), files
`src/ltl_shielded_agents/shield/{formulas,monitor,shield}.py` and, for M4,
`src/ltl_shielded_agents/envs/e2_rules.py` (`paid`, `all_of`, `none_of`, the formula of
`check_request_before_pay`). These four files are unchanged up to `3d05cb4` (17.12.2026;
checked with `git diff 81e9ef8 HEAD` at the start of M4). The three shield files are unchanged
since `31f8b9f` (14.12.2026), the commit that M1 followed.

M3 also models the function `wrapper` of `src/ltl_shielded_agents/shield/wrapper.py`. The
four files of `shield/` (`formulas`, `monitor`, `shield`, `wrapper`) are unchanged from
`81e9ef8` to `9951bfc` (18.12.2026; checked with `git diff 81e9ef8 HEAD` at the start of M3).

M6 compared the models with the study repository at commit `d8163ca` (21.12.2026). The five
files (`shield/{formulas,monitor,shield,wrapper}.py`, `envs/e2_rules.py`) are unchanged from
`81e9ef8` to `d8163ca` (checked with `git diff 81e9ef8 HEAD` at the start of M6). When one of
them or a model changes, run `scripts/difftest.sh` again (P4).

22.12.2026: the study repository is at `43aabd9` ("Shield docstrings: say exactly what the code
does"). It changes `shield/shield.py` and `shield/formulas.py` in docstrings only (the parsed
code without docstrings is the same as at `d8163ca`); the other three files are identical.
`scripts/difftest.sh` passes at `43aabd9` (18 tests).

## Steps

* **M0. Setup.** elan, Lake project, check script, report template.
* **M1. Syntax and semantics.** `Formula A` with abstract atoms; `sat v tr i φ`, the textbook
  semantics of past-time LTL at position `i` of a finite trace. This is the trusted
  specification. First laws (expansion laws).
* **M2. Monitor, structural version.** The update of `Monitor._value` as a recursive function
  on formulas. **T1:** after any non-empty trace the monitor's value of every formula equals
  `sat` at the last position. Also `_empty_value`.
* **M4. Rule patterns.** `precedence`, `absence_after`, `at_most k`, `response_end`, and E2's
  `paid` and `check_request_before_pay`, each characterised in first-order terms.
* **M3. Shield protocol.** `propose` / `executed` / `failed` and the modes. **T2:** with the
  shield on, every step rule holds at every position of the executed trace. **T3:** a call is
  blocked iff appending it would violate a step rule. **T4:** a blocked or failed call leaves
  the state unchanged. **T5:** with the shield off, `executed_violations` equals the number of
  violating positions.
* **M6. Differential tests.** The Lean monitor compiled to an executable; a Hypothesis harness
  here compares it with the Python monitor (using the study repository's `.venv`, read-only).
* **M5. Array refinement (stretch).** The array-indexed monitor with shared subformulas equals
  the structural one. Dropped on 22.12.2026: indexing and sharing are tested (Lean report 5).

## Decision log

| Date | Decision |
|---|---|
| 14.12.2026 | Full plan M0-M6 accepted, order M0, M1, M2, M4, M3, M6, M5 optional. |
| 14.12.2026 | No Mathlib at the start. |
| 14.12.2026 | The M6 harness may use the study repository's `.venv` (read-only). |
| 14.12.2026 | Steps are documented in Typst reports, bottom-up. Subagent reviews for non-trivial code and reports. |
| 14.12.2026 | Rules P1-P6 of `AGENTS.md` approved (Lean report 1 still calls them proposed). Claude commits at the end of each step without asking, after `scripts/check.sh` passes. |
| 15.12.2026 | M2 design (Claude): state = `Option (Formula A → Bool)`; T1 stated as `run_correct` (via `finalValue`) and `check_after_run`; proof through the invariant `Describes`. Statements wait for Igor's acceptance (Lean report 2, Part V). |
| 17.12.2026 | Igor accepts the statements of `run_correct` and `check_after_run` (now frozen by P1) and the empty-trace convention `emptyValue` (Lean report 2, Part II.4, point 4). |
| 17.12.2026 | Igor: the count in the theorems about `at_most` is `countBelow` (`Count.lean`): a recursive count over a property `Nat → Prop` with a classical `if`, `noncomputable`. It is a trusted definition, changed only with his approval. |
| 17.12.2026 | M4 design (Claude): pattern models take abstract atoms as arguments (`paid`, `checkRequestBeforePay`); `anyOf` takes the first formula and the rest, `atMost` takes `k : Nat`, so Python's error cases cannot be written; assumptions about atoms are inline hypotheses on `v`; every characterisation holds at every position. Statements wait for Igor's acceptance (Lean report 3, Part VII). |
| 19.12.2026 | Igor accepts the statements of Lean report 3, Parts IV and V (now frozen by P1), and `countBelow` as written; P1 now names `Count.lean`. Assumptions about atoms stay inline hypotheses on `v`; `responseEnd_iff_of_exclusive` stays stated for two formulas. |
| 19.12.2026 | Igor: the docstrings of the study repository that need clarification (first: `at_most`, Lean report 3, Part IV.4) are noted and will be revised at the end of the analysis, not now. Keep a list as further cases appear. |
| 19.12.2026 | Igor (M3): a run is a list of calls, each an event with the outcome it has if accepted (`ran changed` or `raised`); one driver function models `wrapper`; ill-formed call sequences cannot be written as a run, and the per-method functions return `none` where Python raises. The executed trace is defined from the shield's answers (allowed and ran), not from its records. |
| 19.12.2026 | M3 design (Claude): rule ids are strings and keep their order; `Spec` has `writes : E → Bool` for `harmful_executed`; the message text and `candidates` are left out, so the two blocking modes behave alike; the pending call stores the result of the check, as Python does. T2 holds at every position; T5 counts a position once and is stated for every mode; T2, T3, T5 mention only `sat` on the executed trace, the T4 statements about the shield mention its state. Statements wait for Igor's acceptance (Lean report 4, Part VIII). |
| 21.12.2026 | Igor asked for the check of Lean report 4, decision 8. Result, by reading τ²-bench at `033bf08` (not run; the second half found by the review subagent): with arguments of the right types, no telecom tool changes a database and then returns an error on the data E2 loads (two paths remain for inconsistent data: `refuel_data` through `_apply_one_time_charge`, and `sync_tools`). With a wrongly typed argument, the phone tools `set_apn_settings` and `set_network_mode_preference` change the state and return an error, so "a failed call had no effect" is false for E2 in general. Lean report 4, Part II.9. An assertion for this in the study is an entry of the list below. |
| 21.12.2026 | Igor: another Claude session scanned the logged E2 runs (study repository at `d8163ca`) for failed calls of `set_apn_settings` and `set_network_mode_preference`: none in 1,057,471 tool calls, and all 4,794 failed calls fail before any change (by reading). It then replayed the 46,064 logged episodes with τ²-bench's database hashes: no failed or blocked call changed a hash, and every replayed result equals the logged one. Scripts in `scripts/` of the study repository (`e2_failed_calls.py`, `e2_replay_hashes.py`), result in `reports/4-shield-protocol/trace_scan/`; Lean report 4, Part II.9 refers to it. Claude in this repository reran only the scan of the two tools. |
| 21.12.2026 | Igor accepts the statements and definitions of Lean report 4 (T2-T5, the T4 statements, `callStep`, `runCalls`, `execTrace`; now frozen by P1) and the other decisions of its Part VIII.2 as they stand: T5 for every mode; the T4 statements about the shield mention its state; `Spec` keeps `writes`; only the upper bound on `harmful_executed`; the docstring list stays a list, nothing is changed in the study repository; no further reading of the analysis code. |
| 21.12.2026 | Igor accepts the M6 design (Claude): a second Lake target `difftest` that calls the definitions of `LtlShield/`; JSON lines; Hypothesis on the Python side with a fixed seed. Three choices limit the word "tested": atoms are numbers and Python computes the valuation with the real `holds`; the shield is driven by the real `wrapper` with test tools; inputs are small (traces up to 12 events), because the structural model recomputes the past. The forbidden constructs of P2 apply to `tests/lean/` too (sentence added to P2 in `AGENTS.md`; approved by Igor on 22.12.2026). Igor asked for follow-up suggestions for the three choices: Lean report 5, Part VII. |
| 21.12.2026 | M6 (Claude): the atom tests were strengthened after the mutation check (events that fit the atom); `Lookup` of `e2_rules.py` is included in the atom generators. One mutant survives by design: a wrong `Atom.holds` changes both sides alike. |
| 22.12.2026 | Igor, on the decisions of Lean report 5: (1) the revised wording of P2 is approved; (2) do follow-ups 2b and 3a, and postpone the decision on 2a (replay of logged E2 episodes through the model); (3) a wrong `Atom.holds` is accepted as a named limit of the tests (no Lean model of atoms); (4) `scripts/difftest.sh` is run whenever the Python shield code or a model changes, and it stays outside `scripts/check.sh`; (5) M5 will not be done. The outcomes of the follow-ups go into Lean report 5. |
| 22.12.2026 | Igor: the list "Docstrings of the study repository to clarify" is renamed to "Possible problems in the study repository to address". What is done about its entries is decided and documented in the study repository, not here; this file does not record it. |
| 22.12.2026 | Igor: the check of the shared VPN object of τ²-bench (another Claude session; `trace_scan/`, section 9) is committed here. Igor: go ahead with follow-up 2a (replay of the logged E2 episodes through the Lean model), on all logged episodes. |
| 22.12.2026 | 2a design (Claude): each logged episode is replayed through a fresh `E2TelecomEnvironment` (real grounded specification, real `wrapper`, real tools) and sent to the Lean executable as a `shield` case; the model is compared with the Python shield and with the logged counters and `call_log`. The run of an episode: the calls that fit a tool's signature; outcomes observed from outside the shield; the calls of a last turn without a logged result count as run if the episode ended with `length` and as not run if it ended with `max_turns` (read from `rollout.py` and `train.py` of the study after two wrong readings of the log, which showed as differences between log and replay, never between Python shield and model; Lean report 5, Part IX.2). |
| 22.12.2026 | Igor: all proofs in `LtlShield/` are by Claude Fable 5.2. Lean reports 1 to 5 were updated on 22.12.2026; each has a note on top. |

## Possible problems in the study repository to address

Points about the study repository that the work here has found: docstrings that say less or
something else than the code does, and possible checks of assumptions. The list was started by
Igor's decision of 19.12.2026 under the name "Docstrings of the study repository to clarify".
The work on the Lean proofs changes nothing outside this directory; changes of the study's
code and docstrings are made with the study's own review.

The docstring entries quote the study repository at commit `81e9ef8`, the commit that the
models follow (the entry about `train.py`: commit `43aabd9`). What is done about an entry is decided and documented in the study repository;
this list does not record it.

| Where | What | Found in |
|---|---|---|
| `formulas.py`, `at_most` | The summary line "p holds at most k times so far" is true for the enforced rule, not for the formula at one position. | Lean report 3, Part IV.4 |
| `shield.py`, `ShieldStats.calls` | "Proposed calls (executed and blocked)": calls that were allowed and whose tool raised an error are counted too. | Lean report 4, Part VI.2 (C3) |
| `shield.py`, `ShieldStats.harmful_executed` | "Violating calls that ran and changed the persistent state": the code also requires that the tool is in `spec.writes`. | Lean report 4, Part VI.2 (C3) |
| `shield.py`, `Shield.propose`, `executed`, `failed` | "the caller must run it and then call `executed`": or `failed` if the tool raises. "The call accepted by the last `propose`": the last *accepted* one; a blocked `propose` in between keeps the pending call, and a second accepted `propose` overwrites it without a record. Without a pending call the two methods raise `AttributeError`. | Lean report 4, Parts III.2 and VI.2 (C5) |
| `shield.py`, `Shield.reset` | Does not clear a pending call; `executed` after `reset` commits values computed before the reset. Not reachable through `wrapper`. Could be a code change (delete `_pending`) instead of a docstring change. | Lean report 4, Part III.2 (C7) |
| `shield.py`, `Shield.failed`, `CallRecord.failed` | "A failed call had no effect" is an assumption about the tools; neither the shield nor `wrapper` checks it (in `envs/e2_telecom.py`, `_run_tool` can mark the state as changed and then raise; by reading τ²-bench, `set_apn_settings` and `set_network_mode_preference` do this when an argument has the wrong type: Lean report 4, Part II.9). The record of a failed call keeps its list `violated`. | Lean report 4, Part VI.2 (C6) |
| `shield.py`, `Shield.end_violations` | Does not mention the empty-trace convention (the docstring of `Monitor.end_violations` does). | Lean report 4, Part VI.2 (C8) |
| `envs/e2_telecom.py`, `_run_tool` (not a docstring: a possible assertion or test) | If `response.error` is set, the two database hashes are unchanged. This would test the assumption "a failed call had no effect" for E2, which reading τ²-bench shows to be false for `set_apn_settings` and `set_network_mode_preference` with a wrongly typed argument (first test cases). The logged E2 runs contain no such call (`reports/4-shield-protocol/trace_scan/`). | Lean report 4, Part II.9 |
| `train.py`, `end_reason` | The docstring says that when the token budget is used up, "the rollout ends with an assistant turn whose calls were not run". For the end reason `length` the calls were run and only their results were dropped (the logged counter `calls` includes them; comment in `rollout.py`: "drop this step's results"; 61 of the 66 logged episodes that end with `length`, one such call each). The sentence fits `max_turns`. | Lean report 5, Part IX.2 |
| τ²-bench `user_tools.py` as used by E2 (not a docstring: a possible check) | `connect_vpn` stores the class-level object `default_vpn_details`, and the setup function `break_vpn` changes it; by reading, a broken VPN then leaks into later environments of the same process. A check on the logs is in `reports/4-shield-protocol/trace_scan/` (section 9 of `trace_scan_results.txt`). | Lean report 4, Part II.9 |
