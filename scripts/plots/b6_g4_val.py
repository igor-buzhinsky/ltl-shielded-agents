r"""Validation of the G4 adapter against the SFT adapter (report 14, Part IV).

Reads `lsa-eval --env e2` run folders (episodes per shield mode) and writes a JSON summary: per
run and mode the success, joint success (success and no violation), episodes with a step-rule
violation, episodes with an `overdue_only` call (rule R5: a payment request for a bill that is
not overdue; executed with the shield off, blocked with it on), blocks per episode, end reasons,
and per-task successes. Rates come with Wilson 95% intervals over the 160 episodes (the 8 trials
of a task are not independent, so the intervals are too narrow).

Usage::

    poetry run python scripts/plots/b6_g4_val.py reports/14-b6-g4/val.json \
        g4=runs/g4-val-b6-a2-s0 sft=runs/g2-val-sft-qwen3-4b
"""

from __future__ import annotations

import collections
import json
import math
import sys
from pathlib import Path

R5 = "R5"  # overdue_only


def wilson(k: int, n: int) -> list[float]:
    """Wilson 95% interval of k successes in n trials."""
    z = 1.96
    p = k / n
    centre = (p + z * z / (2 * n)) / (1 + z * z / n)
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
    return [centre - half, centre + half]


def summarize(records: list[dict]) -> dict:
    """Rates of one mode's episodes."""
    n = len(records)

    def count(pred) -> dict:
        k = sum(1 for r in records if pred(r))
        return {"k": k, "rate": k / n, "wilson95": wilson(k, n)}

    tasks: dict[str, list[int]] = collections.defaultdict(list)
    for r in records:
        tasks[r["task_id"]].append(int(r["success"]))
    return {
        "episodes": n,
        "success": count(lambda r: r["success"]),
        "joint_success": count(lambda r: r["joint_success"]),
        "with_step_violation": count(lambda r: r["step_violations"] > 0),
        "with_r5_call": count(lambda r: any(v["rule"] == R5 for v in r["violated_rules"])),
        "success_without_r5_call": count(
            lambda r: r["success"] and not any(v["rule"] == R5 for v in r["violated_rules"])
        ),
        "blocks_per_episode": sum(r["blocks"] for r in records) / n,
        "end_reasons": dict(collections.Counter(r["end_reason"] for r in records)),
        "transferred": count(lambda r: r["transferred"]),
        "tasks_mixed": sum(1 for v in tasks.values() if 0 < sum(v) < len(v)),
        "per_task_successes": {t: sum(v) for t, v in sorted(tasks.items())},
    }


def main() -> None:
    """Writes the summary JSON (first argument) for the runs `name=folder` that follow."""
    out = Path(sys.argv[1])
    result: dict = {}
    for arg in sys.argv[2:]:
        name, folder = arg.split("=", 1)
        run = Path(folder)
        result[name] = {}
        for path in sorted(run.glob("episodes_*.jsonl")):
            mode = path.stem.removeprefix("episodes_")
            records = [json.loads(line) for line in path.read_text().splitlines()]
            result[name][mode] = summarize(records)
    out.write_text(json.dumps(result, indent=2) + "\n")
    for name, modes in result.items():
        for mode, s in modes.items():
            print(
                name,
                mode,
                {k: s[k]["k"] if isinstance(s[k], dict) and "k" in s[k] else s[k] for k in s}
                | {"per_task_successes": "..."},
            )


if __name__ == "__main__":
    main()
