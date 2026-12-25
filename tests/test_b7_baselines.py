"""Tests of `scripts/plots/b7_baselines.py`: the success rules, the gap and the readings."""

import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts" / "plots"))

from b7_baselines import count_rules, load, measures, reading  # noqa: E402


def record(joint: bool, end: str = "final", success: bool = True, broken: int = 0) -> dict:
    """An episode record with the fields that the script reads."""
    return {
        "joint_success": joint,
        "success": success,
        "step_violations": broken,
        "end_reason": end,
        "violated_rules": [{"rule": "R2", "pattern": "precedence"}] * broken,
    }


def test_gap_under_the_three_success_rules() -> None:
    # Task b breaks only an end rule without the shield; task c ends at the round limit.
    e = {
        "off": {"a": record(True), "b": record(False), "c": record(False, broken=2)},
        "block_warn": {"a": record(True), "b": record(True), "c": record(True, "max_turns")},
    }
    tasks = {"a", "b", "c"}
    assert measures(e, tasks)["gap"] == pytest.approx(2 / 3)
    assert measures(e, tasks, "step")["gap"] == pytest.approx(1 / 3)
    assert measures(e, tasks, "final")["gap"] == pytest.approx(1 / 3)
    assert measures(e, {"a"}) == {"off": 1.0, "on": 1.0, "gap": 0.0}
    # Two violations of one rule in an episode count once.
    assert count_rules(e["off"], {t: ["x", "y"] for t in tasks}) == {"y": 1}


def test_reading_of_an_interval() -> None:
    def s(low: float, high: float, n: int = 6) -> dict:
        return {"n": n, "low": low, "high": high}

    assert reading(s(0.01, 0.2), 6) == "above zero"
    assert reading(s(-0.2, -0.01), 6) == "below zero"
    assert reading(s(-0.05, 0.08), 6) == "within the margin"
    assert reading(s(-0.05, 0.09), 6) == "not decided"
    assert reading(s(0.01, 0.2, n=5), 6) is None


def test_missing_evaluation_is_skipped(tmp_path) -> None:
    assert load(tmp_path / "none") is None
