# How to write reports for Igor

A *report* documents one step of the work: what was built, and the explanation Igor needs to
follow it. The format follows the reports of the study
(`docs/REPORTS.md` in the root of the repository); this file is the adapted version.

## Format and files

* Typst with CeTZ for diagrams. One folder per report: `reports/<n>-<short-kebab-name>/` with
  `<name>.typ`, `build.sh` and the built `<name>.pdf` (committed too). `<n>` numbers the
  reports in the order they were written, from 1.
* Start the file with:

  ```typst
  #import "../template.typ": *
  #show: report.with(title: [...], subtitle: [...], date: "DD.MM.YYYY")
  ```

  `build.sh` compiles with `typst compile --root .. <name>.typ` (the template is one folder up).
* Lean code in a report is copied from the repository files and must compile there. Do not
  write Lean code in a report that was never checked by `lake build` or `lake env lean`.

## Structure

1. Title block (a dated note box may follow it), then `#howtoread`: what the report answers, the order of the parts, what the
   box colors mean.
2. `#outline(depth: 2, indent: 1.5em)`.
3. Parts (`=`) from basics to conclusions, sections (`==`) inside.
4. Last part: what is proved, tested and trusted now (AGENTS.md, P3); the list of open
   `sorry`s; decisions waiting for Igor; next step.

## Writing rules

* **Bottom-up.** Definitions and facts first, then mechanisms, then consequences, then
  conclusions. Never start a section with a conclusion that has not been built up yet.
* **Section pattern.** `#motivation` → definitions → method or facts → `#keyidea[...]` →
  `#failmodes[...]` → `#project[...]` when relevant. End each part with `#summary[...]`.
* **Simple language.** Short sentences, active voice, one idea per sentence. Define each
  symbol where it first appears.
* **Honest claims.** Use *proved*, *tested*, *trusted* as defined in AGENTS.md. Mark your own
  inferences as such.
* **Typst pitfall.** A `;` right after `#link(...)[...]` ends the code expression; write `\;`.

## Figures

* Use a figure when it shows a mechanism or a structure better than text (a trace with the
  positions a formula looks at, the chain from Python code to theorem, a proof state). Not for
  decoration.
* CeTZ helpers in the template: `node(pos, w, h, name, body, frame:, back:)`, `arr`, colors
  `kiframe/kiback` (neutral), `okframe/okback` (green: proved, good), `badframe/badback` (red:
  violation, trusted gap), `greyframe/greyback` (inactive, outside the model).
* Keep at least ~0.3 canvas units between labels and boxes.

## Quality check before handing over

1. Build; render pages to PNG (`pdftoppm -r 90 -png`) and look at every page with a figure or
   a table.
2. `pdftotext` the PDF and search for leftover markup.
3. One review subagent with a fresh context (AGENTS.md, Reviews).
