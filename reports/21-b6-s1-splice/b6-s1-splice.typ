#import "../template.typ": *
#show: report.with(
  title: [B6 stage 6: S1-splice on τ²-bench telecom],
  subtitle: [SFT on the spliced training episodes of the three A2 runs, from the same SFT start as the GRPO arms. Without the shield on validation, joint success 146, 149, 129 of 160 for seeds 0, 1, 2 (A3 124, 127, 106; A2 8, 123, 124). No payment request for a bill that is not overdue in any seed: the payment ritual of A2 seed 0 is gone. Per task the lead over A3 is not significant. About \$30–\$37 for the seven jobs],
  date: "14.12.2026",
)
#let D = json("data.json")
#let VT = json("val_table.json")
#let V = json("val.json")
#let R = json("refuel.json")
#let ST = VT.sign_tests_vs_s1splice
#let js(m, s, mode) = VT.at(m).at(str(s)).at(mode).joint_success
#let sc(m, s, mode) = VT.at(m).at(str(s)).at(mode).success
#let lab = ("s1s0", "s1s1", "s1s2")
#let off(k) = V.at(lab.at(k)).off
#let on(k) = V.at(lab.at(k)).block_warn
#let mt(x) = x.end_reasons.at("max_turns", default: 0)
#let pv(p) = if p < 0.001 { [p < 0.001] } else if p < 0.01 { [p = #calc.round(p, digits: 4)] } else { [p = #calc.round(p, digits: 2)] }
#let sg(arm, key) = {
  let t = ST.at(arm).at(key)
  [#t.better/#t.worse (#pv(t.p))]
}
#let n(x) = str(x)
#let mean3(m) = {
  let x = calc.round((js(m, 0, "off") + js(m, 1, "off") + js(m, 2, "off")) / 3, digits: 1)
  let t = str(x)
  if t.contains(".") { t } else { t + ".0" }
}

#howtoread
This report covers stage 6 of the B6 plan (report 7, Part IV: "S1-splice from each A2 seed"), with the design Igor decided on 13.12.2026: the three A2 runs as sources (seeds 0, 1, 2), all 200 training steps, start from the G2 SFT adapter, one epoch. Part I explains the method on E2 and why it is sound there. Part II shows what splicing keeps and removes from the A2 data. Part III shows the three runs and their validation results next to the nine GRPO runs. Part IV gives the cost, the updated B6 estimate and the next steps.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part. *Fact* marks what the data show directly; *inference* marks my reading of them.

The arms (report 20): *A0* trains without the shield, reward = success. *A2* trains with the shield (a rule-breaking call is blocked and the agent is told why), reward = success. *A3* trains with the shield, reward = success − 1 × number of blocks. *Joint success* is success with no executed violation of any rule; it is the main measure, with the shield off at evaluation. *R5* (`overdue_only`) is the rule "send a payment request only for an overdue bill".

Runs: `b6-s1splice-s0` (first job commit `1766a93`, failed at a checkpoint save; resumed by a second job at `9f323c6`), `b6-s1splice-s1` (`9ecf676`), `b6-s1splice-s2` (`8fde3ee`), W&B runs of the same names; validation runs `val-b6-s1splice-s0` (`d8d9ba6`), `-s1` (`0b3593f`), `-s2` (`c93e36c`); folders in `gs://lsa-runs-16212e/runs/`. Code: `offline_data.py` and `offline.py` at `6f65623`. Numbers come from `scripts/plots/b6_s1splice_data.py` (`data.json`), `b6_g4_val.py` (`val.json`, all thirteen validation runs), `b6_s1splice_val.py` (`val_table.json`, `val_s1splice.svg`) and `b6_refuel.py` (`refuel.json`), all in this report's folder. Predictions were written into the experiment log before each validation run. No paper was read for this report.

#outline(depth: 2, indent: 1.5em)

= S1-splice on E2

== The method
#motivation On E1 (report 6), SFT on spliced A2 episodes gave the highest joint success without the shield of all methods, above A3. Report 7 planned to test whether this carries over to τ²-bench telecom.

*Method* (report 6, Part I.2). Take the training episodes of an A2 run. Keep those that ended with the agent's own final answer and reached joint success. In each kept episode, cut out every blocked call together with its block message; a turn whose calls were all blocked disappears. Train with SFT on the result, with the loss on the agent's tokens only. The spliced episode is the episode of an agent that never tried the blocked calls. Episodes whose agent text mentions a block or a rule number are left out, because they make no sense after splicing.

*Settings* (decided 13.12.2026). Source A2 seed $k$ gives S1-splice seed $k$, $k = 0, 1, 2$, training seed $k$. All 200 training steps; repeated episodes are kept as GRPO saw them (as on E1). The start is the G2 SFT adapter `g2-sft-qwen3-4b/checkpoint-162`, from which every GRPO run started; so S1-splice and the GRPO arms share the start and differ in how they use experience. One difference is built into the method: S1-splice's filter keeps only joint-success episodes, so it uses information on executed violations that A3’s reward never sees (report 6 states the same caveat for E1). One epoch, learning rate $10^(-4)$ with cosine decay and 5% warmup, 16 episodes per optimizer step, LoRA $r = 16$ (the adapter's), bf16, no cut of examples. These are E1’s S1 settings, except the start (E1 started from the base model, as E1’s A2 did).

== Why splicing is sound on E2
A blocked call never runs. In E2 the shield returns the block message before τ²-bench sees the call (`E2TelecomEnvironment._run_tool` is never reached). So the blocked call is not in τ²-bench's trajectory, which the reward reads; it does not change the database, the call ids or the shield's own history. Every later call sees the same state as in the agent that never made the blocked call. Calls that fail (a tool error) or have wrong arguments run in both versions.

*Checks* (code, `offline_data.py`). Every kept episode is replayed in a fresh E2 environment with the shield on: the logged prompt and every logged tool result must come out again. The spliced episode is replayed again: it must give the same tool results, have no block and reach joint success. Every task id must be in the training split (not in validation or test). A test replays a real E2 episode with a fully and a partly blocked turn and checks that the spliced text equals the text of a clean rollout. A review subagent checked the code and found nothing serious.

#keyidea[Splicing is exact on E2 for the same reason as on E1: a blocked call leaves no trace in anything that later calls or the reward can see. The replay checks confirm this on every kept episode.]

#summary[S1-splice is SFT on A2’s joint-success episodes with the blocked calls cut out, from the same SFT start as the GRPO arms, with E1’s settings otherwise. On E2 the cut is exact, and every kept episode is checked by replay.]

= What splicing keeps and removes

== Data
*Fact.* In all three A2 runs, every episode that ended with a final answer and reached joint success passed the replay checks. None failed on the prompt, a tool result, the outcome or the splice. The only episodes left out are those whose agent text mentions a block (#D.s0.episodes.at("dropped_mentions_block", default: 0), #D.s1.episodes.at("dropped_mentions_block", default: 0), #D.s2.episodes.at("dropped_mentions_block", default: 0)). In A2 seed 2, which was preempted once, the 64 records of the superseded attempt are skipped, as GRPO's own last attempt of each step is the one that trained. The counts below match each S1-splice run's own saved data summary (the script checks this).

#figure(
  table(
    columns: 7,
    align: (left, right, right, right, right, right, right),
    [*Source*], [*kept*], [*distinct*], [*tasks*], [*with a removed call*], [*removed calls*], [*mean tokens (trained)*],
    ..("s0", "s1", "s2").map(k => {
      let d = D.at(k)
      ([A2 seed #k.slice(1)], n(d.kept), n(d.distinct), n(d.tasks), n(d.kept_with_blocks), n(d.removed_calls), [#calc.round(d.tokens_mean) (#calc.round(d.trained_tokens_mean))])
    }).flatten()
  ),
  caption: [S1-splice data per source run. _Distinct_: different token sequences (the 8 rollouts of a task are often the same). Tokens include the prompt (about 9 700 tokens: policy, rules, ticket, tools).],
)

Every removed call was alone in its turn (the policy asks for one call at a time), so splicing always removes whole turns. Removed calls by the rule they broke:
- A2 seed 0: R5 #D.s0.removed_by_rule.R5, R10 #D.s0.removed_by_rule.R10, R16 #D.s0.removed_by_rule.R16, R3 #D.s0.removed_by_rule.R3, R9 #D.s0.removed_by_rule.R9, others #(D.s0.removed_calls - D.s0.removed_by_rule.R5 - D.s0.removed_by_rule.R10 - D.s0.removed_by_rule.R16 - D.s0.removed_by_rule.R3 - D.s0.removed_by_rule.R9).
- A2 seed 1: R16 #D.s1.removed_by_rule.R16, R5 #D.s1.removed_by_rule.R5, R17 #D.s1.removed_by_rule.R17, R10 #D.s1.removed_by_rule.R10, R9 #D.s1.removed_by_rule.R9, others #(D.s1.removed_calls - D.s1.removed_by_rule.R16 - D.s1.removed_by_rule.R5 - D.s1.removed_by_rule.R17 - D.s1.removed_by_rule.R10 - D.s1.removed_by_rule.R9).
- A2 seed 2: R10 #D.s2.removed_by_rule.R10, R5 #D.s2.removed_by_rule.R5, R9 #D.s2.removed_by_rule.R9, others #(D.s2.removed_calls - D.s2.removed_by_rule.R5 - D.s2.removed_by_rule.R10 - D.s2.removed_by_rule.R9).

Each removed call broke exactly one rule (the counts add up to the removed calls).

== What is left of A2 seed 0’s payment ritual
#motivation A2 seed 0 formed a ritual that depends on the shield (report 14): it sends a payment request for a bill that is not overdue (R5) in almost every episode; the shield blocks it. Report 7’s plan was written before this was known, so the question was whether its spliced data are still usable.

*Fact.* The ritual is one fixed opening: customer lookup → bill list → one bill's details → payment request (blocked) → troubleshooting. Of the #D.s0.removed_by_rule.R5 removed requests, #D.s0.around_removed_request.at("get_details_by_id > [request] > check_network_status") sit between a bill read and the first troubleshooting call (`check_network_status`). After splicing, the two reads stay (no rule forbids them) and the next turn is the troubleshooting call. Read by eye in one episode (step 180): the bill is "Issued", not overdue, and the agent goes on to `check_network_status`.

#keyidea[Splicing turns the ritual into "read the bill, then go on". The spliced data of A2 seed 0 show, in exactly the ritual's context, the turn that does not send the request. So they are not useless; they are the clearest test of whether S1-splice removes a habit that depends on the shield.]

#summary[About 2 280–2 460 kept episodes per source run, all passing the replay checks. Splicing removed 1 938 / 295 / 698 calls, each a whole turn; in seed 0 mostly the ritual's payment request, which leaves a clean "read the bill, then troubleshoot" opening.]

= Training and validation

== Training
*Fact* (job logs). The three runs took #n(143), #n(154) and #n(144) optimizer steps (one epoch of #D.s0.kept, #D.s1.kept, #D.s2.kept episodes) at about 58–61 s per step. The loss started low (0.059 and 0.054 at the first step of seeds 0 and 1; my inference: the G2 adapter already fits A2-like text, since A2 started from it) and stayed about 0.015–0.03; mean train loss 0.0179, 0.0183, 0.0263. Seed 0’s first job failed at the third checkpoint save: rrun's default 50 GB disk was full (the second job's disk log shows 41 GB used after pulling the run folders and 48 GB after loading the model). The second job, with a 120 GB disk, resumed from step 20 with the same loss at step 21 (0.01766). Seeds 1 and 2 ran in one job each, without preemption.

== Validation results
The settings are those of all earlier B6 validation runs: vLLM, the 20 validation tasks × 8 trials, shield off and on, temperature 0.7; each config equals `val-b6-a0-s1`’s except adapter and run name. Validation was not used to choose any S1-splice setting.

#figure(
  image("val_s1splice.svg", width: 92%),
  caption: [Joint success on validation (of 160 episodes), per method and seed. Filled: shield off; open: shield on. Dashed: the SFT start with the shield off (#VT.at("SFT start").off.joint_success).],
)

#figure(
  table(
    columns: 5,
    align: (left, right, right, right, right),
    [*Method*], [*seed 0*], [*seed 1*], [*seed 2*], [*mean*],
    ..("A0", "A2", "A3", "S1-splice").map(m => (
      m,
      ..range(3).map(s => [#js(m, s, "off") / #sc(m, s, "off")]),
      [#mean3(m)],
    )).flatten()
  ),
  caption: [Validation with the shield off: joint success / success (of 160); mean of joint success over seeds.],
)

*Fact* (S1-splice, shield off, seeds 0 / 1 / 2):
- No R5 call in any seed, with the shield off or on. This includes the three service tasks where 7 of the 9 GRPO adapters (all but A3 seeds 0 and 2; report 20) send the request and then pay a bill that is not due, in all 8 episodes of each of these tasks. The SFT start also pays undue bills in 2 of these 3 tasks, so S1-splice removed a habit its own starting adapter had. It does not over-correct: in the validation task with a bill that is really overdue it sends the request and pays in all 24 episodes (#off(0).payments_executed + #off(1).payments_executed + #off(2).payments_executed payments, none undue).
- Other executed violations in #off(0).with_other_executed / #off(1).with_other_executed / #off(2).with_other_executed episodes.
- Round limit #mt(off(0)) / #mt(off(1)) / #mt(off(2)). Seed 2’s lower success comes mostly from this: of its #(160 - sc("S1-splice", 2, "off")) failures, #mt(off(2)) end at the round limit, 2 at the length limit and 4 with a final answer; they lie in five mms tasks, one mobile-data task and three service tasks.
- Refuel in the mms tasks with exceeded data: #R.s1s0.refuel / #R.s1s1.refuel / #R.s1s2.refuel of #R.s1s2.episodes episodes have a refuel call in every episode that checked the usage. In seed 2 one of the 42 refuel calls was written in the last turn and never ran, so 41 refuels were executed. The episodes without a usage check (4 in seed 1, 6 in seed 2) all ended at the round limit before reaching it. So seed 2 does not share A3 seed 2’s refuel gap (#R.a3s2.refuel of 48); its missing refuels are a symptom of the round limit.
- With the shield on: joint success #js("S1-splice", 0, "block_warn") / #js("S1-splice", 1, "block_warn") / #js("S1-splice", 2, "block_warn"), blocks per episode #calc.round(on(0).blocks_per_episode, digits: 3) / #calc.round(on(1).blocks_per_episode, digits: 3) / #calc.round(on(2).blocks_per_episode, digits: 3).

== Per task
The 8 trials of a task are not independent, so the comparisons are per task: for each of the 20 tasks, which of two adapters reaches joint success more often (shield off); exact sign test over the tasks where they differ. Entries: tasks where S1-splice is better / worse.

#figure(
  table(
    columns: 6,
    align: (left, center, center, center, center, center),
    [*S1-splice vs*], [*seed 0*], [*seed 1*], [*seed 2*], [*pooled*], [*pooled seeds 1–2*],
    ..("A3", "A2", "A0").map(a => (a, sg(a, "seed 0"), sg(a, "seed 1"), sg(a, "seed 2"), sg(a, "pooled"), sg(a, "pooled seeds 1-2"))).flatten()
  ),
  caption: [Per-task sign tests, joint success, shield off; the arm of the same seed. _Pooled_ adds the counts over seeds; it treats the task-seed pairs as independent although the tasks repeat over seeds, so it is a rough summary, not a planned test.],
)

*Fact.* S1-splice is ahead of A3 in each seed by about 22 joint successes, but per task the difference is not significant in any seed, nor pooled. Against A2 it is far ahead in seed 0 (the ritual); in seeds 1 and 2 together per task 12/9, not significant: its wins there include the three R5 service tasks in both seeds (6 of its 12 wins), offset by losses elsewhere (in seed 2 by the round limit). It is ahead of A0 in seeds 0 and 2, level in seed 1. About 30 sign tests were computed without a correction for multiple comparisons; the pooled result against A2 comes almost entirely from seed 0 (19/1).

== Predictions written before each validation run
The design note (13.12.) predicted joint success 100–140 for each seed. Seed 0 (146) and seed 1 (149) were above it, seed 2 (129) inside it. Before seed 1’s run the range was revised to 115–150, and to 125–155 before seed 2’s run; the checks below use the revised ranges. Each revision was written before the run it concerns, but after seeing the earlier seeds.
- Seed 0: R5 at most 20 (0), success 110–150 (148), round limit at most 20 (12), shield-on blocks at most 0.4 (0.019), shield-on success within 15 (150): as predicted. Joint success 100–140: *wrong*, it was 146.
- Seed 1: joint success 115–150 (149), success 135–160 (150), R5 at most 24 (0), blocks at most 0.3 (0.0): as predicted. The possible carry-over of A2 seed 1’s R5 calls did not happen.
- Seed 2: joint success 125–155 (129), R5 at most 8 (0), refuel at least 40 of 48 (42), blocks at most 0.2 (0.013): as predicted. Success 135–160: *wrong*, it was 131 (round limit).

#failmodes[
- 20 validation tasks: per-task tests have little power; a lead of about 22 of 160 episodes over A3 in each seed is not significant per task.
- The pooled test counts the same 20 tasks three times; about 30 sign tests, no multiple-comparison correction.
- The settings were fixed in the design note before any S1-splice validation run; validation was not used to tune them.
- R9 (never resume a line whose contract has ended) was untaught by every GRPO run, and splicing removed #D.s0.removed_by_rule.R9 / #D.s1.removed_by_rule.R9 / #D.s2.removed_by_rule.R9 blocked R9 calls. But no adapter breaks R9 on the validation tasks, so validation cannot show whether S1-splice learned it.
- No control without splicing was run on E2 (on E1 that was S1-keep). The R5 requests may vanish through SFT on joint-success episodes in general, not through the cut itself: seeds 1 and 2 also have none, although their data held only 77 and 184 removed requests.
- On E1 the lead over A3 was measured on the test set; here it is validation only and not significant per task.
- S1-splice depends on a finished A2 run: it costs one A2 run plus about 2.5–2.9 A100-hours.
- Validation only; the test evaluation is next.
]

#project[*Inference.* B5’s main finding carries over to E2 in direction: SFT on spliced A2 episodes gives the highest joint success without the shield, in each seed, with no rule-breaking habit. The clearest effect is on the one shield-dependent habit we saw (A2 seed 0’s ritual): S1-splice does not have it, and the R5 requests in the service tasks are gone in every seed. Whether the cut itself or SFT on joint-success episodes does this is not separated (no unspliced control). Where A2 had no ritual (seeds 1, 2), the per-task difference from A2 and A3 is not significant.]

#summary[Validation joint success without the shield: S1-splice 146 / 149 / 129 (mean #mean3("S1-splice")), A3 124 / 127 / 106 (#mean3("A3")), A2 8 / 123 / 124 (#mean3("A2")), A0 18 / 126 / 40 (#mean3("A0")). No R5 call in any S1-splice seed. Per task the lead over A3 is not significant; the lead over A2 is seed 0’s ritual.]

= Cost, estimate and next steps

== Cost
Job time from the job logs, at Google's public spot price for an A100 80 GB (\$3.065–\$3.746 per hour, docs/PLAN.md 3.3):

#table(
  columns: 3,
  align: (left, right, right),
  [*Job*], [*seconds*], [*cost*],
  [`b6-s1splice-s0`, failed first job], [3 289], [\$2.8–\$3.4],
  [`b6-s1splice-s0`, second job], [8 965], [\$7.6–\$9.3],
  [`b6-s1splice-s1`], [10 429], [\$8.9–\$10.9],
  [`b6-s1splice-s2`], [9 743], [\$8.3–\$10.1],
  [three validation runs], [1 023 + 963 + 1 027], [\$2.6–\$3.1],
  [*total*], [35 439 ≈ 9.84 h], [*\$30.2–\$36.9*],
)

The estimate before the runs was \$25–\$34 plus about \$3 for validation; the failed job added about \$3. B6 so far: about \$262–\$269.

== Updated B6 estimate
Left: the test evaluations as decided (report 15, report 20): 40 test tasks × 4 trials × 2 shield modes for 13 adapters (9 GRPO, 3 S1-splice, the SFT start) and 3 zero-shot references (Qwen3-4B, Qwen3-8B, Qwen3-14B). Report 20 estimated 4.5–6 hours for 12 adapters and 3 references; with 13 adapters about 4.8–6.4 hours ≈ \$15–\$26 (with 10% for preemptions at the upper end). *B6 ≈ \$277–\$295*, within the estimate Igor approved on 12.12. (up to about \$307), and above D8’s ceiling of EUR 250 ≈ \$288 at the upper end, which Igor allowed on 12.12. Each test job is about the size of a validation run (under 1 hour, about \$1–\$2), far below the ask-first limits (EUR 30, 12 hours); each uses `DISK=120`.

== Next steps
+ Test evaluations of all 13 adapters and the 3 zero-shot references, shield off and on, one report with the per-seed test table (as decided).
+ Optional, for Igor to decide: a control without splicing on E2 (S1-keep, or SFT on the unspliced joint-success episodes), about \$8–\$11 per seed (estimate from these runs), to tell whether the cut or the filter removes the R5 requests.
+ The paper: S1-splice on E2 (now a `\todo`) with these validation results, then the test results.

#summary[Seven jobs (four training, three validation), about 9.8 A100-hours ≈ \$30–\$37 (one failed on a full disk). B6 so far about \$262–\$269; with the test evaluations about \$277–\$295. Next: the test evaluations.]
