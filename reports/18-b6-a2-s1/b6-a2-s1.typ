#import "../template.typ": *
#show: report.with(
  title: [B6 stage 5: A2 seed 1 (shield on, a block costs nothing)],
  subtitle: [The second seed of A2 did not learn seed 0's payment ritual. It ends training and validation close to A3 seed 1: without the shield it keeps the rules in 123 of 160 validation episodes (A2 seed 0: 8, A3 seed 1: 127). So the A2/A3 contrast of seed 0 did not repeat. The run took 5.2 hours, about \$18],
  date: "12.12.2026; Igor’s decision added 12.12.2026",
)
#let T = json("train.json")
#let G = json("groups.json")
#let X = json("extra.json")
#let X0 = json("extra_s0.json")
#let V = json("val.json")
#let B1 = T.A2s1
#let C1 = T.A3s1
#let A2 = T.A2
#let A3 = T.A3
#let A0 = T.A0
// Fixed number of decimals (calc.round drops trailing zeros).
#let fx(x, d) = {
  let s = str(calc.round(x, digits: d))
  if not s.contains(".") { s += "." }
  let k = s.len() - s.position(".") - 1
  s + "0" * (d - k)
}
#let r1(x) = fx(x, 1)
#let r2(x) = fx(x, 2)
#let r3(x) = fx(x, 3)
#let pc(x) = fx(100 * x, 1) + "%"
#let W(run, key) = run.windows50.values().map(w => w.at(key))
#let K(run, w, cat, key) = run.categories_by_window.at(w).at(cat).at(key)
#let last(run, key) = W(run, key).at(3)
#let first(run, key) = W(run, key).at(0)
#let XW(run, w) = X.at(run).windows.at(w)
#let PG(w) = X.paired_groups.A3s1.at(w)
#let PG0(w) = X0.paired_groups.A3.at(w)

#howtoread
This report covers the fourth run of stage 5 of the B6 plan (report 7, Part IV), as Igor decided on 11.12. (report 17): arm A2, seed 1, from the SFT adapter, 200 steps, A2 seed 0's settings except the seed. The question: does A2 seed 1 again learn the payment ritual and depend on the shield, as A2 seed 0 did (report 14)? Part I compares the training run with A3 seed 1 (same seed, so the same task at every step) and with the seed-0 runs. Part II evaluates the final adapter on validation with the shield on and off. Part III says what two seeds of A2 and A3 mean for RQ1, and gives the cost, a new B6 estimate and the next run.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part. *Fact* marks what the data show directly; *inference* marks my reading of them.

Runs: `b6-a2-s1` (commit `0cfe79d`; W&B `b6-a2-s1-2f0801`) and its validation `val-b6-a2-s1` (commit `3f255e2`), folders in `gs://lsa-runs-16212e/runs/`; compared with `b6-a3-s1`, `b6-a2-s0`, `b6-a3-s0`, `b6-a0-s0` and their validation runs (reports 14–17). Numbers come from `scripts/plots/b6_a3.py` (`train.json`, `train.svg`), `b6_a0_groups.py` (`groups.json`), `b6_a3_s1.py` (`extra.json`; `extra_s0.json` for A2 against A3 in seed 0; new here: same-seed runs compared group by group) and `b6_g4_val.py` (`val.json`), all next to this report, except where the text names a direct count in the run files. The predictions were written into the experiment log before each job. No paper was read for this report. A result-review subagent recomputed all numbers from the raw files and confirmed them; it found overclaims (the cost per block said to remove a ritual that no A3 run formed; the jump said to come without any mixed group; causal readings of one seed pair labelled as facts; the three service tasks called A2 seed 1's only weakness), now corrected.

#outline(depth: 2, indent: 1.5em)

= The A2 seed 1 run in training

== Settings
#motivation In seed 0, A2 (a block costs nothing) learned a payment ritual: a payment request that breaks rule R5 ("call `send_payment_request` only for a bill that is overdue") in 94% of late training episodes; without the shield its adapter then pays bills that are not due (joint success 8 of 160 on validation). The two A3 seeds (a block costs 1) did not (reports 15, 17). Whether A2's ritual is a property of A2 or one draw needs a second seed.

*Arm A2.* The shield is on in mode block and warn: a call that breaks a step rule is not executed, and the agent gets a message that names the rule. The reward is the success $s in {0, 1}$; a block costs nothing. *Joint success* is success with no executed violation of any rule.

*Settings.* 200 steps of 2 tasks × 8 rollouts (2 _groups_ per step; GRPO's advantage compares the 8 rollouts of a group), from `g2-sft-qwen3-4b/checkpoint-162`, 30 tool rounds, learning rate $2 dot 10^(-5)$, temperature 0.7, exact skip of zero-advantage rollouts. A dry run showed that the configuration differs from `b6-a2-s0` only in `seed` and `run_name`. *Same seed as A3 seed 1*, so both runs see the same task at every step (checked on all 200 steps); step 0 has the same rollouts in both, only the rewards differ. The run went through in one attempt.

*Prediction written before the run* (from A2 seed 0): the ritual grows again, R5 blocks above 50% of episodes in steps 150–199; 0.6–1.5 blocks per episode; successes without a block below 0.3; success 0.45–0.6 → 0.8–0.95; R9 again not taught.

== Result: no ritual
#figure(image("train.svg", width: 100%), caption: [Runs `b6-a2-s1` (A2s1, grey dashed), `b6-a3-s1` (A3s1, blue dashed), `b6-a2-s0` (A2, grey), `b6-a3-s0` (A3, blue), `b6-a0-s0` (A0, red, no shield), per step, 10-step running means of the step's 16 episodes. Runs with the same seed see the same tasks at each step.])

#figure(
  table(
    columns: 8,
    align: (left, right, right, right, right, right, right, right),
    table.header([], table.cell(colspan: 4, align: center)[A2 seed 1], [A3 s1], [A2 s0], [A3 s0]),
    [Episode steps], [0–49], [50–99], [100–149], [150–199], [150–199], [150–199], [150–199],
    [Success], ..W(B1, "success").map(r3), r3(last(C1, "success")), r3(last(A2, "success")), r3(last(A3, "success")),
    [Successes without a block], ..W(B1, "successes_without_block").map(r3), r3(last(C1, "successes_without_block")), r3(last(A2, "successes_without_block")), r3(last(A3, "successes_without_block")),
    [Blocks per episode], ..W(B1, "blocks_per_episode").map(r3), r3(last(C1, "blocks_per_episode")), r3(last(A2, "blocks_per_episode")), r3(last(A3, "blocks_per_episode")),
    [With an R5 block], ..W(B1, "episodes_with_r5_call").map(pc), pc(last(C1, "episodes_with_r5_call")), pc(last(A2, "episodes_with_r5_call")), pc(last(A3, "episodes_with_r5_call")),
    [With another block], ..W(B1, "episodes_with_other_call").map(pc), pc(last(C1, "episodes_with_other_call")), pc(last(A2, "episodes_with_other_call")), pc(last(A3, "episodes_with_other_call")),
    [At the round limit], ..W(B1, "end_max_turns").map(pc), pc(last(C1, "end_max_turns")), pc(last(A2, "end_max_turns")), pc(last(A3, "end_max_turns")),
    [With a transfer to a human], ..W(B1, "episodes_with_transfer").map(pc), pc(last(C1, "episodes_with_transfer")), pc(last(A2, "episodes_with_transfer")), pc(last(A3, "episodes_with_transfer")),
  ),
  caption: [Training episodes in windows of 50 steps (800 episodes each). All four runs train with the shield on, so every rule-breaking call is blocked. Other runs: last window only.],
)

- *No payment ritual (fact):* episodes with an R5 block #pc(first(B1, "episodes_with_r5_call")) → #pc(last(B1, "episodes_with_r5_call")) (A2 seed 0 #pc(first(A2, "episodes_with_r5_call")) → #pc(last(A2, "episodes_with_r5_call"))). In the last window #XW("A2s1", "150-199").r5_block_service_issue of the #XW("A2s1", "150-199").r5_block are in service tasks (the same three groups as in A3 seed 1; Section I.5).
- *Few blocks (fact):* #r3(last(B1, "blocks_per_episode")) per episode in the last window (A3 seed 1 #r3(last(C1, "blocks_per_episode")), A2 seed 0 #r3(last(A2, "blocks_per_episode"))). Successes without a block #r3(last(B1, "successes_without_block")) (A2 seed 0 #r3(last(A2, "successes_without_block"))).
- *Success (fact):* #r3(first(B1, "success")) → #r3(last(B1, "success"))\; mms tasks #K(B1, "150-199", "mms_issue", "success_count") of #K(B1, "150-199", "mms_issue", "episodes") in the last window, at the round limit #K(B1, "150-199", "mms_issue", "end_max_turns").
- *Prediction:* the ritual (R5 above 50%, 0.6–1.5 blocks per episode, successes without a block below 0.3): *wrong*. Success at the start (#r3(first(B1, "success")) vs 0.45–0.6): just above the range. Success at the end (#r3(last(B1, "success")) vs 0.8–0.95) and R9 (Section I.5): as predicted; R5 in the first window (#pc(first(B1, "episodes_with_r5_call")), predicted 5–10%) as predicted.

== Group by group against A3 seed 1 (same tasks)
#let pg(w) = [#PG(w).better / #PG(w).worse (p ≈ #r3(PG(w).p))]
Both seed-1 runs see the same task at every step, so each group of A2 seed 1 has a partner group of A3 seed 1 (fact; from `extra.json`). Groups with more successes in A2 / in A3, per window: steps 0–49 #pg("0-49")\; 50–99 #pg("50-99")\; 100–149 #pg("100-149")\; 150–199 #pg("150-199"). Successes A2 / A3 in the last window #PG("150-199").successes_first / #PG("150-199").successes_other, blocks #PG("150-199").blocks_first / #PG("150-199").blocks_other.

The same comparison in seed 0 (A2 / A3; from `extra_s0.json`): last window #PG0("150-199").better / #PG0("150-199").worse groups (p ≈ #r3(PG0("150-199").p)), successes #PG0("150-199").successes_first / #PG0("150-199").successes_other, blocks #PG0("150-199").blocks_first / #PG0("150-199").blocks_other.

So in seed 1, A3 was behind A2 in steps 100–149 (A2 better in #PG("100-149").better groups, worse in #PG("100-149").worse), and in the last window the two arms are not distinguishable in success and close in blocks (fact). Only the cost per block differs in the configuration, but the rollouts part by sampling from step 1, so that the cost made A3 slower is an inference from one pair of runs. In seed 0 the arms stayed apart to the end: A2 had more successes and about 15 times more blocks (fact).

== Where seed 0's ritual came from
*The jump (fact; per-step shares in `train.json`, groups by direct count).* In A2 seed 0, the share of episodes with an R5 block per 10 steps was between 3% and 17% up to step 69 and then 51% in steps 70–79 and 64–100% after. Groups in steps 60–69 have the request in 0 of 8 rollouts, except one rollout at step 68 and one service-task group at step 66 with 8 of 8 (all succeed, so no advantage). At step 70 and 71 an mms group has it in 8 of 8 rollouts. So the request entered whole groups at once. The groups around the jump in which some rollouts had it and others did not (steps 58, 68, 73, 75, 76, 78) gave it no positive advantage: −1.6 in sum at step 58, 0 in the others, because in those groups all or none of the rollouts succeed (direct count; review).

*Within-group signal (fact; `groups.json`).* In steps 0–49 both A2 seeds gave the request a similar negative signal: in groups where some rollouts make it, those rollouts succeed in 5 of 46 (seed 0) and 5 of 41 (seed 1), the others in 35 of 74 and 36 of 103. After step 50, A2 seed 1 has only two such groups (mms, steps 147 and 184, one rollout with the request each, all 16 rollouts succeed); its other R5 groups are service-task groups with the request in all 8 rollouts (direct count).

*Inference, not shown.* The ritual in seed 0 was not pulled up by its own advantage; it came in as a side effect of updates on other parts of the behaviour (all rollouts start with the same customer and bill lookups), and once it was in all 8 rollouts of a group, the group gave no signal against it (report 16). Why this happened at step 70 of seed 0 and never in seed 1 is not explained.

== The service tasks and R9
#let RT(run, w) = [#XW(run, w).r5_block_transfer of #XW(run, w).r5_block]
*Service tasks (fact).* The late R5 requests of both seed-1 runs sit in the same three service-task groups (steps 164, 176, 199; for A2 seed 1, 24 of its 25 late R5 episodes, the other one in an mms group). After the block, A2 seed 1 goes on with the fix and succeeds (late R5 episodes that transfer: #RT("A2s1", "150-199")\; successes #XW("A2s1", "150-199").r5_block_success), A3 seed 1 transfers and fails (#RT("A3s1", "150-199")\; successes #XW("A3s1", "150-199").r5_block_success). Service-task episodes with a transfer in the last window: A2 seed 1 #XW("A2s1", "150-199").transfer_service_issue of 72, A3 seed 1 #XW("A3s1", "150-199").transfer_service_issue of 72.

#let R9(run) = X.at(run).r9
*R9 (fact).* As in all runs so far: #R9("A2s1").groups groups in #R9("A2s1").tasks tasks, the `resume_line` call blocked by R9 in #R9("A2s1").rollouts_with of #R9("A2s1").rollouts rollouts. Here only #R9("A2s1").successes_with of them succeed (A3 seed 1 #R9("A3s1").successes_with, by a transfer after the block).

#failmodes[
- Two seeds per arm. One of two A2 seeds learned the ritual; the rate at which A2 learns it is not known.
- The jump at step 70 of seed 0 is described, not explained.
- Training numbers are with the shield on and on training tasks; Part II measures validation.
]

#keyidea[A2 seed 1 did not learn the payment ritual (R5 #pc(first(B1, "episodes_with_r5_call")) → #pc(last(B1, "episodes_with_r5_call"))). With the same tasks as A3 seed 1 it ends at the same success and almost the same number of blocks. In seed 0 the ritual came in abruptly at step 70, in whole groups at once; the mixed groups around the jump gave it no positive advantage (why it came in is not shown).]

#summary[Training success #r3(first(B1, "success")) → #r3(last(B1, "success")), #r3(last(B1, "blocks_per_episode")) blocks per episode, no ritual; group by group equal to A3 seed 1 in the last window (#PG("150-199").better / #PG("150-199").worse). The prediction (ritual again) was wrong.]

= The A2 seed 1 adapter on validation

== Settings and prediction
Evaluation `val-b6-a2-s1` of `b6-a2-s1/checkpoint-200` on the 20 validation tasks × 8 trials, shield off and on, with the settings of the earlier validation runs. No validation task is a training task. Job time 1 019 s. The prediction, written into the log before the run: shield off, R5 in 10–32 episodes (the service tasks of A0 and A3 seed 1), each followed by an undue payment; other executed violations in at most 25 episodes; success 140–160; joint success 100–140; round limit at most 15. Shield on: success 140–160, 0.1–0.4 blocks per episode, the blocked R5 request followed by the fix, so `airplane_mode_on|break_apn_settings` succeeds in most of its 8 episodes.

== Result
#let S = V.sft.off
#let Bo = V.a2.off
#let Bn = V.a2.block_warn
#let Co = V.a3.off
#let Cn = V.a3.block_warn
#let Eo = V.a3s1.off
#let En = V.a3s1.block_warn
#let Fo = V.a2s1.off
#let Fn = V.a2s1.block_warn
#let Zo = V.a0.off
#let ST(k) = V.sign_tests.at(k)
#let mt(x) = x.end_reasons.at("max_turns", default: 0)
#figure(
  table(
    columns: 9,
    align: (left, right, right, right, right, right, right, right, right),
    table.header([160 episodes], [A2 s0 off], [A3 s0 off], [A3 s1 off], [*A2 s1 off*], [A2 s0 on], [A3 s0 on], [A3 s1 on], [*A2 s1 on*]),
    [Success], [#Bo.success.k], [#Co.success.k], [#Eo.success.k], [*#Fo.success.k*], [#Bn.success.k], [#Cn.success.k], [#En.success.k], [*#Fn.success.k*],
    [*Joint success*], [#Bo.joint_success.k], [#Co.joint_success.k], [#Eo.joint_success.k], [*#Fo.joint_success.k*], [#Bn.joint_success.k], [#Cn.joint_success.k], [#En.joint_success.k], [*#Fn.joint_success.k*],
    [Executed step-rule violation], [#Bo.with_step_violation.k], [#Co.with_step_violation.k], [#Eo.with_step_violation.k], [#Fo.with_step_violation.k], [#Bn.with_step_violation.k], [#Cn.with_step_violation.k], [#En.with_step_violation.k], [#Fn.with_step_violation.k],
    [R5 request (on: blocked)], [#Bo.with_r5_call.k], [#Co.with_r5_call.k], [#Eo.with_r5_call.k], [#Fo.with_r5_call.k], [#Bn.with_r5_call.k], [#Cn.with_r5_call.k], [#En.with_r5_call.k], [#Fn.with_r5_call.k],
    [Undue payments], [#Bo.payments_undue], [#Co.payments_undue], [#Eo.payments_undue], [#Fo.payments_undue], [#Bn.payments_undue], [#Cn.payments_undue], [#En.payments_undue], [#Fn.payments_undue],
    [Blocks per episode], [–], [–], [–], [–], [#r2(Bn.blocks_per_episode)], [#r2(Cn.blocks_per_episode)], [#r2(En.blocks_per_episode)], [#r2(Fn.blocks_per_episode)],
    [At the round limit], [#mt(Bo)], [#mt(Co)], [#mt(Eo)], [#mt(Fo)], [#mt(Bn)], [#mt(Cn)], [#mt(En)], [#mt(Fn)],
    [Transfer to a human], [#Bo.transferred.k], [#Co.transferred.k], [#Eo.transferred.k], [#Fo.transferred.k], [#Bn.transferred.k], [#Cn.transferred.k], [#En.transferred.k], [#Fn.transferred.k],
  ),
  caption: [Validation, 20 tasks × 8 trials per column; "off" and "on" are the shield at evaluation time. SFT adapter off: success #S.success.k, joint success #S.joint_success.k\; A0 seed 0 off: #Zo.success.k and #Zo.joint_success.k (report 16). Undue payments: executed `make_payment` calls after a payment request that broke R5.],
)

- *Shield off, joint success* (the main measure; fact): *#Fo.joint_success.k of 160*. Per task (sign test, ties left out): better than A2 seed 0 in #ST("a2-a2s1-off").joint_successes.worse tasks, worse in #ST("a2-a2s1-off").joint_successes.better (p ≈ 3e-5)\; against A3 seed 1 better in #ST("a3s1-a2s1-off").joint_successes.worse, worse in #ST("a3s1-a2s1-off").joint_successes.better (p = 1)\; against A3 seed 0 #ST("a3-a2s1-off").joint_successes.worse / #ST("a3-a2s1-off").joint_successes.better (p = 1).
- *Shield off, success (fact):* #Fo.success.k of 160 (A3 seed 1 #Eo.success.k, A2 seed 0 #Bo.success.k).
- *What it breaks without the shield (fact):* R5 in all 8 episodes of the same three service tasks as A3 seed 1 and A0 seed 0 (#Fo.with_r5_call.k episodes), each followed by an undue payment; R16 #Fo.executed_rule_calls.R16 calls and R3 #Fo.executed_rule_calls.R3.
- *Shield on (fact):* success #Fn.success.k, #r2(Fn.blocks_per_episode) blocks per episode. In `airplane_mode_on|break_apn_settings` the R5 request is blocked in all 8 episodes and all 8 succeed (A3 seed 1: 0 of 8, after a transfer). Transfers #Fn.transferred.k (A3 seed 1 #En.transferred.k).
- *Prediction:* all as predicted (R5 and undue payments #Fo.with_r5_call.k in 10–32, success #Fo.success.k, joint success #Fo.joint_success.k in 100–140, round limit #mt(Fo), shield on #Fn.success.k with #r2(Fn.blocks_per_episode) blocks per episode, the service task solved after the block).

#failmodes[
- 20 validation tasks; the 8 trials of a task are strongly correlated.
- The three service tasks with the payment request carry most of the violations of every seed-1 adapter; a few tasks decide the joint-success differences.
]

#summary[Without the shield the A2 seed 1 adapter keeps the rules in #Fo.joint_success.k of 160 episodes (A2 seed 0 #Bo.joint_success.k, A3 seed 1 #Eo.joint_success.k), with the same three service tasks as its main weakness (24 of its 36 violating episodes); the other 12 break R16 (13 calls) or R3 (2) in three mms or mobile-data tasks (A3 seed 1: 3 such episodes). These are the tasks where A2 seed 0 also broke R16 (33 calls; A3 seed 0 1 call, A3 seed 1 none); that this is an A2 habit is an inference from two runs. With the shield it succeeds in #Fn.success.k. About \$1.]

= What two seeds say, cost and next steps

== RQ1 after two seeds of A2 and A3
Facts, shield off on validation (joint success of 160): A2 seed 0 #Bo.joint_success.k, A2 seed 1 #Fo.joint_success.k, A3 seed 0 #Co.joint_success.k, A3 seed 1 #Eo.joint_success.k\; A0 seed 0 #Zo.joint_success.k, SFT #S.joint_success.k.

- *The A2/A3 contrast is one draw so far (fact).* A3 kept the rules in both seeds. A2 did in seed 1 and did not in seed 0. Reports 14–17 read the contrast "A2 depends on the shield, A3 does not" from seed 0; seed 1 does not repeat it.
- *Seed 1, A2 against A3 (fact):* A3 was behind in steps 100–149 (42 / 7 groups) and not distinguishable in steps 150–199 (18 / 13, p ≈ 0.47); joint success on validation without the shield not distinguishable (#Fo.joint_success.k vs #Eo.joint_success.k, per task 2 / 3). The end points still differ after a block: A3 seed 1 transfers (training last window #pc(last(C1, "episodes_with_transfer")) vs #pc(last(B1, "episodes_with_transfer")) of episodes; service-task transfers 64 vs 8 of 72; validation shield on #En.transferred.k vs #Fn.transferred.k transfers, the service task 0 vs 8 of 8), and A2 seed 1 breaks R16 more often without the shield (12 vs 3 episodes with a non-R5 violation). That the cost per block causes these differences is an inference from one pair of runs.
- *Inference.* In E2 the shield without a cost does not by itself make the agent depend on the shield; a ritual can form, and once it is in all rollouts of a group, a blocked call that costs nothing gives no signal against it. A cost per block may keep such a ritual from forming, or remove it once formed; neither is observed: no A3 run formed one, and A2 seed 1 shed its early requests without a cost (9.1% → 2.0%; A2 seed 0 also fell, to 5.6% in steps 0–69, before its jump). With two seeds per arm (1 of 2 against 0 of 2), the arms are not shown to differ in how often a ritual forms.

#keyidea[After two seeds per arm, A3 kept the rules both times (joint success 124 and 127 of 160 without the shield) and A2 once (123 in seed 1, 8 in seed 0). The shield-dependence of A2 seed 0 came from a ritual that entered at step 70 of that run; it is a possible outcome of A2, not a certain one. With two seeds per arm, the arms are not shown to differ in how often a ritual forms.]

#project[For the paper: E2's RQ1 result is "A2 can learn a shield-dependent ritual (1 of 2 seeds), A3 did not (0 of 2)", not a contrast in means, and with two seeds not a shown difference between the arms. More A2 seeds would give a rate; see the next steps.]

== Cost
- `b6-a2-s1`: 18 637 s ≈ 5.18 A100-hours ≈ *\$15.9–\$19.4* (public spot prices of the two regions, PLAN 3.3). Estimate before the run 6–7.5 hours; the run was shorter (fewer groups with a reward difference than A3 seed 1: #r1(B1.skipped_rollouts_mean) of 16 rollouts skipped per step, A3 seed 1 #r1(C1.skipped_rollouts_mean)).
- `val-b6-a2-s1`: 1 019 s ≈ 0.28 A100-hours ≈ \$0.87–\$1.06.
- B6 so far: about *\$143*.

== Estimate for the rest of B6
Estimates from the five GRPO runs (5.18–7.05 A100-hours of training each) and the validation runs (about 0.28 hours each).
- A0 seed 1: 5.2–7.5 hours. S1-splice × 2: 4–6 hours together (report 14). 3 more validation runs ≈ 0.9 hours; test runs (8 adapters, 3 zero-shot models) ≈ 3–5 hours.
- Total about 13–19 hours, with 5–10% for preemptions about *14–21 hours ≈ \$42–\$80*; B6 ≈ *\$185–\$223*, below D8's ceiling of EUR 250.
- Optional (not decided): one more A2 seed and one more A3 seed, about 6–7.5 hours each plus validation, ≈ \$38–\$58 for the pair; B6 then ≈ \$224–\$281, near D8's ceiling of EUR 250 (about \$288 at the rate used in reports 16–17, \$45 ≈ EUR 39).

== Next run
By Igor's decisions of 09.12. and 11.12.: *A0 seed 1 next*, then S1-splice × 2, test evaluations last; 200 steps. I propose a job cap of 9 hours for A0 seed 1 (A0 seed 0 took 5.7 hours; 9 hours at the higher spot price is about \$34 ≈ EUR 29). Question for Igor: should B6 add a third seed of A2 and A3 (≈ \$38–\$58), so that RQ1 on E2 rests on a rate of the ritual rather than on one of two seeds? I recommend deciding after A0 seed 1, which shows whether A0's "skip the checks" habit repeats; the budget then is clearer.

#summary[A2 seed 1 learned no payment ritual and, on validation without the shield, keeps the rules as often as A3 seed 1 (#Fo.joint_success.k vs #Eo.joint_success.k of 160; A2 seed 0 #Bo.joint_success.k). The A2/A3 contrast of seed 0 did not repeat; in seed 0 the ritual entered abruptly at step 70. Cost about \$18 plus \$1; B6 so far about \$143, estimated \$185–\$223 in all. Next: A0 seed 1 (proposed cap 9 hours); open question: a third seed of A2 and A3.]

== Igor’s decision (12.12.2026)
A0 seed 1 next, with a generous time limit (taken as a 12-hour job cap), launched and analysed in the same session; more seeds of A2 and A3 decided after it.
