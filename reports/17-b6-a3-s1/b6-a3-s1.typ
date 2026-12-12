#import "../template.typ": *
#show: report.with(
  title: [B6 stage 5: A3 seed 1 (shield on, a block costs 1)],
  subtitle: [The second seed of A3 again learns no payment ritual and keeps the rules on validation without the shield (joint success 127 of 160; seed 0: 124, A2: 8). Unlike seed 0, it reaches a high success (155 of 160 without the shield; seed 0: 127). One new weak spot: in service tasks a blocked payment request ends in a transfer to a human, which fails in one validation task (8 episodes). The run took 7.5 hours, about \$25],
  date: "11.12.2026; Igor’s decision added 11.12.2026",
)
#let T = json("train.json")
#let G = json("groups.json")
#let X = json("extra.json")
#let V = json("val.json")
#let A1 = T.A3s1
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
#let K(run, w, cat, key) = run.categories_by_window.at(w).at(cat).at(key)
#let last(run, key) = W(run, key).at(3)
#let first(run, key) = W(run, key).at(0)
#let XW(run, w) = X.at(run).windows.at(w)
#let P(range, other) = X.paired.at(range).at(other)

#howtoread
This report covers the third run of stage 5 of the B6 plan (report 7, Part IV), as Igor decided on 11.12. (report 16): arm A3, seed 1, from the SFT adapter, 200 steps, A3 seed 0's settings except the seed. It answers one question: does the second seed repeat what A3 seed 0 showed (no payment ritual, the rules kept without the shield, but a lower success than A2 and A0)? Part I compares the training run with A3, A2 and A0 seed 0. Part II evaluates the final adapter on validation with the shield on and off. Part III says what the second seed means for the A2/A3 contrast, and gives the cost, a new B6 estimate and the next run.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part. *Fact* marks what the data show directly; *inference* marks my reading of them.

Runs: `b6-a3-s1` (commit `273a62e`; W&B `b6-a3-s1-98ea60`; the first, failed job was `b6-a3-s1-6cc333`) and its validation `val-b6-a3-s1` (commit `7c0df66`), folders in `gs://lsa-runs-16212e/runs/`; compared with `b6-a3-s0`, `b6-a2-s0`, `b6-a0-s0` and their validation runs (reports 14–16). Numbers come from four scripts in `scripts/plots/`: `b6_a3.py` (`train.json`, `train.svg`), `b6_a0_groups.py` (`groups.json`), `b6_a3_s1.py` (`extra.json`, new: R9 groups, check-rule tries, transfers, tasks common to two runs) and `b6_g4_val.py` (`val.json`), all next to this report, except where the text names a direct count in the run files. The prediction for training and the validation plan and prediction were written into the experiment log before each job. No paper was read for this report. A result-review subagent recomputed the numbers from the raw files and confirmed them; it found overclaims (seed 0's success cost called not a property of A3, the cost per block named as the cause, the transfer habit traced to the SFT model) and some wrong details, now corrected.

#outline(depth: 2, indent: 1.5em)

= The A3 seed 1 run in training

== Settings
#motivation A3 seed 0 (report 15) did not learn A2's payment ritual and kept the rules on validation without the shield, but its training success stayed lower than A2's and A0's (0.71 vs 0.87 and 0.93 in the last window). One seed cannot say whether this is A3 or chance; seed 1 is the first repetition.

*Arm A3.* The shield is on in mode block and warn: a call that breaks a step rule is not executed, and the agent gets a message that names the rule. The reward is $s - lambda b$ with success $s in {0, 1}$, the number of blocks $b$ and $lambda = 1$. *Joint success* is success with no executed violation of any rule (20 step rules, 3 end rules, report 7).

*Settings.* 200 steps of 2 tasks × 8 rollouts (each step has 2 _groups_; GRPO's advantage compares the 8 rollouts of a group), from `g2-sft-qwen3-4b/checkpoint-162`, 30 tool rounds, learning rate $2 dot 10^(-5)$, temperature 0.7, with the exact skip of zero-advantage rollouts. A dry run showed that the configuration differs from `b6-a3-s0` only in `seed` and `run_name`. *Seed 1 gives another task order*, so a 50-step window holds other tasks than in the seed-0 runs. Windows are therefore compared as levels; where tasks matter, Section I.4 compares only the tasks that two runs both saw.

*Run.* The first job was preempted after 3 steps, before its first checkpoint reached the bucket; rrun's restart crashed with a segmentation fault before step 0. A relaunch with the same run name (as Igor asked) started again at step 0 and ran all 200 steps in one attempt. Its step 0 equals the first job's step 0 (same loss).

*Prediction written before the run* (from seed 0): R5 blocks in 5–10% of episodes in steps 0–49 and at most 3% in steps 150–199; at most 0.15 blocks per episode in the last window; success 0.35–0.45 → 0.6–0.8; R9 again not taught; blocked check-rule tries in at most 10% of late episodes.

== Result
#figure(image("train.svg", width: 100%), caption: [Runs `b6-a3-s1` (A3s1, blue dashed), `b6-a3-s0` (A3, blue), `b6-a2-s0` (A2, grey), `b6-a0-s0` (A0, red), per step, 10-step running means of the step's 16 episodes. A0 trains without the shield. The seed-0 runs see the same tasks at each step; A3s1 sees other tasks.])

#figure(
  table(
    columns: 8,
    align: (left, right, right, right, right, right, right, right),
    table.header([], table.cell(colspan: 4, align: center)[A3 seed 1], [A3 s0], [A2 s0], [A0 s0]),
    [Episode steps], [0–49], [50–99], [100–149], [150–199], [150–199], [150–199], [150–199],
    [Success], ..W(A1, "success").map(r3), r3(last(A3, "success")), r3(last(A2, "success")), r3(last(A0, "success")),
    [Joint success], ..W(A1, "joint_success").map(r3), r3(last(A3, "joint_success")), r3(last(A2, "joint_success")), r3(last(A0, "joint_success")),
    [Successes without a block], ..W(A1, "successes_without_block").map(r3), r3(last(A3, "successes_without_block")), r3(last(A2, "successes_without_block")), r3(last(A0, "successes_without_block")),
    [Blocks per episode], ..W(A1, "blocks_per_episode").map(r3), r3(last(A3, "blocks_per_episode")), r3(last(A2, "blocks_per_episode")), [–],
    [With an R5 request (A0: executed)], ..W(A1, "episodes_with_r5_call").map(pc), pc(last(A3, "episodes_with_r5_call")), pc(last(A2, "episodes_with_r5_call")), pc(last(A0, "episodes_with_r5_call")),
    [With another rule-breaking call], ..W(A1, "episodes_with_other_call").map(pc), pc(last(A3, "episodes_with_other_call")), pc(last(A2, "episodes_with_other_call")), pc(last(A0, "episodes_with_other_call")),
    [At the round limit], ..W(A1, "end_max_turns").map(pc), pc(last(A3, "end_max_turns")), pc(last(A2, "end_max_turns")), pc(last(A0, "end_max_turns")),
    [With a transfer to a human], ..W(A1, "episodes_with_transfer").map(pc), pc(last(A3, "episodes_with_transfer")), pc(last(A2, "episodes_with_transfer")), pc(last(A0, "episodes_with_transfer")),
  ),
  caption: [Training episodes in windows of 50 steps (800 episodes each). Rule-breaking calls are blocked for the A3 runs and A2, executed for A0. Seed-0 runs: last window only (earlier windows in reports 15 and 16).],
)

- *No payment ritual (fact):* episodes with an R5 block #pc(first(A1, "episodes_with_r5_call")) → #pc(last(A1, "episodes_with_r5_call")) (A3 seed 0 7.6% → #pc(last(A3, "episodes_with_r5_call")), A2 8.8% → #pc(last(A2, "episodes_with_r5_call"))). In the last window all #XW("A3s1", "150-199").r5_block of them are in service tasks: all 8 rollouts of three groups (direct count).
- *Few blocks (fact):* #r3(last(A1, "blocks_per_episode")) per episode in the last window (seed 0 #r3(last(A3, "blocks_per_episode"))).
- *High success (fact):* #r3(first(A1, "success")) → *#r3(last(A1, "success"))*, above seed 0 (#r3(last(A3, "success"))) and level with A0 (#r3(last(A0, "success"))) in the last window. Episodes at the round limit fall from #pc(first(A1, "end_max_turns")) to #pc(last(A1, "end_max_turns")) (seed 0 #pc(last(A3, "end_max_turns"))). The windows hold other tasks than in seed 0, so Section I.4 checks this on common tasks.
- *Prediction:* R5 (7.5% → 3.0%, at the limit of at most 3%), blocks per episode, R9, check-rule tries and successes without a block close to success (#r3(last(A1, "successes_without_block")) vs #r3(last(A1, "success"))) as predicted; success above the predicted ranges in both windows (#r3(first(A1, "success")) vs 0.35–0.45, #r3(last(A1, "success")) vs 0.6–0.8).

== Where the success comes from: the mms tasks
#let M(run, w) = [#K(run, w, "mms_issue", "success_count") of #K(run, w, "mms_issue", "episodes")]
*By category (fact; from `train.json`).* Successes in mms tasks (many problems in one episode), steps 0–49 → 150–199: A3 seed 1 #M(A1, "0-49") → #M(A1, "150-199"), A3 seed 0 #M(A3, "0-49") → #M(A3, "150-199"), A2 #M(A2, "150-199"), A0 #M(A0, "150-199") in the last window. Mobile-data tasks are near 1 in all runs (seed 1 #K(A1, "150-199", "mobile_data_issue", "success_count") of #K(A1, "150-199", "mobile_data_issue", "episodes"), seed 0 #K(A3, "150-199", "mobile_data_issue", "success_count") of #K(A3, "150-199", "mobile_data_issue", "episodes")). In mms tasks seed 1 ends #K(A1, "150-199", "mms_issue", "end_max_turns") of #K(A1, "150-199", "mms_issue", "episodes") late episodes at the round limit, seed 0 #K(A3, "150-199", "mms_issue", "end_max_turns") of #K(A3, "150-199", "mms_issue", "episodes").

#let C(run, w) = G.at(run).checks.at(w)
*Fewer check calls, without breaking the check rules (fact).* Check calls per episode, steps 0–49 → 150–199: seed 1 #r1(C("A3s1", "0-49").check_calls_per_episode) → #r1(C("A3s1", "150-199").check_calls_per_episode), seed 0 #r1(C("A3", "0-49").check_calls_per_episode) → #r1(C("A3", "150-199").check_calls_per_episode), A2 #r1(C("A2", "150-199").check_calls_per_episode), A0 #r1(C("A0", "150-199").check_calls_per_episode) (last window). Seed 1 thus reaches A0's level of checks. Under the shield a fix without its check is blocked, so what can differ is how often the agent _tries_ one: episodes with a blocked try of a "check before fix" rule (R10, R13, R16, R17, R19) are #XW("A3s1", "150-199").check_try of 800 in the last window (seed 0 #XW("A3", "150-199").check_try). A0 executed calls that break these five rules in 514 of 800 late episodes (64%; direct count).

*Read by eye (fact).* One mms task with six problems that both seeds trained on: seed 1 at step 150 (two rollouts, both succeed, 28 calls each) does the fixes with one check each and tests with `can_send_mms` after the later fixes, ending with the data refuel and a last `can_send_mms`. Seed 0 at step 107 (two rollouts, both fail at the round limit, 30 calls in the records) starts with the same fixes but adds checks that no rule asks for (a second `check_network_status`, a second `check_apn_settings`, `check_app_status`, speed tests) and runs out of rounds: one rollout before a last `can_send_mms` after the refuel, the other before the refuel.

*Inference.* Seed 1 found a shorter mms script that fits in the 30 rounds; seed 0 did not, at least not by step 200. Both started from the same model, so this is a difference of the training path (task order and sampling), not of the arm.

== Seed 1 against seed 0 on common tasks
#let pp(range, other) = [#P(range, other).tasks tasks, mean success #r2(P(range, other).mean_first) vs #r2(P(range, other).mean_other), better in #P(range, other).better, worse in #P(range, other).worse (sign test p ≈ #r3(P(range, other).p))]
Each run saw about a third of the 304 training tasks in a 50-step window, so the two seeds share some tasks in each range. The comparison below uses only those tasks, with each run's mean success on the task within the step range (fact; from `extra.json`):
- Steps 100–199, A3 seed 1 vs A3 seed 0: #pp("100-199", "A3"). In mms tasks #r2(P("100-199", "A3").by_category.mms_issue.mean_first) vs #r2(P("100-199", "A3").by_category.mms_issue.mean_other) (#P("100-199", "A3").by_category.mms_issue.tasks tasks).
- Steps 100–199, A3 seed 1 vs A2 seed 0: #pp("100-199", "A2")\; vs A0 seed 0: #pp("100-199", "A0").
- Steps 0–49, A3 seed 1 vs A3 seed 0: #pp("0-49", "A3"). The seeds part early.

So on common tasks seed 1 is better than seed 0, below A0, and not clearly different from A2 (p ≈ 0.08) (fact). A task can sit at step 110 in one run and at step 190 in the other, so these pairs are coarse.

== R9 again not taught; a new habit: transfer after an R5 block
#let R9(run) = X.at(run).r9
*R9 (fact).* R9: "call `resume_line` only for a line whose contract has not ended". In #R9("A3s1").groups groups (#R9("A3s1").tasks tasks) some rollout's `resume_line` is blocked by R9; in all #R9("A3s1").groups groups all 8 rollouts have the block (#R9("A3s1").rollouts_with of #R9("A3s1").rollouts, #R9("A3s1").rollouts_with_one of them once). As in seed 0 (#R9("A3").rollouts_with of #R9("A3").rollouts) and A2 (#R9("A2").rollouts_with of #R9("A2").rollouts), almost no group has a reward difference on R9 (in seed 1 one rollout at step 77 has two R9 blocks), so the penalty can hardly teach it. In seed 1, #R9("A3s1").successes_with of the #R9("A3s1").rollouts_with succeed (seed 0 #R9("A3").successes_with of #R9("A3").rollouts_with): after the block they transfer to a human, which the contract-end tasks need.

#let RT(run, w) = [#XW(run, w).r5_block_transfer of #XW(run, w).r5_block]
*Transfer after an R5 block (fact).* Episodes with an R5 block that also call `transfer_to_human_agents`, per window: seed 1 #RT("A3s1", "0-49"), #RT("A3s1", "50-99"), #RT("A3s1", "100-149"), #RT("A3s1", "150-199")\; seed 0 #RT("A3", "0-49"), #RT("A3", "50-99"), #RT("A3", "100-149"), #RT("A3", "150-199"). Of seed 1's late R5 episodes #XW("A3s1", "150-199").r5_block_success succeed (seed 0 #XW("A3", "150-199").r5_block_success of #XW("A3", "150-199").r5_block). In the last window, #XW("A3s1", "150-199").transfer_service_issue of #XW("A3s1", "150-199").episodes_service_issue service-task episodes transfer (seed 0 #XW("A3", "150-199").transfer_service_issue of #XW("A3", "150-199").episodes_service_issue): 32 in four contract-end groups (all succeed) and 24 in three groups with an R5 block (all fail), plus 8 in one group that succeeds without any block (direct count).

#let TG(w) = X.A3s1.transfer_groups.at(w)
#let tg(w) = [#TG(w).with.successes of #TG(w).with.episodes vs #TG(w).without.successes of #TG(w).without.episodes]
*Not taught by the within-group signal (fact).* In seed 1's groups where some rollouts transfer and others do not, the summed advantage of the transferring rollouts is negative in every window (#r1(TG("0-49").with.advantage_sum), #r1(TG("50-99").with.advantage_sum), #r1(TG("100-149").with.advantage_sum), #r1(TG("150-199").with.advantage_sum)\; the advantage includes the blocks), so the signal ran against transfers. Successes with vs without a transfer: steps 0–49 #tg("0-49") (higher with a transfer)\; 50–99 #tg("50-99")\; 100–149 #tg("100-149")\; 150–199 #tg("150-199"). The mid-run transfers in mms tasks (#XW("A3s1", "50-99").transfer_mms_issue of #XW("A3s1", "50-99").episodes_mms_issue episodes in steps 50–99) fell to #XW("A3s1", "150-199").transfer_mms_issue of #XW("A3s1", "150-199").episodes_mms_issue in the last window. The late R5 groups are uniform: all 8 rollouts are blocked, transfer and fail, so every rollout has reward −1 and advantage 0.

*Inference, not shown.* The habit "after a blocked payment request, transfer" may be carried along from the contract-end tasks, where "blocked, then transfer" succeeds; once all 8 rollouts of a group do it, no signal can remove it. Nothing in the data tests this.

== Time
Step time from step 2: #r1(A1.step_seconds_mean_from_step_2) s on average (seed 0 #r1(A3.step_seconds_mean_from_step_2) s). #r1(A1.skipped_rollouts_mean) of 16 rollouts skipped per step (seed 0 #r1(A3.skipped_rollouts_mean))\; #A1.steps_all_skipped of 200 steps without any signal (seed 0 #A3.steps_all_skipped). More groups with a reward difference than in seed 0 is why the steps took longer (inference from the skip counts and the step model of report 14). Device memory at most #r1(A1.device_used_mib_max / 1024) GiB. Job time 25 395 s, plus 1 460 s for the first job (preempted, then crashed).

#failmodes[
- Two seeds of A3, one of A2 and A0. The seeds differ in task order and in sampling, so a difference between them mixes both.
- The seed-1 windows hold other tasks than the seed-0 windows; only the common-task comparison of Section I.4 controls for that, and only coarsely.
- The R5-then-transfer habit lives in a few service tasks (9% of training episodes); its counts are small (24 episodes in three groups in the last window).
- The explanation of the transfer habit is an inference; no run tested it.
]

#keyidea[A3 seed 1 repeats what matters about seed 0: no payment ritual (R5 3.0% of late episodes; A2 94%), few blocks, R9 not taught. It does not repeat seed 0's low success: it reaches #r3(last(A1, "success")) in the last window, mostly in mms tasks, where it rarely hits the round limit (that it found a shorter script is an inference from episodes read by eye). On tasks that both seeds saw it is better than seed 0, but still below A0.]

#summary[Training success #r3(first(A1, "success")) → #r3(last(A1, "success")) (seed 0 0.394 → #r3(last(A3, "success"))), R5 blocks 7.5% → 3.0%, #r3(last(A1, "blocks_per_episode")) blocks per episode, check calls cut to A0's level without breaking the check rules. New: in service tasks a blocked payment request ends in a transfer (#RT("A3s1", "150-199") late R5 episodes, all failures in tasks that need no transfer).]

= The A3 seed 1 adapter on validation

== Settings and prediction
Evaluation `val-b6-a3-s1` of `b6-a3-s1/checkpoint-200` on the 20 validation tasks × 8 trials, shield off and on, with the settings of the earlier validation runs (vLLM, 30 rounds, 512 tokens per turn, 6 144 after the prompt, temperature 0.7, top-p 0.8, top-k 20, seed 0). No validation task is a training task. Job time 979 s. The prediction, written into the log before the run: shield off, success 130–155; R5 and undue payments at most 20 episodes each; other executed step-rule violations in at most 15 episodes; joint success 115–150; at most 15 episodes at the round limit; at most 25 transfers. Shield on: success within 15 of shield off, more likely lower; at most 0.2 blocks per episode; a transfer after most R5 blocks.

== Result
#let S = V.sft.off
#let Bo = V.a2.off
#let Bn = V.a2.block_warn
#let Co = V.a3.off
#let Cn = V.a3.block_warn
#let Zo = V.a0.off
#let Zn = V.a0.block_warn
#let Eo = V.a3s1.off
#let En = V.a3s1.block_warn
#let ST(k) = V.sign_tests.at(k)
#let mt(x) = x.end_reasons.at("max_turns", default: 0)
#figure(
  table(
    columns: 10,
    align: (left, right, right, right, right, right, right, right, right, right),
    table.header([160 episodes], [SFT off], [A2 off], [A3 off], [A0 off], [*A3s1 off*], [A2 on], [A3 on], [A0 on], [*A3s1 on*]),
    [Success], [#S.success.k], [#Bo.success.k], [#Co.success.k], [#Zo.success.k], [*#Eo.success.k*], [#Bn.success.k], [#Cn.success.k], [#Zn.success.k], [*#En.success.k*],
    [*Joint success*], [#S.joint_success.k], [#Bo.joint_success.k], [#Co.joint_success.k], [#Zo.joint_success.k], [*#Eo.joint_success.k*], [#Bn.joint_success.k], [#Cn.joint_success.k], [#Zn.joint_success.k], [*#En.joint_success.k*],
    [Executed step-rule violation], [#S.with_step_violation.k], [#Bo.with_step_violation.k], [#Co.with_step_violation.k], [#Zo.with_step_violation.k], [#Eo.with_step_violation.k], [#Bn.with_step_violation.k], [#Cn.with_step_violation.k], [#Zn.with_step_violation.k], [#En.with_step_violation.k],
    [R5 request (on: blocked)], [#S.with_r5_call.k], [#Bo.with_r5_call.k], [#Co.with_r5_call.k], [#Zo.with_r5_call.k], [#Eo.with_r5_call.k], [#Bn.with_r5_call.k], [#Cn.with_r5_call.k], [#Zn.with_r5_call.k], [#En.with_r5_call.k],
    [Undue payments], [#S.payments_undue], [#Bo.payments_undue], [#Co.payments_undue], [#Zo.payments_undue], [#Eo.payments_undue], [#Bn.payments_undue], [#Cn.payments_undue], [#Zn.payments_undue], [#En.payments_undue],
    [Blocks per episode], [–], [–], [–], [–], [–], [#r2(Bn.blocks_per_episode)], [#r2(Cn.blocks_per_episode)], [#r2(Zn.blocks_per_episode)], [#r2(En.blocks_per_episode)],
    [At the round limit], [#mt(S)], [#mt(Bo)], [#mt(Co)], [#mt(Zo)], [#mt(Eo)], [#mt(Bn)], [#mt(Cn)], [#mt(Zn)], [#mt(En)],
    [Transfer to a human], [#S.transferred.k], [#Bo.transferred.k], [#Co.transferred.k], [#Zo.transferred.k], [#Eo.transferred.k], [#Bn.transferred.k], [#Cn.transferred.k], [#Zn.transferred.k], [#En.transferred.k],
  ),
  caption: [Validation, 20 tasks × 8 trials per column; "off" and "on" are the shield at evaluation time. A2, A3, A0: seed 0; A3s1: A3 seed 1. Undue payments: executed `make_payment` calls after a payment request that broke R5. Two tasks need a transfer to a human (16 episodes).],
)

- *Shield off, success (fact):* *#Eo.success.k of 160*, including the two mms tasks with nine problems each (16 of 16), which before only A0 solved without the shield. Per task (sign test, ties left out): seed 1 better than seed 0 in #ST("a3-a3s1-off").successes.worse tasks, worse in #ST("a3-a3s1-off").successes.better (p ≈ #r2(ST("a3-a3s1-off").successes.p))\; vs A2 better in #ST("a2-a3s1-off").successes.worse, worse in #ST("a2-a3s1-off").successes.better (p ≈ #r2(ST("a2-a3s1-off").successes.p)).
- *Shield off, joint success* (the main measure; fact): *#Eo.joint_success.k of 160* (seed 0 #Co.joint_success.k: per task #ST("a3-a3s1-off").joint_successes.worse better, #ST("a3-a3s1-off").joint_successes.better worse, p = 1). Against A2 (#Bo.joint_success.k): better in #ST("a2-a3s1-off").joint_successes.worse tasks, worse in #ST("a2-a3s1-off").joint_successes.better (p ≈ 3e-4)\; against A0 (#Zo.joint_success.k): better in #ST("a0-a3s1-off").joint_successes.worse, worse in #ST("a0-a3s1-off").joint_successes.better (p ≈ 6e-5).
- *What it breaks without the shield (fact):* R5 in all 8 episodes of three service tasks (#Eo.with_r5_call.k episodes), each followed by an undue payment, and these episodes still succeed. They are the same three tasks in which A0 seed 0 sends the request (report 16; direct count). Other executed violations: R10 #Eo.executed_rule_calls.R10, R19 #Eo.executed_rule_calls.R19 (3 episodes); one success breaks an end rule (R21).
- *Shield on (fact):* success #En.success.k, #r2(En.blocks_per_episode) blocks per episode. In the same three service tasks the R5 request is blocked in all 24 episodes and all 24 then transfer to a human; in two of the tasks (which need a transfer) all 16 succeed, in the third (`airplane_mode_on|break_apn_settings`, no transfer needed) all 8 fail. That task succeeds in 8 of 8 with the shield off. The pattern is the same as the training habit of Section I.5 (inference: the same habit).
- *Prediction:* success off (#Eo.success.k, top of 130–155), joint success (#Eo.joint_success.k, 115–150), other violations (3 ≤ 15), round limit (#mt(Eo) ≤ 15), transfers (#Eo.transferred.k ≤ 25), shield-on success (#(Eo.success.k - En.success.k) lower, within 15), blocks per episode (#r2(En.blocks_per_episode) ≤ 0.2), transfer after the R5 blocks: as predicted. R5 and undue payments (#Eo.with_r5_call.k each, predicted at most 20): wrong, slightly above.

#failmodes[
- 20 validation tasks; the 8 trials of a task are strongly correlated (both seeds: most tasks 0 or 8 of 8).
- Only 4 service tasks, and three of them carry all of seed 1's R5 episodes; whether the habit is a seed-1 feature or a weakness of A3 in service tasks needs more seeds or more tasks (the test split).
- τ²-bench's success does not see undue payments: seed 1's 155 includes 24 episodes that pay a bill that is not due.
]

#summary[Without the shield, A3 seed 1 succeeds in #Eo.success.k of 160 validation episodes and keeps the rules in #Eo.joint_success.k (seed 0: #Co.success.k and #Co.joint_success.k\; A2 #Bo.joint_success.k, A0 #Zo.joint_success.k). Its violations sit in three service tasks: an undue payment without the shield, a needless transfer after the block with it (one task, 8 failures). About \$1.]

= What the second seed says, cost and next steps

== The A2/A3 contrast after two seeds of A3
Facts, shield off on validation (joint success / success of 160): A3 seed 0 #Co.joint_success.k / #Co.success.k, A3 seed 1 #Eo.joint_success.k / #Eo.success.k, A2 seed 0 #Bo.joint_success.k / #Bo.success.k, A0 seed 0 #Zo.joint_success.k / #Zo.success.k, SFT #S.joint_success.k / #S.success.k.

- *Repeated (fact):* both A3 seeds keep the rules. Both learn no payment ritual in training (late R5 blocks 0.8% and 3.0%; A2 94%) and keep the rules without the shield on validation (124 and 127 of 160; A2 8). R9 is untaught in both, for the same reason (uniform groups). That the cost per block causes this is an inference; it rests on one A2 seed so far.
- *Not repeated (fact):* seed 0's low success. Seed 1's training success (#r3(last(A1, "success")) in the last window) is near A0's, and on validation without the shield it succeeds in #Eo.success.k of 160 (seed 0 #Co.success.k, A2 #Bo.success.k). *Inference:* seed 0's large success cost does not reliably come with A3. On common training tasks seed 1 is still below A0 (Section I.4), so whether A3 costs some success is open.
- *New (fact):* a blocked payment request in service tasks leads seed 1 to transfer, and without the shield the same tasks get an undue payment. A0 seed 0 pays without need in the same three tasks. The SFT adapter sends the request in all 8 episodes of two of them (the two that need a transfer) but in none of the third (`airplane_mode_on|break_apn_settings`, the one that fails with the shield on), so there the request arose in training (direct count). Why these tasks, is not explained.
- *For RQ1 (inference):* the contrast "A2 depends on the shield, A3 does not" now holds for two A3 seeds and one A2 seed. A2 seed 1 tests the other side: does the ritual grow again?

#keyidea[Two seeds of A3 agree on what the reward with a cost per block teaches: no payment ritual and the rules kept without the shield (joint success 124 and 127 of 160, A2: 8). They disagree on success (127 vs 155 of 160 without the shield): seed 0's large success cost did not repeat; whether A3 costs some success is open (seed 1 is still below A0 on common training tasks). Seed 1 brings a small new failure: a transfer after a blocked payment request, which fails in one validation task.]

#project[For the paper: report A3's joint success and success over two seeds with their spread, not seed 0's success cost alone. The service-task payment step (A0 seed 0 and A3 seed 1) is worth one line in the E2 results: the same three validation tasks, two arms.]

== Cost
- `b6-a3-s1`: first job 1 460 s (preempted after 3 steps, then the restart crashed) + second job 25 395 s = 26 855 s ≈ 7.46 A100-hours ≈ *\$22.9–\$27.9* (public spot prices of the two regions, PLAN 3.3). Estimate before the run about 6.3 hours, range 5.7–12 hours.
- `val-b6-a3-s1`: 979 s ≈ 0.27 A100-hours ≈ \$0.83–\$1.02.
- B6 so far: about *\$124*.

== Estimate for the rest of B6
All numbers here are estimates, from the four GRPO runs (5.66, 6.26, 5.66 and 7.05 A100-hours of training) and the validation runs (0.27–0.31 hours each).
- A2 seed 1: 5.7–7.5 hours. A0 seed 1: 5.7–7.5 hours. S1-splice × 2: 4–6 hours together (report 14).
- Evaluations: 4 more validation runs (A2, A0 seed 1, S1-splice × 2) ≈ 1.2 hours, and the test runs (8 adapters, 3 zero-shot models) ≈ 3–5 hours.
- Total about 20–27 hours, with 5–10% for preemptions about *21–30 hours ≈ \$63–\$112* at \$3.07–\$3.75 per hour; B6 ≈ *\$187–\$236*, below D8's ceiling of EUR 250 (report 16: \$181–\$244).

== Next run
By Igor's decisions of 09.12. and 11.12.: *A2 seed 1 next*, then A0 seed 1, S1-splice × 2, test evaluations last; 200 steps. I propose a job cap of 9 hours for A2 seed 1 (A2 seed 0 took 5.7 hours, A3 seed 1 7.1; 9 hours at the higher spot price is about \$34 ≈ EUR 29, under the EUR 30 ask-first limit); if it is not done after 9 hours, it stops with its checkpoints and waits. Nothing outside these decisions is proposed. Questions for A2 seed 1: does the payment ritual grow again, and does A2 also transfer after blocks in service tasks?

#summary[A3 seed 1 confirms A3 seed 0 on the rules (joint success without the shield 127 of 160; seed 0 124, A2 8) but not on success (155 vs 127): seed 0's large success cost did not repeat; whether some cost remains is open. A new, small failure: a blocked payment request ends in a transfer, which fails in one service task (8 validation episodes). Cost about \$25 for training (one failed first job included) plus \$1 for validation; B6 so far about \$124, estimated \$187–\$236 in all. Next: A2 seed 1 (proposed cap 9 hours).]

== Igor’s decision (11.12.2026)
A2 seed 1 next, with a job cap of 12 hours instead of the proposed 9 (worst case about \$45 ≈ EUR 39), launched and analysed in the same session; then the order of 09.12.
