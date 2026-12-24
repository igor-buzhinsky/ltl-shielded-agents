"""Tests of `scripts/plots/e1_final_answer.py`: joint success under the two success rules."""

import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts" / "plots"))

from e1_final_answer import joint_rate, results  # noqa: E402  (after the path of the scripts)


def rows(final: int, limit: int, failed: int) -> list[dict]:
    """Episode records of one run.

    :param final: Joint successes that ended with a final answer.
    :param limit: Joint successes that ended at the round limit.
    :param failed: Episodes without joint success.
    :returns: The records.
    """
    return (
        [{"joint_success": True, "end_reason": "final"}] * final
        + [{"joint_success": True, "end_reason": "max_turns"}] * limit
        + [{"joint_success": False, "end_reason": "final"}] * failed
    )


def test_joint_rate_leaves_out_episodes_at_a_limit_only_when_asked() -> None:
    records = rows(final=2, limit=1, failed=1)
    assert joint_rate(records, need_final=False) == 0.75
    assert joint_rate(records, need_final=True) == 0.5


def test_differences_and_share() -> None:
    # Seed 0 ends its episodes; in seed 1 the free-block agent always runs into the limit.
    cost = {"off": [rows(7, 0, 3), rows(7, 0, 3)], "on": [rows(8, 0, 2), rows(8, 0, 2)]}
    free = {"off": [rows(4, 0, 6), rows(0, 4, 6)], "on": [rows(8, 0, 2), rows(0, 8, 2)]}
    episodes = {"free": free, "cost": cost, "kept": free, "cut": cost}
    state = results(episodes, need_final=False)
    # Every difference is written so that the finding makes it positive.
    for difference in state["differences"].values():
        assert difference["per_seed"] == pytest.approx([0.3, 0.3])
    assert state["share_removed"] == pytest.approx([0.75, 0.75])
    final = results(episodes, need_final=True)
    assert final["differences"]["finding2_gap"]["per_seed"] == pytest.approx([0.3, -0.1])
    assert final["differences"]["finding2_gap"]["positive"] == 1
    assert final["differences"]["finding2_joint_off"]["per_seed"] == pytest.approx([0.3, 0.7])
    assert final["share_removed"] == [pytest.approx(0.75), None]
    assert final["share_of_means"] == pytest.approx(0.5)
