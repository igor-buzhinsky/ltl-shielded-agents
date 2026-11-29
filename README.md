# LTL-shielded agents

Research code for training tool-using LLM agents with reinforcement learning **while a
temporal-logic shield is active**. The shield is a runtime monitor compiled from a safety
specification (past-time LTL / LTLf → automaton). It blocks a tool call that would violate the
specification and tells the agent why. The project asks what an agent learns when it is trained
this way: does it learn the rules, or does it learn to rely on the shield?

Status: early setup. The training script is a stub. See `docs/PLAN.md` for the plan and the
research questions.

## Setup

Requires Python 3.12 and [Poetry](https://python-poetry.org/) 2.x.

```sh
poetry install
poetry run pytest
poetry run lsa-train --help
```

## Repository layout

* `src/ltl_shielded_agents/`: Python package.
* `tests/`: tests.
* `docs/PLAN.md`: research questions, roadmap, guardrails for agent-assisted work.
* `docs/paper/`: paper draft (LaTeX).
* `reports/`: reports in Typst (the prior-art review is in `reports/0-shield-in-the-loop-rl-prior-art/`).

## Development

Formatting with black, linting with ruff, type checking with pyrefly:

```sh
poetry run black src tests
poetry run ruff check src tests
poetry run pyrefly check
```

## License

To be decided before the public release.
