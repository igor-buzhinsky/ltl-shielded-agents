"""Tests of the text handling in `refuel_probe` (no model)."""

from pathlib import Path

from ltl_shielded_agents.refuel_probe import (
    HEADER,
    decision_point,
    model_input,
    split_turns,
    train_texts,
    turn_points,
    variants,
)

PROMPT = (
    '<|im_start|>system\nTools: <tool_call>\n{"name": <function-name>}\n</tool_call><|im_end|>\n'
)


def turn(name: str, answer: str) -> tuple[str, str]:
    """One agent turn as the model wrote it and as the loop inserted the rest."""
    call = f'<tool_call>\n{{"name": "{name}", "arguments": {{}}}}\n</tool_call><|im_end|>'
    rest = f"\n<|im_start|>user\n<tool_response>\n{answer}\n</tool_response><|im_end|>\n{HEADER}"
    return call, rest


def episode(
    usage: str = '"data_used_gb": "15.1", "data_limit_gb": "15.0"', after: str = "refuel_data"
) -> str:
    """An episode text with markers: lookup, check, get_data_usage, then `after`."""
    parts = [
        "===== step 3 | [mms_issue]a|data_usage_exceeded[PERSONA:None] | x =====",
        "[PROMPT]\n" + PROMPT + HEADER,
    ]
    for name, answer in [
        ("get_customer_by_phone", "{}"),
        ("can_send_mms", "no"),
        ("get_data_usage", "{" + usage + "}"),
    ]:
        call, rest = turn(name, answer)
        parts += ["[MODEL]\n" + call, "[INSERTED]\n" + rest]
    call, _ = turn(after, "ok")
    parts.append("[MODEL]\n" + call)
    return "\n".join(parts)


def test_model_input_removes_markers() -> None:
    text = model_input(episode())
    assert "[MODEL]" not in text and "[INSERTED]" not in text and "[PROMPT]" not in text
    assert text.startswith(PROMPT + HEADER + "<tool_call>")


def test_decision_point_cuts_after_the_reading() -> None:
    point = decision_point(model_input(episode(after="can_send_mms")))
    assert point is not None
    prefix, actual = point
    assert actual == "can_send_mms"
    assert prefix.endswith("</tool_response><|im_end|>\n" + HEADER)
    assert prefix.count("get_data_usage") == 1


def test_decision_point_needs_usage_above_limit() -> None:
    text = model_input(episode(usage='"data_used_gb": "3.2", "data_limit_gb": "15.0"'))
    assert decision_point(text) is None


def test_split_turns_and_variants() -> None:
    point = decision_point(model_input(episode()))
    assert point is not None
    prefix = point[0]
    prompt, turns = split_turns(prefix)
    assert prompt == PROMPT + HEADER
    assert prompt + "".join(turns) == prefix
    assert [t.split('"')[3] for t in turns] == [
        "get_customer_by_phone",
        "can_send_mms",
        "get_data_usage",
    ]
    out = dict(variants(prefix, [0, 1, 4]))
    assert set(out) == {"drop 0 get_customer_by_phone", "drop 1 can_send_mms", "last 0", "last 1"}
    assert "can_send_mms" not in out["drop 1 can_send_mms"]
    assert out["last 0"] == prompt + turns[-1]
    for v in out.values():
        assert v.endswith(HEADER) and "get_data_usage" in v


def test_train_texts_keep_the_last_attempt(tmp_path: Path) -> None:
    first = "\n===== step 0 | t | a\nA0\n===== step 1 | t | a\nA1"
    second = "\n##### resumed from x\n===== step 1 | t | b\nB1\n===== step 2 | t | b\nB2"
    path = tmp_path / "texts_train.txt"
    path.write_text(first + second)
    texts = train_texts(path, 1)
    assert [t.split("\n")[1] for t in texts] == ["B1", "B2"]


def test_turn_points() -> None:
    text = model_input(episode(after="can_send_mms"))
    points = turn_points(text, 1)
    assert [name for _, name in points] == ["can_send_mms", "get_data_usage", "can_send_mms"]
    for prefix, _ in points:
        assert prefix.endswith(HEADER) and text.startswith(prefix)
