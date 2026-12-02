r"""Training curves of the S2 (DPO, beta 0.5) runs and their controls (B5 report, Part II.6).

For each run, reads the TensorBoard log in `runs/<run>/tb/` and writes the mean log-probability
of the chosen and the rejected turns (`train/logps/*`), the reward margin and the pair accuracy,
over the first and the last 10 steps (a step logged twice after a resume counts once, with its
last value), and the step at which the pair accuracy first reaches 1.0.

Usage::

    poetry run python scripts/plots/b5_s2_training.py runs reports/6-b5-baselines \
        b5-1.7b-S2-b0.5-s0 b5-1.7b-S2-b0.5-s1 ...
"""

from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path

from tensorboard.backend.event_processing.event_accumulator import EventAccumulator

TAGS = {
    "chosen": "train/logps/chosen",
    "rejected": "train/logps/rejected",
    "margin": "train/rewards/margins",
    "accuracy": "train/rewards/accuracies",
}
WINDOW = 10


def by_step(acc: EventAccumulator, tag: str) -> list[tuple[int, float]]:
    """Values of a tag in step order; after a resume a step is logged twice, the last one counts.

    :param acc: The loaded log.
    :param tag: The scalar tag.
    :returns: (step, value) pairs, one per step.
    """
    values = {e.step: e.value for e in sorted(acc.Scalars(tag), key=lambda e: e.wall_time)}
    return sorted(values.items())


def curves(tb: Path) -> dict:
    """Summary of one run's training log.

    :param tb: The TensorBoard folder.
    :returns: For each tag, the means of the first and last `WINDOW` steps, and the first step
        with pair accuracy 1.0 (None if never).
    """
    acc = EventAccumulator(str(tb))
    acc.Reload()
    out: dict = {}
    for name, tag in TAGS.items():
        values = [v for _, v in by_step(acc, tag)]
        out[name] = {
            "first": statistics.mean(values[:WINDOW]),
            "last": statistics.mean(values[-WINDOW:]),
        }
    full = [step for step, v in by_step(acc, TAGS["accuracy"]) if v >= 1.0]
    out["first_step_accuracy_1"] = full[0] if full else None
    out["logged_steps"] = len(by_step(acc, TAGS["chosen"]))
    return out


def main() -> None:
    """Writes `s2_training.json`."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("names", nargs="+")
    a = p.parse_args()
    result = {name: curves(a.runs / name / "tb") for name in a.names}
    (a.out / "s2_training.json").write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
