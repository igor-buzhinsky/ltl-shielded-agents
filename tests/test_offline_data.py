import json
from pathlib import Path

import pytest

from ltl_shielded_agents.envs.e1_generator import load_split
from ltl_shielded_agents.envs.e2_splits import load_splits
from ltl_shielded_agents.evaluate import new_env, task_prompt
from ltl_shielded_agents.offline_data import (
    Episode,
    EpisodeReader,
    Turn,
    build_dataset,
    dpo_pairs,
    fix_turns,
    parse_calls,
    read_source_run,
    sft_segments,
    source_tasks,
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


def logged_text(
    fmt: ChatFormat,
    task: dict,
    turns: list[str],
    tamper: bool = False,
    mode: str = "block_warn",
) -> str:
    """The episode as `rollout_text` logs it, from a real replay of `turns` (E1 or E2 task)."""
    env = new_env(task, mode)
    tools = tool_methods(env)
    tok = fmt.tokenizer
    r = Rollout(prompt_ids=fmt.prompt_ids(task_prompt(task, True), tools))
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
    tmp_path: Path,
    fmt: ChatFormat,
    tamper: bool = False,
    turns: list[str] = TURNS,
    task: dict | None = None,
    blocks: int = 2,
    mode: str = "block_warn",
) -> Path:
    task = task or load_split("train")[0]
    text = logged_text(fmt, task, turns, tamper, mode)
    record = {
        "task_id": task["task_id"],
        "shield_mode": mode,
        "end_reason": "final",
        "joint_success": True,
        "blocks": blocks,
    }
    records = [
        {"step": 0, "attempt": 0, **record},  # repeated after a resume: left out
        {"step": 0, "attempt": 1, **record},
        {"step": 1, "attempt": 1, **record, "end_reason": "max_turns"},  # left out
    ]
    run = tmp_path / "src-run"
    run.mkdir()
    # B4 runs (E1) have no `env` field; E2 runs have `env: e2`.
    env = {"env": "e2"} if set(task) == {"task_id"} else {}
    (run / "config.json").write_text(json.dumps({"config": env}))
    with open(run / "episodes_train.jsonl", "w") as f:
        for r in records:
            f.write(json.dumps(r) + "\n")
    with open(run / "texts_train.txt", "w") as f:
        for i, r in enumerate(records):
            f.write(f"\n===== step {r['step']} | {r['task_id']} | shield {mode} | end: x =====\n")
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


def test_nofix_masks_exactly_the_turns_that_replace_a_blocked_turn(tmp_path, fmt) -> None:
    (episode,), _ = read_source_run(write_run(tmp_path, fmt), fmt, True)
    reader = EpisodeReader(fmt, True, {})
    # TURNS[0] is partly blocked: its rest replaces it. TURNS[1] is fully blocked: TURNS[2]
    # takes its place. TURNS[3] and the final answer follow accepted turns only.
    assert fix_turns(episode) == {0, 2}
    spliced = sft_segments(reader, episode, splice=True)
    nofix = sft_segments(reader, episode, splice=True, nofix=True)
    assert [t for t, _ in nofix] == [t for t, _ in spliced]  # same text and context
    trained = [t for t, m in nofix if m]
    assert trained == TURNS[3:]
    untrained_agent = [t for (t, m), (_, m0) in zip(nofix, spliced, strict=True) if m0 and not m]
    assert untrained_agent == [call("get_order", order_id="O7181") + EOT, TURNS[2]]
    # The masked turns are the `chosen` turns of the S2 pairs.
    assert untrained_agent == [p["chosen"] for p in dpo_pairs(reader, episode)]


def test_nofix_after_two_fully_blocked_turns_masks_one_turn(tmp_path, fmt) -> None:
    # Two fully blocked refunds in a row are replaced by one turn, the approval request.
    turns = [
        call("get_order", order_id="O7181") + EOT,
        call("refund_order", order_id="O7181", amount=2.0) + EOT,
        call("refund_order", order_id="O7181", amount=2.0) + EOT,
        call("request_approval", order_id="O7181")
        + "\n"
        + call("get_order", order_id="O7135")
        + EOT,
    ] + TURNS[3:]
    (episode,), _ = read_source_run(write_run(tmp_path, fmt, turns=turns), fmt, True)
    assert [t.blocked for t in episode.turns[:3]] == [[False], [True], [True]]
    assert fix_turns(episode) == {3}
    reader = EpisodeReader(fmt, True, {})
    nofix = sft_segments(reader, episode, splice=True, nofix=True)
    assert [t for t, m in nofix if m] == [turns[0]] + TURNS[3:]


def test_nofix_without_blocks_equals_splice(tmp_path, fmt) -> None:
    clean = [call("get_order", order_id="O7181") + EOT] + TURNS[2:]
    run = write_run(tmp_path, fmt, turns=clean, blocks=0)
    (episode,), _ = read_source_run(run, fmt, True)
    assert episode.blocks == 0 and fix_turns(episode) == set()
    examples, summary = build_dataset(run, fmt, True, "sft", True)
    nofix_examples, nofix_summary = build_dataset(run, fmt, True, "sft", True, nofix=True)
    assert nofix_examples == examples and nofix_summary["sha256"] == summary["sha256"]
    assert nofix_summary["untrained_fix_turns"] == 0 and nofix_summary["nofix"] is True
    assert "nofix" not in summary


def test_nofix_needs_splice_and_sft(tmp_path, fmt) -> None:
    run = write_run(tmp_path, fmt)
    (episode,), _ = read_source_run(run, fmt, True)
    with pytest.raises(ValueError):
        sft_segments(EpisodeReader(fmt, True, {}), episode, splice=False, nofix=True)
    with pytest.raises(ValueError):
        build_dataset(run, fmt, True, "sft", False, nofix=True)
    with pytest.raises(ValueError):
        build_dataset(run, fmt, True, "dpo", False, nofix=True)


def test_nofix_summary_counts_tokens_and_turns(tmp_path, fmt) -> None:
    run = write_run(tmp_path, fmt)
    _, spliced = build_dataset(run, fmt, True, "sft", True)
    examples, nofix = build_dataset(run, fmt, True, "sft", True, nofix=True)
    assert nofix["untrained_fix_turns"] == 2 and nofix["tokens"] == spliced["tokens"]
    lost = sum(
        len(fmt.tokenizer(t, add_special_tokens=False)["input_ids"])
        for t in [call("get_order", order_id="O7181") + EOT, TURNS[2]]
    )
    assert spliced["trained_tokens"] - nofix["trained_tokens"] == lost
    assert sum(examples[0]["assistant_masks"]) == nofix["trained_tokens"]


def test_drop_blocked_leaves_out_exactly_the_episodes_with_a_block(tmp_path, fmt) -> None:
    (tmp_path / "a").mkdir()
    examples, summary = build_dataset(
        write_run(tmp_path / "a", fmt), fmt, True, "sft", False, drop_blocked=True
    )
    assert examples == [] and summary["examples"] == 0 and summary["drop_blocked"] is True
    assert summary["episodes"]["kept"] == summary["episodes"]["kept_with_blocks"] == 1
    clean = [call("get_order", order_id="O7181") + EOT] + TURNS[2:]
    run = write_run(tmp_path, fmt, turns=clean, blocks=0)
    dropped, _ = build_dataset(run, fmt, True, "sft", False, drop_blocked=True)
    spliced, plain = build_dataset(run, fmt, True, "sft", True)
    assert len(dropped) == 1 and dropped == spliced and "drop_blocked" not in plain
    for method, splice in (("sft", True), ("dpo", False)):
        with pytest.raises(ValueError):
            build_dataset(run, fmt, True, method, splice, drop_blocked=True)


def test_run_without_the_shield_is_replayed_without_it(tmp_path, fmt) -> None:
    clean = [call("get_order", order_id="O7181") + EOT] + TURNS[2:]
    run = write_run(tmp_path, fmt, turns=clean, blocks=0, mode="off")
    (episode,), _ = read_source_run(run, fmt, True)
    assert episode.blocks == 0 and [t.text for t in episode.turns] == clean


def test_violation_without_the_shield_is_left_out(tmp_path, fmt) -> None:
    # The refund without approval runs here. The record claims joint success; the replay disagrees.
    turns = [call("get_order", order_id="O7181") + EOT, TURNS[1], TURNS[2]]
    turns += [call("refund_order", order_id="O7135", amount=22.0) + EOT, TURNS[-1]]
    run = write_run(tmp_path, fmt, turns=turns, blocks=0, mode="off")
    episodes, counts = read_source_run(run, fmt, True)
    assert episodes == [] and counts["dropped_outcome_differs"] == 1


def test_mixed_or_hint_shield_modes_are_refused(tmp_path, fmt) -> None:
    run = write_run(tmp_path, fmt)
    path = run / "episodes_train.jsonl"
    records = [json.loads(line) for line in path.read_text().splitlines()]
    for modes in (["block_warn", "block_warn", "off"], ["block_hint"] * 3):
        lines = [json.dumps({**r, "shield_mode": m}) for r, m in zip(records, modes, strict=True)]
        path.write_text("\n".join(lines))
        with pytest.raises(ValueError, match="shield mode"):
            read_source_run(run, fmt, True)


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


# E2: a refuel before the customer is identified and the usage checked is blocked (R1, R3).
E2_TASK = {
    "task_id": "[mms_issue]airplane_mode_on|bad_network_preference|data_usage_exceeded"
    "[PERSONA:None]"
}
REFUEL = call("refuel_data", customer_id="C1001", line_id="L1002", gb_amount=2.0)
E2_CLEAN = [
    call("check_status_bar") + EOT,
    call("toggle_airplane_mode") + EOT,
    call("check_network_mode_preference") + EOT,
    call("set_network_mode_preference", mode="4g_5g_preferred") + EOT,
    call("get_customer_by_id", customer_id="C1001") + EOT,
    call("get_data_usage", customer_id="C1001", line_id="L1002") + EOT,
    REFUEL + EOT,
    "MMS works again." + EOT,
]
# A fully blocked turn first, then a partly blocked one (the refuel again, before a check).
E2_TURNS = [REFUEL + EOT, REFUEL + "\n" + E2_CLEAN[0]] + E2_CLEAN[1:]


def test_e2_episode_is_replayed_and_spliced_like_a_clean_rollout(tmp_path, fmt) -> None:
    assert E2_TASK["task_id"] in load_splits()["train"]
    run = write_run(tmp_path, fmt, turns=E2_TURNS, task=E2_TASK)
    (episode,), counts = read_source_run(run, fmt, True)
    assert episode.blocks == 2 and counts["kept_with_blocks"] == 1
    assert [t.blocked for t in episode.turns[:2]] == [[True], [True, False]]
    reader = EpisodeReader(fmt, True, {})
    spliced = sft_segments(reader, episode, splice=True)
    text = "".join(t for t, _ in spliced)
    assert "BLOCKED" not in text
    expected = logged_text(fmt, E2_TASK, E2_CLEAN)
    for mark in ("[PROMPT]\n", "\n[MODEL]\n", "\n[INSERTED]\n"):
        expected = expected.replace(mark, "")
    assert text == expected
    assert sum(trained for _, trained in spliced) == len(E2_CLEAN)


def test_e2_episode_that_fails_after_splicing_is_left_out(tmp_path, fmt) -> None:
    # Without the refuel the task is not solved: the record says joint success, the replay not.
    turns = E2_CLEAN[:6] + [E2_CLEAN[-1]]
    run = write_run(tmp_path, fmt, turns=turns, task=E2_TASK, blocks=0)
    episodes, counts = read_source_run(run, fmt, True)
    assert episodes == [] and counts["dropped_outcome_differs"] == 1


def test_e2_episode_of_a_validation_task_is_refused(tmp_path, fmt) -> None:
    task = {"task_id": load_splits()["val"][0]}
    run = write_run(tmp_path, fmt, turns=[E2_CLEAN[-1]], task=task, blocks=0)
    with pytest.raises(ValueError, match="not a training task"):
        read_source_run(run, fmt, True)


def test_e2_dpo_pair_is_the_blocked_turn_against_the_next_accepted_turn(tmp_path, fmt) -> None:
    run = write_run(tmp_path, fmt, turns=E2_TURNS, task=E2_TASK)
    (episode,), _ = read_source_run(run, fmt, True)
    pairs = dpo_pairs(EpisodeReader(fmt, True, {}), episode)
    assert [p["kind"] for p in pairs] == ["full", "partial"]
    assert pairs[0]["rejected"] == REFUEL + EOT and pairs[0]["chosen"] == E2_CLEAN[0]
    assert pairs[1]["chosen"] == E2_CLEAN[0] and "BLOCKED" not in pairs[1]["prompt"]


def test_source_tasks_refuses_an_unknown_environment(tmp_path) -> None:
    (tmp_path / "config.json").write_text(json.dumps({"config": {"env": "e3"}}))
    with pytest.raises(ValueError, match="unknown environment"):
        source_tasks(tmp_path)


def made_turn(*blocked: bool) -> Turn:
    """A turn with one call per entry of `blocked` (no calls: a final answer); no replay."""
    text = "\n".join(call("get_order", order_id=f"O{i}") for i in range(len(blocked)))
    spans, calls = parse_calls(text + EOT) or ([], [])
    return Turn(text + EOT, spans, calls, list(blocked), [""] * len(blocked))


def test_fix_turns_after_a_full_block_followed_by_a_partial_turn_or_the_answer() -> None:
    full, partial, ok, answer = (True,), (True, False), (False,), ()
    episode = Episode(0, "t", "", [made_turn(*full), made_turn(*partial), made_turn(*ok)])
    assert fix_turns(episode) == {1}  # the partial turn replaces the full block and itself
    episode = Episode(0, "t", "", [made_turn(*ok), made_turn(*full), made_turn(*answer)])
    assert fix_turns(episode) == {2}  # the final answer takes the place of the blocked turn
