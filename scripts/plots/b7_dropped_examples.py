"""How many training examples S1-drop loses against S1-splice, in all and on the approval tasks.

Rebuilds the episodes that both datasets use (after the replay filters) from the six source runs
of report 30, and checks the totals against the configs of the two trainings. Writes
`dropped_examples.json`: per seed, the examples of S1-splice (`all`) and of S1-drop (`no_block`),
on all tasks and on the tasks with `approval_high_value`.

Usage::

    poetry run python scripts/plots/b7_dropped_examples.py runs reports/30-finding-1-baselines
"""

from __future__ import annotations

import argparse
import json
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

from b7_baselines import APPROVAL
from transformers import AutoTokenizer

from ltl_shielded_agents.envs.e1_generator import load_split
from ltl_shielded_agents.offline_data import ChatFormat, read_source_run

SEEDS = range(6)


def count(runs: Path, seed: int) -> dict[str, dict[str, int]]:
    """Counts the examples of one seed.

    :param runs: Folder with the run folders.
    :param seed: The seed.
    :returns: Group of tasks -> `all` and `no_block`.
    :raises ValueError: If a total differs from the config of the training run.
    """
    source = runs / f"b4-1.7b-A2-s{seed}"
    config = json.loads((source / "config.json").read_text())
    config = config.get("config", config)
    fmt = ChatFormat(AutoTokenizer.from_pretrained(config["model"]), config["enable_thinking"])
    episodes, _ = read_source_run(source, fmt, config["rules_in_prompt"], "joint", None)
    approval = {t["task_id"] for t in load_split("train") if APPROVAL in t["rules"]}
    out = {}
    for group, chosen in (
        ("all tasks", episodes),
        ("approval tasks", [e for e in episodes if e.task_id in approval]),
    ):
        out[group] = {"all": len(chosen), "no_block": sum(not e.blocks for e in chosen)}
    for key, stem in (("all", "S1splice"), ("no_block", "S1drop")):
        data = json.loads((runs / f"b5-1.7b-{stem}-s{seed}" / "config.json").read_text())["data"]
        if data["examples"] != out["all tasks"][key]:
            raise ValueError(f"{stem} seed {seed}: the training run has other examples.")
    return out


def main() -> None:
    """Writes `dropped_examples.json`."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", type=Path, help="Folder with the run folders")
    parser.add_argument("out", type=Path, help="Report folder")
    args = parser.parse_args()
    with ProcessPoolExecutor(max_workers=len(SEEDS)) as pool:
        counts = dict(zip(SEEDS, pool.map(count, [args.runs] * len(SEEDS), SEEDS), strict=True))
    path = args.out / "dropped_examples.json"
    path.write_text(json.dumps(counts, indent=1) + "\n")
    print(f"Wrote {path}")


if __name__ == "__main__":
    main()
