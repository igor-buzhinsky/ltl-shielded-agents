#import "../template.typ": *
#show: report.with(
  title: [Review passes of the paper: findings, decisions and changes],
  subtitle: [The procedure of the reviews, one decision sheet for all findings, and one part for each pass],
  date: "23.12.2026",
)

#show figure: set block(breakable: true)

#howtoread
This report is the record of the review passes of the paper (`docs/paper/`) before its release. It answers: what did each independent reviewer find, what did Igor decide, and what changed in the paper?

*State: the presentation pass is done; the other passes have not run.* Part I gives the procedure, the decision sheet and the status of the passes. Parts II to VII get one section for each round of a pass. Part VIII will hold the outcome.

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
  ),
  caption: [All findings and their decisions. The detail of the P1 rows is in Part II.],
)

== Status of the passes

#figure(
  table(
    columns: (1.1fr, 0.7fr, 0.5fr, 0.8fr, 1.2fr, 1.7fr),
    align: left,
    table.header([*Pass*], [*Status*], [*Round*], [*Reviewed commit*], [*Models (reviewer\; session)*], [*Next step*]),
    [Presentation], [done], [1], [`176db2a`], [`claude-fable-5-2`\; `claude-opus-5-6`], [None. The pass is closed.],
    [Claims and statistics], [not started], [], [], [], [Start with `/paper-review claims`.],
    [Method and scripts], [not started], [], [], [], [After the claims pass.],
    [Numbers], [not started], [], [], [], [After the wording is settled.],
    [Citations and novelty], [not started], [], [], [], [After the wording is settled.],
    [Cold read and upload copy], [not started], [], [], [], [Last.],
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
