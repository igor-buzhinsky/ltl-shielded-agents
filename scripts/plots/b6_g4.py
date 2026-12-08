r"""G4 rule and measurements of a B6 GRPO run (report 7, Part IV; report 14).

Reads `<run>/episodes_train.jsonl` (last attempt of each step after resumes) and the
TensorBoard log `<run>/tb/`, and writes a JSON summary and an SVG plot. The G4 rule, fixed in
report 7 and in the log before the run: mean training success over the last 50 steps (episode
steps 150-199) at least 0.10 above the first 50 (steps 0-49), or blocks per episode in the last
50 steps at most half of those in the first 50 → go. Episode steps are TRL's step counter when
the rollouts were generated (0-based); TensorBoard step k is the k-th optimizer step.

Usage::

    poetry run python scripts/plots/b6_g4.py runs/b6-a2-s0 reports/14-b6-g4 --steps 200
"""

from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path

import matplotlib

matplotlib.use("svg")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)
from b6_smoke import blocked_rules, by_step, episodes_by_step  # noqa: E402
from tensorboard.backend.event_processing.event_accumulator import EventAccumulator  # noqa: E402

TAGS = {
    "step_seconds": "train/perf/step_seconds",
    "rollout_seconds": "train/perf/rollout_seconds",
    "generate_seconds": "train/perf/generate_seconds",
    "old_logps_seconds": "train/perf/old_logps_seconds",
    "skipped_rollouts": "train/train/skipped_rollouts",
    "zero_std_share": "train/frac_reward_zero_std",
    "grad_norm": "train/grad_norm",
    "is_masked_share": "train/sampling/is_masked_share",
    "device_used_mib": "train/perf/device_used_mib",
}
WINDOW = 50


def rates(recs: list[dict]) -> dict:
    """Success, blocks and other rates of a list of episode records."""
    n = len(recs)
    return {
        "episodes": n,
        "success": sum(r["success"] for r in recs) / n,
        "blocks_per_episode": sum(r["blocks"] for r in recs) / n,
        "episodes_with_block": sum(r["blocks"] > 0 for r in recs) / n,
        "joint_success": sum(r["joint_success"] for r in recs) / n,
        "step_violations_per_episode": sum(r["step_violations"] for r in recs) / n,
        "end_final": sum(r["end_reason"] == "final" for r in recs) / n,
        "completion_tokens_mean": statistics.mean(r["completion_tokens"] for r in recs),
    }


def r5_episodes(path: Path, lo: int, hi: int) -> tuple[int, int]:
    """Episodes of steps `lo`..`hi - 1` with a blocked payment request (rule R5), and all.

    :param path: `texts_train.txt` of a run without resumes.
    :param lo: First step.
    :param hi: Step after the last.
    :returns: `(episodes with an R5 block, episodes)`.
    """
    hit = total = 0
    for episode in path.read_text().split("\n===== step ")[1:]:
        if lo <= int(episode.split(" ", 1)[0]) < hi:
            total += 1
            hit += "Rule R5:" in episode
    return hit, total


def main() -> None:
    """Writes `g4.json` and `g4.svg` into the output folder."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("run", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--steps", type=int, default=200)
    a = p.parse_args()
    eps = episodes_by_step(a.run / "episodes_train.jsonl")
    missing = [s for s in range(a.steps) if s not in eps]
    first = [r for s in range(WINDOW) for r in eps.get(s, [])]
    last = [r for s in range(a.steps - WINDOW, a.steps) for r in eps.get(s, [])]
    f, la = rates(first), rates(last)
    success_gain = la["success"] - f["success"]
    blocks_ratio = (
        la["blocks_per_episode"] / f["blocks_per_episode"] if f["blocks_per_episode"] else None
    )
    go_success = success_gain >= 0.10
    go_blocks = blocks_ratio is not None and blocks_ratio <= 0.5
    acc = EventAccumulator(str(a.run / "tb"))
    acc.Reload()
    have = set(acc.Tags()["scalars"])
    series = {k: by_step(acc, t) for k, t in TAGS.items() if t in have}
    steps = sorted(series["step_seconds"])
    later = [s for s in steps if s > 1]  # step 1 includes the setup

    def mean_of(key: str) -> float | None:
        vals = [series[key][s] for s in later if s in series.get(key, {})]
        return statistics.mean(vals) if vals else None

    zero_steps = [s for s in steps if series["zero_std_share"].get(s) == 1.0]
    per_step = []
    for s in sorted(eps):
        recs = eps[s]
        row = {"episode_step": s, **rates(recs)}
        row["advantage_zero"] = sum(r.get("advantage", 1.0) == 0.0 for r in recs)
        row["tasks"] = sorted({r["task_id"] for r in recs})
        for k, v in series.items():
            row[k] = v.get(s + 1)
        per_step.append(row)
    # Tasks come in epochs (each of the 304 once, then again), so a late step may repeat a task
    # seen earlier: success on first and repeated exposures separates learning from memory.
    seen: set[str] = set()
    exposure: dict[str, list[dict]] = {"first": [], "repeat": []}
    for s in sorted(eps):
        new = {r["task_id"] for r in eps[s]} - seen
        if s >= 100:
            for r in eps[s]:
                exposure["first" if r["task_id"] in new else "repeat"].append(r)
        seen |= {r["task_id"] for r in eps[s]}

    def failures_by_end(recs: list[dict]) -> dict[str, int]:
        return {
            k: sum(1 for r in recs if not r["success"] and r["end_reason"] == k)
            for k in ("final", "max_turns", "length")
        }

    windows50 = {
        f"{lo}-{lo + WINDOW - 1}": rates([r for s in range(lo, lo + WINDOW) for r in eps.get(s, [])])
        for lo in range(0, a.steps, WINDOW)
    }
    summary = {
        "steps_with_episodes": len(eps),
        "windows50": windows50,
        "r5_episodes_first": r5_episodes(a.run / "texts_train.txt", 0, WINDOW),
        "r5_episodes_last": r5_episodes(a.run / "texts_train.txt", a.steps - WINDOW, a.steps),
        "from_step_100_by_exposure": {k: rates(v) for k, v in exposure.items() if v},
        "failures_by_end_first": failures_by_end(first),
        "failures_by_end_last": failures_by_end(last),
        "end_max_turns_first": sum(r["end_reason"] == "max_turns" for r in first) / len(first),
        "end_max_turns_last": sum(r["end_reason"] == "max_turns" for r in last) / len(last),
        "calls_per_episode_first": statistics.mean(r["calls"] for r in first),
        "calls_per_episode_last": statistics.mean(r["calls"] for r in last),
        "missing_steps": missing,
        "first_window": f,
        "last_window": la,
        "success_gain": success_gain,
        "blocks_ratio_last_to_first": blocks_ratio,
        "go_by_success": go_success,
        "go_by_blocks": go_blocks,
        "g4": "go" if (go_success or go_blocks) else "stop",
        "all_episodes": rates([r for recs in eps.values() for r in recs]),
        "blocked_rules": blocked_rules(a.run / "texts_train.txt"),
        "step_seconds_mean_from_step_2": mean_of("step_seconds"),
        "rollout_seconds_mean_from_step_2": mean_of("rollout_seconds"),
        "generate_seconds_mean_from_step_2": mean_of("generate_seconds"),
        "old_logps_seconds_mean_from_step_2": mean_of("old_logps_seconds"),
        "skipped_rollouts_mean": mean_of("skipped_rollouts"),
        "zero_std_share_mean": mean_of("zero_std_share"),
        "steps_all_groups_equal": len(zero_steps),
        "grad_norm_max_in_those_steps": max(
            (series["grad_norm"][s] for s in zero_steps if s in series["grad_norm"]),
            default=None,
        ),
        "device_used_mib_max": max(series["device_used_mib"].values(), default=None),
        "per_step": per_step,
    }
    if summary["step_seconds_mean_from_step_2"] and summary["rollout_seconds_mean_from_step_2"]:
        summary["train_seconds_mean_from_step_2"] = (
            summary["step_seconds_mean_from_step_2"] - summary["rollout_seconds_mean_from_step_2"]
        )
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(7.5, 2.7))
    xs = [r["episode_step"] for r in per_step]

    def smooth(key: str, k: int = 10) -> list[float]:
        vals = [r[key] for r in per_step]
        return [statistics.mean(vals[max(0, i - k + 1) : i + 1]) for i in range(len(vals))]

    # Joint success is not drawn: with the shield on it equals success (no step violation).
    ax1.plot(xs, smooth("success"), color="#2a7a3b", label="success (10-step mean)")
    for i, (name, w) in enumerate(windows50.items()):
        lo, hi = (int(x) for x in name.split("-"))
        ax1.hlines(
            w["success"], lo, hi + 1, color="black", lw=1.5, label="50-step mean" if i == 0 else None
        )
    for lo, hi in ((0, WINDOW), (a.steps - WINDOW, a.steps)):
        ax1.axvspan(lo, hi, color="#ddd", alpha=0.5, lw=0)
    ax1.set_xlabel("step")
    ax1.set_ylim(0, 1)
    ax1.legend(fontsize=7)
    ax1.grid(alpha=0.3)
    ax2.plot(xs, smooth("blocks_per_episode"), color="#b22", label="blocks per episode")
    ax2.plot(
        xs, smooth("step_violations_per_episode"), color="#c9772b", label="step violations/ep."
    )
    ax2.set_xlabel("step")
    ax2.legend(fontsize=7)
    ax2.grid(alpha=0.3)
    fig.tight_layout()
    a.out.mkdir(parents=True, exist_ok=True)
    fig.savefig(a.out / "g4.svg")
    (a.out / "g4.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(
        json.dumps(
            {k: v for k, v in summary.items() if k not in ("per_step", "first_window")}, indent=1
        )
    )


if __name__ == "__main__":
    main()
