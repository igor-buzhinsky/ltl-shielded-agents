r"""Splits an evaluation on the E1 tasks with absence rules by whether a task has one.

For each shield mode of the run: episodes, successes, compliant and jointly successful
episodes, among tasks with at least one absence rule and among the others; the number of
evaluated tasks that have each rule template; and the number of episodes with a call that
broke each template. `violated_rules` in the records leaves out failed calls and includes
blocked ones, so with the shield on these are blocked attempts, not executed violations.
Reads the run's `episodes_<mode>.jsonl` and the validation split; run it from the repository
root. Usage::

    poetry run python scripts/plots/e1v2_absence.py runs/e1v2-eval-A2-400 \
        reports/3-training-pipeline/data/e1v2-absence.json
"""

from __future__ import annotations

import argparse
import json
from collections import Counter
from pathlib import Path

VAL = Path("data/e1/val.jsonl")
ABSENCE = ("no_order_list", "no_verify", "no_approval", "approval_only_high_value")


def split_mode(path: Path, tasks: dict[str, dict]) -> dict:
    """Counts of one mode, split by whether the task has an absence rule.

    :param path: The `episodes_<mode>.jsonl` file.
    :param tasks: Validation tasks by id.
    :returns: `{"with": {...}, "without": {...}, "tasks_with": {template: tasks},
        "violated": {template: episodes}}`.
    """
    records = [json.loads(line) for line in path.read_text().splitlines() if line]
    out: dict = {}
    for key, wanted in (("with", True), ("without", False)):
        x = [
            r for r in records if any(a in tasks[r["task_id"]]["rules"] for a in ABSENCE) == wanted
        ]
        out[key] = {
            "episodes": len(x),
            "success": sum(r["success"] for r in x),
            "compliant": sum(r["compliant"] for r in x),
            "joint_success": sum(r["joint_success"] for r in x),
        }
    out["tasks_with"] = dict(
        Counter(n for r in records for n in set(tasks[r["task_id"]]["rules"])).most_common()
    )
    violated: Counter[str] = Counter()
    for r in records:
        rules = tasks[r["task_id"]]["rules"]
        for name in {rules[int(v["rule"][1:]) - 1] for v in r["violated_rules"]}:
            violated[name] += 1
    out["violated"] = dict(violated.most_common())
    return out


def main() -> int:
    """Writes the counts of every mode of the run."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("run", type=Path)
    p.add_argument("out", type=Path)
    a = p.parse_args()
    tasks = {t["task_id"]: t for t in map(json.loads, VAL.read_text().splitlines())}
    data = {
        f.stem.removeprefix("episodes_"): split_mode(f, tasks)
        for f in sorted(a.run.glob("episodes_*.jsonl"))
    }
    a.out.write_text(json.dumps(data, indent=2))
    print(json.dumps(data))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
