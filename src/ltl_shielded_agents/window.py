"""Clock times of the GPU window and run folder states, shared by training and the queue.

The RTX 5090 machine may be used only in a fixed nightly window (docs/PLAN.md, 3.3). Times
are given as local clock times `HH:MM`; our jobs in the container run on Helsinki time
(`TZ=Europe/Helsinki`).

Transformers writes a checkpoint folder in place, not in a temporary folder, so a process
killed while saving leaves a partial `checkpoint-<step>/`. Its `trainer_state.json` is the
last file written, so a checkpoint counts as complete only if that file is valid JSON.
"""

from __future__ import annotations

import json
import re
from datetime import datetime, timedelta
from pathlib import Path

CHECKPOINT_RE = re.compile(r"^checkpoint-(\d+)$")
DONE_FILE = "done.json"


def parse_clock(text: str) -> tuple[int, int]:
    """Parses a clock time `HH:MM`.

    :param text: The time, for example `07:45`.
    :returns: Hours and minutes.
    :raises ValueError: If the text is not a valid time.
    """
    m = re.fullmatch(r"(\d{1,2}):(\d{2})", text.strip())
    if not m or int(m[1]) > 23 or int(m[2]) > 59:
        raise ValueError(f"not a clock time HH:MM: {text!r}")
    return int(m[1]), int(m[2])


def next_clock_time(text: str, now: datetime) -> datetime:
    """The first moment after `now` at which the clock shows `text`.

    :param text: Clock time `HH:MM`.
    :param now: The current local time.
    :returns: A time within the next 24 hours.
    """
    hour, minute = parse_clock(text)
    t = now.replace(hour=hour, minute=minute, second=0, microsecond=0)
    return t if t > now else t + timedelta(days=1)


def in_window(start: str, stop: str, now: datetime) -> bool:
    """Whether `now` is in the daily window from `start` to `stop` (may cross midnight).

    :param start: Start clock time `HH:MM`.
    :param stop: Stop clock time `HH:MM`.
    :param now: The current local time.
    :returns: True if `start` <= now < `stop`.
    """
    a, b = parse_clock(start), parse_clock(stop)
    t = (now.hour, now.minute)
    return a <= t < b if a <= b else t >= a or t < b


def is_complete(checkpoint: Path) -> bool:
    """Whether a checkpoint folder was written completely (see the module docstring).

    :param checkpoint: A `checkpoint-<step>` folder.
    :returns: True if its `trainer_state.json` exists and parses.
    """
    try:
        json.loads((checkpoint / "trainer_state.json").read_text())
    except (OSError, ValueError):
        return False
    return True


def last_complete_checkpoint(run_dir: Path) -> Path | None:
    """The complete checkpoint with the highest step in a run folder.

    :param run_dir: The run folder.
    :returns: Its path, or `None` if there is none.
    """
    found = []
    if run_dir.is_dir():
        for p in run_dir.iterdir():
            m = CHECKPOINT_RE.match(p.name)
            if m and p.is_dir() and is_complete(p):
                found.append((int(m[1]), p))
    return max(found)[1] if found else None


def set_aside_incomplete(run_dir: Path) -> list[Path]:
    """Renames partial checkpoints to `incomplete-checkpoint-<step>-<time>`.

    Transformers would otherwise pick a partial one as the latest, and its checkpoint rotation
    counts it as one of the kept checkpoints.

    :param run_dir: The run folder.
    :returns: The new paths.
    """
    moved = []
    if run_dir.is_dir():
        for p in sorted(run_dir.iterdir()):
            if CHECKPOINT_RE.match(p.name) and p.is_dir() and not is_complete(p):
                target = p.with_name(f"incomplete-{p.name}-{datetime.now():%Y%m%d-%H%M%S-%f}")
                p.rename(target)
                moved.append(target)
    return moved


def is_done(run_dir: Path, max_steps: int) -> bool:
    """Whether a run has finished `max_steps` steps (its `done.json` says so).

    :param run_dir: The run folder.
    :param max_steps: The step budget asked for now (it may have been raised since).
    :returns: True if the recorded final step is at least `max_steps`.
    """
    try:
        step = json.loads((run_dir / DONE_FILE).read_text())["global_step"]
    except (OSError, ValueError, KeyError):
        return False
    return int(step) >= max_steps


def adapter_folder(path: str) -> str:
    """The LoRA adapter folder that a starting-adapter option names.

    :param path: A folder with `adapter_config.json` (for example a checkpoint), or a finished
        run folder, which stands for its last complete checkpoint.
    :returns: The folder with `adapter_config.json`.
    :raises ValueError: If there is no adapter there, or the named run has not finished.
    """
    folder = Path(path)
    if not (folder / "adapter_config.json").exists():
        if not (folder / DONE_FILE).exists():
            raise ValueError(f"{folder} has not finished training.")
        found = last_complete_checkpoint(folder)
        if found is None:
            raise ValueError(f"No adapter in {folder}.")
        folder = found
    return str(folder)
