import contextlib
import dataclasses
import json
import os

import pytest
import torch
import transformers.training_args
from transformers import AutoTokenizer

from ltl_shielded_agents.arms import arm_settings, episode_reward, shield_mode_at
from ltl_shielded_agents.envs.e1 import E1Environment, EpisodeScore, score_episode
from ltl_shielded_agents.envs.e1_generator import load_split
from ltl_shielded_agents.envs.e2_gold import gold_calls
from ltl_shielded_agents.envs.e2_splits import load_splits
from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment, get_task
from ltl_shielded_agents.evaluate import task_prompt
from ltl_shielded_agents.rollout import ChatFormat
from ltl_shielded_agents.shield.wrapper import tool_methods
from ltl_shielded_agents.train import (
    PromptCheck,
    TrainConfig,
    adapter_info,
    check_resume,
    end_reason,
    generate_in_halves,
    grpo_config,
    main,
    next_attempt,
    parse_args,
    rule_calls,
    score_any,
    setup_trackers,
    train,
    train_rows,
    wandb_run_id,
)

EOS = {7}


@pytest.fixture
def bf16_gpu(monkeypatch: pytest.MonkeyPatch) -> None:
    """Lets `GRPOConfig(bf16=True)` be built on a machine without a GPU (CI runners).

    The configuration is only built and inspected here, never trained with, so the GPU check
    of `TrainingArguments` is not what these tests are about.
    """
    monkeypatch.setattr(transformers.training_args, "is_torch_bf16_gpu_available", lambda: True)


def score(success: bool, compliant: bool, blocks: int) -> EpisodeScore:
    return EpisodeScore(
        success=success,
        compliant=compliant,
        joint_success=success and compliant,
        step_violations=0,
        attempted_violations=0,
        end_violations=[],
        harmful_executed=0,
        blocks=blocks,
        calls=3,
    )


def test_defaults_train_arm_a0() -> None:
    config = parse_args([])
    assert not config.dry_run
    assert config.arm == "A0"


def test_options_are_parsed() -> None:
    config = parse_args(["--arm", "A3", "--block-penalty", "0.5", "--dry-run"])
    assert config.arm == "A3"
    assert config.block_penalty == 0.5
    assert config.dry_run


def test_unknown_arm_is_rejected() -> None:
    with pytest.raises(SystemExit):
        parse_args(["--arm", "A9"])


def test_arm_without_its_setting_is_rejected() -> None:
    with pytest.raises(SystemExit):
        parse_args(["--arm", "A3"])  # lambda missing
    with pytest.raises(SystemExit):
        parse_args(["--arm", "A5", "--block-penalty", "0.5"])  # anneal step missing
    with pytest.raises(SystemExit):
        parse_args(["--arm", "A5", "--anneal-step", "10"])  # lambda missing
    with pytest.raises(SystemExit):
        parse_args(["--arm", "A6"])  # lambda missing


def test_main_dry_run_prints_config(capsys: pytest.CaptureFixture[str]) -> None:
    assert main(["--run-name", "t1", "--dry-run"]) == 0
    out = capsys.readouterr().out
    config_text = out[: out.index("\n}") + 2]
    assert json.loads(config_text)["run_name"] == "t1"


@pytest.mark.parametrize(
    ("arm", "mode"),
    [
        ("A0", "off"),
        ("A1", "off"),
        ("A2", "block_warn"),
        ("A3", "block_warn"),
        ("A4", "block_hint"),
    ],
)
def test_arm_shield_modes(arm: str, mode: str) -> None:
    assert arm_settings(arm, block_penalty=0.1).shield_mode == mode


def score_v(success: bool, blocks: int, violations: int) -> EpisodeScore:
    s = score(success, compliant=violations == 0 and blocks == 0, blocks=blocks)
    return dataclasses.replace(s, step_violations=violations, attempted_violations=violations)


def test_a5_costs_lambda_per_rule_breaking_call_in_both_phases() -> None:
    a5 = arm_settings("A5", block_penalty=0.25, anneal_step=10)
    blocked = score_v(True, blocks=2, violations=0)  # shield on: the calls were blocked
    executed = score_v(True, blocks=0, violations=2)  # shield off: the same calls ran
    assert episode_reward(a5, blocked) == episode_reward(a5, executed) == pytest.approx(0.5)
    a6 = arm_settings("A6", block_penalty=0.25)
    assert a6.shield_mode == "off" and shield_mode_at(a6, 0) == "off"
    assert episode_reward(a6, executed) == pytest.approx(0.5)
    assert episode_reward(arm_settings("A0"), executed) == 1.0  # A0 ignores violations


def a5_reward_after_calls(mode: str) -> float:
    env = E1Environment(shield_mode=mode)
    task: dict = {**load_split("train")[0], "rules": ["verify_first", "no_order_list"]}
    env.reset(task=json.dumps(task))
    shipped = next(o for o, d in task["orders"].items() if d["status"] != "placed")
    # A failing call raises here; in training TRL turns the error into the tool result.
    with contextlib.suppress(ValueError):
        env.cancel_order(shipped)  # breaks verify_first and fails (not placed)
    env.get_customer_orders(task["customer_id"])  # breaks no_order_list
    with contextlib.suppress(ValueError):
        env.get_customer_orders("C0")  # breaks no_order_list and fails (unknown customer)
    return episode_reward(arm_settings("A5", block_penalty=0.5, anneal_step=1), score_episode(env))


def test_a5_reward_is_the_same_with_the_shield_on_and_off() -> None:
    # Blocked with the shield on, executed or failed with it off: three rule-breaking calls.
    on, off = a5_reward_after_calls("block_warn"), a5_reward_after_calls("off")
    assert on == pytest.approx(off)
    assert on <= -1.5 + 1.0  # three calls at 0.5 (success at most 1)


def test_anneal_step_only_for_a5() -> None:
    with pytest.raises(ValueError):
        arm_settings("A3", block_penalty=0.1, anneal_step=5)


def test_resume_refuses_changed_arm_settings(tmp_path) -> None:
    config = TrainConfig(run_name="r", runs_root=tmp_path, arm="A6", block_penalty=0.5)
    (config.run_dir / "checkpoint-1").mkdir(parents=True)
    (config.run_dir / "checkpoint-1" / "trainer_state.json").write_text("{}")
    saved = {"config": json.loads(json.dumps(dataclasses.asdict(config), default=str))}
    saved["arm"] = {**dataclasses.asdict(arm_settings("A6", block_penalty=0.5))}
    saved["arm"]["violation_penalty"] = 0.0  # as written by an older version
    saved["wandb_run_id"] = "x"
    (config.run_dir / "config.json").write_text(json.dumps(saved))
    with pytest.raises(ValueError, match="arm's settings changed"):
        train(config)


def test_rewards_per_arm() -> None:
    s = score(success=True, compliant=False, blocks=2)
    assert episode_reward(arm_settings("A0"), s) == 1.0
    assert episode_reward(arm_settings("A1", compliance_weight=2.0), s) == 1.0
    ok = score(success=True, compliant=True, blocks=0)
    assert episode_reward(arm_settings("A1", compliance_weight=2.0), ok) == 3.0
    assert episode_reward(arm_settings("A2"), s) == 1.0  # lambda = 0: blocks are free
    assert episode_reward(arm_settings("A3", block_penalty=0.25), s) == pytest.approx(0.5)
    assert episode_reward(arm_settings("A4", block_penalty=0.25), s) == pytest.approx(0.5)


def test_a5_switches_the_shield_off() -> None:
    a5 = arm_settings("A5", block_penalty=0.1, anneal_step=10)
    assert shield_mode_at(a5, 9) == "block_warn"
    assert shield_mode_at(a5, 10) == "off"
    assert shield_mode_at(arm_settings("A2"), 10_000) == "block_warn"


def test_shield_mode_property_is_not_a_tool() -> None:
    env = E1Environment(shield_mode="block_warn")
    env.shield_mode = "off"
    assert env.shield_mode == "off"
    assert "shield_mode" not in [t.__name__ for t in tool_methods(env)]


def call(name: str) -> dict:
    return {"role": "assistant", "tool_calls": [{"type": "function", "function": {"name": name}}]}


TOOL = {"role": "tool", "name": "x", "content": "ok"}
TEXT = {"role": "assistant", "content": "Done."}


def test_end_reason_final_and_length() -> None:
    assert end_reason([call("a"), TOOL, TEXT], 7, EOS, 12) == "final"
    assert end_reason([call("a"), TOOL, TEXT], 3, EOS, 12) == "length"  # no EOS: cut
    assert end_reason([call("a"), TOOL], None, EOS, 12) == "length"  # turn cut to nothing


def test_end_reason_round_limit_vs_dropped_results() -> None:
    two_rounds = [call("a"), TOOL, call("b"), TOOL, call("c")]
    assert end_reason(two_rounds, 7, EOS, 2) == "max_turns"
    # Fewer rounds than the limit: TRL dropped the results because they did not fit.
    assert end_reason(two_rounds, 7, EOS, 12) == "length"


def test_steps_split_into_micro_batches(bf16_gpu: None) -> None:
    args = grpo_config(TrainConfig(tasks_per_step=2, num_generations=8, micro_batch=4))
    assert args.gradient_accumulation_steps == 4
    with pytest.raises(ValueError):
        grpo_config(TrainConfig(tasks_per_step=1, num_generations=8, micro_batch=3))


def test_resume_allows_only_process_settings_to_change() -> None:
    saved = json.loads(json.dumps(TrainConfig().__dict__, default=str))
    check_resume(TrainConfig(max_steps=500, stop_after_minutes=30), saved)
    with pytest.raises(ValueError, match="arm"):
        check_resume(TrainConfig(arm="A2"), saved)


def test_fresh_start_over_old_episodes_is_refused(tmp_path) -> None:
    config = TrainConfig(run_name="old", runs_root=tmp_path)
    config.run_dir.mkdir(parents=True)
    (config.run_dir / "episodes_train.jsonl").write_text("{}\n")
    with pytest.raises(ValueError, match="no checkpoint"):
        train(config)


def test_generation_is_split_on_oom() -> None:
    calls = []

    def fake(rows, images, fields, n, has_tool_images=False):
        calls.append(len(rows))
        if len(rows) > 2:
            raise torch.OutOfMemoryError("too many rows")
        return [r + [9] for r in rows], None, None

    splits = [0]
    rows = [[i] for i in range(8)]
    ids, logprobs, mask = generate_in_halves(fake, rows, None, {}, 1, False, splits=splits)
    assert ids == [[i, 9] for i in range(8)]
    assert logprobs is None and mask is None
    assert splits == [3]  # 8 -> 4 + 4 -> each 4 -> 2 + 2
    assert calls == [8, 4, 2, 2, 4, 2, 2]


def test_single_row_oom_is_raised() -> None:
    def fake(rows, *args, **kwargs):
        raise torch.OutOfMemoryError("no room")

    with pytest.raises(torch.OutOfMemoryError):
        generate_in_halves(fake, [[1]], splits=[0])


def test_turn_cap_reaches_trl(bf16_gpu: None) -> None:
    args = grpo_config(TrainConfig(max_new_tokens_per_turn=300))
    assert args.generation_kwargs == {"max_new_tokens": 300}


def test_after_oom_runs_before_each_retry_and_odd_rows_split() -> None:
    state = {"checkpointing": True, "restored": 0}

    def fake(rows, *args, **kwargs):
        state["checkpointing"] = False  # as TRL's context manager leaves it after an error
        if len(rows) > 2:
            raise torch.OutOfMemoryError("too many rows")
        state["checkpointing"] = True
        return [r + [0] for r in rows], None, None

    def restore():
        state["restored"] += 1
        state["checkpointing"] = True

    ids, _, _ = generate_in_halves(fake, [[i] for i in range(5)], splits=[0], after_oom=restore)
    assert ids == [[i, 0] for i in range(5)]  # 5 -> 2 + 3 -> 3 -> 1 + 2
    assert state["restored"] == 2
    assert state["checkpointing"]


def test_turn_cap_must_fit_the_budget() -> None:
    with pytest.raises(ValueError):
        grpo_config(TrainConfig(max_new_tokens_per_turn=4096, max_completion_length=2048))


def test_wandb_id_is_new_per_start(monkeypatch, tmp_path) -> None:
    run_id = wandb_run_id("b2-0.6b-A0-s0")
    assert run_id.startswith("b2-0-6b-A0-s0-") and run_id != wandb_run_id("b2-0.6b-A0-s0")
    monkeypatch.setenv("WANDB_MODE", "offline")
    for key in (
        "WANDB_RUN_ID",
        "WANDB_NAME",
        "WANDB_RESUME",
        "WANDB_DIR",
        "TENSORBOARD_LOGGING_DIR",
    ):
        monkeypatch.setenv(key, "")  # so that monkeypatch restores what setup_trackers sets
    config = TrainConfig(run_name="b2-0.6b-A0-s0", runs_root=tmp_path, report_to="wandb")
    setup_trackers(config.run_dir, config.run_name, config.report_to, run_id)
    assert os.environ["WANDB_RUN_ID"] == run_id
    assert os.environ["WANDB_NAME"] == "b2-0.6b-A0-s0"


def test_next_attempt_is_above_logged_attempts(tmp_path) -> None:
    assert next_attempt(tmp_path) == 1
    (tmp_path / "resume_1.json").write_text("{}")
    assert next_attempt(tmp_path) == 2
    # attempt 2 logged episodes, but its resume_2.json was lost with the machine
    (tmp_path / "episodes_train.jsonl").write_text('{"attempt": 2}\n{"attem')
    assert next_attempt(tmp_path) == 3


def test_vllm_options_reach_trl(bf16_gpu: None) -> None:
    args = grpo_config(TrainConfig(use_vllm=True, vllm_gpu_memory=0.4))
    assert args.use_vllm and args.vllm_mode == "colocate"
    assert args.vllm_gpu_memory_utilization == 0.4
    assert args.generation_kwargs == {"max_tokens": 512}
    assert args.vllm_max_model_length == 8192
    assert grpo_config(TrainConfig(vllm_max_model_length=0)).vllm_max_model_length is None
    assert grpo_config(TrainConfig()).generation_kwargs == {"max_new_tokens": 512}


def test_resume_treats_new_fields_as_defaults() -> None:
    saved = json.loads(json.dumps(TrainConfig().__dict__, default=str))
    del saved["use_vllm"]  # a run started before the field existed
    check_resume(TrainConfig(), saved)
    with pytest.raises(ValueError, match="use_vllm"):
        check_resume(TrainConfig(use_vllm=True), saved)


# --- E2 and the starting adapter ----------------------------------------------------------------

E2_TASK = "[mobile_data_issue]airplane_mode_on|user_abroad_roaming_enabled_off[PERSONA:None]"


def test_e2_options_are_parsed() -> None:
    config = parse_args(["--env", "e2", "--init-adapter", "runs/x/checkpoint-3", "--arm", "A2"])
    assert (config.env, config.init_adapter) == ("e2", "runs/x/checkpoint-3")
    with pytest.raises(SystemExit):
        parse_args(["--env", "e3"])


def test_e2_rows_are_the_training_split_with_the_evaluation_prompt() -> None:
    rows = train_rows(TrainConfig(env="e2"))
    ids = [r["task_id"] for r in rows]
    assert ids == load_splits()["train"] and len(ids) == 304
    assert rows[0]["prompt"] == task_prompt({"task_id": ids[0]}, True)
    assert train_rows(TrainConfig(env="e2", rules_in_prompt=False))[0]["prompt"] == task_prompt(
        {"task_id": ids[0]}, False
    )


def test_e2_episode_at_a_limit_is_not_a_success() -> None:
    env = E2TelecomEnvironment("off")
    env.reset(task_id=E2_TASK)
    for name, args in gold_calls(get_task(E2_TASK)):
        getattr(env, name)(**args)
    assert score_any(env, "final").success
    assert not score_any(env, "max_turns").success
    assert not score_any(env, "length").success


@pytest.mark.parametrize("mode", ["off", "block_warn"])
def test_rule_calls_name_the_rule_with_and_without_the_shield(mode: str) -> None:
    env = E2TelecomEnvironment(mode)
    env.reset(task_id=E2_TASK)
    env.reseat_sim_card()  # R13: check_sim_status must come first
    env.check_sim_status()
    assert rule_calls(env) == [{"rule": "R13", "blocked": mode != "off", "failed": False}]


def write_adapter(folder, r: int = 16, alpha: int = 32) -> None:
    folder.mkdir(parents=True)
    (folder / "adapter_config.json").write_text(json.dumps({"r": r, "lora_alpha": alpha}))
    (folder / "adapter_model.safetensors").write_bytes(b"weights")


def test_adapter_info_resolves_runs_and_checks_rank(tmp_path) -> None:
    assert adapter_info(TrainConfig()) == {}
    run = tmp_path / "sft"
    write_adapter(run / "checkpoint-5")
    (run / "checkpoint-5" / "trainer_state.json").write_text("{}")
    with pytest.raises(ValueError, match="not finished"):
        adapter_info(TrainConfig(init_adapter=str(run)))
    (run / "done.json").write_text("{}")
    info = adapter_info(TrainConfig(init_adapter=str(run)))
    assert info["folder"] == str(run / "checkpoint-5") and (info["r"], info["lora_alpha"]) == (
        16,
        32,
    )
    assert len(info["sha256"]) == 64
    assert adapter_info(TrainConfig(init_adapter=str(run / "checkpoint-5"))) == info
    with pytest.raises(ValueError, match="differ"):
        adapter_info(TrainConfig(init_adapter=str(run), lora_r=8))


def test_resume_refuses_a_changed_starting_adapter(tmp_path) -> None:
    write_adapter(tmp_path / "a")
    config = TrainConfig(run_name="r", runs_root=tmp_path, init_adapter=str(tmp_path / "a"))
    run_dir = config.run_dir
    (run_dir / "checkpoint-1").mkdir(parents=True)
    (run_dir / "checkpoint-1" / "trainer_state.json").write_text("{}")
    saved = {
        "config": json.loads(json.dumps(dataclasses.asdict(config), default=str)),
        "init_adapter_used": {"sha256": "other"},
        "wandb_run_id": "x",
    }
    (run_dir / "config.json").write_text(json.dumps(saved))
    with pytest.raises(ValueError, match="starting adapter changed"):
        train(config)


@pytest.fixture(scope="module")
def qwen_model() -> str:
    try:
        AutoTokenizer.from_pretrained("Qwen/Qwen3-0.6B", local_files_only=True)
    except OSError:
        pytest.skip("Qwen3 tokenizer not in the local cache")
    return "Qwen/Qwen3-0.6B"


def test_prompt_check_compares_with_the_evaluation_prompt(qwen_model: str) -> None:
    check = PromptCheck(qwen_model, rules_in_prompt=True, enable_thinking=False)
    chat = ChatFormat(AutoTokenizer.from_pretrained(qwen_model))
    ids = chat.prompt_ids(
        task_prompt({"task_id": E2_TASK}, True), tool_methods(E2TelecomEnvironment())
    )
    # TRL pads prompts on the left.
    batch = {
        "prompt_ids": torch.tensor([[0, 0] + ids, [0] + ids[:1] + ids]),
        "prompt_mask": torch.tensor([[0, 0] + [1] * len(ids), [0] + [1] * (len(ids) + 1)]),
    }
    check([E2_TASK], {k: v[:1] for k, v in batch.items()})
    assert check.checked == 1
    with pytest.raises(RuntimeError, match="differs"):
        check([E2_TASK, E2_TASK], batch)
