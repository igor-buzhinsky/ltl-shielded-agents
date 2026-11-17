import json
import signal
from datetime import datetime
from types import SimpleNamespace
from typing import Any

import pytest

from ltl_shielded_agents.train import CheckpointTimer, TrainConfig, parse_args, train
from ltl_shielded_agents.window import (
    in_window,
    is_done,
    last_complete_checkpoint,
    next_clock_time,
    parse_clock,
    set_aside_incomplete,
)


def test_parse_clock() -> None:
    assert parse_clock("07:45") == (7, 45)
    assert parse_clock("2:00") == (2, 0)
    for bad in ("24:00", "7:5", "07:60", "x"):
        with pytest.raises(ValueError):
            parse_clock(bad)


def test_next_clock_time_is_today_or_tomorrow() -> None:
    now = datetime(2026, 11, 20, 2, 0)
    assert next_clock_time("07:45", now) == datetime(2026, 11, 20, 7, 45)
    assert next_clock_time("01:00", now) == datetime(2026, 11, 21, 1, 0)
    assert next_clock_time("02:00", now) == datetime(2026, 11, 21, 2, 0)


def test_in_window_with_and_without_midnight() -> None:
    assert in_window("02:00", "07:45", datetime(2026, 11, 20, 2, 0))
    assert not in_window("02:00", "07:45", datetime(2026, 11, 20, 7, 45))
    assert not in_window("02:00", "07:45", datetime(2026, 11, 20, 22, 0))
    assert in_window("23:00", "01:00", datetime(2026, 11, 20, 0, 30))
    assert not in_window("23:00", "01:00", datetime(2026, 11, 20, 12, 0))


def test_partial_checkpoints_are_set_aside(tmp_path) -> None:
    for step, state in ((10, "{}"), (20, '{"glob'), (30, None)):
        d = tmp_path / f"checkpoint-{step}"
        d.mkdir()
        if state is not None:
            (d / "trainer_state.json").write_text(state)
    assert last_complete_checkpoint(tmp_path) == tmp_path / "checkpoint-10"
    moved = set_aside_incomplete(tmp_path)
    names = sorted(p.name[: len("incomplete-checkpoint-20")] for p in moved)
    assert names == ["incomplete-checkpoint-20", "incomplete-checkpoint-30"]
    assert last_complete_checkpoint(tmp_path) == tmp_path / "checkpoint-10"
    (tmp_path / "checkpoint-20").mkdir()  # killed while saving the same step again
    assert len(set_aside_incomplete(tmp_path)) == 1
    assert last_complete_checkpoint(tmp_path / "missing") is None


def test_done_depends_on_the_budget(tmp_path) -> None:
    assert not is_done(tmp_path, 10)
    (tmp_path / "done.json").write_text(json.dumps({"global_step": 20}))
    assert is_done(tmp_path, 20)
    assert not is_done(tmp_path, 30)


def test_done_run_is_not_started_again(tmp_path) -> None:
    config = TrainConfig(run_name="r", runs_root=tmp_path, max_steps=5)
    config.run_dir.mkdir()
    (config.run_dir / "done.json").write_text(json.dumps({"global_step": 5}))
    assert train(config) == {"already_done": True}


def test_stop_at_is_parsed_and_checked() -> None:
    assert parse_args(["--stop-at", "07:45"]).stop_at == "07:45"
    with pytest.raises(SystemExit):
        parse_args(["--stop-at", "7.45"])


class FakeClock:
    def __init__(self) -> None:
        self.t = 1000.0

    def __call__(self) -> float:
        return self.t


def step(timer: CheckpointTimer, clock: FakeClock, seconds: float, global_step: int) -> Any:
    clock.t += seconds
    state = SimpleNamespace(global_step=global_step, max_steps=100)
    control = SimpleNamespace(should_save=False, should_training_stop=False)
    return timer.on_step_end(None, state, control)


def test_timer_stops_before_a_step_that_would_pass_the_deadline() -> None:
    clock = FakeClock()
    timer = CheckpointTimer(60, deadline=clock.t + 1000, save_seconds=100, clock=clock)
    timer.on_train_begin(None, None, None)
    c = step(timer, clock, 300, 1)  # t = 300: 300 + 300 + 100 < 1000
    assert not c.should_training_stop
    c = step(timer, clock, 300, 2)  # t = 600: 600 + 300 + 100 >= 1000
    assert c.should_training_stop and c.should_save
    assert timer.stop_reason == "stop_at"


def test_timer_stops_after_sigterm_and_not_at_the_last_step() -> None:
    clock = FakeClock()
    timer = CheckpointTimer(60, clock=clock)
    timer.on_train_begin(None, None, None)
    timer.request_stop(signal.SIGTERM, None)
    c = step(timer, clock, 10, 1)
    assert c.should_training_stop and timer.stop_reason == "signal"
    timer2 = CheckpointTimer(60, clock=clock)
    timer2.request_stop()
    state = SimpleNamespace(global_step=100, max_steps=100)
    control = SimpleNamespace(should_save=False, should_training_stop=False)
    c = timer2.on_step_end(None, state, control)
    assert c.should_save and not c.should_training_stop and timer2.stop_reason == ""
