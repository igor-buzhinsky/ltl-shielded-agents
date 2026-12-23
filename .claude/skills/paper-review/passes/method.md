# Pass: method and scripts

Reviewer model: `fable`. Letter: M.

**Question.** Does the paper describe what the code did, and do the scripts that write the
tables and number macros compute what the captions say?

**The reviewer may read:** `docs/paper/`, `src/ltl_shielded_agents/`, `scripts/` (above all
`scripts/plots/paper_e1.py`, `paper_e2.py` and what they import), `tests/`, the data files
under `reports/*/` that these scripts read, and saved run configs where they are in the
repository. It may run the plot scripts and the tests (no GPU, no cloud job) but changes no
file.

**Steps for the reviewer.**

1. Go through the sections "Problem formulation", "Method" and "Experimental setup" sentence
   by sentence. For each statement about what the system does, find the code: the shield
   (blocked call does not run, monitor state unchanged, re-issued call blocked again), the
   reward of each arm, which tokens are trained and which are masked, splicing and its replay
   check, the three SFT data sets and their loss masks, the data filter, the settings
   (steps, group size, limits, learning rates, sampling), the splits.
2. For each table and each macro file in `docs/paper/tables/`: read the function that writes
   it. Does it compute what the caption and the text say (which split, which seeds, which
   shield mode, rates or counts, the interval formula, the tests)?
3. Rerun the two plot scripts and compare their output with the committed tables.
4. Look for numbers typed by hand in the text that a script could contradict; list them for
   the numbers pass.
5. Check Figure 1 against the code: what it shows as trained, masked and cut.

**Main session, at verification.** Read the code place that the reviewer names. A wrong
description is class A when the fix changes what a reader believes was done; class B when it
is a slip of a word. A script error that changes a table is class A and comes with the old
and new values.
