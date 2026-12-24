r"""Numbers of the cold read of the paper (report 29, Part VII) from the episode records.

* `e1_gaps`: gap (joint success with the shield on minus off) of every GRPO arm of E1 on test, and
  the paired difference of *shield, free blocks* and each other arm over seeds 0-2 (R1-01).
* `e1_first_steps`: joint success in the first five training steps, when the policy is close to
  the untrained model, on the tasks that arms with the shield off and on share (R1-02).
* `teacher`: rule-breaking calls that the teacher of E2 executed (R1-08).
* `e1_gap_standard_error`: over the test tasks, for the methods with six seeds (R1-12).
* `free_blocks_final_share`: share of the training episodes of *shield, free blocks* that end with
  a final answer, per window of 50 steps (R1-13).

It reads run folders that are not in the repository and writes a JSON file, from which the numbers
in the paper are copied.

Usage::

    poetry run python scripts/plots/cold_read_numbers.py runs reports/29-paper-review/cold_read.json
"""

from __future__ import annotations

import argparse
import json
import math
import random
import statistics
from pathlib import Path

from b4_results import train_episodes
from b7_frame import interval
from e1_final_answer import read_records

ARMS = {
    "No shield": "A0",
    "Compliance reward": "A1",
    "Shield, free blocks": "A2",
    "Shield, block cost": "A3-l1.0",
    "Shield, block cost, hints": "A4-l1.0",
    "Shield, then off": "A5-l1.0",
    "Violation penalty": "A6-l1.0",
}
FREE = "Shield, free blocks"
SIX_SEEDS = {
    "Shield, free blocks": "b4-test-1.7b-A2-s{}",
    "Shield, block cost": "b4-test-1.7b-A3-l1.0-s{}",
    "SFT, blocks kept": "b5-test-1.7b-S1keep-s{}",
    "SFT, blocks cut, no loss at cut": "b5-test-1.7b-S1nofix-s{}",
    "SFT, blocks cut": "b5-test-1.7b-S1splice-s{}",
}
# The hints arm is left out: its block message differs from the one used at test.
FIRST_STEPS = {"off": ("A0", "A1", "A6-l1.0"), "on": ("A2", "A3-l1.0", "A5-l1.0")}
N_FIRST_STEPS = 5


def task_gaps(off: list[dict], on: list[dict]) -> list[int]:
    """Joint success with the shield on minus off, task by task.

    :param off: Test records with the shield off, one per task.
    :param on: The same with the shield on.
    :returns: One value (-1, 0 or 1) per task.
    :raises ValueError: If the two lists do not hold the same tasks in the same order.
    """
    if [r["task_id"] for r in off] != [r["task_id"] for r in on]:
        raise ValueError("The two runs do not have the same tasks.")
    return [int(b["joint_success"]) - int(a["joint_success"]) for a, b in zip(off, on, strict=True)]


def final_shares(records: list[dict], window: int = 50) -> list[float]:
    """Share of episodes that end with a final answer, per window of steps.

    :param records: Training records without repeated steps.
    :param window: Steps per window.
    :returns: One share per window, in order.
    """
    windows: dict[int, list[bool]] = {}
    for r in records:
        windows.setdefault(r["step"] // window, []).append(r["end_reason"] == "final")
    return [statistics.mean(windows[w]) for w in sorted(windows)]


def first_steps(runs: Path) -> dict:
    """Joint success early in training with the shield off and on, on shared tasks.

    :param runs: Folder with the run folders.
    :returns: Number of tasks, mean of the task means for each mode, their difference and its
        percentile bootstrap interval over tasks.
    :raises ValueError: If a task was run in one mode only.
    """
    cells: dict[tuple, dict[str, list[int]]] = {}
    for mode, arms in FIRST_STEPS.items():
        for arm in arms:
            for seed in range(3):
                for r in train_episodes(runs / f"b4-1.7b-{arm}-s{seed}"):
                    if r["step"] < N_FIRST_STEPS:
                        cell = cells.setdefault((seed, r["step"], r["task_id"]), {})
                        cell.setdefault(mode, []).append(int(r["joint_success"]))
    if any(len(cell) != len(FIRST_STEPS) for cell in cells.values()):
        raise ValueError("A task was run with the shield off or on only.")
    pairs = [(statistics.mean(c["off"]), statistics.mean(c["on"])) for c in cells.values()]
    diffs = [on - off for off, on in pairs]
    rng = random.Random(0)
    boot = sorted(statistics.mean(rng.choices(diffs, k=len(diffs))) for _ in range(10_000))
    return {
        "tasks": len(pairs),
        "off": statistics.mean(off for off, _ in pairs),
        "on": statistics.mean(on for _, on in pairs),
        "difference": statistics.mean(diffs),
        "bootstrap95": [boot[249], boot[9749]],
    }


def main() -> None:
    """Computes the numbers and writes them."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path, help="Folder with the run folders.")
    p.add_argument("out", type=Path, help="JSON file to write.")
    a = p.parse_args()

    def test_gaps(stem: str, seed: int) -> list[int]:
        """The gaps by task of one test run."""
        folder = a.runs / stem.format(seed)
        off, on = (read_records(folder / f"episodes_{m}.jsonl") for m in ("off", "block_warn"))
        return task_gaps(off, on)

    gaps = {
        name: [statistics.mean(test_gaps(f"b4-test-1.7b-{arm}-s{{}}", s)) for s in range(3)]
        for name, arm in ARMS.items()
    }
    teacher = [
        r
        for k in range(4)
        for r in read_records(a.runs / f"g2-collect-14b-fp8-{k}" / "episodes_off.jsonl")
    ]
    out = {
        "e1_gaps": {
            name: {
                "per_seed": g,
                "mean": statistics.mean(g),
                "free_blocks_minus_this": (
                    None
                    if name == FREE
                    else interval([f - x for f, x in zip(gaps[FREE], g, strict=True)])
                ),
            }
            for name, g in gaps.items()
        },
        "e1_first_steps": first_steps(a.runs),
        "teacher": {
            "episodes": len(teacher),
            "with_executed_violation": sum(r["step_violations"] > 0 for r in teacher),
            "executed_violations": sum(r["step_violations"] for r in teacher),
        },
        "e1_gap_standard_error": {
            name: [
                statistics.stdev(g) / math.sqrt(len(g))
                for g in (test_gaps(stem, s) for s in range(6))
            ]
            for name, stem in SIX_SEEDS.items()
        },
        "free_blocks_final_share": [
            final_shares(train_episodes(a.runs / f"b4-1.7b-A2-s{s}")) for s in range(6)
        ],
    }
    a.out.write_text(json.dumps(out, indent=2) + "\n")
    print(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
