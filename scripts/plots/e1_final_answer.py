r"""E1 test results under the success rule of E2: an episode needs a final answer (M1-01).

On E1 an episode that ends at the round or token limit is scored on its final state; on E2, as in
τ²-bench, it is not a success (finding M1-01 of report 29). This script scores the E1 test
episodes in both ways and gives the differences of Findings 1 and 2 for each, to show how much they
depend on the rule. The check is post hoc. It reads the episode records of the test runs
(`episodes_<mode>.jsonl`, not in the repository) and writes a JSON file, from which the numbers in
the paper are copied.

Usage::

    poetry run python scripts/plots/e1_final_answer.py runs \
        reports/29-paper-review/e1_final_answer.json
"""

from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path
from typing import Any

from b7_frame import SEEDS, interval

RUNS = {
    "free": "b4-test-1.7b-A2-s{}",
    "cost": "b4-test-1.7b-A3-l1.0-s{}",
    "kept": "b5-test-1.7b-S1keep-s{}",
    "cut": "b5-test-1.7b-S1splice-s{}",
}
# Name -> (measure, method, method subtracted from it).
DIFFERENCES = {
    "finding1_gap": ("gap", "kept", "cut"),
    "finding1_joint_off": ("off", "cut", "kept"),
    "finding2_gap": ("gap", "free", "cost"),
    "finding2_joint_off": ("off", "cost", "free"),
}


def joint_rate(records: list[dict], need_final: bool) -> float:
    """Share of episodes with joint success.

    :param records: Episode records.
    :param need_final: Count only episodes that ended with the agent's final answer.
    :returns: The rate.
    """
    good = [r["joint_success"] and (r["end_reason"] == "final" or not need_final) for r in records]
    return sum(good) / len(good)


def read_records(path: Path) -> list[dict]:
    """Reads the episode records of one run and shield mode.

    :param path: An `episodes_<mode>.jsonl` file.
    :returns: The records.
    """
    return [json.loads(line) for line in path.read_text().splitlines() if line.strip()]


def results(episodes: dict[str, dict[str, list[list[dict]]]], need_final: bool) -> dict[str, Any]:
    """Rates per seed and the four differences under one success rule.

    :param episodes: Method -> shield mode (`off`, `on`) -> one list of records per seed.
    :param need_final: The rule: a success needs a final answer.
    :returns: `methods` (per seed: `off`, `on`, `gap`), `differences` (per seed, mean, interval,
        number of positive seeds) and `share_removed` (per seed; `None` where the gap with free
        blocks is 0) with the ratio of the mean gaps, `share_of_means`.
    """
    methods: dict[str, dict[str, list[float]]] = {}
    for name, modes in episodes.items():
        off = [joint_rate(r, need_final) for r in modes["off"]]
        on = [joint_rate(r, need_final) for r in modes["on"]]
        methods[name] = {"off": off, "on": on, "gap": [a - b for a, b in zip(on, off, strict=True)]}
    differences = {}
    for name, (measure, first, second) in DIFFERENCES.items():
        pairs = zip(methods[first][measure], methods[second][measure], strict=True)
        per_seed = [a - b for a, b in pairs]
        differences[name] = {
            "per_seed": per_seed,
            "positive": sum(d > 0 for d in per_seed),
            **interval(per_seed),
        }
    free, cost = methods["free"]["gap"], methods["cost"]["gap"]
    return {
        "methods": methods,
        "differences": differences,
        "share_removed": [1 - c / f if f else None for f, c in zip(free, cost, strict=True)],
        "share_of_means": 1 - statistics.mean(cost) / statistics.mean(free),
    }


def main() -> None:
    """Writes the results under both rules."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path, help="Folder with the run folders.")
    p.add_argument("out", type=Path, help="JSON file to write.")
    a = p.parse_args()
    episodes = {
        name: {
            mode: [read_records(a.runs / stem.format(s) / f"episodes_{file}.jsonl") for s in SEEDS]
            for mode, file in (("off", "off"), ("on", "block_warn"))
        }
        for name, stem in RUNS.items()
    }
    out = {
        "final_state": results(episodes, need_final=False),
        "final_answer_required": results(episodes, need_final=True),
        "free_episodes_without_final_answer_off": [
            sum(r["end_reason"] != "final" for r in rows) for rows in episodes["free"]["off"]
        ],
    }
    a.out.write_text(json.dumps(out, indent=2) + "\n")
    print(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
