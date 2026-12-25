"""Tests of the robustness table of `scripts/plots/paper_e1.py`, on made-up data."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts" / "plots"))

from paper_e1 import robust_table, step_rule_gaps  # noqa: E402  (after the path of the scripts)


def per_seed(values: list[float]) -> dict:
    """A measure in the layout of `b7_frame.json`.

    :param values: One value per seed.
    :returns: The entry.
    """
    return {"per_seed": {str(k): v for k, v in enumerate(values)}}


def seed(off: float, on: float) -> dict:
    """A seed entry in the layout of `b7_data.json`.

    :param off: Success on the step rules without the shield.
    :param on: The same with the shield.
    :returns: The entry.
    """
    return {"test": {"off": {"step_joint": off}, "block_warn": {"step_joint": on}}}


def test_step_rule_gaps_are_on_minus_off() -> None:
    assert step_rule_gaps([seed(0.25, 0.75), seed(0.5, 0.5)]) == [0.5, 0.0]


def test_robust_table_rows() -> None:
    frame = {
        "test": {
            "P1": per_seed([0.1, 0.1, 0.1, 0.2, 0.2, 0.8]),
            "gap A2 minus gap A3": per_seed([0.3, 0.3, 0.3, 0.3, 0.3, -0.3]),
            "gap S1-keep": per_seed([0.4] * 6),
            "gap S1-splice": per_seed([0.1] * 6),
            "gap A2": per_seed([0.3] * 6),
            "gap A3": per_seed([0.2] * 6),
        }
    }
    gaps = {"S1-keep": 0.75, "S1-splice": 0.5, "A2": 1.0, "A3": 0.25}
    b7 = {
        "methods": {
            m: {"seeds": {str(k): seed(0.0, gap) for k in range(6)}} for m, gap in gaps.items()
        }
    }
    final = {
        "final_answer_required": {
            "differences": {
                "finding1_gap": {"per_seed": [0.1] * 6},
                "finding2_gap": {"per_seed": [0.0] * 6},
            }
        }
    }
    rows = robust_table(frame, b7, final, {"joint_success": {"gap": 0.3}}).splitlines()
    cells = {row.split(" & ")[0]: row.removesuffix(r" \\").split(" & ")[1:] for row in rows}
    assert cells["Seeds~3--5 alone"][0].startswith("0.400 ")
    assert cells["Without seed~5"][:2] == ["0.140 [0.072, 0.208]", "5/5"]
    assert cells["All rules, six seeds"][3:] == ["5/6", "in advance"]
    assert cells["Step rules only"][0].startswith("0.250 ")
    assert cells["Step rules only"][2].startswith("0.750 ")
    assert cells["Final answer required"][3] == "0/6"
    # The first method of each finding in one row, the second in the next, minus 0.3.
    assert cells["Blocks kept; free blocks"][0].startswith("0.100 ")
    assert cells["Blocks kept; free blocks"][3] == "0/6"
    assert cells["Blocks cut; block cost"][0].startswith("$-$0.200 ")
    assert cells["Blocks cut; block cost"][2].startswith("$-$0.100 ")
