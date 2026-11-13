from pathlib import Path

import pytest

from ltl_shielded_agents.evaluate import parse_args
from ltl_shielded_agents.power import BatteryGuard, read_battery_percent


def test_read_battery_percent(tmp_path: Path) -> None:
    assert read_battery_percent(tmp_path) is None
    (tmp_path / "BAT0").mkdir()
    (tmp_path / "BAT0" / "capacity").write_text("57\n")
    assert read_battery_percent(tmp_path) == 57


def test_guard_waits_from_low_to_high() -> None:
    readings = iter([49, 52, 58, 60, 61])
    sleeps: list[float] = []
    guard = BatteryGuard(50, 60, poll_seconds=30, read=lambda: next(readings), sleep=sleeps.append)
    assert guard.wait_if_low() == 90  # 49 -> 52 -> 58 -> 60
    assert sleeps == [30, 30, 30]
    assert guard.wait_if_low() == 0  # 61: no wait


def test_guard_without_battery_or_charge_ok() -> None:
    assert BatteryGuard(50, 60, read=lambda: None, sleep=lambda s: None).wait_if_low() == 0
    assert BatteryGuard(50, 60, read=lambda: 50, sleep=lambda s: None).wait_if_low() == 0
    with pytest.raises(ValueError):
        BatteryGuard(60, 50)


def test_battery_pause_option() -> None:
    assert parse_args(["--battery-pause", "50", "60"]).battery_pause == (50, 60)
    assert parse_args([]).battery_pause is None
