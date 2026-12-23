"""Tests of `scripts/plots/b6_refuel.py`: only calls that ran are counted."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts" / "plots"))

from b6_refuel import count, ran_text  # noqa: E402  (after the path of the scripts)

TASK = "[mms_issue]data_usage_exceeded[PERSONA:None]"
USAGE = '{"data_used_gb": "15.1", "data_limit_gb": "15.0"}'


def call(name: str) -> str:
    """A model turn with one tool call.

    :param name: The tool.
    :returns: The segment of the text log.
    """
    return f'[MODEL]\n<tool_call>\n{{"name": "{name}", "arguments": {{}}}}\n</tool_call>\n'


def episode(end: str, last: str = "refuel_data") -> str:
    """An episode that reads the usage and then ends with a call that has no result.

    :param end: The end reason in the header.
    :param last: The tool of the last call.
    :returns: The text of the episode, header line first.
    """
    head = f"===== {TASK} | shield off | end: {end} ====="
    result = f"[INSERTED]\n<tool_response>\n{USAGE}\n</tool_response>\n"
    return f"{head}\n[PROMPT]\nticket\n{call('get_data_usage')}{result}{call(last)}"


def test_last_turn_at_the_round_limit_is_not_counted() -> None:
    out = count([episode("max_turns")])
    assert (out["episodes"], out["get_data_usage"], out["over_limit"]) == (1, 1, 1)
    assert (out["refuel"], out["refuel_over_limit"]) == (0, 0)
    assert out["after_get_data_usage"] == {"(end)": 1}


def test_last_turn_at_the_token_limit_is_counted() -> None:
    out = count([episode("length")])
    assert (out["refuel"], out["refuel_over_limit"]) == (1, 1)
    assert out["after_get_data_usage"] == {"refuel_data": 1}


def test_training_header_and_other_ends() -> None:
    body = episode("max_turns").split("\n", 1)[1]
    head = f"===== step 3 | {TASK} | shield block_warn | end: max_turns | reward 0.000 ====="
    assert count([f"{head}\n{body}"])["refuel"] == 0
    final = episode("final")
    assert ran_text(final) == final and count([final])["refuel"] == 1
