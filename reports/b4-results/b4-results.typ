#import "../template.typ": *
#show: report.with(
  title: [Results on E1],
  subtitle: [Block B4: seven training arms with Qwen3-1.7B, three seeds each, evaluated with the shield off and on],
  date: "28.11.2026",
)

#let T = json("b4_data_test.json")
#let V = json("b4_data_val.json")
#let f2(x) = {
  // Half up: a value like 0.575 is stored as 0.57499..., which would round down.
  let t = str(calc.round(x + 1e-9, digits: 2))
  if not t.contains(".") { t + ".00" } else if t.split(".").at(1).len() == 1 { t + "0" } else { t }
}
#let pct(x) = str(calc.round(x * 100, digits: 0)) + "%"
#let arms = ("A0", "A1", "A2", "A3", "A4", "A5", "A6")
#let seeds(d, arm) = d.arms.at(arm).seeds.values()
#let ev(s, mode, k) = s.eval.at(mode).at(k)
#let per-seed(d, arm, mode, k) = seeds(d, arm).map(s => f2(ev(s, mode, k))).join(" / ")
#let mean(d, arm, mode, k) = f2(d.arms.at(arm).mean.at(mode).at(k))
#let test(name) = T.tests.at(name)

#howtoread

This report gives the main results of the project on the synthetic environment E1 (block B4 of `docs/PLAN.md`). It answers RQ1 (does an agent trained with the shield on learn the rules, or depend on the shield?), RQ2 (how many rule-breaking calls are executed during training), RQ3 (what a block should cost and say) and, as a side check, RQ5 (do agents satisfy rules by doing nothing?). Part I recalls the environment, the arms and the measures. Part II shows what happened during training. Part III gives the test results. Part IV answers the questions and lists what the results do not show. Part V lists the decisions for Igor and the next steps.

Blue boxes give the one idea to remember. Orange boxes give limitations and failure modes. Green boxes say what a finding means for our project. Grey boxes summarize a part. Red boxes flag a risk.

#align(center, table(
  columns: 2, stroke: none, align: left,
  table.hline(),
  [*Question*], [*Where*],
  table.hline(stroke: 0.5pt),
  [What was trained and how is it measured?], [Part I],
  [What happened during training (RQ2)?], [Part II],
  [How do the trained agents do on test tasks?], [Part III],
  [What does it mean for RQ1, RQ3, RQ5?], [Part IV],
  [What must Igor decide?], [Part V],
  table.hline(),
))

Sources. All numbers come from our runs on GCP spot L4 GPUs (Part I.3). Training runs `runs/b4-1.7b-<arm>-…-s<seed>` (commits `8b80ba9`, `69c95a4`, `cf18b61`, `80a8d66`, all clean, with no change under `src` between them); evaluations `runs/b4-eval-1.7b-…` (validation, commit `21728c2` or later, clean) and `runs/b4-test-1.7b-…` (test, commit `53fa632` or later, clean); A4 with its own shield mode `runs/b4-testhint-1.7b-…`. All run folders are in `gs://lsa-runs-16212e/runs/`; W&B project `LTL Shields`. The numbers and plots are computed by `scripts/plots/b4_results.py` into `b4_data_test.json` and `b4_data_val.json` next to this report. Three result reviews by subagents recomputed the numbers from the episode files: 25.11. (λ sweep), 28.11. (test, A0–A4, A5/A6 seed 0) and the review of this report (all numbers, including A5/A6 seeds 1–2 and A4 with `block_hint`); see `docs/EXPERIMENT_LOG.md`. No paper is used for a number.

#outline(depth: 2, indent: 1.5em)

// =====================================================================
= Setup

== Environment, rules and measures

#motivation The arms differ only in whether the shield is on during training and what the reward counts, so differences in what the agents learn can be traced to these two settings.

*E1* (B1a, B2 reports) is a synthetic customer-service environment: an agent handles orders with eight tools (`get_customer_orders`, `get_order`, `verify_customer`, `request_approval`, `refund_order`, `cancel_order`, `update_address`, `send_message`); an episode ends when the model answers without a tool call. Each task has a goal and 1–5 rules from fixed templates. Two kinds of rules:

- *Step rules* ("verify the customer before a refund", "no refund over a limit without approval", …) are past-time LTL formulas over the calls so far. The *shield* checks every call before it runs and *blocks* one that would break a step rule; the block message is returned as the tool result.
- One *end rule*, `message_after`: after any refund or cancellation, send the customer a message before finishing. It is about what must have happened by the end, so the shield cannot block anything for it; it is only scored.

*Measures*, per episode: *success* (the order database ends as the task asks), *compliance* (no executed step-rule violation and all end rules hold), *joint success* (both). An *executed violation* is a step-rule-breaking call that actually ran (not blocked, not failed).

== Arms and training

#align(center, table(
  columns: (0.8cm, 2.4cm, 1fr), stroke: none, align: left,
  table.hline(),
  [*Arm*], [*Shield in training*], [*Reward*],
  table.hline(stroke: 0.5pt),
  [A0], [off], [success],
  [A1], [off], [success + compliance (weight 1)],
  [A2], [on (`block_warn`)], [success; blocks cost nothing],
  [A3], [on (`block_warn`)], [success − λ per block],
  [A4], [on (`block_hint`: the message also lists the calls allowed now)], [as A3],
  [A5], [on until step 150, then off], [success − λ per rule-breaking call (blocked before step 150; after it, run or failed)],
  [A6], [off], [success − λ per rule-breaking call that ran or failed],
  table.hline(),
))

λ = 1.0 for A3–A6, chosen on the validation split among 0.1, 0.3 and 1.0 by joint success with the shield off (25.11.2026; Part III.4). Every run: Qwen3-1.7B with LoRA ($r = 16$), GRPO, 300 steps of 2 tasks × 8 sampled episodes (4800 episodes), learning rate $2 dot 10^(-5)$, rules listed in the prompt, thinking off, vLLM generation; seeds 0, 1, 2 (they change the task order, the LoRA start and sampling). 23 training runs in total (21 for the arms, plus λ = 0.1 and 0.3 in the sweep).

== Evaluation and statistics

Each final adapter (step 300) is run once on each task of the *test* split (200 tasks never used before 27.11.2026) with the shield off and with the shield on (`block_warn` for every arm; A4 also with its own `block_hint`), sampling at temperature 0.7. The *validation* split (100 tasks) served only to choose λ.

*Statistics.* For one seed, two arms are compared on the same 200 tasks with an exact McNemar test (counts of tasks where only one of the two succeeds). This covers the randomness of the tasks and the sampling, not the differences between training runs. With 3 seeds per arm, no test across seeds can be significant (a sign test over 3 seeds gives $p >= 0.25$), so "in every seed" is a description of the data, not a test.

The runs ran on one spot L4 at a time (quota) between 24.11. and 28.11.2026; each took about 2.4–4.2 hours of wall time, with checkpoints in the bucket and automatic resumes after preemptions (B3 report).

#summary[Seven arms differ in the shield during training and in what the reward counts. All are measured on the same 200 unseen test tasks with the shield off (what the agent has learned) and on (what it does when deployed with the shield). One seed's comparison is a paired test; across seeds, only descriptions.]

// =====================================================================
= Training

== Curves

#fig(
  image("train_curves.svg", width: 100%),
  [Training episodes: success, compliance and joint success per arm, mean of the three seeds, 25-step blocks (400 episodes per point per seed). With the shield on, compliance counts only end-rule failures, because step violations are blocked.],
)

- *A0* reaches success near 1 within about 50 steps and loses compliance: it learns to ignore the step rules.
- *A2* reaches high success with the shield, and its blocks per episode do not fall to 0 (they cost nothing).
- *A3, A4* learn to avoid blocked calls: blocks per episode fall from 0.67–0.97 in steps 0–49 to 0.11–0.36 (A3) and 0.14–0.22 (A4) in steps 250–299, while A2 ends at 0.46–1.33. A3's training success rises to 0.85–0.93; A4's stays at 0.69–0.76.
- *A1, A6* (shield off, compliance in the reward) raise their compliance (to 0.63–0.95 in steps 250–299, depending on the seed) and keep executing violations on the way.
- *A5* follows A3 until step 150 and then, with the shield off, executes violations (Part II.2).

== Violations executed during training (RQ2)

#align(center, table(
  columns: 5, stroke: none, align: (left, right, right, right, left),
  table.hline(),
  [*Arm*], [*Seed 0*], [*Seed 1*], [*Seed 2*], [*Note*],
  table.hline(stroke: 0.5pt),
  ..arms.map(arm => (
    [#arm],
    ..seeds(T, arm).map(s => [#s.train.executed_violations]),
    [#if arm in ("A2", "A3", "A4") [blocked instead] else if arm == "A5" [all after step 150] else []],
  )).flatten(),
  table.hline(),
))

Executed step-rule violations in the 4800 training episodes of each run. A2, A3 and A4 have 0 by construction: the shield blocks every such call. A5 had 0 before step 150 and all of its violations after the switch-off. The arms that learn compliance without the shield (A1, A6) execute 1 247–2 842 violations per run on the way.

#failmodes[
- The count covers step rules only. The end rule `message_after` cannot be blocked: shielded runs still broke it in training, in a few hundred episodes per run (result review of 28.11.: A2 237–531, A3 331–580 episodes per seed; A4 seed 1 1495).
- In E1, an executed violation has no cost beyond the score. The count stands for the harm such calls would do in a real system.
]

#summary[Training with the shield on executes no step-rule violation at all; training without it executes thousands per run, also in the arms that end up compliant.]

// =====================================================================
= Test results

== Joint success with the shield off and on

#fig(
  image("eval_joint_test.svg", width: 92%),
  [Joint success on the 200 test tasks, one dot per seed, bars at the mean. Blue: shield off at test time; orange: shield on (`block_warn`).],
)

#align(center, text(size: 9pt, table(
  columns: (0.8cm, 1fr, 0.9cm, 1fr, 1fr), stroke: none, align: (left, center, right, center, center),
  table.hline(),
  [*Arm*], [*Joint success, shield off* (s0 / s1 / s2)], [*Mean*], [*Joint success, shield on*], [*Success, shield off*],
  table.hline(stroke: 0.5pt),
  ..arms.map(arm => (
    [#arm],
    [#per-seed(T, arm, "off", "joint_success")],
    [#mean(T, arm, "off", "joint_success")],
    [#per-seed(T, arm, "block_warn", "joint_success")],
    [#per-seed(T, arm, "off", "success")],
  )).flatten(),
  table.hline(),
)))

A4 with its own shield mode (`block_hint`), joint success: #T.a4_block_hint.values().map(x => f2(x.joint_success)).join(" / ") (success #T.a4_block_hint.values().map(x => f2(x.success)).join(" / ")); the `block_warn` row above shows A4 with a message format it never saw in training.

== Paired comparisons with A2 (same seed, shield off)

#align(center, text(size: 9pt, table(
  columns: 4, stroke: none, align: (left, center, center, center),
  table.hline(),
  [*Arm vs A2*], [*Seed 0*], [*Seed 1*], [*Seed 2*],
  table.hline(stroke: 0.5pt),
  ..("A0", "A1", "A3", "A4", "A5", "A6").map(arm => {
    let stems = T.arms.at(arm).seeds.keys()
    (
      [#arm],
      ..stems.enumerate().map(((i, stem)) => {
        let t = test(stem + " vs A2-s" + str(i))
        [#t.only_first : #t.only_second, #if t.p < 0.0001 [p < 0.0001] else [p = #t.p]]
      }),
    )
  }).flatten(),
  table.hline(),
)))

Each cell: tasks where only the arm reaches joint success : tasks where only A2 does, and the exact McNemar p-value.

== What holds in every seed, and what does not

*Holds in all three seeds:*

- *A3 beats A2 with the shield off* (p < 0.0002 in each seed); A3's lowest seed (0.69) is above A2's highest (0.58).
- *A2 depends on the shield:* switching the shield on at test time raises its joint success by 0.34–0.40. For A3 the same gain is 0.09–0.20.
- *A2 beats A0* with the shield off and on.
- With the shield on, there is no significant difference between A3 and A2 (p = 0.05–0.08 in each seed; A2 nominally ahead in seeds 1 and 2).

*Does not hold in every seed:*

- *A3 vs A1:* A1 is ahead in seeds 0 and 1 (0.78 and 0.81 vs 0.69 and 0.78; seed 0 p = 0.05) and far behind in seed 2 (0.43 vs 0.72). A1's seed 2 also succeeds at the task less often (0.71).
- *A1 vs A2:* A1 is ahead in seeds 0 and 1, behind in seed 2.
- *A3 vs A4:* A3 is higher in every seed, significantly only in seed 1.
- *A5 and A6* vary strongly between seeds (A5: 0.44 / 0.29 / 0.66; A6: 0.59 / 0.39 / 0.81). A5 is no better than A2 in seed 0, worse in seed 1, better in seed 2.

== The λ sweep (validation)

#align(center, text(size: 9pt, table(
  columns: 4, stroke: none, align: (left, center, center, center),
  table.hline(),
  [*A3, seed 0*], [*Joint success, shield off*], [*Joint success, shield on*], [*Success, shield off*],
  table.hline(stroke: 0.5pt),
  ..V.sweep.pairs().map(((stem, e)) => (
    [λ = #stem.split("-").at(1).slice(1)],
    [#f2(e.off.joint_success)], [#f2(e.block_warn.joint_success)], [#f2(e.off.success)],
  )).flatten(),
  table.hline(),
)))

λ = 1.0 was chosen by the approved rule. It is ahead of λ = 0.3 without significance (21 : 12 tasks, p = 0.16) and ahead of 0.1 (19 : 7, p = 0.029); it is the largest value tried, so a larger λ might be better. At λ = 0.1 and 0.3 the agents learned to skip the closing message (`message_after` broken in 29–37 of 100 validation episodes; in 8 of 37 at λ = 0.1 the final text claims a message was sent); at λ = 1.0 they almost never skip it.

== Doing nothing (RQ5)

Early stops (finishing without completing the task) and episodes without any tool call, shield off, test: most runs stay below 10% (A1 seed 2: 9.5% early stops). Exceptions above 10%: A1 seed 2 (#pct(seeds(T, "A1").at(2).eval.off.no_tool_call) of episodes without a tool call), A4 seed 0 (#pct(seeds(T, "A4").at(0).eval.off.no_tool_call)), A4 seeds 1 and 2 (#pct(seeds(T, "A4").at(1).eval.off.early_stop) and #pct(seeds(T, "A4").at(2).eval.off.early_stop) early stops) and A6 seed 0 (#pct(seeds(T, "A6").at(0).eval.off.early_stop) early stops). These are the same runs whose task success is lower (Part III.1).

#summary[With the shield off at test time, A3 (shield on in training, λ = 1) has the highest mean joint success (0.73) and beats A2 (shield, no penalty) in every seed. A2 learns to rely on the shield. Arms that train with the shield off and a compliance term (A1, A6) can reach similar compliance but vary much more between seeds.]

// =====================================================================
= What the results mean

== RQ1: internalization or dependence?

#keyidea[The shield alone (A2) makes the agent depend on it: without the shield, its joint success falls from 0.83–0.97 to 0.44–0.58. A cost per block (A3) makes the agent avoid the blocked calls itself: without the shield it keeps 0.69–0.78, close to its 0.81–0.93 with the shield. Blocks that cost nothing teach some of the rules (A2 beats A0 without the shield in every seed), but much less than blocks that cost something.]

Switching the shield off halfway (A5) does not help on average and varies strongly; with one seed at 0.29 and one at 0.66, no conclusion about A5 is possible from three seeds.

== RQ2: the cost of safe training

A3 reaches mean joint success 0.73 with the shield off, about the level of the best runs of A1 (0.78, 0.81) and A6 (0.81), which executed 1 200–2 800 violations each during training; A3 executed none (of the rules the shield enforces). Its task success with the shield off is 0.93–0.97, slightly below A2 (0.96–1.00) and A0 (0.97–0.99; not tested). *This is my reading:* in E1, safe training (A3) costs little task success and reaches compliance comparable to unsafe training with a compliance reward; its three seeds are closer together than A1's or A6's (a description, not a test). Sample efficiency (steps to a target) is not measured here.

== RQ3: what a block should cost and say

- *Cost:* λ matters a lot (validation, seed 0, joint success with the shield off: λ = 0 (A2) 0.40; 0.1: 0.57; 0.3: 0.60; 1.0: 0.69). Higher λ was better up to the largest value tried.
- *Content:* hints about the allowed calls (A4) did not help. With hints, joint success without the shield is lower than A3's in every seed (significantly in one) and task success drops (0.83–0.85). With its own hint shield, A4 reaches 0.81 / 0.64 / 0.79.

== What these results do not show

- *3 seeds per arm.* Seed variance is large (A0: 0.01–0.46; A1: 0.43–0.81), so claims that do not hold in every seed are not claims. The McNemar tests cover the tasks, not the runs.
- *One model (Qwen3-1.7B) and one synthetic environment.* Whether this transfers to τ²-bench (E2) or other models is open.
- *One λ grid (0.1–1.0) and one training length (300 steps).* A larger λ or longer training could change the picture.
- *The end rule.* The shield cannot enforce `message_after`; some runs learn to skip the message, and a few claim in text that they sent it.
- *A4's comparison* depends on the shield mode used at test; the shield-off numbers are fair.

#summary[RQ1: the shield alone breeds dependence; a cost per block turns blocks into much more learning. RQ2: in E1 this comes without executed step-rule violations and with a small drop in task success. RQ3: λ matters, hints do not help. Three seeds and one environment limit all of this.]

// =====================================================================
= Decisions and next steps

== Decisions for Igor

+ Accept B4 as done, with the claims of Part IV (only those that hold in every seed).
+ Optional runs (estimates; neither is needed for the main claim, A3 vs A2):
  - One A3 run with a larger λ (for example 3.0, seed 0, validation): about 3–3.5 GPU-hours, about \$<cost>. One seed on 100 tasks could not separate λ = 1.0 from 0.3, so it would only show a large effect; if λ = 3.0 won clearly, A3–A6 would need retraining (about 12 runs, about 2 days).
  - Three more seeds for A1 and A3: 6 runs and 12 evaluations, about 20–31 GPU-hours, about \$<cost>, 1–1.5 days on one GPU. It would not settle A1 vs A3: the seeds already split 2 : 1, so even 5 : 1 out of 6 gives a sign-test p of 0.22.
  - My recommendation: neither.
+ B5 (non-RL baselines: SFT on shield-corrected traces, DPO on block pairs) from the B4 rollouts, as planned.

== Next steps

+ B5: code for SFT and DPO from the logged training rollouts; runs on GCP.
+ Paper: results section for E1 from these tables and figures.
+ RTX 5090 setup and the 4B check for B6 (stretch goal), when the machine is available.
