# Pass: numbers

Reviewer model: `opus`. Letter: N.

**Question.** Does every number in the final text match its data file?

Run this pass after the wording is settled (after the presentation, claims and method
passes).

**The reviewer may read:** `docs/paper/` (source, tables, built PDF), the data files under
`reports/*/` that the source comments name, `scripts/plots/`, and `docs/EXPERIMENT_LOG.md`.

**Steps for the reviewer.**

1. From the PDF text, list every number of the abstract, the main sections and the
   appendices, with its sentence. Leave out citation numbers and section numbers.
2. Sort them: written by a macro or a generated table (covered by the scripts), or typed by
   hand in `main.tex`.
3. For every hand-typed number, find it in a data file and compare. Give the file, the key
   and the value. Check rounding, units (rate or count, of how many), the split, the seed and
   the shield mode that the sentence states.
4. For macros and tables: spot-check at least one value per table and per macro family
   against the data file, and compare the same quantity where it appears in several places
   (abstract, introduction, results, conclusion, captions).
5. Check sums and differences that the text states ("smaller by", "of 160", means over
   seeds).
6. List numbers for which no source was found.

**Main session, at verification.** Look up each disputed number yourself. Every correction of
a number is class A, with the old value, the new value, the file and the key.
