#import "../template.typ": *
#show: report.with(
  title: [B7: the paper rewritten around the two findings],
  subtitle: [What changed in the paper draft, the names, the numbers and their sources, the reviews, title drafts and open points],
  date: "20.12.2026",
)

#show figure: set block(breakable: true)

#howtoread
This report answers one question: what is in the rewritten paper (`docs/paper/main.tex`, built `main.pdf`), and does it follow the decisions of 17.12. and 20.12.2026? Part I lists the decisions and how each was carried out. Part II gives the name mapping. Part III shows how the numbers are produced and lists every number that changed. Part IV gives the reviews and what was adopted. Part V lists three title drafts. Part VI lists the open points for Igor.

Marks. *Fact*: taken from a data file or from the built PDF; the place is given. *Inference*: my reading. Orange boxes hold limits, grey boxes hold summaries. "Paper Table n" is a table of the paper; the other tables are this report's. No run was made in this session. Literature was not reread; the related work is unchanged.

#outline(depth: 2, indent: 1.5em)

= What changed and why

== The decisions and how they were carried out
#figure(
  table(
    columns: (1.1fr, 2.2fr),
    align: left,
    [*Decision (decision log)*], [*In the paper*],
    [Main claim, 17.12. and 20.12.], [The abstract, the introduction ("What we found"), Section 6 (Finding 1), Section 7 (Finding 2 and its E2 limit) and the conclusion follow the wording of the decision. The gap (joint success with the shield on minus off) and "needs the shield less" are defined once, in Section 3, Metrics. "Highest mean joint success without the shield" is one secondary paragraph in Section 6. Claim 2 says "about two-thirds on average (between about half and 86% by seed)" (point 1 of the plan, accepted). The limit stands in the same paragraph of the introduction and in the abstract. No mechanism appears in the claims; Section 10 gives two readings, marked as untested.],
    [Six E1 seeds, seed-5 caveat], [Finding 1 on E1 gives the six-seed paired interval 0.167 [0.094, 0.239] next to "each of six seeds". The seed-5 caveat (158 examples) stands in the abstract, the introduction, Section 6, the caption of Table 1 and the limits. Paper Tables 4 and 5 have a "Seeds" column with rows for seeds 0–2 and 3–5.],
    [S1-nofix as a check], [Section 6, "A check": its gap lies between the two SFT methods; by the rule fixed in advance this is "between, not decided"; it separates neither the target nor the context; it "supports no mechanism". In Section 10 it is named as separating neither reading.],
    [E2 stays at three seeds], [Finding 1 on E2 gives the gaps per seed and the three-seed interval 0.121 [0.035, 0.206], which is new (computed by `paper_e2.py` from `test.json`).],
    [Structure (decision 2)], [Sections: 1 Introduction, 2 Related work, 3 Problem formulation, 4 Method, 5 Setup, 6 Finding 1, 7 Finding 2, 8 Further results, 9 Limits, 10 Discussion, 11 Conclusion. E2 test is the main split (paper Table 2). Section 5, "What was decided after seeing results", marks the habit thresholds, the S1-keep decision and R9, and Section 7 repeats "found on test" for R9.],
    [Length (decision 3), appendix option B], [Main text about 9.75 pages, title and abstract included; the references start at about 75% of page 10 (fact, built PDF, 19 pages in all; the old draft had 28). The appendix fills pages 13–19, about 6.5 pages, mostly tables. The run order, the group-by-group E2 comparisons and the full predictions are one paragraph each with a link to their reports.],
    [Research questions (decision 4)], [RQ1: dependence, including the cost per block (old RQ1 and RQ3). RQ2: violations in training and the cost in task success; sample efficiency is dropped and named as not measured. RQ3: methods without an RL reward (old RQ6). Vacuity is a "Check" (old RQ5). The small-against-large comparison (old RQ4) is in Appendix F.],
    [Names (decision 5)], [Names come from `scripts/plots/paper_names.py`; codes appear only in paper Table 3 (the mapping table) and in source comments. Rule ids R5 and R9 stay: R5 is called "undue payment request" in the text, and R9 is defined where it is used.],
    [Postponed (7, 8)], [The title is unchanged; the drafts are in Part V. There is no AI-use statement. The novelty search was not rerun. The search dates moved to a footnote.],
  ),
  caption: [The decisions of the decision log and where the paper follows them.],
)

== What was cut or moved
- *Moved to the appendix:*
  - all E1 tables (arms, methods without RL, McNemar tests) and the E1 figure;
  - the E2 validation, habit, rule and per-task tables;
  - the DPO and rule-loss analysis;
  - the refuel probe;
  - the small-against-large comparison;
  - the order of runs and the failed predictions.
- *Shortened to one sentence or one paragraph:*
  - the E1 arms with three seeds (hints, switch-off, violation penalty, the λ sweep);
  - E2 "no shield";
  - the end-rule share (step filter);
  - the early/late SFT follow-ups.
- *Removed:*
  - the E1 statement "A3's lowest seed is above A2's highest". With six seeds it no longer holds: A3 seed 5 has 0.595, A2 seed 3 has 0.610 (fact, `b7_frame.json`).
  - the E2 group-by-group training comparisons, except one sentence (seed 0 training success under the cost).
- *New:*
  - paper Table 1 (E1, six seeds, per seed, with intervals and contrasts);
  - the gap column of paper Table 2;
  - the "A check" paragraph;
  - the seed-5 paragraph;
  - the Limits section;
  - the discussion readings.
- *A finding that the old text did not state:* on the step rules alone, "SFT, blocks cut" is clearly behind "shield, block cost" in seed 5 (5 : 46 tasks, $p < 0.0001$, `b7_data.json`, `tests_step`). This is the 158-example run. The paper states it in Section 6.

#summary[The paper now has the structure, claims and names that Igor decided; its length is at the upper end of 8–9 pages (open point 1). The main text is about 9.75 pages; the appendix, mostly tables, about 6.5. The abstract has 1 694 characters as plain text (arXiv limit 1 920). The title and the AI-use statement are left for Igor.]

= Names

#figure(
  table(
    columns: (0.8fr, 1.4fr, 2.6fr),
    align: left,
    [*Code (reports)*], [*Name (paper)*], [*What was done*],
    [A0], [No shield], [GRPO, shield off, reward = success],
    [A1], [Compliance reward], [GRPO, shield off, reward = success + compliance],
    [A2], [Shield, free blocks], [GRPO, shield on, reward = success],
    [A3], [Shield, block cost], [GRPO, shield on, reward = success − 1 per block],
    [A4], [Shield, block cost, hints], [as A3; the block message lists the allowed next calls],
    [A5], [Shield, then off], [A3 for 150 of 300 steps, then shield off; cost 1 per block or executed violation throughout],
    [A6], [Violation penalty], [GRPO, shield off, reward = success − 1 per violation],
    [S1-splice], [SFT, blocks cut], [SFT on A2's joint-success episodes, blocked calls cut out],
    [S1-keep], [SFT, blocks kept], [same episodes, blocked calls and block messages kept, no loss on their turns],
    [S1-nofix], [SFT, blocks cut, no loss at cut], [as S1-splice; no loss on the turns that took a blocked turn's place],
    [S2], [DPO on block pairs], [DPO, blocked turn rejected, next clean turn chosen],
    [S3], [Rule loss], [loss on the probability that no call breaks a step rule],
    [R5], [undue payment request], [request payment only of an overdue bill],
    [R9], [resume after contract end], [never resume a line whose contract has ended],
  ),
  caption: [The mapping (`scripts/plots/paper_names.py`; the last column is shortened from paper Table 3). The follow-ups have names built from these (for example "SFT, blocks cut, step filter").],
)

#summary[Each code has one descriptive name. The text of the last column is shortened from paper Table 3.]

The names say what was done, not what it is thought to cause (report 25, V.e). The command line and the reports keep the codes, and the README gives both.

= Numbers

== How they are produced
- *Tables:* every table is generated by `scripts/plots/paper_e1.py` or `paper_e2.py` from the data files below; commit `8806014`.
  - `paper_e1.py` checks that report 26's seeds 0–2 equal those of reports 5 and 6, and that `b7_frame.json` agrees with `b7_data.json` and report 26's `b4_data_test.json`.
  - The five E2 tables of the old draft are the same apart from the names (checked by mapping the names back to codes and comparing with the old files).
- *In-text numbers:* the new six-seed and three-seed summaries are LaTeX macros. The scripts write them into `docs/paper/tables/e1_numbers.tex` and `e2_numbers.tex`, and the text uses the macros, for example `\ci{eoPone}`. The other numbers in the text are copied from the generated tables, or from the old text, whose numbers had been reviewed against the data files before.
- *Old tables:* `e1_arms`, `e1_baselines` and `e1_tests` now have rows (or columns) for seeds 3–5. Their seed 0–2 values are unchanged. The rows of A2 and A3 inside the old baseline table are replaced by paper Table 1.

== Numbers that changed or were added
All facts. "Frame" = `reports/26-b7-e1-seeds/b7_frame.json` (test unless "val"); "data" = `reports/26-b7-e1-seeds/b7_data.json`; "b4six" = report 26's `b4_data_test.json`; "test" = `reports/22-b6-test/test.json`.

#figure(
  table(
    columns: (1.9fr, 2.2fr, 1.2fr),
    align: (left, left, left),
    [*Number in the paper*], [*Value*], [*Source*],
    [E1 gap, SFT blocks kept − blocks cut (P1)], [0.167 [0.094, 0.239], 6/6; per seed 0.250, 0.255, 0.110, 0.110, 0.160, 0.115], [frame P1],
    [the same, seeds 3–5 mean], [0.128], [frame P1, new],
    [the same, validation], [0.202 [0.126, 0.277], 6/6], [frame (val) P1],
    [the same, without seed 5 (description)], [0.177 [0.088, 0.266]], [computed from frame P1 by `paper_e1.py`],
    [E1 gap range, SFT blocks kept / blocks cut], [0.140–0.345 / 0.030–0.165; means 0.255 / 0.088], [frame],
    [E1 gap, no loss at cut], [0.168 [0.079, 0.258]], [frame],
    [E1 check D], [−0.003 [−0.076, 0.069]], [frame D],
    [E1 no loss at cut − blocks cut; blocks kept − no loss at cut], [0.080 [−0.001, 0.161]; 0.087 [0.005, 0.168]], [computed from frame by `paper_e1.py`],
    [E1 joint success off, six-seed means: blocks cut, block cost, blocks kept, free blocks], [0.818, 0.717, 0.603, 0.399], [frame],
    [E1 blocks cut − block cost, joint off], [0.101 [0.040, 0.162]; by task significant in seeds 0, 1, 3], [frame; data `tests`],
    [E1 blocks cut − block cost, step rules], [0.035 [−0.109, 0.179], 4/6; seed 5 5 : 46], [frame; data `tests_step`],
    [E1 gap, free blocks / block cost], [0.265–0.555 / 0.075–0.195], [frame],
    [E1 gap free − cost], [0.252 [0.126, 0.377]], [frame],
    [E1 share of the gap removed], [per seed 49–86% (test), mean 64% (0.645 [0.498, 0.792]); validation 45–97%, mean 75%], [computed from frame by `paper_e1.py`],
    [E1 joint off, block cost − free blocks (P2)], [0.318 [0.087, 0.548]; McNemar $p <= 0.0007$ per seed], [frame P2; b4six `tests`],
    [E1 free blocks seeds 4–5 off; calls per episode], [0.105, 0.135; seeds 3, 5: 14.3, 16.1 calls; seed 4: 3.7 calls, 152/200 episodes with a step violation], [b4six],
    [E1 SFT seed 5 examples], [158 (34 tasks); other seeds 2 489–3 677], [data `data.examples`],
    [E1 block cost early stops / task success, six seeds], [2–6.5% / 0.91–0.97 (free blocks 0–2.5% / 0.94–1.00)], [b4six],
    [E2 test gaps (episodes of 160): blocks kept, blocks cut, free blocks, block cost, no shield], [32/34/19; 10/21/−4; 143/22/36; 4/39/25; 98/38/66], [test (`e2_numbers.tex`)],
    [E2 P1 per seed and over three seeds], [0.138, 0.081, 0.144; 0.121 [0.035, 0.206]], [test (`e2_numbers.tex`)],
    [Abstract: violations executed in training], [661–6 357 per run with the shield off throughout (wording changed: "shield, then off", 460–836, is not counted)], [reports 5 (E1) and 20 (E2)],
  ),
  caption: [Numbers that are new or changed in the paper. P1, P2 and D are the contrasts fixed in report 26's frame: P1 = gap of SFT, blocks kept − gap of SFT, blocks cut; P2 = joint success without the shield, block cost − free blocks; D = gap of no loss at cut − mean of the gaps of blocks kept and blocks cut. The run folders behind each data file are listed in reports 26 (E1) and 22 (E2). All other E1 numbers (three-seed arms, follow-ups, DPO and rule loss) and all other E2 numbers are unchanged from the reviewed draft.],
)

#summary[Every new number comes from a data file through a script, and is listed here with its source.]

#failmodes[
- The six-seed intervals assume roughly normal seed values. The paper says so.
- The E2 three-seed interval uses $t_(0.975,2) = 4.303$, so it is wide; it excludes zero only because the three values are close.
- The README tables were typed from the generated tables. A script checked the means and gaps against the data files, but the README is not generated.
]

= Reviews

Three reviews by subagents with a fresh context. All findings were adopted, except one suggestion, which is noted.

== Code review of the scripts (before commit `8806014`)
No bugs; every recomputed number matched. Adopted: strict seed checks (`zip(..., strict=True)`, no silent `.get`), a check that `b7_frame.json` agrees with the data files, a fix for a value that would print as "−0.000", one naming pattern for the macros, and the label "ratio" for the share row. Not changed: the duplicate rounding helper in `paper_e2.py` (small; a shared module would only serve two scripts).

== Result review of the paper and the README
About 75 numbers recomputed from the data files; no wrong number. Findings and what was done:
+ *Error:* "their gaps (22 and 36) are not larger than those of shield, block cost (39 and 25)" was wrong for seed 2 (36 > 25). Now "close to" with both pairs and the bootstrap intervals.
+ "Dependence appeared in one seed of three" did not match the definition (dependence = gap, and seeds 1–2 have gaps 22 and 36). Now "a *large* dependence ... in one seed of three" in the abstract, introduction, Section 7, conclusion and README.
+ R9 sentence: "every rollout" → "(almost) every rollout" (the source says "all or almost all"); the abstract, introduction and README now say that R9 was found on, or checked only by, test tasks.
+ The share of the gap removed and "about two-thirds" were chosen after seeds 3–5, not in the frame: now marked in Section 5 and Section 7.
+ Abstract "runs without it executed 661–6 357": now "runs with the shield off throughout" (shield, then off: 460–836).
+ Appendix G: the failed predictions are for the means of seeds 3–5 (measured 0.128 and 0.422), and the P2 range also failed; now stated.
+ The appendix sentence on GRPO and the lost behaviour is now marked "Our reading, not tested".
+ "Part of the lead comes from the data filter" → "the lead is smaller on the step rules ...; the filter may explain part of it".
+ The split is now named in the abstract and the README; validation for the undue requests now cites report 21.
+ Task-success ranges now give their seeds and the "no shield" reference.
+ "Our main methods" is now defined (GRPO arms and the three SFT methods); the follow-up SFT, blocks cut + rule loss (0.88 on seeds 0–2) is named.

== Text review of the paper
All ten decisions checked: followed, or partly followed where noted below.
+ Adopted: the "(almost) every rollout" wording; the appendix mechanism marked as a reading; the six-seed interval added to the introduction; the gap defined once (Section 3), with "dependence" and "share" defined there; the sentence "a large gap means that the agent still proposes calls ..." removed; the free-block sentence in Section 4 corrected (a blocked call in a successful episode gets a positive advantage); RQ labels in the finding headings; "added after the validation results" for blocks kept on E2; "refuel loss" replaced by a description; "k of 3" replaced by the sign-test statement; "(a description)" → "(not planned in advance)"; the joint-success paragraph and Reading 1 split into shorter sentences; the repeated sample-efficiency sentence removed; Table 1's columns widened and the short labels explained.
+ *Not adopted:* cutting the lower half of Table 1 and the log-probability table. Report 24 lists the log-probability table among the four appendix items, and the contrast rows of Table 1 carry the in-text intervals.
+ *Length:* the text review counted about 9.6 pages for the main text and suggested cuts. After the review fixes it is about 9.75 pages. This is open point 1.

#summary[No review found a wrong number. One wrong comparison and several imprecise wordings were fixed; two suggested cuts were not made.]

= Title drafts

The title stays "Learning with the Shield On: Do LLM Agents Internalize Temporal-Logic Rules When Trained Under Runtime Enforcement?" until Igor decides (decision 7). Report 25 cautioned against a title that presents the two treatments as one remedy, and against "internalize", which the data support only for E1. Drafts that name the setting and the main finding:

+ *What Shielded Agents Learn from Their Blocked Calls: Cutting Them Out Before Imitation Reduces Shield Dependence*
+ *Training LLM Agents with a Temporal-Logic Shield in the Loop: Cut Blocked Calls Before Imitation, and a Block Cost Is Not Enough*
+ *Shield-in-the-Loop Training of Tool-Using LLM Agents: What the Agent Needs the Shield For* (neutral; the findings stay in the abstract)

*Inference.* Draft 1 states Finding 1 alone. Draft 2 states both findings, but "is not enough" reads as a general claim; the data show only one seed of three on E2 and R9. Draft 3 states no finding and fits any outcome.

= Open points for Igor

+ *Length.* The main text is about 9.75 pages, so the upper end of "about 8–9". The related work (about 1.3 pages) is unchanged, as the task asked. Trimming its wording (all citations kept) would bring the main text to about 9 pages. Should I do that?
+ *Title:* one of Part V, or another.
+ *AI-use statement:* postponed (decision 8); the draft is in report 24, Part IV.
+ *README Status and report list.* The task allowed changes to the README's results and findings only. So the README's "Status" still says that the main claim and structure are open, and its report list does not include reports 25–27. Should I update both?
+ *Two wordings narrower than the decision log.* Following the result review, the paper says "(almost) every rollout" instead of "every rollout", and "a large dependence ... in one seed of three" instead of "the dependence ... in one seed of three". Both make the decided claims match the data. Please confirm.
+ *A comment-free copy for arXiv* and the novelty search before release (decision 7) are still to do.

*Decision (added 20.12.2026).* Igor: trim the related work by about 200 words, with the cuts on the approaches least central to the findings, and update the README's Status section and report list, in two separate commits. Done: the related work went from 896 to 723 words with every citation kept, and the main text from about 9.75 to about 9.4 pages. The semantic and pseudo-semantic losses, LoCo-LMs, the formal-checker and step-level DPO papers, the runtime-enforcement systems other than ContrAgent, the reward-side approaches other than AgentLTL, and the shield extensions are each now a clause of a list. Carr et al.'s violation counts were dropped. The SiLR sentence now names the cost per block instead of the block message. AgentLTL, ContrAgent, PVST and SiLR kept their full descriptions, as did Huang and Ontañón.

*Decision (added 20.12.2026).* Igor chose the title "Shield-in-the-Loop Training of LLM Agents: Learning the Rules or Leaning on the Shield?". The part before the colon comes from draft 3 of Part V, without "Tool-Using"; the question comes from the variations proposed in chat. It is now the paper's title.

*Decision (added 20.12.2026).* Igor accepted the two narrowed wordings of open point 5: "(almost) every rollout" for R9, and "a large dependence ... in one seed of three" for the E2 limit. They replace the wording of the decision log of 17.12. and 20.12.2026 in the paper and the README.
