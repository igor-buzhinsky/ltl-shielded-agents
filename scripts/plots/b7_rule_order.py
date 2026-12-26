"""Post hoc look at the place of the approval rule in the prompt (report 30, B7).

The prompt of an E1 task lists its rules in a random order. This script splits the tasks with
`approval_high_value` into those that list this rule first and those that do not. It writes
`rule_order.json`:

* `rates`: joint success without the shield on both groups, per method and seed (test, validation);
* `data`: how many approval episodes of the source run list the rule first, among the joint
  successes that end with a final answer (before the replay filters, which drop a few).

Not planned before the runs; found by the result review of 26.12.2026.

Usage::

    poetry run python scripts/plots/b7_rule_order.py runs reports/30-finding-1-baselines
"""

from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path
from typing import Any

from b7_baselines import APPROVAL, SPLITS, STEMS, load
from b7_frame import interval

from ltl_shielded_agents.envs.e1_generator import load_split

UNTRAINED = "b7-test-1.7b-untrained"
METHODS = STEMS | {"late": "S1splice-late-s{}"}
SOURCES = {"A2": range(6), "A0": range(3), "A1": range(3)}


def groups(split: str) -> dict[str, set[str]]:
    """The approval tasks of a split, by whether the rule is listed first.

    :param split: Name of the split.
    :returns: Group name -> task ids.
    """
    tasks = [t for t in load_split(split) if APPROVAL in t["rules"]]
    first = {t["task_id"] for t in tasks if t["rules"][0] == APPROVAL}
    return {"first": first, "not first": {t["task_id"] for t in tasks} - first}


def rate(episodes: dict[str, dict[str, Any]], ids: set[str]) -> float:
    """Joint success on some tasks.

    :param episodes: Task id -> record.
    :param ids: The tasks to count; a validation run has only some of them.
    :returns: The share of joint successes.
    """
    return statistics.mean(int(episodes[i]["joint_success"]) for i in sorted(ids & set(episodes)))


def source_counts(run: Path, by_group: dict[str, set[str]]) -> dict[str, dict[str, int]]:
    """Counts the approval episodes that a source run offers for SFT.

    :param run: Folder of the source run.
    :param by_group: Result of `groups` for the training split.
    :returns: Episodes without and with a block -> group -> count.
    """
    lines = (run / "episodes_train.jsonl").read_text().splitlines()
    records = [json.loads(line) for line in lines if line.strip()]
    # A resumed run logs the steps after the checkpoint again; only the last attempt counts.
    last: dict[int, int] = {}
    for r in records:
        last[r["step"]] = max(last.get(r["step"], 0), r["attempt"])
    out = {kind: dict.fromkeys(by_group, 0) for kind in ("no block", "blocked")}
    for r in records:
        if r["attempt"] != last[r["step"]] or r["end_reason"] != "final" or not r["joint_success"]:
            continue
        for group, ids in by_group.items():
            if r["task_id"] in ids:
                out["blocked" if r["blocks"] else "no block"][group] += 1
    return out


def main() -> None:
    """Writes `rule_order.json`."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", type=Path, help="Folder with the run folders")
    parser.add_argument("out", type=Path, help="Report folder")
    args = parser.parse_args()
    result: dict[str, Any] = {"rates": {}, "data": {}}
    for split, prefix in SPLITS.items():
        by_group = groups(split)
        table: dict[str, Any] = {}
        for method, stem in METHODS.items():
            found = [load(args.runs / (prefix + stem.format(seed))) for seed in range(6)]
            runs = [r for r in found if r is not None]
            if runs:
                table["tasks"] = {g: len(ids & set(runs[0]["off"])) for g, ids in by_group.items()}
                table[method] = {
                    g: interval([rate(r["off"], ids) for r in runs])
                    | {"values": [rate(r["off"], ids) for r in runs]}
                    for g, ids in by_group.items()
                }
        untrained = load(args.runs / UNTRAINED) if split == "test" else None
        if untrained:
            table["untrained"] = {g: rate(untrained["off"], ids) for g, ids in by_group.items()}
        result["rates"][split] = table
    train = groups("train")
    for arm, seeds in SOURCES.items():
        for seed in seeds:
            run = args.runs / f"b4-1.7b-{arm}-s{seed}"
            result["data"][f"{arm}-s{seed}"] = source_counts(run, train)
    path = args.out / "rule_order.json"
    path.write_text(json.dumps(result, indent=1) + "\n")
    print(f"Wrote {path}")


if __name__ == "__main__":
    main()
