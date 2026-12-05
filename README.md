# LTL-shielded agents

[![CI](https://github.com/igor-buzhinsky/ltl-shielded-agents/actions/workflows/ci.yml/badge.svg)](https://github.com/igor-buzhinsky/ltl-shielded-agents/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Research code for training tool-using LLM agents with reinforcement learning **while a
temporal-logic shield is active**. The shield is a runtime monitor for a safety specification
written in past-time LTL. It blocks a tool call that would violate the specification, before
the call runs, and tells the agent why. The question is what an agent learns when it is
trained this way: does it learn the rules, or does it learn to rely on the shield?

```
agent ──tool call──▶ shield (past-time LTL monitor) ──allowed──▶ environment
  ▲                        │                                          │
  └──── "blocked: rule R" ─┘◀──────────────── tool result ────────────┘
```

A blocked call stays in the agent's turn, together with the block message, so the shield is
part of the environment and the GRPO loss (TRL) stays unchanged; a thin trainer subclass only
sets the shield mode and logs the episodes.

## Results so far (synthetic environment E1)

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

These results are preliminary: one synthetic environment, three seeds, not yet peer reviewed.
Details, statistical tests and limitations are in the reports
([B4](reports/5-b4-results/b4-results.pdf), [B5](reports/6-b5-baselines/b5-baselines.pdf))
and the [paper draft](docs/paper/main.pdf). Next: a realistic environment (τ²-bench).

## Setup

Requires Python 3.12 and [Poetry](https://python-poetry.org/) 2.x.

```sh
poetry install --with tau2   # tau2: τ²-bench for E2 (optional, about 1.6 GB with its data)
poetry run pytest
poetry run lsa-train --arm A3 --block-penalty 1.0 --dry-run   # check a config without training
```

Entry points: `lsa-train` (GRPO), `lsa-eval` (evaluation with the shield off and on),
`lsa-offline` (SFT and DPO baselines), `lsa-night` (nightly run queue on a shared GPU). Each run
writes its full config and git commit to its run folder. Small runs (Qwen3-0.6B) fit a 4 GB
laptop GPU; the reported runs used single L4 spot GPUs on GCP (`scripts/gcp/`).

The tests that check the monitor against [ltlf2dfa](https://github.com/whitemech/LTLf2DFA) need
[MONA](https://www.brics.dk/mona/) (`apt install mona`) and are skipped without it.

## Repository layout

| Path | Content |
|---|---|
| `src/ltl_shielded_agents/shield/` | Past-time LTL formulas, the monitor, the shield and the tool wrapper |
| `src/ltl_shielded_agents/envs/` | E1: a synthetic order-support desk with generated rules; E2: τ²-bench telecom in No-User mode with 23 rules (`e2_*.py`, needs the `tau2` group) |
| `src/ltl_shielded_agents/` | Training, evaluation, rollouts, offline baselines, run sync |
| `tests/` | pytest tests (including property-based tests of the monitor) |
| `data/e1/` | E1 task splits |
| `scripts/` | Plots, GCP and remote-GPU job scripts |
| `reports/` | Reports per project block (Typst sources and PDFs), in chronological order |
| `docs/paper/` | Paper draft (LaTeX) |
| `docs/PLAN.md`, `docs/EXPERIMENT_LOG.md` | Research plan and run log with costs |

## How this project is run

Most of the code and writing is done by an AI coding agent (Claude Code) under the guardrails in
[`AGENTS.md`](AGENTS.md) and `docs/PLAN.md`: a review subagent on every non-trivial diff and on
every reported result, numbers from papers only from full-text reading, every reported number
linked to a run and a commit, and reports for the human researcher at the end of each block.

## Development

```sh
poetry run black src tests
poetry run ruff check src tests
poetry run pyrefly check
poetry run pytest
```

The same checks run in CI on pushes to `main` and on pull requests (`.github/workflows/ci.yml`) and, if you install
[pre-commit](https://pre-commit.com/), before every commit.

## License

[MIT](LICENSE)
