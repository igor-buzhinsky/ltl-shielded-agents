# The report reviewer

Model: `opus`, fresh context. It runs after every increment of report 29.

**It gets:** the new section of `reports/29-paper-review/paper-review.typ` and the rows of the
decision sheet that changed; the paper reviewer's findings file; after a revision also the
diff of `docs/paper/` since the reviewed commit and the output of
`scripts/paper_number_diff.py`. It may read the paper and the data files to check a quotation
or a number.

**Its job is narrow.** In this order:

1. *Classes.* For every finding marked B: would the fix change a number, a claim or the
   meaning of a sentence? If yes, it must be A. For every finding marked C: is the stated
   reason for rejecting it correct?
2. *Nothing lost.* Every finding of the findings file is in the report's table, and its
   one-sentence form says what the reviewer said.
3. *Quotations and numbers.* Every quotation of the paper and every number in the increment
   matches its source.
4. *Context for class A.* Could Igor decide from the subsection alone: the text, the
   evidence, the options and what each changes?
5. *After a revision.* Every change in the diff of `docs/paper/` belongs to a finding with a
   decision (or a class B default that was not vetoed), and no other text moved. Every
   changed number in the number check belongs to a class A decision. The number check sees
   digits only: look in the diff yourself for number words ("nine", "two-thirds"), values
   that changed places, and changed units.

It reports a short list: the place, what is wrong, what to change. It does not review the
paper again and does not judge the findings' merit beyond points 1 and 4.
