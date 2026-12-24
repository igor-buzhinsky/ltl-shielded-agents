"""Tests of `scripts/plots/untrained_e1.py`: the gap, its interval and the final-answer rule."""

import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts" / "plots"))

from untrained_e1 import (  # noqa: E402  (after the path of the scripts)
    bootstrap,
    gap_summary,
    seed_task_bootstrap,
    with_final_answer,
)


def records(joint: list[bool], reasons: list[str]) -> list[dict]:
    """Builds episode records.

    :param joint: Joint success per task.
    :param reasons: End reason per task.
    :returns: One record per task.
    """
    return [
        {"task_id": str(i), "joint_success": j, "end_reason": r}
        for i, (j, r) in enumerate(zip(joint, reasons, strict=True))
    ]


def test_gap_and_discordant_tasks() -> None:
    off = records([True, False, False, True], ["final"] * 4)
    on = records([False, True, True, True], ["final"] * 4)
    s = gap_summary(off, on)
    assert (s["off"], s["on"], s["gap"]) == (0.5, 0.75, 0.25)
    assert (s["tasks_only_on"], s["tasks_only_off"]) == (2, 1)


def test_final_answer_rule_drops_episodes_at_a_limit() -> None:
    changed = with_final_answer(records([True, True, False], ["final", "max_turns", "final"]))
    assert [r["joint_success"] for r in changed] == [True, False, False]


def test_bootstrap_is_close_to_the_normal_interval() -> None:
    low, high = bootstrap([1] * 50 + [0] * 50)
    assert low == pytest.approx(0.402, abs=0.02)
    assert high == pytest.approx(0.598, abs=0.02)


def test_seed_task_bootstrap_shows_the_spread_between_seeds() -> None:
    start = [0] * 40
    assert seed_task_bootstrap([[1] * 40] * 3, start, 200) == [1.0, 1.0]
    low, high = seed_task_bootstrap([[1] * 40, [0] * 40], start, 200)
    assert (low, high) == (0.0, 1.0)
