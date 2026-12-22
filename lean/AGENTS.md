# Instructions for coding agents

This directory holds Lean 4 proofs about the past-time LTL shield of the study. It is a
folder of the study repository: the study code is in the root of the repository, one folder
up (`..`). The `AGENTS.md` of the root applies too; this file adds the rules for the work in
this directory. Of the root's Python checks, black and ruff cover the Python files here;
pyrefly and the root's pytest do not (the tests here run through `scripts/difftest.sh`). The owner is Igor Buzhinsky. The goal: the study gains a proven reference for
its monitor, its shield protocol and its rule patterns. All proofs in `LtlShield/` are by
Claude Fable 5.2.

What a proof here shows: a property of a *Lean model* of the Python code. The model is tied to
the Python code by reading (each definition names the Python function it models) and by
differential tests (step M6). Never write or say that the Python code "is verified".

## Read first

1. `docs/PLAN.md`: steps M0-M6, their status, the decision log.
2. The last report in `reports/`.
3. `docs/REPORTS.md` before writing a report.

## Layout

| Path | Content |
|---|---|
| `LtlShield/Formula.lean`, `LtlShield/Semantics.lean` | Trusted specification: syntax and semantics |
| `LtlShield/Count.lean` | Trusted definition `countBelow` (used in the statements about `atMost`), with proved facts |
| `LtlShield/*.lean` (other) | Models of the Python code, theorems |
| `LtlShield.lean` | Root file: imports every module, so `lake build` checks all of them |
| `scripts/check.sh` | Build and safety checks; run before every commit |
| `tests/lean/Difftest.lean` | Executable `difftest` for the differential tests (M6): harness code that calls the models; not a default Lake target |
| `tests/difftest/` | Hypothesis tests that compare the Python code with the executable; `mutation_check.py` |
| `scripts/difftest.sh` | Builds the executable and runs the differential tests; run when a model or the Python shield code changes |
| `scripts/replay_e2.sh` | Replays the logged E2 episodes of the study (`runs/`, local) through the Python shield and the Lean model (`tests/difftest/replay_e2.py`); about 18 minutes with `-j 8` |
| `docs/PLAN.md`, `docs/REPORTS.md` | Plan with status and decisions; how to write reports |
| `reports/<n>-<name>/` | Typst reports for Igor (`.typ`, `build.sh`, built `.pdf`) |

## Commands

```sh
lake build                       # check all proofs (Lean toolchain from `lean-toolchain`, via elan)
scripts/check.sh                 # build + forbidden constructs + list of open sorry's + path check
scripts/difftest.sh              # differential tests against the Python code (about 1.5 minutes);
                                 # run it when the Python shield code or a model changes;
                                 # the study code is taken from `..`, or from DIFFTEST_STUDY
python3 tests/difftest/mutation_check.py  # do the tests find deliberate errors? (about 16 minutes)
reports/<n>-<name>/build.sh      # build a report
```

## Rules in force

* **Work here stays in this directory.** A task about the Lean proofs changes only files of
  this directory. It does not create, change or delete a file in the rest of the repository
  (the study code, its tests, its reports) unless Igor asks for that change. This covers
  caches too: when the Python environment of the study is used (M6), set
  `PYTHONDONTWRITEBYTECODE=1`, keep pytest and Hypothesis caches in this directory
  (`-p no:cacheprovider`, a Hypothesis database path here), and do not run `poetry`/`pip`.
  `scripts/difftest.sh` and `scripts/replay_e2.sh` fail if the run changed or created a file
  outside this directory.
* **Reviews.** Before a non-trivial change of Lean code or a report is handed over, one
  subagent with a fresh context reviews it. For Lean, the reviewer checks what Lean cannot:
  that each *statement* and *definition* says what its comment and the report claim, and that
  each model definition matches the Python code it names. For reports: `docs/REPORTS.md`.
  One reviewer per change set. Findings are fixed or answered in the report or the commit
  message.
* **Reports.** Every step is documented in a Typst report (`docs/REPORTS.md`): bottom-up,
  with diagrams where they help, with the explanation of the step.
  Chat answers are short and point to the report.
* **Private information.** Never commit anything about Igor beyond his name and his work on
  this project, no e-mail addresses, no home directory paths (write `~` or a path relative to
  the repository), no secrets, no paths to private files. Do not describe what was removed.
* **Push back.** If Igor proposes something that is unlikely to work or costs much more than
  it gives, say so with the reason and an alternative before doing it. Then follow his decision
  and record it in `docs/PLAN.md`.
* **Commits.** Commit at the end of each step without asking, after `scripts/check.sh`
  passes (Igor's decision, 14.12.2026). Read `git diff --cached` and the commit message for
  private information first. No `git push` and no history rewrite without his
  explicit request.

## Rules P1-P6 (approved by Igor on 14.12.2026; reasons in Lean report 1, Part VII)

* **P1. The specification is trusted and frozen.** `Formula.lean` and `Semantics.lean` define
  what every theorem means; `countBelow` in `Count.lean` does the same for the theorems about
  `atMost`. Change them only with Igor's explicit approval, and say so in the
  next report. The same holds for the *statement* of a theorem that a report has presented: a
  statement is never weakened or given an extra hypothesis silently to make a proof pass.
* **P2. Proof rules.** No `axiom`, `unsafe`, `opaque`, `partial`, `native_decide`,
  `implemented_by` or `extern` in `LtlShield/` (`scripts/check.sh` searches for them and runs
  the axiom audit), and none of them and no `sorry` in `tests/lean/` (`scripts/difftest.sh`
  searches for them). `sorry` is allowed only in work in progress, and every report gives the
  list of open `sorry`s. A theorem counts as *proved* only if `lake build` passes and
  `#print axioms <theorem>` shows no `sorryAx` (only `propext`, `Classical.choice`,
  `Quot.sound` are accepted).
* **P3. Honest claims.** Three words with fixed meanings: *proved* (a Lean theorem about the
  model, by the rule above), *tested* (Python compared with the Lean model on generated or
  logged inputs; say how many and which), *trusted* (neither; say why). Every report has a
  short list of what is trusted.
* **P4. Pin the Python code.** A Lean definition that models Python code names the file and
  function in its doc comment. `docs/PLAN.md` records the commit of the repository that
  the model follows. When the Python shield code changes, compare before claiming anything
  for the new commit.
* **P5. Dependencies and installs.** The Lean version is pinned in `lean-toolchain`. Ask
  before adding a Lake dependency (Mathlib included), before installing software outside the
  repository, and before changing the toolchain version.
* **P6. Session end.** `scripts/check.sh` passes; status in `docs/PLAN.md` is updated; the
  report of the step is built; the step is committed.

## Lean style

* Doc comment (`/-- ... -/`) on every definition and theorem, in simple language. Comments in
  proofs explain the idea of a step, not the syntax, except in the proofs that a report walks
  through step by step.
* Prefer short explicit tactic proofs (`intro`, `constructor`, `cases`, `exact`, `rw`,
  `omega`, `simp only [...]`) to one opaque `simp`/`grind` call where the argument is the point.
  Automation is fine where the proof idea is not the point.
* Small modules. No premature generality: model what the Python code does.
