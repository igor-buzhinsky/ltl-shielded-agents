r"""Counts, per rule, the episodes that make the rule's call, with and without the rule.

Tells whether an evaluated policy makes a rule's call only when the task has that rule (B2
report). Rules that ask for a call: the precondition rules and the message rule. Reads the
`episodes_off.jsonl` of evaluation runs and the validation split. Usage::

    poetry run python scripts/plots/b2_conditional.py \
        reports/3-training-pipeline/data/conditional.json runs/b2-eval-A2-400 \
        runs/b2-eval-A2-400-norules runs/zs2-qwen3-0.6b-nothink runs/b2-eval-A0-400
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

VAL = Path("data/e1/val.jsonl")
RULE_CALLS = {
    "verify_first": "verify_customer",
    "lookup_first": "get_order",
    "approval_high_value": "request_approval",
    "message_after": "send_message",
}


def conditional(run: Path, tasks: dict[str, dict]) -> dict:
    """Episodes that make each rule's call, for tasks with and without the rule.

    :param run: Evaluation run folder (shield off).
    :param tasks: Validation tasks by id.
    :returns: `{rule: {"with": [k, n], "without": [k, n]}}`.
    """
    records = [json.loads(line) for line in (run / "episodes_off.jsonl").read_text().splitlines()]
    out = {}
    for rule, tool in RULE_CALLS.items():
        counts = {"with": [0, 0], "without": [0, 0]}
        for r in records:
            key = "with" if rule in tasks[r["task_id"]]["rules"] else "without"
            counts[key][1] += 1
            counts[key][0] += any(c["call"].startswith(tool + "(") for c in r["call_log"])
        out[rule] = counts
    return out


def main() -> int:
    """Writes the counts of all given runs to one JSON file."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("out", type=Path)
    p.add_argument("runs", type=Path, nargs="+")
    a = p.parse_args()
    tasks = {t["task_id"]: t for t in map(json.loads, VAL.read_text().splitlines())}
    data = {run.name: conditional(run, tasks) for run in a.runs}
    a.out.write_text(json.dumps(data, indent=2))
    print(json.dumps(data))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
