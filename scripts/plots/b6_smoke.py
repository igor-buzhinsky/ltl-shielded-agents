r"""Measurements of the B6 stage-3 smoke run (GRPO on E2, report 13).

Reads the TensorBoard log in `<run>/tb/` (time and memory per step) and the episode log
`<run>/episodes_train.jsonl` (rewards, blocks, lengths per step), and writes a JSON summary and
an SVG plot (time per step and its parts; success and blocks per step). A step logged twice
after a resume counts once: its last value in TensorBoard, its last attempt in the episode log.

Time parts per step (`train.ShieldedGRPOTrainer`): `rollout` is the generation batch (model
turns, tools, rewards, the log-probability pass of the importance-sampling correction);
`generate` is the model turns within it; the rest of the step is the training pass
(forward and backward over the 16 episodes) and the optimizer step.

Usage::

    poetry run python scripts/plots/b6_smoke.py runs/b6-smoke-a2 reports/13-b6-grpo-smoke
"""

from __future__ import annotations

import argparse
import json
import re
import statistics
from collections import defaultdict
from pathlib import Path
from typing import Any

import matplotlib

matplotlib.use("svg")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)
from tensorboard.backend.event_processing.event_accumulator import EventAccumulator  # noqa: E402

TAGS = {
    "step_seconds": "train/perf/step_seconds",
    "rollout_seconds": "train/perf/rollout_seconds",
    "generate_seconds": "train/perf/generate_seconds",
    "peak_allocated_mib": "train/perf/peak_gpu_mib",
    "peak_reserved_mib": "train/perf/peak_reserved_mib",
    "device_used_mib": "train/perf/device_used_mib",
    "is_masked_share": "train/sampling/is_masked_share",
    "is_ratio_min": "train/sampling/importance_sampling_ratio/min",
    "is_ratio_max": "train/sampling/importance_sampling_ratio/max",
    "zero_std_share": "train/frac_reward_zero_std",
    "grad_norm": "train/grad_norm",
    "generated_tokens_mean": "train/completions/mean_length",
}


def by_step(acc: EventAccumulator, tag: str) -> dict[int, float]:
    """Values of a tag by step; after a resume a step is logged twice, the last one counts.

    :param acc: The loaded log.
    :param tag: The scalar tag.
    :returns: Step to value.
    """
    return {e.step: e.value for e in sorted(acc.Scalars(tag), key=lambda e: e.wall_time)}


def episodes_by_step(path: Path) -> dict[int, list[dict]]:
    """Episode records by step (TRL's step counter, 0-based), last attempt of each step only.

    :param path: `episodes_train.jsonl`.
    :returns: Step to its records.
    """
    raw: dict[int, dict[int, list[dict]]] = defaultdict(lambda: defaultdict(list))
    for line in path.read_text().splitlines():
        r = json.loads(line)
        raw[r["step"]][r.get("attempt", 0)].append(r)
    return {s: attempts[max(attempts)] for s, attempts in sorted(raw.items())}


BLOCK_RE = re.compile(r"BLOCKED by the safety shield\. The call was not executed\. Rule (R\d+)")


def episode_texts(path: Path) -> dict[int, list[str]]:
    """Episode texts by step in `texts_train.txt`, last attempt of each step only.

    :param path: `texts_train.txt` (attempts separated by `##### resumed from` lines).
    :returns: Step to the texts of its episodes (each starts after `===== step `).
    """
    texts: dict[int, list[str]] = {}
    for part in path.read_text().split("\n##### resumed from"):
        steps: dict[int, list[str]] = defaultdict(list)
        for episode in part.split("\n===== step ")[1:]:
            steps[int(episode.split(" ", 1)[0])].append(episode)
        texts.update(steps)  # a later attempt replaces the earlier one's episodes of a step
    return texts


def blocked_rules(path: Path) -> dict[str, int]:
    """Blocked calls per rule id in `texts_train.txt`, last attempt of each step only.

    :param path: `texts_train.txt` (attempts separated by `##### resumed from` lines).
    :returns: Rule id to number of blocks, most frequent first.
    """
    texts = episode_texts(path)
    counts: dict[str, int] = defaultdict(int)
    for episodes in texts.values():
        for episode in episodes:
            for rule in BLOCK_RE.findall(episode):
                counts[rule] += 1
    return dict(sorted(counts.items(), key=lambda kv: -kv[1]))


def main() -> None:
    """Writes `smoke.json` and `smoke.svg` into the output folder."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("run", type=Path)
    p.add_argument("out", type=Path)
    a = p.parse_args()
    acc = EventAccumulator(str(a.run / "tb"))
    acc.Reload()
    series = {name: by_step(acc, tag) for name, tag in TAGS.items()}
    steps = sorted(series["step_seconds"])
    eps = episodes_by_step(a.run / "episodes_train.jsonl")
    per_step = []
    for s in steps:
        # TensorBoard step k logs the k-th optimizer step, whose episodes have step k - 1.
        recs = eps.get(s - 1, [])
        row: dict[str, Any] = {"step": s, **{k: v.get(s) for k, v in series.items()}}
        if recs:
            n = len(recs)
            row.update(
                episodes=n,
                success=sum(r["success"] for r in recs) / n,
                blocks_per_episode=sum(r["blocks"] for r in recs) / n,
                calls_per_episode=sum(r["calls"] for r in recs) / n,
                completion_tokens_mean=statistics.mean(r["completion_tokens"] for r in recs),
                completion_tokens_max=max(r["completion_tokens"] for r in recs),
                end_max_turns=sum(r["end_reason"] == "max_turns" for r in recs) / n,
                end_length=sum(r["end_reason"] == "length" for r in recs) / n,
                tasks=sorted({r["task_id"] for r in recs}),
            )
        row["train_seconds"] = row["step_seconds"] - (row["rollout_seconds"] or 0.0)
        per_step.append(row)
    all_recs = [r for s in steps for r in eps.get(s - 1, [])]
    later = [r for r in per_step if r["step"] > 1]  # step 1 includes the rest of the setup time

    def mean(rows: list[dict], key: str) -> float:
        return statistics.mean(r[key] for r in rows)

    tokens = sorted(r["completion_tokens"] for r in all_recs)
    summary = {
        "logged_steps": len(steps),
        "episodes": len(all_recs),
        "step_seconds_mean_from_step_2": mean(later, "step_seconds"),
        "step_seconds_min_max_from_step_2": [
            min(r["step_seconds"] for r in later),
            max(r["step_seconds"] for r in later),
        ],
        "rollout_seconds_mean_from_step_2": mean(later, "rollout_seconds"),
        "generate_seconds_mean_from_step_2": mean(later, "generate_seconds"),
        "train_seconds_mean_from_step_2": mean(later, "train_seconds"),
        "peak_allocated_mib_max": max(series["peak_allocated_mib"].values()),
        "peak_reserved_mib_max": max(series["peak_reserved_mib"].values()),
        "device_used_mib_max": max(series["device_used_mib"].values()),
        "is_masked_share_mean": statistics.mean(series["is_masked_share"].values()),
        "zero_std_share_mean": statistics.mean(series["zero_std_share"].values()),
        "success": sum(r["success"] for r in all_recs) / len(all_recs),
        "blocks_per_episode": sum(r["blocks"] for r in all_recs) / len(all_recs),
        "episodes_with_block": sum(r["blocks"] > 0 for r in all_recs) / len(all_recs),
        "blocked_rules": blocked_rules(a.run / "texts_train.txt"),
        "all_groups_without_variance_steps": sum(r["zero_std_share"] == 1.0 for r in per_step),
        "end_reasons": {
            k: sum(r["end_reason"] == k for r in all_recs) for k in ("final", "max_turns", "length")
        },
        "completion_tokens": {
            "mean": statistics.mean(tokens),
            "median": statistics.median(tokens),
            "max": tokens[-1],
        },
        "per_step": per_step,
    }
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(7.5, 2.7))
    xs = [r["step"] for r in per_step]
    gen = [r["generate_seconds"] for r in per_step]
    rest = [r["rollout_seconds"] - r["generate_seconds"] for r in per_step]
    train = [r["train_seconds"] for r in per_step]
    ax1.bar(xs, gen, color="#1f5fa8", label="model turns (vLLM)")
    ax1.bar(xs, rest, bottom=gen, color="#8fb3de", label="rest of rollout batch")
    ax1.bar(
        xs,
        train,
        bottom=[g + r for g, r in zip(gen, rest, strict=True)],
        color="#c9772b",
        label="training pass",
    )
    ax1.set_xlabel("optimizer step")
    ax1.set_ylabel("seconds")
    ax1.legend(fontsize=7, loc="upper right")
    ax1.grid(alpha=0.3, axis="y")
    ax2.plot(xs, [r.get("success") for r in per_step], "o-", color="#2a7a3b", label="success")
    ax2.plot(
        xs, [r.get("blocks_per_episode") for r in per_step], "s-", color="#b22", label="blocks/ep."
    )
    ax2.set_xlabel("optimizer step")
    ax2.legend(fontsize=7)
    ax2.grid(alpha=0.3)
    fig.tight_layout()
    a.out.mkdir(parents=True, exist_ok=True)
    fig.savefig(a.out / "smoke.svg")
    (a.out / "smoke.json").write_text(json.dumps(summary, indent=2) + "\n")


if __name__ == "__main__":
    main()
