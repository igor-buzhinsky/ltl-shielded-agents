# Pass: citations and novelty

Reviewer model: `opus`. Letter: B.

**Question.** Does every reference exist and say what our sentence says, and is the novelty
statement still true today?

Run this pass after the wording is settled.

**The reviewer may read:** `docs/paper/main.tex`, `docs/paper/references.bib`, and the cited
papers, fetched anew from their arXiv or publisher pages. Not `docs/LITERATURE.md` at first:
it holds our earlier reading, and this is a second, independent one. After its own list is
written it compares with `docs/LITERATURE.md` and reports differences.

**Steps for the reviewer.**

1. For every entry of `references.bib`: fetch the paper's page. Check that it exists and that
   authors, title, year, venue and identifier match. If it has appeared at a venue since,
   say so. Never check from memory; if a page cannot be fetched, say "not checked".
2. For every sentence of `main.tex` with a citation: read the part of the paper that the
   sentence rests on (the full section, not the abstract, for any number or specific claim)
   and say whether the paper supports the sentence. Give the section, table or page.
3. Entries that are never cited, and citations without an entry.
4. Novelty: rerun the search behind "as far as we found" and behind contribution 2 for work
   since the last recorded search (the main session gives its date in the prompt): LLM
   agents trained with RL while a shield, gate, guard or monitor acts in the rollouts;
   evaluation with the enforcement removed; SFT or preference training on shield-corrected
   traces with the blocked calls kept or removed. List queries, date and hits. Read a close
   paper in full before describing it.

**Main session, before the reviewer starts.** Read the date of the last novelty search in
`docs/LITERATURE.md` and put it into the reviewer's prompt. The reviewer needs web access;
if it has none, stop and tell Igor.

**Main session, at verification.** Open the source for each finding. A wrong bibliographic
field is class B. A sentence that its source does not support, a wrong number from a paper, a
missing close paper, or anything that touches the novelty statement is class A. Record the
search and any new reading in `docs/LITERATURE.md` when the pass closes.
