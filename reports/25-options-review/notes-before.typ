// Written on 17.12.2026 after reading AGENTS.md, PLAN (Status, 2.2, 2.3, 6.2, 6.3, 6.6), the
// last three log entries and docs/paper/main.tex with its tables and figure, and BEFORE opening
// reports 23 and 24. Not edited afterwards. Numbers here are copied from the paper's text and
// tables (not yet checked against the data files).

*N1. A free block gives dependence, a cost per block removes most of it (E1).*
For: A2 falls from 0.83 / 0.97 / 0.87 to 0.44 / 0.58 / 0.53 when the shield is removed, A3 from
0.89 / 0.93 / 0.81 to 0.69 / 0.78 / 0.72\; A3 is ahead of A2 without the shield in every seed
with per-task p below 0.0002, and A3's lowest seed is above A2's highest. This is the cleanest
contrast in the paper: the two arms differ in one number (the cost per block).
Against: one model and one synthetic environment\; three seeds\; the sweep over the cost has one
seed. E2 does not repeat it: A2 depends on the shield in one seed of three, and in seeds 1 and 2
A2 and A3 are level\; on E2 test in seed 1 the shield-off loss of A3 (159 to 120) is larger than
A2's (136 to 114). One dependent run of three against none of three is no evidence of a
difference between the arms. The E2 dependence is also another thing than E1's: a habit of the
teacher (R5) that grew in one run, not a general "try the call and let the shield catch it".
My view: a claim about E1, with E2 as "seen once, not excluded".

*N2. Imitating the shielded run's joint-success episodes with the blocked calls cut out gives
the best agent without the shield\; with the blocked calls kept, the agent needs the shield
more (E1 and E2).*
For: it is the only comparison that goes the same way in all three seeds on E1 test, E2
validation and E2 test: S1-splice above A3, above A2 and above S1-keep, nine of nine each (in
totals). Per task it is significant against A3 in two E1 seeds and against S1-keep in all
three E1 seeds.
Against: (a) on E2 no per-task sign test against A3 or S1-keep is significant, except
S1-keep in seed 0 on validation\; (b) the data filter counts the end rules, which no GRPO reward
counts, and on E1 the lead over A3 in seed 2 is gone on the step rules\; on E2 the step-filter
variant was not run\; (c) S1 against GRPO is not a controlled comparison (another loss, another
learning rate, another amount of data, and on E2 one more epoch of supervised training on top
of the SFT start)\; (d) S1-keep and S1-splice differ in two things at once (the context and
which turn gets a loss)\; (e) the S1 seeds are tied to the A2 seeds\; (f) S1 needs a finished
shielded GRPO run, so it is a second stage, not a rival method\; (g) on E2 the control S1-keep
was added after the S1-splice validation results were known\; (h) I expect the novelty of
"SFT on gate-filtered successes" to be reduced by PVST (to check in report 23).
My view: the most repeated result of the paper, and the one I would lead with, stated as a
two-stage recipe and with the filter confound named.

*N3. With the shield in the rollouts no step-rule violation runs in training, while the arms
that learn the rules from a penalty or a compliance reward execute 1 247 to 2 842 per run (E1),
and A3 ends no worse than they do without the shield.*
For: the zero holds by construction, and the counts of the other arms are measured in every
run (E1 A0, A1, A6\; E2 A0 661 to 3 778).
Against: the zero is a property of the design, not a result\; "no worse" is not tested, A1 is
ahead of A3 in two seeds of three\; sample efficiency (part of RQ2) was not measured\; E2 has no
A1 or A6. My view: a supporting fact for N1, not a main claim.

*N4. GRPO cannot teach a rule that every rollout of a group breaks (R9).*
For: all nine GRPO adapters resume the line in all 24 test episodes\; the argument is
arithmetic (a cost that all rollouts of a group pay alike leaves the advantage unchanged).
Against: only the three A3 runs can show it, since A2's blocks are free and A0's reward does
not see the rule\; "all or almost all" rollouts needs the count\; no run tested the mechanism\;
R9 is in no validation task, so it was found on test. My view: a short, honest observation and
a limit of the cost per block\; not a main claim.

*N5. Seed dependence on E2 as a result of its own.*
Seed 0 alone repeats the E1 story (A2 dependent, A0 rule-breaking, A3 fine)\; seed 1 alone
shows no difference between the three arms\; within one arm, joint success differs by up to 116
of 160 episodes\; most written predictions for new seeds failed. This could have come out
otherwise (three alike seeds), and it matters to a reader who would train one seed. Against:
three seeds, one model, one start\; it is a caution, not an explanation.

*Main claims I would defend:* N2 first (both environments), N1 second (E1, with the E2 limit
stated in the same sentence), N5 as the stated limit of both. A paper with two claims, not one.

*What I would cut or move to an appendix:* RQ4 (single zero-shot runs, the transfer tasks, and
the untrained 4B model above two trained adapters)\; A5 and A6 ("no conclusion")\; the hints arm
A4 to one paragraph\; the DPO and S3 log-probability analyses and the refuel-gap section to an
appendix, each with one paragraph in the main text\; sample efficiency out of RQ2, since it was
not measured\; the word "internalize" in the title, since the answer is "it depends on the cost
and on the seed".

*What I expect to check in the options:* whether one explanation ("what happens to the blocked
attempts") really covers both N1 and N2. From the method section I doubt it: in A2 the blocked
call is trained with the episode's advantage, so in a successful episode it is reinforced\; in
S1-keep the turn with the blocked call gets no loss at all, so nothing reinforces it. S1-keep's
dependence may come from a missing training signal at the point of decision (S1-splice trains
the corrected turn exactly there), or from the block message in the context. These are
different mechanisms from A2's. A control that could separate them: spliced context, but no
loss on the turn that took the place of a blocked turn.
