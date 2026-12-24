"""Tests of `scripts/plots/cold_read_numbers.py`: gaps by task and training records."""

import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts" / "plots"))

from cold_read_numbers import (  # noqa: E402  (after the path of the scripts)
    FIRST_STEPS,
    final_shares,
    first_steps,
    task_gaps,
)


def write_runs(runs: Path, on_task: str) -> None:
    """Writes training records: with the shield off nothing succeeds, with it on every episode.

    :param runs: Folder for the run folders.
    :param on_task: Task of the arms with the shield on (`t` is that of the other arms).
    """
    for mode, arms in FIRST_STEPS.items():
        task, good = ("t", False) if mode == "off" else (on_task, True)
        for arm in arms:
            for seed in range(3):
                folder = runs / f"b4-1.7b-{arm}-s{seed}"
                folder.mkdir()
                rows = [
                    # Attempt 0 of step 0 was run again, and step 5 is too late: neither counts.
                    {"step": 0, "attempt": 0, "task_id": task, "joint_success": not good},
                    {"step": 0, "attempt": 1, "task_id": task, "joint_success": good},
                    {"step": 5, "attempt": 1, "task_id": task, "joint_success": not good},
                ]
                text = "".join(json.dumps(r) + "\n" for r in rows)
                (folder / "episodes_train.jsonl").write_text(text)


def test_task_gaps_are_on_minus_off() -> None:
    off = [{"task_id": "a", "joint_success": False}, {"task_id": "b", "joint_success": True}]
    on = [{"task_id": "a", "joint_success": True}, {"task_id": "b", "joint_success": False}]
    assert task_gaps(off, on) == [1, -1]


def test_task_gaps_need_the_same_tasks() -> None:
    row = {"joint_success": True}
    with pytest.raises(ValueError):
        task_gaps([{"task_id": "a", **row}], [{"task_id": "b", **row}])


def test_final_shares_per_window() -> None:
    ends = ["final", "max_turns", "final"]
    records = [{"step": i, "end_reason": e} for i, e in enumerate(ends)]
    assert final_shares(records, window=2) == [0.5, 1.0]


def test_first_steps_compare_shared_tasks(tmp_path: Path) -> None:
    write_runs(tmp_path, on_task="t")
    out = first_steps(tmp_path)
    assert (out["tasks"], out["off"], out["on"], out["difference"]) == (3, 0, 1, 1)


def test_first_steps_need_both_modes(tmp_path: Path) -> None:
    write_runs(tmp_path, on_task="other")
    with pytest.raises(ValueError):
        first_steps(tmp_path)
