import json
import os
import sys
import textwrap
import time
from datetime import datetime, timedelta

import pytest

from ltl_shielded_agents.nightly import QueueConfig, read_queue, run_queue, run_until

# A stand-in for lsa-train: marks the run done unless the run name contains "fail".
FAKE_TRAIN = textwrap.dedent(
    """
    import json, sys
    from pathlib import Path
    a = sys.argv[1:]
    name, root = a[a.index("--run-name") + 1], a[a.index("--runs-root") + 1]
    assert a[-2:] == ["--stop-at", "07:45"]
    if "fail" in name:
        sys.exit(3)
    d = Path(root) / name
    d.mkdir(parents=True, exist_ok=True)
    (d / "done.json").write_text(json.dumps({"global_step": 100}))
    """
)


def write_queue(tmp_path, lines: list[str]):
    q = tmp_path / "queue.txt"
    q.write_text("\n".join(lines) + "\n")
    return q


def test_read_queue_skips_comments_and_checks_lines(tmp_path) -> None:
    q = write_queue(tmp_path, ["# comment", "", "--run-name a --arm A2  # night 1"])
    assert read_queue(q) == [["--run-name", "a", "--arm", "A2"]]
    with pytest.raises(ValueError, match="run-name"):
        read_queue(write_queue(tmp_path, ["--arm A2"]))
    with pytest.raises(ValueError, match="stop-at"):
        read_queue(write_queue(tmp_path, ["--run-name=a --stop-at=07:00"]))


def queue_config(tmp_path, q) -> QueueConfig:
    return QueueConfig(queue=q, lock=tmp_path / "lock", allow_dirty=True, utc_offset_hours=None)


def test_queue_runs_skips_done_and_survives_failures(tmp_path) -> None:
    root = tmp_path / "runs"  # created by the queue for the run logs
    (tmp_path / "done" / "old").mkdir(parents=True)
    (tmp_path / "done" / "old" / "done.json").write_text(json.dumps({"global_step": 100}))
    q = write_queue(
        tmp_path,
        [f"--run-name old --runs-root {tmp_path / 'done'} --max-steps 100"]
        + [f"--run-name {n} --runs-root {root} --max-steps 100" for n in ("x-fail", "new")]
        + ["--run-name bad --arm A9"],
    )
    fake = [sys.executable, "-c", FAKE_TRAIN]
    outcomes = run_queue(queue_config(tmp_path, q), fake, lambda: datetime(2026, 11, 20, 2, 0))
    assert outcomes == [
        ("old", "done"),
        ("x-fail", "failed (3)"),
        ("new", "finished"),
        ("--run-name bad --arm A9", "bad line"),
    ]
    assert (root / "x-fail.log").exists()


def test_queue_stops_without_time_or_outside_the_window(tmp_path) -> None:
    q = write_queue(tmp_path, [f"--run-name a --runs-root {tmp_path}"])
    config = queue_config(tmp_path, q)
    late = run_queue(config, ["false"], lambda: datetime(2026, 11, 20, 7, 30))
    assert late == [("a", "no time")]
    day = run_queue(config, ["false"], lambda: datetime(2026, 11, 20, 12, 0))
    assert day == [("a", "outside window")]


def test_run_until_terminates_a_hanging_command(tmp_path) -> None:
    now = datetime.now()
    hang = [sys.executable, "-c", "import time; time.sleep(60)"]
    code = run_until(hang, tmp_path / "log", now, now + timedelta(seconds=30), poll=0.1)
    assert code < 0  # killed by SIGTERM


def test_queue_refuses_a_clock_on_the_wrong_offset(tmp_path) -> None:
    q = write_queue(tmp_path, [f"--run-name a --runs-root {tmp_path}"])
    offset = datetime.now().astimezone().utcoffset()
    assert offset is not None
    wrong = offset.total_seconds() / 3600 + 1
    config = QueueConfig(queue=q, lock=tmp_path / "lock", allow_dirty=True, utc_offset_hours=wrong)
    with pytest.raises(RuntimeError, match="UTC"):
        run_queue(config, ["false"])


def test_run_until_kills_the_whole_process_group(tmp_path) -> None:
    now = datetime.now()
    pid_file = tmp_path / "child.pid"
    script = (
        "import subprocess, sys, time; "
        "c = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(60)']); "
        f"open({str(pid_file)!r}, 'w').write(str(c.pid)); "
        "import signal; signal.signal(signal.SIGTERM, signal.SIG_IGN); time.sleep(60)"
    )
    code = run_until(
        [sys.executable, "-c", script],
        tmp_path / "log",
        now + timedelta(seconds=1),  # SIGTERM, ignored by the stand-in
        now + timedelta(seconds=2),
        poll=0.1,
    )
    assert code == -9
    child = int(pid_file.read_text())
    time.sleep(0.2)
    with pytest.raises(ProcessLookupError):
        os.kill(child, 0)
