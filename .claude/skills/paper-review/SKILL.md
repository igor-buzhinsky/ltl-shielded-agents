---
name: paper-review
description: Run one review pass of the paper (docs/paper) with an independent reviewer subagent, record and verify its findings in report 29, and revise the paper after Igor's decisions. Passes - presentation, claims, method, numbers, citations, cold-read. Use only when Igor starts it with /paper-review.
argument-hint: "<pass> [extra input for the reviewer] | continue"
disable-model-invocation: true
---

# Paper review

One pass = one independent review of the paper and the work on its findings. The record of all
passes is report 29, `reports/29-paper-review/paper-review.typ`. Igor reads its decision sheet
(Part I.3); the parts after it hold the detail. He must not drown in findings: he decides only
what changes a number or a claim, and sees the rest as one line each.

Arguments: the name of a pass (`presentation`, `claims`, `method`, `numbers`, `citations`,
`cold-read`), optionally followed by Igor's extra input for the reviewer; or `continue`, to go
on with the pass that report 29 names as open. Planned order of the passes: as listed.

## Rules for every step

* Never push and never use `gh` (AGENTS.md). Commit locally; Igor pushes.
* Nothing in `docs/paper/` changes before Igor has seen the findings of the round.
* The repository is public. In the report: no venue names, no guesses about reviewers or
  acceptance. American spelling, simple language (AGENTS.md, docs/REPORTS.md).
* A finding that needs a new training or evaluation run is class A. Never launch a run here.
* At most three rounds per pass. What is still open after the third stays in the decision
  sheet as `open`.

## Step 0: model check

The main session of this skill is meant to run on Claude Opus 5.6. State your model. If you
are another model (for example Fable 5.2), tell Igor and wait for his confirmation before
step 1.

## Step 1: read and decide where you are

Read `AGENTS.md`, then in report 29 the decision sheet, the status table (Part I.4) and the
part of this pass, then `passes/<pass>.md` next to this file. The status of a pass is
`not started`, `in progress` or `done`. If it is `in progress`, or the argument is `continue`,
go to the step that the column "Next step" of the status table names; if the report and the
working tree disagree with that column (a session ended early), say so to Igor before going
on. A pass that is `done` may be run again: add a new section "Second review" to its part and
start at step 2 with a new reviewed commit; the round numbers go on from the last one.

Keep the status table current: update status, round and "Next step" (the exact step and what
it still needs) at every commit of steps 2, 6 and 8, not only at a hand-over.

## Step 2: freeze

The working tree must be clean. Build the paper (`docs/paper/build.sh`). If the build changed
`main.pdf`, commit it. The commit hash is the *reviewed commit* of the pass; write it into
the status table. It stays the same for all rounds of the pass: the number check and the diff
of the paper are always taken against it, so they show everything the pass changed. Make an empty folder in the scratchpad for the reviewer and copy into it only what the
pass file allows (for PDF-only passes: `main.pdf` and nothing else).

## Step 3: the reviewer

Start one subagent with the model that the pass file names (`fable` or `opus`), with a fresh
context. Build its prompt from the pass file. The prompt must say:

* what it may read, and that it reads nothing else (this is an instruction, not a sandbox:
  for PDF-only passes give it only the scratch folder's path);
* that it first states its exact model id;
* that it does its own pass first. Igor's extra input (if any) is not in the prompt: write it
  to `also-cover.md` in the scratch folder, name only the file in the prompt, and tell the
  reviewer to open it after its first list of findings is written;
* that it reports and does not edit: one findings file in the scratch folder, in the format
  of `passes/findings-format.md`, ordered by importance; "I found nothing here" is a valid
  result for a section;
* that it lists what it did not check.

The reviewer runs once per pass, in round 1. Rounds 2 and 3 start no new reviewer. `fable` and
`opus` are aliases: if the model id that the reviewer states is not `claude-fable-5-2` or
`claude-opus-5-6` as the pass file asks, stop and tell Igor before using its findings.

## Step 4: verify and classify

Check every finding yourself against the sources (the paper's text, data files, code, cited
papers). Then give each a class:

* **A**: the fix changes a number or what a claim says; or it needs a new
  run; or you disagree with the reviewer as a matter of judgment and the finding's importance
  is medium or high. Igor decides.
* **B**: wording, order or layout; the claim stays the same. A qualifier or a clearer wording
  that leaves the claim as it is belongs here. Applied by default after Igor
  has seen the list; he can veto.
* **C**: rejected, because a fact that can be checked refutes the finding (the source is
  quoted), or because you disagree as a matter of judgment and its importance is low.

Give every finding an importance (high, medium, low)
for the paper, separate from its class. Ids: pass letter, round, number, for example `P1-03`
(letters: P presentation, C claims, M method, N numbers, B citations, R cold read). A point
that is raised again in a later round gets a new id of that round with "from P1-03"; the old
row of the decision sheet gets the status `open, see P2-01`.

## Step 5: write the increment of the report

In the part of this pass, add a section for the round with:

* the reviewer (model id as it stated it), the reviewed commit, what it was allowed to read,
  Igor's extra input, what it did not check;
* a table of all findings: id, place in the paper, the finding in one sentence, class,
  importance, your recommendation;
* for each class A finding, a subsection: the paper's text quoted, the evidence (file, table
  or source, with the place), what is wrong or open, the options with what each changes in
  the paper, your recommendation, and the importance with its reason. Add a small table, or a
  CeTZ picture, only when two sentences cannot show the problem;
* for class C, the reason in one line of the table.

Update the decision sheet (one row per finding, status `waits for Igor` for A, `default` for
B, `rejected` for C) and the status table. Build the report and check the PDF as
docs/REPORTS.md says.

## Step 6: the report reviewer

Start one subagent (`opus`, fresh context) with `passes/report-review.md`. It gets the
increment, the reviewer's findings file and, after a revision, the diff of `docs/paper/`.
Apply its findings to the report. Then commit (report, PDF).

## Step 7: present to Igor

In the console, short: how many findings per class; the class A decisions, each with your
recommendation and importance in one or two sentences and the place in the report; the class
B list as one line each; then stop and wait for his answer. He may decide, veto, ask for more
context, or add points of his own.

## Step 8: revise

Write Igor's answer into the report first (a short "Igor's decisions" paragraph in the
round's section, and the decision column of the decision sheet): as decisions with their
reasons, in your words, with nothing personal (the report is public). Then:

1. Apply the decided class A changes and the class B changes that he did not veto. Change
   nothing else.
2. Build the paper. Run the number check against the reviewed commit:

   ```sh
   git show <reviewed commit>:docs/paper/main.pdf > <scratch>/old.pdf
   poetry run python scripts/paper_number_diff.py <scratch>/old.pdf docs/paper/main.pdf
   ```

   Every changed number must belong to a class A decision (the date line of a draft build may
   differ). A number that changed without one is an error: undo it, or raise it as a new class
   A finding. The check sees digits only: read the diff of `main.tex` yourself for number
   words, swapped values and units.
3. If code changed: black, ruff, pyrefly and pytest must pass, with one review subagent on
   the code diff (AGENTS.md).
4. Commit the paper (source, tables, PDF) and any code.
5. Write the next increment: per finding id what was changed, with that commit; the output of
   the number check; and what remains open. Re-raise open points as findings of the next
   round.
6. Run the report reviewer again (step 6) with the increment and the diff of `docs/paper/`
   since the reviewed commit. Apply its findings, then commit the report.
7. Present again (step 7) if anything is open; otherwise close the pass.

## Closing a pass

Set the status to `done`. Add to the part of the pass a three-line summary: findings per
class, what changed in the paper, what stays open. Record the model ids of the reviewer and of
this session in the status table (the paper's AI statement needs them). One entry in
`docs/EXPERIMENT_LOG.md` and one line in the decision log of `docs/PLAN.md`, both pointing to
report 29; update the B7 row of PLAN Status. Commit. Tell Igor which pass is next.

## Handing over to a new session

Report 29 is the state. When the session gets long, or Igor asks: bring the status table up
to date (status, round, and in "Next step" the exact step and what it still needs), make sure
Igor's answers are in the report, add one line on the state of the pass to the B7 row of PLAN
Status (AGENTS.md, end of session), commit, and tell Igor to start a new session with
`/paper-review continue`.
