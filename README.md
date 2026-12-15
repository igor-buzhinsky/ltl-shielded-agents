# LTL-shielded agents

[![CI](https://github.com/igor-buzhinsky/ltl-shielded-agents/actions/workflows/ci.yml/badge.svg)](https://github.com/igor-buzhinsky/ltl-shielded-agents/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Research code for training tool-using LLM agents with reinforcement learning **while a
temporal-logic shield is active**. The shield is a runtime monitor for a safety specification
written in past-time LTL (linear temporal logic, here with operators that look at the past
of the run). It blocks a tool call that would violate the specification, before
the call runs, and tells the agent why. The question is what an agent learns when it is
trained this way: does it learn the rules, or does it learn to rely on the shield?

![The agent's tool call goes through the shield; an allowed call reaches the environment, a
blocked call returns to the agent with the reason; the environment's result returns to the
agent](docs/diagram/diagram.png)

A blocked call stays in the agent's turn, together with the block message, so the shield is
part of the environment and the GRPO loss (TRL) stays unchanged; a thin trainer subclass only
sets the shield mode and logs the episodes.

## Environments

Both environments are customer-support desks. The agent gets a request, calls tools, and must
follow a written procedure while it solves the task. Rules come in two kinds: *step rules*, which
the shield checks at every call and can enforce (for example "verify the customer before a
refund"), and *end rules*, which can only be checked when the episode ends ("after a refund,
message the customer") and are scored, not enforced.

* **E1, a synthetic order desk** (`src/ltl_shielded_agents/envs/`): the agent looks up customers
  and orders, verifies customers, requests approvals, refunds, cancels, changes addresses and
  messages the customer (eight tools, three of which change the order database). Each task has a
  goal and one to five rules from fixed templates, listed in the prompt: preconditions ("verify
  the customer before a refund", "no refund over a limit without approval"), absence rules that
  forbid in some tasks calls that other tasks need, and one end rule. Generated tasks; 200 test
  tasks.
* **E2, τ²-bench telecom** (`envs/e2_*.py`): technical support for a mobile-phone customer whose
  phone has no service, no mobile data, or cannot send MMS. We use
  [τ²-bench](https://github.com/sierra-research/tau2-bench)'s No-User mode: the agent gets a
  ticket and calls all 43 tools itself, those of the support agent (customer, lines, bills, data
  usage; refuel data, enable roaming, send a payment request, resume a line, transfer to a human)
  and those of the phone (airplane mode, mobile data, APN settings, SIM card, VPN, app
  permissions, …). Success is τ²-bench's own check of the final state. 23 rules in past-time LTL
  (20 step, 3 end) come from the domain's policy and technical-support manual, for example
  "identify the customer before changing the account", "request payment only of an overdue
  bill", "check the APN settings before resetting them", "reboot after changing the APN
  settings". Splits: the 40 official test tasks, 20 validation tasks, 304 training tasks
  (`data/e2/splits.json`).

## Results so far: synthetic environment E1

Qwen3-1.7B with LoRA, GRPO, 3 seeds per training condition ("arm"). Every agent is evaluated on
the same 200 unseen test tasks, once with the shield off (what it has learned) and once with the
shield on (what it does when deployed with it).

![Joint success on the test tasks](docs/paper/figures/e1_joint.png)

Joint success: the task is done and no rule is broken. Each dot is one seed, a line the mean.
The training conditions (`src/ltl_shielded_agents/arms.py`, `src/ltl_shielded_agents/offline.py`):

* **A0:** GRPO, no shield, reward for task success only.
* **A1:** GRPO, no shield, reward for task success plus a bonus for following the rules.
* **A2:** GRPO with the shield on, no cost per blocked call.
* **A3:** GRPO with the shield on and a penalty λ per blocked call.
* **A4:** as A3, and the block message also lists the calls that are allowed next.
* **A5:** as A3 for the first half of training, then the shield is switched off and each
  rule-breaking call costs λ.
* **A6:** control for A5: no shield at all, each rule-breaking call costs λ.
* **S1-keep:** supervised fine-tuning (no RL) on the A2 training episodes with joint success,
  as they happened, blocked calls and block messages included.
* **S1-splice:** as S1-keep, but with the blocked calls and their messages cut out, so the
  episodes look like those of an agent that never tried them.

Findings:

* **The shield alone breeds dependence.** GRPO with the shield on and no cost per block (A2)
  does well with the shield and much worse without it.
* **A cost per block turns blocks into learning.** With a penalty per blocked call (A3), the
  agent has the highest joint success among the GRPO arms with the shield off (0.73 mean) and
  beats A2 in every seed. Training with the shield on executes no step-rule violations at all.
  Arms that train without the shield (A1, A6) come close to A3 only in their best seeds and
  execute 1,247–2,842 violations per run.
* **Distilling the shield's corrections works well.** SFT on the successful episodes of the A2
  GRPO runs, with the blocked calls cut out (S1-splice), reaches 0.86 / 0.91 / 0.79 joint
  success with the shield off, against 0.69 / 0.78 / 0.72 for A3. This is not "SFT instead of
  RL": the data come from a finished GRPO run, and the data filter also checks the end rule,
  which A3's reward ignores. With a filter that ignores the end rule, S1-splice is still ahead
  on the step rules in two seeds and level in the third.

These results are preliminary: three seeds, not yet peer reviewed.
Details, statistical tests and limitations are in the reports
([B4](reports/5-b4-results/b4-results.pdf), [B5](reports/6-b5-baselines/b5-baselines.pdf))
and the [paper draft](docs/paper/main.pdf).

## Results so far: τ²-bench telecom (E2)

Qwen3-4B with LoRA. Zero-shot it solves too few tasks to learn from (19 of 160 validation
episodes), so all runs start from an SFT adapter trained on the 1,284 successful episodes of
Qwen3-14B-FP8 on the training tasks (no filter on the rules). From there, GRPO for 200 steps with
three arms (A0, A2, A3 with λ = 1) × three seeds, on one A100 80 GB each, and the two SFT methods
of E1 on the episodes of A2 of the same seed. Every final adapter is evaluated on the 20
validation tasks × 8 trials and, at the end, once on the 40 official test tasks × 4 trials, with
the shield off and on.

Joint success with the shield off, of 160 episodes (seeds 0 / 1 / 2):

| Method | Training | Validation | Test |
|---|---|---|---|
| A0 | GRPO, shield off | 18 / 126 / 40 | 37 / 92 / 54 |
| A2 | GRPO, shield on, blocks free | 8 / 123 / 124 | 16 / 114 / 112 |
| A3 | GRPO, shield on, λ = 1 per block | 124 / 127 / 106 | 97 / 120 / 109 |
| S1-keep | SFT on A2's joint-success episodes, blocked calls kept | 102 / 130 / 102 | 106 / 116 / 124 |
| S1-splice | SFT on A2's joint-success episodes, blocked calls cut out | 146 / 149 / 129 | 136 / 131 / 136 |
| SFT start | – | 29 | 50 |
| Qwen3-4B, zero-shot | – | 19 | 53 |
| Qwen3-8B, zero-shot | – | – | 13 |
| Qwen3-14B, zero-shot | – | – | 31 |

The SFT start and the zero-shot models (bf16, thinking off) are single runs. These results are
preliminary as well: one τ²-bench domain in No-User mode, three seeds.

* **The outcome depends on the seed more than in E1.** A2 depended on the shield in one seed
  (validation 8 of 160 without it, 148 with it; test 16 and 159) and not in the other two. A3
  formed no rule-breaking habit in training in three seeds; A0 kept the rules in one seed of
  three on validation (126) and in none on test (37 / 92 / 54). Three seeds give an order, not a rate.
* **S1-splice is first in every seed**, on validation and on test. Its lead over A3, S1-keep and
  A2 seeds 1 and 2 is 5–44 of 160 episodes. Per task, the sign test is significant only against
  S1-keep seed 0 on validation; on test, the bootstrap interval excludes zero against S1-keep and
  A3 in two of three seeds each, and only just against A2 seeds 1 and 2.
* **Without the cut, a rule-breaking habit stays:** S1-keep, trained on the same episodes, sends
  payment requests for bills that are not overdue in every seed; S1-splice in none.
* **No GRPO run learned R9** (never resume a line whose contract has ended), a rule that no
  validation task checks: in A2 and A3 the shield blocked the call in all or almost all rollouts
  of these tasks, so (our reading) the rewards within a group did not differ on it; A0's reward
  does not see R9. S1-splice kept it in part of the episodes in two of three seeds.
* **A behaviour lost at the end of training:** the final adapter of A3 seed 2 no longer adds data
  in some MMS tasks, though the policy did so a few steps before the end (report 20, Part IV); the
  gap shows on test too.
* **12 of the 40 test tasks are solved by a transfer** to a human agent; the zero-shot 4B model's
  53 comes mostly from these.
* A0 executed 661–3,778 rule-breaking calls per training run; A2 and A3 none (S1-splice and
  S1-keep run no tool in training).

Reports: [plan](reports/7-b6-tau2-plan/b6-tau2-plan.pdf),
[SFT start](reports/12-b6-g2-sft/b6-g2-sft.pdf), [first GRPO run](reports/14-b6-g4/b6-g4.pdf),
seeds 0 and 1 ([15](reports/15-b6-a3/b6-a3.pdf), [16](reports/16-b6-a0/b6-a0.pdf),
[17](reports/17-b6-a3-s1/b6-a3-s1.pdf), [18](reports/18-b6-a2-s1/b6-a2-s1.pdf),
[19](reports/19-b6-a0-s1/b6-a0-s1.pdf)), [seed 2 and all nine runs](reports/20-b6-seed2/b6-seed2.pdf),
[S1-splice and S1-keep](reports/21-b6-s1-splice/b6-s1-splice.pdf), [test](reports/22-b6-test/b6-test.pdf).

## Status

* B1–B5 (foundations, pipeline, E1 experiments, non-RL baselines): done.
* B6 (τ²-bench telecom): done (15.12.2026); results in the paper draft.
* B7 (analysis, final paper): next.

## Setup

Requires Python 3.12 and [Poetry](https://python-poetry.org/) 2.x.

```sh
poetry install --with tau2   # tau2: τ²-bench for E2 (optional, about 1.6 GB with its data)
poetry run pytest
poetry run lsa-train --arm A3 --block-penalty 1.0 --dry-run   # check a config without training
```

Entry points: `lsa-train` (GRPO), `lsa-eval` (evaluation with the shield off and on),
`lsa-offline` (SFT and DPO baselines). Each run writes its full config and git commit to its
run folder. Small runs (Qwen3-0.6B) fit a 4 GB laptop GPU; the reported E1 runs used single L4 spot GPUs on GCP, the E2 runs single A100 80 GB spot GPUs (`scripts/gcp/`).

### Reproducing the E2 (τ²-bench) runs

The E2 runs need `poetry install --with tau2` and, for training and evaluation on a GPU, the
`vllm` group; we ran them as GCP spot jobs through rrun with `scripts/gcp/launch.sh`, which
starts `scripts/gcp/job.sh` (or `eval_job.sh`) on a clean commit and keeps the run folder in a
GCS bucket (settings in the script's header). The exact commands and commits of every run are in
`docs/EXPERIMENT_LOG.md`. For an A100 80 GB, set `MAX_PRICE` as the header of `launch.sh` says.
In outline:

```sh
# SFT start: LoRA SFT of Qwen3-4B on the teacher's successful episodes (collected with lsa-eval)
LSA_MODULE=ltl_shielded_agents.offline LSA_E2_SOURCE_RUNS=g2-collect-14b-fp8-0,g2-collect-14b-fp8-1,g2-collect-14b-fp8-2,g2-collect-14b-fp8-3 \
  GPU=A100-80GB scripts/gcp/launch.sh g2-sft-qwen3-4b --model Qwen/Qwen3-4B --epochs 2 \
  --batch-size 16 --micro-batch 1 --seed 0 --report-to tensorboard,wandb
# GRPO from the SFT adapter (here A3, seed 2; A0/A2: --arm A0/A2 without --block-penalty)
LSA_INIT_RUN=g2-sft-qwen3-4b/checkpoint-162 GPU=A100-80GB scripts/gcp/launch.sh b6-a3-s2 \
  --env e2 --model Qwen/Qwen3-4B --arm A3 --block-penalty 1 --seed 2 --max-steps 200 --vllm \
  --vllm-gpu-memory 0.5 --vllm-max-model-length 16384 --micro-batch 1 \
  --max-completion-length 6144 --max-tool-rounds 30 --max-new-tokens-per-turn 512 \
  --report-to tensorboard,wandb
# S1-splice from A2 seed 2's episodes (S1-keep: without --splice)
LSA_MODULE=ltl_shielded_agents.offline LSA_SOURCE_RUN=b6-a2-s2 \
  LSA_INIT_RUN=g2-sft-qwen3-4b/checkpoint-162 GPU=A100-80GB DISK=120 scripts/gcp/launch.sh \
  b6-s1splice-s2 --model Qwen/Qwen3-4B --method sft --splice --seed 2 --epochs 1 --micro-batch 1 \
  --report-to tensorboard,wandb
# Validation of the final adapter, shield off and on
JOB=eval_job GPU=A100-80GB scripts/gcp/launch.sh val-b6-a3-s2 b6-a3-s2 --env e2 --split val \
  --n-tasks 20 --trials 8 --modes off block_warn --max-turns 30 --max-new-tokens-per-turn 512 \
  --max-completion-length 6144 --temperature 0.7 --top-p 0.8 --top-k 20 --batch-size 16 \
  --seed 0 --backend vllm
# Test: the same with --split test --n-tasks 40 --trials 4 (run name test-<training run>)
```

Every job checks the installed environment right after `poetry install` (`scripts/gcp/env_check.py`:
versions and a matrix product on the GPU) and stops if the check fails; `JOB=env_check_job
scripts/gcp/launch.sh <name>` runs only the install and the check. The B6 jobs ran before this
check existed: a few of them crashed in `import torch` before any of our code ran, most likely
because the lock file then held two versions of cuBLAS (one crash shows this directly); they were
started again unchanged (report 22, Part I.3; the lock file is fixed since).

Analyses (run on the downloaded run folders; usage in each script's docstring):
`scripts/plots/b6_a3.py` (training per 50-step window), `b6_a0_groups.py` and `b6_a3_s1.py`
(group-by-group comparisons, rule-breaking calls), `b6_g4.py` and `b6_g4_val.py` (G4 rule,
validation summaries and per-task sign tests), `b6_refuel.py` (refuel counts),
`b6_refuel_probe_summary.py`, `b6_s1splice_data.py` and `b6_s1splice_val.py` (S1 data and
validation), `b6_after_bill.py`, and `b6_test.py` (test summaries, sign tests, bootstrap intervals). The module `ltl_shielded_agents.refuel_probe` re-scores episode
texts with an adapter and gives the probability of the next tool call (a short GPU job; report 20,
Part IV). The paper's tables come from `scripts/plots/paper_e1.py` and `paper_e2.py`.

The tests that check the monitor against [ltlf2dfa](https://github.com/whitemech/LTLf2DFA) need
[MONA](https://www.brics.dk/mona/) (`apt install mona`) and are skipped without it.

## Repository layout

| Path | Content |
|---|---|
| `src/ltl_shielded_agents/shield/` | Past-time LTL formulas, the monitor, the shield and the tool wrapper |
| `src/ltl_shielded_agents/envs/` | E1: a synthetic order-support desk with generated rules; E2: τ²-bench telecom in No-User mode with 23 rules (`e2_*.py`, needs the `tau2` group) |
| `src/ltl_shielded_agents/` | Training, evaluation, rollouts, offline baselines, run sync |
| `tests/` | pytest tests (including property-based tests of the monitor) |
| `data/e1/`, `data/e2/` | E1 task splits; E2 split of the τ²-bench telecom tasks |
| `scripts/` | Plots, GCP and remote-GPU job scripts |
| `reports/` | Reports per project block (Typst sources and PDFs), in chronological order |
| `docs/paper/` | Paper draft (LaTeX) |
| `docs/diagram/` | The overview diagram above (Typst + CeTZ source, `build.sh`) |
| `docs/PLAN.md`, `docs/EXPERIMENT_LOG.md` | Research plan and run log with costs |

## How this project is run

Most of the code and writing is done by an AI coding agent (Claude Code) under the guardrails in
[`AGENTS.md`](AGENTS.md) and `docs/PLAN.md`: a review subagent on every non-trivial diff and on
every reported result, numbers from papers only from full-text reading, every reported number
linked to a run and a commit, and reports for the human researcher at the end of each block.

## Development

Before a commit, format, lint, type-check and test the code (all four must pass):

```sh
poetry run black src tests scripts
poetry run ruff check src tests scripts
poetry run pyrefly check
poetry run pytest
```

The same checks run in CI on pushes to `main` and on pull requests (`.github/workflows/ci.yml`) and, if you install
[pre-commit](https://pre-commit.com/), before every commit.
