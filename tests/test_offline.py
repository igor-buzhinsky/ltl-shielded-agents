import dataclasses
import json

import pytest

from ltl_shielded_agents.offline import (
    OfflineConfig,
    check_adapter_base,
    check_resume,
    parse_args,
    trainer_args,
)


def saved_of(config: OfflineConfig, sha: str = "abc") -> dict:
    return {
        "config": json.loads(json.dumps(dataclasses.asdict(config), default=str)),
        "data": {"sha256": sha},
    }


def test_resume_allows_process_settings_only() -> None:
    config = OfflineConfig(run_name="r", method="dpo")
    saved = saved_of(config)
    check_resume(dataclasses.replace(config, checkpoint_minutes=1.0), saved, {"sha256": "abc"})
    with pytest.raises(ValueError, match="changed settings"):
        check_resume(dataclasses.replace(config, beta=0.5), saved, {"sha256": "abc"})
    with pytest.raises(ValueError, match="data changed"):
        check_resume(config, saved, {"sha256": "def"})


def test_method_defaults_and_options() -> None:
    assert OfflineConfig(method="sft").lr == 1e-4
    assert OfflineConfig(method="dpo").lr == 2e-5
    assert OfflineConfig(method="dpo", learning_rate=1e-6).lr == 1e-6
    assert parse_args(["--method", "sft", "--splice"]).splice
    with pytest.raises(SystemExit):
        parse_args(["--method", "dpo", "--splice"])
    assert parse_args(["--method", "sft", "--splice", "--nofix"]).nofix
    assert not parse_args(["--method", "sft", "--splice"]).nofix
    with pytest.raises(SystemExit):
        parse_args(["--method", "sft", "--nofix"])
    assert parse_args(["--method", "sft", "--drop-blocked"]).drop_blocked
    assert not parse_args(["--method", "sft"]).drop_blocked
    for other in (["--splice"], ["--method", "dpo"], ["--e2-source-runs", "a"]):
        with pytest.raises(SystemExit):
            parse_args(["--drop-blocked", *other])
    with pytest.raises(ValueError):
        trainer_args(OfflineConfig(batch_size=16, micro_batch=3))
    assert trainer_args(OfflineConfig())["gradient_accumulation_steps"] == 8


def test_source_steps_and_init_adapter_options() -> None:
    config = parse_args(["--method", "sft", "--splice", "--source-steps", "0-49", "--keep", "step"])
    assert config.steps == (0, 49) and config.keep == "step"
    assert OfflineConfig().steps is None
    with pytest.raises(SystemExit):
        parse_args(["--source-steps", "0:49"])
    with pytest.raises(SystemExit):
        parse_args(["--source-steps", "50-10"])
    with pytest.raises(SystemExit):
        parse_args(["--method", "s3", "--init-adapter", "runs/x"])
    assert parse_args(["--method", "dpo", "--init-adapter", "runs/x"]).init_adapter == "runs/x"
    assert parse_args(["--method", "sft", "--init-adapter", "runs/x"]).init_adapter == "runs/x"


def test_resume_of_a_run_saved_before_new_fields() -> None:
    config = OfflineConfig(run_name="r")
    saved = saved_of(config)
    for k in ("keep", "source_steps", "init_adapter"):
        del saved["config"][k]
    check_resume(config, saved, {"sha256": "abc"})
    with pytest.raises(ValueError, match="changed settings"):
        check_resume(dataclasses.replace(config, keep="step"), saved, {"sha256": "abc"})


def test_sample_examples_option() -> None:
    assert parse_args(["--sample-examples", "100"]).sample_examples == 100
    assert OfflineConfig().sample_examples == 0


def test_starting_adapter_must_belong_to_the_trained_model(tmp_path) -> None:
    (tmp_path / "adapter_config.json").write_text(
        json.dumps({"base_model_name_or_path": "Qwen/Qwen3-4B", "r": 16, "lora_alpha": 32})
    )
    check_adapter_base(OfflineConfig(model="Qwen/Qwen3-4B", init_adapter=str(tmp_path)))
    with pytest.raises(ValueError, match="trained on Qwen/Qwen3-4B"):
        check_adapter_base(OfflineConfig(model="Qwen/Qwen3-1.7B", init_adapter=str(tmp_path)))
