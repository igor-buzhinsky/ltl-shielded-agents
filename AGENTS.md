# Instructions for coding agents

This repository is a research project: training tool-using LLM agents with reinforcement
learning while a temporal-logic shield (a runtime monitor that blocks violating tool calls) is
active, and measuring what the agent learns about the rules. The owner is Igor Buzhinsky.

## Read first

1. `docs/PLAN.md`: goal, research questions, roadmap blocks, guardrails. Check **Status** and
   the current block before doing anything.
2. `docs/EXPERIMENT_LOG.md`: last entries.
3. For background: `reports/0-shield-in-the-loop-rl-prior-art/shield-in-the-loop-rl-prior-art.pdf`.

## Layout

| Path | Content |
|---|---|
| `src/ltl_shielded_agents/` | Python package: shield (`shield/`), environments (`envs/`), training (`train.py`), evaluation, offline baselines |
| `tests/` | pytest tests |
| `docs/PLAN.md` | Plan and guardrails (the main document) |
| `docs/EXPERIMENT_LOG.md`, `docs/LITERATURE.md` | Run log with costs; reading log |
| `docs/REPORTS.md`, `reports/template.typ` | How to write reports for Igor (Typst + CeTZ) |
| `reports/<n>-<name>/` | Reports (`.typ`, `build.sh`, built `.pdf`), numbered in chronological order |
| `docs/paper/` | Paper draft (LaTeX), `build.sh` |
| `.claude/skills/paper-review/` | Project skill for the review passes of the paper (`/paper-review <pass>`); its record is report 29 |
| `lean/` | Lean 4 models of the shield with proofs, and differential tests against the Python shield code; its own `AGENTS.md`, plan and reports ("Lean report n") |

## Commands

```sh
poetry install --with tau2                  # Python 3.12 environment in .venv; tau2: τ²-bench (E2)
poetry run black src tests scripts lean     # format
poetry run ruff check src tests scripts lean  # lint (add --fix for safe fixes)
poetry run pyrefly check                    # type check (src, tests, scripts)
poetry run pytest                           # tests
poetry run lsa-train --help                 # training entry point (also lsa-eval, lsa-offline)
reports/<name>/build.sh                     # build a report
docs/paper/build.sh                         # build the paper
```

When a file of `src/ltl_shielded_agents/shield/` or `envs/e2_rules.py` changes, also run
`lean/scripts/difftest.sh` (needs Lean through elan; see `lean/AGENTS.md`).

All four checks (black, ruff, pyrefly, pytest) must pass before a commit. CI runs them on pushes to
`main` and on pull requests (`.github/workflows/ci.yml`), and it builds the Lean proofs
(`lean/scripts/check.sh`); `.pre-commit-config.yaml` runs the first three locally.

## Code style

* Type hints on functions and on non-obvious variables. Typing is not strict; do not fight the
  type checker with complex generics.
* Docstrings on all functions and classes, except trivial test functions. Use reStructuredText
  fields: `:param name:`, `:returns:`, `:raises ErrorType:` (types come from the type hints,
  so no `:type:` fields). Write identifiers in single backticks (`` `reset` ``), not double.
  Exception: methods that TRL turns into tools (the public methods of `ShieldedEnvironment`
  subclasses, such as the E1 tools) keep Google style (`Args:`), because TRL builds the tool
  schema from it with `transformers.utils.get_json_schema`, which reads only Google style.
* Simple language in names, comments and docs: short sentences, no jargon when a plain word
  works. Comments explain *why*, not *what*.
* Small modules with clear names. No premature abstraction or framework building.
* Imports go at the top of the module, never inside functions (ruff enforces this with
  `PLC0415`). If this creates a circular import, fix the module structure (move the shared code
  into its own module) instead of moving the import into a function. The only exception is an
  optional dependency that is not installed everywhere (for example vLLM, which is installed
  only on cloud VMs): then import it inside the function that needs it, with
  `# noqa: PLC0415` and a comment saying why.
* Configs as dataclasses; every run saves its full config and git commit in its run folder.

## Rules (short version of docs/PLAN.md, section 6)

* **Reviews:** before committing non-trivial code, run one review subagent on the diff. Before
  reporting any result, run one result-review subagent (config, metric, seeds, leakage, claim).
* **Literature:** claims and numbers we use must come from the full text (the whole paper, or
  at least the relevant sections read in full: level *full* or *partial* in
  `docs/LITERATURE.md`). Never rely on an abstract or a summary for a number.
* **Honesty:** never present an estimate as a measurement; placeholders are `\todo{}` in the
  paper. Every reported number links to a run and a commit. Report negative results.
* **Choose on merit:** pick the most reasonable solution for the problem, not the one that looks
  impressive or shows off a skill (docs/PLAN.md, 1.1). Simple beats clever.
* **Push back:** if Igor proposes something that is unlikely to work, already done, or too
  expensive, say so with reasons and an alternative before doing it.
* **Public repository:** the repository is public (since 02.12.2026). Everything committed,
  including commit messages, reports, PDFs and data files, is published at once and cannot be
  taken back. Check `git diff --cached` and the commit message before each commit. Never
  commit:
  * secrets (keys live in env vars: `WANDB_API_KEY`, `O41_RRUN_API_KEY`, `HF_TOKEN`), large
    data, personal documents;
  * anything about Igor beyond his name and work on this project;
  * paths to private files or backups outside the repository.
* **Costs stay out of commit messages:** no run costs, prices or budget figures in commit
  messages (they belong in the experiment log, PLAN Status and reports).
* **Do not describe what was removed.** Notes such as "personal notes removed" point to the
  removed text. Write neutral text instead.
* **GCP technical information:** never commit what GCP tools or rrun report about GCP: prices
  and costs from them, quotas and the outcomes of quota requests, IAM and organization
  policies, project or key ids, zones, regions of single jobs, capacity, and preemption
  patterns (times and places of single preemptions). Costs use Google's public price list
  (docs/PLAN.md, 3.3 "Prices" and 6.5).
* **No pushes, no `gh`:** agents never run `git push` and never use the GitHub CLI (`gh`).
  Commit locally; Igor pushes himself. `.claude/settings.json` denies both commands; do not
  work around it with another form of the command.
* **Ask first:** cloud jobs over EUR 30 or 12 hours, new paid services, deleting data in GCS or W&B, force pushes and history rewrites, making anything public.
* **Communication with Igor:** bottom-up (facts and definitions before conclusions), concise in
  chat. All key reporting (findings, numbers, decisions) goes into Typst reports with built PDFs
  (`docs/REPORTS.md`), never only into the chat: one report per block, plus short ones for
  important unplanned findings.
* **End of session:** update Status in `docs/PLAN.md` and the experiment log; commit.

## Compute

* Laptop: RTX 3050 Ti 4 GB. Use it for development, tests, Qwen3-0.6B runs. Runs longer than
  ~1 hour are overnight runs (`systemd-inhibit --what=sleep`, checkpoints every ~15 minutes).
* Remote GPU (since 24.11.2026): GCP spot GPUs (L4; A100 for B6) via rrun,
  `scripts/gcp/launch.sh`; run folders in `gs://lsa-runs-16212e/runs/`; one GPU at a time. See
  docs/PLAN.md, section 3.3.
* GCP jobs restart after a preemption (`RRUN_ATTEMPT` > 1) and resume from the latest complete
  checkpoint in the bucket; preemptions come without a usable notice.
