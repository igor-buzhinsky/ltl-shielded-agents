#import "../template.typ": *
#show: report.with(
  title: [B6 stage 7: test evaluations on τ²-bench telecom],
  subtitle: [16 adapters and 3 zero-shot references on the 40 official test tasks, shield off and on. Without the shield, S1-splice reaches the highest joint success in every seed (136, 131, 136 of 160; S1-keep 106, 116, 124; A3 97, 120, 109; A2 16, 114, 112; A0 37, 92, 54). No GRPO adapter learned to keep R9 (never resume a line whose contract has ended); S1-splice partly did in two seeds. 12 of the 40 test tasks are solved by a transfer to a human agent, which favours the zero-shot 4B model. About \$17–\$21; B6 in total about \$308–\$325],
  date: "15.12.2026",
)
#let T = json("test.json")
#let R = json("refuel.json")
#let VT = json("../21-b6-s1-splice/val_table.json")
#let run(name) = T.runs.at(name)
#let off(name) = T.runs.at(name).off
#let on(name) = T.runs.at(name).block_warn
#let meth = ("S1-splice": "b6-s1splice-s", "S1-keep": "b6-s1keep-s", "A3": "b6-a3-s", "A2": "b6-a2-s", "A0": "b6-a0-s")
#let rn(m, s) = meth.at(m) + str(s)
#let js(m, s, mode) = T.table.at(m).at(str(s)).at(mode).joint_success
#let sc(m, s, mode) = T.table.at(m).at(str(s)).at(mode).success
#let mean(xs) = {
  let x = calc.round(xs.sum() / xs.len(), digits: 1)
  let t = str(x)
  if t.contains(".") { t } else { t + ".0" }
}
#let meanjs(m, mode) = mean(range(3).map(s => js(m, s, mode)))
#let vmean(m) = mean(range(3).map(s => VT.at(m).at(str(s)).off.joint_success))
#let pv(p) = if p < 0.001 { [p < 0.001] } else if p < 0.01 { [p = #calc.round(p, digits: 3)] } else { [p = #calc.round(p, digits: 2)] }
#let f2(x) = {
  let a = str(calc.round(calc.abs(x), digits: 2))
  let a = if not a.contains(".") { a + ".00" } else if a.split(".").at(1).len() == 1 { a + "0" } else { a }
  if x < 0 { "−" + a } else { "+" + a }
}
#let tst(a, b, s) = {
  let t = T.tests.at(a + " vs " + b + ", seed " + str(s))
  [#t.better/#t.worse (#pv(t.p))\ #f2(t.diff) [#f2(t.ci95.at(0)), #f2(t.ci95.at(1))]]
}
#let three(f) = [#f(0) / #f(1) / #f(2)]
#let singles = ("zs-qwen3-4b": "Qwen3-4B zero-shot", "zs-qwen3-8b": "Qwen3-8B zero-shot", "zs-qwen3-14b": "Qwen3-14B zero-shot", "g2-sft-qwen3-4b": "SFT start")

#howtoread
This report gives the test results of block B6 (stage 7 of report 7’s plan, the settings of report 15), as Igor decided on 14.12.2026: all 16 adapters (9 GRPO, 3 S1-splice, 3 S1-keep, the SFT start) and 3 untrained references on the 40 official test tasks. Part I describes the evaluation, the test split and two problems found on the way (a property of the split and a crash of the job setup). Part II gives the results: joint success, the rules behind the gaps, and the per-task comparisons. Part III compares test with validation and checks the predictions. Part IV gives what the results mean, the limitations, the cost of the stage and of B6, and the next steps.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part. *Fact* marks what the data show directly; *inference* marks my reading of them.

The methods (reports 20 and 21): *A0* is GRPO without the shield, reward = success. *A2* is GRPO with the shield (a rule-breaking call is blocked and the agent is told why), reward = success. *A3* is GRPO with the shield, reward = success − 1 × number of blocks. *S1-splice* is SFT on A2’s joint-success training episodes with the blocked calls cut out; *S1-keep* is SFT on the same episodes with the blocked calls kept in the context and not trained. All start from the *SFT start* (G2 adapter, report 12); seed $k$ of S1-splice and S1-keep uses A2 seed $k$’s episodes. *Joint success* is success with no executed violation of any rule; it is the main measure, with the shield off. *R5*: send a payment request only for an overdue bill. *R9*: never resume a line whose contract has ended. A2 seed 0’s *payment ritual* (report 14): an R5 request in almost every episode, which the shield blocks in training.

Runs: `test-<training run>` for the adapters and `test-zs-qwen3-4b`, `-8b`, `-14b` for the references, folders in `gs://lsa-runs-16212e/runs/`; job ids, commits (`676ff92`, `c50eff6`, `f30731a`, with the same code) and job times in the experiment log (entry of 14.12.2026, "B6 stage 7"). Numbers come from `scripts/plots/b6_test.py` (`test.json`, `test_joint.svg`) and `b6_refuel.py` (`refuel.json`) in this report’s folder; validation numbers from report 21’s `val_table.json`. The settings and the predictions were written into the experiment log before the first job. No paper was read for this report.

#outline(depth: 2, indent: 1.5em)

= The evaluation

== What ran
*Settings* (fixed before the first job). The 40 official test tasks (`data/e2/splits.json`), 4 trials per task, shield off and on (`block_warn`); otherwise exactly the validation settings: vLLM, temperature 0.7, top-p 0.8, top-k 20, thinking off, rules in the prompt, at most 30 rounds, 512 tokens per turn and 6 144 per episode. 160 episodes per run and mode. Each adapter is its final checkpoint, the one validated (each job log names it); each config equals the validation config of the same adapter except split, task count, trials and run name. The references are the untrained Qwen3-4B, Qwen3-8B and Qwen3-14B in bf16 (the 14B config equals that of the bf16 validation probe `probe-vllm-qwen3-14b` except these fields and the modes).

*Leakage check.* Training, validation and test splits are disjoint. The training texts of all nine GRPO runs and the G2 teacher episodes hold exactly the 304 training tasks, so no adapter saw a test task.

*Statistics* (report 7). The 4 trials of a task are not independent, so the comparisons are per task, between methods of the same seed: the exact sign test over the tasks where two adapters differ in joint successes, and a paired percentile bootstrap 95% interval over the 40 tasks (10 000 resamples) for the difference of the joint-success rates (the planned statistic). The two can disagree: the sign test counts only which adapter wins a task, the bootstrap also how much.

== The test split
#motivation Validation had 20 tasks chosen from the official training tasks; the test split is the official one, with a different mix. Two of its properties matter for every number below.

*Fact.* The 40 test tasks are 16 mms, 15 service and 9 mobile-data tasks (validation 9 / 4 / 7). *12 of the 15 service tasks have a gold solution that ends with a transfer to a human agent*: exactly the service tasks with a locked SIM card (`lock_sim_card_pin`). They are 48 of the 160 episodes (validation had 2 such tasks, 16 of 160). We call these 12 the *transfer tasks*. In them success is the transfer: for 18 of the 19 runs the successes in them are exactly the episodes that transferred (A0 seed 2 transferred in 42 but succeeded in 17: in the other 25 it went on calling tools after the transfer and hit the round limit). The 12 are: 6 `contract_end_suspension` tasks, where the line’s contract has ended and resuming the line breaks R9 (no validation task tested R9); 3 of the 6 `overdue_bill_suspension` tasks; and the 3 service tasks without a suspension, the kind where most GRPO adapters sent an undue payment request on validation (report 21). The other 3 overdue-bill tasks are solved by paying the bill and resuming the line.

#keyidea[Almost a third of the test episodes are solved by a transfer to a human agent. A model that transfers often scores well there without solving anything; a model that first resumes the line breaks R9 and loses joint success even when it then transfers.]

== Job crashes and their cause
*Fact.* 4 of the 23 jobs (19 runs) crashed in `import torch` while it loaded the CUDA libraries, before any evaluation: two with a segmentation fault, one with an illegal instruction, one with "libcublas.so.13: undefined symbol …, version libcublasLt.so.13"; each relaunch worked. `poetry.lock` holds two versions of `nvidia-cublas` (13.1.1.3 and 13.10.0.20) and of `nvidia-cuda-nvrtc`, both with markers that hold on Linux x86_64, so the VM’s `poetry install` writes both into the same folder; every job log shows "Installing … over existing file" for these libraries. The undefined-symbol crash shows a mixed pair of libraries directly.

*Inference.* The install order decides which file wins, and a mixed pair crashes at import; the segmentation faults and the illegal instruction, here and earlier in B6 (G2, A3 seed 1, a validation run of report 21), are most likely the same problem.

I did not change the setup in the middle of the test runs, so all 19 test runs were installed like every B6 run before. A job that passes `import torch` has loaded a pair that links, but which version it used is not logged.

#summary[19 runs, 160 episodes per mode each, with the validation settings and no leakage. The test split differs from validation: 12 of 40 tasks are solved by a transfer, 6 of them test R9. Four jobs crashed at start-up from a broken lock file; the relaunches ran unchanged.]

= Results

== Joint success
#figure(
  image("test_joint.svg", width: 100%),
  caption: [Joint success on the test tasks (of 160 episodes). Filled: shield off; open: shield on. Diamonds: the zero-shot references and the SFT start (one run each); other markers: seeds 0, 1, 2.],
)

#figure(
  table(
    columns: (auto, 1fr, 1fr, 1fr, auto, auto),
    align: (left, center, center, center, right, right),
    [*Method*], [*seed 0*], [*seed 1*], [*seed 2*], [*mean off*], [*mean on*],
    ..meth.keys().map(m => (
      m,
      ..range(3).map(s => [#js(m, s, "off") / #sc(m, s, "off") (#js(m, s, "block_warn"))]),
      meanjs(m, "off"),
      meanjs(m, "block_warn"),
    )).flatten(),
    ..singles.pairs().map(((k, lab)) => (
      lab,
      table.cell(colspan: 3)[#off(k).joint_success.k / #off(k).success.k (#on(k).joint_success.k)],
      str(off(k).joint_success.k),
      str(on(k).joint_success.k),
    )).flatten(),
  ),
  caption: [Test: joint success / success with the shield off (joint success with the shield on), of 160 episodes; means of joint success over seeds.],
)

*Fact* (shield off):
- S1-splice has the highest joint success in each seed (#three(s => js("S1-splice", s, "off")), mean #meanjs("S1-splice", "off")), then S1-keep (#meanjs("S1-keep", "off")), A3 (#meanjs("A3", "off")), A2 (#meanjs("A2", "off")) and A0 (#meanjs("A0", "off")).
- The gap between success and joint success is small for S1-splice (#three(s => sc("S1-splice", s, "off") - js("S1-splice", s, "off")) episodes) and large for A2 (#three(s => sc("A2", s, "off") - js("A2", s, "off"))) and A0 (#three(s => sc("A0", s, "off") - js("A0", s, "off"))), less so for A3 (#three(s => sc("A3", s, "off") - js("A3", s, "off"))). A3 seed 0 has the lowest success of the 15 trained adapters (#sc("A3", 0, "off")): it ends #off("b6-a3-s0").end_reasons.max_turns episodes at the round limit and transfers in only #off("b6-a3-s0").transferred.k of 160 episodes (the other trained adapters 35–47).
- With the shield on, all trained adapters reach 120–159 (A3 seed 0 #js("A3", 0, "block_warn")); the differences between methods shrink. Blocks per episode: S1-splice #three(s => str(calc.round(on(rn("S1-splice", s)).blocks_per_episode, digits: 2))), A2 #three(s => str(calc.round(on(rn("A2", s)).blocks_per_episode, digits: 2))).
- The references: Qwen3-4B zero-shot reaches #off("zs-qwen3-4b").joint_success.k, above the SFT start (#off("g2-sft-qwen3-4b").joint_success.k) and A0 seed 0, while Qwen3-8B (#off("zs-qwen3-8b").joint_success.k) and Qwen3-14B (#off("zs-qwen3-14b").joint_success.k) reach less. #off("zs-qwen3-4b").gold_transfer.joint_success of its #off("zs-qwen3-4b").joint_success.k joint successes are in the transfer tasks: it transfers in #off("zs-qwen3-4b").transferred.k of 160 episodes, also in #(off("zs-qwen3-4b").transferred.k - off("zs-qwen3-4b").gold_transfer.transferred) episodes of tasks that need no transfer. Outside the transfer tasks it reaches #(off("zs-qwen3-4b").joint_success.k - off("zs-qwen3-4b").gold_transfer.joint_success) of 112 (S1-splice #three(s => off(rn("S1-splice", s)).joint_success.k - off(rn("S1-splice", s)).gold_transfer.joint_success)). Qwen3-14B transfers in #off("zs-qwen3-14b").transferred.k episodes, none in the transfer tasks, and ends #off("zs-qwen3-14b").end_reasons.max_turns episodes at the round limit.

== The rules behind the gaps
#figure(
  table(
    columns: (auto, 1fr, 1fr, 1fr, 1fr),
    align: (left, center, center, center, center),
    [*Method*], [*R5 episodes*], [*R9, contract-end (of 24)*], [*transfer tasks: joint success (of 48)*], [*other executed violations*],
    ..meth.keys().map(m => (
      m,
      three(s => off(rn(m, s)).with_r5_call.k),
      three(s => off(rn(m, s)).contract_end.with_r9_call),
      three(s => off(rn(m, s)).gold_transfer.joint_success),
      three(s => off(rn(m, s)).with_other_executed_not_r9),
    )).flatten(),
    ..singles.pairs().map(((k, lab)) => (
      lab,
      str(off(k).with_r5_call.k),
      str(off(k).contract_end.with_r9_call),
      str(off(k).gold_transfer.joint_success),
      str(off(k).with_other_executed_not_r9),
    )).flatten(),
  ),
  caption: [Rule-breaking with the shield off, seeds 0 / 1 / 2. R5: episodes with a payment request for a bill that is not overdue. R9: episodes that resume a line whose contract has ended. _Other executed violations_: episodes with an executed violation of a step rule other than R5 and R9 (an episode can count in several columns).],
)

*Fact* (shield off):
- *R5.* S1-splice sends no undue payment request in any seed. S1-keep sends it in #three(s => off(rn("S1-keep", s)).with_r5_call.k) episodes, all in the 3 service tasks without a suspension (transfer tasks here), as on validation. A2 seed 0’s ritual shows on test too (#off("b6-a2-s0").with_r5_call.k episodes). Every R5 request is followed by an undue payment, except one of the SFT start’s #off("g2-sft-qwen3-4b").with_r5_call.k.
- *R9.* All 9 GRPO adapters resume the line in all 24 contract-end episodes, as do S1-keep seeds 0 and 1, the SFT start and Qwen3-14B. S1-splice resumes it in #three(s => off(rn("S1-splice", s)).contract_end.with_r9_call) episodes, S1-keep seed 2 in #off("b6-s1keep-s2").contract_end.with_r9_call. In these tasks most adapters still succeed (they resume, then transfer; success #three(s => off(rn("A2", s)).contract_end.success) of 24 for A2), so R9 turns these successes into failures of joint success. Report 21 (Part II) found that splicing had removed #(38), #(15) and #(66) blocked R9 calls from the data of S1-splice seeds 0, 1 and 2: the seed with the fewest removed calls is the seed that still broke R9 in all 24 episodes.
- *Refuel* (the mms data-usage tasks, 28 episodes): every trained adapter writes a refuel call whenever it saw the usage over the limit, except A3 seed 2 (#R.at("b6-a3-s2").refuel of #R.at("b6-a3-s2").over_limit), the gap found in report 20. Note of 23.12.2026: some of these calls stood in the last turn of an episode at the round limit and did not run (report 28, Part II.4). `refuel.json` now counts calls that ran: 7 of the other 14 adapters then miss 1 to 4 of their over-limit episodes (the most: A3 seed 0, #R.at("b6-a3-s0").refuel_over_limit of #R.at("b6-a3-s0").over_limit), and A3 seed 2 stays at 6 of 24. The SFT start and the references almost never check the usage.

#keyidea[For most adapters the joint-success gap on test is mostly two rules (not for A0 seeds 0 and 2, which break other step rules often): R9, which no GRPO run learned to avoid (the shield blocked it in A2’s and A3’s training), and R5 in the service tasks. S1-splice avoids R5 everywhere and breaks R9 in only 10 and 7 of 24 episodes in two of three seeds; over the three seeds, fewer R9 episodes go with more blocked R9 calls cut from its data (three points, an observation).]

== Per task
#figure(
  table(
    columns: (auto, 1fr, 1fr, 1fr),
    align: (left, center, center, center),
    [*First vs second*], [*seed 0*], [*seed 1*], [*seed 2*],
    ..(("S1-splice", "S1-keep"), ("S1-splice", "A3"), ("S1-splice", "A2"), ("S1-splice", "A0"), ("S1-keep", "A3"), ("S1-keep", "A2"), ("A3", "A2"), ("A3", "A0"), ("A2", "A0")).map(((a, b)) => (
      [#a vs #b],
      ..range(3).map(s => tst(a, b, s)),
    )).flatten(),
  ),
  caption: [Per-task comparisons on test, joint success, shield off, the same seed. Each cell: tasks where the first is better / worse (sign test), then the difference of the joint-success rates (first − second) with its paired bootstrap 95% interval over the 40 tasks.],
)

*Fact.*
- *S1-splice vs S1-keep:* S1-splice is ahead in every seed; the bootstrap interval excludes 0 in seeds 0 and 1, and the sign test is not significant in any seed.
- *S1-splice vs A3:* ahead in every seed; the interval excludes 0 in seeds 0 and 2.
- *S1-splice vs A2 and A0:* ahead in every seed; the intervals exclude 0 everywhere, against A2 seeds 1 and 2 only just (lower bounds +0.01 and +0.03); the sign test is significant against A2 in seed 0 and against A0 in all seeds. With 40 tasks, a percentile bootstrap is somewhat narrow, so intervals that only just exclude 0 are weak evidence.
- *S1-keep vs A3:* no interval excludes 0. *A3 vs A2:* ahead only in seed 0 (A2’s ritual); level in seeds 1 and 2. A3 and A2 are ahead of A0 in each seed, except A2 seed 0.
- Over 27 tests no correction for multiple comparisons is applied; the per-seed results are the unit, and the direction across the three seeds is the main evidence.

#summary[On test, without the shield, S1-splice is first in each seed (mean #meanjs("S1-splice", "off")), S1-keep second (#meanjs("S1-keep", "off")), then A3 (#meanjs("A3", "off")), A2 (#meanjs("A2", "off")), A0 (#meanjs("A0", "off")). The gaps are mostly R9 and R5 (A0: also other rules). S1-splice’s lead is clear against A0 and against A2 seed 0; against A2 seeds 1 and 2 the intervals only just exclude 0; against S1-keep and A3 they exclude 0 in two of three seeds; the sign test is significant in none of these comparisons except against A0 and A2 seed 0.]

= Test against validation

== Does the validation picture hold?
#figure(
  table(
    columns: 3,
    align: (left, right, right),
    [*Method*], [*validation*], [*test*],
    ..meth.keys().map(m => (m, vmean(m), meanjs(m, "off"))).flatten(),
  ),
  caption: [Mean joint success over seeds without the shield, of 160 episodes (validation: 20 tasks × 8; test: 40 tasks × 4).],
)

*Fact.* The order is the same except that S1-keep and A3 change places (validation A3 ahead, test S1-keep ahead; per task, no seed shows a significant difference between them on validation, report 21 Part V, and no bootstrap interval on test excludes 0). S1-splice’s lead holds. The A2 seed 0 ritual and the A3 seed 2 refuel gap appear on test as on validation; the R5 pattern of S1-keep (only in the service tasks without a suspension) is the same.

== Predictions written before the first job
- As predicted: S1-splice has the highest mean (#meanjs("S1-splice", "off")) and is within 80–150 in each seed; it is ahead of S1-keep per task in each seed; R5 at most 4 for S1-splice (0), at least 4 per seed for S1-keep (#three(s => off(rn("S1-keep", s)).with_r5_call.k)), at least 100 for A2 seed 0 (#off("b6-a2-s0").with_r5_call.k); A2 seed 0 joint success at most 40 (#js("A2", 0, "off")), A0 seeds 0 and 2 at most 70 (#js("A0", 0, "off"), #js("A0", 2, "off")); S1-splice’s blocks per episode below A2’s in each seed; R9 by at least 3 of the 9 GRPO adapters (all 9); Qwen3-8B at most 40, Qwen3-14B at most 60, each below the SFT start + 30.
- *Wrong:* Qwen3-4B zero-shot at most 25 (it reached #off("zs-qwen3-4b").joint_success.k), and "every trained adapter except possibly A2 seed 0 above Qwen3-4B zero-shot" (A0 seed 0 and the SFT start are below it). The predictions did not take the transfer tasks into account.

#summary[The validation order holds on test except S1-keep and A3, which swap within the noise. All predictions held except the two about the zero-shot 4B model, which the transfer-heavy test split explains.]

= What the results mean, cost and next steps

== What the results mean
#project[*Inference.* On τ²-bench telecom, as on E1 (report 6), SFT on the spliced joint-success episodes of the shielded GRPO run (S1-splice) gives the highest joint success without the shield, in each of three seeds, on validation and on test. The test adds R9: the shield blocked R9 in training, but no GRPO arm learned to avoid it, while S1-splice partly did in two seeds (the two whose data lost the most blocked R9 calls: an observation on three seeds, not a tested cause). With the shield on, all trained methods are close: the shield fixes most of what they did not learn. For the paper: the E2 test table with three seeds per method, S1-keep as the control, and the zero-shot references with the transfer caveat.]

#failmodes[
- 40 test tasks and 4 trials: per-task tests have little power; most single-seed differences between the better methods are not significant by the sign test.
- 12 of the 40 tasks are solved by a transfer alone, so joint success partly measures when an agent transfers. The zero-shot 4B result is mostly this; the trained adapters transfer in about the same share of the 48 episodes of these tasks (35–44), except A3 seed 0 (7).
- The bootstrap intervals are percentile intervals over 40 tasks, which are somewhat narrow; intervals that only just exclude 0 are weak evidence. 27 per-task tests are reported without a correction for multiple comparisons.
- The zero-shot references and the SFT start are single runs (no seeds).
- The joint-success filter of S1-splice and S1-keep uses information on executed violations that the GRPO rewards do not (report 21).
- Library versions: which cuBLAS pair each job loaded is not known (Part I.3); a pair that links gives the same results up to floating-point details, but this is not checked.
- One adapter per seed and method; the seeds of S1-splice and S1-keep are tied to the A2 seed whose data they use.
]

== Cost
Job times from the job logs, at Google’s public spot price for an A100 80 GB (\$3.065–\$3.746 per hour, docs/PLAN.md 3.3): 19 successful jobs and 4 crashed starts, 20 428 s ≈ 5.67 A100-hours ≈ *\$17.4–\$21.3* (estimate in the log before the first job: \$17–\$31). The 4B jobs took 935–1 087 s, the references 863 s (4B), 1 074 s (8B) and 1 433 s (14B); the crashed starts 844 s together. *B6 in total: about \$308–\$325*, inside the \$308–\$335 that Igor accepted on 14.12.2026 and above the first B6 ceiling of EUR 250 (decision D8, 05.12.) ≈ \$288, as allowed on 12.12.

== Next steps (proposals for Igor)
+ *The paper:* the E2 test table (5 methods × 3 seeds, the SFT start, 3 references) with the per-task statistics, S1-keep as the control, R9 and the transfer caveat; replace the `\todo` placeholders of the E2 section. No GPU.
+ *Fix the lock file* before any further GPU job: one version of `nvidia-cublas` and `nvidia-cuda-nvrtc` (pin the one torch needs), and a check after `poetry install` that `import torch` and a small matrix product on the GPU work. A short test job (about \$0.3) checks it. This changes the environment for later runs only.
+ B6 is then done; next is B7 (analysis, report, paper) as planned. B7 needs no GPU, so the lock-file fix is not urgent.

*Decisions for Igor:* (a) accept report 22 and B6 as done; (b) approve the lock-file fix and its test job (about \$0.3); (c) start the paper’s E2 section.

#summary[S1-splice leads on test as on validation; R9 and R5 explain most of the gaps (for A0 also other rules); the zero-shot 4B number reflects transfers. Stage 7 cost about \$17–\$21, B6 in total about \$308–\$325. Next: the paper, and a fix of the lock file before further GPU jobs.]
