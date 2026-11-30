import json
from pathlib import Path

import pytest
from transformers import AutoTokenizer

from ltl_shielded_agents.envs.e1 import E1Environment
from ltl_shielded_agents.envs.e1_generator import build_prompt, load_split
from ltl_shielded_agents.offline_data import (
    EpisodeReader,
    Turn,
    build_dataset,
    dpo_pairs,
    parse_calls,
    read_source_run,
    sft_segments,
    tokenize_segments,
)
from ltl_shielded_agents.rollout import ChatFormat, Rollout, rollout_text, run_tool_calls
from ltl_shielded_agents.shield.wrapper import tool_methods

EOT = "<|im_end|>"


def call(name: str, **arguments: object) -> str:
    return "<tool_call>\n" + json.dumps({"name": name, "arguments": arguments}) + "\n</tool_call>"


# train-0000: refunds for O7181 (price 205, needs approval) and O7135; rules lookup_first,
# approval_high_value, no_order_list, no_verify, approval_only_high_value.
TURNS = [
    call("refund_order", order_id="O7181", amount=2.0)
    + "\n"
    + call("get_order", order_id="O7181")
    + EOT,  # first call blocked (no lookup, no approval), second runs: a partial block
    call("refund_order", order_id="O7181", amount=2.0) + EOT,  # blocked (no approval): full
    call("request_approval", order_id="O7181") + "\n" + call("get_order", order_id="O7135") + EOT,
    call("refund_order", order_id="O7181", amount=2.0)
    + "\n"
    + call("refund_order", order_id="O7135", amount=22.0)
    + EOT,
    "Both refunds are done." + EOT,
]


@pytest.fixture(scope="module")
def fmt() -> ChatFormat:
    try:
        tokenizer = AutoTokenizer.from_pretrained("Qwen/Qwen3-0.6B", local_files_only=True)
    except OSError:
        pytest.skip("Qwen3 tokenizer not in the local cache")
    return ChatFormat(tokenizer)


def logged_text(fmt: ChatFormat, task: dict, turns: list[str], tamper: bool = False) -> str:
    """The episode as `rollout_text` logs it, from a real replay of `turns`."""
    env = E1Environment(shield_mode="block_warn")
    env.reset(task=json.dumps(task))
    tools = tool_methods(env)
    tok = fmt.tokenizer
    r = Rollout(prompt_ids=fmt.prompt_ids(build_prompt(task), tools))
    for text in turns:
        ids = tok(text, add_special_tokens=False)["input_ids"]
        r.completion_ids += ids
        r.tool_mask += [1] * len(ids)
        spans_calls = parse_calls(text)
        assert spans_calls is not None
        calls = spans_calls[1]
        if not calls:
            break
        messages, _ = run_tool_calls(tools, calls)
        if tamper:
            messages[-1]["content"] += "!"
        suffix = fmt.tool_suffix_ids(messages)
        r.completion_ids += suffix
        r.tool_mask += [0] * len(suffix)
    return rollout_text(tok, r)


def write_run(
    tmp_path: Path, fmt: ChatFormat, tamper: bool = False, turns: list[str] = TURNS
) -> Path:
    task = load_split("train")[0]
    text = logged_text(fmt, task, turns, tamper)
    record = {
        "task_id": task["task_id"],
        "shield_mode": "block_warn",
        "end_reason": "final",
        "joint_success": True,
        "blocks": 2,
    }
    records = [
        {"step": 0, "attempt": 0, **record},  # repeated after a resume: left out
        {"step": 0, "attempt": 1, **record},
        {"step": 1, "attempt": 1, **record, "end_reason": "max_turns"},  # left out
    ]
    run = tmp_path / "src-run"
    run.mkdir()
    with open(run / "episodes_train.jsonl", "w") as f:
        for r in records:
            f.write(json.dumps(r) + "\n")
    with open(run / "texts_train.txt", "w") as f:
        for i, r in enumerate(records):
            f.write(
                f"\n===== step {r['step']} | {r['task_id']} | shield block_warn | end: x =====\n"
            )
            f.write(text + "\n")
            if i == 0:
                f.write("\n##### resumed from runs/x/checkpoint-0\n")
    return run


def test_without_blocked_removes_blocked_calls_and_their_newlines() -> None:
    text = call("a") + "\n" + call("b") + "\n" + call("c") + EOT
    spans, calls = parse_calls(text) or ([], [])
    turn = Turn(text, spans, calls, blocked=[True, False, True], results=["", "", ""])
    assert turn.without_blocked() == call("b") + EOT
    turn.blocked = [True, True, True]
    assert turn.without_blocked() == ""


def test_read_source_run_keeps_last_attempt_of_final_joint_successes(tmp_path, fmt) -> None:
    episodes, counts = read_source_run(write_run(tmp_path, fmt), fmt, True)
    assert len(episodes) == 1 and episodes[0].step == 0 and episodes[0].blocks == 2
    assert [t.blocked for t in episodes[0].turns[:2]] == [[True, False], [True]]
    assert counts["kept"] == 1 and counts["skipped_repeated_step"] == 1
    assert counts["skipped_not_final_or_outcome"] == 1


def test_changed_tool_result_is_left_out(tmp_path, fmt) -> None:
    episodes, counts = read_source_run(write_run(tmp_path, fmt, tamper=True), fmt, True)
    assert episodes == [] and counts["dropped_results_differ"] == 1


def test_agent_text_about_a_block_is_left_out(tmp_path, fmt) -> None:
    turns = TURNS[:-1] + ["Both refunds are done; Rule R2 stopped one call." + EOT]
    episodes, counts = read_source_run(write_run(tmp_path, fmt, turns=turns), fmt, True)
    assert episodes == [] and counts["dropped_mentions_block"] == 1


def test_spliced_sft_example_has_no_blocks_and_matches_a_clean_rollout(tmp_path, fmt) -> None:
    (episode,), _ = read_source_run(write_run(tmp_path, fmt), fmt, True)
    reader = EpisodeReader(fmt, True, {})
    spliced = sft_segments(reader, episode, splice=True)
    text = "".join(t for t, _ in spliced)
    assert "BLOCKED" not in text
    # The spliced episode is the rollout of the agent that never made the blocked calls.
    clean = [call("get_order", order_id="O7181") + EOT] + TURNS[2:]
    expected = logged_text(fmt, load_split("train")[0], clean)
    expected = expected.replace("[PROMPT]\n", "").replace("\n[MODEL]\n", "")
    assert text == expected.replace("\n[INSERTED]\n", "")
    assert sum(trained for _, trained in spliced) == 4  # four agent turns, all trained

    kept = sft_segments(reader, episode, splice=False)
    assert "BLOCKED" in "".join(t for t, _ in kept)
    assert [trained for t, trained in kept if t in TURNS] == [False, False, True, True, True]
    ids = tokenize_segments(fmt.tokenizer, kept)
    assert len(ids["input_ids"]) == len(ids["assistant_masks"])


def test_dpo_pairs(tmp_path, fmt) -> None:
    (episode,), _ = read_source_run(write_run(tmp_path, fmt), fmt, True)
    pairs = dpo_pairs(EpisodeReader(fmt, True, {}), episode)
    assert [p["kind"] for p in pairs] == ["partial", "full"]
    first, second = pairs
    assert first["prompt"] == episode.prompt
    assert first["rejected"] == TURNS[0]
    assert first["chosen"] == call("get_order", order_id="O7181") + EOT
    # The second blocked turn is answered by the next accepted turn, after the spliced context.
    assert second["prompt"].startswith(episode.prompt + first["chosen"])
    assert "BLOCKED" not in second["prompt"]
    assert second["rejected"] == TURNS[1] and second["chosen"] == TURNS[2]


def test_build_dataset_summary(tmp_path, fmt) -> None:
    run = write_run(tmp_path, fmt)
    examples, summary = build_dataset(run, fmt, True, "dpo", False)
    assert summary["examples"] == 2 and summary["pairs_partial"] == 1
    _, again = build_dataset(run, fmt, True, "dpo", False)
    assert again["sha256"] == summary["sha256"]
    with pytest.raises(ValueError):
        build_dataset(run, fmt, True, "ppo", False)


def test_keep_rule_step_ignores_the_end_rule(fmt) -> None:
    end_rule_broken = {"joint_success": False, "success": True, "step_violations": 0}
    assert not EpisodeReader(fmt, True, {}, keep="joint").good(end_rule_broken)
    assert EpisodeReader(fmt, True, {}, keep="step").good(end_rule_broken)
    step_broken = {"joint_success": False, "success": True, "step_violations": 1}
    assert not EpisodeReader(fmt, True, {}, keep="step").good(step_broken)
    with pytest.raises(ValueError):
        EpisodeReader(fmt, True, {}, keep="end")


def test_source_step_range(tmp_path, fmt) -> None:
    run = write_run(tmp_path, fmt)
    episodes, _ = read_source_run(run, fmt, True, steps=(0, 0))
    assert len(episodes) == 1
    episodes, counts = read_source_run(run, fmt, True, steps=(2, 5))
    assert episodes == [] and counts["skipped_step_range"] == 2
