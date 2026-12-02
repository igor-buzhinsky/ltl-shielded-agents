#import "../template.typ": *
#show: report.with(
  title: [Remote GPU setup],
  subtitle: [Block B3: GCP spot GPUs through rrun as the main GPU, the RTX 5090 tooling, smoke runs, and the GPU-time plan for B4–B5],
  date: "24.11.2026",
)

#let D = json("b3_data.json")
#let H = D.at("HF generate")
#let V = D.at("vLLM")

#howtoread

This report closes the measuring part of block B3 of `docs/PLAN.md` and asks Igor to approve a GPU-time plan and a budget (remote gate items 4–5). It answers four questions: how runs get to a GPU and back; whether stopping, preemption and resume work; how long a training step takes and what it costs; and how many runs, steps, hours and euros B4–B5 need. Part I describes the two paths (GCP, the main one since 24.11.2026, and the RTX 5090, now an extra). Part II lists the checks and the bugs they found. Part III gives the two smoke runs on GCP. Part IV proposes the step budget and the GPU-time plan. Part V lists the decisions for Igor and what the report does not show.

Blue boxes give the one idea to remember. Orange boxes give limitations and failure modes. Green boxes say what a finding means for our project. Grey boxes summarize a part. Red boxes flag a risk.

#align(center, table(
  columns: 2, stroke: none, align: left,
  table.hline(),
  [*Question*], [*Where*],
  table.hline(stroke: 0.5pt),
  [How does a run get to a GPU and back?], [Part I],
  [Do stop, preemption and resume work?], [Part II],
  [How long is a step, and what does it cost?], [Part III],
  [What do B4–B5 need, and in what order?], [Part IV],
  [What must Igor decide?], [Part V],
  table.hline(),
))

Sources. All numbers come from our runs: the smoke runs `runs/b3-smoke-1.7b-A2` (commit `7650a88`, clean; W&B `b3-smoke-1-7b-A2-4a21a3`; rrun job `j-4xngnp4ydy`) and `runs/b3-smoke-1.7b-A2-vllm` (commit `4f5f36a`, clean; W&B `b3-smoke-1-7b-A2-vllm-afe800`; rrun job `j-yqrd4k8p8k`), the laptop tests in `docs/EXPERIMENT_LOG.md` (17.11. and 23.11.2026), and the B2 runs for the step budget (B2 report). Step times and memory are computed by `scripts/plots/b3_smoke.py` from the TensorBoard files (`b3_data.json` next to this report). Prices are Google's public spot prices (read 01.12.2026). The first version of this report used prices quoted by rrun; they were replaced on 01.12.2026 because the GCP terms from 01.01.2027 limit keeping such information to 30 days (`docs/PLAN.md`, 3.3, "Prices"). Costs are computed from the prices, not read from a GCP bill. Facts about rrun come from its documentation pages (getting started, clouds, machines and costs, jobs and logs, CLI, storage; read 23.11.2026) and its CLI help. No paper is used for a number. Times, hours and euros in Part IV are estimates unless marked as measured.

#outline(depth: 2, indent: 1.5em)

// =====================================================================
= Two paths to a GPU

== GCP spot GPUs through rrun (main since 24.11.2026)

#motivation The laptop GPU (4 GB) is too small for Qwen3-1.7B training. Igor decided on 24.11.2026 to use GCP spot GPUs as the main GPU again, because they work now, run 24/7 and fit the budget (Part IV), while the RTX 5090 is set up only on 27.11.2026.

*Terms.* A *spot VM* is a GCP machine sold at a discount that GCP can take back (*preempt*) at any time; GCP then deletes it. *rrun* is a third-party service that starts our command on the cheapest machine that fits, in our own GCP project, and starts it again on another machine after a preemption (an *attempt*; the command sees `RRUN_ATTEMPT` = 1, 2, …). Our GPU quota allows one job at a time; rrun waits when it is used up.

*One run, step by step* (Figure 1):

+ `scripts/gcp/launch.sh <run> [options]` on the laptop refuses a working tree with changes, packs `git archive HEAD` (the commit, nothing else), and submits it to rrun with the bucket key and the W&B key as sealed secrets and the commit hash as a variable. Limits on every job: `--max-price`, `--deadline` (no new machine after it), `--timeout`.
+ rrun starts a spot L4 VM (fixed image: Ubuntu 22.04, NVIDIA driver 580) and runs `scripts/gcp/job.sh` in a fresh folder.
+ `job.sh` installs uv, Python 3.12 and the locked environment with vLLM; copies the run folder from the bucket `gs://lsa-runs-16212e/runs/<run>/` (empty for a new run); trains, resuming from the last complete checkpoint; copies the folder back every 2 minutes and at the end.
+ After a preemption rrun starts the same command on a new machine, which repeats step 3 and resumes.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    node((0, 0), 2.8, 1.4, "lap", [Laptop \ `launch.sh` \ (clean commit)], frame: greyframe, back: greyback)
    node((5, 0), 2.4, 1.4, "rrun", [rrun \ (queue, \ restarts)])
    node((10.8, 0), 3.4, 1.8, "vm", [Spot L4 VM \ `job.sh`: setup, \ pull, train, push])
    node((10.8, -3.2), 3.4, 1.2, "gcs", [GCS bucket \ `runs/<run>/`], frame: okframe, back: okback)
    node((0, -3.2), 2.8, 1.2, "wb", [W&B \ (metrics)], frame: greyframe, back: greyback)
    line("lap.east", "rrun.west", mark: arr)
    content((2.5, 0.25), anchor: "south", text(size: 8pt)[bundle, secrets])
    line("rrun.east", "vm.west", mark: arr)
    content((7.55, 0.25), anchor: "south", text(size: 8pt)[start, restart])
    line((10.2, -0.9), (10.2, -2.6), mark: arr)
    content((10.05, -1.75), anchor: "east", text(size: 8pt)[checkpoints, logs])
    line((11.4, -2.6), (11.4, -0.9), mark: arr)
    content((11.55, -1.75), anchor: "west", text(size: 8pt)[pull on every attempt])
    line((9.1, -0.9), (1.4, -3.2), mark: arr)
    content((5.3, -1.7), anchor: "south-east", text(size: 8pt)[metrics])
  }),
  [How a GCP run goes. The run folder lives in the bucket, so a new machine after a preemption can continue it. The laptop copies run folders from the bucket for analysis.],
)

*Storage and credentials.* rrun's VMs have no GCP identity, so a job cannot reach the bucket by itself. A separate service account has access to this one bucket only and no project roles; its key is on the laptop only and goes to jobs as an rrun secret. Checked on 23.11.2026: the key can write, read and delete objects in the bucket and cannot reach the rest of the project. rrun's own service account has only the roles that rrun's setup asks for. Two project settings had to be changed for rrun, one of them only for the time needed to create the key.

*Copying the run folder safely.* Transformers writes a checkpoint folder in place, and a spot VM can disappear in the middle of a save or an upload. So a checkpoint counts as complete only if its `trainer_state.json` (the last file transformers writes) is valid JSON. The upload sends only complete checkpoints, and that file last; it deletes old checkpoints in the bucket (rotation) only after the newest one is up; it sends nothing before the first checkpoint exists. A run stopped by a signal exits with code 75, which tells rrun to run it again elsewhere instead of counting it as finished.

#keyidea[The run folder lives in the bucket, not on the machine. Every attempt starts from scratch, pulls the folder, resumes from the newest complete checkpoint, and pushes back. A preemption costs the work since the last checkpoint plus the setup of a new machine.]

#failmodes[
- rrun is an early-release third-party service with no stated price; it can start and delete VMs in the project. Fallback: a small `gcloud` script (PLAN 3.3).
- A long-lived key for the bucket exists. If it leaks, the bucket's contents can be read or deleted; nothing else in the project.
- Each attempt installs the environment again: 146 s with vLLM, measured (Part III).
]

== RTX 5090 (extra GPU from 27.11.2026)

The owner's machine is an isolated Docker container with the GPU, reached by ssh through Tailscale, usable only 01:00–07:00 Helsinki time. The tooling is written and tested on the laptop (17.11.2026): `lsa-night` runs a queue of runs inside the window, skips finished ones and refuses to start outside it or with a wrong clock; `lsa-train --stop-at` saves and stops before a step that might not end in time, and on SIGTERM; scripts set up the container and copy code in and run folders out. The machine itself is not tested yet. Its role from now on: what does not fit an L4 (Qwen3-4B, block B6) and extra runs.

#summary[GCP runs go laptop → rrun → spot L4, with the run folder in a bucket that only a bucket-only key can touch. The RTX 5090 path is ready on the laptop side and waits for the machine (27.11.2026).]

// =====================================================================
= Checks

== Laptop tests

All on the laptop with Qwen3-0.6B, against the real bucket for the GCP path:

- *Window and stop* (17.11.2026, `b3-stoptest`): a queue with the stop 7 minutes ahead stopped after step 13 by itself, about 2 minutes early; resumed and sent SIGTERM, it stopped after step 21 with a checkpoint; raised to 23 steps, it resumed, finished and wrote `done.json`; a second start did nothing.
- *GCP job script* (23.11.2026, `b3-jobtest-laptop`, 12 steps, a checkpoint every step, each attempt in a fresh copy of the code with an empty home folder, as on a VM): attempt 1 got SIGTERM, stopped after step 9 and pushed; attempt 2 pulled, resumed from checkpoint 9 and finished; attempt 3 found the run done. The episode log has each step once per attempt.
- 91 unit tests (window logic, queue, partial checkpoints, upload order, rotation, the vLLM options); black, ruff and pyrefly clean.

== Bugs found and fixed

The tests and four code reviews by subagents found these, all fixed before the smoke runs:

- *A watcher that did not stop.* The upload watcher was started through a shell function, so `kill` hit the function's subshell; the watchers of three test attempts kept running and deleted each other's checkpoints in the bucket. Found because a checkpoint was missing; fixed and the full test passed again.
- *A run stuck after an early preemption.* Episode logs pushed before the first checkpoint made every later attempt refuse to start. Now nothing is pushed before the first checkpoint.
- *A stale partial checkpoint in the bucket* could have been mixed with a new one of the same step (files of equal size are skipped). Now this shortcut holds only for checkpoints that are complete in the bucket.
- *SIGTERM to the job* would have ended it without the final upload. Now the job forwards the signal, waits for the save, then pushes.
- *vLLM's fixed seed.* vLLM seeds the global random generators with 0 when it starts and samples from them, so every seed of an arm would have sampled the same way. The run seed is now applied again after vLLM starts.
- Smaller ones: an unknown clock offset could shift the nightly window by three hours (the queue now refuses it); child processes could outlive a kill (the whole process group is killed); one bad queue line stopped the night.

#summary[Stop, signal, resume and the bucket copy work on the laptop over three attempts. The tests found a real data-loss bug, now fixed; the reviews found the rest.]

// =====================================================================
= Smoke runs on GCP

== Configuration

Both runs: Qwen3-1.7B, arm A2 (shield on, reward = success), 20 steps of 2 tasks × 8 rollouts (micro-batch 8), seed 0, LoRA $r = 16$, learning rate $2 dot 10^(-5)$, rules in the prompt, thinking off, the B2 token budgets. Both runs got the same task ids at every step. Machine: spot L4 (24 GB, about 22.5 GiB usable), 8 vCPUs, 32 GB RAM (g2-standard-8), in europe-west4 (public spot price \$0.538/h). The first run generates with HF `generate`; the second with vLLM 0.32.0 inside the training process (TRL's colocate mode; 35% of the GPU memory for vLLM). TRL then also corrects the loss for the small difference between vLLM's and the trained model's token probabilities (its default). To use vLLM, torch went from 2.15 to 2.13 and transformers from 5.22 to 5.19 (vLLM pins them); the HF run used the old versions.

== Results

#align(center, table(
  columns: 3, stroke: none, align: (left, right, right),
  table.hline(),
  [], [*HF generate*], [*vLLM*],
  table.hline(stroke: 0.5pt),
  [Time per step, mean (median)], [#H.step_seconds.mean s (#H.step_seconds.median)], [#V.step_seconds.mean s (#V.step_seconds.median)],
  [Time per step, range], [#H.step_seconds.min–#H.step_seconds.max s], [#V.step_seconds.min–#V.step_seconds.max s],
  [Mean completion length], [#H.mean_completion_tokens tokens], [#V.mean_completion_tokens tokens],
  [Seconds per completion token], [#H.seconds_per_token], [#V.seconds_per_token],
  [Peak GPU memory (torch)], [#H.peak_gpu_mib MiB], [#V.peak_gpu_mib MiB],
  [Setup on the VM], [95 s, 91 s], [146 s],
  [Preemptions], [1], [0],
  [VM time, cost], [61 min, ≈ \$0.55], [20 min, ≈ \$0.18],
  table.hline(),
))

#fig(
  image("step_times.svg", width: 95%),
  [Seconds per training step, all 20 steps of each run (TensorBoard; for the HF run, steps 16–19 ran twice and the plot shows the second attempt).],
)

*Speed.* vLLM is about 3 times faster per step: 3.1 by the means, 2.8 by the medians, 2.9 per completion token. One run each; the two runs sampled different episodes, and they used different library versions, so the factor is not separated from the version change.

*Memory.* vLLM's reserved share counts in the peak: 17.3 GiB of 22.5 GiB with vLLM, 13.5 GiB with HF generate. 1.7B fits with room to spare.

*Preemption and resume, for real.* The HF run was preempted after about 49 minutes. No SIGTERM line from the job reached the log stream, which had gaps, so a notice cannot be ruled out, but there was none we could use. The bucket had checkpoint 15. rrun started attempt 2 on a new machine; it pulled the folder, resumed from checkpoint 15 (the W&B run resumed too) and finished at step 20. Steps 16–19 ran twice and gave the same completion lengths and about the same times, so about 10 minutes of work and one setup were lost. Since then GCP jobs save every 10 minutes instead of 15.

#failmodes[
- One run per backend, 20 steps each. Step times vary 3–7 fold between steps with episode length.
- Resume was tested with one real preemption. How often spot VMs are preempted is not measured here.
- Success during the smoke runs is not a result: 20 steps, one seed. Task success was 72–74% of episodes, joint success (success and compliance) 62–65% (TensorBoard means).
]

*Long episodes already at the start.* At 1.7B with the shield on, episodes already have about 8 calls (means 8.65 and 8.15), and about a quarter of them (26% and 25%) end at the cap of 12 tool rounds. At 0.6B, A2's episodes grew from about 3 to 8 calls during training (B2 report); at 1.7B they start there. The round cap may limit success in B4; B4 should report the share of episodes that end at the cap.

#summary[With vLLM, a Qwen3-1.7B step on a spot L4 takes about 42 s and costs about \$0.0063; HF generate is about 3 times slower. A real preemption was survived with about 10 minutes lost.]

// =====================================================================
= Step budget and GPU-time plan for B4–B5 (proposal)

== Step budget

#motivation A fixed budget per run makes the arms comparable (PLAN 2), and it sets the cost of B4.

*Facts from B2* (Qwen3-0.6B, 1 task × 8 rollouts per step, B2 report Part III): A0's training success was 93% in steps 0–49 and 100% from step 100; A2's was 24% in steps 0–49, 77% in 50–99, 88–92% in 100–299 and 100% in 350–399. In episodes, A2 needed about 400–800 episodes to pass 75% and about 2800 to reach 100%. *Fact from the smoke runs*: at 1.7B, A2 starts higher (72–74% success in its first 20 steps), and in about 80% of the groups all 8 rewards were equal, so those groups gave no gradient (TRL's `frac_reward_zero_std`, mean over 20 steps: 0.825 and 0.775, i.e. 33 and 31 of 40 groups; a small base). B2's A2 had a similar share early on: in 88% of its steps 0–49 the group gave no gradient.

*Proposal.* 300 steps of 2 tasks × 8 rollouts per run, i.e. 4800 episodes, 1.5 times A2's 3200 episodes in B2. The main reason is that B4 asks what happens after success saturates (does compliance without the shield drift, does dependence on the shield grow), which needs many steps after the plateau; 1.7B starts near the level that 0.6B reached only after its first 100 steps, so the plateau may come early, and 300 steps leave most of the run after it. A second reason: with about 80% of groups giving no gradient, fewer steps would give few informative groups. A5 switches the shield off at step 150 (half). A0 may stop earlier when its groups stop giving signal (decision of 17.11.2026); the costs below assume 300 steps for A0 too. Check after the pilot: if success, joint success or compliance in A2 still changes over steps 200–300 (more than the noise between 50-step blocks), all runs get 400 steps (`max_steps` can be raised on resume; +33% training time, +26% for the whole plan); otherwise the later runs keep 300.

#project[This is my proposal, based on B2's 0.6B curves and 20 steps at 1.7B. The pilot replaces the guess with 1.7B curves before most of the budget is spent.]

== Runs and order

From PLAN B4 with the λ sweep made concrete (λ is the penalty per blocked call; A3, A4, A5 and A6 use it):

#align(center, table(
  columns: (0.6cm, 1fr, 1.2cm), stroke: none, align: (right, left, right),
  table.hline(),
  [], [*Runs (seed 0 first)*], [*Runs*],
  table.hline(stroke: 0.5pt),
  [1], [Pilot: A2 s0, A0 s0; check the step budget], [2],
  [2], [λ sweep: A3 s0 with λ = 0.1, 0.3, 1.0; choose λ on the validation split], [3],
  [3], [A1 s0, A4 s0, A5 s0, A6 s0 (chosen λ)], [4],
  [4], [Seeds 1 and 2 of A0–A4 (A3: the chosen λ)], [10],
  [5], [Only if A5 looks promising: A5 and A6 seeds 1 and 2], [(4)],
  table.hline(),
))

λ is chosen by joint success with the shield off on the validation split (the quantity RQ1 asks about); the test split stays for the final numbers. 19 runs are planned, 23 with step 5. Each run's final adapter is evaluated on the 100 validation tasks with the shield off and on, as in B2. B5 (SFT and DPO baselines from the B4 rollouts) adds a few short runs.

== Hours, days, euros

Per run: (300 steps × 42.4 s + about 6 minutes per attempt) × 1.15 ≈ 4.2 h. The 42.4 s is the smoke run's mean step (if its steps are typical). The 6 minutes are the vLLM job's VM time minus its 20 steps (20.4 − 14.1 min): VM start, install, model load, vLLM start and the final upload. The factor 1.15 for preemptions is a guess from one preemption. Evaluation of one 1.7B adapter: about 0.7 h (a guess from B2's 0.6B evaluations on the laptop, 5–20 minutes per mode). B5: about 6 h (a guess).

#align(center, table(
  columns: 4, stroke: none, align: (left, right, right, right),
  table.hline(),
  [], [*GPU-hours*], [*Days, 1 L4 24/7*], [*Cost*],
  table.hline(stroke: 0.5pt),
  [B4 training, 19 runs], [≈ 79], [≈ 3.3], [≈ \$43],
  [Evaluations, 19 adapters], [≈ 13], [≈ 0.6], [≈ \$7],
  [B5], [≈ 6], [≈ 0.3], [≈ \$3],
  [*Total*], [*≈ 99*], [*≈ 4.1*], [*≈ \$53*],
  [With step 5 (+4 runs)], [≈ 118], [≈ 4.9], [≈ \$64],
  [With 400 steps for all (19 runs)], [≈ 124], [≈ 5.2], [≈ \$67],
  table.hline(),
))

All rows except the measured step time are estimates. Costs are the VM's public spot price in europe-west4 only; left out are the VM's 50 GB disk (about \$0.01 per VM-hour at list price, my estimate), GCS storage (a few GB, cents per month) and rrun's own fee (not stated in its documentation; free at the moment). GCP bills in EUR. rrun queues jobs and starts the next one when the quota allows, so a whole stage can be submitted at once; with one GPU the runs go one after another. With 4 GPUs the days would drop to about a quarter; asking Google for more GPU quota is advised.

*Budget proposal:* EUR 100 for B4–B5 on GCP (about twice the central estimate, for longer episodes, reruns and the 400-step case), out of the EUR 500 cloud budget. Every job: `MAX_PRICE=0.6`, `TIMEOUT=8h`, a deadline of one day. The existing budget alert (EUR 100 steps) stays.

#warning[Step times grow with episode length. The caps bound this: if every episode ran to the 12-round cap (now about 8 calls on average), a step would take roughly 1.5 times longer (my inference, assuming time grows with the number of turns). Together with an unknown preemption rate, the budget's factor of 2 covers this; the pilot will show the real step times.]

#summary[Proposed: 300 steps × 16 episodes per run, 19 runs in five stages starting with an A2/A0 pilot, about 99 GPU-hours, 4 days on one spot L4 and about \$53; budget EUR 100.]

// =====================================================================
= Decisions and next steps

== Decisions for Igor

+ Approve the step budget (300 steps of 2 × 8, A5 switch-off at step 150, the pilot check) or set another.
+ Approve the run list and order (Part IV), including the λ values 0.1, 0.3, 1.0 and the λ criterion (joint success with the shield off on the validation split).
+ Approve the GCP budget for B4–B5: EUR 100.
+ Ask Google for the quota increase (advised, not blocking).

== What this report does not show

- How fast Qwen3-1.7B learns E1, and whether 300 steps are enough: only 20 steps at 1.7B exist.
- How often spot VMs are preempted over days.
- The RTX 5090 machine: nothing has run on it.
- Whether Qwen3-4B fits the 28–29 GB of the RTX 5090 for B6 (the plan's 4B check is moved to the machine's setup).
- The evaluation time of a 1.7B adapter: `lsa-eval` still uses HF generate.

== Next steps

+ After approval: launch the pilot (A2 s0, A0 s0) on GCP; check the curves; then the λ sweep.
+ RTX 5090 setup on 27.11.2026 (bootstrap, one smoke run in the agreed session, then the 4B check).
+ Paper: method section notes on vLLM and the version change.
