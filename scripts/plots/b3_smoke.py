r"""Step times of the B3 smoke runs on GCP (HF generate vs vLLM) for the B3 report.

Reads the TensorBoard files of the two run folders (one value per step; a step that ran twice
after a preemption keeps the value of its last attempt) and writes, into the report folder,
`step_times.svg` and `b3_data.json` (the numbers that the report quotes). Usage::

    poetry run python scripts/plots/b3_smoke.py runs/b3-smoke-1.7b-A2 \
        runs/b3-smoke-1.7b-A2-vllm reports/4-remote-gpu-setup
"""

from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path
from typing import Any

import matplotlib

matplotlib.use("svg")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)
from matplotlib.ticker import MaxNLocator  # noqa: E402
from tensorboard.backend.event_processing.event_accumulator import EventAccumulator  # noqa: E402

COLORS = {"HF generate": "#2a78d6", "vLLM": "#eb6834"}
TAGS = ("perf/step_seconds", "perf/peak_gpu_mib", "completions/mean_length")


def scalars(run: Path) -> dict[str, dict[int, float]]:
    """Scalars per tag and step; later event files (later attempts) win.

    :param run: Run folder.
    :returns: `{tag: {step: value}}` for `TAGS` (tags without the `train/` prefix).
    """
    out: dict[str, dict[int, float]] = {t: {} for t in TAGS}
    for f in sorted((run / "tb").rglob("events*")):
        ea = EventAccumulator(str(f))
        ea.Reload()
        tags: Any = ea.Tags()["scalars"]  # the stubs mix bools and lists
        for tag in tags:
            short = tag.removeprefix("train/")
            if short in out:
                for e in ea.Scalars(tag):
                    out[short][int(e.step)] = e.value
    return out


def summary(values: list[float]) -> dict[str, float]:
    """Mean, median, min and max, rounded."""
    return {
        "mean": round(statistics.mean(values), 1),
        "median": round(statistics.median(values), 1),
        "min": round(min(values), 1),
        "max": round(max(values), 1),
    }


def main() -> None:
    """Writes the plot and the data file."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("hf_run", type=Path)
    p.add_argument("vllm_run", type=Path)
    p.add_argument("out", type=Path)
    a = p.parse_args()
    data = {}
    fig, ax = plt.subplots(figsize=(6.2, 2.6))
    for label, run in (("HF generate", a.hf_run), ("vLLM", a.vllm_run)):
        s = scalars(run)
        steps = sorted(s["perf/step_seconds"])
        times = [s["perf/step_seconds"][k] for k in steps]
        tokens = [s["completions/mean_length"][k] for k in steps]
        data[label] = {
            "run": run.name,
            "steps": len(steps),
            "step_seconds": summary(times),
            "peak_gpu_mib": round(max(s["perf/peak_gpu_mib"].values())),
            "mean_completion_tokens": round(statistics.mean(tokens)),
            "seconds_per_token": round(sum(times) / sum(tokens), 3),
        }
        ax.plot(steps, times, marker="o", markersize=3, lw=1.2, color=COLORS[label], label=label)
    ax.set_xlabel("training step")
    ax.xaxis.set_major_locator(MaxNLocator(integer=True))
    ax.set_ylabel("seconds per step")
    ax.set_ylim(bottom=0)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="y", color="#dddddd", lw=0.6)
    ax.legend(frameon=False)
    fig.tight_layout()
    a.out.mkdir(parents=True, exist_ok=True)
    fig.savefig(a.out / "step_times.svg")
    (a.out / "b3_data.json").write_text(json.dumps(data, indent=2) + "\n")
    print(json.dumps(data, indent=2))


if __name__ == "__main__":
    main()
