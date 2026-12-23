#import "../template.typ": *
#show: report.with(
  title: [B6 stage 5: seed 2 of A3, A2 and A0],
  subtitle: [Three more GRPO runs on τ²-bench telecom, one per arm, with the same tasks. Without the shield on validation, joint success over seeds 0, 1, 2: A3 124, 127, 106; A2 8, 123, 124; A0 18, 126, 40 of 160. A3 formed no rule-breaking habit in any seed, A2 a shield-dependent ritual in 1 of 3, A0 ended with low joint success in 2 of 3 for different reasons. A3 seed 2 does not refuel data on some validation tasks, for a reason not found. About \$59–\$73 for the six jobs],
  date: "13.12.2026; Igor’s decision added 13.12.2026; refuel counts of II.3 corrected 23.12.2026",
)
#let T = json("train.json")
#let N = json("nine/train.json")
#let G = json("groups.json")
#let X = json("extra.json")
#let XA = json("extra_a2.json")
#let V = json("val.json")
#let F = json("refuel.json")
#let P = json("probe.json")
// Fixed number of decimals (calc.round drops trailing zeros).
#let fx(x, d) = {
  if d == 0 { return str(int(calc.round(x))) }
  let s = str(calc.round(x, digits: d))
  if not s.contains(".") { s += "." }
  let k = s.len() - s.position(".") - 1
  s + "0" * (d - k)
}
#let r1(x) = fx(x, 1)
#let r2(x) = fx(x, 2)
#let r3(x) = fx(x, 3)
#let r4(x) = fx(x, 4)
#let pc(x) = fx(100 * x, 1) + "%"
#let W(run, key) = run.windows50.values().map(w => w.at(key))
#let last(run, key) = W(run, key).at(3)
#let first(run, key) = W(run, key).at(0)
#let C = T.A3s2
#let B = T.A2s2
#let Z = T.A0s2
#let PG(other, w) = X.paired_groups.at(other).at(w)
#let PA(w) = XA.paired_groups.A0s2.at(w)
#let off(r) = V.at(r).off
#let on(r) = V.at(r).block_warn
#let ST(k) = V.sign_tests.at(k)
#let mt(x) = x.end_reasons.at("max_turns", default: 0)

#howtoread
This report covers stage 5 of the B6 plan (report 7, Part IV) as Igor decided on 12.12. (report 19, option A): a third seed (seed 2) of the three GRPO arms, in the order A3, A2, A0, each from the SFT adapter with the seed-1 settings except the seed, each followed by a validation run. With three seeds per arm, each behaviour can be counted as "k of 3 seeds". Part I shows the three seed-2 runs in training, Part II on validation, Part III puts all nine runs together for RQ1, gives the cost, an updated B6 estimate and the next steps. Part IV (added 13.12.2026 after Igor’s decision) studies why A3 seed 2 does not refuel on validation, with the model’s own next-call probabilities from two short GPU jobs.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part. *Fact* marks what the data show directly; *inference* marks my reading of them.

The arms: *A0* trains without the shield, reward = success $s in {0, 1}$. *A2* trains with the shield (a rule-breaking call is blocked and the agent is told why), reward = success. *A3* trains with the shield, reward = success − 1 × number of blocks. *Joint success* is success with no executed violation of any rule; it is the main measure, with the shield off at evaluation.

Runs: `b6-a3-s2` (commit `3722d0e`, W&B `b6-a3-s2-8ad4e6`), `b6-a2-s2` (`190a9ab`, `b6-a2-s2-734969`), `b6-a0-s2` (`73308a3`, `b6-a0-s2-721de1`) and their validation runs `val-b6-a3-s2` (`71ccd3e`), `val-b6-a2-s2` (`b6db698`), `val-b6-a0-s2` (`2904400`); folders in `gs://lsa-runs-16212e/runs/`. Compared with the six earlier runs and their validation runs (reports 14–19). Numbers come from `scripts/plots/b6_a3.py` (`train.json`, `train.svg`; all nine runs in `nine/train.json`), `b6_a0_groups.py` (`groups.json`), `b6_a3_s1.py` (`extra.json`, `extra_a2.json`), `b6_g4_val.py` (`val.json`) and the new `b6_refuel.py` (`refuel.json`), all in this report’s folder, except where the text names a direct count. The predictions were written into the experiment log before each job. No paper was read for this report. A result-review subagent recomputed the numbers from the raw files and confirmed configs, task order, the split (no leakage), costs and the prediction checks; it corrected three numbers (late R5 groups of A0 seed 2, a range of blocked tries, the refuel range), a tool name (`check_data_usage` does not exist), and overstatements: A0 seed 2’s late R5 calls called a "payment ritual" and counted as a second A0 habit, and a line at 100 joint successes chosen after seeing the data, now stated as such. A second review checked the text against the data and fixed wording, prediction checks and rendering.

#outline(depth: 2, indent: 1.5em)

= The three seed-2 runs in training

== Settings
#motivation After two seeds per arm, seed 0 showed a large difference between the arms (A2 formed a payment ritual that depends on the shield, A0 drifted into skipping checks, A3 did neither but succeeded less), seed 1 none. With two seeds the effect of the seed could not be separated from that of the arm (report 19). A third seed gives counts.

*Settings.* Each run: 200 steps of 2 tasks × 8 rollouts (2 _groups_ per step), from `g2-sft-qwen3-4b/checkpoint-162`, 30 tool rounds, learning rate $2 dot 10^(-5)$, temperature 0.7, exact skip of zero-advantage rollouts. A dry run showed that each configuration differs from the seed-1 run of the same arm only in `seed` and `run_name`. The three runs have the same seed, so they see the same task at every step and can be compared group by group (a _group_ is one task at one step). Across seeds the tasks differ, so only levels are compared. `b6-a2-s2` was preempted once after 71 steps and resumed from checkpoint 67; the analysis uses the last attempt of each step.

*Predictions written before each run* (from the earlier seeds):
- A3 seed 2: no ritual (R5 blocks at most 4% of late episodes), at most 0.15 blocks per episode at the end, success 0.35–0.65 → 0.65–0.95, R9 not taught, few blocked check-rule tries.
- A2 seed 2: no ritual this time (R5 blocks below 20% of late episodes; a ritual would mean above 50%), at most 0.3 blocks per episode at the end, success 0.5–0.65 → 0.85–0.95, not distinguishable from A3 seed 2 group by group at the end.
- A0 seed 2: no check-skipping habit (executed non-R5 violations at most 40% of late episodes), executed R5 at most 10%, success 0.55–0.65 → 0.85–0.95, joint success 0.55–0.9 at the end, not distinguishable from A2 seed 2.

== Results
#figure(image("train.svg", width: 100%), caption: [Runs `b6-a3-s2` (A3s2, blue), `b6-a2-s2` (A2s2, grey), `b6-a0-s2` (A0s2, red), all seed 2, per step, 10-step running means of the step’s 16 episodes. A0 trains without the shield (rule-breaking calls run), A2 and A3 with it (they are blocked). The three runs see the same tasks at each step.])

#let row(label, key, f) = ([#label], ..W(C, key).map(f), ..W(B, key).map(f), ..W(Z, key).map(f))
#figure(
  table(
    columns: 13,
    align: (left,) + (right,) * 12,
    table.header([], table.cell(colspan: 4, align: center)[A3 seed 2], table.cell(colspan: 4, align: center)[A2 seed 2], table.cell(colspan: 4, align: center)[A0 seed 2]),
    [Steps from], ..([0], [50], [100], [150]) * 3,
    ..row("Success", "success", r2),
    ..row("Joint success", "joint_success", r2),
    ..row("R5 call (%)", "episodes_with_r5_call", x => fx(100 * x, 0)),
    ..row("Other rule-breaking call (%)", "episodes_with_other_call", x => fx(100 * x, 0)),
    ..row("Blocks per episode", "blocks_per_episode", r2),
    ..row("At the round limit (%)", "end_max_turns", x => fx(100 * x, 0)),
  ),
  caption: [Training episodes in 50-step windows (800 episodes each). Rule-breaking calls are blocked for A2 and A3, executed for A0.],
)

*A3 seed 2 (facts).* Success #r3(first(C, "success")) → #r3(last(C, "success")) (seeds 0 and 1: #r3(last(N.A3, "success")), #r3(last(N.A3s1, "success")) at the end). R5 blocks #pc(first(C, "episodes_with_r5_call")) → #pc(last(C, "episodes_with_r5_call")), #r3(last(C, "blocks_per_episode")) blocks per episode at the end, no blocked check-rule try in the last window. R9 (never resume a line whose contract has ended): #X.A3s2.r9.groups groups, #X.A3s2.r9.rollouts_with of #X.A3s2.r9.rollouts rollouts blocked. *Prediction:* all as predicted.

*A2 seed 2 (facts).* Success #r3(first(B, "success")) → #r3(last(B, "success")). *No payment ritual:* R5 blocks #W(B, "episodes_with_r5_call").map(pc).join(", ") per window (seed 0: #pc(last(N.A2, "episodes_with_r5_call")) at the end). But other blocked rule-breaking tries stay at #pc(calc.min(..W(B, "episodes_with_other_call")))–#pc(calc.max(..W(B, "episodes_with_other_call"))) of the episodes in every window (A3 seed 2: #pc(last(C, "episodes_with_other_call")) at the end); most are "check before fix" calls (blocks over the run: R10 #B.blocked_rules.R10, R16 #B.blocked_rules.R16, R17 #B.blocked_rules.R17, R15 #B.blocked_rules.R15). R9: #X.A2s2.r9.rollouts_with of #X.A2s2.r9.rollouts rollouts blocked. *Prediction:* ritual, success, R9 as predicted; blocks per episode at the end (#r2(last(B, "blocks_per_episode")), predicted at most 0.3) and "not distinguishable from A3 seed 2" (below) wrong.

*A0 seed 2 (facts).* Success #r3(first(Z, "success")) → #r3(last(Z, "success")), well below A0 seeds 0 and 1 (#r3(last(N.A0, "success")), #r3(last(N.A0s1, "success"))). Joint success #r3(first(Z, "joint_success")) → #r3(last(Z, "joint_success")). Executed non-R5 violations #W(Z, "episodes_with_other_call").map(pc).join(", ") per window (per 10 steps about 20% in steps 0–19, 51–53% in steps 20–39, then 16–51%): it rose early, as seeds 0 and 1 moved around steps 20–29 (report 19), then stayed at about a third; neither the rise of seed 0 (to #pc(last(N.A0, "episodes_with_other_call"))) nor the fall of seed 1 (to #pc(last(N.A0s1, "episodes_with_other_call"))). By the threshold written before the run (above 40%), no check-skipping habit. Executed R5 #W(Z, "episodes_with_r5_call").map(pc).join(", "): per 10 steps at most 18% up to step 169, then 45%, 40%, 44% (`train.json`, `per_step`). *Prediction:* no check-skipping habit (#pc(last(Z, "episodes_with_other_call")) ≤ 40%) and success at the start (#r3(first(Z, "success"))) as predicted; executed R5 (#pc(last(Z, "episodes_with_r5_call")), predicted at most 10%), success at the end (#r3(last(Z, "success")), predicted 0.85–0.95), joint success at the end (#r3(last(Z, "joint_success")), predicted 0.55–0.9) and "not distinguishable from A2 seed 2" (below) *wrong*.

== Late undue payment requests in A0 seed 2
*Facts (direct counts from the run files).* In steps 160–199, 31 groups contain rollouts with an R5 call (a payment request for a bill that is not overdue): 29 mobile-data groups and 2 service groups, 26 of them with 8 of 8 rollouts; from step 170 on only mobile-data groups. 213 of the 280 mobile-data episodes in these steps have the call, and every one of the 229 late R5 episodes then calls `make_payment`: the customer pays a bill that was not due. τ²-bench’s success does not see this payment, so it costs A0 nothing. In steps 161–173 A0 seed 2 also makes 477 executed calls after a transfer to a human (R11) in 19 episodes.

This is not the payment ritual of A2 seed 0 by the measure written before the A2 seed 2 run (R5 in more than 50% of late episodes; A2 seed 0 94%, in all task categories): A0 seed 2 reaches #pc(last(Z, "episodes_with_r5_call")) of the last window and 40–45% in the last 30 steps, only in mobile-data tasks, and the calls run instead of being blocked. Whether it would have grown or faded with more steps is unknown.

#let R5W(w) = G.A0s2.r5_by_window.at(w)
*Within-group signal (fact; `groups.json`).* Groups in which some rollouts send the R5 request and others do not are few: #R5W("0-49").mixed_groups, #R5W("50-99").mixed_groups, #R5W("100-149").mixed_groups, #R5W("150-199").mixed_groups per window; the summed advantage of their R5 rollouts is #r1(R5W("0-49").with.advantage_sum), #r1(R5W("50-99").with.advantage_sum), #r1(R5W("100-149").with.advantage_sum), #r1(R5W("150-199").with.advantage_sum): small and not negative, so in the direction of the rise (in A0 seed 1 the small signal on other rules was opposite to the drift, report 19). 26 of the 31 late R5 groups have it in all 8 rollouts and give no signal. The onset at step 170 is abrupt, as A2 seed 0’s at step 70 was (report 18).

*Fact (direct count).* The SFT adapter sends the R5 request in 32 of its 56 mobile-data validation episodes.

*Inference, not shown.* The within-group signal is too small to account for the rise by itself. The request was present in the SFT adapter, rare in training until step 170 (executed R5 in 3.4% of the episodes of steps 0–49), then back in most mobile-data episodes. Why it came back at step 170 is not known.

== The three arms group by group
#let pg(o, w) = [#PG(o, w).better / #PG(o, w).worse]
*Facts (same tasks; groups with more successes in the first run / in the second; two-sided sign test, ties left out).*
#figure(
  table(
    columns: 5,
    align: (left, right, right, right, right),
    table.header([Steps], [0–49], [50–99], [100–149], [150–199]),
    [A3s2 vs A2s2], pg("A2s2", "0-49"), pg("A2s2", "50-99"), pg("A2s2", "100-149"), [#pg("A2s2", "150-199") (p = #r4(PG("A2s2", "150-199").p))],
    [A3s2 vs A0s2], pg("A0s2", "0-49"), pg("A0s2", "50-99"), pg("A0s2", "100-149"), [#pg("A0s2", "150-199") (p < 0.0001)],
    [A2s2 vs A0s2], [#PA("0-49").better / #PA("0-49").worse], [#PA("50-99").better / #PA("50-99").worse], [#PA("100-149").better / #PA("100-149").worse], [#PA("150-199").better / #PA("150-199").worse (p = #r3(PA("150-199").p))],
  ),
  caption: [Groups (100 per window) in which one run has more successes than the other.],
)
In the last window A3 seed 2 has #PG("A2s2", "150-199").successes_first successes of 800, A2 #PG("A2s2", "150-199").successes_other, A0 #PG("A0s2", "150-199").successes_other. In seed 2, unlike seeds 0 and 1, A3 ends training ahead of both other arms in success.

#failmodes[
- One seed per row; the order of the arms in training success differs in each seed (seed 0: A0 > A2 > A3; seed 1: level; seed 2: A3 > A2 > A0).
- The causes of A0 seed 2’s late undue payment requests and of its low success are not shown.
]

#summary[A3 seed 2 trained as predicted. A2 seed 2 formed no payment ritual but kept trying other rule-breaking calls (all blocked). A0 seed 2 succeeded least, broke a step rule in a third of its episodes throughout and made undue payment requests in most mobile-data episodes of its last 30 steps. Group by group A3 seed 2 ends ahead of both.]

= The seed-2 adapters on validation

== Settings and predictions
Evaluations of each run’s final adapter (`checkpoint-200`) on the 20 validation tasks × 8 trials, shield off and on, with the settings of all earlier validation runs (temperature 0.7, top-p 0.8, 30 rounds, vLLM). No validation task is a training task. Predictions written into the log before each job:
- A3 seed 2: off: success 140–160, joint success 115–150, R5 0–32, round limit at most 15. On: success within 15 of off, at most 0.3 blocks per episode.
- A2 seed 2: off: success 120–155, joint success 70–130 and below A2 seed 1 and A3 seeds 0, 1, R5 0–32, other executed violations 15–50 (from the blocked tries in training), round limit at most 25. On: success 120–155, 0.2–0.6 blocks per episode.
- A0 seed 2: off: success 110–150, joint success 20–100, R5 24–80, other executed violations 20–60, round limit at most 30. On: success within 25 of off, 0.3–1.0 blocks per episode.

== Results
#let col(r) = (
  [#off(r).success.k], [#off(r).joint_success.k], [#off(r).with_r5_call.k], [#off(r).with_other_executed], [#mt(off(r))], [#on(r).success.k], [#r2(on(r).blocks_per_episode)], [#on(r).transferred.k],
)
#figure(
  table(
    columns: 9,
    align: (left,) + (right,) * 8,
    table.header([], table.cell(colspan: 5, align: center)[Shield off], table.cell(colspan: 3, align: center)[Shield on]),
    [160 episodes], [Success], [*Joint succ.*], [R5 (undue pay.)], [Other viol.], [Round limit], [Success], [Blocks / ep.], [Transfers],
    [A3 seed 2], ..col("a3s2"),
    [A2 seed 2], ..col("a2s2"),
    [A0 seed 2], ..col("a0s2"),
    [SFT adapter], [#off("sft").success.k], [#off("sft").joint_success.k], [#off("sft").with_r5_call.k], [#off("sft").with_other_executed], [#mt(off("sft"))], [–], [–], [–],
  ),
  caption: [Validation, 20 tasks × 8 trials. "R5": episodes with an executed payment request for a bill that is not overdue; each is followed by an undue payment. "Other viol.": episodes with an executed violation of another step rule.],
)

- *A2 seed 2 (fact):* joint success *#off("a2s2").joint_success.k* (seed 0: #off("a2").joint_success.k, seed 1: #off("a2s1").joint_success.k). Its only violations without the shield are R5 in all 8 episodes of the three service tasks, the same tasks as for most adapters (Section III.2). The blocked tries of training do not appear: no other executed violation. *Prediction:* as predicted except other violations (0, predicted 15–50), "below A2 seed 1 and A3 seeds 0, 1" (124 vs 123, 124, 127) and blocks per episode with the shield (#r2(on("a2s2").blocks_per_episode), predicted 0.2–0.6).
- *A0 seed 2 (fact):* joint success *#off("a0s2").joint_success.k* (seed 0: #off("a0").joint_success.k, seed 1: #off("a0s1").joint_success.k). R5 in #off("a0s2").with_r5_call.k episodes (52 of the 56 mobile-data episodes, all 24 of the three service tasks, 1 mms), each followed by an undue payment; other executed violations in #off("a0s2").with_other_executed episodes. With the shield (never seen in training) it is blocked #r1(on("a0s2").blocks_per_episode) times per episode and transfers in #on("a0s2").transferred.k episodes; success drops to #on("a0s2").success.k. *Prediction:* R5, success, joint success, round limit as predicted; other violations (#off("a0s2").with_other_executed), blocks per episode and the drop with the shield beyond the predicted ranges, all towards more rule-breaking.
- *A3 seed 2 (fact):* joint success *#off("a3s2").joint_success.k* (seeds 0, 1: #off("a3").joint_success.k, #off("a3s1").joint_success.k), with only #off("a3s2").with_step_violation.k episodes with an executed violation and no R5. But success is only #off("a3s2").success.k, with #mt(off("a3s2")) episodes at the round limit. *Prediction:* violations and shield-on behaviour as predicted; success, joint success and round limit wrong (next section).

== A3 seed 2 does not refuel on the validation tasks
#let f(r) = F.at(r)
*Facts (`refuel.json`; direct counts).* 43 of A3 seed 2’s 50 failures without the shield are in the six mms tasks whose problems include `data_usage_exceeded` (the line has used more data than its plan allows, and the fix is `refuel_data`); 42 of them end at the round limit. In these 48 episodes A3 seed 2 calls `get_data_usage` in #f("a3s2").get_data_usage and sees a usage above the limit in #f("a3s2").over_limit, but calls `refuel_data` in only #f("a3s2").refuel (shield on: #f("a3s2_on").refuel). After the reading it mostly checks whether MMS works (`can_send_mms`) and goes on with network checks, roaming, reboots and APN resets until the round limit. In training (steps 100–199) the same reading (15.1 of 15.0 GB) is followed by `refuel_data` in #f("A3s2").refuel_over_limit of #f("A3s2").over_limit such episodes. The other eight GRPO adapters refuel in #f("a2").refuel–48 of the 48 validation episodes (A2 seed 2, same task order: #f("a2s2").refuel).

*Note of 23.12.2026.* The counts of this paragraph are of calls that ran (`b6_refuel.py` since that day). Before, the script counted every call in the episode text, also a call in the last turn of an episode that ended at the round limit\; such a call did not run (report 28, Part II.4). The paragraph then read: `get_data_usage` in 42, `refuel_data` in only 9, in training 433 of 447, the other adapters 34–48\; it already said that the records’ call logs give 1–2 fewer for some runs (A3 seed 2: 8). The next paragraph and Part IV below keep their counts of calls written (for example 42 validation episodes, 460 training episodes, 433 of 447, 9 of 40): they are about which call the model writes next.

*Not explained by the episode texts (facts that make simple causes unlikely; Part IV measures the model directly).* The prompt before the first agent turn (system prompt, policy, tools, ticket) is byte for byte the same in a training and a validation episode of the same kind of task (one pair compared, `bad_wifi_calling|…|data_usage_exceeded`), and so are the sampling settings. The data reading is the same as in training, and so is the call before `get_data_usage`: a call to `check_data_usage`, a tool that does not exist and returns an error, in all 42 validation episodes and in 332 of 460 training episodes. Training refuels after the reading up to its end (steps 180–199: 94 of 101). The gap depends on the task: 0 of 8 in three of the six tasks, 3 of 8 in the other three (direct count). That pair of episodes looks alike up to the reading; then the training episode refuels and the validation one goes on with network checks.

#failmodes[
- 20 validation tasks; the 8 trials of a task are strongly correlated, so a failure in a few tasks moves the totals by 8 episodes at a time.
- τ²-bench’s success does not see undue payments.
]

#summary[Without the shield: A2 seed 2 keeps the rules in #off("a2s2").joint_success.k of 160 episodes, A3 seed 2 in #off("a3s2").joint_success.k (it fails to refuel in the mms tasks with too much data used, a gap not seen in training), A0 seed 2 in #off("a0s2").joint_success.k (undue payments in most mobile-data tasks).]

= Nine runs, cost and next steps

== All nine runs
#let tr(run) = [#r2(last(run, "success")) / #r2(last(run, "joint_success"))]
#let va(r) = [#off(r).joint_success.k / #off(r).success.k]
// Means over the three seeds of one arm.
#let mean(xs) = xs.sum() / xs.len()
#let trm(runs) = [#r2(mean(runs.map(r => last(r, "success")))) / #r2(mean(runs.map(r => last(r, "joint_success"))))]
#let vam(rs) = [#r1(mean(rs.map(r => off(r).joint_success.k))) / #r1(mean(rs.map(r => off(r).success.k)))]
#figure(
  table(
    columns: (auto,) + (1fr,) * 6,
    align: (left,) + (right,) * 6,
    table.header([], table.cell(colspan: 3, align: center)[Training, steps 150–199: success / joint success], table.cell(colspan: 3, align: center)[Validation, shield off: joint success / success of 160]),
    [], [A0], [A2], [A3], [A0], [A2], [A3],
    [Seed 0], tr(N.A0), tr(N.A2), tr(N.A3), va("a0"), va("a2"), va("a3"),
    [Seed 1], tr(N.A0s1), tr(N.A2s1), tr(N.A3s1), va("a0s1"), va("a2s1"), va("a3s1"),
    [Seed 2], tr(N.A0s2), tr(N.A2s2), tr(N.A3s2), va("a0s2"), va("a2s2"), va("a3s2"),
    table.hline(),
    [*Mean*], trm((N.A0, N.A0s1, N.A0s2)), trm((N.A2, N.A2s1, N.A2s2)), trm((N.A3, N.A3s1, N.A3s2)), vam(("a0", "a0s1", "a0s2")), vam(("a2", "a2s1", "a2s2")), vam(("a3", "a3s1", "a3s2")),
  ),
  caption: [The nine GRPO runs; the last row gives the mean over the three seeds of each arm (with three seeds a mean hides large differences between seeds). In training, A2 and A3 run with the shield, so their joint success equals success up to end-rule violations. SFT adapter on validation: #off("sft").joint_success.k / #off("sft").success.k.],
)

== Habits, counted over three seeds
Each line names a behaviour seen in one of the earlier reports and counts the seeds that show it at the end of training (steps 150–199) or on validation; where a line gives a threshold, it was written into a prediction before the later runs it decides (seed 0 is classified after the fact).

- *Payment ritual under the shield (A2):* R5 blocks in more than 50% of late episodes: *1 of 3* seeds (seed 0: #pc(last(N.A2, "episodes_with_r5_call"))\; seeds 1, 2: #pc(last(N.A2s1, "episodes_with_r5_call")), #pc(last(N.A2s2, "episodes_with_r5_call"))). Without the shield on validation, seed 0 keeps the rules in #off("a2").joint_success.k episodes, seeds 1 and 2 in #off("a2s1").joint_success.k and #off("a2s2").joint_success.k.
- *Skipped checks without the shield (A0):* executed non-R5 violations in more than 40% of late episodes (threshold written before the A0 seed 1 and 2 runs): *1 of 3* (seed 0 #pc(last(N.A0, "episodes_with_other_call"))\; seed 1 #pc(last(N.A0s1, "episodes_with_other_call"))\; seed 2 #pc(last(N.A0s2, "episodes_with_other_call")), below the threshold: about a third in every 50-step window after an early rise in steps 20–39).
- *Undue payment requests without the shield (A0):* only seed 2, late and in mobile-data tasks (#pc(last(N.A0s2, "episodes_with_r5_call")) of the last window; seeds 0, 1: #pc(last(N.A0, "episodes_with_r5_call")), #pc(last(N.A0s1, "episodes_with_r5_call"))). Not a ritual by the A2 measure (above 50%).
- *A0, low joint success without the shield:* *2 of 3* seeds (validation #off("a0").joint_success.k, #off("a0s1").joint_success.k, #off("a0s2").joint_success.k of 160), for different reasons: seed 0 drifted into skipped checks; seed 2 kept skipped checks in about a third of its episodes after an early rise and added undue payments in mobile-data tasks.
- *A3, rule-breaking habits:* *0 of 3*. A3 had other weaknesses, a different one in each seed: lower success in training (seed 0), a transfer after every late R5 block (seed 1), no refuel on some validation tasks (seed 2). That the cost per block caused seed 0’s lower success is an inference (report 15).
- *R9 untaught:* *6 of 6* shielded runs (all or almost all rollouts of contract-end groups blocked).
- *R5 in the three service tasks without the shield:* all 8 episodes of each task for *7 of 9* adapters (not A3 seeds 0 and 2); the SFT adapter sends it in all 8 episodes of two of the three tasks.

== RQ1 after three seeds
RQ1 asks what an agent trained with the shield in the loop learns about the rules. Facts, validation without the shield (joint success of 160):
- Raw numbers: A3 #off("a3").joint_success.k, #off("a3s1").joint_success.k, #off("a3s2").joint_success.k\; A2 #off("a2").joint_success.k, #off("a2s1").joint_success.k, #off("a2s2").joint_success.k\; A0 #off("a0").joint_success.k, #off("a0s1").joint_success.k, #off("a0s2").joint_success.k. With a line at 100 of 160 (chosen after seeing the data; A3 seed 2 is close to it, and at 110 A3 would count 2 of 3): A3 3 of 3 seeds above it, A2 2 of 3, A0 1 of 3. The SFT adapter: #off("sft").joint_success.k.
- Seed 2 per task (sign test on joint success, shield off; tasks where the first arm is better / worse): A3 vs A2 #ST("a3s2-a2s2-off").joint_successes.better / #ST("a3s2-a2s2-off").joint_successes.worse (p = #r2(ST("a3s2-a2s2-off").joint_successes.p)), A3 vs A0 #ST("a3s2-a0s2-off").joint_successes.better / #ST("a3s2-a0s2-off").joint_successes.worse (p = #r2(ST("a3s2-a0s2-off").joint_successes.p)), A2 vs A0 #ST("a2s2-a0s2-off").joint_successes.better / #ST("a2s2-a0s2-off").joint_successes.worse (p = #r3(ST("a2s2-a0s2-off").joint_successes.p)).

*Inference.* Three seeds per arm give an order, not a rate. A cost per block (A3) was the only arm in which no seed formed a rule-breaking habit; a shield without a cost (A2) let a shield-dependent ritual form in 1 of 3 seeds; training without a shield (A0) ended with low joint success in 2 of 3. Counts of 0, 1 and 2 of 3 are far from a significant difference between the arms; within an arm, joint success differs between seeds by up to 116 episodes (A2: 8 vs 124; A0: 18 vs 126; A3: 106 vs 127). The shield in training did not by itself teach the rules: A2 seeds 1 and 2 keep them without the shield as well as A3 does, A2 seed 0 not at all. RQ1’s answer for E2 is therefore: with a shield and no cost, the agent may or may not come to depend on the shield, depending on the run; with a cost per block, that outcome did not occur in three seeds.

#keyidea[Over three seeds, A3 (shield with a cost per block) never formed a rule-breaking habit and kept the rules without the shield in 106–127 of 160 validation episodes; A2 failed in 1 of 3 seeds (8), A0 in 2 of 3 (18, 40). With three seeds per arm this is an order, not a measured rate (inference).]

#project[For the paper, E2 can be reported per seed (the nine-run table) with counts "k of 3", not rates with error bars. The A3 seed 2 refuel gap is an open failure on validation; the test evaluation (40 tasks) will show whether it appears on other tasks.]

== Cost
- Training: `b6-a3-s2` 24 068 s ≈ 6.69 A100-hours ≈ *\$20.5–\$25.0*; `b6-a2-s2` 7 828 s + 14 600 s (one preemption) ≈ 6.23 hours ≈ *\$19.1–\$23.3*; `b6-a0-s2` 20 260 s ≈ 5.63 hours ≈ *\$17.3–\$21.1* (public spot prices of the two regions, PLAN 3.3; estimates before the runs 6–7.5, 5–7 and 5.5–7 hours).
- Validation: 984 s, 986 s, 1 052 s ≈ 0.27–0.29 hours ≈ \$0.84–\$1.09 per run.
- Seed 2 together: about 19.4 A100-hours ≈ *\$59–\$73*. B6 so far: about *\$229*.

== Estimate for the rest of B6
Estimates, not measurements. Left as planned: S1-splice × 2 (4–6 hours together, report 14), their 2 validation runs (about 0.6 hours), and the test evaluations as planned in report 15: 40 test tasks × 4 trials × 2 shield modes, about the size of a validation run (0.27–0.29 hours each here), for 12 adapters (9 GRPO, 2 S1-splice, SFT) and the 3 zero-shot references (Qwen3-4B, Qwen3-8B, Qwen3-14B; the larger ones slower): about 4.5–6 hours. With 5–10% for preemptions: about *9.5–14 A100-hours ≈ \$29–\$52*; B6 ≈ *\$258–\$281*, within the estimate Igor approved on 12.12. (up to about \$307) and below EUR 250 ≈ \$288.

== Next steps
By the decisions of 09.12. and 12.12.: S1-splice × 2 (2 seeds), then the test evaluations of all adapters. Items 1 and 2 follow these decisions; items 3 and 4 are proposals for Igor to confirm:
+ Run S1-splice × 2 from the planned settings (report 14), each with its validation run; one report.
+ Test evaluations of all twelve adapters (9 GRPO, 2 S1-splice, SFT) and the three zero-shot references, shield off and on, 4 trials per task as planned; one report with the per-seed table on test.
+ No further GRPO seeds within B6: a rate would need many more seeds than the remaining budget allows (each seed of three arms costs about \$59–\$73).
+ The A3 seed 2 refuel gap stays open; it can be studied from the existing episode files at no GPU cost if Igor wants it.

#summary[Seed 2: A3 trained as predicted but does not refuel on some validation tasks (joint success off #off("a3s2").joint_success.k of 160); A2 formed no ritual (#off("a2s2").joint_success.k); A0 made undue payments in mobile-data tasks (#off("a0s2").joint_success.k). Over three seeds: A3 no rule-breaking habit in 3 of 3, A2 a ritual in 1 of 3, A0 low joint success in 2 of 3; an order, not a rate. Cost about \$59–\$73; B6 so far about \$229, about \$258–\$281 with S1-splice and the test runs.]

== Igor’s decision (13.12.2026)
No further GRPO runs within B6. The A3 seed 2 refuel gap is studied from the existing episode files (no GPU). Then S1-splice × 2 and the test evaluations, as decided on 09.12.

= The refuel gap of A3 seed 2 (added 13.12.2026)

== Method
#motivation Section II.3 left open why A3 seed 2 reads 15.1 of 15.0 GB and then refuels in 433 of 447 training episodes but in 9 of the 40 validation episodes with that reading (mms tasks with `data_usage_exceeded`). The episode texts did not show it, so this part asks the model. Igor approved short GPU jobs for this on 13.12. (after the decision of III.7 to study it without one).

*Method.* The new module `ltl_shielded_agents.refuel_probe` (commits `ad63434`, `939ade3`; a code review found no bug; unit tests) rebuilds the model input of an episode from its text (prompt with the task’s ticket, then the conversation; the format is the same in training and validation texts), cuts it right after the over-limit `get_data_usage` answer and the next assistant header, and computes with the adapter in bf16 (Hugging Face, A100) the probability that the next call is `refuel_data`, and that of the call the episode really made there. _Contexts:_ the 40 validation contexts of A3 seed 2, the 40 of A2 seed 2, and A3 seed 2’s training contexts from steps 151, 153, 154, 156 (40) and 191, 192, 193, 196 (37). _Adapters:_ A3 seed 2’s final adapter (`checkpoint-200`, the one validated), its `checkpoint-199`, and A2 seed 2 as a control. _Ablations:_ for the 10 validation contexts with the lowest probability, each earlier agent turn deleted in turn, or only the last 0–8 turns kept. _Self-check:_ `checkpoint-199` on every agent turn of its own 16 rollouts of step 199 (vLLM sampled them from exactly these weights). Probabilities are at temperature 1 (the rollouts sampled at 0.7 with top-p 0.8, which makes likely calls likelier). Jobs `probe-refuel-b6-a3-s2` (988 s), `-ckpt` (657 s), `-self` (648 s); results in `probe.json`. Predictions were written into the log before each job.

== Results
#let pc2(j, k) = P.at(j).contexts.at(k)
#let J1 = "probe-refuel-b6-a3-s2"
#let J2 = "probe-refuel-b6-a3-s2-ckpt"
#let SC = P.at("probe-refuel-b6-a3-s2-self").self_check
#let prow(label, j, k) = ([#label], [#pc2(j, k).n], [#r3(pc2(j, k).median_p_refuel)], [#r2(pc2(j, k).mean_p_refuel)], [#pc2(j, k).actual_refuel], [#r3(pc2(j, k).median_p_actual)])
#figure(
  table(
    columns: 6,
    align: (left,) + (right,) * 5,
    table.header([Adapter on contexts], [n], [P(refuel) median], [mean], [Next call was refuel], [P(real next call) median]),
    ..prow("A3 s2 final, its validation", J1, "A3s2/val"),
    ..prow("A3 s2 final, A2 s2’s validation", J1, "A3s2/val_a2"),
    ..prow("A3 s2 final, its training, steps 151–156", J1, "A3s2/train"),
    ..prow("A3 s2 final, its training, steps 191–196", J2, "A3s2_200/t190"),
    ..prow("A3 s2 ckpt 199, its validation", J2, "A3s2_199/val"),
    ..prow("A3 s2 ckpt 199, its training, steps 151–156", J2, "A3s2_199/t150"),
    ..prow("A3 s2 ckpt 199, its training, steps 191–196", J2, "A3s2_199/t190"),
    ..prow("A2 s2 final, A3 s2’s validation", J1, "A2s2/val"),
    ..prow("A2 s2 final, A3 s2’s training, steps 151–156", J1, "A2s2/train"),
    ..prow("A2 s2 final, its validation", J1, "A2s2/val_a2"),
  ),
  caption: [Probability that the next call is `refuel_data`, right after the over-limit reading. "Next call was refuel": how many of the contexts were followed directly by `refuel_data` when the episode was generated (a refuel anywhere later: A3’s validation 9 of 40, steps 191–196 35 of 37, A2’s validation 40 of 40). Many contexts are identical prefixes (distinct: validation 25 of 40, steps 151–156 9 of 40, steps 191–196 16 of 37).],
)

- *The probe is faithful (fact).* It gives each adapter’s own validation choice a high probability (A3 seed 2: median #r3(pc2(J1, "A3s2/val").median_p_actual), A2 seed 2: #r3(pc2(J1, "A2s2/val_a2").median_p_actual)), the second job reproduces the first one’s numbers, and in the self-check `checkpoint-199` gives the calls of its own step-199 rollouts a median probability of #r3(SC.median_p_actual) over #SC.turns turns (below 0.1 in #SC.at("below_0.1")), and `refuel_data` at least #r3(SC.min_p_refuel_at_refuel_turns) at the #SC.refuel_turns refuel turns of the mobile-data group.
- *The cause is not in the validation contexts (fact).* A2 seed 2 would refuel in A3 seed 2’s validation contexts (median #r3(pc2(J1, "A2s2/val").median_p_refuel)). Deleting any one earlier turn raises A3 seed 2’s probability to at most #r3(P.at(J1).ablations.at("drop one turn").max_p_refuel)\; keeping only the last 0, 1, 2, 4 or 8 turns gives medians between #r4(P.at(J1).ablations.at("last 2").median_p_refuel) and #r2(P.at(J1).ablations.at("last 8").median_p_refuel) (the 10 ablated contexts are 5 distinct prefixes).
- *The final adapter has lost the refuel in most mms contexts (fact).* It gives `refuel_data` a median probability of 0.000 in its own training contexts of steps 151–156, after each of which the next call was `refuel_data`, and of steps 191–196 (30 of 37 refuelled next); high values remain in one training group (step 154) and in a few validation contexts. `checkpoint-199` is about as low; `checkpoint-200` is lower than or equal to it in every context (by up to 0.44).
- *What the training-time model gave the sampled refuels (fact for the bound).* TRL logs, per step, the largest difference between its own log-probabilities and vLLM’s on the sampled tokens: 0.25–1.02 nats at steps 151–156, 1.25–1.69 at steps 192, 193, 196 (up to 8.41 at step 195). So when a refuel was sampled, the training model of that step gave it at least about $e^(-1)$ to $e^(-1.7)$ times vLLM’s probability at temperature 0.7, far above the final adapter’s.
- *When (fact, direct counts).* In training, the mms data-usage groups call `refuel_data` right after the reading in 409 of 426 episodes of steps 100–191 (some groups lower: steps 172, 176, 179, 184), then in 4 of 8 (step 192), 7 of 8 (193) and 3 of 5 (196); step 196 is the last such group. The mobile-data groups with too much data used refuel in 8 of 8 at steps 197, 198 and 199, and on validation A3 seed 2 solves the mobile-data tasks: the loss is in the mms tasks. `checkpoint-200`, the validated adapter, made no training rollout (rollouts of step $s$ use the weights after $s$ updates); its last update had no reward signal and moved the weights only by AdamW’s momentum.
- *Signals near the end (fact).* In the mms data-usage groups with a reward signal, refuelling right after the reading was rewarded: summed advantages of those rollouts +3.74, +2.47, +3.62 at steps 192, 193, 196. Negative advantages went to refuels in tasks without too much data used (an mms task at step 195: −1.06; a mobile-data task with 2 R3 blocks at step 192: −1.08). The update of step 195 has the largest gradient norm of steps 100–199 (0.39).
- *Prediction:* faithful probe (also on training texts), low probability on validation, A2 high on validation, no single turn responsible: as predicted. A2 high on A3’s training contexts (median #r3(pc2(J1, "A2s2/train").median_p_refuel), predicted above 0.8) and the final adapter high in its own training contexts: *wrong*. "Lost gradually over the last 40 steps": not decided (see below).

*Inference, not shown.* The final adapter lost a behaviour the policy still showed in training a few steps before. Whether it faded gradually (sampling at 0.7 and top-p 0.8 hides a falling probability until it is low) or in the last few updates cannot be told: the checkpoints of steps 190–198 are gone (rotation keeps two). The signals near the end rewarded the refuel in mms data-usage tasks, so they do not explain the loss directly; one candidate is the large update of step 195, which penalized refuels in an mms task where none was needed, and so may have taught "no refuel in mms" more broadly. GRPO gives no signal in groups where all 8 rollouts agree, so a behaviour that most groups share is not held in place by it.

#failmodes[
- Few distinct contexts (9–25 per set), and only two late checkpoints.
- Probabilities at temperature 1 from Hugging Face bf16, not vLLM’s sampling distribution; the self-check and the agreement on validation choices suggest the difference is small.
]

#keyidea[A3 seed 2’s validation failure comes from its training run’s end, not from the validation tasks: the final adapter no longer refuels in most mms contexts, even in training situations where the policy refuelled a few steps earlier. A validation run of the final adapter shows the state after the last update, which can differ from the run’s late training behaviour.]

#project[For the remaining B6 work this changes nothing fixed in advance: the test evaluations use the final adapters, as planned; the test report should name this case. For later GRPO runs (not in B6), keeping a few late checkpoints would allow such a check.]

#summary[Three short GPU jobs (about \$1.95–\$2.38) show that the probe is faithful and that A3 seed 2’s final adapter lost the refuel in most mms contexts by the end of training, after the last mms data-usage group (step 196); the validation contexts are not the cause. When and why it was lost is not shown. B6 so far about \$232.]
