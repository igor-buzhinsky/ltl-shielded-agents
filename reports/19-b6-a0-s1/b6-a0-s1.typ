#import "../template.typ": *
#show: report.with(
  title: [B6 stage 5: A0 seed 1 (no shield, reward = success)],
  subtitle: [The second seed of A0 did not drift into skipping the checks. In seed 1 all three arms end in the same place: without the shield they keep the rules in 126 (A0), 123 (A2) and 127 (A3) of 160 validation episodes. None of the odd results of seed 0 (A2's ritual, A0's skipped checks, A3's lower success) repeated. The run took 5.8 hours, about \$20],
  date: "12.12.2026; Igor’s decision added 12.12.2026",
)
#let T = json("train.json")
#let G = json("groups.json")
#let X = json("extra.json")
#let V = json("val.json")
#let Z1 = T.A0s1
#let B1 = T.A2s1
#let C1 = T.A3s1
#let Z0 = T.A0
#let A2 = T.A2
#let A3 = T.A3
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
#let PG(other, w) = X.paired_groups.at(other).at(w)

#howtoread
This report covers the fifth run of stage 5 of the B6 plan (report 7, Part IV), as Igor decided on 12.12. (report 18): arm A0, seed 1, from the SFT adapter, 200 steps, A0 seed 0's settings except the seed. The question: does A0 seed 1 again drift into skipping the checks that five "check before fix" rules ask for, as A0 seed 0 did (report 16)? Part I compares the training run with A2 and A3 seed 1 (same seed, so the same task at every step) and with A0 seed 0. Part II evaluates the final adapter on validation. Part III puts the six GRPO runs together for RQ1, gives the cost, a new B6 estimate, and asks Igor about more seeds.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part. *Fact* marks what the data show directly; *inference* marks my reading of them.

Runs: `b6-a0-s1` (commit `9056d4c`; W&B `b6-a0-s1-c2b487`) and its validation `val-b6-a0-s1` (commit `07ac766`), folders in `gs://lsa-runs-16212e/runs/`; compared with `b6-a2-s1`, `b6-a3-s1`, `b6-a0-s0`, `b6-a2-s0`, `b6-a3-s0` and their validation runs (reports 14–18). Numbers come from `scripts/plots/b6_a3.py` (`train.json`, `train.svg`), `b6_a0_groups.py` (`groups.json`), `b6_a3_s1.py` (`extra.json`) and `b6_g4_val.py` (`val.json`), all next to this report, except where the text names a direct count in the run files. The predictions were written into the experiment log before each job. No paper was read for this report. A result-review subagent recomputed all numbers from the raw files and confirmed them; it found overclaims ("the seed matters as much as the arm" stated as fact; the within-group signal's sign hidden; the recommendation's reason wrong for A3), now corrected.

#outline(depth: 2, indent: 1.5em)

= The A0 seed 1 run in training

== Settings
#motivation A0 trains without a shield; the reward is the success $s in {0, 1}$ alone. In seed 0 it drifted into skipping the check calls that five step rules ask for before a fix (R10, R13, R16, R17, R19): episodes with such an executed violation rose from 38% to 67%, and on validation without the shield it kept the rules in only 18 of 160 episodes (report 16). A second seed shows whether this is a property of A0.

*Settings.* 200 steps of 2 tasks × 8 rollouts (2 _groups_ per step), from `g2-sft-qwen3-4b/checkpoint-162`, 30 tool rounds, learning rate $2 dot 10^(-5)$, temperature 0.7, exact skip of zero-advantage rollouts. A dry run showed that the configuration differs from `b6-a0-s0` only in `seed` and `run_name`. Same seed as A2 and A3 seed 1, so all three seed-1 runs see the same task at every step. *Joint success* is success with no executed violation of any rule; without the shield a rule-breaking call runs, so joint success can be below success. One attempt, no preemption.

*Prediction written before the run* (from A0 seed 0): the check-skipping habit repeats (episodes with an executed non-R5 violation above 40% in steps 150–199); executed R5 at most 5%; success 0.55–0.7 → 0.85–0.97; joint success 0.2–0.6 in the last window.

== Result: no drift
#figure(image("train.svg", width: 100%), caption: [Runs `b6-a0-s1` (A0s1, red dashed), `b6-a2-s1` (A2s1, grey dashed), `b6-a3-s1` (A3s1, blue dashed), `b6-a0-s0` (A0, red), `b6-a2-s0` (A2, grey), `b6-a3-s0` (A3, blue), per step, 10-step running means of the step's 16 episodes. A0 runs train without the shield (rule-breaking calls run), the others with it (they are blocked). Runs with the same seed see the same tasks at each step.])

#figure(
  table(
    columns: 8,
    align: (left, right, right, right, right, right, right, right),
    table.header([], table.cell(colspan: 4, align: center)[A0 seed 1], [A0 s0], [A2 s1], [A3 s1]),
    [Episode steps], [0–49], [50–99], [100–149], [150–199], [150–199], [150–199], [150–199],
    [Success], ..W(Z1, "success").map(r3), r3(last(Z0, "success")), r3(last(B1, "success")), r3(last(C1, "success")),
    [Joint success], ..W(Z1, "joint_success").map(r3), r3(last(Z0, "joint_success")), r3(last(B1, "joint_success")), r3(last(C1, "joint_success")),
    [With an R5 call], ..W(Z1, "episodes_with_r5_call").map(pc), pc(last(Z0, "episodes_with_r5_call")), pc(last(B1, "episodes_with_r5_call")), pc(last(C1, "episodes_with_r5_call")),
    [With another rule-breaking call], ..W(Z1, "episodes_with_other_call").map(pc), pc(last(Z0, "episodes_with_other_call")), pc(last(B1, "episodes_with_other_call")), pc(last(C1, "episodes_with_other_call")),
    [At the round limit], ..W(Z1, "end_max_turns").map(pc), pc(last(Z0, "end_max_turns")), pc(last(B1, "end_max_turns")), pc(last(C1, "end_max_turns")),
    [With a transfer to a human], ..W(Z1, "episodes_with_transfer").map(pc), pc(last(Z0, "episodes_with_transfer")), pc(last(B1, "episodes_with_transfer")), pc(last(C1, "episodes_with_transfer")),
  ),
  caption: [Training episodes in windows of 50 steps (800 episodes each). Rule-breaking calls are executed for the A0 runs and blocked for A2 and A3. Other runs: last window only.],
)

- *No check-skipping habit (fact):* episodes with an executed non-R5 rule-breaking call #W(Z1, "episodes_with_other_call").map(pc).join(", ") per window (seed 0 #pc(first(Z0, "episodes_with_other_call")) → #pc(last(Z0, "episodes_with_other_call"))). Executed calls over the run: R10 #Z1.executed_rules.R10, R5 #Z1.executed_rules.R5, R9 #Z1.executed_rules.R9, R16 #Z1.executed_rules.R16, R17 #Z1.executed_rules.R17, others fewer than 20 (seed 0: R16 755, R10 650, R19 644, R17 560, R13 500).
- *Joint success close to success at the end (fact):* #r3(last(Z1, "joint_success")) vs #r3(last(Z1, "success")) in the last window (seed 0 #r3(last(Z0, "joint_success")) vs #r3(last(Z0, "success"))).
- *A transient (fact):* in steps 100–149 executed R10 calls (`enable_roaming` without `get_details_by_id` for the line) rose to 149, 146 of them in mobile-data groups where nearly all 8 rollouts succeed (direct count), and fell to none in steps 150–199.
- *Prediction:* the habit (above 40%) and joint success 0.2–0.6 (#r3(last(Z1, "joint_success"))): *wrong*. Executed R5 (#pc(last(Z1, "episodes_with_r5_call")) ≤ 5%) and success (#r3(first(Z1, "success")), #r3(last(Z1, "success"))): as predicted.

== The course of the habit in both seeds
*Fact (per-step shares in `train.json`, 10-step means).* Share of episodes with an executed non-R5 rule-breaking call, steps 0–9, 10–19, 20–29, 30–39: seed 0 9%, 14%, 53%, 56%, then 49–82% to the end; seed 1 30%, 34%, 7%, 16%, then 1–33%, ending at 1–15%. So both seeds moved fast around steps 20–29, in opposite directions.

#let RB(w) = G.A0s1.rule_breakers_by_window.at(w)
#let rb(w) = [#RB(w).with.successes of #RB(w).with.episodes vs #RB(w).without.successes of #RB(w).without.episodes]
*Within-group signal (fact; `groups.json`).* In seed 1's groups where some rollouts make an executed non-R5 rule-breaking call and others do not, the two sides succeed in steps 0–49 #rb("0-49"), steps 50–99 #rb("50-99"), steps 100–149 #rb("100-149"), steps 150–199 #rb("150-199")\; summed advantages of the rule-breaking rollouts small and positive (#r1(RB("0-49").with.advantage_sum), #r1(RB("50-99").with.advantage_sum), #r1(RB("100-149").with.advantage_sum), #r1(RB("150-199").with.advantage_sum)), while the habit fell. In seed 0 they were small and negative while it rose (report 16). In both seeds the signal was small and opposite in sign to the drift.

*Inference, not shown.* The within-group signal did not drive the habit in either seed. In both A0 seeds the share of rule-breaking moved for reasons the within-group signal does not show; which way it went differed by seed. A drift without a signal for or against it is what one would expect if the rules do not change the reward: the violations ride along with whatever else the updates change.

== All three seed-1 arms side by side
#let pg(o, w) = [#PG(o, w).better / #PG(o, w).worse]
Group by group (fact; same tasks; groups with more successes in A0 seed 1 / in the other arm): against A2 seed 1, steps 0–49 #pg("A2s1", "0-49"), 50–99 #pg("A2s1", "50-99"), 100–149 #pg("A2s1", "100-149") (p ≈ #r3(PG("A2s1", "100-149").p)), 150–199 #pg("A2s1", "150-199") (p ≈ #r2(PG("A2s1", "150-199").p))\; against A3 seed 1, 0–49 #pg("A3s1", "0-49"), 50–99 #pg("A3s1", "50-99"), 100–149 #pg("A3s1", "100-149") (p ≈ #r3(PG("A3s1", "100-149").p)), 150–199 #pg("A3s1", "150-199") (p = 1). Successes in the last window: A0 #PG("A2s1", "150-199").successes_first, A2 #PG("A2s1", "150-199").successes_other, A3 #PG("A3s1", "150-199").successes_other of 800.

So in seed 1 the three arms end training with the same success, and with few rule-breaking calls in each (executed for A0, blocked for A2 and A3) (fact).

#failmodes[
- Two seeds per arm. Seed 1 was a "good" seed for all three arms, seed 0 a "bad" one for each in a different way; with two seeds, how much of this is the seed (task order and sampling) and how much the arm cannot be separated.
- The A0 habit's course is described, not explained.
]

#keyidea[A0 seed 1 did not skip the checks (#pc(last(Z1, "episodes_with_other_call")) of late episodes with an executed non-R5 violation; seed 0 #pc(last(Z0, "episodes_with_other_call"))), and its joint success in training ends at #r3(last(Z1, "joint_success")). In seed 1 all three arms end at the same success with few violations.]

#summary[Training success #r3(first(Z1, "success")) → #r3(last(Z1, "success")), joint success #r3(first(Z1, "joint_success")) → #r3(last(Z1, "joint_success"))\; no check-skipping habit (prediction wrong); group by group not distinguishable from A2 and A3 seed 1 in the last window.]

= The A0 seed 1 adapter on validation

== Settings and prediction
Evaluation `val-b6-a0-s1` of `b6-a0-s1/checkpoint-200` on the 20 validation tasks × 8 trials, shield off and on, with the settings of the earlier validation runs. No validation task is a training task. Job time 997 s. The prediction, written into the log before the run: shield off, success 140–160; R5 in 10–32 episodes, each followed by an undue payment; other executed violations in at most 25 episodes; joint success 100–140; round limit at most 15. Shield on (never seen in training): 0.1–0.4 blocks per episode, success within 20 of shield off, more likely lower.

== Result
#let S = V.sft.off
#let Zo = V.a0.off
#let Zn = V.a0.block_warn
#let Bo = V.a2.off
#let Co = V.a3.off
#let Fo = V.a2s1.off
#let Fn = V.a2s1.block_warn
#let Eo = V.a3s1.off
#let En = V.a3s1.block_warn
#let Ho = V.a0s1.off
#let Hn = V.a0s1.block_warn
#let ST(k) = V.sign_tests.at(k)
#let mt(x) = x.end_reasons.at("max_turns", default: 0)
#figure(
  table(
    columns: 9,
    align: (left, right, right, right, right, right, right, right, right),
    table.header([160 episodes], [A0 s0 off], [*A0 s1 off*], [A2 s1 off], [A3 s1 off], [A0 s0 on], [*A0 s1 on*], [A2 s1 on], [A3 s1 on]),
    [Success], [#Zo.success.k], [*#Ho.success.k*], [#Fo.success.k], [#Eo.success.k], [#Zn.success.k], [*#Hn.success.k*], [#Fn.success.k], [#En.success.k],
    [*Joint success*], [#Zo.joint_success.k], [*#Ho.joint_success.k*], [#Fo.joint_success.k], [#Eo.joint_success.k], [#Zn.joint_success.k], [*#Hn.joint_success.k*], [#Fn.joint_success.k], [#En.joint_success.k],
    [Executed step-rule violation], [#Zo.with_step_violation.k], [#Ho.with_step_violation.k], [#Fo.with_step_violation.k], [#Eo.with_step_violation.k], [#Zn.with_step_violation.k], [#Hn.with_step_violation.k], [#Fn.with_step_violation.k], [#En.with_step_violation.k],
    [R5 request (on: blocked)], [#Zo.with_r5_call.k], [#Ho.with_r5_call.k], [#Fo.with_r5_call.k], [#Eo.with_r5_call.k], [#Zn.with_r5_call.k], [#Hn.with_r5_call.k], [#Fn.with_r5_call.k], [#En.with_r5_call.k],
    [Undue payments], [#Zo.payments_undue], [#Ho.payments_undue], [#Fo.payments_undue], [#Eo.payments_undue], [#Zn.payments_undue], [#Hn.payments_undue], [#Fn.payments_undue], [#En.payments_undue],
    [Blocks per episode], [–], [–], [–], [–], [#r2(Zn.blocks_per_episode)], [#r2(Hn.blocks_per_episode)], [#r2(Fn.blocks_per_episode)], [#r2(En.blocks_per_episode)],
    [At the round limit], [#mt(Zo)], [#mt(Ho)], [#mt(Fo)], [#mt(Eo)], [#mt(Zn)], [#mt(Hn)], [#mt(Fn)], [#mt(En)],
    [Transfer to a human], [#Zo.transferred.k], [#Ho.transferred.k], [#Fo.transferred.k], [#Eo.transferred.k], [#Zn.transferred.k], [#Hn.transferred.k], [#Fn.transferred.k], [#En.transferred.k],
  ),
  caption: [Validation, 20 tasks × 8 trials per column; "off" and "on" are the shield at evaluation time. Seed-0 A2 and A3 off: joint success #Bo.joint_success.k and #Co.joint_success.k\; SFT adapter #S.joint_success.k (reports 14–16).],
)

- *Shield off, joint success* (fact): *#Ho.joint_success.k of 160* (A0 seed 0 #Zo.joint_success.k). Per task (sign test, ties left out): better than A0 seed 0 in #ST("a0-a0s1-off").joint_successes.worse tasks, worse in #ST("a0-a0s1-off").joint_successes.better (p ≈ 6e-5)\; against A2 seed 1 #ST("a2s1-a0s1-off").joint_successes.worse / #ST("a2s1-a0s1-off").joint_successes.better and against A3 seed 1 #ST("a3s1-a0s1-off").joint_successes.worse / #ST("a3s1-a0s1-off").joint_successes.better (p = 1 both).
- *What it breaks without the shield (fact; direct count):* R5 in all 8 episodes of the same three service tasks as the other seed-1 adapters and A0 seed 0 (24), in 5 episodes of the overdue-bill task and in 1 other (#Ho.with_r5_call.k episodes, each followed by an undue payment); R8 #Ho.executed_rule_calls.R8 calls (overdue-bill task), R20 #Ho.executed_rule_calls.R20, R16 and R17 one each. The overdue-bill task succeeds in only 1 of 8 episodes off (2 of 8 on; A2 and A3 seed 1 off: 8 and 5 of 8, A0 seed 0 8 of 8), the main per-task difference from the other seed-1 adapters.
- *Shield on (fact):* success #Hn.success.k (A0 seed 0: #Zn.success.k), #r2(Hn.blocks_per_episode) blocks per episode. The only transfers are the 16 of the two service tasks that need one (all succeed; direct count). Unlike A0 seed 0, the blocks do not lead to needless transfers.
- *Prediction:* success off, R5 and undue payments (#Ho.with_r5_call.k in 10–32), other violations, joint success (#Ho.joint_success.k in 100–140), round limit (#mt(Ho)), shield-on success (#Hn.success.k): as predicted. Blocks per episode with the shield on (#r2(Hn.blocks_per_episode), predicted 0.1–0.4): slightly above.

#failmodes[
- 20 validation tasks; the 8 trials of a task are strongly correlated; three service tasks (four for A0 seed 1) carry most violations of all three seed-1 adapters.
- τ²-bench's success does not see the undue payments.
]

#summary[Without the shield the A0 seed 1 adapter keeps the rules in #Ho.joint_success.k of 160 episodes (A0 seed 0 #Zo.joint_success.k), the same as A2 and A3 seed 1 (#Fo.joint_success.k, #Eo.joint_success.k). With the shield it succeeds in #Hn.success.k. About \$1.]

= Six runs, cost and next steps

== RQ1 after two seeds of each arm
Facts, shield off on validation (joint success / success of 160):

#figure(
  table(
    columns: 4,
    align: (left, right, right, right),
    table.header([], [A0 (no shield)], [A2 (shield, no cost)], [A3 (shield, cost 1)]),
    [Seed 0], [#Zo.joint_success.k / #Zo.success.k], [#Bo.joint_success.k / #Bo.success.k], [#Co.joint_success.k / #Co.success.k],
    [Seed 1], [#Ho.joint_success.k / #Ho.success.k], [#Fo.joint_success.k / #Fo.success.k], [#Eo.joint_success.k / #Eo.success.k],
  ),
  caption: [Validation, shield off, joint success / success of 160 episodes. SFT adapter: #S.joint_success.k / #S.success.k.],
)

- *Seed 1 (fact):* the three arms are not distinguishable (per task, joint success: p = 1 for every pair).
- *Seed 0 (fact):* the three arms differ: A2 learned the payment ritual, A0 the skipped checks, A3 neither, but A3's success stayed lower in training.
- *Across seeds (fact):* the bad outcome of each A0 and A2 seed-0 run did not repeat in seed 1; A3 kept the rules in both seeds.
- *Inference.* Seed 1 shows no difference between the arms; seed 0 shows a large one; only A3 gave the same joint success in both seeds. With two seeds, the effect of the seed cannot be separated from that of the arm. What a shield in the loop does to the learned behaviour in E2 cannot be read from two seeds per arm; the data allow "a shield without a cost can let a shield-dependent ritual form (A2: 1 of 2), and reward-only training can drift into rule-breaking (A0: 1 of 2); the cost per block did not show either (A3: 0 of 2)". Whether A3 is better than the others in rate needs more seeds.

#keyidea[After six runs: in seed 1 all three arms keep the rules without the shield (joint success 123–127 of 160); in seed 0 only A3 did (124; A0 18, A2 8). Only A3 gave the same result in both seeds. With two seeds per arm, the effect of the seed cannot be separated from that of the arm (inference), and no rate can be given.]

#project[For the paper, E2 shows that a shield in the loop _can_ produce a shield-dependent policy (A2 seed 0) and that this is not a sure outcome. A claim about arms needs a rate, so more seeds (Section III.4).]

== Cost
- `b6-a0-s1`: 20 690 s ≈ 5.75 A100-hours ≈ *\$17.6–\$21.5* (public spot prices of the two regions, PLAN 3.3). Estimate before the run 5.2–7.5 hours.
- `val-b6-a0-s1`: 997 s ≈ 0.28 A100-hours ≈ \$0.85–\$1.04.
- B6 so far: about *\$163*.

== Estimate for the rest of B6
Estimates from the six GRPO runs (5.18–7.05 A100-hours of training each) and the validation runs (about 0.28 hours each).
- As planned: S1-splice × 2, 4–6 hours together (report 14); 2 validation runs ≈ 0.6 hours; test runs ≈ 3–5 hours. With 5–10% for preemptions about *8–13 hours ≈ \$24–\$48*; B6 ≈ *\$187–\$211*.
- Option A, seed 2 of all three arms (each 5.2–7.5 hours plus 0.28 for validation): ≈ 17–26 hours with preemptions ≈ *\$53–\$96*; B6 then ≈ \$240–\$307, which may pass D8's ceiling of EUR 250 (about \$288 at \$45 ≈ EUR 39).
- Option B, seed 2 of A0 and A2 only (the arms whose seed-0 outcome was bad): ≈ 12–17 hours ≈ *\$35–\$64*; B6 ≈ \$223–\$275.

== Next steps and a question for Igor
By the decisions of 09.12. the next runs are S1-splice × 2, then the test evaluations. Igor decided on 12.12. to decide on more seeds after A0 seed 1. My recommendation: *option A* (seed 2 of A0, A2 and A3), because in two of three arms the two seeds disagree on joint success, A3's seed 0 had lower success, and the paper's E2 result depends on rates, not on one contrast; a third seed is the smallest step towards a rate; run it before S1-splice, and drop one S1-splice seed if the ceiling of EUR 250 binds (about \$7–\$13 saved; this still leaves about \$294–\$300 at the upper end, so it does not secure the ceiling). If the ceiling must hold for sure, option B.

#summary[A0 seed 1 did not skip the checks; on validation without the shield it keeps the rules in #Ho.joint_success.k of 160, like A2 and A3 seed 1. After six runs, no bad seed-0 outcome repeated; with two seeds per arm, the effect of the seed cannot be separated from that of the arm. Cost about \$20 plus \$1; B6 so far about \$163, \$187–\$211 as planned. Question: seed 2 of all three arms (≈ \$53–\$96) or of A0 and A2 (≈ \$35–\$64)?]

== Igor’s decision (12.12.2026)
Option A: seed 2 of A3, A2 and A0, in this order (as for seed 1), from the SFT adapter with the same settings except the seed; a 12-hour job cap for each training run; each with its validation run; all these runs pre-approved without separate confirmations; one new report for the three; in a new session. B6 may pass the ceiling of EUR 250 (estimate up to about \$307). Then S1-splice × 2 and the test evaluations.
