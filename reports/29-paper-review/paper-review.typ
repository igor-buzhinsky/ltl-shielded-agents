#import "../template.typ": *
#show: report.with(
  title: [Review passes of the paper: findings, decisions and changes],
  subtitle: [The procedure of the reviews, one decision sheet for all findings, and one part for each pass],
  date: "25.12.2026",
)

#show figure: set block(breakable: true)

#howtoread
This report is the record of the review passes of the paper (`docs/paper/`) before its release. It answers: what did each independent reviewer find, what did Igor decide, and what changed in the paper?

*State: all six passes are done. A second presentation review, made after them, is done too (end of Part II).* Part I gives the procedure, the decision sheet and the status of the passes. Parts II to VII have one section for each round of a pass. Part VIII holds the outcome of the passes. Part IX records the edit after them: Igor's framing decision and a shorter main text. The second presentation review came after that edit.

*For Igor:* read the decision sheet (Part I.3). Each row points to the place with the detail. Only class A findings need a decision.

Marks. *Checked*: I looked the point up in the named source myself. *Reviewer*: stated by the reviewer and not checked again. *Inference*: my reading. Red boxes hold warnings, blue boxes key ideas, orange boxes limits, green boxes what follows for the project, gray boxes summaries. The passes run with the project skill `.claude/skills/paper-review/`, which holds the instructions of each reviewer.

#outline(depth: 2, indent: 1.5em)

= Procedure, decisions and status

== The passes

#motivation The paper and its internal reviews were written by one model. A reviewer that did not write the text, sees only what its question needs, and reports without editing finds other things. Six passes, in this order, each in its own session:

#figure(
  table(
    columns: (0.9fr, 0.4fr, 1.5fr, 2.2fr),
    align: left,
    table.header([*Pass*], [*Ids*], [*The reviewer sees*], [*Question*]),
    [Presentation], [P], [The PDF only], [Does a reader in the field understand the message and want to read on?],
    [Claims and statistics], [C], [Paper, data files, plot scripts, run log], [Does each claim stay within its evidence? Are the statistics right for the design?],
    [Method and scripts], [M], [Paper, code, plot scripts, data files], [Does the paper describe what the code did? Do the scripts compute what the captions say?],
    [Numbers], [N], [Final text, data files, plot scripts, run log], [Does every number match its data file?],
    [Citations and novelty], [B], [Final text, bibliography, the cited papers fetched anew], [Does every reference exist and say what our sentence says? Is the novelty statement still true?],
    [Cold read and upload copy], [R], [The PDF and source of the copy for the preprint server], [What would a referee object to? Is the copy clean?],
  ),
  caption: [The six passes. The first three may change the wording\; the next two check the wording that results\; the last looks at what will be uploaded.],
)

The reviewer of the presentation, claims, method and cold-read passes is Claude Fable 5.2\; of the numbers and citations passes, Claude Opus 5.6. The session that verifies findings and revises the paper, and the reviewer of each addition to this report, are Claude Opus 5.6. Each reviewer states its model id, which Part I.4 records (the paper's AI statement needs it). A reviewer's limits on what it reads are instructions, not a technical barrier.

== Classes of findings and the two safeguards

Each finding gets an id (pass letter, round, number: `P1-03`), is checked against its source by the main session, and gets a class and an importance (high, medium, low).

#figure(
  table(
    columns: (0.4fr, 2.4fr, 2.2fr),
    align: left,
    table.header([*Class*], [*What it is*], [*What Igor gets*]),
    [A], [The fix changes a number, a claim or the meaning of a sentence\; or it needs a new run\; or the session disagrees with the reviewer as a matter of judgment and the finding's importance is medium or high.], [A subsection with the text, the evidence, the options and a recommendation. Nothing changes before his decision.],
    [B], [Wording, order or layout\; the meaning stays the same.], [One line. Applied by default after he has seen the list\; he can veto.],
    [C], [Rejected at verification: a fact that can be checked refutes it, or the session disagrees as a matter of judgment and its importance is low.], [One line with the reason and its source.],
  ),
  caption: [Classes. In doubt between A and B, the finding is A.],
)

Two safeguards keep the classes honest. First, after each revision `scripts/paper_number_diff.py` compares the numbers in the PDF text before and after\; every changed number must belong to a class A decision. This check sees digits only, not number words, values that changed places or units\; the reviewer of the diff looks for these. Second, a separate reviewer reads each addition to this report and, after a revision, the diff of the paper: it checks the classes, the quotations and that nothing changed without a finding.

A pass has at most three rounds (findings, Igor's decisions, revision). What is still open then stays in the decision sheet as open.

== Decision sheet

One row per finding, across all passes. Status: _waits for Igor_, _default_ (class B, will be applied), _decided_ (not yet in the paper), _applied_, _vetoed_, _rejected_, _open_ (with the id of the later finding that takes it up).

#figure(
  table(
    columns: (0.55fr, 0.5fr, 0.95fr, 2.4fr, 1.5fr, 1.1fr),
    align: left,
    table.header([*Id*], [*Class*], [*Importance*], [*Finding*], [*Igor's decision*], [*Status*]),
    [P1-01], [A], [high], [The abstract does not say which result is the main one and gives no effect size.], [New text, step by step (Part II.2)], [applied],
    [P1-02], [A], [high], [No results figure in the main text.], [Option 1: new figure], [applied],
    [P1-03], [A], [high], [The sentence on the limit of the cost per block is hard to parse.], [Option 1: say what happened], [applied],
    [P1-04], [A], [medium], [The order of questions, findings and sections.], [Option 1: order kept, bridge], [applied],
    [P1-05], [A], [medium], [Notes on decisions and the caveat of 158 examples are repeated.], [Option 2: as the reviewer proposes], [applied],
    [P1-06], [B], [medium], [Several names for one thing.], [], [applied],
    [P1-07], [B], [medium], [Terms without a definition or before it.], [Without "bf16" and "thinking off"], [applied],
    [P1-08], [A], [medium], [A small gap alone does not show that the rules were learned.], [Option 1: one sentence], [applied],
    [P1-09], [A], [medium], [The text repeats numbers of the tables.], [Option 1: result first], [applied],
    [P1-10], [A], [medium], [Joint success without the shield is not in the abstract.], [In the abstract as kept against cut, 0.60 to 0.82], [applied],
    [P1-11], [A], [low], ["No rule-breaking call ran" holds by construction.], [Accepted], [applied],
    [P1-12], [A], [low], [The check on vacuous compliance has no verdict.], [Option 1: verdict], [applied],
    [P1-13], [B], [low], [Row order, headers and places of the tables.], [], [applied],
    [P1-14], [B], [low], [The caption of Figure 1 ends with rules it does not show.], [], [applied],
    [P1-15], [B], [low], [Headings of Sections 6 and 7.], [], [applied],
    [P1-16], [A], [low], [Length of the main text.], [Option 1: one paragraph shorter], [applied],
    [P2-01], [A], [high], [The abstract gives the main result late, as the second of two changes.], [Option 1], [applied],
    [P2-02], [B], [medium], [Two orders of the two results.], [], [applied],
    [P2-03], [A], [high], [The abstract gives 0.38 against 0.29 without a reading, so the title's question has no plain answer.], [Option 1], [applied],
    [P2-04], [A], [high], ["What we found" is one dense block, with caveats that cannot be understood there.], [Option 1], [applied],
    [P2-05], [B], [medium], [Method names with commas, long and short names mixed.], [], [applied],
    [P2-06], [A], [high], [Two paragraphs of Section 7 repeat Table 3 in prose.], [Option 1], [applied],
    [P2-07], [A], [high], [The same caveats and process notes come back five to eight times.], [Option 2: one home for each caveat], [applied],
    [P2-08], [A], [medium], [E2 in counts and in rates\; Table 2 has no mean gap.], [Option 1], [applied],
    [P2-09], [A], [medium], [The contributions do not name the main comparison.], [Option 1], [applied],
    [P2-10], [A], [medium], [The place and the order of the related work.], [Option 1], [applied],
    [P2-11], [A], [medium], [Section 4 defines side arms at length.], [Option 1], [applied],
    [P2-12], [A], [medium], [The history of the runs stands before the first result.], [Option 1], [applied],
    [P2-13], [B], [medium], [Section 6, E2: counts without a unit, and two different 23.], [], [applied],
    [P2-14], [A], [medium], [Figure 2 has no line for the model before the training, and shows no joint success.], [Option 1], [applied],
    [P2-15], [B], [low], ["Limit" and "the check" have several meanings.], [], [applied],
    [P2-16], [B], [low], [Terms before or without a definition.], [], [applied],
    [P2-17], [B], [low], [The lower part of Table 3 does not fit its column heads.], [], [applied],
    [P2-18], [C], [low], [The R5 and R9 counts are in an appendix table.], [], [rejected],
    [P2-19], [B], [low], [The heading "Further results" hides the violation counts.], [], [applied],
    [P2-20], [C], [low], [Decimals, percentages and $p$-values are written in several ways.], [], [rejected],
    [P2-21], [C], [low], [Table 7: the cited comparisons are hard to find.], [], [rejected],
    [P2-22], [B], [low], [Igor's input: remove the space between digit groups.], [Accepted], [applied],
    [C1-01], [A], [high], [On E2, Finding 1 is stated in a measure chosen after the test\; the planned one has an interval that includes zero.], [Option 1: both intervals, limits, new abstract sentence], [applied],
    [C1-02], [A], [high], [The E2 difference of Finding 1 comes mostly from two rules in 9 of 40 tasks.], [Option 1], [applied],
    [C1-03], [A], [medium], [Two yardsticks on E2: "close", "level" and "large".], [Option 1], [applied],
    [C1-04], [A], [medium], [The intervals of seeds 3–5 alone and the primary measures are not in the paper.], [Option 1], [applied],
    [C1-05], [A], [medium], [E1 was changed after a pilot\; the limits do not say so.], [Option 1], [applied],
    [C1-06], [A], [medium], [Cases where the gap misleads\; one sentence on R9 is false for one seed.], [Option 1], [applied],
    [C1-07], [A], [medium], ["None was tested" in the discussion is not exact.], [Option 1], [applied],
    [C1-08], [A], [low], [One reading does not fit the E2 design.], [Option 1], [applied],
    [C1-09], [A], [low], [R9 is called "found on test", but was seen before.], [Option 1: say what was seen when], [applied],
    [C1-10], [A], [low], [A bound on $p$ is not exact.], [Option 1], [applied],
    [C1-11], [A], [low], ["Little task success" is a judgment without a number.], [Option 1], [applied],
    [C1-12], [A], [medium], [End rules in training, and joint success on E2, are missing.], [Option 1: Section 8 and E2 values in the abstract], [applied],
    [C1-13], [A], [medium], [The advice to cut blocked calls is wider than the comparison.], [Option 1: narrower advice], [applied],
    [C1-14], [A], [medium], [The advice to test with the shield off has no limit.], [Option 1], [applied],
    [M1-01], [A], [high], [On E1 an episode that ends at a limit can be a success, on E2 not\; the paper does not say so, and the gap in Finding 2 depends on it.], [Option 1: rule and effect\; abstract stays], [applied],
    [M1-02], [A], [medium], [The E2 violations in training count pairs of a call and a rule, not calls.], [Option 1: count calls], [applied],
    [M1-03], [A], [medium], [Calls that end in a tool error are outside the trace, but the penalty counts them.], [Option 1], [applied],
    [M1-04], [A], [medium], [The test episodes are sampled\; the paper does not say so.], [Option 1, without the backends], [applied],
    [M1-05], [A], [medium], [The source of 250 of the 304 E2 training tasks is not given.], [No change], [vetoed],
    [M1-06], [A], [low], [The second setting belongs to _SFT + rule loss_, not to the rule loss.], [Correct it, but shorter\; new wording in Part IV.4], [applied],
    [M1-07], [A], [low], [Settings fixed by the code are not named.], [No change], [vetoed],
    [M1-08], [B], [low], ["Paired" interval is said of rows of one method.], [], [applied],
    [M1-09], [A], [low], [Means of task success over three and six seeds are compared.], [Option 2: number of seeds at each mean], [applied],
    [M1-10], [A], [low], [Missing data sizes and numbers of distinct examples.], [Option 1], [applied],
    [M1-11], [C], [low], [0.645 in the table, 64% in the text.], [], [rejected],
    [N1-01], [A], [medium], [The cost of preventing violations on E2 compares two shielded arms (0.71 against 0.87).], [Option 1: compare with _no shield_], [applied\; rest in N2-01],
    [N1-02], [A], [medium], ["Precondition calls hardly changed" does not hold for the rule loss.], [Option 1: state the comparison], [applied],
    [N1-03], [A], [low], [The undue request did not "stay" at 3–5% in two seeds.], [Option 1: only the late value], [applied],
    [N1-04], [A], [low], [_No shield_ "low in two of three seeds" on E2 is a validation count, not named as such.], [Option 2: name the split only], [applied],
    [N1-05], [A], [low], [Appendix E: data was added in 31 of 37 late contexts, not in all.], [Option 1: give the counts], [applied],
    [N1-06], [A], [low], ["5–7.5 hours" per run on E2: the runs took 5.2 to 7.1.], [Option 1: 5–7 hours], [applied],
    [N2-01], [A], [medium], [From N1-01: the window of the training success on E2 is not named, and the comparison in seed 1 depends on it.], [Option 1: name the window], [applied],
    [N2-02], [B], [low], [Appendix E: which count belongs to which steps.], [], [applied],
    [B1-01], [A], [high], [Keeping failed calls without a loss is a known recipe, and VideoPkg found it better than deleting them\; not cited.], [Option 1: cite and compare], [applied],
    [B1-02], [A], [medium], [Agent-Venus keeps blocked calls in the context without a loss.], [Option 1: one clause], [applied],
    [B1-03], [A], [medium], [Carr et al. switch the shield off during training, not after it.], [Option 1: both places], [applied],
    [B1-04], [A], [medium], [_Shield, then off_ follows the sudden variant of Carr et al.\; the paper does not say so.], [Option 1: name the variant], [applied],
    [B1-05], [A], [medium], [A public article runs GRPO with a blocking guard\; "closest training setup" leaves it out.], [Option 1: cite, narrow "closest"], [applied],
    [B1-06], [A], [medium], [The most frequent violation behind "39% but only 13%" is of a format rule.], [Option 1: a number on an order rule], [applied],
    [B1-07], [A], [medium], [The AgentLTL harness lets a re-issued call through in one mode only.], [Accepted], [applied],
    [B1-08], [A], [low], [Agentic-DPO uses no specification.], [Accepted], [applied],
    [B1-09], [A], [low], [RLVP, a penalty from a rule engine, is not cited.], [Accepted], [applied],
    [B1-10], [A], [low], [PSPO, a shield only in training in classic RL, is not cited.], [Accepted], [applied],
    [B1-11], [A], [low], [The compliance reward is not graded, unlike that of AgentLTL.], [Accepted], [applied],
    [B1-12], [A], [low], ["No punishment" is no quotation, and that shield replaces the action.], [Accepted], [applied],
    [B1-13], [A], [low], [Two citations in the first paragraph do not show what the sentence says.], [Accepted], [applied],
    [B1-14], [A], [low], [47.7% to 11.1% holds for gpt-4o only.], [Accepted], [applied],
    [B1-15], [A], [low], [$tau^2$-bench does not check only the final database state.], [Accepted], [applied],
    [B1-16], [A], [medium], [LeanGuard, a guard with past-time temporal rules, is not cited.], [Option 1: one clause], [applied],
    [R1-01], [A], [high], [Agents trained without the shield have gaps too: on E2 as large on average as _free blocks_. The paper does not discuss it.], [Option 1, and tables 4, 5, 8 set closer], [applied],
    [R1-02], [A], [high], [The untrained Qwen3-1.7B is missing on E1\; the first training steps suggest that it has a gap of similar size.], [Option 1: the run, in its own session], [applied, see R2-02],
    [R1-03], [A], [high], [Finding 1 has one baseline\; dropping episodes with a block, a loss on all turns and data from unshielded runs were not compared.], [Option 1: limit, no run], [applied],
    [R1-04], [A], [medium], [From M1-01: abstract, introduction and conclusion give Finding 2 without the success rule on which it depends.], [Option 1], [applied\; in part replaced by P2-07],
    [R1-05], [A], [medium], [The check _no loss at cut_ is described "as in _blocks kept_", but _blocks kept_ trains one turn more.], [Option 1], [applied],
    [R1-06], [A], [medium], [From C1-02: the abstract gives Finding 1 on E2 without its narrow base (9 of 40 tasks).], [Option 1], [applied],
    [R1-07], [A], [medium], [From M1-05: the source of the E2 training tasks and of the teacher episodes is not given.], [Option 1], [applied],
    [R1-08], [A], [medium], [The violations of the unshielded teacher episodes on E2 are not in the answer to RQ2.], [Option 1], [applied],
    [R1-09], [A], [medium], [The AI statement does not say who checked the numbers and the cited papers, or how.], [Option 1\; a sentence on his own checks may follow], [applied],
    [R1-10], [A], [low], [From M1-03: "rule-breaking" has two senses\; it is unclear which counts include rejected calls.], [Option 1], [applied],
    [R1-11], [A], [low], [Contribution 1 says "we show" for a remark on the setup.], [Option 1], [applied],
    [R1-12], [A], [low], [The noise of a single E1 gap is not given.], [Option 1], [applied],
    [R1-13], [A], [low], [Seeds 3 and 5 "stopped ending episodes", but only seed 5 has few SFT examples\; no reason is given.], [Option 1], [applied],
    [R1-14], [C], [low], [Mean task success 0.98 of _no shield_ does not follow from the rounded table.], [], [rejected],
    [R1-15], [B], [low], ["Not tested" can be read as "not run".], [], [applied],
    [R1-16], [B], [low], [Small points of names, formats and column spacing.], [], [applied],
    [R1-17], [A], [low], [The title block says "Draft" and the date is that of the build.], [Without "Draft"\; the date stays that of the build for now], [applied],
    [R1-18], [B], [low], [The PDF has no title and no author in its metadata.], [], [applied],
    [R1-19], [C], [low], [Two arXiv numbers and one author list look unusual.], [], [rejected],
    [R1-20], [B], [low], [The abstract has 1 921 characters when $tau^2$ is typed as TeX\; the limit is 1 920.], [], [applied],
    [R2-01], [A], [medium], [From R1-05: the check "does not decide whether the context or the loss on that turn matters", but the context is now named as the only difference.], [Option 1: name the two effects], [applied],
    [R2-02], [A], [high], [From R1-02: the untrained Qwen3-1.7B has a gap of 0.29 on E1. The paper gives the gap of _free blocks_ (0.38) without this start.], [Option 1, with the proposed wording], [applied\; in part replaced by P2-07],
  ),
  caption: [All findings and their decisions. The detail of the P1 and P2 rows is in Part II, that of the C1 rows in Part III, that of the M1 rows in Part IV, that of the N1 and N2 rows in Part V, that of the B1 rows in Part VI, that of the R1 and R2 rows in Part VII.],
)

== Status of the passes

#figure(
  table(
    columns: (1.1fr, 0.7fr, 0.5fr, 0.8fr, 1.2fr, 1.7fr),
    align: left,
    table.header([*Pass*], [*Status*], [*Round*], [*Reviewed commit*], [*Models (reviewer\; session)*], [*Next step*]),
    [Presentation], [done], [1], [`176db2a`], [`claude-fable-5-2`\; `claude-opus-5-6`], [None. The pass is closed.],
    [Presentation, second review], [done], [2], [`6191262`], [`claude-fable-5-2`\; `claude-opus-5-6`], [None. The pass is closed. The steps before the upload are in the row of the cold read.],
    [Claims and statistics], [done], [1], [`d4247c3`], [`claude-fable-5-2`\; `claude-opus-5-6`], [None. The pass is closed.],
    [Method and scripts], [done], [1], [`6425e0d`], [`claude-fable-5-2`\; `claude-opus-5-6`], [None. The pass is closed.],
    [Numbers], [done], [2], [`7964d38`], [`claude-opus-5-6`\; `claude-opus-5-6`], [None. The pass is closed.],
    [Citations and novelty], [done], [1], [`0762543`], [`claude-opus-5-6`\; `claude-opus-5-6`], [None. The pass is closed.],
    [Cold read and upload copy], [done], [2], [`010c13f`], [`claude-fable-5-2`\; `claude-opus-5-6`], [None. The pass is closed. Before the upload: fix the date (R1-17), ask Igor about his sentence (R1-09), make the upload copy again.],
  ),
  caption: [Where each pass stands. Status is _not started_, _in progress_ or _done_. The reviewed commit of a pass is the same for all its rounds. A new session continues from the column "Next step".],
)

= Presentation

== Round 1: the review

*Reviewer:* Claude Fable 5.2 (stated id `claude-fable-5-2`), fresh context. *Reviewed commit:* `176db2a` (21 pages\; the reviewer got a new build with the same text). *It could read:* the PDF only. *Igor's extra input:* none. *Not checked by the reviewer:* whether numbers match their runs, the statistics, the references, the code, and whether prior work is described fairly.

*Skim test.* The reviewer wrote down what the paper claims, first from the title, the abstract and the figures, then again after the introduction. After the first step it had four claims and could not tell which was the main one. After the introduction it could rank them and had one effect size. It would then read on, but go to the tables first. It named Figure 1, the lower half of Table 1, the "ritual" seed of E2, Reading 1 of the discussion, Appendix E and the failed predictions of Appendix G as the places that held its attention, and found nothing to change in the definitions of traces, rules and the shield, in the discussion, and in Appendices A, D, E and F.

*Verification.* I read each place in the paper and judged whether a reader would stumble. I counted again what can be counted and looked up earlier decisions in the decision log. No finding is refuted. Where I follow the reviewer only in part, the table or the subsection says so under "Not done".

#figure(
  table(
    columns: (0.6fr, 1.1fr, 2.4fr, 0.5fr, 0.75fr, 2.1fr),
    align: left,
    table.header([*Id*], [*Place*], [*Finding*], [*Class*], [*Import.*], [*Recommendation*]),
    [P1-01], [Abstract], [It lists results without saying which is the main one\; its main sentence has 81 words and no effect size.], [A], [high], [New abstract.],
    [P1-02], [Figure 2, p. 15], [The main text has no results figure\; the only one is in the appendix, is never cited, covers E1 only and does not show the gap.], [A], [high], [Add a figure of the gaps.],
    [P1-03], [Abstract, introduction, conclusion], [The limit of the cost per block is said three times in a sentence that is hard to parse\; the clear version comes on page 9.], [A], [high], [Say what happened.],
    [P1-04], [Introduction, Sections 6–8], [Finding 1 is told before the reader knows how its source run behaves\; questions, findings and sections have three orders.], [A], [medium], [Keep the order, add a bridge.],
    [P1-05], [Sections 5–9], [Notes on when things were decided, and the caveat of 158 examples, interrupt the results and are repeated.], [A], [medium], [Remove exact repeats only.],
    [P1-06], [Whole paper], [The gap has four names, the cost per block five\; "splice" and "cut" are one operation\; "adapter" is not introduced.], [B], [medium], [One name each: "cost per block", "cut"\; introduce "adapter" once. "Gap" for the number\; "depends on the shield" stays as its defined verb, because the claims use it. Not done: one word for "arm", "method" and "run", which differ in meaning.],
    [P1-07], [Abstract, Sections 4–7], [Many terms come before their definition or have none.], [B], [medium], [Short glosses, listed in Part II.3. The rule for "repeated" is there, but only as its outcome.],
    [P1-08], [Section 3, Metrics], [The reader is not told that a small gap alone does not mean the rules were learned.], [A], [medium], [Add one sentence.],
    [P1-09], [Sections 6–8], [The text repeats numbers of the tables in nested parentheses\; the main sentence of a paragraph is hard to find.], [A], [medium], [Result first, fewer table numbers.],
    [P1-10], [Section 6, abstract], [Joint success without the shield, the most useful result for a practitioner, comes late and is not in the abstract.], [A], [medium], [Leave the abstract without it.],
    [P1-11], [Abstract], ["No rule-breaking call ran" reads as a measurement\; Section 4 says it holds by construction.], [A], [low], [Add "by construction".],
    [P1-12], [Section 8], [The check on vacuous compliance has no verdict.], [A], [low], [Add a verdict.],
    [P1-13], [Tables 1, 2, 6–12], [The two main tables differ in units and row order\; Table 2 has two unexplained "Mean" columns and no row for the E2 difference\; appendix tables stand far from their text.], [B], [low], [Same row order, clear "Mean" headers, tables nearer to their appendix. Not done: one unit (counts of 160 show the size of the test), a new row (the text gives the difference), and one direction of subtraction in Table 1 (each row is written so that the mean is positive).],
    [P1-14], [Figure 1, caption], [The caption ends with rules for turns with several calls, which the figure does not show.], [B], [low], [Move the two sentences to Section 4. Not done: a further label and larger swatches\; the legend is readable.],
    [P1-15], [Headings of Sections 6 and 7], [They name topics, not results\; "imitated episodes" is used only there.], [B], [low], [Replace "imitated episodes" by the usual words. Not done: a result in the heading, because it would have to drop the limits.],
    [P1-16], [Sections 2, 4, 5, 6, 8], [About two pages of the main text are records or side results.], [A], [low], [Shorten one paragraph only.],
  ),
  caption: [Findings of round 1. Class C is empty.],
)

== Igor's decisions on round 1

*State:* all findings of round 1 are decided. Igor chose the recommended option for P1-02, P1-03, P1-04, P1-08, P1-09, P1-11, P1-12 and P1-16. The others:

- *P1-01:* a new text, below.
- *P1-04:* the sections are not swapped. The abstract tells the story in another order than the sections, and this is accepted: the claim that holds in both environments stays Finding 1.
- *P1-05:* option 2, as the reviewer proposes. One paragraph on what was not planned stands in the limits, with a pointer to Appendix G\; the results keep marks of one or two words\; the 158 examples are named twice, in the abstract and where Section 6 explains seed 5. This replaces the decision of 20.12.2026 that the caveat stands wherever Finding 1 says "every seed".
- *P1-07:* the glosses as listed, without those of "bf16" and "thinking off".
- *P1-10:* the claim "highest mean joint success" stays out of the abstract. The abstract compares only _blocks cut_ with _blocks kept_ (see below).
- *Class B* (P1-06, P1-13, P1-14, P1-15): no veto.

*P1-01, the abstract: a new text, not one of the options.* Igor chose the structure of another draft of the abstract, because it tells the story step by step: the question, the gap, two remedies, what carries over. The main result is named in it. The decided text (1874 characters\; limit 1 920):

#block(inset: (left: 1em, right: 1em))[
Tool-using LLM agents must follow procedures, such as verifying a customer before a refund. A runtime shield compiled from temporal-logic rules can block a rule-breaking call and tell the agent why. When this shield is active during training, do agents learn the rules or lean on the shield? We train with GRPO under the shield, remove it at test time, and measure the gap: how much joint success (task solved, no rule broken) is lost. On a synthetic order desk (Qwen3-1.7B, six seeds), agents trained with free blocks (no cost for a blocked call) relied on the shield in every seed, with a mean gap of 0.38. We test two remedies. The first changes the reward: a cost for each blocked call removed about two-thirds of this gap on average. The second, our main result, reuses the logs: fine-tuned on the joint-success episodes of the free-block run, an agent relies on the shield less if the blocked calls are first cut out of these episodes. Compared with keeping them in the context, cutting them reduced the gap in every seed (one with only 158 examples), from 0.26 to 0.09 on average, and raised mean joint success without the shield from 0.60 to 0.82. This result carried over to $tau^2$-bench telecom (Qwen3-4B, 23 rules): cutting reduced the gap in each of three seeds, by 0.12 on average. The reward result did not: there, free blocks led to a large gap in only one seed of three, and the cost did not teach one rule, found on test, that almost every training rollout on its tasks tried to break. By construction, no rule-breaking call ran during training under the shield\; runs with it off throughout executed hundreds to thousands each. In practice, our results suggest testing shield-trained agents with the shield off, and cutting blocked calls out of shielded logs before imitating them. Code and specifications: https://github.com/igor-buzhinsky/ltl-shielded-agents.
]

What this decides beyond the wording:
- The sentence "We do not show why cutting helps" was in the draft and is left out by decision. The introduction, Section 10 and the conclusion keep this limit.
- DPO and the rule loss are no longer in the abstract. The introduction and the body keep them.
- The practical advice at the end is new in the paper. The discussion gets a matching sentence, no stronger than "our results suggest". The claims pass checks both.
- The intervals are not in the abstract. They stay in the introduction (E1), Table 1 (E1) and Section 6 (E2).

*P1-10: in the abstract, in another form.* The abstract gives mean joint success without the shield for _blocks kept_ and _blocks cut_ on E1 (0.60 and 0.82, Table 1). It compares these two methods only and does not say "highest", so the three limits listed under P1-10 do not have to go with it.

*P1-11: accepted.* "By construction" is in the text.

*P1-03: accepted.* The abstract says "did not teach one rule, found on test, that almost every training rollout on its tasks tried to break"\; the introduction and the conclusion get the sentences of option 1.

== The class A findings and their options

The subsections follow the ids. P1-01, P1-03, P1-10 and P1-11 all touch the abstract\; the text proposed in P1-01 contained my recommendation for all four. Part II.2 has the text that was decided instead.

=== P1-01: the abstract

*Text now.* The main claim is this sentence: "On a synthetic order desk (Qwen3-1.7B, 10 rule templates) and on $tau^2$-bench telecom (Qwen3-4B, 23 rules), supervised fine-tuning on the joint-success episodes of a shielded run left an agent that needed the shield less when the blocked calls were cut out of the episodes than when they were kept in the context, on test tasks: in each of six seeds on the order desk (in one seed the fine-tuning had only 158 examples) and in each of three seeds on $tau^2$-bench."

*Evidence (checked).* The sentence has 81 words. The sizes are in the body: 0.167 [0.094, 0.239] on E1 (Table 1) and 0.121 [0.035, 0.206] on E2 (Section 6). The abstract does not say why the question matters\; the introduction does ("A shield protects only while it runs").

*Options.*
+ _New abstract_ (recommended). Same claims in the same order\; the question of the title is asked\; the main result is named as such and gets its two sizes\; the numbers of rule templates and rules go (Section 5 has them).
+ _Split the long sentence only._ No new numbers, no main result named.
+ _No change._

*Proposed text for option 1* (about 1 810 characters\; the limit noted in the source is 1 920):

#block(inset: (left: 1em, right: 1em))[
A runtime shield compiled from temporal-logic rules can block a rule-breaking tool call of an LLM agent and tell the agent why, but it protects only while it runs. Does an agent trained with such a shield learn the rules, or lean on the shield? We trained agents with GRPO while a shield was active in the rollouts and removed it at test time. The gap is the joint success (task success with no rule broken) with the shield minus without it, on test tasks. We used a synthetic order desk (Qwen3-1.7B) and $tau^2$-bench telecom (Qwen3-4B). Our main result: supervised fine-tuning on the joint-success episodes of a shielded run left a smaller gap when the blocked calls were cut out of the episodes than when they were kept in the context: in each of six seeds on the order desk (one with only 158 examples), on average by 0.167 (95% interval [0.094, 0.239]), and in each of three seeds on $tau^2$-bench, on average by 0.121 ([0.035, 0.206]). On the order desk, GRPO in which blocked calls cost nothing left an agent that depended on the shield in every seed, and a negative reward for each blocked call removed about two-thirds of this dependence on average. This did not carry over: on $tau^2$-bench, a large dependence without this cost appeared in one seed of three, and the cost did not teach one rule, as we found on test: in training, almost every rollout on its tasks made the forbidden call and was blocked, and without the shield the agents trained with the cost still made it. During training, no rule-breaking call ran under the shield, by construction\; runs with the shield off throughout executed hundreds to thousands of them per run. DPO on blocked-versus-allowed call pairs and a loss on the rules pushed the agent toward not acting. Code and specifications: (URL).
]

*Not done:* a one-sentence answer to the question of the title. The two environments answer it differently, and a short answer would claim more than the results.

*Importance: high.* Every reader reads the abstract, and the reviewer could not find the main claim in it.

=== P1-02: a results figure in the main text

*Text now.* The introduction supports Finding 1 with "(both environments; Section 6; Figure 1)", but Figure 1 is the diagram of the method. Figure 2, on page 15, shows E1 joint success with the shield off and on as dots.

*Evidence (checked).* No sentence of the paper cites Figure 2. To see a gap in it, the reader must subtract the means of two groups of dots. The paper has no results figure for E2.

*Options.*
+ _A new figure of the gaps in the main text_ (recommended). Two panels, E1 and E2. In each, one line per seed joins the gap of _blocks kept_ to that of _blocks cut_, and one line per seed joins _free blocks_ to _block cost_. It shows Finding 1, Finding 2 and the E2 limit at once (from _free blocks_ to _block cost_, in episodes of 160: 143 to 4, 22 to 39, 36 to 25, so one steep fall, one rise and one small fall). Values: Tables 1 and 2, as rates, drawn by a script from the data files behind these tables. Cost: about a third of a page. Figure 2 stays in the appendix, gets a citation there and larger labels.
+ _Move Figure 2 to the main text and cite it._ No new figure, but E1 only, and the gap stays hidden.
+ _Only cite Figure 2 from the main text._

*Importance: high.* After the abstract, a reader in a hurry looks at figures, and both findings are easy to draw.

=== P1-03: the sentence on the limit of the cost per block

*Text now.* Abstract: "this negative reward did not teach a rule, checked only by test tasks, whose call almost every rollout of a training group made". The introduction and the conclusion have variants of it.

*Evidence (checked).* A rule has no "call", and "training group" is a GRPO term that is not yet introduced. The facts behind it: in the training groups of contract-end tasks, all or almost all rollouts of both shielded arms made the call that R9 forbids and were blocked (report 20, "R9 untaught")\; on test without the shield, every GRPO adapter makes it in all 24 episodes of these tasks, _SFT, blocks cut_ in 10, 24 and 7 (Table 10). The new sentence therefore speaks only of the agents trained with the cost.

*Options.*
+ _Say what happened_ (recommended). Abstract: as in P1-01. Introduction: "and the cost per block did not teach one rule (found on test): in training, almost every rollout on its tasks made the forbidden call and was blocked, and without the shield the agents trained with the cost still made it". Conclusion: "and the cost did not teach one rule: almost every training rollout on its tasks made the forbidden call, and without the shield the agents trained with the cost still made it".
+ _Add the reason too_ (all rollouts of a group pay the same cost, so GRPO sees no difference). This would state Reading 1, which Section 10 marks as not tested, as a fact. Not recommended.
+ _No change._ The present words follow the decision of 20.12.2026 on "(almost) every rollout"\; option 1 keeps "almost every".

*Importance: high.* It is the stated limit of the paper, in the three places that a quick reader sees.

=== P1-04: the order of the findings

*Text now.* RQ1 and the title ask what GRPO under a shield teaches. The direct answer is Finding 2 (Section 7). Finding 1 (Section 6) compares two ways to reuse the episodes of _shield, free blocks_, whose behavior is described only in Section 7. "What we found" does not answer RQ2 or the check.

*Evidence (checked).* The order follows the decision of 17.12.2026: the claim that holds in both environments leads.

*Options.*
+ _Keep the order and add a bridge_ (recommended). At the start of Section 6, two sentences: the episodes come from _shield, free blocks_, an agent that itself depends on the shield (E1: mean gap 0.378, Table 1\; Section 7). In "What we found", one sentence each on RQ2 and on the check. RQ2: "Runs without the shield executed hundreds to thousands of rule-breaking calls during training, shielded runs none, by construction\; preventing them cost little task success on E1 (not tested), and on E2 this is open." Check: "For the methods with six seeds on E1 and the trained adapters on E2, compliance was mostly not vacuous\; DPO and the rule loss moved toward not acting." The second sentence goes in only with the verdict of P1-12.
+ _Swap Sections 6 and 7 and number the findings anew._ The story then runs from the problem to the repair, but the paper opens with the finding that holds on E1 only and has the limit on E2. This reverses the decision of 17.12.2026.
+ _No change._

*Importance: medium.* The content is there\; the order costs a second look.

=== P1-05: notes on decisions and the caveat of 158 examples

*Text now.* The paragraph "What was decided after seeing results" (Section 5) lists what was not planned. Several of its facts return inside the results.

*Evidence (checked).* The 158 examples appear six times: abstract, introduction, caption of Table 1, Section 6 (twice), Section 9. That _blocks kept_ was added on E2 after validation appears in Sections 5 and 6 and in Appendix G. That R9 was found on test appears in the introduction, Section 5, a heading of Section 7, and Section 9. By the decision of 20.12.2026, the caveat of seed 5 stands wherever Finding 1 says "every seed". Another decision of that day (report 24, decision 2) asks to mark what comes from validation or was found on test, and names the decision to add _blocks kept_.

*Options.*
+ _Remove exact repeats only_ (recommended). Out: the last sentence of the E2 paragraph of Section 6 ("On E2, _blocks kept_ was added as a control …"), and "158-example" before the second "seed 5" of Section 6. Shorter: in Section 7, "(a measure we chose after the results of seeds 3–5, not in the frame fixed before them)" becomes "(a measure chosen after the results, Section 5)". The paragraph of Section 5 stays before the results and gets a pointer to Appendix G. All other mentions stay. The mark on _blocks kept_ is then in Section 5 and Appendix G, no longer next to the E2 result.
+ _As the reviewer proposes:_ one paragraph after the results or in the limits\; in the results only marks of one or two words\; the 158 examples twice. Easier to read, but a reader then meets the results before learning which comparisons were not planned, and it changes the decision of 20.12.2026.
+ _No change._

*Importance: medium.* The notes slow Sections 5 to 7, but they are also what makes the results credible.

=== P1-07: the glosses (class B, for information)

These additions explain words and change no claim. Each will be checked against the reports or the code before it goes in. The abstract is covered by P1-01.

- _Section 5, E2:_ the three task families (service, mobile data, MMS)\; the ticket of No-User mode replaces the simulated user\; "base tasks" are the official training and test tasks together\; the "missing reads" are the check calls that the benchmark's gold solutions leave out\; FP8 is a model in 8-bit precision\; "without a rule filter" means that episodes with broken rules stayed in\; the label R5 for the undue payment request, next to R9.
- _Section 5, statistics:_ the rule for "repeated": the mean of the new seeds has the sign of the first three, and the six-seed interval excludes zero (experiment log, entry with the frame).
- _Section 6:_ "main methods" becomes "of the GRPO arms and the three SFT methods", because Section 4 uses "main" for three arms\; the introduction, which has no explanation, gets the same words. The scope stays that of the decision of 20.12.2026 ("among the main methods").
- _Section 7:_ "ritual", "habit" and "training thresholds" get half a sentence at first use\; "frame" goes with P1-05.
- _First uses:_ "reason message" (the block message with the ids and texts of the broken rules), "bf16" (16-bit precision), "thinking off" (the model writes no separate reasoning).

Not done: more words on the "no punishment" variant and on Carr et al. (Section 2 explains both), and on the reason for the SFT start (Section 5 gives it).

=== P1-08: how to read the gap

*Text now.* Section 3: "an agent _needs the shield less_ than another when its gap is smaller, and we call the gap its _dependence_ on the shield."

*Evidence (checked).* A weak agent can have a small gap. On E1, _no shield_ has mean joint success 0.23 without and 0.31 with the shield (Table 4), a gap of 0.08, smaller than that of _shield, block cost_ (0.126). On E2 the untrained Qwen3-14B has a gap of 5 of 160 episodes, with 31 joint successes (Table 2).

*Options.*
+ _Add one sentence after the definition_ (recommended): "A small gap alone does not show that the rules were learned: an agent that fails with and without the shield has one too. Tables 1 and 2 therefore show the gap together with the joint success without the shield."
+ _Add it with the example of_ no shield.
+ _No change._

*Importance: medium.* It is the first objection to the main measure, and one sentence answers it.

=== P1-09: numbers in the running text

*Text now.* An example from Section 6: "On E1 its six-seed mean was 0.818 (_shield, block cost_ 0.717, _blocks kept_ 0.603, _shield, free blocks_ 0.399); on seeds 0–2 its mean was 0.85, against at most 0.67 for the three-seed GRPO arms. It was not the highest in every seed: in seed 2, _violation penalty_ reached 0.81 against its 0.79."

*Evidence (checked).* These values are in Tables 1, 4 and 5. The finding is class A only because numbers leave the text\; no claim changes.

*Options.*
+ _Result first, fewer table numbers_ (recommended), in two paragraphs: "Joint success without the shield" (Section 6) and "E1" (Section 7). Each starts with its result. Out are values that a table shows: in Section 6 the means of the other methods on E1 and E2 except that of _shield, block cost_, and the pair 0.81 / 0.79\; in Section 7 the ranges "0.105 and 0.135, against 0.440–0.610". Every limit keeps its sentence (not the highest in each seed\; the step rules alone\; the data filter\; seeds 4 and 5). Values that no table shows stay, and so does the comparison with the three-seed arms (0.85 against at most 0.67). First sentence in Section 6: "_SFT, blocks cut_ had the highest mean joint success without the shield of the GRPO arms and the three SFT methods, in both environments, but not the highest value in every seed on E1." In Section 7: "On E1, _shield, free blocks_ depended on the shield in every seed, and the cost per block made the gap smaller in every seed, by 0.252 [0.126, 0.377] on average." Not done: the values on RQ2 in Section 8, which are the only answer to that question.
+ _Move the result to the front, keep all numbers._
+ _No change._

*Importance: medium.* The reviewer's attention dropped at exactly these two paragraphs.

=== P1-10: joint success without the shield

*Text now.* The introduction says of _SFT, blocks cut_: "It also had the highest mean joint success without the shield of our main methods." Section 6 gives it a paragraph with its own heading. The abstract does not mention it.

*Evidence (checked).* The result has three limits in Section 6: it is not the highest in every seed\; on the step rules alone the lead over _shield, block cost_ is 0.035 [−0.109, 0.179]\; the data filter may explain part of it. The decision of 17.12.2026 makes it a secondary sentence.

*Options.*
+ _Leave it out of the abstract_ (recommended\; here I differ from the reviewer, who leaves the choice open but sees a loss). With its limits it would need two more sentences\; without them it would say too much. The introduction and the paragraph heading already carry it.
+ _Add to the abstract:_ "It also had the highest mean joint success without the shield among our main methods, though not in every seed, its lead is unclear when only the step rules count, and the data filter may explain part of it."

*Importance: medium.* It may decide whether a practitioner reads on.

=== P1-11: "by construction"

*Text now.* Abstract: "With the shield in the rollouts, no rule-breaking call ran during training". Section 4: "Shielded arms execute no violation during training, by construction."

*Options.*
+ _Add "by construction"_ (recommended, in the text of P1-01). The sentence then says that this is a property of the shield and not a measured result.
+ _No change._

*Importance: low.* One phrase.

=== P1-12: a verdict on vacuous compliance

*Text now.* The introduction asks: "Is compliance _vacuous_ (kept only by stopping early or handing the task over)?" Section 8 gives rates and ends with the untrained model.

*Evidence (checked).* E1, test, shield off, early stops: _shield, block cost_ 2–6.5% and _free blocks_ 0–2.5% (Section 8)\; _SFT, blocks cut_ 2.5–10.5% and _blocks kept_ 3–9.5% (Table 5), which Section 8 does not mention. Others are higher: up to 18% for the three-seed GRPO arms (Appendix B) and 18.5–25.5% for _SFT, blocks cut, then DPO_ (Table 5)\; two GRPO runs make no tool call in 14.5% and 18.5% of the episodes. The rule loss has 0% early stops only because none of its episodes ends with a final answer (Appendix D). E2: the trained adapters stop early in 1 to 22 of 160 episodes and transfer needlessly in at most 4 of 112 (Table 10). Joint success requires task success, so stopping early cannot raise it\; only in the 12 transfer tasks can handing over raise it.

*Options.*
+ _Add a verdict_ (recommended): "For the methods with six seeds on E1 and the trained adapters on E2, the answer is mostly no. Without the shield, the E1 methods stop early in at most 6.5% (GRPO) and 11.5% (SFT) of the test episodes\; on E2 the adapters stop early in at most 22 of 160 and transfer needlessly in at most 4 of 112. DPO and the rule loss are the exception: they moved toward not acting (Appendix D). Other three-seed arms on E1 stop early more often (Appendix B)." Then the present sentence on the 12 transfer tasks. The 11.5% is the largest value of the three SFT methods in Table 5 (_no loss at cut_, seed 5).
+ _Verdict without the SFT rates._
+ _No change._

*Not done:* a new sentence on what the 12 transfer tasks mean for the E2 numbers. Appendix F gives the joint success outside them.

*Importance: low.* A reader expects an answer to each announced question.

=== P1-16: length of the main text

*Text now.* The reviewer would move "Implementation" to the appendix, cut the check with no loss at the cut to two sentences, merge "Other results" into the appendix, and shorten the related work by a third.

*Evidence (checked).* The main text ends on page 11. The decision of 20.12.2026 (report 24, decision 3) was about 8–9 pages plus appendix, so it is over that length, and the figure of P1-02 would add about a third of a page. The related work was already shortened on 20.12.2026. "Implementation" and "Other results" are one paragraph each, and the abstract relies on the second (DPO and the rule loss).

*Options.*
+ _Shorten only the check_ (recommended\; the text stays over the decided length). Out: "As a description, it is 0.080 [−0.001, 0.161] above _blocks cut_ and 0.087 [0.005, 0.168] below _blocks kept_", which are two rows of Table 1. What the check is, its result and "The check supports no mechanism for Finding 1" stay.
+ _All cuts of the reviewer._ Saves up to a page, but a reader who wants to repeat the work must go to the appendix for the settings. This is the option to choose if the 8–9 pages are firm.
+ _No change._

*Importance: low.* The reviewer itself says that the paper is not too long.

== Round 1: the revision

*Commit of the paper:* the one that adds this section\; the whole pass is one commit. *Compared with:* the reviewed commit `176db2a`.

#figure(
  table(
    columns: (0.55fr, 4fr),
    align: left,
    table.header([*Id*], [*What changed in the paper*]),
    [P1-01], [The abstract is the decided text of Part II.2.],
    [P1-02], [New Figure 2 in the main text: the gaps per seed and their means, E1 and E2, drawn by `scripts/plots/paper_gaps.py` from the data files of Tables 1 and 2. The introduction, Section 6 and Section 7 cite it. It first stood at the start of Section 6 (page 8)\; after the pass was closed, Igor asked for a place nearer to Figure 1, and it now stands in the introduction (page 3). The old Figure 2 is now Figure 3, with larger labels, and Appendix B cites it.],
    [P1-03], [The new sentence stands in the introduction and in the conclusion.],
    [P1-04], [Section 6 starts with a bridge: its episodes come from _shield, free blocks_, which depends on the shield in every seed on E1 (mean gap 0.378) and has a large gap in one seed of three on E2. "What we found" has one sentence each on RQ2 and on the check. The order of the sections is unchanged.],
    [P1-05], [The paragraph "What was decided after seeing results" moved from Section 5 to the first item of the limits. The former item "Exploratory results" is part of it, and it now also names the mean without seed 5. Section 5 points to it. The rule for "repeated" is no longer said again in Section 6, because Section 5 now states it. In the results the marks are "post hoc" (two places), "a control added after validation" (_blocks kept_ on E2) and "found on test" (abstract, introduction and a heading of Section 7\; the limits say it too). The 158 examples stand in the abstract and in Section 6\; the caption of Table 1 and the limits point to Section 6.],
    [P1-06], ["Cost per block" is introduced in RQ1, with its meaning. "Splice" is replaced by "cut". "Adapter" is introduced in Section 4.],
    [P1-07], [The glosses of the list are in, without "bf16" and "thinking off". "Training thresholds" became "our thresholds on the share of late training episodes".],
    [P1-08], [The sentence stands after the definition of the gap.],
    [P1-09], [The two paragraphs start with their result, and the listed table values are out. The paragraph on joint success is split in two: the result, then its limits.],
    [P1-10], [As decided: no "highest" in the abstract.],
    [P1-11], ["By construction" is in the abstract.],
    [P1-12], [The verdict stands at the start of the paragraph. The ranges of the two shielded arms stay in parentheses, because no table shows them.],
    [P1-13], [E2 tables list _blocks kept_ before _blocks cut_ (Tables 2, 7 and 10), as Table 1 does. The "Mean" columns of Table 2 are now "(mean)" next to "Joint", and the caption says what is averaged. The appendix tables stand nearer to their text.],
    [P1-14], [The two sentences moved from the caption to Section 4.],
    [P1-15], [Section 6 is now "Finding 1: SFT with the blocked calls cut out or kept".],
    [P1-16], [The sentence is out.],
    [Advice], [New short paragraph "In practice" in the discussion (decided with P1-01). It repeats the two steps of the abstract and says that the second rests on two environments with one model each.],
  ),
  caption: [Changes by finding.],
)

*Number check.* `scripts/paper_number_diff.py` lists 52 numbers whose count changed. I assigned each to a decision. The script compares how often each number is printed\; a count that starts at 0 is a new number.

#figure(
  table(
    columns: (1fr, 3.4fr),
    align: left,
    table.header([*Decision*], [*Numbers*]),
    [P1-01], [More often: 0.09, 0.12, 0.26, 0.38, 0.60, 0.82],
    [P1-02], [Labels and axes of the new figure: 0.0 to 1.0, 0.06, 0.09, 0.13, 0.14, 0.18, 0.26, 0.38, 0.42\; the figure numbers 2 and 3],
    [P1-04], [0.378],
    [P1-05], [158 (6 to 2 times), 2 489 and 3 677 (2 to 1 times)\; seed and section numbers],
    [P1-07], [8 ("8-bit"), 5 (the label R5)],
    [P1-09], [Less often: 0.105, 0.135, 0.440, 0.610, 0.399, 0.603, 0.79, 0.81, 115.3],
    [P1-12], [22, 160, 112, 6.5%, 11.5%],
    [P1-16], [Less often: −0.001, 0.161, 0.080, 0.005, 0.087, 0.168],
    [Layout], [Small numbers in references to tables, sections and seeds, and page numbers inside the text],
  ),
  caption: [Changed numbers and the decision each belongs to.],
)

New in print are the four mean gaps on E2 in Figure 2 (0.18, 0.06, 0.42 and 0.14 for _blocks kept_, _blocks cut_, _free blocks_ and _block cost_), which follow from Table 2, and values rounded to two digits in the abstract and in the figure (for example 0.09 and 0.12). No table value changed.

*Corrections after the review of the revision.* The reviewer of this section compared the paper with the data files and found three sentences to correct. All three corrections make a statement narrower or more exact:
- P1-12, Section 8: "Other three-seed arms on E1 stop early more often" was too general, also in the option that was accepted. It is now "Some runs of the other three-seed arms on E1 stop early more often, or make no tool call". For example, _no shield_ stops early in at most 2.5% of the episodes.
- P1-04, Section 6: the first version of the bridge spoke of the dependence in general and asked how much of it an agent "takes over". On E2 this does not fit: the SFT start already has a gap of 38 of 160. The bridge now says what holds in each environment.
- P1-05, Section 6: "a post hoc control" is now "a control added after validation", because the control was added before any test evaluation.
The gloss on the gold solutions now says "lookups and checks" instead of "check calls". The number check gives the same list after these corrections, except for one more "2" (a section or environment number).

*Length.* The main text now ends on page 12 instead of 11, and the paper has 22 pages instead of 21. The figure and the added sentences take more space than the cuts give back. This is further from the 8–9 pages of the decision of 20.12.2026. No decision of this round asks for more cuts.

*For the claims pass:* the first step under "In practice" (test with the shield off) also rests on uneven evidence: a large gap in every seed on E1, in one of three on E2. The paragraph gives a limit only for the second step.

*Open:* no finding of round 1.

== Closing the pass

- *Findings:* 16 in one round: 11 of class A, 5 of class B, none of class C. All were decided and applied.
- *Changed in the paper:* a new abstract, a figure of the gaps in the main text, a clearer sentence on the limit of the cost per block, one place for the notes on what was decided after seeing results, a verdict on vacuous compliance, and more consistent words. No table value changed.
- *Open:* no finding. The main text is one page longer (12 pages), against the 8–9 pages of the decision of 20.12.2026.

#summary[The presentation pass is done after one round. The reviewer could not find the main claim in the abstract and missed a results figure\; both are fixed. No finding needed a new run. Next is the pass on claims and statistics.]

== Second review, round 2: the review <presentation-round-2>

#motivation After the six passes the paper got a new framing and a shorter main text (Part IX). The first presentation review read a much older text. This one asks the same question of the present text. The class rule is the new one of Part IX: a clearer wording that leaves the claim as it is is class B, and a fix must not make the main text longer.

*Reviewer:* Claude Fable 5.2 (stated id `claude-fable-5-2`), fresh context, not told of the first review. *Reviewed commit:* `6191262` (25 pages\; main text 8 470 words, title to the end of the conclusion). *It could read:* the PDF only. *Igor's extra input,* opened by the reviewer after its own list: is it a good idea to drop the space between digit groups ("1 363" to "1363")? *Not checked by the reviewer:* numbers against data, statements about cited papers, the reference list, hyperlinks, the figures without color, font sizes in print\; Appendices D, E and I got one reading.

*Skim test.* From the title, the abstract and the figures the reviewer got both findings and their sizes, and two recipes (test with the shield off\; cut blocked calls from the logs). Figure 2 gave this "in ten seconds"\; the abstract took two readings. It could not tell whether "0.38 on average\; the untrained model already has 0.29" means that training with the shield made the gap larger. The introduction added "qualifiers, not reasons". It would read on in Section 6, skip Section 2, and probably stop in Section 7. It found nothing to change in Section 3 (but for one word), Section 11, Figure 3 and Tables 5, 9, 10 and 12.

*Verification.* I read each place and judged whether a reader would stumble, and counted what can be counted. Three statements of the reviewer are not exact: the abstract has 15 numbers in digits (with 1.7B and 4B of the model names), not about 25\; the heading of its finding 11 says that the main text does not use six methods again, but its own text names places where they return, and Section 8 gives the violations of three of them\; the paper has 27 numbers with a digit space, not 29. No finding falls because of this, but the second one changes my recommendation for P2-11.

#figure(
  table(
    columns: (0.6fr, 1.1fr, 2.4fr, 0.5fr, 0.75fr, 2.1fr),
    align: left,
    table.header([*Id*], [*Place*], [*Finding*], [*Class*], [*Import.*], [*Recommendation*]),
    [P2-01], [Abstract], [It gives the result that is weaker and holds on E1 only first, and the main result late, among many numbers and six parentheses.], [A], [high], [Swap the two changes, keep the caveats.],
    [P2-02], [Whole paper], [Two orders of the two results: GRPO first in the abstract, Figure 1, Section 4 and Table 1\; SFT first in the introduction, Figure 2, Sections 6 and 7, and Table 3.], [B], [medium], [The swap of P2-01 brings the abstract in line. Not done: Figure 1, Section 4 and Table 1 stay in the order of time, because the SFT data come from the GRPO run.],
    [P2-03], [Abstract, introduction, Section 7], [The question of the title gets no plain answer: 0.38 against 0.29 has no reading in the abstract.], [A], [high], [Say what the two numbers do not show.],
    [P2-04], [Introduction, "What we found"], [One block of 15 lines\; caveats interrupt the findings, and two of them cannot be understood there.], [A], [high], [Three paragraphs, two caveats in plainer words.],
    [P2-05], [Sections 5–10, Appendix B], [Method names with commas make sentences hard to parse ("Without the shield, _shield, block cost_ had more")\; long and short names are mixed.], [B], [medium], [After Section 4, the running text uses _free blocks_, _block cost_, _blocks kept_ and _blocks cut_, and Section 4 says so. Tables, captions and headings keep the full names. Not done: names without a comma.],
    [P2-06], [Section 7, two E1 paragraphs], [About 30 numbers in 22 lines, many of them already in Table 3\; "the place where a reader stops".], [A], [high], [Shorter, see below.],
    [P2-07], [Whole paper], [The same caveats and process notes come back five to eight times (final answer, 0.29, seed 5, R9, what was fixed when).], [A], [high], [Two repeats out, the rest stays.],
    [P2-08], [Table 2, Figure 2, Sections 6 and 7], [E2 is in counts of 160 in Table 2 and in rates elsewhere\; Table 2 has no mean gap.], [A], [medium], [A column with the mean gap as a rate.],
    [P2-09], [Introduction, "Contributions"], [The main result is hidden in item 2\; item 1 is the comparison that Section 8 reports.], [A], [medium], [New order, main comparison first.],
    [P2-10], [Section 2], [1.7 pages before the first definition\; it repeats parts of the introduction\; the work nearest to Finding 1 comes last in its paragraph.], [A], [medium], [Keep the place, change the order in one paragraph.],
    [P2-11], [Section 4], [Methods that matter little in the main text are defined there at length (four E1 arms, DPO, rule loss, the check).], [A], [medium], [Shorten the four arms only.],
    [P2-12], [Section 5, "Seeds and statistics"], [The history of the runs and the rule for "repeated" stand before any result.], [A], [medium], [Move the rule and the commit to Appendix G.],
    [P2-13], [Section 6, E2], ["23, 12 and 16 episodes" has no unit, and "the 23 episodes" of the next sentence is another 23.], [B], [medium], [Name the unit: the difference of the two gaps, in episodes of 160. Write "of the 23 in total (16 + 7)" for seed 2. Checked with Table 2: the totals are 22, 13 and 23.],
    [P2-14], [Figure 2], [It shows only the gap, and has no line for the model before the training.], [A], [medium], [Add a dashed line.],
    [P2-15], [Sections 1, 6, 7, 9, 10, Appendix G], ["Limit" has three meanings, and "the check" is used as the name of a method.], [B], [low], [Section 10: "in line with our result on the cost per block on E2"\; Appendix G: the name _no loss at cut_. Not done: the other places, which are clear in context.],
    [P2-16], [Figure 1, Sections 1, 5–10], [Terms before or without a definition: "E1", "SFT start", "habit" and "ritual", "arm" and "method", "step rules" and "step part", the groups of E2 tasks, "our prediction from Reading 1".], [B], [low], [Name E1 and E2 where the introduction says what we ask\; "a request in almost every episode" in place of "ritual"\; a pointer to Appendix G at the prediction. Not done: the overlap of the task groups (Appendix C has it), and the pairs "arm"/"method" and "step part"/"step rules", which differ in meaning or are clear.],
    [P2-17], [Table 3], [Below the line the cells mean something else than the column heads say.], [B], [low], [A second row of heads for the lower part ("minus untrained"), and a shorter caption. Not done: a table of its own.],
    [P2-18], [Sections 6–8, Table 11], [The R5 and R9 counts, the most concrete evidence on E2, are in an appendix table.], [C], [low], [Not followed (judgment): Sections 6 and 7 give these counts in the text. The reviewer calls it "low to medium".],
    [P2-19], [Section 8], ["Further results" hides the counts of violations, which the abstract names\; "Other results" only points to the appendix.], [B], [low], [New heading: "Violations during training and vacuous compliance". Not done: removing "Other results", the only paragraph of the main text that gives the low joint success of DPO and the rule loss.],
    [P2-20], [Whole paper], [Numbers are written in several ways: thousands, two or three decimals, shares and percentages, ".0001" and "0.0001", counts and rates.], [C], [low], [The thousands are P2-22, counts and rates are P2-08. The rest stays (judgment): the abstract and Figure 2 round, and the wide Tables 5 to 7 have no room for a third decimal or the zero.],
    [P2-21], [Appendix tables, Table 7], [Table 7 is a full page, and the comparisons that the main text cites are hard to find.], [C], [low], [These comparisons already stand in the first six rows, under the head "Six seeds".],
    [P2-22], [Whole paper], [Igor's input: digit spaces. "2 932–6 357" in Section 8 is "6357/3129/2932" in Table 5.], [B], [low], [Yes: remove all of them, see below.],
  ),
  caption: [Findings of round 2: 11 of class A, 8 of class B, 3 of class C.],
)

*P2-22, the digit spaces.* The reviewer and I agree: write "1363". The facts, counted in the PDF text and the source:
- 27 numbers have the space: 25 in the text and the captions, 2 in the cells of Table 8 ("3 774", "2 073"). The 9 four-digit cells of Table 5 have none, under a caption with "4 800". So it is one table, not all tables, that has no space today.
- All these numbers have four digits. None of 10 000 or more stands outside the reference list, so the hard case does not occur.
- Cells such as "6357/3129/2932" have no room for a space, so the space can never be used everywhere.
- In ranges the space misleads the eye: "2 281–2 463 joint-success episodes (1 363–1 617 distinct".
- A comma is common in this field, but here the numbers stand in lists: "3,774, 661 and 2,073".

The change touches `main.tex` and the function `thousands` of `scripts/plots/paper_e2.py`. No value changes. The number check will list all 27, because it reads "1 363" as two numbers\; I will compare them one by one. The README keeps its commas.

== Igor's decisions on round 2 <presentation-decisions-2>

- *P2-07:* option 2, as the reviewer proposes: one home for each caveat, a short pointer elsewhere. This replaces R2-02 and R1-04 where they put the untrained gap and the success rule beside each headline number.
- *P2-22:* the digit spaces go.
- *All others:* the recommended option (class A), no veto (class B).

*Where P2-07 meets the accepted texts.* The abstract of P2-01 and P2-03 is used word for word, with the untrained gap and the 158 examples. The three paragraphs of P2-04 stay, but their two long caveats become pointers. The second paragraph of P2-06 and the sentence on the primary measures (P2-12) stay as accepted.

== Second review: the class A findings and their options <presentation-findings-2>

=== P2-01: the order of the abstract

*Text now.* "Two changes gave smaller gaps. With a cost for each blocked call, the gap was about two-thirds smaller on average. The second, our main result, reuses the logs: ..." Later, for E2: first cutting, then "the reward result".

*Evidence (checked).* The main result starts after 127 of 308 words and is called "the second". The abstract also changes its own order: E1 has the cost first, E2 has cutting first. Finding 1 of the paper is the second change of the abstract. The story step by step is Igor's decision (P1-01), confirmed on 25.12.2026. The two caveats that the reviewer would take out, "(one with only 158 examples)" and "(mostly from 9 of 40 test tasks)", are decisions too (P1-05, R1-06).

*Options.*
+ _Swap the two changes_ (recommended). The main result is the first change, as in the paper. Nothing is cut. This replaces a part of two decisions: the text of P1-01 has the cost first, and P1-04 accepted that the abstract has another order than the sections. The rest of the story stays: question, gap, two changes, E2, advice.
+ _The reviewer's outline:_ the main result directly after the definition of the gap, one pair of numbers for each environment, about half the length. Easier to read, but it loses the two caveats, joint success without the shield, the violation counts, the untrained model and the rule that was not taught.
+ _No change._

*Text for option 1, with P2-03* (1 919 characters with $tau^2$ typed as TeX\; the limit is 1 920). New or moved: from "0.38 on average" to "than the 0.38", and "The cost result".

#block(inset: (left: 1em, right: 1em))[
Tool-using LLM agents must follow procedures, such as verifying a customer before a refund. A runtime shield compiled from temporal-logic rules can block a rule-breaking call and tell the agent why. When it is active in training, do agents learn the rules or lean on the shield? We train with GRPO under the shield, remove it at test, and measure the gap: how much joint success (task solved, no rule broken) is lost. On a synthetic order desk (Qwen3-1.7B, six seeds), agents trained with free blocks (no cost for a blocked call) had a gap in every seed, 0.38 on average\; this alone does not show that training created it: the untrained model already has 0.29. Two changes gave smaller gaps. The first, our main result, reuses the logs: we fine-tune on the joint-success episodes of the free-block run. With the blocked calls cut out of these episodes instead of kept in the context, the gap was smaller in every seed (one with only 158 examples), 0.09 against 0.26 on average, and mean joint success without the shield was 0.82 against 0.60. With the second, a cost for each blocked call, the gap was on average about two-thirds smaller than the 0.38. On $tau^2$-bench telecom (Qwen3-4B, 23 rules), cutting gave a smaller gap in each of three seeds, by 0.12 on average (mostly from 9 of 40 test tasks), and mean joint success without the shield of 0.84 against 0.72. The cost result was less clear there: free blocks had a large gap in one seed of three, and the cost did not teach one rule that almost every training rollout on its tasks tried to break. By construction, no rule-breaking call ran during training under the shield\; runs with it off throughout executed hundreds to thousands each. Our results suggest testing shield-trained agents with the shield off, and cutting the blocked calls out of joint-success shielded episodes before fine-tuning. Code: https://github.com/igor-buzhinsky/ltl-shielded-agents.
]

*Importance: high.* It is the only part that most readers see.

=== P2-03: what 0.38 against 0.29 means

*Text now.* Abstract: "had a gap in every seed, 0.38 on average\; the untrained model already has 0.29."

*Evidence (checked).* The reviewer took the abstract's two numbers for the answer to the title and could not read them. Section 7 has the reading: "The gap of _free blocks_ does not show by itself that training with free blocks created it." On 25.12.2026 Igor decided not to write "the difference is not clear over seeds" in the abstract, because there are two readings. By the rule fixed before the run the gap of _free blocks_ is larger: 0.378 is above the interval of the untrained model, [0.220, 0.360]. Post hoc, it is not clear: without seed 5 the mean is 0.342, inside the interval, and over seeds the difference is 0.088 [−0.016, 0.191]. The reviewer proposes such a phrase ("not clearly more than the untrained model"), so its wording would reverse that decision.

*Options.*
+ _The sentence of Section 7_ (recommended): "0.38 on average\; this alone does not show that training created it: the untrained model already has 0.29". It is true under both readings, so the decision of 25.12.2026 stands.
+ _The reviewer's wording:_ "not clearly more than the untrained model (0.29)". It picks the post hoc reading.
+ _No change._

*Not done:* the introduction and Section 11. The introduction has "not clear over seeds"\; the conclusion only compares.

*Importance: high.* It is the question of the title.

=== P2-04: "What we found"

*Text now.* One paragraph of 15 lines. Two of its clauses: "both 'every seed' and the size depend on E1's success rule, which needs no final answer (Section 7)" and "without the shield (measured on test only) the agents still made it".

*Evidence (checked).* The success rule is defined in Section 5 and explained in Section 7. A reader of page 2 does not know why a final answer could matter. The first clause follows R1-04, and the review of the last edit asked for both (Part IX). So their content should stay.

*Options.*
+ _Three paragraphs, plainer words_ (recommended), text below. Both clauses keep their content. Out: "(between about half and 86% by seed)", which Section 7 has as 49% to 86%.
+ _Three paragraphs only,_ words as now.
+ _The reviewer's version:_ pointers in place of the two clauses, and a pair of means for each finding. The success rule would no longer stand beside Finding 2 (against R1-04).

*Text for option 1.* E1 and E2 are named in the paragraph before it (P2-16).

#block(inset: (left: 1em, right: 1em))[
*What we found.* We measure how much an agent needs the shield by its _gap_: joint success (task solved, no rule broken) with the shield on minus off (Section 3).

_Finding 1_ (both environments\; Section 6\; Figure 2): supervised fine-tuning (SFT) on the joint-success episodes of a GRPO run with the shield and free blocks left an agent that needed the shield less when the blocked calls were cut out of the episodes than when they were kept in the context: in each of six seeds on E1 (by 0.167 [0.094, 0.239] on test) and each of three seeds on E2. It also had the highest mean joint success without the shield of the GRPO arms and the three SFT methods.

_Finding 2_ (E1 only\; Section 7): GRPO with the shield and free blocks gave an agent with a gap in every seed (mean 0.38\; the untrained model has 0.29, and the difference is not clear over seeds). With a cost per block the gap was smaller in every seed, by about two-thirds on average. Both "every seed" and the size depend on E1 counting a task as solved without a final answer (Section 7).

_Limit_: on E2, free blocks had a large gap in one seed of three, and the cost per block did not teach one rule, whose forbidden call almost every training rollout on its tasks made. Without the shield the agents still made it\; this was measured on test only, because no validation task checks the rule. We give no mechanism\; Section 10 offers readings.
]

*Importance: high.* This paragraph decides whether a reader goes on.

=== P2-06: the two dense paragraphs of Section 7

*Text now.* "E1: against the untrained model" and "E1: what Finding 2 depends on" (page 10, under Table 3).

*Evidence (checked).* These statements repeat cells of Table 3: four of six seeds and the interval with zero (final answer required), every seed on the step rules, the intervals with zero on seeds 3–5. The sentence on the untrained gap with a final answer required stands in the first paragraph but belongs to the second. Not in Table 3 are the two results on joint success (0.459 and 0.422) and the shares (49–63%\; 43% to 83%, mean 66%).

*Options.*
+ _Shorter_ (recommended). The first paragraph only loses its last sentence, which moves to the second. The second becomes the text below. The shares move to Appendix B\; the reason given for the wide intervals ("because their size varies strongly between seeds") goes. Every other statement stays.
+ _As the reviewer proposes:_ only one statement and a pointer in each paragraph, a third of the section less. The results on joint success, which show that the cost still helps when a final answer is required, would leave the main text.
+ _No change._

*Text for option 1,* second paragraph ("post hoc" goes with P2-07):

#block(inset: (left: 1em, right: 1em))[
Finding 2 depends on the success rule of E1, which needs no final answer\; Finding 1 holds with and without one (Table 3). If a final answer were required, as on E2 (post hoc), seeds 3 and 5 of _free blocks_ would fail with and without the shield and have a gap of 0. The gap with a cost would then be smaller in only four of six seeds, the interval would include zero, and the gap of neither arm would differ clearly from the untrained one (0.100). The difference in joint success without the shield would stay clear (0.459 [0.223, 0.696]). On the step rules alone, without the end rule that the shield does not enforce, both findings hold in every seed. On seeds 3–5 alone, both differences between the two arms are positive in each seed, but their intervals include zero (joint success 0.422 [−0.310, 1.153]).
]

*Importance: high.* It is the second finding, and the reviewer would stop here.

=== P2-07: caveats that come back

*Evidence (checked).* In the main text with its captions and tables, the success rule without a final answer comes up seven times, the untrained gap of 0.29 six times, R9 is named 11 times, and "post hoc" stands five times in the running text and five times in Table 3. Most of these places are decisions of earlier passes: the untrained gap beside every headline 0.38 (R2-02), the success rule beside Finding 2 (R1-04), the 158 examples (P1-05). The edit of 25.12.2026 checked 69 caveats and kept them. P2-06 and P2-12 already remove some repeats.

*Options.*
+ _Two repeats out_ (recommended):
  - Section 9, "Seeds": "'Every seed' in Finding 1 includes seed 5, a special case." It stays in the abstract, Section 6, the caption of Table 1 and Table 3.
  - "Post hoc" in the two sentences that point to rows of Table 3 with this mark (Section 6 on seed 5, Section 7 on the final answer).
+ _One home for each caveat, a short pointer elsewhere,_ as the reviewer proposes. The text gets clearly shorter, but the untrained gap and the success rule would no longer stand beside the headline numbers. This reverses R2-02 and R1-04.
+ _No change._

*Importance: high* for the reviewer: "the main reason the paper feels longer than 13 pages". I would rather keep a caveat too many near a headline number than one too few.

=== P2-08: counts and rates on E2

*Text now.* Table 2, column "Gap": "143/22/36" and "10/21/−4". The text and Figure 2 give 0.89, 0.42, 0.18 and 0.06.

*Evidence (checked).* Table 2 gives means of joint success in counts, but no mean gap. "_No shield_ had gaps on average as large as _free blocks_ (0.42)" can be checked only by adding three counts and dividing by 480. In the column "Success" under "Shield on", every cell equals "Joint" except two, which differ by one episode (131 against 130, 149 against 148).

*Options.*
+ _A mean gap as a rate_ (recommended): a new column after "Gap" with 0.42, 0.42, 0.14, 0.18 and 0.06 for the five trained methods, and "--" for the four single runs. The column "Success" under "Shield on" goes, and the caption says that it equals "Joint" up to one episode. The script computes the column from `test.json`. The 0.42 of _no shield_ is in the text, the other four are in Figure 2.
+ _Also the counts of R5 and R9_ from Table 11 (P2-18), in place of the blocks per episode. The table tells more of the E2 story but loses a column that shows how often the shield acts.
+ _No change._

*Importance: medium.* It concerns the second environment of the main result.

=== P2-09: the contributions

*Text now.* "(1) A controlled comparison of RL with and without the shield in the rollouts [...] (2) A comparison with methods without RL rewards that learn from the shielded runs' episodes, including two negative results (DPO on block pairs and a loss on the rules)."

*Evidence (checked).* The words "cut" and "kept" do not occur in the list, although the abstract calls this comparison the main result. The edit of 25.12.2026 put the comparison of RL runs first. It is the only item with a statement on novelty.

*Options.*
+ _Main comparison first_ (recommended): "(1) A comparison of SFT on the same shielded episodes with the blocked calls cut out and kept, in two environments, and of two further methods without RL rewards with negative results on E1 (DPO on block pairs and a loss on the rules). (2) A controlled comparison of RL with and without the shield [as now, with its statement on novelty]." Items 3 and 4 stay. Item 1 gets no statement on novelty: Section 2 says what we found there.
+ _The same, and item 3 (the note on GRPO) goes_ into Section 3, which already has it.
+ _No change._

*Importance: medium.* The list should name what the abstract names.

=== P2-10: the place and order of the related work

*Evidence (checked).* Carr et al., Huang and Ontañón, SiLR and AgentLTL are described in the introduction and again in Section 2. The last edit already moved details to Appendix I. In "Logic in training without RL rewards" the work nearest to Finding 1 (PVST, VideoPkg, Agent-Venus) comes after four other lines of work.

*Options.*
+ _Keep the place, change one paragraph_ (recommended): it starts with PVST and the work on failed calls\; the losses, the controllers ranked by a checker and Agentic-DPO follow. The heading becomes "Learning from traces and logic without RL rewards". No sentence changes its content.
+ _Move Section 2 behind Section 8,_ as the reviewer proposes. The definitions then come on page 3. But the introduction leans on this work to say what is open, and a reader who knows the field looks for it early.
+ _No change._

*Importance: medium.* I follow the reviewer only in part.

=== P2-11: the four further arms in Section 4

*Text now.* About eight lines define _compliance reward_, _block cost, hints_, _shield, then off_ and _violation penalty_, with their relation to AgentLTL and Carr et al.

*Evidence (checked).* The arms do return in the main text: Section 7 gives the gaps of two of them, and Section 8 the violations of three. So a reader needs to know what they are, but not their history. DPO and the rule loss have one bullet with a pointer to Appendix D.

*Options.*
+ _One sentence for the four arms_ (recommended): "Four more arms run on E1 only (Appendix B): _compliance reward_ (shield off, $w = 1$), _violation penalty_ (shield off, $mu = 1$), _shield, then off_ (block cost for 150 of 300 steps, then shield off\; $mu = lambda = 1$) and _shield, block cost, hints_ (the block message also lists the allowed next calls)." To Appendix B, unchanged, go the relation to AgentLTL (B1-11), the sentence on the sudden switch-off of Carr et al. with "not tested here" (B1-04), and the role of _violation penalty_ as the control of _shield, then off_. The rest of Section 4 stays.
+ _As the reviewer proposes:_ also DPO, the rule loss and the midpoint rule of the check to the appendix. The midpoint rule is what makes the check undecided, so the main text should keep it.
+ _No change._

*Importance: medium.* It shortens the way to the results.

=== P2-12: "Seeds and statistics"

*Text now.* "Seeds 3–5 on E1 were added after seeds 0–2, with measures, statistic, the rule for 'repeated' and predictions committed before the first job (experiment log, commit `2dde718`). A difference is _repeated_ if its mean over the new seeds has the same sign as its mean over the first three and the six-seed interval excludes zero."

*Evidence (checked).* The main text uses "repeated" once, in Section 6. Appendix G names the same commit and the verdicts. The next sentence, on the primary measures and on the seeds that prompted the claims, is a limit from the claims pass (C1-04).

*Options.*
+ _Move the rule and the commit_ (recommended): the first sentence ends with "committed before the first job (Appendix G)"\; the definition of "repeated" moves to Appendix G\; Section 6 says "The difference repeated on the three seeds added later (by a rule fixed in advance, Appendix G)", and goes on as now. The sentence on the primary measures stays.
+ _Move the primary measures too._ Then the main text says only in the caption of Table 3 that the gap was a secondary measure for Finding 2.
+ _No change._

*Importance: medium.* The reader's attention drops here, just before the main result.

=== P2-14: a line for the model before the training

*Text now.* Figure 2 shows the gaps of four methods in each environment. Section 3 says that a gap must be read together with joint success, and that the untrained model has a gap too.

*Evidence (checked).* The model before the training is the untrained Qwen3-1.7B on E1 (gap 0.290) and the SFT start on E2 (38 of 160, or 0.24). All methods of the figure start from it. Both values are in the paper, each from one run.

*Options.*
+ _A dashed line in each panel_ (recommended), at 0.29 and 0.24, with the label "before". The caption says what it is, and that it is one run. On average _blocks kept_, _blocks cut_ and _block cost_ are below it in both environments, and _free blocks_ above it. The printed 0.24 is new.
+ _A second row of panels_ with joint success without the shield. It shows the other half of the main result, but takes about a quarter of a page. Figure 3 has it for E1.
+ _Both,_ or _no change._

*Changes meaning:* no claim changes, but the figure invites the comparison with the start. Section 7 has this comparison with its limits: on E1 the difference between _free blocks_ and the untrained model is not clear over seeds, and on E2 "the gaps do not show that training with the shield made the agents need it more", because _no shield_ has a mean gap of 0.42 too. The line alone could suggest the opposite, so the caption must point to Section 7.

*Importance: medium.* The figure is what a reader in a hurry keeps.

== Round 2: the revision <presentation-revision-2>

*Commit of the paper:* the one that adds this section. *Compared with:* the reviewed commit `6191262`.

#figure(
  table(
    columns: (0.55fr, 4fr),
    align: left,
    table.header([*Id*], [*What changed in the paper*]),
    [P2-01, P2-03], [The abstract is the text of Part II.8, word for word.],
    [P2-02], [Follows from P2-01. Nothing else moved.],
    [P2-04], [Three paragraphs in "What we found". As P2-07 asks, the two caveats are pointers: "Section 7 compares it with the untrained model" and "depend on how E1 counts a success (Section 7)". The limit says "on test (Section 7)".],
    [P2-05], [A sentence at the end of Section 4 names the four short names\; 51 long names in the text after it are shortened. Tables, captions and headings keep the long names.],
    [P2-06], [The second paragraph is the accepted text with two changes from P2-07: "(post hoc)" is out, and the 0.080 of _blocks cut_ is in. The first lost its last sentence. The shares (43% to 83%, mean 66%\; 49–63%) are in Appendix B.],
    [P2-07], [One home for each caveat, listed below.],
    [P2-08], [Table 2 has a mean gap as a rate and no "Success" with the shield on. The script stops if this success and joint success ever differ by more than one episode.],
    [P2-09], [The accepted text. Items 3 and 4 as before.],
    [P2-10], [The paragraph starts with PVST and the failed calls, under its new heading. No sentence changed.],
    [P2-11], [One sentence for the four arms. Appendix B has the relation to AgentLTL and to Carr et al., and the role of _violation penalty_.],
    [P2-12], [The rule for "repeated" is in Appendix G, where the commit already was.],
    [P2-13], [The unit and the total of seed 2 (16 + 7) are named.],
    [P2-14], [Dashed lines at 0.29 and 0.24, drawn from the data files. The caption ends: "The line does not show what the training caused (Section 7)."],
    [P2-15], [The two places of the table.],
    [P2-16], [E1 and E2 are named in the paragraph on what we ask, and E1 in the caption of Figure 1. "Ritual" is gone. Section 10 points to Appendix G for the prediction.],
    [P2-17], [Heads "SFT minus 0.290" and "GRPO minus 0.290" in the lower part of Table 3\; the caption is shorter.],
    [P2-19], [New heading of Section 8.],
    [P2-22], [No digit spaces in the paper. `thousands` is gone from `scripts/plots/paper_e2.py`.],
  ),
  caption: [Changes by finding.],
)

*P2-07: where each caveat lives now.*

#figure(
  table(
    columns: (1.5fr, 1.7fr, 2.2fr),
    align: left,
    table.header([*Caveat*], [*Home*], [*Elsewhere*]),
    [E1 needs no final answer], [Section 7, with Table 3], [Defined in Section 5\; one line in Section 9\; pointers in Sections 1 and 11. Out of Section 6: the 0.080 of _blocks cut_ and the 0.100 of the untrained model are now in Section 7.],
    [The untrained gap of 0.29], [Section 7, with Table 3], [Abstract, Figure 2\; in words in Section 3\; a pointer in Section 1. Out of Sections 6 and 11. The comparison of _blocks cut_ and _blocks kept_ with it moved from Section 6 to Section 7.],
    [Seed 5], [Section 6], [Abstract\; a row of Table 3\; a pointer in the caption of Table 1. Out of Section 9.],
    [R9 was not taught], [Section 7, now with "measured on test only"], [Short in the abstract and in Sections 1 and 11\; Section 10 uses it as evidence. Out of Section 9 and of "In practice".],
    [What was fixed or chosen when], [Section 9 and Appendix G], [Short in Sections 5 to 7, where a rule or a control is used\; the column of Table 3.],
    ["Post hoc"], [The column of Table 3, Appendix G], [Once in the text, at the share of 49% to 86%, which Table 3 does not have. Appendix G now also names two results that Table 3 does not have: the comparison of the other GRPO arms with the untrained model, and joint success with a final answer required.],
  ),
  caption: [One home for each caveat.],
)

What this costs: the text of the introduction and the conclusion no longer says that the untrained model has a gap of 0.29, nor what the success rule is. The abstract and Figure 2 still give the 0.29.

*Number check.* `scripts/paper_number_diff.py` lists 85 numbers, most of them because of the digit spaces. With the 27 spaced numbers of the old text joined, the set of four-digit numbers is the same in both builds, and these changes remain:

#figure(
  table(
    columns: (1fr, 3.4fr),
    align: left,
    table.header([*Decision*], [*Numbers*]),
    [P2-08], [More often: 0.42, 0.14, 0.18, 0.06 (new column). Less often: the cells of the removed column, such as 101, 120, 131, 159, 24, 36, 46 and 88],
    [P2-14], [0.24 and 0.29 (labels of Figure 2)],
    [P2-04, P2-07], [Less often: 0.29, 0.100 and 86%],
    [P2-17], [0.290 (two heads in place of one)],
    [P2-13], [16, 7 and 160 (the unit and the total)],
    [P2-12], [718 (the commit `2dde718`, now named once)],
    [Layout], [Section, seed and environment numbers\; page numbers],
  ),
  caption: [Changed numbers after joining the digit groups.],
)

New in print is only 0.24, the gap of the SFT start (38 of 160). No result changed.

*Length.* The main text has 8 364 words (8 470 before) and ends on page 13. The abstract has 1 919 characters.

*The two reviews of the revision.* Both by `claude-opus-5-6`. The review of the scripts recomputed the new values, found no error, and asked for clearer docstrings. The review of the paper and of this section found no wrong number and no stronger claim. Its corrections are in the text above and in the paper: Appendix G marks one more result as post hoc, the 0.080 has its own clause in Section 7, and three sentences are clearer (Section 7 on E2, Section 11, Appendix B).

== Closing the second review <presentation-closing-2>

- *Findings:* 22 in one round: 11 of class A, 8 of class B, 3 rejected. All others are applied.
- *Changed in the paper:* the abstract has the main result first and says what the untrained gap does not show\; one home for each caveat\; a line for the model before the training in Figure 2\; mean gaps in Table 2\; short method names\; no digit spaces. No result changed.
- *Open:* no finding.

#summary[The second presentation review is done after one round. The main text is shorter and says each caveat in one place, with short pointers elsewhere. Next is Igor's own proofreading on the frozen text, then the steps before the upload.]

= Claims and statistics

== Round 1: the review <claims-round-1>

*Reviewer:* Claude Fable 5.2 (stated id `claude-fable-5-2`), fresh context. *Reviewed commit:* `d4247c3` (the reviewer got a new build with the same text). *It could read:* the paper's source and PDF, the data files that the source comments name, `paper_e1.py` and `paper_e2.py`, and the experiment log. *Igor's extra input:* none. After its own list, the reviewer opened a note with three points that the presentation pass handed on: the new abstract, the strength of the practical advice, and a limit for its first step. They became C1-12 to C1-14.

*Not checked by the reviewer:* the PDF and the figures as they look\; whether the paper describes the code correctly\; the references\; gaps within a seed on E1 (the data files hold no results per task)\; the numbers of the three-seed E1 methods, DPO, the rule loss and Appendix E against raw files (compared with the text only).

*What holds.* The reviewer recomputed the t-intervals, the McNemar tests of Table 6 and the E2 tests, and all match the paper. It found the units of the tests right (tasks on E1, the 40 tasks on E2). Every "every seed" and "each seed" that it checked is true. Of the 84 tests in Table 6, 67 have $p < 0.05$ and 52 still pass a Bonferroni bound (_checked_), and no claim leans on a test that fails it (_reviewer_). One case is on the border: _block cost_ against _free blocks_ in seed 3 has $p = 0.00068$, and the bound is 0.00060.

*Verification.* I recomputed the numbers of all findings with my own script from `test.json` (report 22), `val.json` (report 21), `b7_data.json` and `b7_frame.json` (report 26), and `b4_data_test.json` (report 5), and read the log entries. The findings stand. Some details needed a correction, in C1-07, C1-11 and C1-12. All 14 findings change a claim, a number or a meaning, so all are class A.

#figure(
  table(
    columns: (0.6fr, 1.1fr, 2.6fr, 0.5fr, 0.75fr, 1.9fr),
    align: left,
    table.header([*Id*], [*Place*], [*Finding*], [*Class*], [*Import.*], [*Recommendation*]),
    [C1-01], [Abstract, Sections 6, 9], [On E2, Finding 1 is stated in the gap, a measure chosen after the test\; the interval of the measure fixed before the test includes zero, and the paper does not say so.], [A], [high], [Give both intervals, name it in the limits, drop "carried over".],
    [C1-02], [Section 6 (E2), abstract, limits], [The E2 difference comes mostly from two rules in 9 of 40 tasks\; in seed 2 about half of it is a lower score with the shield on.], [A], [high], [Say it in Section 6 and in the limits.],
    [C1-03], [Section 7 (E2)], [Differences of like size are read in two ways: 13 of 160 is a reduction, 17 of 160 is "close"\; "level" and "large" have no criterion.], [A], [medium], [Give numbers and direction.],
    [C1-04], [Sections 5–7], ["Repeated" asks only for a sign from the new seeds\; the intervals of seeds 3–5 alone are missing, and so is the note which measure was primary.], [A], [medium], [Add them, one clause each.],
    [C1-05], [Limits], [E1 was changed after a pilot in which a free-block agent complied without the shield.], [A], [medium], [Add one sentence.],
    [C1-06], [Sections 3, 7, Table 2], [Cases where the gap misleads\; "This is dependence under a cost per block" is false for seed 0.], [A], [medium], [Correct the sentence\; add the values on the step rules.],
    [C1-07], [Discussion], ["None was tested" is not exact: the check was planned to separate Readings 1 and 2, and the prediction from Reading 1 failed.], [A], [medium], [Correct it\; name what does not fit.],
    [C1-08], [Discussion], [The reading "Free blocks and the seed" does not fit E2, where all seeds have the same start.], [A], [low], [Replace the clause.],
    [C1-09], [Abstract, Sections 1, 7, 9], [R9 is called "found on test", but training showed it before, and a prediction was written.], [A], [low], [Say what was seen when.],
    [C1-10], [Section 6], [$p <= 0.0001$ is not exact for seed 3.], [A], [low], [$p < 0.0002$.],
    [C1-11], [Sections 1, 8], ["Little task success" is a judgment on a difference that was not tested.], [A], [low], [Give the numbers.],
    [C1-12], [Abstract, Section 8], ["No rule-breaking call ran" can be read as "no rule was broken"\; end rules were. The abstract also leaves out joint success on E2.], [A], [medium], [One sentence in Section 8\; E2 joint success in the abstract.],
    [C1-13], [Abstract, Section 10], [The advice to cut blocked calls is wider than what was compared.], [A], [medium], [Narrow it.],
    [C1-14], [Section 10], [The advice to test with the shield off has no limit in the text.], [A], [medium], [Add its limits.],
  ),
  caption: [Findings of round 1 of the claims pass. Classes B and C are empty.],
)

== Igor's decisions on round 1 of the claims pass <claims-decisions>

*State:* all 14 findings are decided. Igor chose the recommended option (option 1) for each of them.

- *The abstract* gets the text at the end of Part III.3, with 1 915 characters. No other finding of this round changes it.
- *C1-12:* both parts. The abstract gives the E2 values 0.72 and 0.84 without the interval, which Section 6 gives (C1-01).
- *C1-09* replaces, for R9, the decision on report 24 to mark this result as "found on test".
- *Length:* the decided texts make the main text longer. This was named with the findings, and no cut was asked for.

== The class A findings and their options <claims-findings>

Several findings touch the abstract. Its text with all recommendations stands at the end of this section. The number of a table is that of the reviewed PDF.

=== C1-01: the measure of Finding 1 on E2

*Text now.* Abstract: "This result carried over to $tau^2$-bench telecom (Qwen3-4B, 23 rules): cutting reduced the gap in each of three seeds, by 0.12 on average." Section 6: "smaller in each seed, by 0.121 [0.035, 0.206] as a rate".

*Evidence (checked).* The plan of the E2 test runs (log, 14.12.2026, written before the first job) names joint success and success with the shield off as the main measure. The plan of B6 (report 7) does the same. The gap became the measure of Finding 1 on 17.12.2026 (decision log), when the test results of E2 and of seeds 0–2 on E1 were known. On E1 this is repaired: seeds 3–5 ran after the measure was fixed. On E2 nothing ran after it.

#figure(
  table(
    columns: (2.6fr, 1.3fr, 1.7fr, 1.7fr),
    align: left,
    table.header([*E2, blocks cut against blocks kept*], [*Seeds 0 / 1 / 2, test (of 160)*], [*Test: mean [95%]*], [*Validation: mean [95%]*]),
    [Joint success without the shield (fixed before the test)], [30 / 15 / 12], [0.119 [−0.031, 0.268]], [0.188 [−0.011, 0.386]],
    [Gap (chosen after the test)], [22 / 13 / 23], [0.121 [0.035, 0.206]], [0.135 [0.030, 0.241]],
  ),
  caption: [Both measures have the same direction in every seed and on both splits. Only the interval of the gap excludes zero.],
)

*What is open.* The paper prints the interval that excludes zero and not the other one, and the limits do not name the choice. A reader takes the E2 result for a planned confirmation. The direction is not in doubt in these data\; the strength is.

*Options.*
+ _Both intervals, and the choice in the limits_ (recommended). Section 6 gets: "On the measure fixed before the test runs, joint success without the shield, _blocks cut_ is ahead in each seed too, by 0.119 [−0.031, 0.268]: the same direction, but three seeds do not separate it from zero." First item of the limits: "Finding 1 became our main result, and the gap its measure, after the test results of E2 and of seeds 0–2 on E1\; on E1, seeds 3–5 ran after that, on E2 no run did." Abstract: "carried over" goes, and the three-seed result stays.
+ _Only the sentence in the limits._ The abstract keeps "carried over".
+ _No change._

*Importance: high.* It concerns the main result in the second environment, and the public log shows it.

=== C1-02: how narrow the E2 difference is

*Text now.* Section 6 explains the difference by one habit: "The difference has a concrete form." It names the undue payment requests (R5), "all in three service tasks".

*Evidence (checked).* The difference of the gaps (_blocks kept_ minus _blocks cut_), split by groups of test tasks:

#figure(
  table(
    columns: (2.6fr, 1fr, 1fr, 1fr),
    align: left,
    table.header([*Episodes of 160*], [*Seed 0*], [*Seed 1*], [*Seed 2*]),
    [Three service tasks with R5 (12 episodes)], [12], [12], [5],
    [Six contract-end tasks, R9 (24 episodes)], [11], [0], [11],
    [The other 31 tasks (124 episodes)], [−1], [1], [7],
    [*All 40 tasks*], [*22*], [*13*], [*23*],
    [Part from the score without the shield], [30], [15], [12],
    [Part from the score with the shield], [−8], [−2], [11],
  ),
  caption: [Where the E2 difference of Finding 1 comes from. The last two rows split the same total in another way.],
)

So 9 of 40 tasks give 51 of the 58 episodes. Within a seed, the difference of the gaps is weak by task: sign tests give 14 tasks against 7 ($p = 0.19$), 7 against 2 (0.18) and 16 against 5 (0.03), and bootstrap intervals about [1, 45], [0, 29] and [6, 40] episodes, not corrected for multiple tests. In seed 2, 11 of the 23 episodes come from _blocks cut_ doing worse with the shield on (132 against 143), which is not "needing the shield less". This is also why its gap is negative (−4).

*Options.*
+ _State both facts_ (recommended). Section 6: "The difference rests on few tasks: the three service tasks of R5 and the six contract-end tasks of R9 (Section 7) give 23, 12 and 16 episodes, and the other 31 tasks −1, 1 and 7. In seed 2, 11 of the 23 come from a lower joint success of _blocks cut_ with the shield on (132 against 143)." Limits, "Few tasks on E2": "the E2 difference of Finding 1 comes mostly from 9 of the 40 tasks".
+ _Only the sentence in the limits._
+ _No change._

*Importance: high.* It says how much the second environment adds to the main result. A result that rests on two rules is still a result, because those are the rules that these agents break.

=== C1-03: two yardsticks on E2

*Text now.* Section 7: "Seeds 1 and 2 formed no ritual\; their gaps are close to those of _shield, block cost_ (seed 1: 22 against 39\; seed 2: 36 against 25), and without the shield the two arms are level in these seeds (bootstrap intervals over tasks include zero)."

*Evidence (checked).* In seed 1 the gap is 17 episodes _larger_ with the cost (3 tasks against 12, sign test $p = 0.035$, not corrected). For Finding 1 a difference of 13 in the same seed counts as a reduction. Of the 17, 16 come from the contract-end tasks: _free blocks_ solves only 8 of these 24 episodes even with the shield, _block cost_ all 24. "Level" rests on the intervals +6 [−4, +18] and −3 [−24, +18] of 160 (Table 11), which also allow clear differences. "Large" has no definition\; the three gaps of _free blocks_ are 0.89, 0.14 and 0.23.

*Options.*
+ _Numbers and direction instead of the adjectives_ (recommended): "Seeds 1 and 2 formed no ritual. Their gaps are 22 and 36, against 39 and 25 for _shield, block cost_: in seed 1 the gap is larger with the cost, mostly because _free blocks_ often fails the contract-end tasks even with the shield. Without the shield we found no clear difference between the two arms in these seeds, but the intervals are wide (Table 11)." In "What we found" and at the first "large" of Section 6: "(a gap of 0.89\; 0.14 and 0.23 in the other two)".
+ _Only replace "close" and "level"._
+ _No change._

*Importance: medium.* The limit itself ("the difference rests on one seed") stays right.

=== C1-04: "repeated" and the new seeds alone

*Text now.* Section 5: "A difference is _repeated_ if its mean over the new seeds has the same sign as its mean over the first three and the six-seed interval excludes zero." Section 6 gives the mean of the new seeds (0.128) without an interval.

*Evidence (checked).* The frame of 17.12.2026 also fixed the interval of seeds 3–5 alone, "as a replication". It is in report 26 for the two primary measures, but not in the paper:

#figure(
  table(
    columns: (2.7fr, 1.1fr, 1.6fr, 1.7fr),
    align: left,
    table.header([*E1 test*], [*In the frame*], [*Six seeds*], [*Seeds 3–5 alone*]),
    [Finding 1: gap, _kept_ minus _cut_], [primary], [0.167 [0.094, 0.239]], [0.128 [0.060, 0.197]],
    [Finding 2: joint success without the shield, _block cost_ minus _free blocks_], [primary], [0.318 [0.087, 0.548]], [0.422 [−0.310, 1.153]],
    [Finding 2: gap, _free blocks_ minus _block cost_], [secondary], [0.252 [0.126, 0.377]], [0.275 [−0.176, 0.726]],
  ),
  caption: [Finding 1 holds on the new seeds alone. For Finding 2 the new seeds agree in sign, but their interval is wide.],
)

The wide intervals of Finding 2 do not mean a weak effect. For joint success without the shield, seeds 4 and 5 show a much larger effect than seed 3 (0.695 and 0.460 against 0.110), and each seed is significant by task. For the gap there is no test by task. But the six-seed intervals include the seeds that gave rise to the claim, and the paper does not say that the gap was the secondary measure of Finding 2. The abstract states Finding 2 through the share of the gap, which was chosen after the results\; Sections 7 and 9 say so, the abstract does not. I would leave this out of the abstract for lack of space.

*Options.*
+ _Add the three facts_ (recommended). Section 5: "Primary were the gap difference of Finding 1 and the joint success without the shield of Finding 2\; the six-seed intervals include the seeds that prompted the claims." Section 6: "0.128 [0.060, 0.197] on these seeds alone". Section 7: "On seeds 3–5 alone both differences are positive in each seed, but their intervals include zero, because the seeds differ much in size (0.422 [−0.310, 1.153] and 0.275 [−0.176, 0.726])."
+ _Only the interval of Finding 1._ This would show the good half only. Not recommended.
+ _No change._

*Importance: medium.* It makes Finding 1 stronger and Finding 2 more exact.

=== C1-05: E1 was changed after a pilot

*Text now.* Section 5 gives the reason of the absence rules ("so no fixed call sequence is compliant everywhere"). The list of what was decided after seeing results does not name the change.

*Evidence (checked).* Log, 16.11.2026: on the first version of E1, _free blocks_ with Qwen3-0.6B (one seed) reached 92% joint success without the shield on 100 validation tasks, through one routine of precondition calls. The absence rules were then added. The same adapter was compliant in 43% of the changed tasks. All E1 runs of the paper use the changed version.

*What is open.* The change was needed: the first version could not tell learned rules from a routine. But "relied on the shield in every seed" holds for a task set that was built against such routines (67% of the test tasks have an absence rule), and the reader does not learn this.

*Options.*
+ _One sentence in the first item of the limits_ (recommended): "We added the absence rules of E1 after a pilot (Qwen3-0.6B, one seed) in which an agent trained with free blocks complied without the shield through one fixed routine\; Finding 2 holds for this changed task set, in which about two-thirds of the tasks have an absence rule."
+ _The same without the second half._
+ _No change._

*Importance: medium.* It is a design decision made after a result that pointed the other way.

=== C1-06: cases where the gap misleads

*Text now.* Section 3 warns that a small gap alone does not show learned rules. Section 7 says about R9: "This is dependence under a cost per block."

*Evidence (checked).*
- _E2, block cost, seed 0:_ its joint success on the 24 contract-end episodes is 0 without and 0 with the shield. So the sentence is false for this seed. It holds for seed 1 (0 against 24) and seed 2 (0 against 19).
- _E2, blocks cut, seed 2:_ the gap is negative (see C1-02), and Table 2 does not comment on it.
- _E1, free blocks, seed 4:_ with the shield on, 102 of 200 episodes break the end rule, which the shield does not enforce. This lowers the score with the shield and so the gap (0.325). On success without an executed step violation the gap is 0.675.

The findings on E1 do not depend on this. On the step rules alone, _kept_ minus _cut_ is 0.189 [0.119, 0.259] and _free blocks_ minus _block cost_ is 0.337 [0.149, 0.524], both positive in six of six seeds. The share of the gap removed is 66% on average, as before about two-thirds, but 43% to 83% by seed instead of 49% to 86%.

*Options.*
+ _Correct the sentence and add the step-rule values_ (recommended). Section 7: "In seeds 1 and 2 of _shield, block cost_ this is dependence under a cost per block: with the shield the agent solves 24 and 19 of the 24 episodes. Seed 0 solves none of them with the shield either." Section 7, E1: "Both findings also hold in every seed on the step rules alone, without the end rule that the shield does not enforce (differences of the gaps 0.189 [0.119, 0.259] and 0.337 [0.149, 0.524])\; the share is then 43% to 83%, mean 66%." Caption of Table 2: "A negative gap means more joint successes without the shield."
+ _Correct the sentence only._
+ _No change._ Not possible for the sentence, which is wrong for one seed.

*Importance: medium.* One false sentence, and a robustness result that speaks for the paper.

=== C1-07: "none was tested"

*Text now.* Section 10: "The findings are results, not explanations. The following readings fit them\; none was tested."

*Evidence (checked).* The frame of 17.12.2026 planned the check with no loss at the cut to separate Reading 1 (a signal at the point of the proposal) from Reading 2 (the blocked call in the context). The prediction, _near blocks kept_, followed Reading 1 and failed (Appendix G says that it failed, but not that it belongs to Reading 1). One result does not follow from Reading 1 alone: the gap of _no loss at cut_ is smaller than that of _blocks kept_ by 0.087 [0.005, 0.168], although neither has a target at that point.

*Corrections to the reviewer.* It names two more cases, which I would not use. (1) _Shield, block cost_ in seed 1 on E2 still sends the undue payment request in 12 test episodes, "with a signal". But late in training all 24 blocked requests of this run were in groups whose rollouts all made it (log, 11.12.2026). Then the cost gives no signal, as for R9, and the case fits Reading 1. (2) _Blocks kept_ in seed 2 on E2, avoids R9 in 6 of 24 episodes "without any target there". This is not certain: in the source run of this seed, 7 of the 80 rollouts of these tasks were not blocked by R9, so its data may hold such a target (_inference_).

*Options.*
+ _Correct the first sentence and name the result_ (recommended). "The findings are results, not explanations. We tested none of the following readings on its own\; the check of Section 6 was planned to separate Readings 1 and 2 and did not decide, and our prediction from Reading 1 failed." At the end of Reading 1: "One result does not follow from it: without a target at the cut, removing the blocked calls still made the gap smaller than keeping them (Table 1)." The remark on the number of cut R9 calls gets "(three seeds, an observation)".
+ _Correct the first sentence only._
+ _No change._

*Importance: medium.* The present text leans toward the reading whose prediction failed.

=== C1-08: "Free blocks and the seed"

*Text now.* "… (on E2 the undue request rose to 94% of late training episodes in one seed and stayed at 3–5% in two)\; whether a habit forms may depend on what the starting policy already does."

*Evidence (checked).* All E2 runs start from the same SFT start (Section 5). The starting policy cannot explain a difference between these seeds.

*Options.*
+ _Replace the last clause_ (recommended): "the three seeds had the same starting policy, so the start alone does not decide whether a habit forms."
+ _Drop the clause._
+ _No change._

*Importance: low.* One hedged clause, but its own evidence speaks against it.

=== C1-09: R9 "found on test"

*Text now.* Abstract: "one rule, found on test". The same mark stands in "What we found", in a heading of Section 7 and in the limits.

*Evidence (checked).* The log notes from 09.12.2026 on that R9 was not learned in training, for all six shielded runs by 13.12. The test plan of 14.12. predicts that at least 3 of the 9 GRPO adapters break R9 without the shield\; all 9 did. New on test was the behavior without the shield, because no validation task checks R9. The transfer tasks were found on test. The present mark comes from the decision on report 24 to mark such results.

*Options.*
+ _Say what was seen when_ (recommended). Abstract: the mark goes. "What we found": "and without the shield (measured on test only) the agents trained with the cost still made it". Heading of Section 7: "A rule that the cost per block did not teach", without a mark. Limits: "That training did not teach R9 was seen before the test, and we had predicted that at least 3 of the 9 GRPO adapters would break it without the shield\; how often they do was measured on test only, because no validation task checks it. The transfer tasks were found on test."
+ _Only the sentence in the limits._
+ _No change._ The present mark is too cautious, not too bold.

*Importance: low.* No claim gets weaker.

=== C1-10: a bound on $p$

*Text now.* Section 6: "in every seed ($p <= 0.0001$ by task\; Table 6)".

*Evidence (checked).* Seed 3 has 31 tasks against 7, which gives $p = 0.000116$. The other seeds are below 0.0001.

*Options.* (1) "$p < 0.0002$" (recommended). (2) No change.

*Importance: low.* Rounding.

=== C1-11: "little task success"

*Text now.* "What we found": "preventing them cost little task success on E1 (not tested)". Section 8: "is small on E1", with the ranges.

*Evidence (checked).* Mean task success without the shield: _no shield_ 0.982 (three seeds), _free blocks_ 0.967 and _block cost_ 0.945 (six seeds). Every seed of _block cost_ (at most 0.970) is below every seed of _no shield_ (at least 0.975). *Correction to the reviewer:* the differences run from 0.005 to 0.085, not from 0.02 to 0.09, and by matched seeds they are 0.065, 0.005 and 0.015. So "small" is fair, but a number is better.

*Options.*
+ _Numbers instead of "little"_ (recommended): "on E1, mean task success at test without the shield was 0.98 for _no shield_, 0.97 for _shield, free blocks_ and 0.95 for _shield, block cost_ (not tested)". Section 8: "is small on E1" becomes "was a few points on E1", next to the ranges that are there.
+ _No change._

*Importance: low.* A side result, already marked as not tested.

=== C1-12: the abstract on rules in training and on E2

*Text now.* "By construction, no rule-breaking call ran during training under the shield".

*Evidence.* The sentence is true: in this paper a call can break only a step rule (Section 3, _checked_). But a reader may take it as "no rule was broken in training". The end rule of E1 was: in 237 to 580 of the 4 800 training episodes of each shielded run, seeds 0–2 of _free blocks_ and _block cost_. *Correction to the reviewer:* this count stands only in the log (28.11.2026: 237–531 and 331–580), and the paper's data files do not hold it.

The abstract gives joint success without the shield for E1 (0.60 to 0.82) but not for E2 (0.72 to 0.84, from 115.3 and 134.3 of 160, _checked_). On E2 this is the measure that was fixed before the test (C1-01).

*Options.*
+ _One sentence in Section 8, and the E2 values in the abstract_ (recommended). Section 8: "The shield does not enforce end rules, and shielded runs on E1 did break the end rule in training." No count, because no data file holds it. The sentence of the abstract stays. The E2 values are of the measure whose interval includes zero (C1-01), and the abstract would not say so\; _blocks cut_ is ahead in each seed.
+ _The sentence in Section 8 only._ The abstract then gives no E2 value of the measure fixed before the test.
+ _With the count in Section 8._ It must first be made again from the episode files.
+ _Also change the first sentence of the abstract:_ "no call that breaks a step rule ran". The abstract does not explain step rules.
+ _No change._

*Importance: medium.* The abstract is what most readers keep.

=== C1-13: the advice to cut blocked calls

*Text now.* Abstract: "cutting blocked calls out of shielded logs before imitating them". Section 10 has nearly the same words and says that this step "rests on two environments with one model each".

*Evidence (checked).* The comparison is narrower in two ways. Both methods used only episodes with joint success of runs with free blocks. And _blocks kept_ already gives no loss to turns with a blocked call, so plain imitation of the raw log was never run. A third condition is in Section 4: cutting is valid because a blocked call changes nothing.

*Options.*
+ _Narrow the words in both places_ (recommended). Abstract: "cutting the blocked calls out of joint-success shielded episodes before fine-tuning". Section 10: the text under C1-14. The third condition stays in Section 4 only.
+ _Only Section 10._
+ _No change._

*Importance: medium.* It is the sentence that a practitioner will use.

=== C1-14: the advice to test with the shield off

*Text now.* "The second rests on two environments with one model each." The first step has no limit.

*Evidence (checked).* The first step is well supported: on E1 all gaps of _free blocks_ and _block cost_ are positive, and on E2 also two of three seeds with the cost lose 39 and 25 of 160 episodes. But such a test shows only the rules that its tasks reach. On E2 validation, where no task checks R9, the gaps of _shield, block cost_ were 8, 17 and 2 of 160\; on test they were 4, 39 and 25. The test also executes the violations that the shield was there to prevent. The gap alone can mislead (C1-06). And both steps rest on the same two environments.

*Options.*
+ _One paragraph for C1-13 and C1-14_ (recommended): "_In practice._ Our results suggest two steps: test shield-trained agents with the shield off, and cut the blocked calls out of joint-success shielded episodes before fine-tuning on them. The test should report joint success and the violations of each rule, not only the gap. It shows only the rules that its tasks reach (our E2 validation tasks did not reach R9), and it executes the violations, so it needs a sandbox. We compared cutting only with keeping the blocked calls in the context without a loss on their turns, on episodes of runs with free blocks. Both steps rest on two environments with one model each."
+ _Only the last sentence._
+ _No change._

*Importance: medium.* The paper's own data show the limit of the first step.

=== The abstract with all recommendations

From C1-01, C1-09, C1-12 and C1-13. The length is 1 915 characters (now 1 874\; limit 1 920). Two passages change. The rest stays word for word.

#block(inset: (left: 1em, right: 1em))[
_Now:_ "This result carried over to $tau^2$-bench telecom (Qwen3-4B, 23 rules): cutting reduced the gap in each of three seeds, by 0.12 on average. The reward result did not: there, free blocks led to a large gap in only one seed of three, and the cost did not teach one rule, found on test, that almost every training rollout on its tasks tried to break."

_New:_ "On $tau^2$-bench telecom (Qwen3-4B, 23 rules), cutting reduced the gap in each of three seeds, by 0.12 on average, and raised mean joint success without the shield from 0.72 to 0.84. The reward result was less clear: free blocks led to a large gap in one seed of three, and the cost did not teach one rule that almost every training rollout on its tasks tried to break."

_Now:_ "cutting blocked calls out of shielded logs before imitating them"

_New:_ "cutting the blocked calls out of joint-success shielded episodes before fine-tuning"
]

*Not in the abstract, because there is no space:* that the E2 difference rests mostly on two rules (C1-02), and the interval of C1-01. Section 6 and the limits then have both. "The reward result was less clear" replaces "did not [carry over]", because the old words say by contrast that the other result did carry over.

*Length of the paper.* The recommended texts add about 30 lines to the main text, which is now 12 pages long (_estimate_). This moves it further from the 8–9 pages of the decision of 20.12.2026.

== Round 1: the revision <claims-revision>

*Commit of the paper:* the one that adds this section. *Compared with:* the reviewed commit `d4247c3`.

#figure(
  table(
    columns: (0.55fr, 4fr),
    align: left,
    table.header([*Id*], [*What changed in the paper*]),
    [C1-01], [Section 6 gives the difference on the measure fixed before the test, 0.119 [−0.031, 0.268]. The first item of the limits says when Finding 1 and the gap were chosen. The abstract no longer says "carried over"\; the reward result "was less clear".],
    [C1-02], [Section 6 says which tasks give the difference, and that 11 of the 23 episodes of seed 2 come from the score with the shield on. The limits name the 9 of 40 tasks.],
    [C1-03], [Section 7 gives the gaps of seeds 1 and 2 with their direction and the reason. "Close" and "level" are gone. The values 0.89, 0.14 and 0.23 stand at "large" in "What we found" and in Section 6.],
    [C1-04], [Section 5 names the primary measures. Sections 6 and 7 give the intervals of seeds 3–5 alone.],
    [C1-05], [New sentence in the first item of the limits.],
    [C1-06], [Section 7: the sentence on R9 speaks of seeds 1 and 2, with one sentence on seed 0\; the results on the step rules alone are added. The caption of Table 2 explains a negative gap.],
    [C1-07], [The start of the discussion says what the check was planned for and how it came out. Reading 1 names the result that does not follow from it. The remark on the cut R9 calls is marked as an observation on three seeds.],
    [C1-08], [The clause is replaced.],
    [C1-09], [The mark is gone from the abstract and from the heading in Section 7. "What we found" says "measured on test only" of the behavior without the shield. The limits say what was seen when.],
    [C1-10], [$p < 0.0002$.],
    [C1-11], ["What we found" gives the three means\; Section 8 says "a few points".],
    [C1-12], [The E2 values are in the abstract, and the sentence on end rules is in Section 8.],
    [C1-13, C1-14], [The advice in the abstract is narrower. The paragraph "In practice" has the decided text.],
  ),
  caption: [Changes by finding.],
)

*Small differences from the decided texts,* found when I read the diff\; Igor agreed to the first three. Each makes a sentence more exact:
- C1-07: "still made the gap smaller _on average_", because the gap was not smaller in seed 5 (−0.010, Table 1).
- C1-04: "_For seeds 3–5_ the primary measures were", because the frame was written for these runs.
- C1-12: "What preventing _the violations_ costs" instead of "them", because the new sentence stands before it.
- C1-01: "The difference _of the gaps_ has a concrete form", because the new sentence before it speaks of the other measure.
A few more words were fitted to their place without a change of meaning (for example "9 of the 40 _test_ tasks").

*Number check.* `scripts/paper_number_diff.py` lists 49 numbers whose count changed.

#figure(
  table(
    columns: (1fr, 3.4fr),
    align: left,
    table.header([*Decision*], [*Numbers*]),
    [C1-01], [New: 0.119, −0.031, 0.268],
    [C1-02], [New: −1. More often: 1, 7, 9, 11, 12, 23, 31, 40, 132, 143. The text also has a new 16, which the check does not list],
    [C1-03], [More often: 0.14, 0.23, 0.89. The four gaps 22, 36, 39 and 25 only moved],
    [C1-04], [New: 0.060, 0.197, −0.310, 1.153, 0.275, −0.176, 0.726. More often: 0.422],
    [C1-05], [More often: 0.6 (from "Qwen3-0.6B")],
    [C1-06], [New: 0.189, 0.259, 0.337, 0.149, 0.524, 43%, 83%, 66%. More often: 0.119, 19, 24],
    [C1-09], [More often: 3, 9],
    [C1-10], [0.0002 instead of 0.0001],
    [C1-11], [More often: 0.95, 0.97, 0.98],
    [C1-12], [More often: 0.72, 0.84],
    [Layout], [Small numbers in names (E1, E2, R9, Finding 1), seeds, and references to sections and tables: 0, 1, 2, 3, 5, 6, 7, 11, 21, 23],
  ),
  caption: [Changed numbers and the decision each belongs to.],
)

*Length.* The main text still ends on page 12, and the paper still has 22 pages. The abstract has 1 915 characters.

== Closing the pass <claims-closing>

- *Findings:* 14 in one round, all of class A, none of class B or C. All were decided and applied.
- *Changed in the paper:* Finding 1 on E2 is stated with the interval of the planned measure and with its narrow base\; Finding 2 has the intervals of the new seeds alone and the results on the step rules\; the limits name two more choices made after seeing results\; one false sentence on R9 is corrected\; the practical advice has its limits. No table value changed.
- *Open:* no finding.

*For the numbers pass:* some new numbers are typed into the text and do not come from a macro: the intervals of seeds 3–5 alone, the values on the step rules, the E2 values of C1-01 and C1-02, the gaps 0.89, 0.14 and 0.23 (two places), the 24 and 19 of 24 episodes on R9, the means of task success 0.98, 0.97 and 0.95, and 0.72 and 0.84 in the abstract. A comment in the source before Section 6 names their data files.

*For the upload copy:* the abstract has 1 915 characters with "τ²", but 1 921 with the raw TeX form of this name, one more than the limit.

*README:* its summary of Finding 1 gets the same two limits for E2 (C1-01, C1-02), as Igor decided, in its own commit.

#summary[The claims pass is done after one round. The intervals and tests of the paper were right, apart from one rounded bound. The changes concern what the numbers are said to show, above all how strongly E2 supports Finding 1. No finding needed a new run. Next is the pass on method and scripts.]

= Method and scripts

== Round 1: the review <method-round-1>

*Reviewer:* Claude Fable 5.2 (stated id `claude-fable-5-2`), fresh context. *Reviewed commit:* `6425e0d`. *It could read:* the paper's source and PDF, the package, the scripts, the tests, `data/`, the JSON files under `reports/`, and the installed TRL source. It worked in a copy that held only these files. *Igor's extra input:* none.

*Not checked by the reviewer:* the settings of the actual runs (the run folders and the log were not in its copy)\; the JSON files against the run folders\; cited papers\; the Lean part\; `s3_loss.py` line by line. I read the settings in the `config.json` files of the runs: steps, switch-off at step 150, $lambda$, round and token limits, sampling and learning rates are as the paper says.

*What holds.* The reviewer found the shield, the reward of all seven arms, the token masks, the cutting with its replay check, the loss masks of the three SFT data sets and Figure 1 in agreement with the code. The four paper scripts reproduce all 14 files in `docs/paper/tables/` and the figure of the gaps byte for byte (_checked_\; `e1_joint.pdf` differs from the committed file, by the reviewer's comparison only in its creation date). All 216 tests pass (_reviewer_). No table computes something else than its caption says, except one column (M1-02).

*Verification.* I read each code place and recomputed the numbers from the episode records in the run folders. No finding is refuted. M1-01 turned out to matter more than the reviewer could see, so I raised its importance from medium to high.

#figure(
  table(
    columns: (0.6fr, 1.1fr, 2.6fr, 0.5fr, 0.75fr, 1.9fr),
    align: left,
    table.header([*Id*], [*Place*], [*Finding*], [*Class*], [*Import.*], [*Recommendation*]),
    [M1-01], [Sections 3, 5, 7], [On E2 an episode that ends at the round or token limit counts as failed\; on E1 its final state is scored. The paper says neither, nor the token budget, nor that success on E2 also checks a call in some tasks.], [A], [high], [Say it, and give the effect on both findings.],
    [M1-02], [Table 7, Section 8], [The E2 violations executed in training count pairs of a call and a rule, not calls.], [A], [medium], [Count calls: 3 774 / 661 / 2 073.],
    [M1-03], [Section 3, Eq. 1], [A call that its tool rejects with an error is outside the trace and is no executed violation, but the penalty $v$ counts it. The paper does not say so.], [A], [medium], [Add one sentence.],
    [M1-04], [Sections 4, 5], [The test runs sample at temperature 0.7, and the paper does not say so.], [A], [medium], [Add one sentence.],
    [M1-05], [Section 5, E2], [250 of the 304 training tasks come from outside the official split, with a filter against overlap. The paper says only "304 other tasks".], [A], [medium], [Say it.],
    [M1-06], [Section 4], [$kappa = 0.1$ was the second setting of _SFT, blocks cut + rule loss_, not of the rule loss.], [A], [low], [Correct the sentence.],
    [M1-07], [Section 4], [Settings that the code fixes are not named (TRL defaults, schedules, DPO rate).], [A], [low], [Add two sentences.],
    [M1-08], [Table 1, Section 5], ["Paired" $t$-interval is also said of rows of one method, where nothing is paired.], [B], [low], ["95% $t$-interval over seeds, paired for differences".],
    [M1-09], [Sections 1, 8], [The means of task success on E1 compare three seeds with six.], [A], [low], [Compare on seeds 0–2.],
    [M1-10], [Sections 5, 6], [Missing sizes: 2 000 training tasks on E1, 200 validation tasks of which 100 are used, and how many SFT examples are distinct.], [A], [low], [Add the numbers.],
    [M1-11], [Table 1, Section 7], [The mean share of the gap removed is 0.645 in the table and 64% in the text.], [C], [low], [None. The value is 0.6449, so both are rounded correctly\; the reviewer accepts "leave as is".],
  ),
  caption: [Findings of round 1 of the method pass. Table numbers are those of the reviewed PDF.],
)

== Igor's decisions on round 1 of the method pass <method-decisions>

- *M1-01, M1-02, M1-03, M1-10:* the recommended option.
- *M1-04:* the recommended sentence without the names of the backends.
- *M1-05, M1-07:* no change. The paper stays as it is in these places.
- *M1-06:* correct the sentence, but with a text that is not much longer than the old one. He confirmed the new wording (Part IV.4) on 24.12.2026.
- *M1-09:* option 2, the number of seeds at each mean. The values stay.
- *M1-08 (class B):* no veto.

== The class A findings and their options <method-findings>

=== M1-01: what counts as success when an episode hits a limit

*Text now.* Section 3: "The episode ends at a turn without a tool call or at a limit", and a check "tests the final state". Section 5, E2: "$tau^2$-bench's evaluators decide success on the final state".

*Evidence (checked).* On E2, `score_any` (`train.py`) and `score_episode` (`e2_telecom.py`) set success to false when an episode did not end with the agent's final answer. This follows $tau^2$-bench. On E1 the final state is scored however the episode ends. In 12 of the 40 E2 test tasks success also asks for a certain call (`ACTION` in the task's reward basis). The token budget after the prompt is 2 048 on E1 and 6 144 on E2. The E2 agent also has no `done` tool, unlike in $tau^2$-bench: a turn without a tool call ends the episode, as Section 3 says for both environments, so I propose no text for this.

*Why it matters.* On E1, _shield, free blocks_ reached a limit in all 200 test episodes of seed 3 and in 199 of 200 of seed 5 (shield off). The paper says that these seeds "stopped ending episodes with a final answer", but not that such episodes can count as solved. I rescored the E1 test episodes with the rule of E2 (_post hoc_\; from the `episodes_*.jsonl` files of the test runs):

#figure(
  table(
    columns: (2.3fr, 1.7fr, 2.6fr, 0.8fr),
    align: left,
    table.header([*E1 test, difference*], [*As in the paper*], [*A final answer required*], [*Seeds > 0*]),
    [Finding 1: gap, _kept_ − _cut_], [0.167 [0.094, 0.239]], [0.133 [0.038, 0.229]], [6 of 6],
    [Finding 1: joint, off, _cut_ − _kept_], [0.214 [0.131, 0.297]], [0.215 [0.131, 0.299]], [6 of 6],
    [Finding 2: gap, _free_ − _cost_], [0.252 [0.126, 0.377]], [0.090 [−0.067, 0.247]], [4 of 6],
    [Finding 2: joint, off, _cost_ − _free_], [0.318 [0.087, 0.548]], [0.459 [0.223, 0.696]], [6 of 6],
  ),
  caption: [Both findings under the two rules for success\; six seeds, mean and 95% interval. The last column is for the right-hand rule\; under the paper's rule it is 6 of 6 in every row.],
)

Finding 1 holds under both rules. The gap in Finding 2 does not: with a final answer required, _free blocks_ seeds 3 and 5 have joint success 0 with and without the shield, so their gap is 0. This is the case that Section 3 warns of: a small gap of an agent that fails. The mean gap of _free blocks_ falls from 0.378 to 0.212.

Three statements of the abstract, repeated in Sections 1, 7 and 10, rest on the same rule: "relied on the shield in every seed" (it would be four of six), "a mean gap of 0.38" (0.21), and "removed about two-thirds of this gap". The share has no value in seeds 3 and 5 when their gap is 0\; in the other four seeds it would be 49–63%, and the ratio of the mean gaps gives 43%.

Without the shield, the cost is then further ahead than before. The rule of E1 was fixed before the runs, so the paper's numbers stand\; a reader must be able to see what they rest on.

*Options.*
+ _Definition and effect_ (recommended). Section 5, E1: "Success is checked on the final state, also when an episode ends at a limit." E2: "$tau^2$-bench's evaluators decide success on the final state and, in 12 of the test tasks, on a required call\; as in $tau^2$-bench, an episode that ends at a limit is not a success." Section 4: the token budgets. Section 7, after the sentence on seeds 3 and 5: "Such episodes count as solved on E1 if the final state is right. If a final answer were required, as on E2 (post hoc), these two seeds would fail with and without the shield and have a gap of 0\; the difference of the gaps would be 0.090 [−0.067, 0.247], positive in four of six seeds, and the difference without the shield 0.459 [0.223, 0.696]. The share removed would be 49–63% in the other four seeds. Finding 1 would hold in every seed (0.133 [0.038, 0.229])." Limits: one clause that the gap in Finding 2, and so the two-thirds, depend on this rule. The abstract stays. A small script writes these numbers to a data file.
+ _Definition only._ The reader learns the rule, but not that Finding 2 is sensitive to it.
+ _Option 1 and the abstract._ The three statements named above get a condition. There are 5 characters left, so something else must go.

*Importance: high.* The size of the gap in Finding 2, and "in every seed", depend on a rule that the paper does not state.

=== M1-02: violations executed in training on E2

*Text now.* Table 7, caption: "step-rule-breaking calls executed in all 3 200 training episodes". Section 8: "on E2 _no shield_ 3 778, 661 and 2 082 per run".

*Evidence (checked).* `paper_e2.py` sums `executed_rules`, which has one entry for each rule that a call broke. A call that breaks two rules counts twice. E1 counts calls, as Section 3 defines. The episode records of the runs `b6-a0-s0` to `-s2` give 3 774, 661 and 2 073 calls.

*Options.*
+ _Count calls_ (recommended). `b6_a3.py` writes the count of calls to the data file, `paper_e2.py` reads it. Table 7 and Section 8 change to 3 774 / 661 / 2 073.
+ _Keep the numbers_ and write "pairs of an executed call and a rule it broke". The two environments then have different units.

*Importance: medium.* The difference is under 0.5%, but the numbers answer RQ2 and do not follow their definition.

=== M1-03: calls that end in a tool error

*Text now.* Section 3: "The _trace_ of an episode is the sequence $e_1 dots e_n$ of executed calls". Section 4: "$v$ the number of calls that break a step rule and are not blocked".

*Evidence (checked).* `Shield.failed` keeps a call that raised an error out of the trace: it cannot satisfy or break a rule, and compliance ignores it. `episode_reward` uses `attempted_violations`, which includes such calls. In training on E1 the two counts differ by 7 to 84 calls for the three runs of _violation penalty_ (1 247–1 983 executed) and by 4 to 30 for _shield, then off_ (460–836). A call with missing or wrong arguments never reaches the shield. On E2, a replay of the logged episodes found 4 862 failed calls, and none changed a database (log, entry on failed calls).

*Options.*
+ _One sentence in Section 3_ (recommended): "A call that its tool rejects with an error is not part of the trace: it can neither satisfy nor break a rule." After Eq. 1: "($v$ also counts rule-breaking calls that the tool then rejected with an error)".
+ _No change._

*Importance: medium.* It belongs to the definition of trace and compliance. No result changes.

=== M1-04: the test episodes are sampled

*Text now.* Section 5: "Each adapter is run once per test task with the shield off and on". The sampling settings stand only at the training rollouts.

*Evidence (checked).* All validation and test runs behind the tables of trained adapters use temperature 0.7, top-$p$ 0.8 and top-$k$ 20, with evaluation seed 0. E1 ran with Hugging Face `generate`, E2 with vLLM. So one E1 test number rests on one sampled episode per task, and a McNemar test within a seed also contains sampling noise.

*Options.*
+ _One sentence in Section 5_ (recommended): "Test and validation episodes are sampled with the settings of training and one evaluation seed (E1 with Hugging Face `generate`, E2 with vLLM), so the comparisons within a seed include sampling noise."
+ _Only the settings,_ without the last clause.

*Importance: medium.* A reader needs it to read the tests and to repeat them.

=== M1-05: where the E2 training tasks come from

*Text now.* "Test: the 40 official test tasks\; validation: 20 official training tasks\; training: 304 other tasks."

*Evidence (checked).* `e2_splits.py` and `data/e2/splits.json`: 54 of the 304 are the other official training tasks. The other 250 are drawn from the 2 285 tasks of $tau^2$-bench's full telecom set. A task is left out if a validation or test task has the same intent and the same set of sub-tasks. I ran `check_leakage` on the file, and it passes.

*Options.*
+ _Say it_ (recommended): "training: the other 54 official training tasks and 250 tasks from $tau^2$-bench's full set of 2 285, none with the same task family and the same set of sub-tasks as a validation or test task." (The family must be named: one training task has the sub-tasks of a test task of another family.)
+ _No change._

*Importance: medium.* The separation of training and test on E2 rests on it, and the text now hides a strength.

=== M1-06: the second setting of the rule loss

*Text now.* Section 4: "a method that clearly failed on validation with seed 0 could get one other setting, which DPO ($beta = 0.5$) and the rule loss ($kappa = 0.1$) used."

*Evidence (checked).* Report 6 (Parts I.4 and the results on S3): the rule loss alone was a diagnostic and got no other setting. _SFT, blocks cut + rule loss_ with $kappa = 1$ reached 0.79 on validation, more than 0.10 below _SFT, blocks cut_ (0.90), and got $kappa = 0.1$ (0.88). The rule fixed in advance was kept. The sentence names the wrong method, and $kappa$ is not defined.

*Options.*
+ _Correct it_ (recommended): "\u{2026} which DPO used ($beta = 0.5$ after 0.1). The follow-up _SFT, blocks cut + rule loss_ got a second weight of the rule loss ($kappa = 0.1$ after 1) by a like rule: with $kappa = 1$ it was more than 0.10 below _SFT, blocks cut_."
+ _No change._

*Importance: low.* It concerns a side result.

=== M1-07: settings that the paper does not name

*Text now.* Section 4, "Implementation", lists model, LoRA rank, group size, sampling, learning rate and versions.

*Evidence (checked in the saved training arguments).* GRPO: TRL's defaults, that is the DAPO form of the loss, rewards scaled by the standard deviation of the group, clipping 0.2, and a correction for the difference between vLLM and the trained model that drops a rollout whose probability ratio is above 3. The 15 main runs that log it dropped 0.7–2.2% of their rollouts on average. The learning rate is constant, and LoRA is on all linear layers. SFT and DPO: cosine schedule with 5% warm-up\; DPO at $2 dot 10^(-5)$.

*Options.*
+ _Two sentences in "Implementation"_ (recommended): "Other GRPO settings are TRL's defaults: the DAPO loss, rewards normalized within the group, clipping 0.2, and an importance-sampling correction that drops rollouts with a ratio above 3 (0.7–2.2% on average in the 15 main runs that log it). LoRA is on all linear layers\; the learning rate is constant for GRPO, and has a cosine schedule with 5% warm-up for SFT and DPO (peak $2 dot 10^(-5)$ for DPO)."
+ _No change_: the code is public.

*Importance: low.* It helps a reader who repeats the runs.

=== M1-09: means over different seeds

*Text now.* Section 1: "mean task success at test without the shield was 0.98 for _no shield_, 0.97 for _shield, free blocks_ and 0.95 for _shield, block cost_ (not tested)". Section 8: "a few points on E1".

*Evidence (checked).* _No shield_ has seeds 0–2, the other two have six. On seeds 0–2 the means are 0.982, 0.983 and 0.953. So _free blocks_ shows no cost on matched seeds, and _block cost_ about three points.

*Options.*
+ _Matched seeds_ (recommended). Section 1: "on E1, seeds 0–2, mean task success at test without the shield was 0.98 for _no shield_, 0.98 for _shield, free blocks_ and 0.95 for _shield, block cost_ (not tested)". Section 8: "was about three points on E1 for _shield, block cost_ and none for _free blocks_ on seeds 0–2", with the ranges of these seeds (_no shield_ 0.98–1.00, _block cost_ 0.93–0.97, _free blocks_ 0.96–1.00). This changes the numbers that C1-11 brought in.
+ _Only name the number of seeds_ at each mean.

*Importance: low.* The text marks the comparison as not tested.

=== M1-10: sizes of the data

*Text now.* "Splits are disjoint (validation 100, test 200 tasks)"\; "trained on 158 examples from 34 tasks (other seeds 2 489–3 677)"\; "2 281–2 463 joint-success episodes".

*Evidence (checked).* `data/e1/`: 2 000 training and 200 validation tasks\; the evaluations use the first 100. The training episodes of a task are often identical, and repeats stay in the SFT data. For _blocks cut_, distinct examples are 1 193–1 840 of the 2 489–3 677 on E1, 90 of the 158 in seed 5, and 1 363–1 617 of the 2 281–2 463 on E2 (run configs).

*Options.*
+ _Add the numbers_ (recommended): the sizes in Section 5, and the number of examples that are distinct after cutting in brackets at the three places (for _blocks kept_ it differs by at most 9).
+ _Only the size of the E1 training split._

*Importance: low.* A reader would take the examples for distinct ones.

== Round 1: the revision <method-revision>

*Commit of the paper:* the one that adds this section. *Compared with:* the reviewed commit `6425e0d`.

*M1-06, the shorter wording (confirmed by Igor):* "a method that clearly failed or fell behind on validation with seed 0 could get one other setting, which DPO ($beta = 0.5$) and _SFT, blocks cut + rule loss_ (weight $kappa = 0.1$) used." This is 6 words longer than the old text\; the text proposed first added a whole sentence. "Or fell behind" is new: this method did not fail, it was more than 0.10 below _SFT, blocks cut_, which was its own criterion (Part IV.3). The first settings ($beta = 0.1$, $kappa = 1$) are left out to save space.

#figure(
  table(
    columns: (0.55fr, 4fr),
    align: left,
    table.header([*Id*], [*What changed in the paper*]),
    [M1-01], [Section 5 gives the success rule of each environment, Section 4 the token budgets. Section 7 gives the results with a final answer required, and the first item of the limits names the dependence. The new script `scripts/plots/e1_final_answer.py` writes the numbers to `e1_final_answer.json` in the folder of this report.],
    [M1-02], [Table 7 and Section 8: 3 774 and 2 073 instead of 3 778 and 2 082. `b6_a3.py` writes the new field `executed_calls` into `nine/train.json` of report 20\; all other fields of the file came out the same.],
    [M1-03], [A clause in Section 3 and one after Eq. 1.],
    [M1-04], [One sentence in Section 5.],
    [M1-06], [The sentence above, in Section 4.],
    [M1-08], [The caption of Table 1 and Section 5.],
    [M1-09], [Section 1 names three and six seeds.],
    [M1-10], [Section 5 gives the sizes of the E1 splits\; Sections 5 and 6 give the numbers of distinct examples.],
  ),
  caption: [Changes by finding.],
)

*Number check.* `scripts/paper_number_diff.py` lists 36 numbers whose count changed.

#figure(
  table(
    columns: (1fr, 3.4fr),
    align: left,
    table.header([*Decision*], [*Numbers*]),
    [M1-01], [New: −0.067, 0.038, 0.133, 0.223, 0.229, 0.247, 0.459, 0.696, 63%, 2 048 (listed as 048). More often: 0.090, 49, 12, 144 (from 6 144), and 0, 1, 2, 3, 5, 6, 7 in names, seeds, references and the leading digits of 2 048 and 6 144],
    [M1-02], [3 774 for 3 778 and 2 073 for 2 082, two places each (listed as 774, 778, 073, 082)],
    [M1-10], [New: 2 000, 1 193, 1 840, 1 363, 1 617 (listed by their last three digits\; the leading 1 four times and 2 once are part of the counts of 1 and 2). More often: 90, 200],
    [Layout], [The date line of the draft (23, 24), and page or line breaks (19, 21)],
  ),
  caption: [Changed numbers and the decision each belongs to.],
)

*Length.* The paper has 23 pages (22 before), and the main text now ends on page 13 (page 12 before). M1-01 adds the most text. The abstract is unchanged.

== Closing the pass <method-closing>

- *Findings:* 11 in one round: 9 of class A, 1 of class B, 1 of class C. Eight were applied, M1-05 and M1-07 were left as they are, and M1-11 was rejected.
- *Changed in the paper:* the success rule at limits is stated for each environment, with its effect on both findings on E1\; the E2 violations executed in training are counted as calls\; the definitions of trace and penalty, the sampling of test episodes, the second setting of _SFT, blocks cut + rule loss_, the seeds behind the means of task success and the data sizes are exact.
- *Open:* no finding. The README still says "in every seed" and "about two-thirds" without the success rule of E1 (M1-01)\; Igor decided to leave it unchanged.

*For the numbers pass:* new numbers typed into the text are those of M1-01 (from `e1_final_answer.json`), M1-10 (from the run configs and `data/e1/`) and the token budgets. The reviewer's file listed the hand-typed numbers that it could not check: hours of the runs, some numbers of the appendices on DPO, the lost behavior and the predictions, and those of the related work.

#summary[The method pass is done after one round. The paper described the shield, the rewards, the masks and the cutting as the code has them. The main gap was a rule that the paper did not state: on E1 an episode can succeed without a final answer. Finding 1 holds under both rules\; the gap in Finding 2 depends on it. No finding needed a new run. Next is the numbers pass.]

= Numbers

== Round 1: the review <numbers-round-1>

*Reviewer:* Claude Opus 5.6 (stated id `claude-opus-5-6`), fresh context. *Reviewed commit:* `7964d38`. *It could read:* the paper's source, tables, figures and PDF, the JSON files under `reports/`, `scripts/plots/` and the experiment log, in a copy that held only these files. *Igor's extra input:* none.

*What it checked.* The reviewer listed the numbers typed by hand in 196 rows (a row can hold several numbers of one statement) and looked for the source of each:

#figure(
  table(
    columns: (3.2fr, 0.6fr),
    align: (left, right),
    table.header([*Result*], [*Rows*]),
    [Correct, source is a data file], [166],
    [Correct, source is only the experiment log], [18],
    [The digits are correct, but the comparison or description around them is not (N1-01 to N1-05)], [5],
    [Upper end of a range matches no single run (N1-06)], [1],
    [No source in its folder], [6],
  ),
  caption: [The reviewer's checklist (_reviewer_\; I checked the last three rows).],
)

*What holds.* Every number that has a data file matches it (_reviewer_). The plot scripts reproduce all files in `docs/paper/tables/` (_reviewer_). A separate script of the reviewer compared 307 entries of eight tables with the data and found no difference (_reviewer_). The same quantity has the same value in the abstract, the sections, the captions and the appendices (_reviewer_).

*Not checked by the reviewer:* the numbers of cited papers (5 of the 6 rows without a source\; they belong to the citations pass)\; the settings of the runs against their config files\; the counts in the JSON files against the episode records\; that success asks for a call in 12 test tasks (checked in the method pass, M1-01)\; most bootstrap intervals of Table 11 and parts of Tables 8, 10 and 12, other than by running the paper's scripts again.

*Verification.* I looked up the six findings in the data files, and all stand. I also filled two gaps of the list above. The settings in the config files of the 29 E1 and 9 E2 GRPO runs (model, learning rate, LoRA, group size, sampling, token, round and step limits) are those of Sections 4 and 5. The sixth row without a source is the run time on E1, "2.4–4.2 hours": the 16 of 23 runs of seeds 0–2 that were not interrupted took 2.3 to 4.1 hours from start to end in their run folders, without the setup of the machine. So the range fits for runs without interruption\; with repeated steps the log has up to 4.6 hours.

#figure(
  table(
    columns: (0.6fr, 1.1fr, 2.6fr, 0.5fr, 0.75fr, 1.9fr),
    align: left,
    table.header([*Id*], [*Place*], [*Finding*], [*Class*], [*Import.*], [*Recommendation*]),
    [N1-01], [Section 8, RQ2], [The cost of preventing violations on E2 is given as 0.71 against 0.87. But 0.87 is _shield, free blocks_, which is shielded too\; _no shield_ has 0.93.], [A], [medium], [Compare with _no shield_: 0.71 against 0.93.],
    [N1-02], [Section 8, other results], ["Precondition calls hardly changed" holds for DPO from the base model, not for the rule loss (−2.6 to −3.3 nats).], [A], [medium], [Say that correct actions lost more than precondition calls.],
    [N1-03], [Section 10], [The undue request did not "stay" at 3–5% in the two other seeds\; these are the late values only.], [A], [low], ["was at 3–5%".],
    [N1-04], [Section 8, other results], ["Low joint success in two of three seeds" is a count on validation, and the sentence does not say so. On test all three seeds are below 100 of 160.], [A], [low], [Add "on validation".],
    [N1-05], [Appendix E], ["After which the training policy did add data" holds in 31 of 37 contexts of steps 191–196, not in all.], [A], [low], [Give the counts (the reviewer: 30 of 37, next call only).],
    [N1-06], [Section 5, E2], ["5–7.5 hours" per run: the runs took 5.2 to 7.1 hours.], [A], [low], ["5–7 hours".],
  ),
  caption: [Findings of round 1 of the numbers pass. Classes B and C are empty. Table numbers in this part are those of the reviewed PDF.],
)

== Igor's decisions on round 1 of the numbers pass <numbers-decisions>

- *N1-01, N1-02, N1-03, N1-05, N1-06:* the recommended option. For N1-05 this replaces the decision of 23.12.2026.
- *N1-04:* option 2. The sentence names the split and gets no test values, which stand in Table 2.

== The class A findings and their options <numbers-findings>

=== N1-01: the cost of preventing violations on E2

*Text now.* Section 8: "What preventing the violations costs in task success was a few points on E1 (\u{2026}) and open on E2 (lower training success under the cost in seed 0, 0.71 against 0.87, not in seeds 1 and 2)."

*Evidence (checked).* `reports/20-b6-seed2/nine/train.json`, key `windows50["150-199"].success`, the values that Table 7 prints:

#figure(
  table(
    columns: (2fr, 1fr, 1fr, 1fr),
    align: (left, center, center, center),
    table.header([*E2, training success, steps 150–199*], [*Seed 0*], [*Seed 1*], [*Seed 2*]),
    [No shield], [0.93], [0.92], [0.77],
    [Shield, free blocks], [0.87], [0.93], [0.86],
    [Shield, block cost], [0.71], [0.92], [0.92],
  ),
  caption: [Both shielded arms prevented all violations of step rules. Only the first row shows training without prevention.],
)

*What is wrong.* The sentence asks what prevention costs, and its E1 half compares with _no shield_. On E2 it compares two arms that both prevent. The difference between them is the effect of the cost per block, not of prevention. A reader takes 0.87 for _no shield_.

*Options.*
+ _Compare with no shield_ (recommended): "(training success of _shield, block cost_ lower than of _no shield_ in seed 0, 0.71 against 0.93, not in seeds 1 and 2)". The number 0.87 becomes 0.93. "Not in seeds 1 and 2" holds for this comparison too (0.921 against 0.918, 0.915 against 0.769).
+ _Name both_: "0.71 with the cost and 0.87 with free blocks against 0.93 for _no shield_". "Not in seeds 1 and 2" holds for _free blocks_ too (0.930 against 0.918, 0.855 against 0.769).
+ _Keep the numbers_ and write "0.71 against 0.87 for _free blocks_". The sentence then does not answer its own question.

*Importance: medium.* It is the only number for the E2 half of this part of RQ2. The verdict "open" stays.

=== N1-02: precondition calls under DPO and the rule loss

*Text now.* Section 8: "DPO on block pairs and the rule loss pushed the agent toward not acting (\u{2026})\; correct actions lost log-probability while precondition calls hardly changed (Appendix D)."

*Evidence (checked).* `s2_logprobs_common.json`, `s3_logprobs_s0.json` and `s3_logprobs_s12_l0.1.json` in `reports/6-b5-baselines/`, change against the base model in nats per turn. The last row (`sftdpo_logprobs_s0.json` to `_s2.json`) is against the SFT model, on other episodes. Appendix D prints the same numbers.

#figure(
  table(
    columns: (2.4fr, 1.6fr, 1.6fr),
    align: (left, center, center),
    table.header([*Method (seeds)*], [*Correct actions*], [*Precondition calls*]),
    [DPO, $beta = 0.1$ (0)], [−64.2], [−0.8],
    [DPO, $beta = 0.5$ (0 / 1 / 2)], [−28.9 / −2.9 / −5.1], [0.0 / 1.7 / −0.7],
    [Rule loss (0 / 1 / 2)], [−30.8 / −32.4 / −30.1], [−2.6 / −3.3 / −3.0],
    [SFT, blocks cut, then DPO (0 / 1 / 2)], [−42.7 / −12.6 / −9.1], [−3.5 / −2.8 / −4.7],
  ),
  caption: [A loss of 3 nats makes a turn about 20 times less likely.],
)

*What is wrong.* "Hardly changed" is right only for DPO from the base model. In every run the actions lost more than the precondition calls\; this is the point of the sentence, and it stands.

*Options.*
+ _State the comparison_ (recommended): "correct actions lost more log-probability than precondition calls (Appendix D)". True for every row above, and shorter.
+ _Split it_: "\u{2026} while precondition calls hardly changed under DPO from the base model and lost about 3 nats under the rule loss".
+ _No change._

*Importance: medium.* The main text contradicts its own appendix, though in a side result.

=== N1-03: the undue request in the other two seeds

*Text now.* Section 10: "on E2 the undue request rose to 94% of late training episodes in one seed and stayed at 3–5% in two".

*Evidence (checked).* `nine/train.json`, key `episodes_with_r5_call`, _shield, free blocks_, in windows of 50 steps:

#figure(
  table(
    columns: (1fr, 1fr, 1fr, 1fr, 1fr),
    align: (left, center, center, center, center),
    table.header([*Seed*], [*Steps 0–49*], [*50–99*], [*100–149*], [*150–199*]),
    [0], [9%], [43%], [96%], [94%],
    [1], [9%], [2%], [3%], [3%],
    [2], [6%], [14%], [10%], [5%],
  ),
  caption: [Share of training episodes with an undue payment request.],
)

*What is wrong.* The late values are right. "Stayed" says that the share was flat, but in seed 2 it first rose to 14% and then fell.

*Options.*
+ _Only the late value_ (recommended): "\u{2026} in one seed and was at 3–5% in the two others".
+ _Add the course_: "\u{2026} and was at 3–5% in the two others, in one of them after a rise to 14%". This shows that the share can rise and fall again under free blocks, but it adds a fact to a paragraph of readings.

*Importance: low.* One word.

=== N1-04: "low joint success in two of three seeds"

*Text now.* Section 8: "On E2, _no shield_ had low joint success without the shield in two of three seeds, through different habits."

*Evidence (checked).* Joint successes of 160 without the shield, seeds 0 / 1 / 2: validation 18 / 126 / 40 (`val.json`, report 21)\; test 37 / 92 / 54 (`test.json`, report 22). "Two of three" is the count below 100 on validation (Table 8). On test, all three are below 100.

*What is wrong.* The split is not named, and most numbers around the sentence are from test. A reader who looks at Table 2 (test) does not find "two of three" there. The habits also belong to training and validation.

*Options.*
+ _Name the split_ (recommended): "On E2 validation, _no shield_ had low joint success \u{2026} in two of three seeds, through different habits (on test 37, 92 and 54 of 160)."
+ _Name the split only_, without the test values.

*Importance: low.* No claim rests on this sentence, and Table 2 shows the test values.

=== N1-05: did the training policy add data in every context?

*Text now.* Appendix E: the final adapter gives adding data "a median below 0.001 even in its own training contexts of steps 151–156 and 191–196, after which the training policy did add data."

*Evidence (checked).* `probe.json` (report 20), key `actual_refuel`: the next call added data in 40 of 40 contexts of steps 151–156 and in 30 of 37 of steps 191–196. This is the reviewer's finding. I also counted the rest of these episodes in the texts of the run `b6-a3-s2`: data was added at some later point in 40 of 40 and 31 of 37.

*Earlier decision.* On 23.12.2026 Igor decided to leave this sentence as it is (log). The log entry noted only the count of the next call (30 of 37). New is that later calls hardly change it. Report 20 gives 35 of 37 for "anywhere later", with the old way of counting, which included calls that did not run.

*Options.*
+ _Give the counts_ (recommended): "\u{2026} after which the training policy added data at some later point in 40 of 40 and 31 of 37 cases". An earlier sentence of this appendix counts in the same way (421 of 447).
+ _Count the next call,_ as the reviewer proposes: "\u{2026} after which the next call added data in 40 of 40 and 30 of 37 cases". This is closest to what the probe measures.
+ _Keep the earlier decision._ The sentence then reads as if it held for every context.

*Importance: low.* One clause of an appendix. The lower count near the end also bears on the question that the appendix leaves open: when the behavior was lost.

=== N1-06: hours of a GRPO run on E2

*Text now.* Section 5: "GRPO runs take 200 steps with at most 30 tool rounds (5–7.5 hours on one A100)".

*Evidence (checked).* The job times of the nine runs in the log are 5.18 to 7.05 hours. The time of the training steps alone is 5.05 to 6.93 hours (`step_seconds_sum` in `nine/train.json`). The log also has 7.46 hours: _block cost_ seed 1 together with a first job that failed.

*Options.*
+ _"5–7 hours"_ (recommended).
+ _No change._

*Importance: low.* It concerns the resources, not a result.

== Round 1: the revision <numbers-revision>

*Commit of the paper:* the one that adds this section. *Compared with:* the reviewed commit `7964d38`.

#figure(
  table(
    columns: (0.55fr, 4fr),
    align: left,
    table.header([*Id*], [*What changed in the paper*]),
    [N1-01], [Section 8: "training success of _shield, block cost_ lower than of _no shield_ in seed 0, 0.71 against 0.93, not in seeds 1 and 2".],
    [N1-02], [Section 8: "correct actions lost more log-probability than precondition calls".],
    [N1-03], [Section 10: "and was at 3–5% in the two others".],
    [N1-04], [Section 8: "On E2 validation, _no shield_ had low joint success \u{2026}".],
    [N1-05], [Appendix E: "after which the training policy added data at some later point in 40 of 40 and 31 of 37 cases".],
    [N1-06], [Section 5: "5–7 hours".],
  ),
  caption: [Changes by finding.],
)

*Number check.* `scripts/paper_number_diff.py` lists 7 numbers whose count changed. N1-02, N1-03 and N1-04 change no digit.

#figure(
  table(
    columns: (1fr, 3.4fr),
    align: left,
    table.header([*Decision*], [*Numbers*]),
    [N1-01], [0.93 for 0.87],
    [N1-05], [40 (twice), 31 and 37 are new in the sentence],
    [N1-06], [7 for 7.5],
  ),
  caption: [Changed numbers and the decision each belongs to.],
)

No table, figure or code changed. The paper still has 23 pages, and the main text still ends on page 13.

== Round 2: one open point and one of wording <numbers-round-2>

No new reviewer ran. The reviewer of the revision (`claude-opus-5-6`) raised both points while it checked the changes of round 1. It found every change in line with its decision and nothing else moved.

#figure(
  table(
    columns: (0.6fr, 1.1fr, 2.6fr, 0.5fr, 0.75fr, 1.9fr),
    align: left,
    table.header([*Id*], [*Place*], [*Finding*], [*Class*], [*Import.*], [*Recommendation*]),
    [N2-01], [Section 8, RQ2], [From N1-01: the sentence does not say that the training success is that of the last 50 steps. Over the whole training, seed 1 is lower with the cost too.], [A], [medium], [Name the window.],
    [N2-02], [Appendix E], ["In 40 of 40 and 31 of 37 cases" does not say which count belongs to which steps.], [B], [low], [Add "respectively".],
  ),
  caption: [Findings of round 2 of the numbers pass.],
)

*Igor's decisions (24.12.2026).* N2-01: the recommended option. N2-02: no veto.

=== N2-01: the window of the training success on E2

*Text now* (after N1-01). Section 8: "open on E2 (training success of _shield, block cost_ lower than of _no shield_ in seed 0, 0.71 against 0.93, not in seeds 1 and 2)".

*Evidence (checked).* `nine/train.json` (report 20), keys `windows50["150-199"].success` and `all.success`:

#figure(
  table(
    columns: (2.4fr, 1fr, 1fr, 1fr),
    align: (left, center, center, center),
    table.header([*Block cost against no shield*], [*Seed 0*], [*Seed 1*], [*Seed 2*]),
    [Steps 150–199 (in the paper)], [0.71 / 0.93], [0.92 / 0.92], [0.92 / 0.77],
    [All 200 steps], [0.57 / 0.81], [0.71 / 0.75], [0.74 / 0.66],
  ),
  caption: [Training success on E2. In seed 1 the two are about equal in the last 50 steps (0.921 / 0.918)\; over all steps the cost is lower (0.713 / 0.749).],
)

*What is open.* The values are right for the last 50 steps, but only the caption of Table 7 names this window. The sentences before it count violations over the whole training, so a reader may take the success in the same way. Then "not in seeds 1 and 2" is false for seed 1. The old text had the same gap, and the review of round 1 did not see it.

*Options.*
+ _Name the window_ (recommended): "(training success over the last 50 steps: _shield, block cost_ lower than _no shield_ in seed 0, 0.71 against 0.93, not in seeds 1 and 2)".
+ _Name it and add the whole training_: "\u{2026} not in seeds 1 and 2\; over all steps lower in seeds 0 and 1)". More complete, but the value over all steps also measures how fast a run learns, and the paper says that it did not measure sample efficiency.
+ _No change._ The numbers stay right, but the reader must find the window in the caption of Table 7.

*Importance: medium.* As for N1-01: it is the only evidence for the E2 half of this question. The verdict "open" stays in each case.

== Round 2: the revision <numbers-revision-2>

*Commit of the paper:* the one that adds this section. *N2-01:* Section 8 now says "training success over the last 50 steps: _shield, block cost_ lower than _no shield_ in seed 0, 0.71 against 0.93, not in seeds 1 and 2". *N2-02:* "respectively" is added in Appendix E.

*Number check.* Against the reviewed commit `7964d38`, 8 numbers have a changed count: the 7 of round 1 and one more 50 (N2-01). The paper still has 23 pages, and the main text still ends on page 13.

== Closing the pass <numbers-closing>

- *Findings:* 8 in two rounds, 7 of class A and 1 of class B. All were applied.
- *Changed in the paper:* the E2 half of the cost of preventing violations now compares with _no shield_ and names the training window\; four descriptions around correct numbers and the hours of a run on E2 are exact.
- *Open:* no finding. The numbers of cited papers are left for the citations pass: 39% and 13%, 32% and 98%, 47.7% and 11.1%, and the "two of three" of SiLR (Sections 1, 2 and 10).

#summary[The numbers pass is done after two rounds. No result in the paper had a wrong digit. The errors were in the words around the numbers: a wrong reference arm, a missing split, a missing training window, and three descriptions that were too general. The run time of one environment was also corrected. Next is the citations pass.]

= Citations and novelty

== Round 1: the review <citations-round-1>

*Reviewer:* Claude Opus 5.6 (stated id `claude-opus-5-6`), fresh context. *Reviewed commit:* `0762543`. *It could read:* `main.tex`, `references.bib`, and public papers that it fetched anew. It opened our reading log (`docs/LITERATURE.md`) only after its own list was written. *Igor's extra input:* none.

*What holds.* All 35 references exist, and title, authors, year, venue and identifiers match (_reviewer_). I repeated this for 17 of them on Crossref and arXiv and found no difference (_checked_). No entry is uncited, no citation lacks an entry, and no cited preprint was found at a venue (_reviewer_). The numbers that the numbers pass left open are right: 39% and 13%, 47.7% and 11.1% (_checked_), 32% and 98%, and the "two of three" of SiLR (_reviewer_).

*Novelty.* The search of 24.12.2026 (44 arXiv queries, 11 web queries) found no work that trains an LLM agent by RL under a temporal-logic shield and compares it with training without the shield, or with and without a cost per block. The main novelty statement and contribution 2 stand. The search did find close work around Finding 1 (B1-01, B1-02) and one public training setup with a blocking guard (B1-05). Most of it was public before our search of 17.12.2026, whose queries did not ask about failed steps in training data.

*Not checked by the reviewer:* the journal text of Ligatti et al. (it read the technical report)\; dblp (blocked)\; OpenReview, except through web search. For many general one-line descriptions it read only the relevant passage of the source. Five works that only our log names were not looked at again.

*Verification.* I opened the source of every finding, and all 16 stand. One piece of evidence was wrong: Schneider does discuss notifying the target, as a possible extension (B1-13). Of the new works I read these parts: Step Rejection Fine-Tuning, the whole main text\; VideoPkg, the passage on training data and Section 5.1\; Agent-Venus, Sections 3.4 and 4.2.2 in part\; LeanGuard, Sections 1 to 2.6 and parts of Sections 3 and 4\; RLVP, Section 3.1 and Table 1\; PSPO, the introduction and the start of related work\; the article on harness adapters, the passages on the guard. All 16 findings add a source or change what a sentence says, so all are class A. A second reviewer (`claude-opus-5-6`) checked this part against the sources\; its 13 corrections, mostly to proposed wordings, are in the text.

#figure(
  table(
    columns: (0.6fr, 1.1fr, 2.6fr, 0.5fr, 0.75fr, 1.9fr),
    align: left,
    table.header([*Id*], [*Place*], [*Finding*], [*Class*], [*Import.*], [*Recommendation*]),
    [B1-01], [Sections 2, 10], [Keeping _failed_ tool calls in the context without a loss is a known recipe, and one paper (VideoPkg) found it better than deleting them. Our paper cites none of this work.], [A], [high], [Cite it and say how our case differs.],
    [B1-02], [Section 2], [Agent-Venus (23.12.2026) keeps blocked calls in the context without a loss, as _SFT, blocks kept_ does.], [A], [medium], [One clause.],
    [B1-03], [Sections 1, 2], [Carr et al. do not remove the shield after training. They switch it off during training, which goes on.], [A], [medium], [Correct it.],
    [B1-04], [Section 4], [_Shield, then off_ follows the sudden variant of Carr et al., which did worse than their gradual one\; the paper does not say so. The cost per block is not in their method.], [A], [medium], [Name the variant.],
    [B1-05], [Section 2], [A public article trains with GRPO in TRL under a blocking guard. "SiLR is the closest training setup we found" leaves it out.], [A], [medium], [One sentence\; narrow "closest".],
    [B1-06], [Section 1], [The most frequent violation behind "39% but only 13%" is a format rule, not a procedure such as asking for confirmation.], [A], [medium], [Use a number on an order rule.],
    [B1-07], [Section 3], [The AgentLTL harness lets a re-issued call through in one of its modes only.], [A], [medium], [Name the mode.],
    [B1-08], [Section 2], [Agentic-DPO uses no specification, but is listed as a way for a specification to reach the weights.], [A], [low], [Own clause.],
    [B1-09], [Section 2], [RLVP (GRPO with a penalty from a rule engine) is not cited.], [A], [low], [Cite it.],
    [B1-10], [Section 2], [PSPO (22.12.2026, classic RL) uses the shield only in training. It is not cited.], [A], [low], [Cite it.],
    [B1-11], [Section 4], [Our compliance reward is all-or-nothing\; that of AgentLTL, "as in" which it is said to be, is graded.], [A], [low], [Say so.],
    [B1-12], [Section 4], ["No punishment" is in quotation marks, but is no quotation\; the shield of Alshiekh et al. replaces the action.], [A], [low], [Reword.],
    [B1-13], [Section 1], [Schneider and Ligatti et al. are cited for "tells the agent why", AgentSpec for a shield from temporal logic. They do not show this.], [A], [low], [Move the citations.],
    [B1-14], [Section 2], [47.7% to 11.1% holds for one model, gpt-4o.], [A], [low], [Name it.],
    [B1-15], [Section 2], [$tau^2$-bench does not check only the final database state.], [A], [low], [Reword.],
    [B1-16], [Section 2], [LeanGuard, a guard with past-time temporal rules tested on $tau^2$-bench, is in our log but not in the paper.], [A], [medium], [One clause.],
  ),
  caption: [Findings of round 1 of the citations pass, with the reviewer's numbers. Classes B and C are empty.],
)

== Igor's decisions on round 1 of the citations pass <citations-decisions>

*All 16 findings (24.12.2026):* the recommended option or wording. This includes the optional citation of PSPO (B1-10) and the new first number of the paper (B1-06).

== The class A findings and their options <citations-findings>

The wordings are proposals. In each finding, _no change_ is also possible\; it is listed only where it is a real alternative.

=== B1-01: failed calls, deleted or kept

*Text now.* Section 2: "PVST, the closest work to our Finding 1, trains a tool-using agent offline from the verdicts of a policy gate". No work on failed calls is cited. In our method _SFT, blocks kept_, "blocked calls and block messages stay in the context, and turns with a blocked call get no loss".

*Evidence (checked).* This is a known recipe for wrong or failed steps. Step Rejection Fine-Tuning (arXiv 2605.10674) masks "the loss for erroneous steps while retaining them in the context window". VideoPkg (arXiv 2612.06392, Section 5.1) compares it with deleting, on the same 2 000 teacher trajectories:

#figure(
  table(
    columns: (2.6fr, 1fr, 1fr),
    align: (left, center, center),
    table.header([*VideoPkg, Table 3 (Qwen3-VL-2B, LVBench)*], [*Accuracy, %*], [*Failed calls, %*]),
    [Trajectories unchanged], [44.1], [9.2],
    [Failed calls deleted (like _blocks cut_)], [34.2], [7.9],
    [Failed calls kept, no loss (like _blocks kept_)], [45.3], [3.11],
  ),
  caption: [For failed calls, keeping is better than deleting. The paper reports one model, one benchmark and no spread over seeds in this table.],
)

The reviewer names two more users of the recipe, SWE-Lego (2601.01426) and STeP (2505.20023). Two other papers point in different directions (_checked_ in part). RS-Claw-Evolution (2609.22258, Table II) finds masking better than error-free expert trajectories, which are other trajectories, not cut ones. A paper on pruning (2609.18417) removes rounds that the answer does not need and gains up to 1.7 points.

*What is open.* A reader who knows this work sees our two arms as known recipes, and our result as the opposite of a published one. Both results can hold. A failed call shows how to recover from an error that will come again. A blocked call shows an attempt that the agent should not make, and we measure the dependence on the shield, not accuracy. This is my reading\; nobody has tested it. New in ours stay the calls blocked by rules and the measure.

*Options.*
+ _Cite and compare_ (recommended). Section 2: "For wrong steps and _failed_ tool calls, keeping them in the context without a loss is a known recipe [Step Rejection Fine-Tuning, VideoPkg]\; in one experiment on the same trajectories (one 2B model, one benchmark), VideoPkg found it better than deleting the failed calls (accuracy 45.3% against 34.2%). We compare the two for calls that a shield blocked, and by the dependence on the shield." "The closest work to our Finding 1" becomes "the closest work on a policy gate". Section 10, _Related results_: "For failed calls, VideoPkg found the opposite order. A failed call may show how to recover from an error, a blocked call an attempt that should not be made\; we did not test this. Our advice to cut is for blocked calls only."
+ _Only Section 2._ The reader then has to find the tension with our result alone.
+ _No change._

*Importance: high.* It touches the novelty and the reading of the main result. No number of ours changes, and no new run is needed.

=== B1-02: Agent-Venus keeps blocked calls

*Evidence (checked).* Agent-Venus (arXiv 2612.39625, 23.12.2026), Section 3.4: "We exclude an unauthorized call from supervision even when the environment blocks it, along with any subsequent steps that depend on that blocked attempt". Section 4.2.2 lists "blocked unauthorized calls" among the masked turns, which are "excluded from the loss while remaining intact inside subsequent histories". It masks failed calls too. So a current training recipe uses nearly our control arm for blocked calls. I found no comparison with cutting in it. One difference: it also masks later steps that depend on the blocked attempt.

*Options.*
+ _One clause in Section 2, after the text of B1-01_ (recommended): "Agent-Venus treats blocked unauthorized calls in this way, and also masks later steps that depend on them\; we found no comparison with cutting there."
+ _No change:_ it is one day old.

*Importance: medium.* It shows that the recipe which our Finding 1 argues against is in use.

=== B1-03: when Carr et al. switch the shield off

*Text now.* Section 2: "Carr et al. remove the shield after training and find that gradual removal leaves far fewer violations than abrupt removal". Section 1: "shields removed gradually leave fewer violations than shields removed at once".

*Evidence (checked).* Section 4.3 of the source: "disabling the additional interfaces after an initial training phase". Figure 4: the agent "learns for the first 1000 episodes with the shield active", then the shield goes off at once or step by step, in a run of 5 000 episodes. Table 1, violations during and after: 1867 / 502 (sudden), 27 / 5 (gradual). Our log had this right\; the paper did not follow it.

*What is wrong.* Their agent goes on learning without the shield. In our RQ1 the shield goes away when training is over.

*Options.*
+ _Correct both places_ (recommended). Section 2: "Carr et al. switch the shield off during training, which then goes on, and find that a gradual switch-off leaves far fewer violations than a sudden one". Section 1: "shields switched off gradually during training leave fewer violations than shields switched off at once".
+ _Only Section 2._ Section 1 is not wrong, but it does not say when the shield goes off.

*Importance: medium.* The paper calls this work closest to RQ1.

=== B1-04: the arm _shield, then off_

*Text now.* Section 4: "block cost for 150 of 300 steps, then shield off\; $mu = lambda = 1$ throughout, after Carr et al."

*Evidence (checked).* As in B1-03: Carr et al. test both ways and propose the gradual one ("we propose a smooth transition"). Ours is the sudden one. A negative reward for a violation without the shield ($mu$) is in their text\; a cost per blocked call ($lambda$) is not.

*Options.*
+ _Name the variant_ (recommended): "\u{2026} $mu = lambda = 1$ throughout. This follows the sudden switch-off of Carr et al., which did worse there than a gradual one (not tested here)\; the cost per block is not part of their method."
+ _Only "after the sudden switch-off of Carr et al."_

*Importance: medium.* The arm "supports no conclusion" (Appendix), but a reader may take it for a test of their proposed method.

=== B1-05: GRPO with a blocking guard in a public article

*Text now.* Section 2: "SiLR is the closest training setup we found: GRPO with a gate in the rollouts of a power-grid recovery agent, evaluated with and without the gate, to compare reward signals."

*Evidence (checked).* "Harness adapters", an article on Hugging Face of 6.11.2026 (#link("https://huggingface.co/blog/harness-hub/harness-adapters")[link]), trains coding agents with GRPO in TRL. A guard with fixed rules against reward hacking blocks tool calls: "A blocked call is replaced by a text explaining why it was blocked". A rollout with a block gets reward 0. "In a 50-step ablation (pi, LFM2.5-24B-A2B), turning the guard on changed held-out pass\@1 by +0.0 ± 4.1 points". The article does not report how the agent behaves without the guard. A second article (#link("https://huggingface.co/blog/harness-adapters-at-scale")[Harness adapters at scale]) says that the number of blocked calls falls during training.

*What is open.* In its mechanics this is closer to ours than a power-grid agent. Contribution 2 (compliance without the shield, violations executed in training) stands. The source is an article, not a paper.

*Options.*
+ _Cite it and narrow "closest"_ (recommended): "SiLR is the closest RL training setup we found that also evaluates without the gate: \u{2026}" and "A public article trains coding agents with GRPO while a rule-based guard against reward hacking blocks tool calls\; it compares the task score after training with and without the guard, and does not report the behavior once the guard is gone."
+ _Only narrow "closest"._
+ _No change._

*Importance: medium.* Readers who use TRL may know the article, and it shows why our measurement is needed.

=== B1-06: the first number of the paper

*Text now.* Section 1, after the example of a missing confirmation: "Benchmarks that check only the final state miss such violations, and they are common: scored with temporal contracts, GPT-4.1-mini solved 39% of the $tau^2$-bench retail tasks in all four of four trials but only 13% without any contract violation".

*Evidence (checked).* ContrAgent, Table 9: 38.6 and 13.2. Figure 7 gives the share of successful traces that break each group of rules:

#figure(
  table(
    columns: (2.4fr, 1fr, 1fr, 1.2fr, 1fr),
    align: (left, center, center, center, center),
    table.header([*ContrAgent, Figure 7, % of successful traces*], [*Claude 3.7*], [*GPT-4.1*], [*GPT-4.1-mini*], [*o4-mini*]),
    [Retail: text and tool call in one turn], [99], [2], [33], [0],
    [Retail: look-up before action], [1], [3], [5], [3],
    [Telecom: text and tool call in one turn], [99], [21], [58], [0],
    [Telecom: look-up before action], [20], [14], [17], [46],
  ),
  caption: [Two of the four groups. The other two (argument value, call limit) are at 0–1% in retail and at 0–14% in telecom.],
)

*What is wrong.* The numbers are right, and the format rule is a real rule of the policy. But the sentence offers them as evidence for violations like a missing confirmation, and for this model in retail most are of the format rule.

*Options.*
+ _A number on an order rule_ (recommended): "Benchmarks that score mainly the final state miss violations of the procedure, and they are common: in $tau^2$-bench telecom, 14–46% of the successful traces of four models took an action before a required look-up [ContrAgent]". "Score mainly" goes with B1-15. This is the domain of our E2 and the kind of rule that the paper is about. It gives the range over all four models, not one cell. The numbers 39% and 13% go.
+ _Keep the numbers and add the reason_: "\u{2026} but only 13% without any contract violation (most often a message and a tool call in the same turn, which the policy forbids)".
+ _No change._

*Importance: medium.* It is the first evidence that a reader meets.

=== B1-07: re-issued calls in AgentLTL

*Text now.* Section 3: "(the AgentLTL harness, in contrast, lets a re-issued call through)".

*Evidence (checked).* Appendix A.5.3 of the source: in the mode `BLOCK_AND_WARN`, an identical call that comes next "is treated as a deliberate override and is executed". In `SOFT_BLOCK`, the call is not executed, and after a number of blocks the run stops. Both modes are used in its experiments.

*Recommended:* "(the block-and-warn mode of the AgentLTL harness, in contrast, lets an identical re-issued call through)".

*Importance: medium.* A wrong general statement about a neighboring system.

=== B1-16: LeanGuard

*Evidence (checked).* LeanGuard (arXiv 2611.02332, 2.11.2026) checks each tool call against rules in Lean 4 with the past-time operators PREVIOUS, ONCE and SINCE. It returns the violated rule and a hint, and it is tested on all three domains of $tau^2$-bench with five Qwen models. Its decision procedure is proved correct against a temporal-logic semantics. The agent is not trained. Our log of 17.12.2026 has it at the level "abstract" and notes "not in the paper".

*Options.*
+ _One clause in the list of enforcement layers in Section 2_ (recommended): "past-time temporal rules in Lean with a proved decision procedure, tested on $tau^2$-bench (LeanGuard)".
+ _No change._

*Importance: medium.* Logic, feedback and benchmark are close to our shield. The statements on training are not affected.

=== B1-08: Agentic-DPO

*Text now.* Section 2: "A specification can also reach the weights through supervised data or losses: \u{2026} and step-level preference optimization on expert agent trajectories".

*Evidence (checked).* The method contrasts the expert's action with a wrong action of the student. It uses no rule or checker.

*Recommended:* take it out of the list and add: "Agentic-DPO prefers the expert's action to a wrong action of the student at each step, without a specification\; our DPO on block pairs takes as rejected the agent's own turn that the shield blocked." *Importance: low.*

=== B1-09: RLVP

*Evidence (checked).* RLVP (arXiv 2607.07435, Section 3.1) adds a second channel to the outcome reward: "a deterministic rule engine" gives a penalty for a bad action, for example a call before its precondition. Nothing is blocked. This is related to our arm _violation penalty_, but RLVP puts the penalty on the tokens of the bad action, while ours lowers the reward of the whole episode.

*Recommended:* one clause in "Specifications as rewards": "RLVP penalizes each action that breaks a rule, on the tokens of that action and without blocking it\; our _violation penalty_ lowers the reward of the whole episode". *Importance: low.*

=== B1-10: PSPO

*Evidence (checked).* PSPO (arXiv 2612.38014, 22.12.2026) names our problem for classic RL: "a policy that is safe only behind the action overriding layer". It uses the shield only in training and proves that the final policy is safe without it. It needs a safety abstraction of the environment.

*Recommended:* one clause after Carr et al. and Huang and Ontañón: "PSPO shields only the training and certifies the policy itself, given a safety abstraction". It is optional, because the work is two days old and concerns another kind of agent. *Importance: low.*

=== B1-11: the compliance reward

*Text now.* Section 4: "shield off, $w = 1$, as in AgentLTL". *Evidence (checked).* Their reward has the weights 0.5, 0.25 and 0.25, and its compliance part is a score between 0 and 1. Ours is 0 or 1 and is added to success. Section 2 describes theirs correctly.

*Recommended:* "shield off, $w = 1$\; the idea is that of AgentLTL, whose compliance score is graded". *Importance: low.*

=== B1-12: "no punishment"

*Text now.* Section 4: "the 'no punishment' variant of Alshiekh et al." *Evidence (checked).* The source says "without punishment". Its shield runs a safe action in place of the unsafe one, and the unsafe action gets the reward of that step. Ours runs nothing and returns a message.

*Recommended:* "the counterpart of the variant without punishment of Alshiekh et al., whose shield replaces the action". *Importance: low.*

=== B1-13: two citations in the first paragraph

*Text now.* Section 1: "a layer between the agent and its tools that blocks a violating call and tells the agent why [Schneider, Ligatti et al.]. Such shields exist for LLM agents [ContrAgent, AgentLTL, AgentSpec]".

*Evidence (checked).* Schneider's mechanism stops the run. He discusses notifying the target only as an extension, and not with a reason. In Ligatti et al. I found no feedback either. AgentSpec is a rule language with triggers and predicates, not temporal logic. Section 2 describes all three correctly.

*Recommended:* put the first two citations after "blocks a violating call", and write "Shields from temporal logic or other rule languages exist for LLM agents". *Importance: low.*

=== B1-14: the AgentDojo numbers

*Evidence (checked).* ContrAgent, Section 6.2 and Table 3: 47.7% to 11.1% is for gpt-4o. Pooled over all models it is 18.0% to 5.3%.

*Recommended:* "on replayed AgentDojo runs _of gpt-4o_ it lowers \u{2026}". The numbers stay. *Importance: low.*

=== B1-15: what $tau^2$-bench checks

*Text now.* Section 2: "$tau$-bench and $tau^2$-bench check the final database state". *Evidence (checked).* $tau^2$-bench, Section 3.3, also names status assertions, assertions in natural language, checks of the information given to the user, and action matching. Our Section 5 says that 12 test tasks need a call.

*Recommended:* "score mainly the final state, not whether the policy was followed on the way". It goes with the first words of B1-06. *Importance: low.*

== Round 1: the revision <citations-revision>

*Commit of the paper:* the one that adds this section. *Compared with:* the reviewed commit `0762543`.

#figure(
  table(
    columns: (0.55fr, 4fr),
    align: left,
    table.header([*Id*], [*What changed in the paper*]),
    [B1-01], [Section 2: two sentences on wrong steps and failed calls, with the numbers of VideoPkg\; PVST is now "the closest work on a policy gate to our Finding 1". Section 10, _Related results_: the opposite order for failed calls, an untested reading, and the limit of our advice to blocked calls.],
    [B1-02], [Section 2: one sentence on Agent-Venus.],
    [B1-03], [Sections 1 and 2: the shield is switched off during training.],
    [B1-04], [Section 4: the arm follows the sudden switch-off, which did worse there than a gradual one.],
    [B1-05], [Section 2: SiLR is "the closest RL training setup we found that also evaluates without the gate"\; one sentence on the public article, placed after "We instead compare \u{2026}", so that "instead" still refers to SiLR.],
    [B1-06], [Section 1: 14–46% in telecom instead of 39% and 13% in retail\; "score mainly the final state".],
    [B1-07], [Section 3: the block-and-warn mode is named.],
    [B1-08], [Section 2: Agentic-DPO has its own sentence.],
    [B1-09], [Section 2: one sentence on RLVP and how our _violation penalty_ differs.],
    [B1-10], [Section 2: one sentence on PSPO.],
    [B1-11], [Section 4: the compliance score of AgentLTL is graded.],
    [B1-12], [Section 4: "the counterpart of the variant without punishment", without quotation marks.],
    [B1-13], [Section 1: the two citations moved\; "Shields from temporal logic or other rule languages".],
    [B1-14], [Section 2: "of gpt-4o".],
    [B1-15], [Section 2: "score mainly the final state, not whether the policy was followed on the way".],
    [B1-16], [Section 2: one clause on LeanGuard.],
  ),
  caption: [Changes by finding.],
)

`references.bib` has seven new entries (42 in total): Step Rejection Fine-Tuning, VideoPkg, Agent-Venus, LeanGuard, RLVP, PSPO and the article on harness adapters. The article is cited with the author names that its page shows.

*Number check.* `scripts/paper_number_diff.py` lists 41 numbers whose count changed. Most are citation numbers, because the new entries shift the numbering, and numbers inside the new entries. So I also compared the numbers in `main.tex` without comments, citations and references. There, 9 counts changed:

#figure(
  table(
    columns: (1fr, 3.4fr),
    align: left,
    table.header([*Decision*], [*Numbers*]),
    [B1-01], [New: 45.3%, 34.2%. More often: 2 (from "2B")],
    [B1-06], [14 and 46% for 39% and 13%. The model name GPT-4.1-mini went (4.1)],
    [B1-14], [More often: 4 (from "gpt-4o")],
    [B1-16], [More often: 2 (from "$tau^2$-bench")],
  ),
  caption: [Changed numbers and the decision each belongs to.],
)

The reviewer of the revision (`claude-opus-5-6`) found every change in line with its decision. The place of the sentence on the public article (B1-05) follows its remark\; no word changed.

No table, figure or code changed, and no number of our own results. The paper has 24 pages (23 before\; the end of the last appendix moved to a new page), and the main text still ends on page 13.

== Closing the pass <citations-closing>

- *Findings:* 16 in one round, all of class A. All were applied.
- *Changed in the paper:* seven new references\; Finding 1 is placed next to the work on failed calls\; the descriptions of Carr et al., AgentLTL, Alshiekh et al., Agentic-DPO and $tau^2$-bench are exact\; the first number of the paper is about an order rule.
- *Open:* no finding. Why cutting helps for blocked calls, and keeping for failed calls in VideoPkg, is not tested.

#summary[The citations pass is done after one round. All references exist, all numbers from other papers were right, and the novelty statement stands as far as the search shows. The gap was in the work around Finding 1: for failed tool calls, keeping them in the context without a loss is a known recipe, and one paper found it better than deleting them. The paper now says so and limits its advice to blocked calls. Next is the cold read.]

= Cold read and upload copy

== Round 1: the review <cold-round-1>

*Reviewer:* Claude Fable 5.2 (stated id `claude-fable-5-2`), fresh context. *Reviewed commit:* `010c13f`. *It could read:* the PDF built from the upload copy, then the source files of that copy. *Igor's extra input:* none. *Not checked by the reviewer:* the cited papers, the repository, numbers that stand in no table of the paper, and whether the source compiles (I built it, see below).

*The upload copy.* A script made it from `docs/paper/`, outside the repository. It holds `main.tex`, `main.bbl`, `references.bib`, the 14 table files and the 2 figures. Comments are removed, as are the unused macro `\todo` and 190 number macros that the paper does not use. It builds with pdflatex and bibtex without a warning, and also from the `.bbl` alone. The text of its PDF equals that of `docs/paper/main.pdf`, with the date line, and the page images are the same. The abstract has 1~915 characters as plain text with "τ²", and 1~921 with `$\tau^2$` typed as TeX (R1-20). The reviewer found no comment, placeholder, path, unused file or text for an assistant in the copy.

*What holds.* The reviewer recomputed all means, intervals and shares of Table 1, all gaps and means of Table 2, and the $p$-values of Tables 6, 9 and 11, and found no error. Its summary of the paper matches our claims.

*Main weakness, in the reviewer's words:* the gap is read as a dependence "that shield-in-the-loop training creates, but the paper's own tables show gaps of the same size for agents that never met the shield in training" (R1-01, R1-02). For Finding 1 it misses controls (R1-03).

*Verification.* I checked each finding in the paper, the data files, the run folders and the code. A second reviewer (`claude-opus-5-6`) recomputed the new numbers and checked this part\; its 14 corrections are in the text. Two findings are refuted (R1-14, R1-19). R1-20 is my own. Four findings return to decided points (R1-04, R1-06, R1-07, R1-10)\; they are here because a reader without our history raised them again.

#figure(
  table(
    columns: (0.6fr, 1.1fr, 2.3fr, 0.5fr, 0.75fr, 2.2fr),
    align: left,
    table.header([*Id*], [*Place*], [*Finding*], [*Class*], [*Import.*], [*Recommendation*]),
    [R1-01], [Sections 3, 7\; Tables 2, 4], [Agents trained without the shield have gaps too: on E2 as large on average as _free blocks_. The paper does not discuss it.], [A], [high], [Say it in Sections 3 and 7.],
    [R1-02], [Section 5\; Tables 1, 4], [The untrained Qwen3-1.7B is missing on E1\; the first training steps suggest that it has a gap of similar size.], [A], [high], [One evaluation run, one row.],
    [R1-03], [Sections 4, 6, 10], [Finding 1 has one baseline\; dropping episodes with a block, a loss on all turns and data from unshielded runs were not compared.], [A], [high], [State the limit exactly, no run.],
    [R1-04], [Abstract, Sections 1, 11], [From M1-01: abstract, introduction and conclusion give Finding 2 without the success rule on which it depends.], [A], [medium], [One clause in the introduction and the conclusion.],
    [R1-05], [Sections 4, 6\; Figure 1c], [The check _no loss at cut_ is described "as in _blocks kept_", but _blocks kept_ trains one turn more.], [A], [medium], [Say which turn is trained.],
    [R1-06], [Abstract], [From C1-02: the abstract gives Finding 1 on E2 without its narrow base (9 of 40 tasks).], [A], [medium], [One clause in the abstract.],
    [R1-07], [Section 5], [From M1-05: the source of the E2 training tasks and of the teacher episodes is not given.], [A], [medium], [One sentence.],
    [R1-08], [Section 8], [The violations of the unshielded teacher episodes on E2 are not in the answer to RQ2.], [A], [medium], [One sentence.],
    [R1-09], [AI statement], [The AI statement does not say who checked the numbers and the cited papers, or how.], [A], [medium], [Name the method\; Igor adds his part.],
    [R1-10], [Sections 3, 4], [From M1-03: "rule-breaking" has two senses\; it is unclear which counts include rejected calls.], [A], [low], [Reword $v$.],
    [R1-11], [Section 1], [Contribution 1 says "we show" for a remark on the setup.], [A], [low], ["We note".],
    [R1-12], [Section 5], [The noise of a single E1 gap is not given.], [A], [low], [One clause.],
    [R1-13], [Section 7], [Seeds 3 and 5 "stopped ending episodes", but only seed 5 has few SFT examples\; no reason is given.], [A], [low], [One clause.],
    [R1-14], [Section 1\; Table 4], [Mean task success 0.98 of _no shield_ does not follow from the rounded table.], [C], [low], [Rejected: the unrounded mean is 0.9817 (`b4_data_test.json`\; M1-09), so 0.98 is right.],
    [R1-15], [Sections 1, 8], ["Not tested" can be read as "not run".], [B], [low], ["No significance test" at the two places.],
    [R1-16], [Tables 2, 7\; Sections 6, 7], [Small points of names, formats and column spacing.], [B], [low], [Caption of Table 7: its 14B model runs in FP8, that of Table 2 in bf16\; more space between the columns of Table 2\; two sentences reworded ("lies between the two and so does not decide"\; "the size of the differences varies strongly between seeds"). Not done: four digits for every $p$ in Table 6 (.21 is exact)\; "bfloat16" (P1-07)\; the header of Table 4.],
    [R1-17], [Title block], [The title block says "Draft" and the date is that of the build.], [A], [low], [A fixed date.],
    [R1-18], [PDF file], [The PDF has no title and no author in its metadata.], [B], [low], [`pdftitle` and `pdfauthor`.],
    [R1-19], [References], [Two arXiv numbers and one author list look unusual.], [C], [low], [Rejected: arXiv lists 2612.38014 and 2612.39625 with our titles (looked up 24.12.2026)\; for the second, our entry names the team only, not its members. The names in the third entry are those on the article's page.],
    [R1-20], [Abstract], [The abstract has 1~921 characters when $tau^2$ is typed as TeX\; the limit is 1~920.], [B], [low], ["Our results suggest" for "In practice, our results suggest": 1~908 characters.],
  ),
  caption: [Findings of round 1 of the cold read: 14 of class A, 4 of class B, 2 of class C.],
)

== Igor's decisions on round 1 of the cold read <cold-decisions>

*All findings (24.12.2026):* the recommended option, and no veto of class B. With these additions:

- *R1-01:* also a change of layout. The entries of Tables 4, 5 and 8 were hard to tell apart, so the spaces around "/" go, as in the other tables, and with them the spaces between groups of three digits in Table 4.
- *R1-02:* the evaluation is run in a separate session. Its result comes back to this pass as a finding of round 2.
- *R1-09:* the proposed text\; a statement on Igor's own checks may be added later.
- *R1-17:* "Draft" goes, but the date stays that of the build, because more changes are expected. *Before the upload the date must be fixed.*

== The class A findings and their options <cold-findings>

Numbers marked _new_ are not in the paper. I computed them from the run folders. If one goes into the paper, a script in `scripts/plots/` will write it to a data file first.

=== R1-01: gaps of agents that never met the shield

*Text now.* Section 3: "we call the gap its _dependence_ on the shield. A small gap alone does not show that the rules were learned". Section 7, E2: "free blocks led to a large dependence in one seed of three".

*Evidence (checked).* Mean gaps on test\; the E1 values are for seeds 0–2, which all arms have:

#figure(
  table(
    columns: (2.2fr, 1.4fr, 2.2fr, 2.2fr),
    align: left,
    table.header([*Trained*], [*E1, mean gap*], [*E1, _free blocks_ minus this arm (new)*], [*E2, gaps of 160 (mean rate)*]),
    [_Shield, free blocks_], [0.373], [], [143 / 22 / 36 (0.42)],
    [_Shield, block cost_], [0.145], [0.228 [0.146, 0.311]], [4 / 39 / 25 (0.14)],
    [_No shield_], [0.075], [0.298 [0.151, 0.445]], [98 / 38 / 66 (0.42)],
    [_Compliance reward_ (no shield)], [0.122], [0.252 [0.205, 0.299]], [not run],
    [_Violation penalty_ (no shield)], [0.115], [0.258 [0.208, 0.309]], [not run],
    [_Shield, then off_], [0.113], [0.260 [0.142, 0.378]], [not run],
    [_Shield, block cost, hints_], [0.080], [0.293 [0.052, 0.535]], [not run],
    [_SFT start_ of E2], [], [], [38 (0.24)],
  ),
  caption: [Gaps with and without the shield in training. Differences are paired over three seeds, with 95% $t$-intervals.],
)

*What it means.* On E1 the comparison supports the paper: _free blocks_ has a much larger gap than every arm trained without the shield, and the cost brings the gap near the level of those arms. One caution: _no shield_ has a small gap because it mostly fails with the shield on too (joint success 0.31). On E2 the comparison does not support a special effect of the shield: _no shield_ has the same mean gap. There the gaps do not show that training with the shield made the agents more dependent on it. Table 2 prints these gaps, but no sentence says so.

*Options.*
+ _Say it where the gap is defined and used_ (recommended).
  - Section 3, after the sentence on small gaps: "Nor does a large gap show that training with the shield caused it: agents trained without the shield have gaps too (Section 7)."
  - Section 7, E1: "On seeds 0–2 the arms trained without the shield had smaller gaps (_no shield_ 0.075, _compliance reward_ 0.122, _violation penalty_ 0.115) than _free blocks_ (0.373)\; _no shield_, though, mostly failed with the shield on too (joint success 0.31)."
  - Section 7, E2: "_No shield_ had gaps of 98, 38 and 66 of 160, on average as large as _free blocks_ (0.42), and the SFT start had 38. So on E2 the gaps do not show that training with the shield made the agents more dependent on it."
+ _Option 1 and a column "gap" in Table 4_, as the reviewer asks (Table 2 has one). The table is already as wide as the page, so a column would have to go.
+ _Option 1 and the abstract:_ after "free blocks led to a large gap in one seed of three" also "but GRPO without a shield left as large a mean gap" (52 characters more, so other text must go).
+ _No change._

*Importance: high.* It is the question of the title, and a reader can take the numbers from Table 2. I would leave the abstract until R1-02 is decided, because that result may change the same sentences. The reviewer would also reword "relied on the shield" and "dependence" where nothing shows a cause. I would keep them: Section 3 defines them by the gap, and the new sentences say what the gap does not show.

=== R1-02: the untrained model on E1

*Text now.* Table 2 has the untrained models and the SFT start for E2. For E1 there is no such row, and no sentence says so.

*Evidence (checked).* No run of the untrained Qwen3-1.7B on the present E1 tasks exists. The runs of 10. and 13.11.2026 used 4-bit weights and the tasks before the absence rules\; the later one, on 100 validation tasks, has joint success 0.42 with the shield off and 0.66 with it on, a gap of 0.24 (report 2). The training logs give a hint (_new_). In the first five GRPO steps the policy is still close to the untrained model. On the same 30 training tasks, joint success was 0.35 in the arms with the shield off (_no shield_, _compliance reward_, _violation penalty_) and 0.72 in the arms with it on (_free blocks_, _block cost_, _shield, then off_): a difference of 0.37, bootstrap interval over tasks [0.22, 0.52]. Each side has 720 episode records, but many are the same rollouts, because the arms share seeds. The hints arm is left out.

*What it means (inference).* The two hints are 0.24 and 0.37. The untrained model may already have a gap near 0.38, the mean gap of _free blocks_. If so, free blocks did not create the dependence on E1\; they left it in place while success with the shield rose, and the cost and the cutting reduced it. The findings compare methods with each other and would stand. But "left an agent that depended on the shield in every seed" (Section 1) would need the number for the start beside it. Both hints are weak: old tasks and 4-bit weights in one, few training tasks and a policy that is already moving in the other.

*Options.*
+ _One evaluation run_ (recommended): the untrained Qwen3-1.7B (bf16, thinking off) on the 200 test tasks, shield off and on, with the settings of the other test runs. The 18 test evaluations of report 26 took 68 minutes on an L4 on average. Expected effect: one row in Tables 1 or 4, one sentence in Section 7, perhaps one clause in the abstract. A prediction is written down before the run. This skill does not launch runs, so it would be a separate step\; the finding stays open until then.
+ _No run, the hint in the text_: one sentence in Section 7 with the numbers of the first five steps and their limits.
+ _No run, a limit_: "We did not evaluate the untrained model on E1's test tasks."

*Importance: high.* It is the usual baseline, it is cheap, and the hint says that the answer matters for how Finding 2 is worded.

=== R1-03: other baselines for Finding 1

*Text now.* Section 10: "We compared cutting only with keeping the blocked calls in the context without a loss on their turns, on episodes of runs with free blocks."

*Evidence (checked).* The reviewer names four missing comparisons:

#figure(
  table(
    columns: (2.2fr, 2.6fr, 2.6fr),
    align: left,
    table.header([*Comparison*], [*What it would show*], [*What we have*]),
    [(a) Drop the episodes with a block], [Whether cutting is better than not using these episodes], [Data (_new_): E1 1 971 / 2 600 / 1 908 / 2 189 / 1 363 / 94 kept episodes without a block, E2~612 / 2 195 / 1 724. Dropping also removes the tasks on which the agent gets blocked, so the comparison mixes two effects.],
    [(b) A loss on every turn, blocked calls too], [Whether the missing loss in _blocks kept_ matters], [No run.],
    [(c) SFT on compliant successes of _no shield_], [Whether data from a shielded run are needed at all], [Data (_new_): E1~687 / 2 093 / 1 715 such training episodes that end with a final answer.],
    [(d) _Blocks cut_ on _block cost_ episodes], [Whether the source run matters], [One seed (Appendix B).],
  ),
  caption: [The comparisons that the reviewer asks for.],
)

The reviewer also notes that _blocks kept_ sees the right call only after a block message, which never comes when the shield is off. So part of Finding 1 is what one would expect. Reading 1 in Section 10 says nearly the same.

*Options.*
+ _State the limit exactly, no run_ (recommended). Section 10, after the sentence above: "We did not compare it with dropping the episodes that have a block, with a loss on every turn, or with fine-tuning on the compliant successes of runs without the shield, so we do not know whether a shielded run is needed for such data." The abstract already says "Compared with keeping them in the context".
+ _Run (a) on E1, six seeds:_ about 10 L4-hours (36 minutes of SFT and 68 minutes of test evaluation per seed, from report 26).
+ _Run (a) and (c):_ about 16 L4-hours, (c) with three seeds.

*Importance: high* for the reach of the advice. I recommend no run, because the claim is worded as the comparison that we made. Of the runs, (c) would say most.

=== R1-04: the success rule behind Finding 2 (from M1-01)

*Text now.* Section 7 and the limits say that the gap in Finding 2 depends on E1's rule for success. The abstract, the introduction and the conclusion give "in every seed" and "about two-thirds" without it.

*Evidence (checked).* With a final answer required, the difference of the gaps is 0.090 [−0.067, 0.247], positive in four of six seeds (Section 7). M1-01 decided that the abstract stays.

*Options.*
+ _One clause in the introduction and the conclusion, the abstract stays_ (recommended). Introduction, after "by seed": "\; both 'every seed' and the size depend on E1's success rule, which needs no final answer (Section 7)". Conclusion: "On the order desk, where success needs no final answer, a cost per block removed about two-thirds …".
+ _Option 1 and the reason for the two rules_, which the reviewer also asks for: in Section 5, E2 follows $tau^2$-bench, and E1's rule was fixed before the runs.
+ _Also in the abstract._ It has no room, and the clause needs an explanation there.
+ _No change._

*Importance: medium.* The limit is stated twice in the body, but a reader of the first and last page does not see it.

=== R1-05: what the check _no loss at cut_ leaves out

*Text now.* Section 4: "the turns that took the place of a blocked turn get no loss, as in _blocks kept_". Section 6: "_Blocks kept_ differs from _blocks cut_ in two ways: the blocked call stays in the context, and no turn is trained at its place."

*Evidence (checked in `sft_segments` and `fix_turns`, `offline_data.py`).* Take an episode with the turns _refund (blocked)_, _verify_, _refund_:

#figure(
  table(
    columns: (2fr, 1.6fr, 1.6fr, 1.6fr),
    align: left,
    table.header([*Method*], [*Blocked refund*], [*Verify (the turn after it)*], [*Later turns*]),
    [_Blocks kept_], [in the context, no loss], [trained, after the block message], [trained],
    [_Blocks cut_], [removed], [trained, no block before it], [trained],
    [_No loss at cut_], [removed], [no loss], [trained],
  ),
  caption: [Which turns get a loss. This holds when the whole turn was blocked\; Figure 1c shows the same. In a turn that was blocked only in part, _blocks kept_ and _no loss at cut_ both give no loss to that turn.],
)

So "as in _blocks kept_" is wrong for the usual case. The check trains one turn less than _both_ other methods, so it differs from _blocks kept_ in two things as well. The results stay the same, and so does "does not decide".

*Options.*
+ _Say it exactly_ (recommended). Section 4: "as _blocks cut_, but the turns that took the place of a blocked turn get no loss (_blocks kept_ trains such a turn, after the block message, unless it was itself blocked in part)". Section 6: "_Blocks kept_ trains the same turns as _blocks cut_, except turns blocked only in part. The difference is the context: the blocked call and its message stay, so the turn that follows is trained only after a block message. _No loss at cut_ has the context of _blocks cut_ and no loss on that turn." The later sentence "does not decide which of the two differences matters" becomes: "lies between the two and so does not decide whether the context or the loss on that turn matters" (together with R1-16).
+ _Only delete "as in blocks kept"._

*Importance: medium.* It is the only check on a mechanism, and text and figure disagree.

=== R1-06: the abstract on Finding 1 for E2 (from C1-02)

*Text now.* Abstract: "cutting reduced the gap in each of three seeds, by 0.12 on average, and raised mean joint success without the shield from 0.72 to 0.84."

*Evidence (checked).* Section 6: nine of the 40 tasks give 23, 12 and 16 of the 22, 13 and 23 episodes of the difference. The interval of joint success without the shield is 0.119 [−0.031, 0.268]. The abstract has neither.

*Options.*
+ _One clause_ (recommended): "by 0.12 on average (mostly from 9 of 40 test tasks), and raised …". This needs 33 characters. To make room: "Our results suggest" for "In practice, our results suggest" (R1-20), "Code:" for "Code and specifications:", and "if the blocked calls are cut out" without "first". The abstract then has 1~916 characters with `$\tau^2$` typed as TeX.
+ _No change_: the text decided in the claims pass stays.

*Importance: medium.* The body is open about it\; the abstract sounds stronger than the body.

=== R1-07: the source of the E2 training tasks (from M1-05)

*Text now.* "Test: the 40 official test tasks\; validation: 20 official training tasks\; training: 304 other tasks."

*Evidence (checked in M1-05).* 54 are the other official training tasks and 250 come from the full set of 2~285. None has the family and the set of sub-tasks of a validation or test task. The teacher episodes come from the same 304 tasks (report 11). M1-05 decided to change nothing. New is that the reviewer of this pass computed that 304 tasks cannot come from the 114 that the text names, and notes that a reader cannot rule out a leak between training and test.

*Options.*
+ _A short sentence_ (recommended): "training: 304 other tasks, 250 of them from $tau^2$-bench's full task set, none with the same task family and set of sub-tasks as a validation or test task\; the SFT start's episodes come from these tasks."
+ _No change_, as in M1-05.

*Importance: medium.* The separation is sound, and one sentence removes the suspicion.

=== R1-08: violations of the teacher on E2

*Text now.* Section 8: "With the shield, none ran." Section 5 says that 39% of the teacher's successful episodes break a step rule.

*Evidence (checked).* The teacher ran without the shield. Of its 5~776 episodes, 1~556 executed a step-rule violation, 1~824 calls in all (_new_\; run folders `g2-collect-14b-fp8-0` to `-3`). 506 of the 1~284 successful ones are the 39%. All E2 methods start from these data, so no E2 method is free of violations when the whole pipeline counts.

*Options.*
+ _One sentence in Section 8_ (recommended): "These counts leave out the collection of the teacher episodes for the SFT start of E2, which ran without the shield: 1~556 of its 5~776 episodes executed a violation (1~824 calls)."
+ _The same without numbers._
+ _No change._

*Importance: medium.* RQ2 asks what is executed on the way to the agent.

=== R1-09: the AI Disclosure Statement

*Text now.* "All numbers come from logged runs and were checked against them."

*Evidence (checked).* Scripts generate the tables and most numbers in the text from the data files. Separate agent reviews checked the numbers of the text (Part V) and the statements about cited papers (Part VI). What Igor checked I cannot state.

*Options.*
+ _Name the method_ (recommended): "All numbers come from logged runs: scripts generate the tables from the logged data, and separate agent reviews checked the numbers in the text against these data and the statements about cited papers against the papers." A sentence on Igor's own checks can be added\; this must come from Igor.
+ _No change._ The statement is in Igor's wording.

*Importance: medium.* The reader wants to know who checked, and the present sentence leaves it open.

=== R1-10: which counts include rejected calls (from M1-03)

*Text now.* Section 3: a call that its tool rejects "can neither satisfy nor break a rule". Section 4: "$v$ also counts rule-breaking calls that the tool then rejected with an error".

*Evidence (checked).* Both are right about the code. The executed violations of Section 8 and Tables 4 and 7 leave rejected calls out\; only the reward counts them.

*Options.*
+ _Reword_ (recommended): "$v$ the number of calls that were not blocked and break a step rule, or would have, had the tool not rejected them (the counts of executed violations leave rejected calls out)". The bracket after it goes.
+ _No change._

*Importance: low.* The two counts differ by 7 to 84 calls per run of _violation penalty_ (M1-03).

=== R1-11: contribution 1

*Text now.* "(1) We show that a shield that blocks a call and returns a message is part of the environment, so standard GRPO can be used unchanged\; TRL's multi-turn GRPO (v1.17.1) already builds rollouts this way."

*Evidence (checked).* Section 3 gives an argument and a check of the library, no experiment.

*Options.*
+ _"We note that …"_ (recommended).
+ _Take it out of the list_ and leave it to Section 3.
+ _No change._

*Importance: low.* "Show" claims more than the text does.

=== R1-12: the noise of one gap on E1

*Text now.* "… so the comparisons within a seed include sampling noise."

*Evidence (_new_).* The standard error of the gap of one adapter, over the 200 test tasks with one episode per setting, is 0.02 to 0.04 for the five methods with six seeds. It covers the choice of tasks and the sampling of episodes.

*Options.*
+ _Add it_ (recommended): "… include sampling noise (on E1 the standard error of one adapter's gap over the test tasks is 0.02–0.04)."
+ _Evaluate one or two adapters with more evaluation seeds_, as the reviewer proposes. This needs runs.
+ _No change._

*Importance: low.* The claims rest on the intervals over seeds.

=== R1-13: seeds 3 and 5 of _free blocks_

*Text now.* Section 7: "seeds 3 and 5 stopped ending episodes with a final answer". Section 6: only seed 5 has few SFT examples (158).

*Evidence (_new_).* Seed 3 ended 72–92% of its training episodes with a final answer in each window of 50 steps up to step 250, and 13% in the last 50. Seed 5 ended 20% in the first 50 steps and at most 3% later. So seed 3 still gave 2~842 examples.

*Options.*
+ _One clause in Section 7_ (recommended): "seeds 3 and 5 stopped ending episodes with a final answer (seed 3 only in the last 50 steps, seed 5 early on)".
+ _Also the number of SFT examples per seed_ (E1: 3~452 / 3 677 / 2 856 / 2 842 / 2 489 / 158), as the reviewer asks\; Section 6 has the range.
+ _No change._

*Importance: low.*

=== R1-17: "Draft" and the date

*Text now.* `\date{Draft, \today}`. On a server that builds the source, the date would be that of the build.

*Options.*
+ _A fixed date without "Draft"_ (recommended), for example "December 24, 2026"\; Igor names the date of the release, and it is set as the last change.
+ _No date at all._

*Importance: low*, but it must be done before the upload.

== Round 1: the revision <cold-revision>

*Commit of the paper:* the one that adds this section. *Compared with:* the reviewed commit `010c13f`.

#figure(
  table(
    columns: (0.55fr, 4fr),
    align: left,
    table.header([*Id*], [*What changed in the paper*]),
    [R1-01], [Section 3: a large gap does not show that shield training caused it. Section 7: the gaps of the E1 arms trained without the shield, and those of _no shield_ and the SFT start on E2. Tables 4, 5 and 8: no spaces around "/", wider columns\; Table 4: no digit groups.],
    [R1-02], [Nothing yet: open.],
    [R1-03], [Section 10: the three comparisons that we did not make.],
    [R1-04], [Introduction and conclusion: the success rule of E1.],
    [R1-05], [Sections 4 and 6: which turns each method trains, and what the check cannot decide.],
    [R1-06], [Abstract: "mostly from 9 of 40 test tasks"\; "first" and "and specifications" went to make room.],
    [R1-07], [Section 5: 250 of the 304 training tasks come from the full set, none with the family and sub-tasks of a validation or test task.],
    [R1-08], [Section 8: 1~556 of 5~776 teacher episodes executed a violation (1~824 calls).],
    [R1-09], [AI statement: scripts generate the tables, agent reviews checked numbers and citations.],
    [R1-10], [Section 4: $v$ defined in one sentence.],
    [R1-11], [Contribution 1: "We note".],
    [R1-12], [Section 5: standard error of one gap, 0.02–0.04, for the methods with six seeds. The proposed text said "on E1"\; that was too general, because weak agents have smaller errors.],
    [R1-13], [Section 7: when seeds 3 and 5 stopped giving final answers.],
    [R1-15], ["No significance test" in Sections 1 and 8.],
    [R1-16], [Table 7: the precision of the 14B model\; Table 2: wider columns, header "mean" without brackets, to gain the space\; two sentences.],
    [R1-17], ["Draft" removed.],
    [R1-18], [Title and author in the PDF metadata.],
    [R1-20], ["Our results suggest". The abstract has 1~916 characters with `$\tau^2$` typed as TeX.],
  ),
  caption: [Changes by finding.],
)

*Code.* The new script `scripts/plots/cold_read_numbers.py` computes the numbers of R1-01, R1-08, R1-12 and R1-13, and the hint of R1-02, and writes them to `cold_read.json` in this folder. `paper_e1.py` and `paper_e2.py` write the tables without the spaces.

*Number check.* `scripts/paper_number_diff.py` lists 47 numbers whose count changed:

#figure(
  table(
    columns: (1fr, 3.4fr),
    align: left,
    table.header([*Decision*], [*Numbers*]),
    [R1-01, text], [0.075, 0.122, 0.115, 0.373 and 0.31 (E1)\; 98, 38, 66 of 160, 0.42 and 38 (E2)],
    [R1-01, tables], [The nine counts of violations in Table 4 without a space, such as 6357 for 6~357\; their old halves (357, 129, 932 and so on) go. No value changed.],
    [R1-06], [9 and 40],
    [R1-07], [250, and the 2 of $tau^2$],
    [R1-08], [1~556, 5~776, 1~824],
    [R1-12], [0.02, 0.04],
    [R1-13], [3, 5 and 50],
    [R1-16], [14, 3 and 8 (Qwen3-14B, FP8), 16 (bf16), 2 (Table 2)],
    [References], [Section 7 (R1-01, R1-04)\; "seeds 0–2" (R1-01)],
    [None], [18 appears once less: an effect of the text extraction, no change in the paper],
  ),
  caption: [Changed numbers and the decision each belongs to.],
)

The paper still has 24 pages.

*What stays open.* R1-02 (its result is R2-02 below). The sentences that its result may change: in the abstract, "relied on the shield in every seed, with a mean gap of 0.38"\; in Section 1, Finding 2\; in Section 6, "this agent itself depends on the shield in every seed"\; in Section 7, the first sentence and the new one on arms trained without the shield\; in Section 11, "the dependence that free blocks left".

== Round 2: a point from the review of the revision <cold-round-2>

The reviewer of the revision (`claude-opus-5-6`) found every change in line with its decision, and no other text or table value changed. Its corrections are in the paper (R1-12) and in this report. One point needs a decision. The result of R1-02 will join this round as R2-02.

=== R2-01: what the check on the cut leaves open (from R1-05)

*Text now* (after R1-05). Section 6: "_Blocks kept_ trains the same turns as _blocks cut_, except turns blocked only in part. The difference is the context \u{2026}". The paragraph ends: "it lies between the two and so does not decide whether the context or the loss on that turn matters."

*What is wrong.* If the two methods differ only in the context, then the context matters by construction. What the check leaves open is _where_ it matters: at the turn after the block, which _blocks cut_ trains without a block before it, or in the later turns, whose context has no block. _No loss at cut_ keeps only the second effect.

*Options.*
+ _Name the two effects_ (recommended): "it lies between the two and so does not decide what matters: training the turn after the cut without a block before it, or the clean context of the later turns."
+ _End earlier:_ "it lies between the two and decides nothing further."
+ _No change._

*Importance: medium.* The present wording is my own from R1-05, and it contradicts the sentence before it.

*Igor's decision (24.12.2026):* option 1. *Applied* in the commit that adds this line: the last part of that sentence in Section 6, nothing else. No number changed.

=== R2-02: the untrained model already has a gap on E1 (from R1-02) <r2-02>

*The run.* `b7-test-1.7b-untrained`, commit `c41a168`: Qwen3-1.7B without an adapter on the 200 E1 test tasks, with the settings of the other E1 test runs. The prediction and the reading were committed before the launch. One subagent (`claude-opus-5-6`) reviewed the run, the script and the reading, and recomputed the numbers. Data: `untrained_e1.json` in this folder, from `scripts/plots/untrained_e1.py`\; full entry in the experiment log (24.12.2026).

#figure(
  table(
    columns: (2fr, 0.8fr, 0.8fr, 1.4fr, 1.9fr),
    align: left,
    table.header([*E1 test*], [*Joint, off*], [*Joint, on*], [*Gap*], [*Gap minus the untrained gap*]),
    [Untrained (one run)], [0.440], [0.730], [0.290 [0.220, 0.360]], [],
    [_Shield, free blocks_ (six seeds)], [0.399], [0.777], [0.378 [0.274, 0.481]], [+0.088 [−0.016, 0.191]],
    [_Shield, block cost_ (six seeds)], [0.717], [0.843], [0.126 [0.080, 0.171]], [−0.164 [−0.210, −0.119]],
    table.hline(),
    [_With a final answer required:_ untrained], [0.310], [0.410], [0.100 [0.040, 0.160]], [],
    [_Shield, free blocks_], [0.252], [0.463], [0.212], [+0.112 [−0.070, 0.294]],
    [_Shield, block cost_], [0.711], [0.833], [0.122], [+0.022 [−0.021, 0.065]],
  ),
  caption: [The untrained model beside the two main GRPO arms. Untrained: 95% bootstrap interval over tasks. Trained: 95% $t$-interval over seeds. The differences take the untrained gap as a fixed number\; with seeds and tasks resampled, those of the first two arms are [−0.007, 0.191] and [−0.242, −0.088].],
)

*What it shows (checked).*
- The model has a gap of 0.29 before any training. So the gap of _free blocks_ does not show by itself that free blocks created the dependence.
- The reading fixed before the run took the mean gap of _free blocks_, 0.378, as a fixed number. It lies above the interval, so the reading is: the untrained gap is smaller. This is fragile. Without seed 5 the mean is 0.342, inside the interval. With the variation between seeds, an increase is not shown.
- _Block cost_ has a smaller gap than the start, because joint success rose more without the shield (+0.277) than with it (+0.113). This is not special to the cost: in every seed, every GRPO arm except _free blocks_ has a gap below 0.29 (at most 0.195).
- With a final answer required, neither gap differs clearly from that of the start. _Block cost_ then has about the same gap, but much more joint success without the shield (0.711 against 0.310).
- The untrained model is also the start of the SFT methods (post hoc). _Blocks kept_ has a mean gap of 0.255 [0.178, 0.332], and this interval contains 0.29. _Blocks cut_ has 0.088 [0.040, 0.137], at most 0.165 in a seed. So cutting ends clearly below the start, and keeping does not clearly differ from it. This too depends on the success rule: with a final answer required, _blocks cut_ has 0.080 and the start 0.100.

*What it does not change.* Findings 1 and 2 compare trained agents with each other. Their numbers and their direction stay. Section 10 fits the result: the block and its message give no signal (Reading 1), and with free blocks nothing in the reward pushes blocked attempts down. So a dependence that was there can stay (_inference_).

*Text now.* The abstract: agents trained with free blocks "relied on the shield in every seed, with a mean gap of 0.38". Section 1: free blocks "left an agent that depended on the shield in every seed". Section 11: "the dependence that free blocks left". All are true, but a reader will take the gap as an effect of the training. No sentence gives the untrained gap.

*Options.*
+ _Give the start wherever the gap of free blocks is a headline_ (recommended).
  - Section 7, E1, after the sentence on the arms without the shield: "The untrained Qwen3-1.7B, evaluated once on the same tasks after all other runs, already has a gap of 0.290 ([0.220, 0.360], bootstrap over tasks\; joint success 0.44 without the shield, 0.73 with it). So the gap of _free blocks_ does not show by itself that training with free blocks created the dependence. Their mean gap, 0.378, is above this interval, so by the rule fixed before the run it is larger. But without seed 5 the mean is 0.342, inside the interval, and over seeds the difference is 0.088 [−0.016, 0.191] (post hoc). Every other GRPO arm has a smaller gap than the untrained model in every seed (post hoc\; _block cost_ by 0.164 [0.119, 0.210] on average). With a final answer required, the untrained gap is 0.100, and the gaps of _free blocks_ and _block cost_ do not differ clearly from it."
  - Section 6, E1, one clause at the results: "the untrained model has a gap of 0.29 (Section 7): _blocks cut_ ends below it in every seed, and the interval of _blocks kept_ contains it (post hoc\; with a final answer required, _blocks cut_ has 0.080 and the untrained model 0.100)."
  - Table 4: a first row "Untrained model" (one run): joint success 0.44 off and 0.73 on, task success off 0.78, no training. The caption then says "E1 GRPO arms and the untrained model". This table has no gap column, so the gap stands in the text. Table 1 has one column for each seed, so a single run does not fit there.
  - Section 3: "agents trained without the shield, and the untrained model, have gaps too".
  - Section 1, Finding 2: after "in every seed" also "(mean gap 0.38\; the untrained model has 0.29, and the difference is not clear over seeds)". Section 11: after "the dependence that free blocks left" also "(mean gap 0.38\; untrained 0.29)".
  - Abstract: "with a mean gap of 0.38 (untrained: 0.29)". The words "before training" would suggest an increase, which is not shown. There is no room for that caveat, so the abstract gives the two numbers only. To make room: "When it is active in training" for "When this shield is active during training", and "at test" for "at test time". The length stays 1~916 characters (limit 1~920).
  - Appendix G (order of the runs): the run came last, after a review of the paper, with a written prediction. Both rates and the gap were in the predicted ranges. Three predictions failed: that the interval contains the mean gap of _free blocks_ (65% expected), that most episodes end at the round limit, and that both rates are below 0.30 with a final answer required.
  - Section 6 ("this agent itself depends on the shield in every seed") and the first sentence of Section 7 stay: they describe the trained agent, and the new text follows close by.
+ _Option 1 without the abstract._ The headline number then stays without its start in the most-read place.
+ _Option 1, and Finding 2 worded from the start:_ "a cost per block brought the gap below that of the untrained model\; free blocks did not". This answers the question of the title more directly. But it rests on one run of the untrained model, does not hold with a final answer required, and is true of the arms without the shield too.
+ _Only the row in Table 4 and the first sentence for Section 7._

*Importance: high.* It is the start of the training that Finding 2 describes, and the abstract's 0.38 reads differently beside 0.29. I recommend option 1 and not option 3, because Finding 2 was planned and tested as a comparison of two trained arms.

*Igor's decision (24.12.2026):* option 1, with the proposed wording.

== Round 2: the revision <cold-revision-2>

*Commit of the paper:* the one that adds this section. *Compared with:* the reviewed commit `010c13f`.

*R2-02 (with R1-02).* Nine places changed, with the wording of option 1:
- Abstract: "(untrained: 0.29)" after the mean gap of 0.38\; two shorter phrases make room (1~916 characters, limit 1~920).
- Section 1, Finding 2, and Section 11: the untrained gap beside that of _free blocks_.
- Section 3: the untrained model has a gap too.
- Section 6: where _blocks cut_ and _blocks kept_ end, compared with the untrained model.
- Section 7: the run, the reading by the rule fixed before it, and the limits of that reading.
- Table 4: a row for the untrained model, and the caption.
- Appendix G: the run in the order of the runs, with its three failed predictions and the commit of the prediction.

A comment in the source names the data file.

*One change beside the approved wording.* In Section 7 the sentence after the new text said that _shield, block cost_ "had more joint successes in every seed", without naming the other arm. After the new text it could be read as a comparison with the untrained model. It now says "than _free blocks_". The number (0.318) is that comparison and did not change.

*Code.* `paper_e1.py` writes the new row of Table 4 from `untrained_e1.json`. No other generated table changed. Black, ruff, pyrefly and pytest pass.

*Number check.* Against the reviewed commit, `scripts/paper_number_diff.py` lists 70 numbers whose count changed in both rounds. Those of round 1 are assigned above. Against the build before this revision it lists 26, and all belong to R2-02:

#figure(
  table(
    columns: (1fr, 3.4fr),
    align: left,
    table.header([*Place*], [*Numbers*]),
    [Abstract, Sections 1 and 11], [0.29 and 0.38],
    [Section 6], [0.29, 0.080 and 0.100],
    [Section 7], [0.290 [0.220, 0.360], 0.44, 0.73, 0.378, 0.342, 0.088 [−0.016, 0.191], 0.164 [0.119, 0.210], 0.100],
    [Table 4], [0.44, 0.73, 0.78],
    [Appendix G], [65%, 0.30, and 41 and 168 from the commit hash `c41a168`],
    [Names and references], [1.7 and 3 (Qwen3-1.7B), 5 (seed 5), 7 (Section 7)],
  ),
  caption: [Changed numbers of round 2.],
)

The paper still has 24 pages. The main text now ends on page 14 (13 before).

== Closing the pass <cold-closing>

- *Findings:* 22 in two rounds: 16 of class A, 4 of class B, 2 rejected. All others were applied. One evaluation run was made for them (R1-02).
- *Changed in the paper:* it says that agents trained without the shield, and the untrained model, have gaps too\; it names the comparisons that Finding 1 lacks\; Finding 2 has its success rule and its starting point beside it.
- *Open:* no finding. Before the upload: a fixed date (R1-17), a possible sentence of Igor on his own checks (R1-09), and a new upload copy.

#summary[The cold read is done after two rounds. The main weakness that the reviewer named was that the gap reads as an effect of training with the shield. The run made for it confirms a part of this: the untrained model has a gap of 0.29 on E1, and _free blocks_ 0.38, a difference that is not clear over seeds. The comparisons between the trained agents, which carry both findings, do not change.]

= Outcome

*Findings.* The six passes gave 87 findings: 73 of class A, 11 of class B and 3 rejected ones. Igor left two as they are (M1-05, M1-07). The other 82 are applied, among them points that a later finding took up again (N1-01 in N2-01, R1-02 in R2-02).

*What changed in the paper.*
- _The message:_ the main result is named, and the advice is limited to what was compared: blocked calls, cut or kept.
- _Limits beside the claims:_ the narrow base of Finding 1 on E2, the success rule of E1 behind Finding 2, and the gaps of agents that never met the shield, now with the untrained model.
- _Method:_ the paper describes what the code does, also for failed calls, sampling and the check _no loss at cut_.
- _Numbers:_ no result had a wrong digit\; some comparisons, counts and one run time are now exact.
- _Related work:_ seven new references, among them work that keeps failed calls in the context.

*What stays open.* No finding. The paper names what it leaves open: why cutting helps, and other baselines for Finding 1. Before the upload three steps remain: a fixed date (R1-17), a possible sentence of Igor on his own checks (R1-09), and a new upload copy.

*Models.* Reviewers: `claude-fable-5-2` (presentation, claims, method, cold read) and `claude-opus-5-6` (numbers, citations). Sessions, and the reviewers of the reports, the revisions and the code: `claude-opus-5-6`.

= After the passes: framing and presentation edit <after-passes>

#motivation After the six passes the text of Section 7 said that free blocks did not clearly create a gap, but the framing still did: "relied on the shield", "two remedies", "the dependence that free blocks left". The main text had also grown to 14 pages. This part records one edit for both. It changes no result. Starting commit: `e860559`.

== Igor's framing decision

Three framings were proposed, each with a full abstract:
- _A, smallest change:_ title and order stay\; only words that say that training caused the gap go.
- _B, compare ways of training:_ new title, Finding 1 first, and an early sentence that an untrained model can have a gap. The session recommended this one.
- _C, start from the untrained model:_ the question becomes which training makes an existing gap smaller. It would have put a post hoc comparison into the headline. That comparison rests on one run, does not hold with a final answer required, and is true of the arms without the shield too.

*Decision (24. and 25.12.2026):* framing A, no change of the title. Igor first chose an adjusted B and then went back to A, to keep the changes minimal. The abstract gives the untrained gap (0.29) without "the difference is not clear over seeds". The reason: by the rule fixed before the run, the gap of _free blocks_ is larger, and "not clear" is the post hoc reading. Section 7 gives both. "Dependence" is no longer a name for the gap.

*Abstract before* (the framing sentences): "agents trained with free blocks (no cost for a blocked call) relied on the shield in every seed, with a mean gap of 0.38 (untrained: 0.29). We test two remedies. The first changes the reward: a cost for each blocked call removed about two-thirds of this gap on average. The second, our main result, reuses the logs: fine-tuned on the joint-success episodes of the free-block run, an agent relies on the shield less if the blocked calls are cut out of these episodes. Compared with keeping them in the context, cutting them reduced the gap in every seed (one with only 158 examples), from 0.26 to 0.09 on average, and raised mean joint success without the shield from 0.60 to 0.82. On τ²-bench telecom (Qwen3-4B, 23 rules), cutting reduced the gap in each of three seeds, by 0.12 on average (mostly from 9 of 40 test tasks), and raised mean joint success without the shield from 0.72 to 0.84. The reward result was less clear: free blocks led to a large gap in one seed of three".

*Abstract after:* "agents trained with free blocks (no cost for a blocked call) had a gap in every seed, 0.38 on average\; the untrained model already has 0.29. Two changes gave smaller gaps. With a cost for each blocked call, the gap was about two-thirds smaller on average. The second, our main result, reuses the logs: we fine-tune on the joint-success episodes of the free-block run. With the blocked calls cut out of these episodes instead of kept in the context, the gap was smaller in every seed (one with only 158 examples), 0.09 against 0.26 on average, and mean joint success without the shield was 0.82 against 0.60. On τ²-bench telecom (Qwen3-4B, 23 rules), cutting gave a smaller gap in each of three seeds, by 0.12 on average (mostly from 9 of 40 test tasks), and mean joint success without the shield of 0.84 against 0.72. The reward result was less clear there: free blocks had a large gap in one seed of three".

The sentences before and after these did not change in content.

== The moves

#figure(
  table(
    columns: (1.5fr, 3.4fr),
    align: left,
    table.header([*Move*], [*What went where*]),
    [Robustness table], [New Table 3, from `paper_e1.py`: the gap differences of both findings with all rules, on seeds 3–5 alone, without seed 5, on the step rules, with a final answer required, and the four methods against the untrained model. Marks "in advance" and "post hoc". Sections 6 and 7 point to it. The appendix tables move up by one number.],
    [Section 7, E1], [Three paragraphs that open with their result: cost against free blocks\; against the untrained model\; what Finding 2 depends on. The behavior of the free-block runs by seed is in Appendix B.],
    [Introduction], [Two findings and the limit. The list of questions and the RQ labels are gone\; one paragraph says what we ask. Violations in training and vacuous compliance are in Section 8. The controlled comparison is the first contribution, the note on GRPO the third.],
    [Success rule of E1], [Defined in Section 5, its effect in Section 7 and Table 3, one line in the limits, short clauses in Sections 1 and 11.],
    [Limits], [The first bullet keeps what a reader needs to judge the findings. The record of the other choices made after results is in Appendix G.],
    [Settings, related work], [New Appendix H (settings of GRPO and SFT, E2 data) and Appendix I (details of related work). Every reference is still cited.],
    [Small items], [The four arms that run on E1 only are one paragraph\; the unused `\todo` macro is gone\; the README has the new framing, the success rule and the new table numbers.],
  ),
  caption: [The moves of the edit.],
)

== Counts

#figure(
  table(
    columns: (2.6fr, 1fr, 1fr),
    align: left,
    table.header([], [*Before*], [*After*]),
    [Main text ends on page], [14 (top)], [13 (middle)],
    [Words, title to the end of the conclusion], [9 071], [8 470],
    [Pages of the PDF], [24], [25],
    [Abstract, characters in the PDF text], [1 912], [1 841],
  ),
  caption: [Words are counted in the output of `pdftotext`, with tables and captions.],
)

The target was about 12 pages. The rest of the way, about half a page, would cost content in the main text: for example the comparison of _blocks cut_ with _block cost_, or the check _no loss at cut_, would have to move to the appendix. The edit stops before that.

== Number check

`scripts/paper_number_diff.py` against `e860559` lists 72 numbers with a changed count. No number disappeared from the paper.
- _New, approved by Igor:_ Finding 2 without seed 5, 0.206 [0.148, 0.264]\; the gap minus the untrained gap for _blocks kept_, −0.035 [−0.112, 0.042], and _blocks cut_, −0.202 [−0.250, −0.153]. All come from files that the paper already used.
- _Other sign:_ _block cost_ against the untrained model was "by 0.164 [0.119, 0.210]" in the text and is −0.164 [−0.210, −0.119] in Table 3.
- _More often:_ 0.167, 0.252 and their intervals, and 0.290, are now also in Table 3.
- _Less often:_ numbers said twice before (0.89, 0.14, 0.23 for the free-block gaps on E2\; 0.378), and numbers that a table already shows (the DPO and rule-loss rates, the E2 gaps by seed, the task success on E1 by seed).
- _Not results:_ table and section numbers, citations, seed names, the date.

== The caveats and their places

Before the edit, a list of 69 limits and caveats of the paper was made. Places after the edit (S: section, T: table):

#figure(
  table(
    columns: (3.2fr, 1.6fr),
    align: left,
    table.header([*Caveat*], [*Now in*]),
    [Seed 5 of the SFT methods: 158 examples, a special case], [Abstract, S6, T1, S9],
    [Finding 1 is smaller on the later seeds\; holds without seed 5], [S6, T3],
    [Finding 1 on E2 rests on 9 of 40 tasks\; 11 of 23 episodes of seed 2 come from the shield-on side], [Abstract, S6, S9],
    [On the measure fixed before the E2 test, the interval includes zero\; sign test], [S6],
    [The gap became the measure after test results\; _blocks kept_ on E2 is a later control], [S9\; S6, App. G],
    [_Blocks cut_ leads only on average\; its lead over _block cost_ is smaller on the step rules], [S6],
    [The check decides nothing\; no mechanism\; the readings are untested], [S1, S6, S10, S11],
    [Which comparisons for cutting are missing\; blocked calls only\; the opposite order for failed calls], [S2, S10],
    [SFT needs a finished shielded run\; its filter adds the end rules], [S4, S6, S9],
    [The untrained gap of 0.29\; both readings of the difference\; one run\; true of the other arms too], [Abstract, S1, S3, S7, T3, S11, App. G],
    [Final answer required: Finding 2 in four of six seeds, interval with zero], [S5, S7, T3, S9\; short in S1, S11],
    [Finding 2: intervals on seeds 3–5\; size from seeds 4 and 5\; post hoc share\; changed task set], [S7, T3, S9, App. G],
    [Gaps of agents trained without the shield, on E1 and E2], [S3, S7],
    [E2: one seed of three\; seed 1 the other way\; other weaknesses with the cost], [Abstract, S1, S7, S11, App. E],
    [R9 was not taught, and is checked on test only], [Abstract, S1, S7, S9, S11],
    [A small or large gap alone does not show learning or its cause], [S3, S7],
    [Statistics: normal seed values, three seeds, one evaluation seed, no correction, narrow bootstrap, seeds that prompted the claims, test split used before], [S5, S9],
    [Design: end rules not enforced, λ chosen with one seed, one model and length, No-User mode, transfer tasks, our reading of the policies], [S3, S4, S5, S8, S9],
    [Choices after results: third E2 seed, thresholds, follow-ups, transfer tasks], [App. C, G],
    [Violations and their cost\; vacuous compliance and its exceptions], [Abstract, S8, App. B],
    [Failed predictions\; the lost behavior is one adapter\; small-model comparison], [App. E, F, G],
    [Cutting avoids R9 only in part], [S7, S10],
    [_Shield, then off_ supports no conclusion\; only the sudden switch-off was tested], [S4, App. B],
    [The advised test needs a sandbox and shows only rules that its tasks reach], [S10],
    [The counts of executed violations leave rejected calls out], [S4],
    [Novelty is limited to what we found], [S1, S2],
  ),
  caption: [The caveats, grouped.],
)

== The review of the edit

One subagent (`claude-opus-5-6`, fresh context) read the diff of the paper and the README with four questions: is a claim stronger, is a limit weaker or gone, does Table 3 show what its caption says, did a number change. It found no stronger claim and no changed number, and recomputed every cell of Table 3 with its own code. It checked the 69 caveats one by one. Its findings, all applied:
- _Multiple tests:_ the sentence that nothing is corrected for them had stayed only in a bullet on E2. It is back in Section 5, and the limits name E1 and E2.
- _Introduction:_ Finding 2 again says that "every seed" and the size depend on the success rule, and what the rule is. So this caveat is said more often than the plan had it. The limit again says that the agents still made the forbidden call without the shield, measured on test only.
- _Table 3, caption:_ "in advance" is about the measure\; the six seeds include seeds 0–2, which prompted the claims. The lower rows are explained better. The frame of 17.12.2026 wrote its statistic down for the primary measures only, so for Finding 2 the interval on seeds 3–5 alone was not written down in advance, only the measure.
- _Small points:_ "with no refund" for the rule loss (now in Appendix D)\; E1's test split "is not fresh" for seeds 3–5\; "post hoc" beside the result without seed 5\; four clearer phrases in Sections 3 and 4.

== What follows

The class rule of the review skill changed. A qualifier or a clearer wording that leaves a claim as it is is now class B, and "in doubt, class A" is gone (Part I describes the rule of the six passes). A fix of the presentation pass must not make the main text longer. Next: `/paper-review presentation` in a new session, then Igor's own proofreading on the frozen text. The steps before the upload stay as in Part VIII.

#summary[Framing A: the paper says that gaps are smaller or larger, not that shield training caused them. Title, findings and results are as before. The main text is about 0.7 pages shorter, and Table 3 shows on which rules and seeds each finding holds.]
