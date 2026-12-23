#import "../template.typ": *
#show: report.with(
  title: [Review passes of the paper: findings, decisions and changes],
  subtitle: [The procedure of the reviews, one decision sheet for all findings, and one part for each pass],
  date: "23.12.2026",
)

#show figure: set block(breakable: true)

#howtoread
This report is the record of the review passes of the paper (`docs/paper/`) before its release. It answers: what did each independent reviewer find, what did Igor decide, and what changed in the paper?

*It is a stub: no pass has run yet.* Part I gives the procedure, the decision sheet and the status of the passes. Parts II to VII get one section for each round of a pass. Part VIII will hold the outcome.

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

One row per finding, across all passes. Status: _waits for Igor_, _default_ (class B, will be applied), _applied_, _vetoed_, _rejected_, _open_ (with the id of the later finding that takes it up).

#figure(
  table(
    columns: (0.5fr, 0.4fr, 0.6fr, 2.4fr, 1.6fr, 0.8fr),
    align: left,
    table.header([*Id*], [*Class*], [*Importance*], [*Finding*], [*Igor's decision*], [*Status*]),
    table.cell(colspan: 6)[_No findings yet._],
  ),
  caption: [All findings and their decisions.],
)

== Status of the passes

#figure(
  table(
    columns: (1.1fr, 0.7fr, 0.5fr, 0.8fr, 1.2fr, 1.7fr),
    align: left,
    table.header([*Pass*], [*Status*], [*Round*], [*Reviewed commit*], [*Models (reviewer\; session)*], [*Next step*]),
    [Presentation], [not started], [], [], [], [Start with `/paper-review presentation`.],
    [Claims and statistics], [not started], [], [], [], [After the presentation pass.],
    [Method and scripts], [not started], [], [], [], [After the claims pass.],
    [Numbers], [not started], [], [], [], [After the wording is settled.],
    [Citations and novelty], [not started], [], [], [], [After the wording is settled.],
    [Cold read and upload copy], [not started], [], [], [], [Last.],
  ),
  caption: [Where each pass stands. Status is _not started_, _in progress_ or _done_. The reviewed commit of a pass is the same for all its rounds. A new session continues from the column "Next step".],
)

= Presentation

Not started.

= Claims and statistics

Not started.

= Method and scripts

Not started.

= Numbers

Not started.

= Citations and novelty

Not started.

= Cold read and upload copy

Not started.

= Outcome

To be written when the passes are done: what changed in the paper, what stays open, and the models that took part.
