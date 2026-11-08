import json

import pytest

from ltl_shielded_agents.train import main, parse_args


def test_defaults_are_a_dry_run() -> None:
    config = parse_args([])
    assert config.dry_run
    assert config.shield_mode == "off"


def test_options_are_parsed() -> None:
    config = parse_args(["--shield-mode", "block_warn", "--block-penalty", "0.5", "--no-dry-run"])
    assert config.shield_mode == "block_warn"
    assert config.block_penalty == 0.5
    assert not config.dry_run


def test_unknown_shield_mode_is_rejected() -> None:
    with pytest.raises(SystemExit):
        parse_args(["--shield-mode", "halt_everything"])


def test_main_prints_config_as_json(capsys: pytest.CaptureFixture[str]) -> None:
    assert main(["--run-name", "t1"]) == 0
    out = capsys.readouterr().out
    config_text = out[: out.rindex("}") + 1]
    assert json.loads(config_text)["run_name"] == "t1"
