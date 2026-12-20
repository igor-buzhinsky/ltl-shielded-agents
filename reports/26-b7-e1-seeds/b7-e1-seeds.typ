#import "../template.typ": *
#show: report.with(
  title: [Added E1 runs: three more seeds and the S1-nofix control],
  subtitle: [Seeds 3–5 of A2, A3, S1-splice and S1-keep, and a control S1-nofix on all six seeds, run and analysed as fixed in writing before the launch. Both primary measures repeated; the control came out between S1-keep and S1-splice, not decided; the conditional E2 follow-up is not recommended],
  date: "20.12.2026",
)

#show figure: set block(breakable: true)

#howtoread
This report answers four questions. Do the two contrasts that decision 6 of 17.12.2026 asked about (P1: S1-keep depends on the shield more than S1-splice\; P2: A3 is more compliant than A2 without the shield) hold on three new seeds of E1? Where does the new control S1-nofix fall? What does that mean for claims 1 and 2 of the decision log? Is the conditional follow-up on E2 worth running?

Order, bottom-up. Part I: the frame as committed before the first job. Part II: what ran, with times, costs, failed attempts, and what the new A2 runs did in training (this explains two results later). Part III: P1 and P2. Part IV: the secondary measures. Part V: the control. Part VI: what this means for the claims and what it does not show. Part VII: the E2 recommendation. Part VIII: decisions for Igor.

Marks. *Fact*: a number from the data files named below, recomputed from the episode files by a review subagent. *Inference*: my reading. *Estimate*: from measured run times and the public prices of `docs/PLAN.md` 3.3, not a measurement. Blue boxes: the one idea to remember. Orange: limits. Grey: summaries.

Data files (folder `reports/26-b7-e1-seeds/`): `b7_data.json` (rates per method and seed, validation and test, data sizes, McNemar tests\; `scripts/plots/b5_results.py runs reports/26-b7-e1-seeds --b7`), `b7_frame.json` (the frame's measures and verdicts\; `scripts/plots/b7_frame.py`), `b4_data_test.json` and `b4_data_val.json` (A2 and A3 with training totals\; `scripts/plots/b4_results.py … --arms A2,A3 --seeds 6`). Seeds 0–2 come from the same run folders as reports 5 and 6\; the scripts without the new options still rebuild those reports' data files byte for byte.

Names. E1: the synthetic order desk, Qwen3-1.7B. A2: GRPO with the shield, blocks free. A3: GRPO with the shield, cost 1 per block (λ = 1). S1-splice and S1-keep: SFT on the joint-success episodes of A2 seed $k$ that ended with a final answer, blocked calls cut out, or kept in the context without loss. S2: DPO on block pairs from the same episodes (report 6). Joint success: task success, no executed step violation, and the end rule (a message after a refund or cancellation) kept. Gap: joint success with the shield on (`block_warn`) minus off. Test: 200 tasks\; validation: 100.

#outline(depth: 2, indent: 1.5em)

= The frame, as committed before the launch

== Where it is
The frame is the log entry "2026-12-17 B7 added E1 runs: checks and the frame fixed before launch" (`docs/EXPERIMENT_LOG.md`, commit `2dde718`, pushed by Igor before the first job), with one addendum (commit `6a5a2f1`, also pushed before the launch) that removed a supposed sampler difference: vLLM's FlashInfer sampler is never used in TRL's training engine, with or without the setting that the GCP setup adds since 06.12., so B4 and the new runs sample alike (vLLM 0.32.0 and TRL 1.17.1 source). Nothing in the frame was changed after the results.

== The checks before the launch
- *Code.* The training path of seeds 0–2 is reproduced with `--no-skip-zero-advantage` (the zero-advantage skip added for E2 is off, as in B4)\; everything else that changed since B4 is logging or E2 code. Locked versions of torch, transformers, TRL, PEFT and vLLM are unchanged.
- *Configs.* A dry run of the new commands differs from the saved configs of seed 1 only in seed, run name and new fields at their B4 values (fact, log).
- *SFT data.* Today's code rebuilt the S1-splice and S1-keep data of seeds 0–2 with the same hashes as the B5 runs (six of six).
- *Episode files* of A2 seeds 0–2 were in the bucket.

== The control S1-nofix
S1-nofix has S1-splice's text and context and differs only in the loss mask: the turns that took the place of a blocked turn get no loss. A turn in which only some calls were blocked stays without them and is its own replacement (the whole remaining turn is masked)\; a turn in which every call was blocked disappears, and the next turn that stays takes its place. The whole partial turn is masked because S1-keep's mask is per turn too\; so at the place of the wrong call S1-nofix and S1-keep both have no loss and differ only in the context. The masked turns are exactly the `chosen` turns of S2's DPO pairs (tested). On A2 seed 0 they are 1 626 of 17 034 trained turns (9.5%) and 8.7% of the trained tokens. Code: `lsa-offline --splice --nofix`, `offline_data.fix_turns`, reviewed by a subagent (no bug).

#keyidea[If the target at the place of the wrong call is what separates S1-splice from S1-keep, S1-nofix should depend on the shield like S1-keep. If the clean context is what matters, it should behave like S1-splice.]

== Measures, statistic and rules
- *P1* = gap of S1-keep minus gap of S1-splice, per seed. *P2* = joint success without the shield, A3 minus A2, per seed. Both on test.
- *Statistic:* six-seed mean and paired 95% t-interval ($t_(0.975,5) = 2.571$)\; seeds 3–5 alone ($t_(0.975,2) = 4.303$) as a replication\; the count of seeds with the sign of the seed 0–2 mean. No sign test as the main frame. Per-task exact McNemar tests per seed, as in reports 5 and 6.
- *"Repeated"*: the mean of seeds 3–5 has the sign of the mean of seeds 0–2 *and* the six-seed interval excludes zero. Otherwise "did not repeat".
- *Control:* $D_k$ = gap(S1-nofix) − (gap(S1-keep) + gap(S1-splice))/2. Six-seed interval above zero: near S1-keep\; below zero: near S1-splice\; containing zero: between, not decided.
- *Secondary:* S1-splice minus A3 without the shield (joint success and the step-rule measure: task success with no executed step violation)\; gap of A2 minus gap of A3\; everything on validation.
- *Rules:* no further seeds after the results\; every run reported\; a rerun only after an infrastructure failure, with the same seed and settings. The test split had been used before (seeds 0–2, B5 follow-ups), so it is not a fresh held-out test.

== Predictions written before the launch
#figure(
  table(
    columns: (1.3fr, 1.6fr, 1.2fr),
    align: left,
    [*Measure*], [*Prediction*], [*Outcome*],
    [P1, seeds 3–5], [positive in each, each in [0.05, 0.35], mean about 0.20\; repeated (80%)], [positive in each, each in range\; mean 0.128 (*failed*)\; repeated (held)],
    [P2, seeds 3–5], [positive in each, each in [0.10, 0.30], mean about 0.20\; repeated (90%)], [positive in each\; seeds 4 and 5 out of range (0.695, 0.460) and mean 0.422 (*failed*)\; repeated (held)],
    [Control], [near S1-keep, mean gap of S1-nofix about 0.25, mean $D$ about +0.07 (60%)], [between, not decided\; mean gap 0.168, mean $D$ −0.003 (*failed*)],
  ),
  caption: [The predictions of the frame and what happened (facts from `b7_frame.json`).],
)

#summary[The frame fixed the runs, the measures, the statistic, the verdict rules and the predictions before any job ran. The checks showed that the old settings could be reproduced. Of the predictions, the directions and both "repeated" held\; all three predicted means and the control's position failed.]

= What ran

== Runs, commits and failed attempts
- 18 training runs and 36 evaluations, all succeeded (rrun status, 20.12.): A2 and A3 seeds 3–5 (`b4-1.7b-A2-s<k>`, `b4-1.7b-A3-l1.0-s<k>`), S1-splice and S1-keep seeds 3–5 (`b5-1.7b-S1splice-s<k>`, `b5-1.7b-S1keep-s<k>`), S1-nofix seeds 0–5 (`b5-1.7b-S1nofix-s<k>`), and the validation and test evaluation of each (`b4-eval-…`, `b4-test-…`, `b5-eval-…`, `b5-test-…`). Run folders in `gs://lsa-runs-16212e/runs/`. The ids of the first jobs and of all relaunches are in the log\; every job id is in rrun's records.
- Commits: `6a5a2f1` (7 jobs), `3d05cb4` (20), `9951bfc` (27, recorded in the run folders as `8aadfb2`, its hash before a rewording of the log text on 20.12.\; `docs/commit-map.txt`)\; all clean\; no difference under `src/` between them and the frame commit `2dde718`. `9951bfc` changed no code except `scripts/gcp/setup.sh` (below).
- Configs: each new run differs from its seed-1 counterpart only in seed, source run, the `nofix` flag and new fields at their defaults\; each evaluation used its run's final checkpoint (300 for GRPO, the last SFT step). Checked by script and by the review subagent.
- Four job attempts stopped with exit 1 during `poetry install` on a fresh machine, before anything was trained or evaluated: A2 seed 4, A3 seed 4, the validation of S1-nofix seed 2 and S1-nofix seed 3. Each was relaunched with the same name, seed and settings (the first three after Igor's word, the fourth under his standing rule of 18.12.). The cause is not known, because the install output was discarded\; `setup.sh` now keeps it, prints it on failure and tries the install once more (the lock file and the environment check are unchanged).

== Time and cost
VM time of all jobs, every attempt counted (rrun's job events): 61.1 L4-hours (estimate before the launch 57, range 44–73). GRPO A2 765 min and A3 577 min (three runs each, every attempt including the failed ones), SFT 473 min (13 jobs), validation 625 min (19 jobs), test 1 224 min (18 jobs). At the public g2-standard-8 spot prices (\$0.538 and \$0.632 per hour) that is about \$33–\$39, about EUR 29–34. No single job came near an ask-first limit (longest: A2 seed 5, 5.3 hours).

== What the new A2 runs did in training
This matters for two results below.

- *A2 seeds 3 and 5 stopped ending episodes with a final answer.* Seed 5 did so early: episodes with a final answer per 10 training steps were 95, 42, 12, 7, 6, … and 0–10 from step 30 on (fact, `episodes_train.jsonl`). Seed 3 did so late: 91–159 per 10 steps up to step 249, then 83, 22, 0, 0, 0. On test (shield off) the final adapters of both almost never give a final answer: seed 3 ends all 200 episodes at the 12-round limit\; seed 5 ends 199 of 200 without a final answer (152 at the round limit, 47 at the token limit). Seeds 0–2 end with a final answer in 77–95% of test episodes.
- *This alone does not lower joint success*, because E1 scores the end state: seed 3 runs to the round limit in every episode and still has the highest joint success without the shield of the six A2 seeds (0.61).
- *A2 seed 4 took the other path:* 3.7 calls per test episode (seeds 0–2: 5.0–8.6) and an executed step violation in 76% of the episodes without the shield, mostly the order (precedence) rules\; the end rule is broken in 38%.
- *Consequence for S1 seed 5.* S1's data filter (fixed in B5) keeps joint-success episodes that end with the agent's final answer. A2 seed 5 had only 158 such episodes, mostly early (108 in the first 20 steps\; 34 tasks, 90 distinct). So S1-splice, S1-keep and S1-nofix seed 5 trained for 10 optimizer steps on 158 examples, against 2 489–3 677 examples in the other seeds. They are a different regime: S1-splice seed 5 has joint success 0.64 without the shield (other seeds 0.785–0.91), and 41 of its 200 test episodes end at the round limit (S1-keep and S1-nofix seed 5: 69–84). The frame reports every run, so seed 5 is counted\; Parts III and V also give the values without seed 5, as description only, not as a new rule.

#failmodes[GRPO with free blocks (A2) produced three different end habits in six seeds: the B4 behaviour (seeds 0–2), no final answer (3, 5), and few calls with many violations (4). Seed-to-seed variation of A2 is larger than seeds 0–2 suggested.]

#summary[Everything planned ran, with four install failures rerun as allowed. The batch cost about 61 L4-hours. A2 seed 5 stopped giving final answers almost at once, so the three S1 runs of seed 5 trained on 158 examples only.]

= Primary measures: P1 and P2

== Per seed
#figure(
  table(
    columns: (1.5fr,) + (0.6fr,) * 6 + (1.8fr, 1.8fr),
    align: (left,) + (right,) * 6 + (left, left),
    [*Measure (test)*], [*s0*], [*s1*], [*s2*], [*s3*], [*s4*], [*s5*], [*Six seeds: mean [95%]*], [*Seeds 3–5: mean [95%]*],
    [P1], [0.250], [0.255], [0.110], [0.110], [0.160], [0.115], [0.167 [0.094, 0.239]], [0.128 [0.060, 0.197]],
    [P2], [0.250], [0.205], [0.185], [0.110], [0.695], [0.460], [0.318 [0.087, 0.548]], [0.422 [−0.310, 1.153]],
    [gap S1-keep], [0.345], [0.310], [0.210], [0.140], [0.245], [0.280], [0.255], [],
    [gap S1-splice], [0.095], [0.055], [0.100], [0.030], [0.085], [0.165], [0.088], [],
    [joint off A2], [0.440], [0.575], [0.530], [0.610], [0.105], [0.135], [0.399], [],
    [joint off A3], [0.690], [0.780], [0.715], [0.720], [0.800], [0.595], [0.717], [],
  ),
  caption: [Primary measures and their parts, per seed, E1 test (facts, `b7_frame.json`). Seeds 0–2 are the values of reports 5 and 6.],
)

#fig(image("b7_frame.svg", width: 85%), [P1, P2 and the control's $D$ per seed on test. Grey: seeds 0–2\; orange: seeds 3–5\; blue line and band: six-seed mean and 95% t-interval.])

== P1: repeated
P1 is positive in all six seeds\; the mean of seeds 3–5 (0.128) has the sign of seeds 0–2 (0.205), and the six-seed interval [0.094, 0.239] excludes zero. *By the frame's rule, P1 repeated.* The new seeds alone also have an interval above zero. Per task, S1-splice is ahead of S1-keep without the shield in every seed (McNemar 60:2, 61:0, 34:8, 31:7, 50:1, 55:16\; $p <= 0.0001$ in each). On validation P1 is positive in all six seeds too (0.30, 0.24, 0.12, 0.12, 0.24, 0.19). Without seed 5 (description only): 0.177 [0.088, 0.266].

The new seeds' effect is smaller than the old seeds' (0.128 against 0.205)\; my predicted mean of 0.20 failed. The repeat is of the direction and of an effect clearly above zero, not of its old size.

== P2: repeated, with a caveat
P2 is positive in all six seeds\; the mean of seeds 3–5 (0.422) has the sign of seeds 0–2 (0.213), and the six-seed interval [0.087, 0.548] excludes zero. *By the frame's rule, P2 repeated.* Per task, A3 is ahead of A2 in every seed ($p <= 0.0007$ in each).

#failmodes[The new seeds alone range from 0.110 to 0.695 and their own interval contains zero. The large values of seeds 4 and 5 come from A2 breaking down without the shield (0.105 and 0.135, against 0.44–0.61 in seeds 0–3), not from A3 doing better (0.800 and 0.595 are the highest and the lowest of A3's six seeds). So the six seeds support "A3 is more compliant than A2 without the shield"\; they do not support a stable size of the difference.]

#summary[Both primary measures repeated under the rule fixed in advance. P1 is positive in every seed and its interval is well above zero, but its new mean is smaller. P2 is positive in every seed\; its size is driven by how badly A2 fares, which varies a lot between seeds.]

= Secondary measures

#figure(
  table(
    columns: (2.2fr,) + (0.6fr,) * 6 + (1.7fr, 0.6fr),
    align: (left,) + (right,) * 6 + (left, right),
    [*Measure (test, shield off unless named)*], [*s0*], [*s1*], [*s2*], [*s3*], [*s4*], [*s5*], [*Six seeds [95%]*], [*> 0*],
    [S1-splice − A3, joint success], [0.165], [0.130], [0.070], [0.160], [0.035], [0.045], [0.101 [0.040, 0.162]], [6/6],
    [S1-splice − A3, step-rule measure], [0.150], [0.125], [−0.030], [0.140], [0.030], [−0.205], [0.035 [−0.109, 0.179]], [4/6],
    [gap A2 − gap A3], [0.190], [0.245], [0.250], [0.135], [0.210], [0.480], [0.252 [0.126, 0.377]], [6/6],
  ),
  caption: [Secondary measures (facts, `b7_frame.json`).],
)

- *S1-splice above A3 in joint success* holds in every seed, but per task it is significant only in seeds 0, 1 and 3 (seeds 2, 4, 5: $p$ = 0.087, 0.32, 0.35).
- *On the step rules alone* S1-splice is not ahead of A3: four of six seeds, interval across zero. As in report 6, part of S1-splice's lead in joint success is the end rule, which S1's data filter checks and A3's reward does not. Seed 5's −0.205 comes from the 158-example S1-splice run.
- *A2's gap minus A3's gap* is positive in every seed. The share of A2's gap that A3 does not have is 0.49, 0.62, 0.74, 0.51, 0.65, 0.86 on test (0.57, 0.89, 0.89, 0.45, 0.76, 0.97 on validation).
- *Validation* (100 tasks): P1 positive in 6/6 (0.202 [0.126, 0.277])\; P2 in 6/6 (0.385 [0.175, 0.595])\; gap A2 − gap A3 in 6/6 (0.327 [0.152, 0.501]). S1-splice − A3 in joint success is positive in 5/6 (seed 1 −0.03), 0.083 [−0.003, 0.170]\; on the step-rule measure in 3/6, 0.007 [−0.134, 0.148]. The control reads the same as on test: between, not decided ($D$ −0.028 [−0.108, 0.053]).

#summary[The cost per block halves the shield dependence or more in five of six seeds on test, and by about two-thirds on average. S1-splice's lead over A3 in joint success holds in every seed on test (5 of 6 on validation), and not on the step rules alone.]

= The control: S1-nofix

== Where it falls
#figure(
  table(
    columns: (1.5fr,) + (0.6fr,) * 6 + (1.7fr,),
    align: (left,) + (right,) * 6 + (left,),
    [*Measure (test)*], [*s0*], [*s1*], [*s2*], [*s3*], [*s4*], [*s5*], [*Six seeds [95%]*],
    [gap S1-keep], [0.345], [0.310], [0.210], [0.140], [0.245], [0.280], [0.255 [0.178, 0.332]],
    [gap S1-nofix], [0.160], [0.255], [0.100], [0.120], [0.085], [0.290], [0.168 [0.079, 0.258]],
    [gap S1-splice], [0.095], [0.055], [0.100], [0.030], [0.085], [0.165], [0.088 [0.040, 0.137]],
    [$D$], [−0.060], [0.073], [−0.055], [0.035], [−0.080], [0.068], [−0.003 [−0.076, 0.069]],
    [joint off S1-nofix], [0.775], [0.650], [0.800], [0.795], [0.795], [0.405], [0.703],
  ),
  caption: [The control against S1-keep and S1-splice (facts, `b7_frame.json`).],
)

The six-seed interval of $D$ contains zero: *between, not decided* by the rule fixed in advance. The same reading holds for seeds 0–2 and 3–5 apart (description). $D$ changes sign from seed to seed (three negative, three positive). Without seed 5, where S1-nofix differs from S1-splice by only 71 masked turns of a 158-example run, $D$ is −0.018 [−0.101, 0.066] (description). My prediction (near S1-keep, mean gap about 0.25) failed.

Per task without the shield, S1-nofix is below S1-splice in five seeds ($p < 0.04$ in each of them\; seed 2 15:12) and above S1-keep in five seeds (significant in four, $p < 0.04$\; seed 3 15:8 not significant), below it in seed 5 (10:18, $p = 0.18$).

== Reading
The point estimate lies near the midpoint, and neither half is shown on its own. As description outside the frame, the paired six-seed intervals of the two steps on test are: gap of S1-nofix minus gap of S1-splice 0.080 [−0.001, 0.161] (the loss at the place of the wrong call), and gap of S1-keep minus gap of S1-nofix 0.087 [0.005, 0.168] (the context). The first contains zero, the second only just excludes it. The rule fixed in advance allows no stronger statement than "between, not decided", and I make none.

#summary[S1-nofix sits between S1-keep and S1-splice, near the midpoint, in a way that varies by seed: by the rule fixed in advance, between, not decided. The experiment does not separate the target at the place of the wrong call from the clean context.]

= What this means for the claims

== Claim 1 of the decision log (17.12.)
"SFT on the joint-success episodes of a shielded RL run left an agent that needed the shield less when the blocked calls were cut out than when they were kept in the context, in every seed on both environments." On E1 this now holds in six of six seeds on test and on validation, with a six-seed interval above zero. Caveats: the new seeds show a smaller effect (0.128 against 0.205)\; in seed 5 it rests on SFT from 158 examples of 34 tasks, which must be said where "every seed" is used. This batch adds no E2 evidence.

== Claim 2 of the decision log
"The shield with free blocks left a dependent agent in every seed, and a cost of 1 per block removed most of the dependence." The first half holds in six of six seeds, reading "dependent" as a gap clearly above zero (each A2 gap on test is 0.265–0.555). "Most" holds on average (about two-thirds on test) but not in every seed: in seed 0 A3 removed 49% of A2's gap on test, and in seed 3 45% on validation. A sentence such as "a cost of 1 per block removed about two-thirds of the dependence on average (between about half and nearly all, by seed)" fits the data.

== What the results do not show
- *Why* S1-splice depends less on the shield: the control did not separate target and context (Part V).
- Anything about E2: no E2 run was made.
- A stable size of P2: it depends on how A2 fares, and A2 varied strongly between seeds (Part II.3).
- A fresh held-out test: the test split had been used before\; no setting of this batch was chosen on it.
- Whether S1's filter (final answer required) is a good one when the source policy stops giving final answers: seed 5 shows that it can leave very little data\; this was fixed in B5 and was not changed.

#summary[Claim 1 is stronger on E1 than before (six seeds, interval above zero), with a smaller new effect and the seed-5 caveat. Claim 2's first half holds\; its "most" should be "about two-thirds on average". The mechanism behind claim 1 stays open.]

= The E2 follow-up: recommendation

== The follow-up and the reviewer's view
Decision log, 17.12.: seeds 3–5 of A2 on E2 with S1-splice and S1-keep from them, no A3\; conditional. Report 25's reviewer: worth its time if P1 does not repeat on E1\; if it repeats, the three existing E2 seeds are enough.

== Facts that bear on it
- P1 repeated on E1 (Part III).
- On E2, the three existing seeds already give P1 > 0 in each seed on test: 0.138, 0.081, 0.144 (160 episodes per mode), mean 0.121, three-seed 95% interval [0.035, 0.206], which excludes zero (fact, computed from `reports/22-b6-test/test.json`). The E2 claim is a three-seed claim with that caveat.
- The E1 batch showed that a new A2 seed can leave S1 with very little data (seed 5). E2's A2 runs already varied strongly (the payment ritual in one of three seeds, report 20), so the same can happen there.

== Cost (estimate)
Measured E2 times on an A100 80 GB (log): A2 training 5.18–6.23 A100-hours (mean 5.69), S1-splice about 3.0, S1-keep about 2.81, one evaluation (validation or test) about 0.28. Follow-up: 3 × 5.69 + 3 × 3.0 + 3 × 2.81 + 18 × 0.28 ≈ 39.5 A100-hours (about 37–42), at the public spot prices (\$3.065 and \$3.746 per hour) about \$113–\$157. No single job over an ask-first limit (an A2 run about 6.2 hours, about \$23).

== Recommendation
*Do not run it.* Reasons: P1 repeated on E1, which was the reviewer's condition for not needing it\; on E2 the existing three seeds already have P1 above zero in each seed with an interval that excludes zero\; the follow-up would cost about \$113–\$157, about three to five times this whole E1 batch, for a contrast whose direction is not in doubt\; and new A2 seeds on E2 may, as on E1, drift so that S1's data shrink, which would make the extra seeds harder to read rather than easier. The time is better spent on the paper rewrite.

If Igor wants it anyway, these must be fixed in writing before the first job: P1 on E2 test (160 episodes per mode) as the only primary measure, with the six-seed paired t-interval, the seeds 3–5 replication and the "repeated" rule as on E1\; the use of the existing seeds 0–2 unchanged\; what happens if an A2 seed leaves few S1 episodes (report as is, no change of filter)\; the job caps (12 hours per A2 run, as in B6: about \$45 ≈ EUR 39 in the worst case, above the EUR 30 ask-first limit, so these caps need Igor's explicit approval)\; predictions.

#summary[Not recommended: the condition for it (P1 not repeating on E1) did not occur, E2's three seeds already give an interval above zero, and it would cost about \$113–\$157.]

= Decisions for Igor
+ Accept the results as reported (P1 and P2 repeated\; control between, not decided\; all predicted means and the control's position failed).
+ The E2 follow-up: not to run it (my recommendation), or run it with the frame of Part VII.4.
+ The wording of claim 2: "about two-thirds on average" instead of "most" (Part VI.2).
+ The seed-5 caveat in claim 1 (Part VI.1): name it in the paper where "every seed" is used, or report P1 with its six-seed interval instead of "every seed".
+ Postponed decisions 2–5, 7 and 8 of report 24, which waited for these results.

*Decision (added 20.12.2026).* Igor accepted decisions 1–4: the results as reported, no E2 follow-up, "about two-thirds on average" in claim 2, and the seed-5 caveat in claim 1. Recorded in the decision log of `docs/PLAN.md`.
