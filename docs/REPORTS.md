# How to write reports for Igor

A *report* is a document for Igor that explains a topic or a set of results so that he can check
it and decide what to do next: a literature review, a design study, the results of an experiment
block. The reference example is `reports/0-shield-in-the-loop-rl-prior-art/` (PDF in the same
folder). New reports must look and read like it.

## Format and files

* Typst with CeTZ for diagrams. Do not use LaTeX for reports (the paper in `docs/paper/` is LaTeX).
* One folder per report: `reports/<n>-<short-kebab-name>/` with `<name>.typ`, `build.sh` and the
  built `<name>.pdf`. `<n>` numbers the reports in the order they were written (0, 1, 2, …). Commit the PDF too, so that Igor can read it without building.
* Start the file with:

  ```typst
  #import "../template.typ": *
  #show: report.with(title: [...], subtitle: [...], date: "DD.MM.YYYY")
  ```

  Copy `build.sh` from the reference report and change the file names. It compiles with
  `typst compile --root .. <name>.typ`, because the template is one folder up.
* Data plots: generate them with a script under `scripts/plots/` from logged run data (CSV/JSON
  exported from W&B or TensorBoard), save as SVG into the report folder, and include with
  `image("plot.svg")`. Never draw a data plot by hand. Diagrams of ideas and mechanisms: CeTZ.

## Structure

1. **Title page block**: title, subtitle, date; then `#howtoread` with: what question the report
   answers, the order of the parts, what the box colors mean, and the level of reading of the
   sources (what was read in full, what only from abstracts).
2. A small table "question → part" if there are more than three parts.
3. `#outline(depth: 2, indent: 1.5em)`.
4. **Parts** (`= Part title`, level 1) from basics to conclusions; **sections** (`==`) inside.
5. The last part is the synthesis: what is known, what is open or what we decided, and the next
   steps. For experiment reports: what was run, results, what they mean, what they do not show.

## Writing rules

* **Bottom-up.** Igor reads bottom-up: definitions and facts first, then mechanisms, then
  consequences, then conclusions. Never start a section with a conclusion that has not been
  built up yet (the summary boxes at the end of parts are the place for conclusions).
* **Section pattern.** `#motivation` (why this matters) → definitions → method or facts →
  `#keyidea[...]` → `#failmodes[...]` → `#project[...]` (what it means for this project, when
  relevant) → `#refs` with links. End each part with `#summary[...]`.
* **Simple language.** Short sentences, active voice, one idea per sentence, no marketing words
  ("powerful", "novel", "significantly" without a number). Define each symbol where it first
  appears.
* **Numbers with their source.** Every number from a paper names the paper and the setting
  (model, benchmark, metric). Every number from our runs names the run id (W&B link or run
  folder) and the git commit. Give the uncertainty (seeds, CI) when there is one.
* **Honest reading level.** Mark what was read in full text and what only from an abstract or a
  secondary summary. Mark your own derivations and inferences as such ("This is my inference").
* **Typst pitfall.** A `;` right after `#link(...)[...]` ends the code expression; write `\;`
  between references. Check the PDF text with `pdftotext` after building.

## Figures

* Use a figure when it shows a mechanism, a structure or a comparison better than text: an
  automaton, a data flow, a token layout, a map of prior work, a plot of results. Not for
  decoration.
* CeTZ helpers in the template: `node(pos, w, h, name, body, frame:, back:)`, `arr` (arrow
  mark), colors `kiframe/kiback` (neutral/blue), `okframe/okback` (green: shield, good),
  `badframe/badback` (red: violation), `greyframe/greyback` (environment, inactive).
* Put labels next to lines with `anchor:` so that they do not overlap the lines; keep at least
  ~0.3 canvas units between labels and boxes.

## Quality check before handing over

1. Build, then render pages to PNG (`pdftoppm -r 90 -png`) and look at every page with a
   figure or a table: no overlapping labels, no text outside boxes, no squeezed table columns.
2. `pdftotext` the PDF and search for leftover markup (`#`, `\;`, `@sec`).
3. Run a review subagent with a fresh context on the report (see docs/PLAN.md, "Guardrails"):
   it checks that each claim matches its source and that conclusions follow from the parts
   before them.
4. Commit the `.typ`, `build.sh` and the PDF together.
