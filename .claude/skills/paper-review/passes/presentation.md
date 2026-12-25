# Pass: presentation

Reviewer model: `fable`. Letter: P.

**Question.** Does a reader in the field understand the message and want to read on?

**The reviewer may read:** `main.pdf` only, in its scratch folder. Not the repository, not the
reports, not the plan: a reader has none of them.

**Reader to imagine.** Someone who trains tool-using LLM agents, or works on runtime
enforcement. They decide in a few minutes whether to read the paper.

**Steps for the reviewer.**

1. *Skim test.* Read only the title, the abstract and the figures with their captions. Write
   down: what the paper claims, how large the effect is, why it matters to you. Then read the
   introduction and write the same three points again. Keep both versions in the findings
   file under `## Skim test`.
2. Read the whole paper once, in order. Mark where your attention drops and why.
3. Report findings on:
   * the message: is there one, is it early, does the abstract carry it;
   * order: does each part prepare the next, is the most interesting result easy to find;
   * figures and tables: can each be read alone, is a figure missing that would carry a
     finding, is a table too dense;
   * terms and names: what a newcomer cannot follow, what is defined late or twice;
   * repetition: caveats or process notes said more than once;
   * length: what could move to the appendix or go.
4. You may sketch an alternative abstract or outline under `## Illustration`. It is an
   illustration, not a proposed text.

**Limits.** Do not propose a stronger claim. If a change you suggest would make a claim
stronger or weaker, say so in the finding ("Changes meaning: yes").

**Length.** A fix of this pass must not make the main text longer. What it adds, it takes out
elsewhere or moves to the appendix. Compare the word count of the main text (title to the end of the
conclusion, `pdftotext`) before and after the revision.

**Main session, at verification.** A presentation finding is verified by reading the place
and judging whether a reader would stumble; say so in one line. Class B covers most of them.
Class A: a change of the abstract's or a finding's wording that shifts what is claimed, a new
or removed figure or table, a section moved between the main text and the appendix, and any
cut of a limit or caveat.
