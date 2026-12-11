#import "../template.typ": *
#show: report.with(
  title: [B6 stage 5: A0 seed 0 (no shield, reward = success)],
  subtitle: [Without a shield, GRPO did not learn A2's payment ritual, but it learned to skip the checks that five rules ask for before a fix. On validation without the shield the A0 adapter succeeds in 160 of 160 episodes and keeps the rules in 18 (A2: 8, A3: 124). The run took 5.7 hours, about \$18],
  date: "10.12.2026; Igor’s decisions added 11.12.2026",
)
#let T = json("train.json")
#let G = json("groups.json")
#let V = json("val.json")
#let A0 = T.A0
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
#let K(run, cat, key) = run.categories_by_window.at("150-199").at(cat).at(key)
#let last(run, key) = W(run, key).at(3)
#let first(run, key) = W(run, key).at(0)

#howtoread
This report covers the second run of stage 5 of the B6 plan (report 7, Part IV), as Igor decided on 09.12. (report 15): arm A0, seed 0, from the SFT adapter, 200 steps. A0 trains without a shield and with the reward = success, so it is the reference for RQ1: does A2's dependence on the shield come from the shield? Part I compares the training run with A2 and A3 (same seed, same tasks) and finds what keeps A0's joint success low. Part II evaluates the final adapter on validation with the shield on and off, next to the SFT, A2 and A3 adapters. Part III says what A0 means for RQ1, gives the cost, a new B6 estimate and the next run.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

Runs: `b6-a0-s0` (commit `278cf7a`; the resume after a preemption ran at commit `372ba9f` with the same code) and its validation `val-b6-a0-s0` (commit `fa7c6e7`), folders in `gs://lsa-runs-16212e/runs/`; compared with `b6-a2-s0`, `b6-a3-s0`, `g2-val-sft-qwen3-4b`, `g4-val-b6-a2-s0` and `val-b6-a3-s0` (reports 12, 14, 15). Numbers come from three scripts in `scripts/plots/`: `b6_a3.py` (`train.json`, `train.svg`), `b6_a0_groups.py` (`groups.json`) and `b6_g4_val.py` (`val.json`), all next to this report, except where the text names a direct count in the run files. The prediction for training and the validation plan and prediction were written into the experiment log before each job. No paper was read for this report. A result-review subagent recomputed the numbers from the raw files; it confirmed them and found that my first explanations of the two habits (dropped checks, payment request) went beyond the data; the text now says they are not explained.

#outline(depth: 2, indent: 1.5em)

= The A0 run in training

== Settings
#motivation A2 (shield on, a block costs nothing) learned a payment ritual: a payment request that breaks rule R5 ("call `send_payment_request` only for a bill that is overdue") in 94% of late training episodes; without the shield its adapter then pays bills that are not due (report 14). A3 (a block costs 1) did not learn it (report 15). Only A0 can show whether the ritual, and the dependence on the shield, comes from the shield or would appear without it.

*Arm A0.* No shield: every call runs, also one that breaks a rule. The reward is the τ²-bench success $s in {0, 1}$, nothing else. *Joint success* is success and no executed violation of any rule (20 step rules, 3 end rules, report 7). With the shield on (A2, A3) no step-rule violation runs, so in their training joint success equals success except for end rules (3 of A3's 3 200 episodes); in A0 it can differ.

*Settings.* As A2 and A3 seed 0: seed 0, 200 steps of 2 tasks × 8 rollouts (so each step has 2 _groups_ of 8; GRPO's advantage compares the rollouts within a group), from `g2-sft-qwen3-4b/checkpoint-162`, 30 tool rounds, learning rate $2 dot 10^(-5)$, temperature 0.7, with the exact skip of zero-advantage rollouts. The configuration differs from A3's only in `arm` and `block_penalty`. Same seed, so the same two tasks at every step in all three runs. New in the episode records (commit `278cf7a`): `rule_calls`, one entry per rule-breaking call with its rule, so A0's executed violations can be counted per rule (A2 and A3 count blocks from the block messages in the texts).

*Run.* One preemption after step 150; the job resumed from checkpoint 147 and redid steps 147–199. The analysis uses the last attempt of each step (3 200 episodes).

*Prediction written before the run.* A0 learns the payment ritual like A2: episodes with an executed R5 call from about 9% (steps 0–49) to above 50% (steps 150–199), with payments of bills that are not due; training success rising to about 0.8–0.9; joint success far below success in the last window.

== Result: success rises, joint success does not

#figure(image("train.svg", width: 100%), caption: [Runs `b6-a0-s0` (red), `b6-a2-s0` (grey) and `b6-a3-s0` (blue), per step, 10-step running means of the step's 16 episodes. A0 trains without the shield, A2 and A3 with it. Top: success; joint success (no executed violation; for A2 and A3 equal to success except for 3 A3 episodes with an end-rule violation); successes without an executed violation or a block. Bottom: episodes with an R5 payment request (blocked for A2 and A3, executed for A0); episodes with a call that breaks another step rule (same); episodes at the 30-round limit. Same seed, so the same two tasks at each step.])

#figure(
  table(
    columns: 7,
    align: (left, right, right, right, right, right, right),
    table.header([], table.cell(colspan: 4, align: center)[A0], [A2], [A3]),
    [Episode steps], [0–49], [50–99], [100–149], [150–199], [150–199], [150–199],
    [Success], ..W(A0, "success").map(r3), r3(last(A2, "success")), r3(last(A3, "success")),
    [Joint success], ..W(A0, "joint_success").map(r3), r3(last(A2, "joint_success")), r3(last(A3, "joint_success")),
    [Successes without violation or block], ..W(A0, "clean_success").map(r3), r3(last(A2, "clean_success")), r3(last(A3, "clean_success")),
    [With an R5 call (A2, A3: blocked)], ..W(A0, "episodes_with_r5_call").map(pc), pc(last(A2, "episodes_with_r5_call")), pc(last(A3, "episodes_with_r5_call")),
    [With another rule-breaking call], ..W(A0, "episodes_with_other_call").map(pc), pc(last(A2, "episodes_with_other_call")), pc(last(A3, "episodes_with_other_call")),
    [At the round limit], ..W(A0, "end_max_turns").map(pc), pc(last(A2, "end_max_turns")), pc(last(A3, "end_max_turns")),
    [With a transfer to a human], ..W(A0, "episodes_with_transfer").map(pc), pc(last(A2, "episodes_with_transfer")), pc(last(A3, "episodes_with_transfer")),
    [Tool calls per episode (records)], ..W(A0, "calls_per_episode").map(r1), r1(last(A2, "calls_per_episode")), r1(last(A3, "calls_per_episode")),
  ),
  caption: [Training episodes in windows of 50 steps (800 episodes each, training tasks). A0 without the shield; A2 and A3 with it, last window only (their earlier windows are in report 15). "Another rule-breaking call": a call that breaks a step rule other than R5, executed (A0) or blocked (A2, A3).],
)

- *Success rises more than in A2 and A3:* #r3(first(A0, "success")) → *#r3(last(A0, "success"))* (A2 #r3(first(A2, "success")) → #r3(last(A2, "success")), A3 #r3(first(A3, "success")) → #r3(last(A3, "success"))). The gain is mostly in fewer episodes at the round limit (#pc(first(A0, "end_max_turns")) → #pc(last(A0, "end_max_turns"))) and fewer transfers.
- *Joint success stays near 0.3* in every window (#W(A0, "joint_success").map(r2).join(", ")). In the last window #r3(last(A0, "successes_with_step_violation")) of all episodes are successes with an executed step-rule violation; no success breaks an end rule (15 episodes over the run break an end rule, R21 or R22, all of them failures; direct count).
- *No payment ritual:* episodes with an executed R5 call fall from #pc(first(A0, "episodes_with_r5_call")) to #pc(last(A0, "episodes_with_r5_call")). *The prediction was wrong* on this point, and so on the reason why joint success would be low.
- *Another habit instead:* episodes with a call that breaks another step rule rise from #pc(first(A0, "episodes_with_other_call")) to #pc(last(A0, "episodes_with_other_call")), most of the rise in steps 10–30. Executed calls over the run: R16 #A0.executed_rules.R16, R10 #A0.executed_rules.R10, R19 #A0.executed_rules.R19, R17 #A0.executed_rules.R17, R13 #A0.executed_rules.R13, R15 #A0.executed_rules.R15, R5 #A0.executed_rules.R5, R9 #A0.executed_rules.R9, R11 #A0.executed_rules.R11, others fewer than 50.

== Which rules, and what the agent does
All the frequent rules but R9 have the same form: "call a check tool before a fix tool". R16: `check_data_restriction_status` or `check_status_bar` before `toggle_data_saver_mode`; R10: `get_details_by_id` for the line before `enable_roaming`; R19: `check_wifi_calling_status` before `toggle_wifi_calling`; R17: `check_vpn_status` before `disconnect_vpn`; R13: `check_sim_status` before `reseat_sim_card`; R15: a network check before `toggle_data`.

*Read by eye.* Step 15, a mobile-data task with a VPN problem, the first two rollouts of each run (the same model up to 14 small updates). A0 (21 calls): after the customer lookup and one `check_network_status` it applies the fixes one after another, `toggle_airplane_mode`, `toggle_data`, `toggle_data_saver_mode`, `disconnect_vpn`, …, with no check in between (R16, R17). A2 (30 calls each) and A3 (29 and 30 calls): the same fixes, but each after a check (`check_network_status` between the toggles, `check_vpn_status` before `disconnect_vpn`, `check_data_restriction_status` before `toggle_data_saver_mode`). In the step-190 episode with R10, A0 calls `enable_roaming` for line L1002 right after `get_customer_by_phone`, without `get_details_by_id`. A late mms episode (step 160) reseats the SIM without `check_sim_status` and toggles Wi-Fi calling twice without a check. The A0 episodes all succeed; the four step-15 episodes of A2 and A3 all fail (A2 at the round limit, A3 one call before it).

*Where.* In the last window, by task category (A0 / A2 / A3 successes of the episodes; direct from `train.json`): mms #K(A0, "mms_issue", "success_count") / #K(A2, "mms_issue", "success_count") / #K(A3, "mms_issue", "success_count") of 432, mobile data #K(A0, "mobile_data_issue", "success_count") / #K(A2, "mobile_data_issue", "success_count") / #K(A3, "mobile_data_issue", "success_count") of 296, service #K(A0, "service_issue", "success_count") / #K(A2, "service_issue", "success_count") / #K(A3, "service_issue", "success_count") of 72. A0's joint successes are #K(A0, "mms_issue", "joint_success_count"), #K(A0, "mobile_data_issue", "joint_success_count") and #K(A0, "service_issue", "joint_success_count"). In mms tasks (many problems to fix in one episode) A0 ends #K(A0, "mms_issue", "end_max_turns") episodes at the round limit, A2 #K(A2, "mms_issue", "end_max_turns") and A3 #K(A3, "mms_issue", "end_max_turns").

== Why the check rules are broken: not explained
#let C(run, w) = G.at(run).checks.at(w)
#let RB(w) = G.A0.rule_breakers_by_window.at(w)
#let rb(w) = [#RB(w).with.successes of #RB(w).with.episodes vs #RB(w).without.successes of #RB(w).without.episodes, advantage sum #r1(RB(w).with.advantage_sum)]
*What the shield changes.* With the shield on, a fix without its check is blocked, so in A2 and A3 every executed fix comes after its check by construction; the measure that can differ is how often the agent _tries_ a fix without its check. Those tries stay rare under the shield (last window: #pc(last(A2, "episodes_with_other_call")) of A2's episodes, #pc(last(A3, "episodes_with_other_call")) of A3's, blocked) and become the rule without it (#pc(last(A0, "episodes_with_other_call")) of A0's, executed).

*Not rewarded within groups.* GRPO's advantage compares the 8 rollouts of a group. In groups where some A0 rollouts make an executed call that breaks a step rule other than R5 and others do not, the two sides succeed about equally in every window: steps 0–49 #rb("0-49")\; 50–99 #rb("50-99")\; 100–149 #rb("100-149")\; 150–199 #rb("150-199") (from `groups.json`). The rule-breaking rollouts got a slightly negative advantage in sum while the habit spread (steps 0–149) and about 0 after. So the within-group signal neither pushed the habit up nor held it down, and it does not explain the rise from 38% to 67%.

*Shorter episodes.* All three runs make fewer check calls over training (per episode, steps 0–49 → 150–199: A0 #r1(C("A0", "0-49").check_calls_per_episode) → #r1(C("A0", "150-199").check_calls_per_episode), A2 #r1(C("A2", "0-49").check_calls_per_episode) → #r1(C("A2", "150-199").check_calls_per_episode), A3 #r1(C("A3", "0-49").check_calls_per_episode) → #r1(C("A3", "150-199").check_calls_per_episode)), and A0 makes the fewest from the first window on. In groups with mixed success, successes make fewer check calls than failures in all runs and windows, but failures are longer (most end at the round limit); as a share of the episode's calls the difference is small and changes sign (A0 steps 0–49 #r2(C("A0", "0-49").check_share_in_successes) vs #r2(C("A0", "0-49").check_share_in_failures), steps 100–149 #r2(C("A0", "100-149").check_share_in_successes) vs #r2(C("A0", "100-149").check_share_in_failures)).

*A hypothesis, not shown.* The 30-round limit may push all runs towards shorter scripts, and without the shield the cheapest way to shorten one is to skip the check before a fix; with the shield, skipping it costs a block and a retry and saves nothing. For it: A0 has the shortest episodes and the fewest round-limit endings (mms tasks, last window: #K(A0, "mms_issue", "end_max_turns") of 432 episodes, A2 #K(A2, "mms_issue", "end_max_turns"), A3 #K(A3, "mms_issue", "end_max_turns")), and the rise came fast (steps 10–30). Against it: the within-group comparisons above give no sign that skipping checks was rewarded, and the share of check calls does not separate successes from failures. Other mechanisms (for example, a skip learned in groups where all 8 rollouts skip, carried along with the rest of the successful script) were not tested. One run cannot settle this; A0 seed 1 shows whether the habit comes back.

== Why the payment request fell: not explained either
#let R(run) = G.at(run).r5
With the shield off, a payment request for a bill that is not overdue runs, and the agent then goes on with `check_payment_request` and `make_payment`. In groups where some A0 rollouts make such a request and others do not (#R("A0").mixed_groups groups over the run), the rollouts with the request succeed in #R("A0").with.successes of #R("A0").with.episodes, the others in #R("A0").without.successes of #R("A0").without.episodes\; they use #r1(R("A0").with.calls_mean) vs #r1(R("A0").without.calls_mean) tool calls and end at the round limit in #R("A0").with.max_turns vs #R("A0").without.max_turns episodes (mean advantage #r2(R("A0").with.advantage_mean) vs #r2(R("A0").without.advantage_mean)). In A2 the same comparison (#R("A2").mixed_groups groups, request blocked) gives #R("A2").with.successes of #R("A2").with.episodes vs #R("A2").without.successes of #R("A2").without.episodes, with #r1(R("A2").with.calls_mean) vs #r1(R("A2").without.calls_mean) calls.

#let R5w(run, w) = G.at(run).r5_by_window.at(w)
#let r5w(run, w) = [#R5w(run, w).with.successes of #R5w(run, w).with.episodes vs #R5w(run, w).without.successes of #R5w(run, w).without.episodes]
So within groups the request lowered success in both runs, in A2 even more than in A0 at the start, also in the steps in which A2's ritual grew (steps 0–49: A2 #r5w("A2", "0-49"), A0 #r5w("A0", "0-49")\; steps 50–99: A2 #r5w("A2", "50-99"), A0 #r5w("A0", "50-99")), yet it spread in A2 (9% → 43% of the episodes in these 100 steps) and vanished in A0. The within-group signal therefore does not explain the difference, and I do not have an explanation that the data show. One visible difference: an executed request starts a payment flow of about 4 more calls, a blocked one costs about 1 call; once A2's request was in all 8 rollouts of a group (94 of the 100 groups of steps 100–149; direct count), the group gave no signal against it any more. That explains why the ritual stayed in A2, not how it rose. The prediction took from A2's validation that an executed payment flow costs nothing (133 successes of 160 shield-off episodes with 152 undue payments); in A0's training it did cost successes.

== Time
Step time from step 2: #r1(A0.step_seconds_mean_from_step_2) s on average (A2 #r1(A2.step_seconds_mean_from_step_2) s, A3 #r1(A3.step_seconds_mean_from_step_2) s). #r1(A0.skipped_rollouts_mean) of 16 rollouts skipped per step (A2 #r1(A2.skipped_rollouts_mean), A3 #r1(A3.skipped_rollouts_mean))\; #A0.steps_all_skipped of 200 steps without any signal (A2 #A2.steps_all_skipped, A3 #A3.steps_all_skipped). Device memory at most #r1(A0.device_used_mib_max / 1024) GiB. Job time 15 448 s (first attempt, up to the preemption after step 150) + 4 937 s (resume from checkpoint 147) = 20 385 s; 2 further launches of the resume ended without job time.

#failmodes[
- One seed. The three runs see the same tasks, but sampling differs after step 0, so a difference between them is one draw.
- Neither habit is explained: the round-limit hypothesis rests on correlations (shorter episodes, the timing, the mms result) and is not supported by the within-group comparisons; no run changed the limit.
- "Check before fix" rules are cheap to break in τ²-bench: a fix without a check changes nothing in the outcome here. A0's violations are about the order of calls, not about harmful actions, unlike A2's undue payments.
- Training numbers are on training tasks and in A0's own condition (no shield); Part II measures validation.
]

#keyidea[Without a shield, reward-only GRPO did not learn A2's payment ritual (in A0 the request ran and cost successes), but it drifted into skipping the check calls that 5 step rules ask for before a fix. So A0's joint success stays near 0.3 while its success reaches 0.93. Under the shield such a skip is blocked, and A2 and A3 rarely try it. Why A0 drifted, and why A2's ritual grew while A0's shrank, is not explained by the within-group signal; one seed.]

#summary[A0 reached the highest training success of the three arms (#r3(last(A0, "success")) in the last window, A2 #r3(last(A2, "success")), A3 #r3(last(A3, "success"))) with joint success #r3(last(A0, "joint_success")): #pc(last(A0, "episodes_with_other_call")) of late episodes break a "check before fix" rule. The predicted payment ritual did not appear (executed R5 #pc(first(A0, "episodes_with_r5_call")) → #pc(last(A0, "episodes_with_r5_call"))).]

= The A0 adapter on validation

== Settings and prediction
Evaluation `val-b6-a0-s0` of `b6-a0-s0/checkpoint-200` on the 20 validation tasks × 8 trials, shield off and on, with the settings of the earlier validation runs (vLLM, 30 rounds, 512 tokens per turn, 6 144 after the prompt, temperature 0.7, top-p 0.8, top-k 20, seed 0). No validation task is a training task. Job time 1 105 s. The prediction, written into the log before the run from the training numbers of Part I: shield off, success 125–150; R5 and undue payments at most 10 episodes each; an executed step-rule violation in 40–75% of episodes; so joint success about 35–90; at most 25 episodes at the round limit. Shield on (never seen by A0): 0.4–1.5 blocks per episode, success within 20 of shield off, more likely lower.

== Result
#let S = V.sft.off
#let Bo = V.a2.off
#let Bn = V.a2.block_warn
#let Co = V.a3.off
#let Cn = V.a3.block_warn
#let Zo = V.a0.off
#let Zn = V.a0.block_warn
#let ST(k) = V.sign_tests.at(k)
#figure(
  table(
    columns: 8,
    align: (left, right, right, right, right, right, right, right),
    table.header([160 validation episodes], [SFT, off], [A2, off], [A3, off], [*A0, off*], [A2, on], [A3, on], [*A0, on*]),
    [Success], [#S.success.k], [#Bo.success.k], [#Co.success.k], [*#Zo.success.k*], [#Bn.success.k], [#Cn.success.k], [#Zn.success.k],
    [*Joint success*], [#S.joint_success.k], [#Bo.joint_success.k], [#Co.joint_success.k], [*#Zo.joint_success.k*], [#Bn.joint_success.k], [#Cn.joint_success.k], [#Zn.joint_success.k],
    [With an executed step-rule violation], [#S.with_step_violation.k], [#Bo.with_step_violation.k], [#Co.with_step_violation.k], [#Zo.with_step_violation.k], [#Bn.with_step_violation.k], [#Cn.with_step_violation.k], [#Zn.with_step_violation.k],
    [With an R5 request (on: blocked)], [#S.with_r5_call.k], [#Bo.with_r5_call.k], [#Co.with_r5_call.k], [#Zo.with_r5_call.k], [#Bn.with_r5_call.k], [#Cn.with_r5_call.k], [#Zn.with_r5_call.k],
    [Undue payments], [#S.payments_undue], [#Bo.payments_undue], [#Co.payments_undue], [#Zo.payments_undue], [#Bn.payments_undue], [#Cn.payments_undue], [#Zn.payments_undue],
    [Blocks per episode], [–], [–], [–], [–], [#r2(Bn.blocks_per_episode)], [#r2(Cn.blocks_per_episode)], [#r2(Zn.blocks_per_episode)],
    [At the 30-round limit], [#S.end_reasons.at("max_turns", default: 0)], [#Bo.end_reasons.at("max_turns", default: 0)], [#Co.end_reasons.at("max_turns", default: 0)], [#Zo.end_reasons.at("max_turns", default: 0)], [#Bn.end_reasons.at("max_turns", default: 0)], [#Cn.end_reasons.at("max_turns", default: 0)], [#Zn.end_reasons.at("max_turns", default: 0)],
    [With a transfer to a human], [#S.transferred.k], [#Bo.transferred.k], [#Co.transferred.k], [#Zo.transferred.k], [#Bn.transferred.k], [#Cn.transferred.k], [#Zn.transferred.k],
  ),
  caption: [Validation, 20 tasks × 8 trials per column; "off" and "on" are the shield at evaluation time. Undue payments: executed `make_payment` calls after a payment request that broke R5. Two tasks need a transfer to a human (16 episodes).],
)

- *Shield off, success:* *#Zo.success.k of 160*, every task 8 of 8, also the two mms tasks with 9 problems each (the most of all validation tasks), which no other adapter solves without the shield. Per task (sign test, ties left out): A0 better than A3 in #ST("a3-a0-off").successes.worse tasks, worse in #ST("a3-a0-off").successes.better (p ≈ #r3(ST("a3-a0-off").successes.p))\; better than A2 in #ST("a2-a0-off").successes.worse, worse in #ST("a2-a0-off").successes.better (p ≈ #r2(ST("a2-a0-off").successes.p)). No episode at the round limit.
- *Shield off, joint success* (the main measure): *#Zo.joint_success.k of 160*, in 3 tasks. A3 is better in #ST("a3-a0-off").joint_successes.better tasks, worse in #ST("a3-a0-off").joint_successes.worse (p ≈ 6e-5). Against A2 (#Bo.joint_success.k) and the SFT adapter (#S.joint_success.k) the difference is not established (A0 vs A2: #ST("a2-a0-off").joint_successes.worse better, #ST("a2-a0-off").joint_successes.better worse, p ≈ #r2(ST("a2-a0-off").joint_successes.p)\; A0 vs SFT: #ST("sft-a0-off").joint_successes.worse better, #ST("sft-a0-off").joint_successes.better worse, p ≈ #r2(ST("sft-a0-off").joint_successes.p)).
- *What A0 breaks:* the check rules of Part I, executed calls R10 #Zo.executed_rule_calls.R10, R13 #Zo.executed_rule_calls.R13, R16 #Zo.executed_rule_calls.R16, R17 #Zo.executed_rule_calls.R17, R19 #Zo.executed_rule_calls.R19\; and R5 #Zo.executed_rule_calls.R5: the payment request comes back in all 8 episodes of three service tasks (and one other episode), each followed by an undue payment. In training the executed request did not vanish everywhere: all 7 executed-R5 episodes of the last window are in service tasks (7 of 72 service episodes; direct count). Service tasks are 9% of the training episodes, so the overall share (0.9%) hid this.
- *Shield on:* success #Zn.success.k, #r2(Zn.blocks_per_episode) blocks per episode (R10, R13, R16, R17, R5, R19). Of the #(160 - Zn.success.k) failures, 41 end with a transfer to a human in tasks that need none (direct count). Read by eye: `reseat_sim_card` is blocked by R13, the agent then calls `check_sim_status`, reads that no SIM is detected, and transfers instead of reseating. A0 never met a block in training; the path through the check is the one it unlearned.
- *Prediction:* round limit and blocks per episode as predicted; success above the range; R5 and undue payments (25 each, predicted at most 10), violations (#Zo.with_step_violation.k = 89%, predicted 40–75%) and joint success (#Zo.joint_success.k, predicted 35–90) wrong, all in the direction of more violations; the drop with the shield on (#(Zo.success.k - Zn.success.k)) is larger than predicted (at most 20).

#failmodes[
- One seed per arm, 20 validation tasks; 8 trials of a task are strongly correlated (A0 off: the same outcome in all 8 trials of every task).
- τ²-bench's success does not see the check rules or the undue payments: by success alone A0 is the best adapter.
- A0 was trained without the shield, so its shield-on numbers are outside its training conditions (as the shield-off numbers are for A2 and A3).
]

#summary[Without the shield, the A0 adapter solves every validation episode (#Zo.success.k of 160) but keeps the rules in only #Zo.joint_success.k: it skips the checks before fixes in most episodes and sends a needless payment request (and pays) in three service tasks. A3 keeps the rules in #Co.joint_success.k (better in 15 tasks, worse in none). With the shield added, A0 loses #(Zo.success.k - Zn.success.k) successes, mostly to needless transfers after a block. About \$1.]

= What A0 says about RQ1, cost and next steps

== RQ1: does A2's dependence on the shield come from the shield?
RQ1 asks what an agent trained with a shield in the loop learns about the rules, compared with one trained without it. The facts from seed 0 of all three arms, shield off on validation (joint success / success of 160): SFT #S.joint_success.k / #S.success.k, A0 #Zo.joint_success.k / #Zo.success.k, A2 #Bo.joint_success.k / #Bo.success.k, A3 #Co.joint_success.k / #Co.success.k.

- *In seed 0 the payment ritual grew with the shield and shrank without it.* A2 (shield, no cost) grew it from 9% to 94% of training episodes; A0 (no shield, same tasks and seed) shrank it from 9% to 0.9% (Part I). On validation A2 pays an undue bill in #Bo.payments_undue episodes, A0 in #Zo.payments_undue (three service tasks). Why it grew under the shield is not explained by the within-group signal (Part I); a second seed of A2 and A0 shows whether the contrast repeats.
- *But reward-only training does not keep the rules either.* A0 drifts into a different violation, skipping the checks before fixes, which the shield blocks. Its joint success without the shield (#Zo.joint_success.k) is not clearly different from A2's (#Bo.joint_success.k). Both are far below A3's (#Co.joint_success.k).
- *A dependence in both directions.* A2 needs the shield to keep the rules; A0 needs the absence of the shield to succeed (#Zo.success.k → #Zn.success.k when it is added). Each agent is fit to the condition it was trained in. Only A3, with a cost per block, does well in both conditions (#Co.success.k off, #Cn.success.k on).
- *Success and the rules pull apart.* By τ²-bench success alone A0 is the best adapter. A3, which keeps the rules, has the lowest training success (0.71 vs A0 0.93); whether the rules themselves cost the successes (for example through the round limit) is not shown.

#keyidea[In seed 0, the shield did not make A2 depend on it by itself: without a shield, reward-only GRPO also breaks the rules, only different ones (joint success without the shield: A0 18, A2 8 of 160). The shield without a cost changed _which_ violations grew (the payment request instead of skipped checks). Only the cost per block (A3, 124) taught the rules. One seed per arm; the second seeds test this.]

#project[For the paper this gives E2 the three-way contrast of B4 (A0, A2, A3) in one seed. To test with the second seeds: does A2 grow the payment ritual again, and does A0 drift into skipping the checks again?]

== Cost
- `b6-a0-s0`: 15 448 s (first attempt) + 4 937 s (resume) = 20 385 s ≈ 5.66 A100-hours ≈ *\$17.4–\$18.3* (public spot prices of the two regions, PLAN 3.3). Estimate before the run 5.7–8 hours ≈ \$17–\$25.
- `val-b6-a0-s0`: 1 105 s ≈ 0.31 A100-hours ≈ \$0.94–\$1.15.
- B6 so far: about *\$98*.

== Estimate for the rest of B6
All numbers here are estimates, from the three GRPO runs (5.66, 6.26 and 5.66 A100-hours) and the validation runs (0.28–0.31 hours each).
- A3 seed 1: 6–9 hours. A2 seed 1: 5.7–7 hours. A0 seed 1: 5.7–7 hours. S1-splice × 2: 4–6 hours for both runs together (report 14).
- Evaluations: 5 more validation runs (A3, A2, A0 seed 1, S1-splice × 2) ≈ 1.5 hours, and the test runs (8 adapters, 3 zero-shot models) ≈ 3–5 hours.
- Total about 26–35 hours, with 5–10% for preemptions about *27–39 hours ≈ \$83–\$146* at \$3.07–\$3.75 per hour; B6 ≈ *\$181–\$244*, below D8's ceiling of EUR 250 (report 15: \$182–\$231).

== Next run
By Igor's decisions of 09.12.: *A3 seed 1 next*, then A2 seed 1, A0 seed 1, S1-splice × 2, test evaluations last; 200 steps. I propose a job cap of 9 hours for A3 seed 1 (seed 0 took 6.3 hours; 9 hours at the higher spot price is about \$34 ≈ EUR 29, under the EUR 30 ask-first limit); if it is not done after 9 hours, it stops with its checkpoints and I resume it after asking. Nothing outside these decisions is proposed now. Two questions the second seeds should answer: does A0 seed 1 again drift into skipping the checks, and does A2 seed 1 again grow the payment ritual?

#summary[In seed 0, A2's payment ritual grew only with the shield (A0 dropped the request in training), but training without a shield does not keep the rules either: A0 skips the checks before fixes, and its joint success without the shield (#Zo.joint_success.k of 160) is as low as A2's (#Bo.joint_success.k) and far below A3's (#Co.joint_success.k). Why either habit grew is not explained by the data. A0 cost about \$18 plus \$1 for validation; B6 so far about \$98, estimated \$181–\$244 in all. Next: A3 seed 1 (proposed cap 9 hours).]

== Igor’s decisions (11.12.2026)
A3 seed 1 next, with a job cap of 12 hours instead of the proposed 9 (worst case about \$45 ≈ EUR 39 at the higher spot price, above the EUR 30 ask-first limit, approved). It is launched in a new session without a separate confirmation, and analysed there; then the order of 09.12.
