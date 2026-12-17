#import "../template.typ": *
#show: report.with(
  title: [Independent review of the options in report 24],
  subtitle: [A check of the evidence behind the options, a judgement of the main-claim options, the added runs, the structure, the research questions, the names, the title and the AI-use statement, and a suggested order of decisions. Three statements of report 24 do not hold against the data files; the recommended main claim is worded so that one half cannot fail and the other half fails on the E2 test split. Nothing is decided here, and no run was started],
  date: "17.12.2026",
  author: "Prepared with Claude Code (Claude Fable 5.2), as a reviewer of work written in Claude Opus 5.5 sessions",
)

// Long tables may break across pages.
#show figure: set block(breakable: true)

#howtoread
This report answers one question: which of the options of report 24 (decisions 1–8) stand up to the data, and what should Igor ask for before deciding? Decisions 9–11 (the arXiv copy, adapters, W&B) are out of scope.

Order. Part I: my notes on the paper, written before I opened reports 23 and 24, unchanged. Part II: the evidence check as a table, errors first. Part III: the main claim. Part IV: added runs. Part V: structure, length, research questions, names, title. Part VI: the AI-use statement. Part VII: order of decisions. Part VIII: one page with a verdict for each decision.

Marks. *Fact*: the number is in a data file or a named report part, and the place is given. *Inference*: my reading. *Estimate*: computed from measured run times and the public prices of `docs/PLAN.md` 3.3, not measured. Blue boxes: the one idea to remember. Orange: limits. Red: errors. Grey: summaries.

Data files (short names used below): `b4_test` = `reports/5-b4-results/b4_data_test.json`, `b4_val` = `b4_data_val.json` in the same folder, `b5` = `reports/6-b5-baselines/b5_data.json`, `val` = `reports/21-b6-s1-splice/val.json`, `test` = `reports/22-b6-test/test.json`, `train` = `reports/20-b6-seed2/nine/train.json`. The runs and commits behind these files are listed in reports 5, 6, 20, 21, 22 and in the source comments of `docs/paper/main.tex`.

Reading level. Read in full for this review: `AGENTS.md`\; `docs/PLAN.md` Status, 1.1–1.3, 2.1–2.4, 3.3, B4–B7, 6, 8\; the last three log entries\; `docs/paper/main.tex` with its tables and figure\; reports 23 and 24\; `docs/REPORTS.md`. From PVST (arXiv 2610.19372v1) and SiLR (arXiv 2609.04629v1) I had specific sections read again from the arXiv HTML pages on 17.12.2026 by a fetch agent that returned quotations\; I did not read these two papers in full myself, and I rely on `docs/LITERATURE.md` for the rest. *Not checked:* anything in the bucket or in W&B\; the per-task E1 results (not in the data files)\; the code\; the group-by-group statements of the paper (`groups.json`)\; the paper's log-probability tables\; whether every review named in the log took place.

Names as in the paper: E1 (synthetic order desk, Qwen3-1.7B), E2 (τ²-bench telecom, Qwen3-4B), A0 (GRPO, no shield), A2 (shield, free blocks), A3 (shield, cost 1 per block), S1-splice and S1-keep (SFT on A2's joint-success episodes with the blocked calls cut out or kept), R5 (payment request only for an overdue bill), R9 (never resume a line whose contract has ended). "Off" and "on" mean the shield at evaluation time. "Gap" means joint success with the shield on minus joint success with it off, for one adapter.

#outline(depth: 2, indent: 1.5em)

= My notes, written before reading the options

== The notes
These notes were written after reading the plan, the log and the whole paper, and before opening reports 23 and 24. They are included unchanged from `notes-before.typ` (same folder). Their numbers were copied from the paper, before the check of Part II.

#block(inset: (left: 1em, right: 1em), stroke: (left: 1.5pt + greyframe))[
  #include "notes-before.typ"
]

== What changed in my view after the checks
- N2's count "nine of nine" was wrong in one place that I had not looked at: on E1 *validation*, S1-splice is behind A3 in seed 1 (Part II, row 2). On the three splits that the paper names it holds.
- The doubt at the end of the notes became the main point of Part III.
- N4 (R9) turned out to bear on the main claim directly: it is a case of dependence under a cost per block (Part III.2).

= The evidence check

== Statements that are wrong, inexact or incomplete
#motivation Report 24 says that its numbers are copied from the paper's tables. This part goes to the data files instead. Rows 1–7 are the problems\; the next section lists what is correct.

#figure(
  table(
    columns: (0.3fr, 2.2fr, 2.2fr, 0.8fr),
    align: (left, left, left, left),
    [*No.*], [*Statement in report 24*], [*What the data files show (fact)*], [*Result*],
    [1], [V.a, option 2 (the recommended claim): "when the attempts are penalized (A3) or cut out (S1-splice), it did not in any seed" (come to depend on the shield).],
    [`test`, shield off: A3 runs the R9 call in 24 of the 24 contract-end episodes in every seed (`with_r9_executed` 24 / 24 / 24)\; with the shield on the same call is blocked in 24 / 24 / 23 episodes (`with_r9_call`). S1-splice seed 1: 24 of 24 off, 24 blocked on. Gaps on test: A3 4 / 39 / 25, S1-splice 10 / 21 / −4, A2 143 / 22 / 36 (`table`). A3 seed 1 loses more than A2 seeds 1 and 2.],
    [*Wrong* on E2 test. Report 24 names R9 against option 1 only, and the seed-1 gap under "Against", but keeps the sentence.],
    [2], [Part I, key idea: "Only three claims hold in every seed on both environments: C2 (by construction), C5 (in direction) and C6."],
    [C5 (S1-splice above A3 and A2, off). `b5`, E1 validation, seed 1: S1-splice 0.88, A3 0.91. On E1 test, E2 validation and E2 test it holds in every seed. C6 holds in all twelve cells when read as a gap (row 9).],
    [*Incomplete*: holds on E1 test, not on E1 validation.],
    [3], [V.f: "With six seeds that all go the same way it gives p = 0.031 … So three more seeds turn a claim into a tested one only if all three new seeds agree".],
    [The arithmetic is right ($2 dot 2^(-6) = 0.031$). But the direction was chosen from the first three seeds, so they cannot count as evidence in a test of that direction. On the three new seeds alone a two-sided sign test gives $p >= 0.25$ again (one-sided 0.125).],
    [*Statistics do not support the conclusion* (Part IV.1).],
    [4], [V.f: "its 26–41 GPU-hours pass the 12-hour ask-first limit (in several jobs)".],
    [`AGENTS.md`: "cloud jobs over EUR 30 or 12 hours"\; PLAN 6.5: "any cloud job expected to cost more than EUR 30 or to run longer than 12 hours". The rule is per job\; the jobs of options 1–3 take 0.5–4.2 hours each.],
    [*Not supported* by the rule. Asking is still right: added runs are Igor's decision 6.],
    [5], [V.a, recommendation: the RL contrast points the same way "on E2, only in the count of training habits (0 of 3 against 1 of 3)".],
    [`val`: the gap is smaller for A3 than for A2 in every seed on E2 validation (A3 8 / 17 / 2, A2 140 / 28 / 25). On E2 test it is not (row 1). The paper's discussion says this\; the report's sentence does not.],
    [*Inexact* ("only").],
    [6], [V.a, option 2, Against: "in seed 2 A3 is slightly behind, 106 vs 124 and 109 vs 112".],
    [Numbers correct (`val`, `test`). 106 against 124 is 18 of 160 episodes (11 points)\; per task 4 : 7, $p = 0.55$ (`val`, `sign_tests`, `a3s2-a2s2-off`).],
    [Numbers *correct*, "slightly" fits only the test pair.],
    [7], [V.a, option 2: an agent "trained on its blocked attempts as they happened, free (A2) or kept in the imitated context (S1-keep)".],
    [Paper, Method: in S1-keep "turns with a blocked call get no loss". So S1-keep is not trained on a blocked attempt\; it sees it in the context. In A2 the blocked call is trained with the episode's advantage.],
    [*Inexact*: the two cases differ in what is trained (Part III.2).],
  ),
  caption: [Problems found in report 24. Quotations are from `reports/24-b7-paper/b7-paper.typ`.],
)

#warning[One error is in the paper, not in report 24, and report 24's section V.f builds on it. The paper says (Experimental setup, Statistics): "With three seeds, no test across seeds can be significant (a two-sided sign test gives $p >= 0.25$)". The part in parentheses is right\; the general statement is not. A paired t-test over the three seed differences of A3 − A2 on E1 test (0.25, 0.205, 0.185\; `b4_test`) gives $t = 11.1$, two degrees of freedom, $p = 0.008$, and a 95% interval of [0.13, 0.30] (my computation). Such a test assumes normal seed differences, which three seeds cannot check\; that is a reason to be careful with it, not a proof that no test exists. I did not edit the paper.]

== Statements that are correct
#figure(
  table(
    columns: (0.3fr, 2.4fr, 2.4fr),
    align: (left, left, left),
    [*No.*], [*Statement (V.a "Rests on" and "Against", V.f)*], [*Source and result*],
    [8], [Option 1: E1, A3 ahead of A2 off in every seed, $p < 0.0002$ each\; A3's lowest seed above A2's highest.], [`b4_test`: A3 0.69 / 0.78 / 0.715, A2 0.44 / 0.575 / 0.53\; tasks 55 : 5, 64 : 23, 61 : 24\; exact two-sided $p$ = 1e-11, 1.3e-5, 7.4e-5 (recomputed). *Correct.* Also on E1 validation (`b4_val`: 0.69 / 0.91 / 0.75 against 0.40 / 0.53 / 0.51). With the shield on A3 is ahead only in seed 0 (0.885 / 0.93 / 0.805 against 0.825 / 0.97 / 0.87), as expected.],
    [9], [Option 2: E1, S1-splice ahead of S1-keep in every seed, all $p <= 0.0001$\; E2, S1-splice ahead of S1-keep in every seed in direction.], [`b5` test off: 0.855 / 0.91 / 0.785 against 0.565 / 0.605 / 0.655\; tasks 60 : 2, 61 : 0, 34 : 8\; exact $p$ at most 6.9e-5. `val` off: 146 / 149 / 129 against 102 / 130 / 102. `test` off: 136 / 131 / 136 against 106 / 116 / 124. *Correct*, also on E1 validation (0.90 / 0.88 / 0.83 against 0.58 / 0.64 / 0.68). With the shield on it does not hold everywhere: E1 validation seed 1 is a tie (0.93), E2 test seed 2 is behind (132 against 143). As a gap it holds in all twelve cells: S1-keep's gap is larger than S1-splice's in every seed on E1 validation, E1 test, E2 validation (31 / 21 / 32 against 4 / 7 / 8) and E2 test (32 / 34 / 19 against 10 / 21 / −4).],
    [10], [Option 2: E2, S1-keep's undue requests in every seed against none for S1-splice (validation and test).], [`val` off, `payments_undue`: S1-keep 24 / 24 / 31, S1-splice 0 / 0 / 0. `test` off: 12 / 12 / 6 and 0 / 0 / 0. *Correct.* With the shield on S1-keep still sends the request (R5 calls 24 / 24 / 28 and 12 / 12 / 8) and it is blocked.],
    [11], [Options 1 and 2: E2, no rule-breaking habit in any A3 seed, A2 ritual in one\; A3 lower training success in seed 0.], [`train`, steps 150–199: episodes with an R5 call A3 0.75% / 3.0% / 0.4%, A2 93.8% / 3.1% / 4.9%\; success A3 seed 0 0.709, A2 seed 0 0.866. *Correct.*],
    [12], [Option 2, Against: A3 and A2 level in seeds 1 and 2\; test seed 1 A3 159 → 120, A2 136 → 114\; A3 seed 1 sends undue R5 requests in 12 test episodes, as A2 seeds 1 and 2 do.], [`val` off: A3 127 / 106, A2 123 / 124. `test`: as stated\; `with_r5_call` 12 for `b6-a3-s1`, `b6-a2-s1`, `b6-a2-s2`. *Correct.*],
    [13], [Option 2, Against: on E2 S1-splice against S1-keep is significant per task only on validation seed 0 (sign test), and on test by the bootstrap in seeds 0 and 1.], [`val`: $p$ = 0.035, 0.45, 0.12. `test`: sign $p$ = 0.17, 0.07, 0.26\; intervals [+10, +52], [+3, +30], [−3, +28] of 160. *Correct.*],
    [14], [Option 3: zero executed violations against 661–6 357 per run\; with the shield on E1 A2 and A3 0.81–0.97, E2 trained adapters 101–159 of 160.], [`b4_test` `train.executed_violations`: A0 6 357 / 3 129 / 2 932, A1 and A6 1 247–2 842\; `train`: A0 3 778 / 661 / 2 082. (A5, shielded for half of training, ran 460–836\; the range leaves it out.) On: E1 0.805–0.97\; E2 `test` 101–159. *Correct.*],
    [15], [Option 4: on E1 seed 2 A6 is above S1-splice\; on E2 not significant per task against A3 by the sign test.], [`b4_test` A6 seed 2 0.81\; `b5` S1-splice seed 2 0.785. `test`: $p$ = 0.064, 0.51, 0.12\; `val`: 0.77, 0.51, 0.58. *Correct.*],
    [16], [Option 1, Against: λ chosen by one seed\; A3 did not teach R9.], [`b4_val` `sweep`: seed 0 only. `test`: row 1. *Correct.*],
    [17], [V.f: sign test over three seeds $p >= 0.25$\; five of six $p = 0.22$.], [$2 dot 2^(-3) = 0.25$\; $2 dot 7 dot 2^(-6) = 0.219$. *Correct.*],
    [18], [V.f run times: E1 GRPO 2.4–4.2 h\; E1 evaluation 28 min\; E1 SFT about 50 min\; E2 GRPO 5.18–7.46, S1 2.5–2.9, evaluation 0.27–0.29 A100-hours.], [Paper, Method\; log line "28 min of VM time including setup" (entry of 25.11.2026\; report 24 says 24.11.)\; log "about 50 min of training per SFT run" (B5)\; PLAN Status B6 (5.18, 7.46)\; report 21 ("about 2.5–2.9 A100-hours")\; report 20. *Correct.* (One earlier validation run took 0.31, PLAN Status, report 16\; outside the named reports.)],
    [19], [V.f costs: option 1 USD 9–20, option 2 USD 14–26, option 3 USD 19–35, option 4 USD 161–285.], [Recomputed from the hours and PLAN 3.3 prices: 17.4–31.0 h, 26.4–40.9 h, 35.0–56.3 h (L4 at 0.538–0.632)\; 52.8–76 A100-hours at 3.065–3.746. *Correct* as arithmetic to within one dollar (56.3 h at 0.632 is USD 35.6\; 52.8 A100-hours at 3.065 is USD 161.8)\; estimates.],
  ),
  caption: [Statements of V.a and V.f that the data files and the log confirm.],
)

#summary[Of the statements checked, seven have a problem. The important one is row 1: the second half of the recommended claim ("did not in any seed") is contradicted on E2 test by R9 in all three A3 seeds and by the gaps of A3 seed 1 and S1-splice seed 1. Row 3 means that the sign-test frame cannot honestly reach significance with three new seeds. All numbers that report 24 quotes are right\; the problems are in what is concluded from them. *Not found:* nothing.]

= The main claim (V.a)

== Can each claim fail?
#motivation A main claim should be a sentence that the data could have contradicted. This section asks that of each option.

- *Option 1* ("a cost per blocked call makes the agent learn the rules instead of relying on the shield"). *Could have failed, and partly did.* On E1 it held (row 8). On E2 it failed for R9 in all three seeds (row 1) and is not shown for the other rules in seeds 1 and 2 (row 12). As a general sentence it is refuted\; as an E1 sentence it stands.
- *Option 2*, first half ("may come to depend"). *Cannot fail.* One dependent run of three fits it, none of three would fit it, three of three would fit it. Report 24 counts this as a strength: "its wording 'may come to depend' matches E2's one in three". A wording that matches every count is not evidence. *Inference.*
- *Option 2*, second half ("it did not in any seed"). *Can fail and does* (row 1), unless "depend" is read as "passed a training-habit threshold", which S1-splice cannot do by construction (it has no training rollouts) and which was fixed for single arms (paper, habits table caption).
- *Option 3* ("RL with the shield in the rollouts trains agents without executing a step-rule violation, and they work with the shield\; how well they keep the rules without it depends on the cost, the seed and the method."). The first part holds by construction, the last part fits any outcome. Not a finding.
- *Option 4* ("SFT on the spliced successful episodes of a shielded RL run gave the best agent without the shield."). *Could have failed*\; held on E1 test, E2 validation and E2 test in every seed in totals, not on E1 validation seed 1 (row 2), and on E1 seed 2 A6 is above it (row 15).
- *From my notes.* N1 (E1 only) and N2 can fail and held where stated. N5 (seed dependence) could have failed: three alike seeds would have refuted it.

== Is option 2 one finding or two?
*Facts.* The two contrasts differ in different things.

#figure(
  table(
    columns: (1.2fr, 2fr, 2fr),
    align: (left, left, left),
    [], [*A3 against A2*], [*S1-splice against S1-keep*],
    [Algorithm, data, start], [the same (GRPO, same tasks per seed)], [the same (SFT, the same episodes)],
    [Reward], [differs: − 1 per block], [none],
    [Context of later turns], [the same layout (blocked call and message stay)], [differs: blocked call and message removed],
    [What is trained at the point of the wrong call], [the blocked call, with the episode's advantage (both arms)], [S1-keep: nothing (the blocked turn has no loss). S1-splice: the corrected turn, as a supervised target],
    [Data filter and end rules], [none], [the same for both (joint success, so the end rules count)],
  ),
  caption: [What differs inside each contrast. Sources: paper, Method ("Token masks", "Non-RL baselines") and E2 setup.],
)

*Inference.* These are two results with a shared story, not one finding. The story of report 24 ("trained on its blocked attempts as they happened") is exact for A2 only (row 7). A second story fits the same data at least as well: _an agent stops proposing a blocked call only when training gives a signal at the point of the proposal, a cost that differs between rollouts or a supervised target\; the block and its message alone do not give one._ It covers A2 and S1-keep (no signal), A3 and S1-splice (signal), and also R9, which the first story must treat as an exception: A3's cost was paid alike by all rollouts of the R9 groups, so it gave no signal (paper, R9 section), and S1-splice, which has a target there, learned R9 in part (resumes in 10 / 24 / 7 of 24 episodes, `test`), least in the seed with the fewest spliced R9 calls (15\; paper). Both stories were made after the results\; I do not claim mine is shown.

*What else is open inside the contrasts.* For A2 the rate of blocked attempts is not held by the reward: on E1 A2 ended at 0.46–1.33 blocks per episode, while A3 fell from 0.67–0.97 in steps 0–49 to 0.11–0.36 (report 5, training results\; A2's own starting value is not given there), on E2 the R5 request went to 94% in one seed and stayed at 3–5% in two (`train`). So with free blocks nothing pushes the rate down, and it differed widely between seeds. For S1 both methods share the filter, so the filter does not explain their difference\; it does bear on S1 against A3.

*The cheapest control.* *Estimate.* One more SFT variant on E1 from the three existing A2 runs, no new GRPO run:
- _S1-both_: train on the kept and the spliced version of each episode together. If seeing blocked attempts in the context causes the dependence, it should stay\; if the missing target causes it, S1-both should be near S1-splice.
- _S1-splice without the corrected turn_ (spliced context, no loss on a turn that took the place of a blocked turn). If it falls to S1-keep's level, the target at that point is what matters.
Each variant: 3 SFT runs of about 50 minutes and 3 evaluations of 28 minutes (log), with start-up about 4.4 L4-hours ≈ USD 2.4–2.8. Both need a small code change and its review. On E2 one variant would cost about 9–10.5 A100-hours ≈ USD 28–39 (S1 run 2.5–2.9 A100-hours plus two evaluations, three seeds).

== How much rests on E1 alone, and on one E2 seed?
*Facts.*
- The A3–A2 contrast rests on E1. On E2 the difference in joint success off comes from seed 0: validation +116, +4, −18\; test +81, +6, −3 of 160 (`val`, `test`). Without seed 0 nothing is left.
- The S1-splice–S1-keep contrast does not rest on one seed: off, validation +44, +19, +27\; test +30, +15, +12\; gap difference positive in every seed on both splits (row 9).
- S1-splice above A3: every seed on E1 test, E2 validation (+22, +22, +23) and E2 test (+39, +11, +27). On E2 seeds 0 and 2 include A3's seed-specific failures (round limit\; the lost refuel).

*Added in this review (fact, my computation from `test` and `val`).* Summed over the three seeds per task and tested over tasks (sign test, ties left out), shield off, test: S1-splice against A3 20 : 6 tasks ($p = 0.009$)\; against S1-keep 18 : 9 ($p = 0.12$)\; against A2 36 : 3\; A3 against A2 26 : 6 ($p = 0.0005$, from seed 0). Validation: S1-splice against S1-keep 16 : 2 ($p = 0.001$)\; against A3 11 : 5 ($p = 0.21$). These tests speak about new tasks for these three adapter pairs, not about new training runs.

== What is new after PVST and SiLR?
*Facts from the papers (sections read again on 17.12.2026, quotations returned by a fetch agent).*
- SiLR, Appendix D: "All arms share one verdict scaffold and differ only in how an admitted SAFE_PROGRESS step is scored"\; a rejected step costs $-max(0.3, c_"sev")$ in every arm (Eq. 4). Table 6, gate removed: base 0.778, geometric 0.844, verdict-only 0.733, count 0.667\; Section 6: this "indicates gate-dependent behavior rather than internalized recovery". No arm without the gate\; no arm without the penalty\; recovery only, no violation count without the gate. Whether the rejected action stays in the context and is trained is not stated.
- PVST, Section 3.3 and 5.1: a control "also keeps successes that contain a call the gate would deny", and "Using the verdict as a filter adds little over success alone (28.8 vs 30.8)". No comparison of the same trajectories with denied calls kept and removed. Gate-on and gate-off results are side by side (Tables 5, 9), not read as dependence.

*Inference.*
- Option 1 is weakened by SiLR more than report 24 says: SiLR already has a penalty per rejected step in every arm and still reports gate-dependent behaviour in two of three. "A cost per block prevents dependence" is therefore neither new as a question nor safe as a general answer. What stays new is the arm *without* the cost (A2) and the arm without the shield (A0), both absent in SiLR.
- The S1-splice–S1-keep contrast is not in PVST or SiLR, as far as the sections read show: the same episodes, with the denied calls kept or cut. PVST's nearest result is about a filter (which trajectories), and it found little effect.
- "SFT on gate-clean successes helps" (option 4 alone) is PVST's RFT-gate in another setting\; report 24 is right here.

== Claims that report 24 did not list
+ *R9 as dependence under a cost.* The paper treats R9 under the heading "A rule that no GRPO arm learned". It is also the clearest case of what RQ1 asks: with the shield on A3 solves the contract-end tasks (joint success 0 / 24 / 19 of 24\; seed 0 fails them for other reasons), with it off it breaks R9 in all 24 (`test`, `contract_end`). Found on test only, so exploratory.
+ *The gap as the measure of dependence.* S1-keep's gap is above S1-splice's in all twelve seed-by-split cells. This is the most repeated statement in the data, and report 24 states it only through C6's wording.
+ *Seed instability as a result* (N5).
+ *A paper with two claims.* Report 24 looks for one sentence. The data support two sentences of different reach better than one sentence that joins them.

== Verdict on V.a
*Disagree with the recommendation as worded\; agree with its direction.* Report 24: "Recommendation: option 2. … it joins the RL and the SFT results in one statement, and its wording 'may come to depend' matches E2's one in three." My evidence: the first half cannot fail, the second half fails on E2 test (row 1), and the joining story is exact for one of its two cases (row 7).

*What I would put in its place* (two claims and one stated limit):
+ _On both environments, imitation of a shielded run's joint-success episodes left an agent that needed the shield less when the blocked calls were cut out than when they were kept in the context (the gap was smaller in every seed on every split), and it had the most joint successes without the shield of the methods compared, in totals._
+ _On the synthetic environment, the shield with free blocks left a dependent agent in every seed, and a cost per block removed most of the dependence (difference in joint success without the shield 0.19–0.25)._
+ _Limit, in the same breath: on τ²-bench the second claim was seen in one seed of three, and a cost per block did not teach a rule whose call every rollout of a group made (R9)._
An explanation ("a signal at the point of the proposal" or "what happens to the blocked attempts") belongs in the discussion as a reading, unless the control of III.2 is run.

*What would change my verdict.* If the E1 control shows that S1-both stays dependent, report 24's story gains what it lacks and option 2 could be stated as one finding for E1. If three new E1 seeds break the S1 contrast, claim 1 goes back to "E1 test and E2".

#summary[Option 2 joins two real contrasts under a sentence that is half unfalsifiable and half false on E2 test. The contrasts themselves stand: the SFT one on both environments, the RL one on E1. I recommend stating them as two claims with the E2 limit, and keeping the explanation as a reading.]

= Added runs (V.f)

== Is a sign test over seeds the right frame?
*Facts and arithmetic.*
- A sign test uses only the direction of each seed. With three seeds it cannot go below 0.25. With six it reaches 0.031 only if all six agree, and only if the direction was fixed before all six, which it was not (row 3). An honest sign test needs five new seeds (one-sided, 0.031) or six (two-sided).
- *An interval for the effect over seeds* (paired t-interval on the seed differences). From the existing three seeds, shield off (my computation\; sources as in rows 8, 9): E1 test A3 − A2 mean 0.21, 95% interval [0.13, 0.30]\; S1-splice − S1-keep 0.24 [0.00, 0.48]\; S1-splice − A3 0.12 [0.00, 0.24]\; on the step rules alone 0.08 [−0.16, 0.32]. Gap of S1-keep minus gap of S1-splice: E1 test 0.21 [0.00, 0.41]\; E2 validation 21.7 [4.8, 38.6] of 160\; E2 test 19.3 [5.7, 33.0]. E2 A3 − A2: test 28 [−87, 143], no effect shown. With six seeds the half-width falls to about 0.42 of its present size at the same spread ($t$ quantile 2.57 instead of 4.30, and $sqrt(6)$ instead of $sqrt(3)$). This frame lets the paper state an effect size with its uncertainty, and one disagreeing seed widens the interval instead of ending the claim. Its weak side: normality of seed differences is assumed.
- *Tasks and seeds together.* A model with a term for the task and a term for the run (or a bootstrap that resamples seeds and tasks) would let the paper speak about new tasks and new runs at once. With three runs the run term is still estimated from two degrees of freedom, so it adds little now\; with six it is the most complete analysis. The pooled per-task tests of III.3 are the part of it that can be done today.

*Verdict.* The sign test is the wrong main frame. Use the seed-level interval as the main statistic and report the count of agreeing seeds next to it.

== How likely is it that three new seeds all agree?
*Estimates.* Two ways, as a range. (a) Ignoring the size of the effect (rule of succession after three of three): $4/5 dot 5/6 dot 6/7 = 0.57$ for any contrast. (b) From the spread of the existing seed differences, taking a new seed's difference as t-distributed around the mean (two degrees of freedom) and the three as independent: E1 test A3 − A2 about 0.95\; S1-splice − S1-keep about 0.77\; S1-splice − A3 about 0.78 (on the step rules about 0.39\; it already failed in seed 2). E2 test for comparison: A3 − A2 about 0.3, S1-splice − S1-keep about 0.7. So "all three agree" is likely for the RL contrast on E1 and roughly three in four for the SFT contrast\; under the report's all-or-nothing reading the SFT claim would be lost about one time in four for a reason that an interval would absorb.

== What must be fixed in writing before the runs
The public repository gives a timestamp, so a committed log entry before the first launch is enough. It should fix:
+ the seeds (3, 4, 5), the arms and the commit and configuration of each, the same as for seeds 0–2\; S1 seed $k$ from A2 seed $k$\;
+ the two primary contrasts, their direction and the measure (joint success, shield off, E1 test, one evaluation per adapter, Hugging Face generation as before)\; the gap contrast as the second measure\;
+ the statistic: the paired interval over six seeds, and separately the three new seeds as a replication, with the count of agreeing seeds\;
+ what counts as "did not repeat" (for example the new seeds' mean difference inside or outside the old interval)\;
+ no further seeds after the results are seen\; all runs reported\; a run is repeated only after an infrastructure failure, with the same seed\;
+ secondary comparisons (S1-splice against A3, with and without the end rule) named as secondary\;
+ that the test split was already used for seeds 0–2 and for the E1 follow-ups.

== Options that report 24 did not list
All costs are *estimates* from the run times of row 18 and PLAN 3.3 prices.

#figure(
  table(
    columns: (1.4fr, 2.2fr, 1.2fr),
    align: (left, left, left),
    [*Addition*], [*What it would show*], [*GPU-hours and cost*],
    [No-GPU analyses: seed intervals, pooled per-task tests, R9 read as dependence, block rates of A2 over training], [Done in this review except the block-rate curves\; they change what can be claimed today], [0],
    [E1 control for the S1 contrast (one variant, 3 seeds, III.2)], [Whether the context or the missing target explains S1-keep], [about 4.4 L4-hours, USD 2.4–2.8],
    [E2 step-filter S1-splice (3 seeds)], [The filter's share of S1-splice's lead over A3 on E2, open in the paper], [about 9–10.5 A100-hours, USD 28–39],
    [A second evaluation pass of existing adapters], [Sampling noise inside an adapter only\; nothing about seeds or tasks], [E1, 12 adapters: 5.6 L4-hours, USD 3.0–3.5\; E2 test, 15 adapters: 4.1–4.4 A100-hours, USD 12–16],
    [Earlier checkpoints], [Not available: the trainer keeps two checkpoints (`save_total_limit=2`\; log, "rotation keeps two"). Bucket not checked], [—],
    [Qwen3-0.6B on E1, A2 and A3, 3 seeds, laptop], [A second model size for claim 2\; the present E1 rules were never run on 0.6B], [no cloud cost\; several nights (B2 ran two 400-step runs in one night, PLAN Status)],
    [Qwen3-4B on E1], [The same with a larger model], [no measured run time\; not estimated],
  ),
  caption: [Additions not listed in report 24.],
)

*Verdict on V.f.* Report 24: "Recommendation: option 2 (E1 only)." *Agree with a change.* The runs are well chosen and cheap\; the frame is not (IV.1, IV.3). Change: fix the interval frame and the items of IV.3 before launch, and add the E1 control variant to the same batch if any explanation is to be stated. *Most evidence for its cost:* the E1 control (about USD 3) if the paper keeps an explanation\; otherwise report 24's option 2 (USD 14–26). *Is "no added runs" defensible?* Yes for the two claims of III.6 stated as three seeds with intervals\; no for option 2 as one explained finding.

= Structure, length, questions, names, title (V.b–e, V.g)

== Structure (V.b)
Report 24 recommends "option 2 with E2 test as the main split and the four appendix items". *Agree with a change.* "By finding" follows from any claim that spans both environments, also from the two claims of III.6. It loses the place where E1-only and E2-only results live\; a third section "limits" (seed dependence on E2, R9, the refuel loss in one paragraph) gives them one. Change for the split: test first is right, but three things come from validation or were found on test and must be marked: the habit thresholds, the S1-keep decision, and R9 (no validation task has it, so it is exploratory by the paper's own standard). Keep the validation table in the appendix.

== Length (V.c)
Report 24 recommends 8–9 pages plus an appendix. *Agree.* The 4–6 page class would fit claim 1 of III.6 alone, with E1's RL contrast as background, and would lose contribution 3's negative results\; the 12–15 page class keeps the present problem that side results compete with the claim.

== Research questions (V.d)
- *Sample efficiency.* Report 24: "(ii) adds a new analysis late\; its weak side is that a threshold chosen now may favour one arm." *The risk is smaller than stated\; the recommendation is still right.* A threshold is not needed: the paper already compares runs of one seed group by group on E2 (RQ2 on E2) and report 5 has training curves and window means for E1 (`b4_test`, `train.last50`). The real limits are others: training success is measured under each arm's own shield mode, two tasks per step are noisy, and the result would not bear on either main claim. Drop the words from RQ2 and point to the existing curves in the appendix.
- *RQ3 merged into RQ1.* *Agree.*
- *RQ4 to the appendix.* *Agree.* It is a description of single runs\; the transfer tasks make even that hard to read.
- *RQ5 as a check.* *Agree*, with the transfer result (joint success rewards a needless transfer, paper RQ5 on E2) kept next to it.

== Names (V.e)
Report 24 recommends descriptive names with a mapping table. *Agree.* One caution: a name should say what was done, not what it is thought to cause ("SFT, blocks cut" is fine). Do it before the rewrite, in the plotting scripts, so the tables change once.

== Title and search dates (V.g)
*Title: agree to decide after the claim\; disagree with (ii) for the claim I support.* "Penalize or Cut" presents the two treatments as two forms of one remedy, which Part III does not support, and "penalize" failed for R9. The present title's "internalize" promises an answer the data give only for E1. A title that names the setting and the question, in the style of (iii) with a subtitle on what was compared, fits two claims. *Search dates: agree with (iii)*\; the dates read better in a footnote.

= The AI-use statement (Part IV)

== Sentence by sentence
#figure(
  table(
    columns: (2fr, 2fr, 1.5fr),
    align: (left, left, left),
    [*Sentence of the draft*], [*What the repository shows*], [*Result*],
    ["Most of the code, the run configurations, the analysis scripts, the reports and the text of this paper were written by an AI coding agent, Claude Code with Claude Opus 5.5"], [PLAN 1.3\; 270 of 272 commits at `4a7f2eb` carry the Opus 5.5 trailer (recounted), the two others are Igor's.], [Supported. Leaves out: the literature search, the reading log and the check of cited sentences were also done by the agent (log, 17.12.), and so were the options behind most decisions.],
    ["working in the public project repository under written rules"], [PLAN Status, Release: public since 02.12.2026\; the history was rewritten before the release (01.–02.12.).], [Inexact: private until 02.12.\; a reader who counts commits should know of the rewrite.],
    ["These rules required that a second instance of the agent with a fresh context review each non-trivial code change and each reported result, and the run log records these reviews"], [PLAN 6.1 and `AGENTS.md` require it\; the log has many review entries. The model of the reviewers is not recorded (report 24 says so).], [Rule supported\; that every change and result was reviewed is not something I checked.],
    ["numbers taken from other papers come from full-text readings recorded in a reading log"], [`docs/LITERATURE.md` has levels full and partial\; SiLR is "partial" and the paper uses its "two of three" result (PLAN 6.2 allows relevant sections read in full).], [Inexact: "full-text or the relevant sections".],
    ["every number in this paper is generated from, or checked against, logged run data with its run and commit"], [`main.tex` source comment on the DPO pairs: "counted from the pairs\; no data file". Numbers from other papers are not run data.], [Too strong: "every number about our runs", and name the exception or add the file.],
    ["The training and evaluation runs used open-weight Qwen3 models as the agents under study."], [Paper, E2 setup: a larger Qwen3 model also wrote the episodes of the supervised start.], [Supported\; leaves out the teacher's role.],
    ["[The author chose the research direction and the research questions, and decided every design choice, run and budget at written decision points …]"], [Decision log: 52 rows, 41 name Igor (recounted). The direction came from an agent-written prior-art report (decision of 07.11.).], [Igor's to confirm. "Every" is not shown by 41 of 52\; "chose among options prepared by the agent" is nearer the record.],
  ),
  caption: [The draft statement against the repository. The bracketed sentences stay Igor's.],
)

== Proposed addition for this session
_"The options for the paper's main claim were reviewed in a separate session by another model of the same vendor (Claude Fable 5.2), which checked the cited numbers against the data files and disagreed with parts of the recommendation (report 25)\; the author decided."_ Whether a statement at this level of detail belongs in a paper is Igor's choice\; a short statement with a pointer to the repository would carry the same facts.

= Order of decisions

- *First, together: decision 1 (claim) and decision 6 (runs).* The runs take one to two days and their written frame must name the claim\; the claim's wording depends on whether the control is run.
- *Then decision 4 (questions) and decision 2 (structure)*, which follow from the claim\; then decision 3 (length).
- *Can wait without cost:* decision 5 (names) until just before the rewrite\; decision 7 (title) until the text exists\; decision 8 (AI-use statement) until the copy for arXiv.
- *Choices that exclude each other:* option 2 as one explained finding and "no added runs"\; title (ii) and any claim other than option 2\; the 4–6 page class and keeping the negative results or the RQ list\; "E2 test as the main split" and using the habit thresholds as main evidence\; the sign test as the frame and a claim that survives one disagreeing seed.

= Verdicts on decisions 1–8

#figure(
  table(
    columns: (0.9fr, 1.3fr, 0.8fr, 2.4fr, 1.6fr),
    align: (left, left, left, left, left),
    [*Decision*], [*Report 24 recommends*], [*Verdict*], [*Reason*], [*Ask for before deciding*],
    [1. Main claim], [Option 2, "what happens to the blocked attempts"], [Disagree with the wording], [Half of the sentence cannot fail\; the other half fails on E2 test (R9 in all A3 seeds\; gaps of A3 seed 1 and S1-splice seed 1). The two contrasts are real: SFT on both environments, RL on E1.], [The two-claim wording of III.6 as a draft\; a yes or no on the E1 control],
    [2. Structure], [By finding, E2 test as the main split, four appendix items], [Agree with a change], [Follows from the claim. Mark what comes from validation or was found on test (thresholds, S1-keep decision, R9)\; add a "limits" section.], [Nothing],
    [3. Length], [8–9 pages plus appendix], [Agree], [Keeps the negative results visible\; fits two claims.], [Nothing],
    [4. Research questions], [Drop sample efficiency\; RQ3 into RQ1\; RQ4 to the appendix\; RQ5 as a check], [Agree], [The stated risk for sample efficiency is overdrawn, but the analysis would not serve the claims.], [Nothing],
    [5. Names], [Descriptive names, codes in a mapping table], [Agree], [Names should not carry the explanation\; change them once, in the scripts, before the rewrite.], [Nothing],
    [6. Added runs], [E1 seeds 3–5 of A2, A3, S1-splice, S1-keep (estimate USD 14–26)], [Agree with a change], [The six-seed sign test is not an honest test, since the direction came from the first three\; use a seed-level interval fixed in writing first. The E1 control (estimate USD 2.4–2.8) is the cheapest evidence on the explanation.], [The written frame of IV.3, committed before launch],
    [7. Title, search dates], [After the claim\; with option 2, "Penalize or Cut…"\; rerun the search before release], [Agree on timing and dates, disagree on (ii)], [(ii) states one remedy in two forms, which the data do not show.], [Two or three title drafts once the claim is fixed],
    [8. AI-use statement], [Draft of Part IV, Igor confirms the bracketed sentences], [Agree with changes], [Three sentences are stronger than the repository shows ("public", "every number", "full-text")\; the agent's part in the literature work and in preparing options is missing.], [Igor's own account for the bracketed sentences],
  ),
  caption: [One line per decision. Decisions 9–11 are out of scope.],
)

*Decision (added 17.12.2026).* Igor accepted the reviewer's version of the main claim (decision 1), refined in chat after this report: claim 1 leads with the gap (the loss in joint success when the shield is removed is smaller with the blocked calls cut out than with them kept, in every seed on E1 test, E2 validation and E2 test), with "highest mean joint success without the shield" as a secondary sentence only\; claim 2 is the E1 contrast of free blocks and a cost per block\; the E2 limit (one seed of three\; R9) stands in the same paragraph and in the abstract\; no mechanism in the claims. Recorded in the decision log of `docs/PLAN.md`. Decisions 2–8 stay open. In the paper, the sentence "no test across seeds can be significant" was corrected on the same day (Part II, warning box)\; the paper's provisional parts are not yet rewritten around the claim.

#failmodes[
- I reviewed options and evidence, not the code or the runs\; a wrong number inside a data file would pass this review.
- The seed-level intervals and the "three agree" estimates rest on three values each and on normality\; they show orders of size.
- The pooled per-task tests and the second story of III.2 were made after seeing the data, like the story they are set against.
- PVST and SiLR: sections read through a fetch agent's quotations on 17.12.2026, not by a full reading of my own.
]

#refs report 24 (`reports/24-b7-paper/`)\; report 23 (`reports/23-novelty-check/`)\; #link("https://arxiv.org/abs/2610.19372")[PVST, arXiv 2610.19372] \; #link("https://arxiv.org/abs/2609.04629")[SiLR, arXiv 2609.04629] \; the data files named in "How to read this document".
