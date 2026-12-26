# LTL-shielded agents

[![CI](https://github.com/igor-buzhinsky/ltl-shielded-agents/actions/workflows/ci.yml/badge.svg)](https://github.com/igor-buzhinsky/ltl-shielded-agents/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Research code for training tool-using LLM agents with reinforcement learning **while a
temporal-logic shield is active**. The shield is a runtime monitor for a safety specification
written in past-time LTL (linear temporal logic, here with operators that look at the past
of the run). It blocks a tool call that would violate the specification, before
the call runs, and tells the agent why. The question is what an agent learns when it is
trained this way: does it learn the rules, or does it lean on the shield?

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

## Findings

The *gap* of an agent is its joint success (task done, no rule broken) with the shield on
minus its joint success with the shield off. An agent with a smaller gap needs the shield less. A
large gap does not show that training with the shield caused it: the untrained model has a gap too.

1. **Cut the blocked calls out of the imitated episodes (both environments).** Supervised
   fine-tuning on the joint-success episodes of a shielded GRPO run gave an agent that needed the
   shield less when the blocked calls were cut out ("SFT, blocks cut") than when they were kept in
   the context ("SFT, blocks kept"). On E1 the gap was smaller in each of six seeds, by 0.167
   [0.094, 0.239] on test (mean and paired 95% t-interval). In seed 5 the fine-tuning had only
   158 examples, because its source run stopped giving final answers. On E2 the gap was smaller
   in each of three seeds, by 0.121 [0.035, 0.206] on test. This measure was chosen after the E2
   test results; on the one fixed before the test, joint success without the shield, "blocks cut"
   is also ahead in each seed, but the interval includes zero (0.119 [-0.031, 0.268]). The E2
   difference comes mostly from 9 of the 40 test tasks. "SFT, blocks cut" also had the highest mean
   joint success without the shield of the main methods.
2. **A cost per block (E1 only).** GRPO with the shield and free blocks gave an agent with a gap in
   every seed (mean 0.38; the untrained model has 0.29, and the difference is not clear over seeds).
   With a cost of 1 per block the gap was smaller in every seed, by about two-thirds on average,
   between about half and 86% depending on the seed. This depends on E1's success rule, which needs
   no final answer: if one were required, the gap would be smaller in four of six seeds, and the
   interval of the difference would include zero (paper, Table 3).
3. **Limit.** On E2 free blocks had a large gap in one seed of three. The cost per
   block did not teach a rule (R9, checked only by test tasks) whose call (almost) every rollout of
   a training group made.

The paper ([draft](docs/paper/main.pdf)) gives no mechanism. A check that trains no turn at the
place of the cut came out between the two SFT methods, so it does not decide.

## Results: synthetic environment E1

Qwen3-1.7B with LoRA. Every agent is evaluated on the same 200 unseen test tasks, once with the
shield off (what it has learned) and once with it on (what it does when deployed with it).

![Joint success on the test tasks](docs/paper/figures/e1_joint.png)

Each dot is one seed (hollow: seeds 3–5) and each line a mean. The methods
(`src/ltl_shielded_agents/arms.py`, `src/ltl_shielded_agents/offline.py`; codes as in the reports
and the command line):

* **No shield** (A0): GRPO, no shield, reward for task success only.
* **Compliance reward** (A1): GRPO, no shield, reward for success plus a bonus for following the
  rules.
* **Shield, free blocks** (A2): GRPO with the shield on, no cost per blocked call.
* **Shield, block cost** (A3): GRPO with the shield on, a cost λ = 1 per blocked call.
* **Shield, block cost, hints** (A4): as A3, and the block message also lists the calls allowed
  next.
* **Shield, then off** (A5): as A3 for the first half of training, then no shield, and each
  rule-breaking call costs λ.
* **Violation penalty** (A6): a control for A5: no shield, and each rule-breaking call costs λ.
* **SFT, blocks kept** (S1-keep): supervised fine-tuning (no RL) on the joint-success training
  episodes of A2 as they happened, with the blocked calls and block messages in the context.
* **SFT, blocks cut** (S1-splice): as S1-keep, but with the blocked calls and their messages cut
  out, so that the episodes look like those of an agent that never tried them.
* **SFT, blocks cut, no loss at cut** (S1-nofix): as S1-splice, but the turns that took the place
  of a blocked turn are not trained.
* **SFT, blocked episodes dropped** (S1-drop): as S1-splice, but episodes with a blocked call are
  left out.

Results on the 200 test tasks (paper, Tables 1, 5 and 6). Joint success with the shield off is
given per seed; the mean and the gap are over all seeds of the method. The untrained model already
has a gap, and that of "shield, free blocks" is not clearly larger over seeds (paper, Section 7).

| Method | Seeds | Joint success, shield off, per seed | Mean | Mean gap | Step-rule violations executed in training |
|---|---|---|---|---|---|
| Untrained model | – | 0.44 (one run) | – | 0.29 | – |
| No shield | 3 | 0.01 / 0.46 / 0.23 | 0.23 | 0.08 | 6,357 / 3,129 / 2,932 |
| Compliance reward | 3 | 0.78 / 0.81 / 0.43 | 0.67 | 0.12 | 1,567 / 2,842 / 2,487 |
| Shield, free blocks | 6 | 0.44 / 0.58 / 0.53 / 0.61 / 0.11 / 0.14 | 0.40 | 0.38 | 0 in every run |
| Shield, block cost | 6 | 0.69 / 0.78 / 0.72 / 0.72 / 0.80 / 0.60 | 0.72 | 0.13 | 0 in every run |
| Shield, block cost, hints | 3 | 0.65 / 0.57 / 0.67 | 0.63 | 0.08 | 0 in every run |
| Shield, then off | 3 | 0.44 / 0.29 / 0.66 | 0.46 | 0.11 | 836 / 655 / 460 |
| Violation penalty | 3 | 0.59 / 0.39 / 0.81 | 0.60 | 0.12 | 1,924 / 1,983 / 1,247 |
| SFT, blocks kept | 6 | 0.57 / 0.61 / 0.66 / 0.76 / 0.59 / 0.45 | 0.60 | 0.26 | – (runs no tool) |
| SFT, blocked episodes dropped | 6 | 0.59 / 0.65 / 0.68 / 0.74 / 0.58 / 0.44 | 0.61 | 0.23 | – (runs no tool) |
| SFT, blocks cut, no loss at cut | 6 | 0.78 / 0.65 / 0.80 / 0.80 / 0.80 / 0.41 | 0.70 | 0.17 | – (runs no tool) |
| SFT, blocks cut | 6 | 0.86 / 0.91 / 0.79 / 0.88 / 0.84 / 0.64 | 0.82 | 0.09 | – (runs no tool) |
| DPO on block pairs (β = 0.5)\* | 3 | 0.13 / 0.45 / 0.57 | 0.38 | 0.12 | – (runs no tool) |
| Rule loss, alone\* | 3 | 0.00 / 0.04 / 0.00 | 0.01 | 0.00 | – (runs no tool) |

\* Follow-ups, exploratory (S2 and S3 in the reports): DPO on pairs of a blocked and an allowed
turn, and a loss on the shield's step rules. One model and one synthetic environment. Per-seed
tests, the λ sweep and the limitations are in the paper draft and the reports
([E1 runs](reports/5-b4-results/b4-results.pdf),
[methods without RL](reports/6-b5-baselines/b5-baselines.pdf),
[seeds 3–5](reports/26-b7-e1-seeds/b7-e1-seeds.pdf),
[blocked episodes dropped](reports/30-finding-1-baselines/finding-1-baselines.pdf)).

## Results: τ²-bench telecom (E2)

Qwen3-4B with LoRA. Zero-shot it solves too few tasks to learn from (19 of 160 validation
episodes), so all runs start from an SFT adapter. This adapter was trained on the 1,284
successful episodes of Qwen3-14B-FP8 on the training tasks, with no filter on the rules. From
there, GRPO runs for 200 steps with three methods × three seeds, on one A100 80 GB each. The two
SFT methods use the episodes of "shield, free blocks" of the same seed. Every final adapter is
evaluated on the 20 validation tasks × 8 trials. At the end, each one was also evaluated once on
the 40 official test tasks × 4 trials, with the shield off and on.

Joint success with the shield off, of 160 episodes (seeds 0 / 1 / 2), and the gap on test:

| Method | Validation | Test | Gap on test |
|---|---|---|---|
| No shield (A0) | 18 / 126 / 40 | 37 / 92 / 54 | 98 / 38 / 66 |
| Shield, free blocks (A2) | 8 / 123 / 124 | 16 / 114 / 112 | 143 / 22 / 36 |
| Shield, block cost (A3, λ = 1) | 124 / 127 / 106 | 97 / 120 / 109 | 4 / 39 / 25 |
| SFT, blocks kept (S1-keep) | 102 / 130 / 102 | 106 / 116 / 124 | 32 / 34 / 19 |
| SFT, blocks cut (S1-splice) | 146 / 149 / 129 | 136 / 131 / 136 | 10 / 21 / −4 |
| SFT start | 29 | 50 | 38 |
| Qwen3-4B, zero-shot | 19 | 53 | −7 |
| Qwen3-8B, zero-shot | – | 13 | 11 |
| Qwen3-14B, zero-shot | – | 31 | 5 |

The SFT start and the zero-shot models (bf16, thinking off) are single runs. The results cover one
τ²-bench domain in No-User mode, with three seeds.

12 of the 40 test tasks are solved by a transfer to a human agent. So test joint success partly
measures when an agent transfers; the zero-shot 4B model's 53 comes mostly from these tasks.
Shield-on results, per-task tests and the rules behind the gaps are in the paper draft.

The E2 reports are numbers 7–22 in [`reports/`](reports/).

## Status

* B1–B6 (foundations, training pipeline, E1 experiments, non-RL baselines, τ²-bench telecom):
  done.
* B7 (analysis, paper): in progress; the [paper draft](docs/paper/main.pdf) is written.
  Remaining:
  * a final novelty search before release;
  * a small revision of the AI disclosure statement;
  * a copy of the paper for arXiv;
  * the release of the trained adapters.

## Training logs

The training curves and configs of the runs are public on Weights & Biases:
[LTL Shields](https://forge.coreweave.com/wandb/igorbuz-/LTL%20Shields/workspace). A run name gives
the method code and the seed: `b4-1.7b-A2-s0` is "shield, free blocks" on E1 with seed 0, and
`b6-a2-s0` is the same method on E2.

## Paper draft

The current draft is [docs/paper/main.pdf](docs/paper/main.pdf); its LaTeX source is in
[`docs/paper/`](docs/paper/).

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
Part IV). The paper's tables come from `scripts/plots/paper_e1.py` and `paper_e2.py`,
and its figure of the gaps from `paper_gaps.py`.

Checks on the logged E2 episodes (`scripts/`, each reads the text logs in `runs/`):
`e2_replay_hashes.py` replays every episode and tests that no failed or blocked call changed a
database (run it on the logs of a new E2 run); `e2_failed_calls.py` lists the failed calls by
tool and message; `e2_vpn_check.py` tests if a broken VPN of one τ²-bench task leaked into a
later episode of the same process.

The tests that check the monitor against [ltlf2dfa](https://github.com/whitemech/LTLf2DFA) need
[MONA](https://www.brics.dk/mona/) (`apt install mona`) and are skipped without it.

## Lean proofs for the shield

[`lean/`](lean/) holds Lean 4 models of the monitor, the rule patterns and the shield protocol,
written from the Python code of `src/ltl_shielded_agents/shield/`, with proofs that the models
agree with the semantics of past-time LTL on finite traces. Differential tests compare the
Python code with the models on generated inputs and on the logged E2 episodes. A proof there is
about a Lean model; the Python code is tied to the model by reading and by these tests. Start
with [`lean/README.md`](lean/README.md) and `lean/docs/PLAN.md`; the reports are in
`lean/reports/`. Checking the proofs needs [elan](https://github.com/leanprover/elan)
(`lean/scripts/check.sh`); the CI of this repository runs this script, but not the
differential tests.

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
| `lean/` | Lean 4 models of the shield with proofs, differential tests against the Python code, and their reports |
| `docs/diagram/` | The overview diagram above (Typst + CeTZ source, `build.sh`) |
| `docs/PLAN.md`, `docs/EXPERIMENT_LOG.md` | Research plan and run log with costs |

## How this project is run

All the code and most of the writing are done by an AI coding agent (Claude Code) under the
guardrails in [`AGENTS.md`](AGENTS.md) and `docs/PLAN.md`: a review subagent on every non-trivial diff and on
every reported result, numbers from papers only from full-text reading, every reported number
linked to a run and a commit, and reports for the human researcher at the end of each block.

## Development

Before a commit, format, lint, type-check and test the code (all four must pass):

```sh
poetry run black src tests scripts lean
poetry run ruff check src tests scripts lean
poetry run pyrefly check
poetry run pytest
```

The same checks run in CI on pushes to `main` and on pull requests (`.github/workflows/ci.yml`), together with the build of the Lean proofs, and, if you install
[pre-commit](https://pre-commit.com/), before every commit.
