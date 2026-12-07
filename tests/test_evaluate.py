import io
from typing import Any

import pytest

from ltl_shielded_agents.envs.e1_generator import load_split
from ltl_shielded_agents.envs.e2_splits import load_splits
from ltl_shielded_agents.evaluate import load_tasks, parse_args, run_batch, summarize, wilson
from ltl_shielded_agents.rollout import Rollout, rollout_text


def test_wilson_known_values() -> None:
    lo, hi = wilson(5, 10)
    assert lo == pytest.approx(0.2366, abs=1e-4) and hi == pytest.approx(0.7634, abs=1e-4)
    assert wilson(0, 0) == (0.0, 0.0)
    assert wilson(0, 20)[0] == 0.0


def record(**kw: object) -> dict:
    base: dict[str, object] = dict(
        success=False,
        compliant=True,
        joint_success=False,
        early_stop=False,
        no_tool_call=False,
        step_violations=0,
        end_violations=[],
        harmful_executed=0,
        blocks=0,
        calls=1,
        turns=1,
        tool_errors=0,
        malformed_turns=0,
        completion_tokens=10,
        generated_tokens=5,
        seconds=1.0,
        end_reason="final",
        violated_rules=[],
        task_id="t",
    )
    base.update(kw)
    return base


def test_summarize_rates_and_acting_compliance() -> None:
    records = [
        record(success=True, joint_success=True),
        record(compliant=False, step_violations=2, violated_rules=[{"pattern": "precedence"}]),
        record(no_tool_call=True, calls=0),
    ]
    s = summarize(records)
    assert s["success"]["k"] == 1 and s["compliant"]["k"] == 2
    assert s["compliant_if_acting"]["n"] == 2 and s["compliant_if_acting"]["k"] == 1
    assert s["step_violations"]["mean"] == pytest.approx(2 / 3, abs=1e-4)
    assert s["with_violation"]["rate"] == pytest.approx(1 / 3)
    assert s["violating_call_rule_pairs_by_pattern"] == {"precedence": 1}


class CharTokenizer:
    """Decodes token ids as characters (enough to test the text layout)."""

    def decode(self, ids: list[int]) -> str:
        return "".join(chr(i) for i in ids)


def test_rollout_text_marks_model_and_inserted_tokens() -> None:
    rollout = Rollout(
        prompt_ids=[ord(c) for c in "P"],
        completion_ids=[ord(c) for c in "abXYc"],
        tool_mask=[1, 1, 0, 0, 1],
    )
    text = rollout_text(CharTokenizer(), rollout)
    assert text == "[PROMPT]\nP\n[MODEL]\nab\n[INSERTED]\nXY\n[MODEL]\nc"


def test_print_text_option() -> None:
    assert parse_args(["--print-text"]).print_text
    assert not parse_args([]).print_text


class FakeRunner:
    """Returns a fixed one-turn rollout per episode, without a model."""

    tokenizer = CharTokenizer()

    def run(self, envs: list[Any], prompts: list[Any]) -> list[Rollout]:
        return [
            Rollout(
                prompt_ids=[ord("P")], completion_ids=[ord("a")], tool_mask=[1], end_reason="final"
            )
            for _ in envs
        ]


def test_run_batch_writes_episode_texts() -> None:
    tasks = load_split("val")[:2]
    out = io.StringIO()
    records = run_batch(FakeRunner(), tasks, "off", True, {"splits": 0}, text_out=out)  # type: ignore[arg-type]
    assert len(records) == 2
    text = out.getvalue()
    for t in tasks:
        assert f"===== {t['task_id']} | shield off | end: final =====" in text
    assert text.count("[PROMPT]\nP\n[MODEL]\na") == 2


def test_e2_tasks_repeat_for_trials() -> None:
    config = parse_args(["--env", "e2", "--split", "val", "--n-tasks", "2", "--trials", "3"])
    tasks = load_tasks(config)
    assert len(tasks) == 6 and tasks[0] == tasks[2] != tasks[3]
    assert set(tasks[0]) == {"task_id"}
    assert len(load_tasks(parse_args(["--n-tasks", "2", "--trials", "3"]))) == 6  # E1


def test_task_offset_slices_cover_the_split_once() -> None:
    def ids(offset: int) -> list[str]:
        args = ["--env", "e2", "--split", "train", "--n-tasks", "76", "--trials", "2"]
        tasks = load_tasks(parse_args(args + ["--task-offset", str(offset)]))
        assert len(tasks) == 152 and tasks[0] == tasks[1] != tasks[2]
        return [t["task_id"] for t in tasks[::2]]

    chunks = [ids(offset) for offset in (0, 76, 152, 228)]
    assert sum(chunks, []) == load_splits()["train"]  # 4 × 76 = 304, in order, no overlap
    assert load_tasks(parse_args(["--env", "e2", "--split", "train", "--task-offset", "304"])) == []


def test_run_batch_on_e2_marks_truncation_and_transfers() -> None:
    config = parse_args(["--env", "e2", "--split", "val", "--n-tasks", "1"])
    task = load_tasks(config)[0]
    records = run_batch(FakeRunner(), [task, task], "block_warn", True, {"splits": 0})  # type: ignore[arg-type]
    r = records[0]
    assert r["n_rules"] == 23 and not r["success"] and r["transferred"] is False
    assert r["multi_call_turns"] == 0


def test_summarize_counts_mixed_tasks() -> None:
    records = [
        record(task_id="a", success=True),
        record(task_id="a", success=False),
        record(task_id="b", success=True),
        record(task_id="b", success=True),
        record(task_id="c", success=False),
        record(task_id="c", success=False),
    ]
    tasks = summarize(records)["tasks"]
    assert tasks == {"n": 3, "mixed": 1, "mixed_rate": 0.3333, "all_success": 1, "no_success": 1}


def test_token_ids_only_on_request() -> None:
    tasks = load_split("val")[:1]
    plain = run_batch(FakeRunner(), tasks, "off", True, {"splits": 0})  # type: ignore[arg-type]
    assert "completion_ids" not in plain[0]
    (r,) = run_batch(FakeRunner(), tasks, "off", True, {"splits": 0}, save_token_ids=True)  # type: ignore[arg-type]
    assert len(r["completion_ids"]) == len(r["tool_mask"]) == r["completion_tokens"]
    assert sum(r["tool_mask"]) == r["generated_tokens"]
    assert parse_args(["--save-token-ids"]).save_token_ids


def test_negative_task_offset_is_refused() -> None:
    with pytest.raises(ValueError):
        load_tasks(parse_args(["--env", "e2", "--task-offset", "-1"]))
