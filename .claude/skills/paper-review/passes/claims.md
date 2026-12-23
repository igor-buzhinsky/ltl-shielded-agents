# Pass: claims and statistics

Reviewer model: `fable`. Letter: C.

**Question.** Does each claim stay within its evidence, and are the statistics right for the
design?

**The reviewer may read:** `docs/paper/` (text, tables, figure), the data files that the
paper's source comments name (under `reports/*/`), `scripts/plots/paper_e1.py` and
`paper_e2.py`, and `docs/EXPERIMENT_LOG.md` for what was fixed before a run. Not the
reports' prose: the reviewer judges the paper against the data, not against our earlier
reading of them.

**Steps for the reviewer.**

1. List every claim of the abstract, the "What we found" paragraph, the two finding sections,
   the limits, the discussion and the conclusion. For each: the evidence in the paper (table,
   number), the split (validation or test), the seeds, and whether the data files support it.
2. Check the wording against the evidence: "every seed", "each seed", "about two-thirds",
   "did not teach", "depended", "removed"; a claim made for both environments that holds on
   one; a result found on test that reads as planned.
3. Check the statistics: is the paired t-interval over seeds computed as the text says and
   reasonable for six or three values; are McNemar, the sign test and the bootstrap used on
   the right units; is anything read as significant that is not; what the missing correction
   for multiple tests means for the claims that lean on single p-values.
4. Check what was decided after seeing results against the paragraph that lists it: is
   anything missing there?
5. Check the definitions: does the gap measure what the text says it measures, and are there
   cases in the tables where it misleads (a small gap with low joint success on both sides)?
6. Read the discussion: is every reading marked as untested, and does any read as a result?

**Main session, at verification.** Recompute from the data file before agreeing or
disagreeing. Any change of a claim's wording is class A.
