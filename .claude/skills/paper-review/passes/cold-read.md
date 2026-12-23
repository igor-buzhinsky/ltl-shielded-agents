# Pass: cold read and the upload copy

Reviewer model: `fable`. Letter: R.

**Question.** Read as a referee who sees the paper for the first time: what is wrong, and is
the copy for the preprint server clean?

Run this pass last.

**Before the reviewer starts, the main session prepares the upload copy** in the scratchpad
(not in the repository): the source folder with all comments stripped from the `.tex` files,
without build files and unused files, with the `.bbl` if the server needs it; then it builds
the PDF from that copy with pdflatex and bibtex. Report in the round's section: the files of
the copy, that it builds, the character count of the abstract as plain text (limit 1,920),
and whether its PDF text equals that of `docs/paper/main.pdf` apart from the date line.

**The reviewer may read:** the PDF built from the upload copy, and the upload copy's source
files. Nothing from the repository.

**Steps for the reviewer.**

1. Read the PDF as a referee. Report: claims that the evidence in the paper does not carry;
   missing controls or baselines that a referee would ask for; unclear method; anything that
   reads as careless (broken reference, leftover placeholder, table that does not match its
   caption, inconsistent numbers or names across sections).
2. Say what you would write as the summary of the paper and as its main weakness.
3. Read the AI Disclosure Statement: is it clear what the tools did and how the results were
   checked?
4. Read the source files of the upload copy: any comment left, any text that addresses an
   assistant or a tool, any placeholder, any path or name that does not belong in a public
   source, any file that the paper does not use.

**Main session, at verification.** Findings about claims and evidence go through the same
classes as in the claims pass. A leftover in the upload copy is fixed in the way the copy is
made (and in `main.tex` if it is in the PDF), class B unless it changes the text's meaning.
The upload copy itself is not committed.
