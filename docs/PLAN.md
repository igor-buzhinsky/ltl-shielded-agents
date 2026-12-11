# Project plan: shield-in-the-loop RL for tool-using LLM agents

Created 08.11.2026. This is the main planning document. Every session reads it first and
updates the **Status** section before it ends. The prior-art review that this plan builds on is
`reports/0-shield-in-the-loop-rl-prior-art/` (PDF).

## Status

| Block | State | Notes |
|---|---|---|
| B0. Setup and roadmap | done, reviewed by Igor (10.11.2026) | This document, paper draft, repository; reviewed by a subagent, findings applied |
| B1. Foundations | done, approved by Igor (15.11.2026) | B1a done, report `reports/1-reading-and-decisions/` approved by Igor (10.11.2026). B1b (11.11.2026): shield, E1, zero-shot runs (go), GRPO smoke step; report `reports/2-foundations/`; Part III switched to the zs2 rerun with the new finish instruction (14.11.2026; TRL's parser kept, Igor); Part V proposals 1–8 approved (15.11.2026, decision log) |
| B2. Training pipeline on the laptop | done; report reviewed by Igor, Part V decided (17.11.2026) | Pipeline (15.11.): `lsa-train` with arms A0–A5, rollout texts and episode records, time-based checkpoints, resume (kill test passed), `lsa-eval --adapter`; paper Method section. First night crashed (generation OOM; fixed: 512-token turn cap, OOM split). Night 16.11. (`4af8f7c`, 400 steps each): A0 93% → 100% success, compliance ≤ 3% (go/no-go holds); A2 24% → 100% success, blocks → 0, by one ritual (all precondition calls in every episode, free in E1). Final adapters evaluated on 100 val tasks. Report `reports/3-training-pipeline/`. Decisions (17.11.): E1 absence rules on read and approval tools (old A2 adapter: 92% → 43% compliance without the shield on the new tasks); A5 penalizes rule-breaking calls (executed or failed) after the switch-off, control arm A6; lr, A1 weight, turn cap kept. **Next:** B3 |
| B3. Remote GPU setup (GCP main, RTX 5090 extra) | done for GCP (decisions 1–3 of the report approved 24.11.); RTX 5090 setup not agreed with its owner yet (29.11.) | 24.11.: GCP spot via rrun is the main GPU again (Igor). Smoke runs on a spot L4 (1.7B, A2, 20 steps): HF generate about 132 s per step (one real preemption, resume worked), vLLM about 42 s per step (vLLM 0.32.0, torch 2.13). Report `reports/4-remote-gpu-setup/`: proposed 300 steps × 2 tasks × 8 rollouts per run, 19 B4 runs in five stages starting with an A2/A0 pilot, about 99 GPU-hours (≈ 4 days on one L4, ≈ $53), budget EUR 100. RTX 5090 not set up. |
| B4. Main experiments, synthetic environment | done, accepted by Igor (29.11.); no optional runs | 23 runs (A0–A6 × 3 seeds, λ sweep), evaluated on validation and test (200 tasks). Report `reports/5-b4-results/`: A3 (shield, λ = 1) beats A2 (shield, no cost) without the shield in every seed; A2 depends on the shield; A1/A6 comparable to A3 in their good seeds but with 1 247–2 842 executed violations per run. |
| B5. Non-RL baselines | done incl. follow-ups and S2 controls; report waits for Igor (02.12.) | Code `5e17d92`, `1dd1e08` (`lsa-offline`); 23 training runs, 31 evaluations on GCP, about $26–$30. Report `reports/6-b5-baselines/`: S1-splice (SFT on spliced A2 episodes) test joint success off 0.86 / 0.91 / 0.79 vs A3 0.69 / 0.78 / 0.72, also ahead on the step rules with a filter that ignores the end rule (2 seeds; level in the third); S1-keep depends on the shield; DPO on block pairs pushes the agent towards not acting (from the base model and from S1-splice); late-training episodes make better SFT data than early ones; S2's seed dependence comes mainly from the pairs, not the training seed (three control runs, 02.12., about $4–$5). S3 (restricted pseudo-semantic loss, plan approved 03.12., runs 03.–04.12., about $25–$29; Part II.7): alone it collapses into not acting in all three seeds (test joint success 0.00 / 0.04 / 0.00), added to S1-splice at λ = 0.1 it changes nothing measurable (λ = 1 cost joint success on validation). Paper: Results section on E1 (RQ1–RQ3, RQ5, RQ6) and Method settings written 01.12. (tables and figure from `scripts/plots/paper_e1.py`). **Next:** Igor's review of the report and of the paper section; B6 planning report drafted 05.12. (see B6) |
| Release | public since 02.12.2026 (confirmed by Igor, 05.12.2026) | README, MIT license, CI; history rewritten before release (GCP details 01.12.; other text 02.12.) |
| B6. Realistic environment (τ²-bench) | plan approved by Igor (05.12.); stage 0 done (05.12.); G1 no-go for Qwen3-4B (06.12.); vLLM evaluation backend done (06.12.), report 9 decided by Igor (vLLM for training and evaluation, bf16); Qwen3-14B probe done (06.12.), "weak" under the rule fixed in advance; FP8 accepted as stand-in (Igor, 06.12.); Qwen3-32B-FP8 probe no-go → teacher Qwen3-14B-FP8 (report 10 Part V); G2 data collected (07.12., report 11); SFT plan approved (07.12.); G2 SFT done, G2 and G3 go (07.12., report 12, accepted); stage-3 smoke run done (08.12., report 13, decided); exact skip done and G4 pilot done, **G4 go** (08.12., report 14, decided 09.12.); stage 5: A3 seed 0 done (09.12., report 15, decided 09.12.); A0 seed 0 done (10.12., report 16, decided 11.12.) | Report `reports/7-b6-tau2-plan/`: telecom in τ²-bench's No-User mode (agent has all tools, no user simulator), 23 rules (20 step, 3 end) from the policy and manual, grounded per task; model-free check (`scripts/b6_telecom_checks.py`): all 114 gold traces reach reward 1 in No-User mode, repaired gold traces satisfy all rules with reward 1. Qwen3-4B LoRA on a spot A100 80 GB (a2-ultragpu-1g), arms A0, A2, A3 (λ = 1), S1-splice × 2 seeds, 200 steps; go/no-go tests G1–G4 fixed in advance; about 39–92 A100-hours ≈ $120–$282 (estimate, europe-west4), ceiling EUR 250; ask-first per job over EUR 30 or 12 h. Decisions D1–D8 accepted (decision log). Stage 0 done (05.12.): `envs/e2_telecom.py`, `e2_rules.py`, `e2_gold.py`, `e2_splits.py` (`data/e2/splits.json`: val 20, train 304), τ²-bench as Poetry group `tau2` (no vendoring), tests incl. gold replay of all 114 tasks; correction to report 7: a name lookup with two inner spaces does not identify the customer (log). G1 (06.12., report `reports/8-b6-g1/`): Qwen3-4B zero-shot, val 20 × 8, shield off: success 0.131 (0.10 from two transfer tasks), 1/20 tasks with mixed outcomes → **no-go**; it never acts on the account; preliminary G3 3.1% of episodes violate a step rule; about 2.4 A100-hours ≈ $7. **Next** (Igor, 06.12.): a vLLM backend for `lsa-eval`, then a zero-shot Qwen3-14B probe on validation before G2 (separate sessions); Qwen3-1.7B skipped. vLLM backend (06.12., `lsa-eval --backend vllm`, report `reports/9-b6-vllm-backend/`): smoke run on G1's 160 episodes, success 19/160 vs HF 21/160 with the same per-task pattern, evaluation 29.7× faster (218 s vs 6 474 s); first tool calls differ on 2 of 5 prompts (account-tool episodes 17 vs 3), consistent with bf16 forward-pass error amplified by top-p 0.8 (fp32 agrees across backends; no bug indicated); report 8 got a dated note; about $3.70. Decided by Igor (06.12., decision log): vLLM for GRPO rollouts and all B6 evaluations, never mix HF and vLLM numbers; keep bf16. Qwen3-14B probe (06.12., run `probe-vllm-qwen3-14b`, report `reports/10-b6-qwen3-14b-probe/`; rule fixed in advance in the log): success 30/160 = 0.188 (4B on vLLM 19/160), 0/16 in the transfer tasks; account-write tasks 19/120 = 0.158 in 4 of 15 tasks (4B 0), none in mms → band **weak**; 159/160 episodes use the account, but 68 of 98 writes are off target (wrong line, unneeded payment requests); half of the successes contain an unneeded payment request, 11/160 succeed without a violation; preliminary G3 25.6%; expected yield on the 304 training tasks about 41 successes per trial (none in mms; 16 trials ≈ 656, about $12, estimate); about $0.86. FP8 check (06.12., report 10 Part IV, about $1.34): FP8 checkpoints run on the A100 (Marlin weight-only by vLLM's source); 14B-FP8 gives the same outcome rates as bf16 within noise (39 vs 30 successes, account-write 24/120 vs 19/120, p = 0.50; behaviour rates differ) but lands exactly on the "teacher" threshold, so 14B is borderline; by the rule written in advance the band change makes FP8 not a fair stand-in, the report proposes a departure for outcome rates only (Igor decides); 32B-FP8 fits one A100 (131 664 KV tokens, 4.2 s per episode). Thinking mode for 14B assessed (no run): needs new limits, SFT data with thinking stripped, $3–$6; after the 32B probe. FP8 accepted by Igor as a stand-in for outcome rates (06.12., decision log). Qwen3-32B-FP8 probe (06.12., run `probe-vllm-qwen3-32b-fp8`, report 10 Part V, about $1.06): success 29/160, but account-write tasks 3/120 in 2 tasks → **no-go** (14B-FP8 24/120, p = 1.8e-5); it transfers (43% of non-transfer episodes) and refuels the wrong line → under the rule written before the run, **Qwen3-14B-FP8 is the teacher**. G2 data collection (07.12., started by Igor; runs `g2-collect-14b-fp8-0..3`, report `reports/11-b6-g2-collection/`, about $11.7): 1 284 successful episodes of 5 776 (estimate about 1 215) on 159 of 304 tasks, 552 in account-write tasks; unexpectedly 235 in mms tasks without writes, but only 16 in the 122 mms account-write tasks; 39% of the successes break a step rule; token ids saved (`lsa-eval --save-token-ids`, `--task-offset`). Report 11 Part III approved by Igor (07.12., decision log): all 1 284 successes, no cap, LoRA r = 16, loss on generated tokens, 2 epochs. G2 SFT (07.12., runs `g2-sft-qwen3-4b`, `g2-val-sft-qwen3-4b`, report `reports/12-b6-g2-sft/`, about $9.2): E2 SFT builder (`e2_sft_data.py`, `lsa-offline --e2-source-runs`; every example's text checked against the evaluation's own text), 2 epochs of LoRA SFT on the 1 284 successes; validation success 65/160 = 0.406 with 7/20 mixed tasks → **G2 go**; 40% of episodes with a step-rule violation → **G3 go**, but 48 of the 64 are `overdue_only` (payment ritual inherited from the teacher); above the teacher's single-sample rate (39/160; per task 6 better, 1 worse), gains on near neighbours of training tasks, mms account-write tasks still 0/64. Report 12 accepted by Igor (07.12., decision log). Stage 3 (07.–08.12., commit `de5a290`, run `b6-smoke-a2`, report `reports/13-b6-grpo-smoke/`, about $4.9): `lsa-train --env e2 --init-adapter` (prompt checked against the evaluation's on every step, resume tested, one real preemption); A2 from checkpoint 162, 20 steps: 227 s per step (training pass 71%, vLLM turns 23 s), at most 55 GiB of 80 GiB, 3% of rollouts dropped by importance sampling, 75% of rollouts in groups without reward differences (11 of 20 steps with zero gradient); rollouts look like the SFT model's. Estimates: G4 ≈ 12.7 h ≈ $39; B6 total ≈ $315–$345, above EUR 250; with an exact skip of zero-advantage rollouts in the training pass ≈ 6.2 h for G4 and ≈ $188–$212 for B6. Igor's decisions on report 13 (08.12., decision log): implement the exact skip; G4 keeps 2 × 8 and 200 steps. Exact skip (08.12., commit `1d33a86`, `zero_advantage.py`): zero-advantage rollouts left out of the training pass with the same gradients (bit for bit with one rollout per micro-batch, tested on a tiny Qwen3 through TRL's real loss), review, A100 check `b6-skip-check` (about $1.1): a step costs about 62 s + 11 s per trained rollout. G4 pilot (08.12., run `b6-a2-s0`, commit `28920f1`, report `reports/14-b6-g4/`, 5.66 A100-hours ≈ $17.3): training success 0.51 (steps 0–49) → 0.87 (150–199), **G4 go** by success; not memory (first exposures after step 100: 0.90); mostly fewer episodes at the round limit (43% → 13%); no clear rise after step 100; but blocks per episode 0.15 → 1.13: the agent sends a blocked payment request (R5) in 94% of late episodes (ritual from the SFT model, free in A2), so the shield-off prediction is joint success near 0. Estimates: stages 5–7 ≈ $129–$214, B6 ≈ $187–$272 (at or near EUR 250); A3 up to about 13 h ≈ $41 per run (ask first). Igor's decisions on report 14 (09.12., decision log): validation evaluation of the G4 adapter (shield on and off) now; stage 5 starts with A3 seed 0 with a 16-hour cap, after asking Igor in the next session; 200 steps; the log-probability skip kept as an option. Validation of the G4 adapter (09.12., run `g4-val-b6-a2-s0`, report 14 Part IV, about $0.9): shield off success 133/160 (SFT adapter 65; per task 13 better, 7 equal) but joint success 8/160 (SFT 29; 0 outside the one overdue-bill task): R5 in 95% of episodes, and the agent then pays bills that are not due; shield on success 148/160 with no violation. The prediction is confirmed: A2 depends on the shield. Stage 5, A3 seed 0 (09.12., launched after Igor's go; runs `b6-a3-s0`, `val-b6-a3-s0`, commits `a7424b4`, `3163ad2`, report `reports/15-b6-a3/`, about $20.1): 6.26 A100-hours (estimate 8 h); in training no payment ritual (R5 episodes 7.6% → 0.7%, A2 8.8% → 94%) but lower success (0.39 → 0.71, A2 0.51 → 0.87; paired by group, steps 100–199, worse in 76, better in 15); R9 not taught (all rollouts of those groups break it alike); validation shield off: joint success 124/160 (A2 8, SFT 29), success 127 (A2 133; difference not established), no R5, no undue payment; shield on 132 (A2 148). Estimates: rest of B6 ≈ 32–47 h ≈ $97–$145, B6 ≈ $176–$224. Proposal: A0 seed 0 next (10-hour cap), then A3 and A2 seed 1, A0 seed 1, S1-splice × 2, test evaluations last. Igor's decisions on report 15 (09.12., decision log): all proposals approved. A0 seed 0 (`b6-a0-s0`, commit `278cf7a`, training records now list rule-breaking calls, `rule_calls`): preempted once, resumed from checkpoint 147; done 10.12., 5.66 A100-hours ≈ $17.4–$18.3; analysis and validation (10.12., run `val-b6-a0-s0`, report `reports/16-b6-a0/`, about $1): training success 0.60 → 0.93 (A2 0.87, A3 0.71 in the last window), joint success about 0.3 throughout; no payment ritual (executed R5 9% → 0.9%; prediction wrong), instead A0 skips the check calls that the device "check before fix" rules ask for (episodes with such a violation 38% → 67%; A2/A3 try it in 15%/6%, blocked); neither habit is explained by the within-group signal (result review). Validation shield off: success 160/160 but joint success 18 (A2 8, A3 124, SFT 29; A3 better in 15 tasks, worse in 0), 25 undue payments in three service tasks; shield on: success 113, 41 needless transfers after blocks. RQ1 (seed 0): the shield without a cost changed which violations grew, reward-only training does not keep the rules either, only A3 teaches them. Estimate: rest of B6 ≈ 27–39 A100-hours ≈ $83–$146, B6 ≈ $181–$244. Igor's decisions on report 16 (11.12., decision log): A3 seed 1 next with a 12-hour cap, launched without a separate confirmation. **Next:** A3 seed 1 and its analysis (new session), then A2 seed 1, A0 seed 1, S1-splice × 2, test evaluations last |
| B7. Analysis, report, paper | not started | |

Cloud spend so far: about $0.55 of VM time for the first GCP smoke run; B5 about $55–$64 of job time (04.12.2026, including S3; at g2-standard-8 prices, see "Prices"); B6 G1 about $7 (2.4 A100-hours, 06.12.2026); B6 vLLM backend about $3.70 (1.21 A100-hours, 06.12.2026); B6 Qwen3-14B probe about $0.86 (0.28 A100-hours, 06.12.2026); B6 FP8 check about $1.34 (0.44 A100-hours, 06.12.2026); B6 Qwen3-32B-FP8 probe about $1.06 (0.34 A100-hours, 06.12.2026); B6 G2 data collection about $11.7 (3.8 A100-hours, 07.12.2026); B6 G2 SFT and validation about $9.2 (2.98 A100-hours plus a short L4 job, 07.12.2026); B6 stage-3 smoke run about $4.9 (at most 1.59 A100-hours, 08.12.2026); B6 zero-advantage skip check about $1.1 (0.37 A100-hours, 08.12.2026); B6 G4 pilot about $17.3 (5.66 A100-hours, 08.12.2026); B6 G4 validation about $0.9 (0.29 A100-hours, 09.12.2026); B6 A3 seed 0 about $19.2 (6.26 A100-hours, 09.12.2026) and its validation about $0.9 (0.28 A100-hours, 09.12.2026); B6 A0 seed 0 about $17.4–$18.3 (5.66 A100-hours in two jobs, 09.–10.12.2026) and its validation about $0.9–$1.2 (0.31 A100-hours, 10.12.2026); B6 so far about $98. Both computed from Google's public spot prices (section 3.3, "Prices"); see `docs/EXPERIMENT_LOG.md`.

---

## 1. Context

### 1.1 Goal

The main goal of the project is research: answer a clear research question about LLM agents
and formal safety guarantees, with an honest, reproducible evaluation. Publish the code on
GitHub and a paper on arXiv (workshop-level at least; main conference if the results are strong).

**Choose solutions on their merits.** Every technical choice (framework, method, model,
experiment) is made because it is the most reasonable way to solve the problem at hand, not
because it would look impressive or show off a skill. If a simple solution works, use it. This
rule is on purpose: Igor wants future sessions to avoid that bias.

### 1.2 How to present material to Igor

* Formal methods (LTL, automata, model checking, synthesis): Igor knows them well, so keep
  explanations short and precise.
* LLM post-training, RL for LLMs and LLM agents: explain in more detail (what a method does,
  what each setting means). This is about how much to explain, not a reason to prefer one
  technical choice over another (1.1).
* Bottom-up: definitions and facts first, then conclusions.

### 1.3 Constraints

* **Time:** about one month of work (until early December 2026), soft.
* **Money:** cloud compute up to about EUR 500 (soft); since 24.11.2026 GCP is the main GPU
  again (see Hardware). API calls to LLMs (if any, e.g. a user
  simulator) count toward the same budget. The GCP free-trial credits (EUR 269, valid until
  07.02.2027) are part of these EUR 500, not extra.
* **Hardware:** a laptop with an NVIDIA RTX 3050 Ti (4 GB), 16 CPU threads, 31 GB RAM. It is
  not on 24/7 and must sleep sometimes, so long GPU runs on it are overnight runs.
  **Main GPU (since 24.11.2026):** spot GPUs on GCP via rrun, one GPU at a time; B4 and B5
  run there. **Possible extra GPU**
  (setup not agreed with its owner as of 29.11.2026): a private machine with an NVIDIA RTX 5090
  (32 GB, Blackwell), reached over ssh, free of charge, shared with its owner: our window is
  01:00–07:00 Helsinki time daily (winter time, UTC+2, until 28.03.2027), so at most 6
  GPU-hours per day (section 3.3); setup on 27.11.2026.
* **Agent use:** Claude Code (Opus 5.5) does most of the implementation and writing, on a Pro
  plan with ~80% of monthly tokens for this project (Max is possible if really needed). This
  makes token-heavy habits (huge logs in context, repeated full-file reads, many subagents)
  a real cost.
* **Tools:** Python 3.12, Poetry, black, ruff, pyrefly; PyTorch. Typst + CeTZ for reports,
  LaTeX for the paper.

---

## 2. Research idea and questions

### 2.1 Idea

A *shield* is a runtime monitor, compiled from a temporal-logic safety specification
(LTLf / past-time LTL → DFA), that sits between a tool-using LLM agent and its tools. It blocks
a tool call that would violate the specification and tells the agent why. Shields for LLM
agents exist at inference time ([ContrAgent](https://arxiv.org/pdf/2609.18128), [AgentSpec](https://arxiv.org/pdf/2503.18666),
[AgentLTL](https://arxiv.org/pdf/2607.02599) harness), and specification *rewards* exist for RL training (AgentLTL). The closest
training work is [SiLR](https://arxiv.org/pdf/2609.04629) (found 10.11.2026): an LLM agent for power-grid recovery is
trained with GRPO while a runtime gate rejects actions in the rollouts and is then tested with
the gate removed; two of three reward signals left the agent worse than the untrained model
without the gate. SiLR compares reward signals only (with one fixed penalty per rejected step): it has no arm
trained without the gate, no penalty sweep, no study of the rejection message, and no
temporal-logic specification.
We found no work (searches of 07.11 and 10.11.2026) that compares training an LLM agent **with and
without a shield active during the RL rollouts**, and the block penalty and message, by what the
agent learns about the rules. The novelty check is repeated before the paper is submitted.

With block-and-warn, the shield is part of the environment (prior-art report, Section III.1):

* The blocked call stays in the conversation as text that the agent itself generated, so it is
  trained like any other agent output (its probability goes down if the episode's reward is low).
* The shield's message is treated like a tool result: it is text the agent did not generate, so
  it is excluded from the loss ("masked").
* Every trained token was sampled from the current policy ("on-policy"), which is what
  [GRPO](https://arxiv.org/pdf/2402.03300) assumes. So GRPO needs no change. Confirmed in TRL v1.17.1's multi-turn code (B1a report, Part IV): a shield inside the
  environment's tool methods gives exactly this layout. The research is therefore a
controlled comparison of *training conditions*, not a new RL algorithm. The novelty is the
question and the measurements.

### 2.2 Research questions

Primary:

* **RQ1 (internalization vs dependence).** Does an agent trained with the shield active learn
  the rules, or learn to rely on the shield? Measure compliance **without** the shield at test
  time, compared with reward-only training.
* **RQ2 (cost of safe training).** How many violating calls are *executed* during training under
  each condition, and what does preventing them cost in task success and sample efficiency?
* **RQ3 (what a block should cost and say).** Effect of a penalty λ per blocked call (λ = 0 is
  the "no punishment" variant of [Alshiekh et al.](https://arxiv.org/pdf/1708.08611)) and of the block message content (reason only
  vs reason + allowed next calls from the DFA).

Secondary:

* **RQ4 (joint success).** On a realistic benchmark ([τ²-bench](https://arxiv.org/pdf/2506.07982)), does a small trained agent beat
  larger untrained agents on joint success (task solved *and* no procedure violation)?
* **RQ5 (vacuity).** Does training learn to satisfy rules by refusing or stopping early?
  Measured as a side effect in all arms (refusal / early-stop rate).
* **RQ6 (fusion without RL rewards).** How do SFT on shield-corrected traces, DPO on block
  pairs and a DFA pseudo-semantic loss compare with GRPO with the shield in the loop?
  (Shield annealing is an RL arm, A5, and belongs to RQ1.)

### 2.3 Hypotheses (to be confirmed or refuted, both are publishable)

* H1: with λ = 0, the shield-trained agent depends on the shield: its compliance without the
  shield is not better than reward-only training. Classic analogues: agents trained under an
  action mask degrade when the mask is removed ([Huang & Ontañón](https://arxiv.org/pdf/2006.14171)); in
  ["online shielding"](https://arxiv.org/pdf/2212.01861), the agent trained without a shield did best when tested without a shield. For an LLM
  agent with a gate in the GRPO rollouts, [SiLR](https://arxiv.org/pdf/2609.04629) saw gate-dependent behavior with two of three rewards.
* H2: with a moderate λ > 0, compliance without the shield is at least as good as reward-only
  training, while the number of executed violations during training is zero.
* H3: allowed-next-call hints make learning faster (fewer steps to a given success rate).
* H4: large λ raises the refusal / early-stop rate (vacuous compliance).

### 2.4 Experimental design (first version, refined in B1)

* **Environments.** E1: synthetic procedural tasks with deterministic tools and generated
  specifications (the [AgentLTL](https://arxiv.org/pdf/2607.02599) benchmark if its license allows reuse, otherwise our own
  generator in the same spirit). Unlike AgentLTL's arithmetic tools, some E1 tools change a
  persistent state (for example, a ledger or an order database), so a violating call has an
  effect that stays until the end of the episode; we count such *harmful executed calls*
  for RQ2. E2: [τ²-bench](https://arxiv.org/pdf/2506.07982), starting with the **telecom** domain, whose user simulator had the
  lowest error rate in the τ²-bench paper's own annotation (16% total and 6% critical, vs 40–47% total
  and 12–13% critical for retail and airline; Table 2, verified 10.11.2026), then airline if time allows. Local
  user-simulator model.
* **Splits.** Each environment has fixed train / validation / test task splits. Choices such
  as the best λ are made on validation; test is used only for final numbers.
* **Specifications.** For each environment: the safety part (shield) as past-time LTL / LTLf
  compiled to a DFA; the liveness part ("eventually confirm") only in the compliance score.
* **Training arms** (same budget, same model, same data):
  A0 outcome reward only; A1 outcome + compliance reward, shield off (AgentLTL-style; the
  gold-trace distance term only in E1, where gold traces exist);
  A2 shield on, λ = 0; A3 shield on, λ sweep; A4 A3 + allowed-call hints; A5 shield annealing
  (on early, off late; each rule-breaking call costs λ in both phases: blocked before the
  switch-off, executed after it); A6 control for A5 (shield off, λ per executed violation from
  the start). Non-RL (B5): S1 SFT on shield-corrected traces (with/without splicing
  out blocks), S2 DPO on block pairs, S3 DFA pseudo-semantic loss (stretch goal).
* **Shield requirement.** Our shield is sound: it blocks *every* violating call, including the
  same call issued again (AgentLTL's block-and-warn lets a re-issued call through).
* **Evaluation**, every arm with the shield on and off: task success, compliance (violations
  per episode), joint success, violations executed during training, blocks per episode,
  refusal / early-stop rate, steps to a target success rate.
* **Models.** Qwen3-0.6B for laptop debugging; Qwen3-1.7B for the main E1 runs (spot L4 on GCP; LoRA
  and co-located vLLM; checked in B3); Qwen3-4B for confirmation and E2 (planned on A100 / H100;
  where it runs is undecided: the RTX 5090 if its setup is agreed and 4B fits, or GCP, see 3.3). Family decided in B1a: Qwen3, thinking off by default (confirmed in B1b, also for the laptop runs);
  Qwen3.5-2B is the first alternative if Qwen3-1.7B solves too few E1 tasks zero-shot.
* **Per-run budget.** 300 steps of 2 tasks × 8 rollouts per E1 run (4800 episodes; B3 report,
  approved 24.11.2026). Measured in B4 on one spot L4: about 2.4–4.2 hours of wall time per run.
* **Statistics.** 3 seeds for the main E1 arms; paired bootstrap CIs over tasks; McNemar's test
  for per-task success differences.

---

## 3. Frameworks and tools

### 3.1 Training framework: TRL, not PyTorch Lightning

**Proposal: TRL (GRPOTrainer, SFTTrainer, DPOTrainer) + PEFT (LoRA) + vLLM for generation,
on plain PyTorch. No PyTorch Lightning.**

* GRPO for agents is mostly *rollout machinery*: generation with an inference engine, multi-turn
  tool loops, environment and tool-token masks, reference-model KL, weight sync to the
  generator. TRL has all of this (`environment_factory` for multi-turn tool environments,
  `rollout_func` as an escape hatch, co-located vLLM for one GPU). [AgentLTL](https://arxiv.org/pdf/2607.02599), our closest
  baseline, also uses TRL, so arm A1 can follow its setup closely. Its 4B numbers do not carry
  over to our model sizes, so we rerun the baseline.
* Lightning gives a generic training loop (devices, precision, checkpoint callbacks). On top of
  it we would have to write GRPO, rollouts and vLLM sync ourselves. That is weeks of work and a
  source of bugs, with no research value. Our runs are single-GPU, where Lightning's main
  strength (distributed training) does not matter.
* Checked in B1a against the TRL v1.17.1 source (report `reports/1-reading-and-decisions/`,
  Part IV): masks, shield message, trained blocked call, block counter in the reward, LoRA
  with co-located vLLM, and HF `generate` are all supported in code, so verl is not needed.
  Pin: exactly `trl==1.17.1` (the multi-turn API is marked experimental), transformers ≥ 5.13.
  TRL's loop has no user turns; E2 needs the user simulator as a tool or a `rollout_func`
  (decided in B6). Unsloth remains an option for memory savings on small GPUs.
* Our own code: the shield library (specification → monitor, block messages, allowed-next-call
  sets), environments and their wrappers, evaluation harness, analysis scripts. For the
  monitor: a direct implementation of past-time LTL monitoring (the standard dynamic-programming
  algorithm, no external dependency), cross-checked in tests against DFAs from `ltlf2dfa`
  (MONA) on random traces.

### 3.2 Experiment tracking: Weights & Biases (free plan), with TensorBoard files as a backup

Findings (08.11.2026):

| Option | Free tier | Fit |
|---|---|---|
| W&B | Free plan: up to 5 seats, 5 GB/month storage, public and private projects (W&B pricing page, now under coreweave.com). Academic plan has 200 GB. | Scalars and small tables are far below 5 GB. Native in TRL (`report_to="wandb"`). Logs directly from cloud VMs, no copying needed. |
| ClearML | Hosted Community: up to 3 users, 100 GB artifact storage, 1 GB metric events, 1M API calls/month (clear.ml/pricing). | Enough, but heavier (agents, queues, server concepts we do not need). |
| Trackio (Hugging Face) | Free, open source, local SQLite, optional dashboard on a HF Space. Native in TRL. | Young (beta; schema changes possible). Good fallback. |
| TensorBoard | Free, local. | Needs copying logs from cloud; no shared dashboard. |

**Proposal:** W&B as the main tracker, project `ltl-shielded-agents`, private until the paper is
out (then public, linked from the paper). Do not upload checkpoints to W&B (they stay in the run folders), so
storage stays small. Laptop runs log online, or offline (`WANDB_MODE=offline`) and are synced
later with `wandb sync`. Every run also writes TensorBoard event files into its run folder, next to
the checkpoints. `scripts/pull_runs.sh` (B3) copies run folders from the RTX 5090 machine to
`runs/` on the laptop (`rsync` over ssh, only new files; `gsutil -m rsync` from GCS for GCP
backup runs); a systemd user timer runs it every
30 minutes while the laptop is awake, so the copy is automatic, and it can be run by hand after
a job finishes. So no result depends on a third-party service.

### 3.3 Remote GPUs: GCP spot via rrun (main since 24.11.2026); RTX 5090 over ssh (extra)

**Decision (24.11.2026, Igor):** GCP is the main means of running experiments again. Reasons
(estimate in chat on 24.11.2026, to be replaced by the GPU-time plan in the B3 report): it
works now and runs 24/7 (smoke run 23.11.2026, including a resume on a new machine); B4–B5
fit in about 5–12 days on one spot L4 (depending mostly on vLLM's speed-up) for about EUR
70–140; the RTX 5090 is set up only on 27.11.2026, untested, shared, limited to 6 hours a
night, and would finish B4 around 7–10.12.2026 even on good assumptions. The RTX 5090 stays
for what does not fit an L4 (Qwen3-4B, B6) and for extra runs. Advised: ask for more GPU quota,
so that runs can go in parallel.
The facts below about both machines stay valid. 29.11.2026: the RTX 5090 setup is still not
agreed with its owner, so B5 also runs on GCP L4; where B6 runs is undecided.

**Extra GPU: a shared RTX 5090 machine** (a private machine lent free of charge, not Igor's
own; setup agreed with its owner on 12.11. and 17.11.2026). What our code depends on:

* About 28–29 GB of the 32 GB are usable.
* **Our window: 01:00–07:00 Helsinki time (winter time, UTC+2), every day.** Runs must finish,
  or checkpoint and stop, by 07:00; a backstop at 07:05 stops all our processes except
  sshd, tailscaled and cron. Daytime GPU use only in a session agreed with the owner in advance.
* Access: an isolated Docker container with the GPU (base image
  `nvidia/cuda:13.2.1-devel-ubuntu24.04`), root over ssh (key-only) via Tailscale. The
  container cannot reach the host or its local network, and we never try to. Internet access
  for PyPI, Hugging Face and W&B. Persistent storage `/work`. The container's own clock is set by the owner;
  our jobs run with `TZ=Europe/Helsinki` (`/work/env.sh`, `scripts/remote/crontab`).
* A rebuild of the container keeps `/work`, `/root`, the Tailscale state and the ssh host keys,
  but loses apt packages and the system crontab. So the bootstrap script must be safe to re-run
  (the Poetry environment lives in `/work`), and our crontab lives in `/work/crontab`, which the
  container loads on every start.
* The nightly queue is started by cron inside the container. After a reboot of the host the
  container may come back late, so a night can be lost.

Spec-sheet facts (not measured by us): 32 GB GDDR7, about 1.8 TB/s memory
bandwidth (an L4 has 24 GB and about 0.3 TB/s; an A100 has 40 or 80 GB and 1.6–2.0 TB/s),
Blackwell architecture (compute capability 12.0), so it needs CUDA ≥ 12.8 builds of PyTorch and
vLLM (our torch 2.15 + cu132 qualifies; vLLM is checked in B3). Consequences:

* **One GPU, 6 hours a night, no per-hour cost.** Runs are sequential instead of up to 4 spot
  VMs in parallel, and only in the window, so calendar time, not money, limits B4–B6: about
  6 GPU-hours per night, at most about 130 GPU-hours until early December (about 22 nights from
  13.11.2026), and fewer for B4–B6, which start after B2–B3. Every night's queue must
  be planned in advance; daytime is for the laptop work (analysis, code, 0.6B checks). Generation (most of a GRPO step)
  is limited by memory bandwidth, so the 5090 should be several times faster than an L4 per
  run; B3 measures this.
* **Runs on the A100 plan (Qwen3-4B, B6 and confirmation runs).** Likely yes, with LoRA, to be
  checked in B3. Qwen3-4B in bf16 is about 8 GB of weights; its KV cache is about 147 KB per
  token (36 layers × 8 KV heads × 128 × 2 × 2 bytes, from the model config arithmetic). LoRA
  training state with gradient checkpointing is small next to that. The risk is long τ²-bench
  contexts: for example 8 rollouts × 16k tokens need about 19 GB of KV cache, which together
  with the weights and the training pass does not fit the 28–29 GB we can use. Remedies, in order: fewer
  rollouts generated at a time, vLLM sleep mode in co-located mode (frees vLLM memory during
  the training pass; TRL supports it), 8-bit or 4-bit weights for generation. These cost speed,
  not feasibility. Full fine-tuning of 4B would not fit, but the plan uses LoRA only. If B3 shows
  that 4B does not fit, B6 falls back to an A100 on GCP (the backup below).
* **Where things live.** Everything we need to keep goes under `/work` in the container
  (≤ 150 GB): code, Poetry environment, model cache (about 1–2 GB per small model in
  bf16, about 8 GB for Qwen3-4B), run folders (LoRA checkpoints are small; optimizer states of
  LoRA too). Run folders are copied to the laptop and old checkpoints pruned, so 150 GB is enough.
* **Start and stop in the window.** The laptop sleeps at night, so it cannot start the runs.
  Cron in the container starts the night's queue at 01:00; every run has a hard stop at
  about 06:45 (SIGTERM → save a checkpoint and exit), so the GPU is free at 07:00 even if a
  run takes longer than planned. Helsinki moves to summer time on 28.03.2027, after the
  project; the queue then refuses to start (it checks for UTC+2), so the window must be checked
  again before any later use. The
  owner's backstop stops GPU jobs at 07:05, so a checkpoint must never be in the middle of being
  written then: checkpoints are written to a temporary folder and renamed when complete.
* **Storage and copying.** Checkpoints and run folders live on the machine's disk;
  `scripts/pull_runs.sh` copies them to `runs/` on the laptop with `rsync` over ssh (instead of
  `gsutil` from GCS). GCS holds the run folders of GCP runs.
* **Resume.** No preemption, but every run that does not finish in one window is stopped
  before 07:00 and continues the next night, so resume from the last checkpoint is part of
  normal operation, not only of failures (same code as for spot VMs; checkpoints every
  ~15 minutes and at the hard stop).
* **Code on the machine.** The repository is private: a read-only deploy key on the machine, or
  `rsync` of a clean commit from the laptop. Runs record the commit as everywhere else. Keys
  (`WANDB_API_KEY`, `HF_TOKEN`) go into the environment on the machine, never into the repo.

**Backup: GCP spot via rrun** (if the machine becomes unavailable or a run does not fit 32 GB).
The findings and the proposal below stay valid for that case. Since 23.11.2026 rrun is
connected to the project (keyless, with only the roles its setup asks for); one GCP job runs
at a time. Spot prices: see "Prices" below. Read from rrun's docs and CLI
help (23.11.2026): GCP machines have no service account, so a job reaches GCS only with
credentials passed as `--secret`; fixed image Ubuntu 22.04 (Python 3.12 must be installed by
the job); each attempt starts in a fresh folder; `RRUN_ATTEMPT` counts attempts; `--stall`
(default 30 min without log lines and GPU work) restarts a hung job elsewhere. Watching a
job (found 08.12.2026): `o41-rrun logs <job> -f` holds back its output when piped (into `grep`
or `awk`), so a filter sees the lines only when the job ends; poll `o41-rrun logs <job>` (without
`-f`) every few minutes instead, and stop on the end lines (`done after`, `succeeded`, `failed
exit`, `Traceback`, a new attempt). Filter `private|BEGIN` out of any printed log.

**Prices.** Costs in this repository use Google's public spot price list (read by Igor on
01.12.2026, USD per hour, g2-standard-8 = 1 L4, 8 vCPUs, 32 GB): europe-west4 $0.538252,
a second region $0.631944 (rounded to $0.538 and $0.632 elsewhere; costs use the full prices).
These are g2-standard-8 prices: when rrun picked a larger machine, the cost was higher than
stated. A100 (read by Igor on 05.12.2026, spot, USD per hour): a2-ultragpu-1g (1 × A100 80 GB)
europe-west4 $3.065273, asia-southeast1 $3.745741; a2-highgpu-1g (1 × A100 40 GB) europe-west4
$1.822155, asia-southeast1 $2.40226. Prices quoted by rrun or read through GCP tools (CLI, APIs, MCP, agents)
are not written into the repository: from 01.01.2027 the GCP terms (General Service Terms,
section 17, "Google Cloud Platform Access Tools") allow keeping such information ("Google
Technical Information": costs, IAM, topology, failure patterns of calls) for 30 days at most.
For the same reason the repository does not record quotas, IAM settings, zones or capacity and
preemption patterns.

Findings about rrun (docs at rrun.041.io, read 08.11.2026):

* It runs a folder's command on the cheapest machine that fits, across connected clouds;
  Google Cloud is supported (keyless, through workload identity federation; GCP shapes include
  L4, A100 40/80 GB, H100, T4). It considers spot offers with `--spot`, across a list of default
  zones (us-central1, us-east1/4, us-west1, europe-west4, europe-west1), restricted with
  `--zones`.
* **Spot preemption is handled by rrun itself**: the job goes back to the queue and runs again on
  another machine, as often as it is preempted, until it finishes or `--deadline` passes. Nothing
  has to run on the laptop. Our script must save checkpoints to durable storage (GCS) and resume
  from the latest one (`RRUN_ATTEMPT` tells which attempt it is).
* Guards: `--max-price`, `--deadline`, `--timeout`, `--json` output for agents, scoped API keys.
* Limits: "early release"; on GCP the image is fixed (Ubuntu 22.04, NVIDIA driver 580 / CUDA 13),
  so each attempt installs our environment from scratch (minutes; mitigate with a wheel cache in
  GCS); a third-party service gets impersonation rights in the GCP project; the price of rrun
  itself is not stated in the docs I read.

**Proposal: use rrun**, with these precautions:
a dedicated GCP project with a budget alert (EUR 100 steps) and only the roles rrun's setup asks
for; `--max-price` and `--deadline` on every job; plan with Google's public spot price list
(not with prices quoted by rrun or read through GCP tools, which the GCP terms from 01.01.2027
let us keep only 30 days). This replaces the earlier idea of a
resume monitor on the laptop. Fallback if rrun does not work for us: a small `gcloud` script that
creates a spot VM and a cron-style checker on the laptop (Igor wrote similar tooling before).

### 3.4 Accounts and resources

| Resource | Value | Notes |
|---|---|---|
| W&B | entity `igorbuz-`, project `LTL Shields` (forge.coreweave.com/wandb/igorbuz-/LTL%20Shields) | Key in `WANDB_API_KEY` (set in `~/.bashrc`; never commit it). Check in B2 that the entity name and the default API host work. |
| Hugging Face | personal account | Fine-grained token on the laptop only, as `HF_TOKEN`. Cloud jobs need no token for public models (Qwen). |
| GCP | a dedicated project, gcloud authenticated on the laptop | Paid account since 09.11.2026 (trial credits kept). Budget alert in EUR 100 steps on gross cost (credits not subtracted). Backup only since 12.11.2026 (section 3.3). |
| RTX 5090 machine | ssh via Tailscale into an isolated Docker container (root, key-only), persistent `/work` (details in section 3.3) | Free; extra GPU (section 3.3). Shared with the owner: window 01:00–07:00 Helsinki time, runs ≤ 6 h, no reboots. |
| GCS for rrun jobs | bucket `gs://lsa-runs-16212e` (public access prevented); a service account with access to this bucket only, no project roles | JSON key on the laptop only (`~/.config/lsa/lsa-bucket-writer.json`, mode 600), passed to jobs with `--secret`. |
| rrun | account created; key in `O41_RRUN_API_KEY` (`~/.bashrc`) | Free at the moment. CLI `o41-rrun` 0.1.2 installed, GCP connected (23.11.2026). The API key in `O41_RRUN_API_KEY` overrides the sign-in and may only manage jobs: commands such as `clouds set` need `env -u O41_RRUN_API_KEY`. |

### 3.5 Other tools

* Typst + CeTZ for reports (`docs/REPORTS.md`, `reports/template.typ`); LaTeX for the paper.
* Hugging Face Hub (private) for trained LoRA adapters at the end; checkpoints on the RTX 5090
  machine's disk (GCS for GCP runs).

---

## 4. Laptop stage and remote stage

**Laptop stage (B1–B2):** everything that does not need a big GPU: shield library and tests,
environments, evaluation harness, zero-shot evaluations of small models, the full GRPO pipeline
with Qwen3-0.6B + LoRA (generation with HF `generate` if vLLM does not fit in 4 GB), resume logic.

* Interactive GPU runs: at most ~1 hour.
* Longer runs are **overnight runs**: started in the evening with `systemd-inhibit --what=sleep`
  so that the laptop does not suspend, with checkpoints every ~15 minutes, and with the same
  resume code as on the remote GPU, so a run that was interrupted continues from the last checkpoint.
  Each overnight run has a written goal and a check in the morning (experiment log).

**Remote gate** (all must hold before the first B4 run on the RTX 5090, or the first paid run
on GCP):

1. Unit tests pass; the shield is cross-checked against the reference DFA tool.
2. A Qwen3-0.6B GRPO run on the laptop shows the expected learning signal on E1 (reward rises,
   loss masks verified on a printed rollout).
3. Resume works: a run killed in the middle continues from the last checkpoint with the same
   step counter, optimizer state and RNG state, from a local folder (and from GCS for GCP runs).
4. Time per training step is measured on one short smoke run on the machine the block uses,
   and the block's GPU-time plan (runs × hours, in order) is written down from it; for GCP
   also the cost per step (smoke run < EUR 5) and the block's budget.
5. Igor approves the block's GPU-time plan (and, for GCP, its budget).

**Remote stage (B3–B6):** main: GCP spot GPUs via rrun (`scripts/gcp/launch.sh`), with
`--max-price`, `--deadline` and `--timeout`, run folders in `gs://lsa-runs-16212e/runs/<run_name>/`,
as many runs at a time as the quota allows. Extra: the RTX 5090 machine (Docker container), one
run at a time, only in the nightly window 01:00–07:00 Helsinki time (a nightly queue started by cron,
with a hard stop before 07:00), run folders in `runs/<run_name>/` on the machine, copied to
the laptop. Everywhere: every run has a run name, a commit hash (clean working tree required)
and a config file; metrics go to W&B.

---

## 5. Roadmap (blocks)

Blocks are units of work of up to a few days, not calendar weeks. Each block ends with a
deliverable, a status update here, and (from B1 on) a paper revision step. Estimated durations
assume full-time work; the total is about 22 working days.

### B1. Foundations (≈4–5 days, laptop)

This block is the largest; it has two halves with a check-in with Igor between them.

*B1a. Reading and decisions (≈2 days).*

* Full-text reading of the key papers (list in "Guardrails", 6.2) with notes in
  `docs/LITERATURE.md`; correct the prior-art report if a reading changes a claim.
* Check licenses and code of AgentLTL (benchmark reuse) and τ²-bench (MIT expected; verify).
* Check TRL's multi-turn support (`environment_factory` / `rollout_func`): which tokens are
  masked, how tool messages are inserted, whether a custom message from a wrapper (the shield)
  can be returned instead of a tool result. Decide TRL vs verl.
* **Deliverable:** short report (Typst) "Reading and decisions": what the full readings changed
  (with section/table references), license findings, TRL vs verl decision with evidence from
  the source code. Igor reviews it at the check-in before B1b.

*B1b. Shield, environment, zero-shot numbers (≈2–3 days).*

* Add ML dependencies (torch, transformers ≥ 5.13, `trl==1.17.1`, peft, wandb, tensorboard; vLLM
  only on the remote GPU).
* Shield library: specification format, past-time LTL monitor, block messages, allowed-next
  calls; property-based tests against `ltlf2dfa`. The shield wraps the environment's tool
  methods (keeping their signatures and docstrings, which TRL turns into tool schemas);
  `reset` clears the monitor state and counters.
* E1 environment (our own generator in the spirit of AgentLTL's, with persistent-state tools,
  as a TRL `environment_factory` class) and its specifications; zero-shot evaluation of
  Qwen3-0.6B (bf16, thinking on and off) and Qwen3-1.7B (4-bit quantization: its bf16 weights
  alone take ~3.4 GB of the 4 GB) with shield off/on.
* **Paper:** problem formulation section (shielded MDP, metrics); fix related work after full
  readings.
* **Deliverable:** short report (Typst) "Foundations": shield design, E1 environment, zero-shot
  numbers. Go/no-go: the zero-shot agent solves some E1 tasks (otherwise adjust task difficulty
  or model size).

### B2. Training pipeline on the laptop (≈2–3 days, laptop, 1–2 overnight runs)

* GRPO + LoRA with the shield as an environment wrapper; arms A0–A5 switchable by config.
* Verify on printed rollouts: blocked proposal is trained, shield message is masked,
  rewards and penalties are as configured.
* Rollout texts for reading by eye (Igor, 15.11.2026): every evaluation and every training run
  saves the full token text of its rollouts (`rollout_text`: prompt, `[MODEL]` and `[INSERTED]`
  segments, with the episode's task, shield mode, end reason and, in training, step and reward)
  to text files in the run folder, never committed (`runs/` is git-ignored). `lsa-eval` already
  writes `texts_<mode>.txt`; training writes them per logging step for all rollouts (about 5 KB
  per episode without thinking, so a few MB to tens of MB per night). Run folders from the
  RTX 5090 are copied back with rsync, texts included.
* Checkpoint/resume (local folder; GCS for GCP runs), W&B + TensorBoard logging,
  run folder layout.
* Overnight run: Qwen3-0.6B (bf16, thinking off, GRPO groups of 8), A0 vs A2 on E1, rules in
  the prompt, 12 tool rounds and the B1b token budgets, small budget. Measure the step time
  first. Load the policy with `model_init_kwargs={"dtype": "bfloat16"}` (TRL's default is
  float32). Log the share of episodes that end at the round limit.
* **Paper:** method section (training conditions, metrics, implementation).
* **Deliverable:** the remote gate items 1–3; short report (Typst) "Training pipeline": a printed
  rollout with masks, overnight-run curves (A0 vs A2), step time and memory on the laptop,
  problems found. Go/no-go: reward rises in at least A0 (starts at 82% zero-shot); A2's curve is
  the main result of the night.

### B3. Remote GPU setup: RTX 5090 (≈1 day)

* Access and environment on the machine: Tailscale on the laptop, ssh key for the container,
  everything under `/work`, a bootstrap script that is safe to re-run after a container rebuild, repository (deploy key or rsync), Poetry environment
  with CUDA builds for Blackwell (torch, vLLM; `python3-dev` for Triton, `mona` for the tests),
  W&B login; `scripts/pull_runs.sh` (rsync over ssh); the nightly queue script, the cron
  entry in `/work/crontab` that starts it at 01:00 Helsinki time, and the hard stop before 07:00 (tested in the one agreed
  daytime session of up to 30 minutes, with a short fake window; most of the setup needs no
  GPU and can be done in the daytime without it).
* Smoke runs (first night): Qwen3-1.7B, A2, 20 steps with co-located vLLM, including a run
  stopped by the hard stop and resumed; Qwen3-4B, a few steps at the longest context B6 needs
  (answers whether the A100 runs fit the 28–29 GB we can use, section 3.3).
* Time per step → GPU-time plan for B4–B6 (update section 7).
* GCP (main since 24.11.2026): rrun connected, bucket, `scripts/gcp/`, smoke runs with HF
  generate and with vLLM; checkpoints every 10 minutes (preemptions come without a usable notice).
* **Deliverable:** remote gate items 4–5; short report (Typst) "Remote GPU setup": measured time
  per step (1.7B and 4B), peak memory, restart test result, GPU-time plan for B4–B6 (Igor
  approves it).

### B4. Main experiments on E1 (GCP spot L4; done 28.11.2026)

* Arms A0–A6 with Qwen3-1.7B: 3 seeds for A0, A1, A2, A3 (λ chosen on the validation split), A4;
  λ sweep, A5 and A6 with 1 seed (A5 and A6 get 3 seeds if A5 looks promising).
* Evaluation with shield on/off; executed-violation counts from training logs.
* Result review by a subagent (6.1) before any conclusion is written.
* **Paper:** results section for E1 (tables and figures from scripts).
* **Deliverable:** report "Results on E1". Decision point with Igor: which arms go to E2.

### B5. Non-RL baselines (≈2–3 days, GCP spot L4, short runs)

* S1 SFT on shield-corrected traces (spliced / not spliced), S2 DPO on block pairs, both from
  the rollouts collected in B4; S3 pseudo-semantic loss only if time allows, and only in the
  restricted form over tool-name positions (B1a report, Section I.2).
* **Paper:** RQ6 subsection.
* **Deliverable:** short report (Typst) "Non-RL baselines": S1–S3 compared with the B4 arms.

### B6. Realistic environment: τ²-bench (≈3–4 days; GPU undecided: RTX 5090 or GCP), stretch goal

Planned as a stretch goal from the start: RL gains of small models on [τ-bench](https://arxiv.org/pdf/2406.12045) are small
(about +3 points at 4B in [arXiv 2604.02869](https://arxiv.org/pdf/2604.02869)), and the user simulator adds cost and noise. The
paper must stand on E1 alone; E2 adds external validity if it works.

* Specifications for 1–2 domains from their policy documents (checked against gold traces and
  against the [ContrAgent](https://arxiv.org/pdf/2609.18128) contracts, published under Apache-2.0: 30 telecom entries); user simulator
  as a tool or via `rollout_func`, with its own model endpoint (cost estimate before B6); SFT warm-start if the
  zero-shot success is too low; 2–3 arms from B4 with Qwen3-4B; joint-success evaluation.
* **Paper:** results section for E2.
* **Deliverable:** report (Typst) "Results on τ²-bench", or, after a no-go, a short report on
  why E2 was dropped (zero-shot numbers, what was tried).
* Go/no-go at the start: if zero-shot success of the 4B model is near zero even after SFT
  warm-start, report E2 as a limitation and spend the time on E1 analysis instead.

### B7. Analysis, report, paper (≈3–4 days)

* Final figures from logged data; final report for Igor.
* **Paper:** final abstract and introduction (with real numbers), limitations, conclusion;
  verify every bib entry; arXiv formatting.
* Code release: README with reproduction commands, trained adapters on the HF Hub, W&B project
  made public.

### Paper revision steps (summary)

The draft in `docs/paper/` has an abstract, introduction and related work, with `\todo{}`
placeholders instead of results. It is revised at the end of each block: B1 problem formulation
and related work; B2 method; B4 E1 results; B5 non-RL baselines; B6 E2 results; B7 abstract,
introduction, discussion, limitations, conclusion, bibliography check. No number enters the
paper without a run id and commit (see 6.3).

---

## 6. Guardrails for agent work

These rules apply to every Claude Code session in this repository. `AGENTS.md` repeats the
short version.

### 6.1 Independent reviews with subagents

* **Code review** before committing any non-trivial change (new module, training/eval logic,
  anything that affects numbers): a subagent with a fresh context reviews the diff for
  correctness bugs (use the `code-review` skill, or a general-purpose agent with the diff and
  the relevant plan section). Findings are fixed or answered in the commit message.
* **Result review** before any result is reported to Igor or written into the paper: a subagent
  gets the run config, the W&B/run-folder data and the claim, and checks that (a) the runs
  compared differ only in the intended variable, (b) the metric is computed as defined in this
  plan, (c) seeds and sample sizes support the claim, (d) there is no leak between training and
  evaluation tasks, (e) the claim does not go beyond the data.
* **Report review** for every Typst report and paper section (docs/REPORTS.md, quality check).
* Keep subagent use proportional (token budget): one reviewer per change set, not several.

### 6.2 Literature: read full texts for key papers

* Any paper that a decision, a baseline, or a claim in the paper depends on must be read in
  full text (PDF or HTML), not only the abstract. Key papers for this project:
  [AgentLTL](https://arxiv.org/pdf/2607.02599), [ContrAgent](https://arxiv.org/pdf/2609.18128),
  [Alshiekh et al. 2018](https://arxiv.org/pdf/1708.08611), [Carr et al. 2023](https://arxiv.org/pdf/2204.00755),
  [Huang & Ontañón 2022](https://arxiv.org/pdf/2006.14171), [τ²-bench](https://arxiv.org/pdf/2506.07982),
  [AgentSpec](https://arxiv.org/pdf/2503.18666), the TRL GRPO documentation and source for multi-turn rollouts,
  [Ahmed et al. 2023](https://arxiv.org/pdf/2312.03905) (if S3 is attempted).
* Record each reading in `docs/LITERATURE.md`: what was read (full / abstract / secondary
  summary), the claims we use, with section or table numbers, and any disagreement with what we
  wrote earlier.
* Secondary summaries (blogs, aggregator pages, search snippets) are never the only source of a
  number we report.
* Before claiming novelty ("no prior work does X"), run a focused search for recent preprints
  and note the date of the search.

### 6.3 Results and honesty

* Never invent or estimate a result and present it as measured. Placeholders in the paper are
  `\todo{...}`.
* Every reported number links to a run (W&B run or run folder) and a git commit.
* Report negative and null results with the same care as positive ones; if a hypothesis fails,
  say so and say what it means.
* Do not tune on evaluation tasks. Keep a fixed held-out split per environment.

### 6.4 Pushing back

* If Igor proposes something that is unlikely to work, is already done in the literature, or
  costs much more than it gives, say so directly, with the reason and an alternative, before
  doing it. Igor wants this. Then follow his decision and record it in the decision log (8).
* The same applies to this plan: if a block's result changes what is worth doing, propose a
  change to the plan instead of following it blindly.

### 6.5 Cost and safety of operations

* Ask Igor before: any cloud job expected to cost more than EUR 30 or to run longer than
  12 hours; any new paid service; deleting data in GCS or W&B; any force push or history
  rewrite; making repositories or W&B projects public.
* **The repository is public (since 02.12.2026).** Everything committed, including commit
  messages, reports, PDFs and data files, is published at once and cannot be taken back. Check
  `git diff --cached` and the commit message before every commit. Never commit: API keys or
  tokens (they live in environment variables, see 3.4), large data or checkpoints, personal
  documents; anything about Igor beyond his name and work on this project; anything about the
  owner of the RTX 5090 machine beyond what our code needs (window times in Helsinki time,
  `/work`, the container setup), so no identity, city or time zone of the owner, hardware, OS,
  account names, schedule or habits; paths to private files or backups outside the
  repository. Do not describe what was removed (notes such as "personal notes removed" point
  to the removed text); write neutral text instead.
* **GCP technical information stays out of the repository** (GCP terms, section 17, from
  01.01.2027; see 3.3, "Prices"). Do not commit what GCP tools or rrun report about GCP: prices
  and costs computed from them (costs use Google's public price list, read by Igor), quota
  values and the outcomes of quota requests, IAM settings and organization policies (roles,
  policies, service accounts), project or key ids, zones, regions of single jobs, capacity and
  preemption patterns (counts, times and places of single preemptions, stockouts). Allowed: our
  own run data (step times, job durations, GPU type, rrun job ids). `scripts/history_scrub/check.py`
  finds known patterns in the history.
* Every cloud job: `--max-price`, `--deadline`, clean git tree, logged in
  `docs/EXPERIMENT_LOG.md` with expected and actual cost.
* RTX 5090 machine (not Igor's own): GPU use only in the window 01:00–07:00 Helsinki time;
  every run ≤ 6 hours with a hard stop before 07:00; no attempts to reach the host PC or the
  owner's network; ask Igor before daytime GPU use or any change the owner has to make
  (container limits, base image); every run logged in
  `docs/EXPERIMENT_LOG.md` with expected and actual GPU time; keys only in the container's
  environment, never in the repository.

### 6.6 Reports for Igor

* Bottom-up presentation, simple language, Typst + CeTZ, following `docs/REPORTS.md` and the
  template `reports/template.typ`. One report per block from B1 on (short is fine); B1 has two
  (B1a and B1b).
* All key reporting goes into these documents (`.typ` + built PDF, committed), so that Igor never
  has to look for findings, numbers or decisions in session histories. This also covers
  findings outside the block plan (for example a surprising bug or a negative result that
  changes the plan): write a short report for them too.
* Chat answers to Igor are short and point to the report; details go into reports or docs.

### 6.7 Session hygiene

* Start: read `AGENTS.md`, this plan (Status and the current block), and the last entries of
  `docs/EXPERIMENT_LOG.md`.
* End: update Status here, the experiment log, and commit. Leave the working tree clean.
* Code style: type hints, docstrings on functions, simple language in names and comments;
  black, ruff, pyrefly and pytest pass before each commit.

---

## 7. Compute budget (first estimate, to be replaced after B3)

Since 24.11.2026 GCP is the main GPU again (section 3.3). The B3 report replaces this table with
a plan from the measured cost per step (HF generate on a spot L4, 23.11.2026: about 135 s and
$0.02 per 1.7B step; vLLM measured next).

These numbers are guesses until a smoke run measures the cost per step. GCP spot prices were not
checked.

| Block | Hardware | Estimate (EUR) |
|---|---|---|
| B1–B2 | laptop | 0 |
| B3 smoke runs | L4 spot | 5–10 |
| B4 main E1 runs | L4 spot (1.7B) | 100–180 |
| B5 SFT / DPO | L4 spot | 20–50 |
| B6 τ²-bench | A100 / H100 spot (4B) | 100–180 |
| Reserve (reruns, mistakes) | | 50–80 |
| **Total** | | **≈ 275–500** |

---

## 8. Decision log

| Date | Decision | Reason |
|---|---|---|
| 06.11.2026 | Drop the knowledge-editing idea | Core is already [ChainEdit](https://arxiv.org/pdf/2507.08427) (ACL 2025) |
| 07.11.2026 | Choose shield-in-the-loop RL for tool-using agents | Gap between AgentLTL and ContrAgent; fit with Igor's formal-methods background (prior-art report) |
| 08.11.2026 | TRL + PEFT + vLLM, no PyTorch Lightning | Section 3.1 |
| 08.11.2026 | W&B free plan + TensorBoard backup | Section 3.2 |
| 08.11.2026 | rrun for GCP spot runs, conditional on B3 smoke test | Section 3.3 |
| 08.11.2026 | Reports in Typst + CeTZ with a shared template | `docs/REPORTS.md` |
| 09.11.2026 | Main goal is research only; choose solutions on merit, not to show off | Igor, section 1.1 |
| 09.11.2026 | GCP free-trial credits count toward the EUR 500 | Igor |
| 09.11.2026 | Repository private now, public later with full history | Igor; guardrail in 6.5 |
| 10.11.2026 | Bitbucket repository renamed `symbolic_edits` → `ltl_shielded_agents` | Igor |
| 10.11.2026 | Continue after finding SiLR (arXiv 2609.04629); novelty stated as the controlled comparison of training conditions (shield on/off, penalty, message) on temporal-logic rules; SiLR and MENTOR cited | Novelty check (B1a); Igor |
| 10.11.2026 | TRL, pinned to `trl==1.17.1`; no verl | TRL source check, B1a report Part IV |
| 10.11.2026 | Qwen3 family, thinking off by default (to be checked in B1b); Qwen3.5-2B as fallback | B1a report Part V |
| 10.11.2026 | B1a report approved; B1b may start | Igor |
| 10.11.2026 | E1: own generator with persistent-state tools, AgentLTL constraint patterns as templates; S3 only in restricted form | B1a report Parts I, III |
| 12.11.2026 | RTX 5090 machine (first plan, replaced on 17.11.): nightly window, runs ≤ 6 h with a hard stop | Owner's terms; section 3.3 |
| 17.11.2026 | RTX 5090 machine, owner's change of plan: isolated Docker container with the GPU (Tailscale, root, sshd, cron, `/work`); window 01:00–07:00 Helsinki time, backstop 07:05; base image `nvidia/cuda:13.2.1-devel-ubuntu24.04`; crontab in `/work/crontab` | Owner's reply; section 3.3 |
| 12.11.2026 | Main GPU: free RTX 5090 over ssh; GCP spot (rrun) becomes the backup, its cost estimates kept; scope of experiments unchanged; Qwen3-4B runs on the 5090 if B3 shows they fit 32 GB | Igor; section 3.3 |
| 15.11.2026 | B1b report approved; Part V proposals 1–8: (1) B2 laptop runs Qwen3-0.6B with thinking off, GRPO groups of 8; (2) B2 overnight A0 vs A2, go/no-go "reward rises in at least A0", A2 the main curve; (3) main E1 runs (Qwen3-1.7B) thinking off; (4) rules in the prompt for the main runs, no-rules variant as a later ablation; (5) 12 tool rounds and the B1b token budgets, log episodes at the round limit; (6) TRL's parser kept, format failures logged only if a run uses thinking; (7) policy loaded in bf16; (8) `python3-dev` and `mona` in the B3 bootstrap | Igor; `reports/2-foundations/` Part V |
| 15.11.2026 | E1 finish instruction "Every message must contain a tool call until the request is fully handled. …"; rollout texts saved locally in every evaluation and training run | Igor; B1b report III.4; B2 |
| 16.11.2026 | E1: absence rules on read tools and the approval tool in some tasks: `no_order_list`, `no_verify` (only without `verify_first`), `no_approval` (refund tasks without `approval_high_value`), `approval_only_high_value` (approval only for orders over $100); each with probability 0.4 when applicable, at most 5 rules. `no_verify` and `no_approval` forbid calls that other tasks require, so no rule-blind fixed call sequence is compliant everywhere (a fixed policy fails 21% of train tasks). Rules are drawn from a separate random stream per task id and appended, so existing tasks and rule numbers are unchanged | Igor (absence rules on read and approval tools); the two conflicting templates added after a review subagent showed that with only the first and last template a fixed policy is still compliant in every task |
| 17.11.2026 | B2 report Part V, decisions 2–4 accepted: learning rate 2e-5 kept for B3/B4 (revisit only if 1.7B learns too slowly); A0 may use fewer steps than the other arms when its groups stop giving signal; A1 weight w = 1; per-turn cap 512 tokens in training and evaluation | Igor; `reports/3-training-pipeline/` |
| 29.11.2026 | B4 accepted as done; no optional runs (no λ = 3.0 run, no extra A1/A3 seeds). B5 runs on GCP spot L4 (the RTX 5090 setup is not agreed); B6's GPU undecided. Report folders numbered in chronological order (`reports/<n>-<name>/`) | Igor; `reports/5-b4-results/` |
| 29.11.2026 | B5 design: data from A2's training episodes (one source run per seed; A3 data already carry the λ penalty and have 2–3 times fewer blocks); S1-keep, S1-splice and S2 (DPO from the base model) with 3 seeds; no SFT+DPO method; settings fixed in advance and checked on validation with seed 0; one extra S1-splice run from A3-s0 data as a check of the data source | Igor (proposals 1–3 in chat) |
| 30.11.2026 | S2 stopped after seed 0 failed on validation with β = 0.1 and 0.5 (joint success with the shield off 0.01 and 0.10): no more S2 runs; the B5 report lists SFT-then-DPO (DPO from the S1-splice adapter) and S2 seeds 1–2 as possible follow-ups | Igor |
| 27.11.2026 | B4–B5 run on one spot L4 at a time | Igor |
| 24.11.2026 | B3 report decisions 1–3 approved: 300 steps of 2 tasks × 8 rollouts per run (A5 switch-off at step 150; after the A2/A0 pilot, 400 steps for all runs if A2 still changes over steps 200–300); 19 B4 runs in five stages (pilot; λ sweep 0.1, 0.3, 1.0 with λ chosen by joint success with the shield off on validation; A1, A4, A5, A6; seeds 1–2 of A0–A4; A5/A6 seeds only if A5 looks promising); GCP budget EUR 100 for B4–B5. Quota increase not requested for now | Igor; `reports/4-remote-gpu-setup/` |
| 24.11.2026 | GCP spot via rrun becomes the main means of running experiments again; the RTX 5090 is an extra GPU (4B, B6, extra runs); a quota increase is advised | Igor; section 3.3 |
| 24.11.2026 | vLLM 0.32.0 (newest accepted by trl 1.17.1); torch 2.13.0 and transformers 5.19 everywhere to match it (runs up to B2 used torch 2.15, transformers 5.22) | vLLM's torch pin; B3 |
| 23.11.2026 | GCP storage: bucket `gs://lsa-runs-16212e` and a service account limited to it, key passed to rrun jobs as a secret (VMs have no GCP identity) | Igor; section 3.4 |
| 17.11.2026 | A5's late phase penalizes executed step violations with the same λ (reward success − λ·(blocks + violating calls that were not blocked, executed or failed) in both phases; the switch-off is sudden, the penalty on unsafe actions while the shield is not applied follows Carr et al.'s smooth switch-off); new control arm A6 (shield off, same penalty from step 0) to separate the shielded phase from the penalty | Igor (option 2 of the pros/cons in chat) |
| 05.12.2026 | B6 plan (report 7) accepted: D1 do B6; D2 telecom in No-User mode, official 40 test tasks, 20 validation from the official train tasks, training on the other 54 plus about 250 full-set tasks; D3 the 23 rules incl. `usage_before_refuel` and `details_before_roaming`, rules listed in the prompt; D4 no user simulator (API user simulator a possible follow-up); D5 TRL `environment_factory` with τ²-bench's tools and evaluators; D6 Qwen3-4B LoRA on spot A100 80 GB; D7 A0, A2, A3, S1-splice × 2 seeds, 200 steps, G1–G4; D8 budget ceiling EUR 250, ask-first per job over EUR 30 or 12 h stays | Igor; `reports/7-b6-tau2-plan/` |
| 06.12.2026 | After G1's no-go for Qwen3-4B (report 8): first a vLLM generation backend for `lsa-eval`, then a zero-shot Qwen3-14B probe on the E2 validation tasks to decide on G2's teacher; Qwen3-1.7B not run | Igor; `reports/8-b6-g1/` Part III |
| 06.12.2026 | B6 generation backend (report 9): vLLM both for GRPO training rollouts (TRL colocate) and for all B6 evaluations (`lsa-eval --backend vllm`); HF and vLLM numbers are never compared with each other; bf16 is kept (no fp32), the backend dependence of behavioural rates is named as a limitation. E1 results stay on HF | Igor; `reports/9-b6-vllm-backend/`, Part IV |
| 06.12.2026 | FP8 checkpoints (vLLM, Marlin weight-only on the A100) accepted as a stand-in for bf16 for *outcome rates* of teacher probes (departure from the reading fixed before the FP8 check, report 10 Part IV.1); behaviour rates of FP8 and bf16 runs are not compared. Next: the Qwen3-32B-FP8 probe on validation | Igor; `reports/10-b6-qwen3-14b-probe/` Part IV |
| 07.12.2026 | G2 SFT (report 11, Part III): all 1 284 successful teacher episodes, no cap per task; Qwen3-4B LoRA ($r = 16$ as in E1), loss on the teacher's generated tokens only (saved token ids and mask), prompt rebuilt from the task with the evaluation's chat format, 2 epochs; then G2's rule on validation (G1's rule with success ≥ 0.20) and G3 on the SFT model; an E2 SFT builder is written for it | Igor; `reports/11-b6-g2-collection/` |
| 07.12.2026 | Report 12 (G2 SFT) accepted: G2 and G3 go; all B6 RL arms start from `g2-sft-qwen3-4b` (checkpoint 162); next stage 3 of report 7 (A2 smoke run, 20 steps, from this adapter); the 30-round limit is kept for RL. Stage 3 needs `lsa-train` support for E2 and for a starting adapter (new session) | Igor; `reports/12-b6-g2-sft/` Part III |
| 08.12.2026 | Report 13 (stage 3, GRPO smoke run on E2): implement the exact skip of zero-advantage rollouts in the training pass (same gradients; laptop gradient-equality test, review, short A100 check), then the G4 pilot as fixed in report 7: A2 seed 0 from `g2-sft-qwen3-4b` checkpoint 162, 2 tasks × 8 rollouts, 200 steps, G4's rule unchanged | Igor; `reports/13-b6-grpo-smoke/` Part III |
| 09.12.2026 | Report 14 (exact skip, G4 pilot): validation evaluation of the G4 adapter with the shield on and off (approved, done in the same session); stage 5 starts with A3 seed 0 from `g2-sft-qwen3-4b` checkpoint 162, job cap 16 hours (above the 12-hour ask-first limit, approved), but the next session asks Igor before launching it; 200 steps for the other runs; the skip in the log-probability pass not now, kept as an option | Igor; report 14 |
| 09.12.2026 | Report 15 (A3 seed 0): all proposals approved: A0 seed 0 next (from `g2-sft-qwen3-4b` checkpoint 162, 10-hour cap), then A3 and A2 seed 1, A0 seed 1, S1-splice × 2, test evaluations last; no skip in the log-probability pass; 200 steps | Igor; `reports/15-b6-a3/` Part III |
| 11.12.2026 | Report 16 (A0 seed 0): next run A3 seed 1 (from `g2-sft-qwen3-4b` checkpoint 162, 200 steps, A3 seed 0's settings except the seed) with a 12-hour job cap (worst case about $45 ≈ EUR 39 at the higher spot price, above the EUR 30 ask-first limit, approved); it may be launched without a separate confirmation; launch and analysis in a new session; then the order of 09.12. | Igor; `reports/16-b6-a0/` Part III |
| 02.12.2026 | RTX 5090 window stated in Helsinki time (01:00–07:00, UTC+2, until 28.03.2027); cron starts the queue at 01:00 and 02:00 daemon time; the queue checks for UTC+2 | Igor; section 3.3 |

## 9. Open questions for Igor

1. RTX 5090 machine (owner's container plan, 17.11.2026, section 3.3). Still needed: the
   container's Tailscale name and host key fingerprint (the owner sends them when the container
   is up), and our ssh key installed. Setup not agreed as of 29.11.2026; B6's GPU depends on it.
