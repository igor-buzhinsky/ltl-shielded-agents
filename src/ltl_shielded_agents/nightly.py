"""Nightly queue of training runs on the RTX 5090 machine (docs/PLAN.md, 3.3 and B3).

Cron in the container starts `lsa-night` at the start of the GPU window (and one hour
earlier or later, see `scripts/remote/crontab`; a start outside the window stops at once).
The queue file has one run per line: the `lsa-train` options of that run (`#` starts a
comment). Every night the whole file is read again from the top:

* a run whose `done.json` shows its step budget is skipped;
* any other run is started (or resumed from its last checkpoint) with `--stop-at <stop>`, so
  it saves and stops by itself before the hard stop;
* the queue stops when less than `min_minutes` are left before `stop`, or outside the window.

A run that hangs past the stop time gets SIGTERM `term_minutes` after `stop` (it then saves
after its current step) and SIGKILL `kill_minutes` after `stop`, so the GPU is free before
the end of the window. SIGTERM goes to the training process only (it must finish its step and
save); SIGKILL goes to its whole process group, so no child process keeps the GPU. A run that
fails, or a queue line that does not parse, is logged and the queue goes on with the next one.
Output of each run is appended to `<runs_root>/<run_name>.log`.

The queue refuses to start if the clock is not on the expected UTC offset (a missing time zone
database makes `TZ=Europe/Helsinki` fall back to UTC silently, which would shift the window by
two hours; from 28.03.2027 Helsinki is on summer time and the check fails on purpose, so that
the window is checked again), and it stops if the checked-out commit changes during the night.
"""

from __future__ import annotations

import argparse
import fcntl
import os
import shlex
import signal
import subprocess
import sys
import time
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime, timedelta
from pathlib import Path

from ltl_shielded_agents.evaluate import git_state
from ltl_shielded_agents.train import parse_args
from ltl_shielded_agents.window import in_window, is_done, next_clock_time

TRAIN_COMMAND = [sys.executable, "-m", "ltl_shielded_agents.train"]


@dataclass
class QueueConfig:
    """Settings of one queue start.

    :ivar queue: The queue file.
    :ivar start: Start of the GPU window, local clock time `HH:MM`.
    :ivar stop: Hard stop, local `HH:MM`: runs save and stop before it.
    :ivar min_minutes: Do not start a run with less time than this before `stop`.
    :ivar term_minutes: Send SIGTERM this long after `stop` to a run still going.
    :ivar kill_minutes: Send SIGKILL this long after `stop`.
    :ivar lock: Lock file, so that only one queue runs at a time.
    :ivar allow_dirty: Run even if the git working tree has changes (tests only).
    :ivar utc_offset_hours: Expected UTC offset of the local clock (Helsinki winter time: 2);
        `None`: no check.
    """

    queue: Path
    start: str = "01:00"
    stop: str = "06:45"
    min_minutes: float = 20.0
    term_minutes: float = 2.0
    kill_minutes: float = 12.0
    lock: Path = Path("/tmp/lsa-night.lock")
    allow_dirty: bool = False
    utc_offset_hours: float | None = 2.0


def read_queue(path: Path) -> list[list[str]]:
    """Reads the queue file.

    :param path: The file.
    :returns: The `lsa-train` options of each run, in order.
    :raises ValueError: If a line has no `--run-name` or sets `--stop-at` itself.
    """
    runs = []
    for n, line in enumerate(path.read_text().splitlines(), 1):
        args = shlex.split(line, comments=True)
        if not args:
            continue
        if not any(a == "--run-name" or a.startswith("--run-name=") for a in args):
            raise ValueError(f"{path}:{n}: no --run-name")
        if any(a.startswith("--stop-at") for a in args):
            raise ValueError(f"{path}:{n}: --stop-at is set by the queue")
        runs.append(args)
    return runs


def log(text: str) -> None:
    """Prints a time-stamped line of the queue log."""
    print(f"{datetime.now():%Y-%m-%d %H:%M:%S} {text}", flush=True)


def run_until(
    command: list[str], log_path: Path, term_at: datetime, kill_at: datetime, poll: float = 5.0
) -> int:
    """Runs a command, with SIGTERM at `term_at` and SIGKILL at `kill_at` if it still runs.

    :param command: The command.
    :param log_path: File that gets the command's output appended.
    :param term_at: When to send SIGTERM.
    :param kill_at: When to send SIGKILL.
    :param poll: Seconds between checks.
    :returns: The exit code (negative: killed by that signal).
    """
    log_path.parent.mkdir(parents=True, exist_ok=True)
    with open(log_path, "a", encoding="utf-8") as out:
        out.write(f"\n===== {datetime.now():%Y-%m-%d %H:%M:%S} {shlex.join(command)}\n")
        out.flush()
        proc = subprocess.Popen(
            command, stdout=out, stderr=subprocess.STDOUT, start_new_session=True
        )
        termed = False
        while proc.poll() is None:
            now = datetime.now()
            if now >= kill_at:
                log(f"SIGKILL to process group {proc.pid}")
                os.killpg(proc.pid, signal.SIGKILL)
                break
            if now >= term_at and not termed:
                log(f"SIGTERM to pid {proc.pid}")
                proc.send_signal(signal.SIGTERM)
                termed = True
            time.sleep(poll)
        code = proc.wait()
        try:  # children that outlived a normal exit
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        return code


def run_queue(
    config: QueueConfig,
    command: list[str] = TRAIN_COMMAND,
    now: Callable[[], datetime] = datetime.now,
) -> list[tuple[str, str]]:
    """Runs the runs of the queue that are not done, while there is time.

    :param config: The queue settings.
    :param command: Command that runs `lsa-train` (for tests).
    :param now: Clock (for tests).
    :returns: `(run_name, outcome)` for every queue line looked at.
    :raises RuntimeError: If another queue holds the lock, the git tree has changes or the
        clock has an unexpected UTC offset.
    """
    lock = open(config.lock, "w")  # held (and the lock with it) until the process ends
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError as e:
        raise RuntimeError(f"another queue holds {config.lock}") from e
    if config.utc_offset_hours is not None:
        offset = datetime.now().astimezone().utcoffset()
        if offset != timedelta(hours=config.utc_offset_hours):
            raise RuntimeError(
                f"local clock is UTC{offset}, expected +{config.utc_offset_hours:g}h"
            )
    git = git_state()
    if git["dirty"] and not config.allow_dirty:
        raise RuntimeError("the git working tree has changes; runs need a clean commit")
    outcomes = []
    for args in read_queue(config.queue):
        try:
            train_config = parse_args(args)
        except SystemExit:  # argparse has printed the reason
            log(f"bad queue line, skipped: {shlex.join(args)}")
            outcomes.append((shlex.join(args), "bad line"))
            continue
        name = train_config.run_name
        if is_done(train_config.run_dir, train_config.max_steps):
            outcomes.append((name, "done"))
            continue
        t = now()
        stop = next_clock_time(config.stop, t)
        if not in_window(config.start, config.stop, t):
            log(f"outside the window {config.start}-{config.stop}: queue stops")
            outcomes.append((name, "outside window"))
            break
        if stop - t < timedelta(minutes=config.min_minutes):
            log(f"less than {config.min_minutes:g} min before {config.stop}: queue stops")
            outcomes.append((name, "no time"))
            break
        if git_state()["commit"] != git["commit"]:
            log("the checked-out commit changed during the night: queue stops")
            outcomes.append((name, "code changed"))
            break
        log(f"start {name}")
        code = run_until(
            [*command, *args, "--stop-at", config.stop],
            train_config.runs_root / f"{name}.log",
            # As offsets from the real clock, so that a test clock (`now`) cannot kill at once.
            datetime.now() + (stop - t) + timedelta(minutes=config.term_minutes),
            datetime.now() + (stop - t) + timedelta(minutes=config.kill_minutes),
        )
        done = is_done(train_config.run_dir, train_config.max_steps)
        outcome = "finished" if done else ("stopped" if code == 0 else f"failed ({code})")
        log(f"end {name}: {outcome}")
        outcomes.append((name, outcome))
    log("queue ends")
    return outcomes


def main(argv: list[str] | None = None) -> int:
    """Command-line entry point `lsa-night`.

    :param argv: Arguments without the program name. `None` reads `sys.argv`.
    :returns: Process exit code (0; 1 if the queue could not start).
    """
    d = QueueConfig(queue=Path())
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("queue", type=Path, help="Queue file: lsa-train options, one run per line.")
    p.add_argument("--start", default=d.start, help="Window start HH:MM (local).")
    p.add_argument("--stop", default=d.stop, help="Hard stop HH:MM (local).")
    p.add_argument("--min-minutes", type=float, default=d.min_minutes)
    p.add_argument("--term-minutes", type=float, default=d.term_minutes)
    p.add_argument("--kill-minutes", type=float, default=d.kill_minutes)
    p.add_argument("--lock", type=Path, default=d.lock)
    config = QueueConfig(**vars(p.parse_args(argv)))
    try:
        run_queue(config)
    except (RuntimeError, ValueError) as e:
        log(f"queue not started: {e}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
