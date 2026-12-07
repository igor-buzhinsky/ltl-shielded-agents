r"""Training curve of G2's SFT run (B6, report 12).

Reads the TensorBoard log in `<run>/tb/` and writes the loss (mean over the teacher's tokens of
each optimizer step) and the token accuracy per step as an SVG plot, plus a JSON summary: means
over the first and last 10 steps, per epoch, and the number of logged steps. A step logged
twice after a resume counts once, with its last value.

Usage::

    poetry run python scripts/plots/b6_g2_sft.py runs/g2-sft-qwen3-4b reports/12-b6-g2-sft
"""

from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path

import matplotlib

matplotlib.use("svg")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)
from tensorboard.backend.event_processing.event_accumulator import EventAccumulator  # noqa: E402

TAGS = {
    "loss": "train/loss",
    "accuracy": "train/mean_token_accuracy",
    "epoch": "train/epoch",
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


def main() -> None:
    """Writes `sft_curve.svg` and `sft_curve.json` into the output folder."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("run", type=Path)
    p.add_argument("out", type=Path)
    a = p.parse_args()
    acc = EventAccumulator(str(a.run / "tb"))
    acc.Reload()
    series = {name: by_step(acc, tag) for name, tag in TAGS.items()}
    epoch = dict(series["epoch"])
    summary: dict = {"logged_steps": len(series["loss"])}
    for name in ("loss", "accuracy"):
        values = [v for _, v in series[name]]
        first_epoch = [v for s, v in series[name] if epoch.get(s, 0) <= 1.0]
        second_epoch = [v for s, v in series[name] if epoch.get(s, 0) > 1.0]
        summary[name] = {
            "first_steps": statistics.mean(values[:WINDOW]),
            "last_steps": statistics.mean(values[-WINDOW:]),
            "epoch_1": statistics.mean(first_epoch) if first_epoch else None,
            "epoch_2": statistics.mean(second_epoch) if second_epoch else None,
        }
    fig, ax = plt.subplots(figsize=(6.0, 2.6))
    steps = [s for s, _ in series["loss"]]
    ax.plot(steps, [v for _, v in series["loss"]], color="#1f5fa8", linewidth=1.2)
    ax.set_xlabel("optimizer step (16 episodes each)")
    ax.set_ylabel("loss on teacher tokens")
    ax.set_ylim(bottom=0)
    ends = [s for s, e in series["epoch"] if abs(e - 1.0) < 1e-6 or e > 1.0]
    if ends:
        ax.axvline(ends[0], color="grey", linestyle="--", linewidth=0.8)
        ax.text(ends[0], ax.get_ylim()[1] * 0.92, " epoch 2", color="grey", fontsize=8)
    ax.grid(alpha=0.3)
    fig.tight_layout()
    a.out.mkdir(parents=True, exist_ok=True)
    fig.savefig(a.out / "sft_curve.svg")
    (a.out / "sft_curve.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
