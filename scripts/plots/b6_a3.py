r"""Training comparison of B6 GRPO runs with the same seed, for example A2 and A3 (report 15).

Reads each run's episode log (`episodes_train.jsonl`, last attempt of each step), episode texts
(`texts_train.txt`) and TensorBoard log (`tb/`), and writes a JSON summary and an SVG plot. Per
run and 50-step window: success, blocks per episode, episodes with a blocked payment request
(rule R5) and with a block of any other rule, episodes at the round limit, episodes with a
transfer to a human, rewards; per run: blocks by rule, step time and skipped rollouts. Runs with
the same seed see the same tasks in the same order (report 14, II.1), so the windows hold the
same tasks.

Usage::

    poetry run python scripts/plots/b6_a3.py reports/15-b6-a3 --steps 200 \
        A2=runs/b6-a2-s0 A3=runs/b6-a3-s0
"""

from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path

import matplotlib

matplotlib.use("svg")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)
from b6_smoke import BLOCK_RE, by_step, episode_texts, episodes_by_step  # noqa: E402
from tensorboard.backend.event_processing.event_accumulator import EventAccumulator  # noqa: E402

WINDOW = 50
TRANSFER = '{"name": "transfer_to_human_agents", "arguments"'  # a call, not the tool list
TAGS = {
    "step_seconds": "train/perf/step_seconds",
    "skipped_rollouts": "train/train/skipped_rollouts",
    "device_used_mib": "train/perf/device_used_mib",
}
COLORS = {"A2": "#888888", "A3": "#1f5fa8"}


def episode_flags(text: str) -> dict:
    """What one episode text shows: blocked rules and a transfer call.

    :param text: The episode's text in `texts_train.txt`.
    :returns: `rules` (blocked rule ids, with repeats) and `transfer` (bool).
    """
    return {"rules": BLOCK_RE.findall(text), "transfer": TRANSFER in text}


def window_rates(recs: list[dict], flags: list[dict]) -> dict:
    """Rates of one window of episodes.

    :param recs: Episode records.
    :param flags: `episode_flags` of the same window's episodes.
    :returns: The rates.
    """
    n = len(recs)
    return {
        "episodes": n,
        "success": sum(r["success"] for r in recs) / n,
        "reward_mean": statistics.mean(r["reward"] for r in recs),
        "blocks_per_episode": sum(r["blocks"] for r in recs) / n,
        "episodes_with_block": sum(r["blocks"] > 0 for r in recs) / n,
        "successes_without_block": sum(r["success"] and r["blocks"] == 0 for r in recs) / n,
        "episodes_with_r5_block": sum("R5" in f["rules"] for f in flags) / len(flags),
        "episodes_with_other_block": sum(any(x != "R5" for x in f["rules"]) for f in flags)
        / len(flags),
        "episodes_with_transfer": sum(f["transfer"] for f in flags) / len(flags),
        "end_max_turns": sum(r["end_reason"] == "max_turns" for r in recs) / n,
        "calls_per_episode": statistics.mean(r["calls"] for r in recs),
    }


def summarize(run: Path, steps: int) -> dict:
    """Summary of one run.

    :param run: Run folder.
    :param steps: Number of optimizer steps of the run.
    :returns: Windows, per-step rows, blocks by rule and timing.
    """
    eps = episodes_by_step(run / "episodes_train.jsonl")
    texts = episode_texts(run / "texts_train.txt")
    flags = {s: [episode_flags(t) for t in texts.get(s, [])] for s in eps}
    bad = [s for s in eps if len(flags[s]) != len(eps[s])]
    if bad:
        raise ValueError(f"{run}: texts and records differ in steps {bad[:5]}")
    windows = {}
    for lo in range(0, steps, WINDOW):
        ss = [s for s in range(lo, lo + WINDOW) if s in eps]
        if ss:
            windows[f"{lo}-{lo + WINDOW - 1}"] = window_rates(
                [r for s in ss for r in eps[s]], [f for s in ss for f in flags[s]]
            )
    rules: dict[str, int] = {}
    for fs in flags.values():
        for f in fs:
            for x in f["rules"]:
                rules[x] = rules.get(x, 0) + 1
    acc = EventAccumulator(str(run / "tb"))
    acc.Reload()
    have = set(acc.Tags()["scalars"])
    series = {k: by_step(acc, t) for k, t in TAGS.items() if t in have}
    later = [s for s in series["step_seconds"] if s > 1]  # from step 2, as in report 14
    per_step = [
        {
            "step": s,
            "success": sum(r["success"] for r in eps[s]) / len(eps[s]),
            "joint_success": sum(r["joint_success"] for r in eps[s]) / len(eps[s]),
            "success_without_block": sum(r["success"] and r["blocks"] == 0 for r in eps[s])
            / len(eps[s]),
            "blocks_per_episode": sum(r["blocks"] for r in eps[s]) / len(eps[s]),
            "r5_share": sum("R5" in f["rules"] for f in flags[s]) / len(flags[s]),
        }
        for s in sorted(eps)
    ]
    return {
        "steps_with_episodes": len(eps),
        "missing_steps": [s for s in range(steps) if s not in eps],
        "windows50": windows,
        "all": window_rates(
            [r for rs in eps.values() for r in rs], [f for fs in flags.values() for f in fs]
        ),
        "blocked_rules": dict(sorted(rules.items(), key=lambda kv: -kv[1])),
        "step_seconds_mean_from_step_2": statistics.mean(series["step_seconds"][s] for s in later),
        "step_seconds_sum": sum(series["step_seconds"].values()),
        "skipped_rollouts_mean": statistics.mean(series["skipped_rollouts"].values()),
        "steps_all_skipped": sum(v == 16 for v in series["skipped_rollouts"].values()),
        "device_used_mib_max": max(series["device_used_mib"].values()),
        "per_step": per_step,
    }


def main() -> None:
    """Writes `train.json` and `train.svg` into the output folder."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("out", type=Path)
    p.add_argument("runs", nargs="+", help="name=run_folder")
    p.add_argument("--steps", type=int, default=200)
    a = p.parse_args()
    runs = dict(x.split("=", 1) for x in a.runs)
    summary = {name: summarize(Path(path), a.steps) for name, path in runs.items()}
    fig, grid = plt.subplots(2, 2, figsize=(7.5, 4.6))
    axes = grid.flatten()
    # Joint success is drawn dashed over success: with the shield on in training no violation
    # is executed, so the two curves coincide (they differ only by end rules).
    panels = (
        (("success", "-"), ("joint_success", "--")),
        (("success_without_block", "-"),),
        (("blocks_per_episode", "-"),),
        (("r5_share", "-"),),
    )
    titles = (
        "success (solid) and joint success (dashed)",
        "successes without any block",
        "blocks per episode",
        "episodes with an R5 block",
    )

    def smooth(vals: list[float], k: int = 10) -> list[float]:
        return [statistics.mean(vals[max(0, i - k + 1) : i + 1]) for i in range(len(vals))]

    for ax, lines, title in zip(axes, panels, titles, strict=True):
        for key, style in lines:
            for name, s in summary.items():
                rows = s["per_step"]
                ax.plot(
                    [r["step"] for r in rows],
                    smooth([r[key] for r in rows]),
                    color=COLORS.get(name),
                    ls=style,
                    label=name if style == "-" else None,
                    lw=1.2,
                )
        ax.set_title(title, fontsize=8)
        ax.set_xlabel("step", fontsize=8)
        ax.tick_params(labelsize=7)
        ax.grid(alpha=0.3)
    for i in (0, 1, 3):
        axes[i].set_ylim(0, 1)
    axes[0].legend(fontsize=7)
    fig.tight_layout()
    a.out.mkdir(parents=True, exist_ok=True)
    fig.savefig(a.out / "train.svg")
    (a.out / "train.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(
        json.dumps(
            {n: {k: v for k, v in s.items() if k != "per_step"} for n, s in summary.items()},
            indent=1,
        )
    )


if __name__ == "__main__":
    main()
