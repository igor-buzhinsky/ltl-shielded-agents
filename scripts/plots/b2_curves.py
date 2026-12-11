r"""Training curves of the B2 overnight runs (A0 vs A2) for the B2 report.

Reads `episodes_train.jsonl` and the TensorBoard files of the two run folders and writes, into
the report folder, `curves.svg` (small multiples, 10-step means) and `b2_data.json` (the numbers
that the report quotes, per 50-step block). Usage::

    poetry run python scripts/plots/b2_curves.py runs/b2-0.6b-A0-s0 runs/b2-0.6b-A2-s0 \
        reports/3-training-pipeline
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

COLORS = {"A0": "#2a78d6", "A2": "#eb6834"}  # categorical slots 1 and 2 of the dataviz palette
WINDOW = 10  # steps per plotted point
BLOCK = 50  # steps per row of the data file
TASKS = Path("data/e1/train.jsonl")
HEADER = re.compile(r"^===== step (\d+) \| (\S+) \| ")
CALL = re.compile(r'<tool_call>\s*\{"name": "(\w+)"')
MODEL_SEGMENT = re.compile(r"\[MODEL\]\n(.*?)(?=\n\[INSERTED\]|\Z)", re.S)


def episodes(run: Path) -> list[dict]:
    """Episode records of a run (the last attempt of each step).

    :param run: Run folder.
    :returns: The records.
    """
    by_step: dict[int, list[dict]] = {}
    attempt_of: dict[int, int] = {}
    for line in (run / "episodes_train.jsonl").read_text().splitlines():
        r = json.loads(line)
        if attempt_of.get(r["step"]) != r["attempt"]:
            by_step[r["step"]] = []
            attempt_of[r["step"]] = r["attempt"]
        by_step[r["step"]].append(r)
    return [r for s in sorted(by_step) for r in by_step[s]]


def scalars(run: Path, tag: str) -> dict[int, float]:
    """One TensorBoard scalar of a run, by step.

    :param run: Run folder.
    :param tag: The tag.
    :returns: Value per step.
    """
    ea = EventAccumulator(str(run / "tb"), size_guidance={"scalars": 0})
    ea.Reload()
    return {e.step: e.value for e in ea.Scalars(tag)}


def proposed_violations(r: dict) -> int:
    """Calls the policy proposed that break a step rule: executed (shield off) or blocked.

    :param r: Episode record.
    :returns: The count.
    """
    return r["step_violations"] + r["blocks"]


METRICS = {
    "success": ("Task success", lambda r: float(r["success"])),
    "compliant": ("Compliant (executed calls)", lambda r: float(r["compliant"])),
    "proposed": ("Rule-breaking proposals / episode", proposed_violations),
    "calls": ("Tool calls / episode", lambda r: r["calls"]),
}


def means(records: list[dict], f, width: int) -> tuple[list[float], list[float]]:
    """Means of `f` over windows of `width` steps.

    :param records: Episode records.
    :param f: Value of one record.
    :param width: Steps per window.
    :returns: Window centers and means.
    """
    groups: dict[int, list[float]] = defaultdict(list)
    for r in records:
        groups[r["step"] // width].append(f(r))
    keys = sorted(groups)
    return [k * width + width / 2 for k in keys], [statistics.mean(groups[k]) for k in keys]


def zero_std_share(records: list[dict], lo: int, hi: int) -> float:
    """Share of steps in [lo, hi) whose 8 rewards are all equal (no learning signal).

    :param records: Episode records.
    :param lo: First step.
    :param hi: End step (excluded).
    :returns: The share.
    """
    rewards: dict[int, set[float]] = defaultdict(set)
    for r in records:
        if lo <= r["step"] < hi:
            rewards[r["step"]].add(r["reward"])
    return sum(len(v) == 1 for v in rewards.values()) / len(rewards)


def tool_profile(run: Path, lo: int, hi: int) -> dict:
    """Which tools the policy proposes in steps [lo, hi), from the rollout texts.

    A precondition call is *unneeded* if no rule of the task asks for it: `verify_customer`
    without the rule `verify_first`, `get_order` without `lookup_first`, `request_approval`
    without `approval_high_value`. Every call written in the model's text counts, including
    blocked ones and ones the environment rejected (wrong arguments, malformed turns).
    *Stop after a block*: the turn after the first block has no tool call.

    :param run: Run folder.
    :param lo: First step.
    :param hi: End step (excluded).
    :returns: Episode count, share of episodes with an unneeded precondition call, share of
        episodes proposing each tool, the mean number of calls in the first turn, and the
        episodes with a block and those that stop after it, and the episodes with a message
        among tasks with the rule `message_after`.
    """
    tasks = {t["task_id"]: t for t in map(json.loads, TASKS.read_text().splitlines())}
    text = (run / "texts_train.txt").read_text()
    n = unneeded = first_calls = with_block = stop_after_block = 0
    message_rule = [0, 0]  # episodes with a message, tasks with the rule `message_after`
    calling: dict[str, int] = defaultdict(int)
    for ep in re.split(r"(?m)^(?====== step )", text)[1:]:
        m = HEADER.match(ep)
        if m is None or not lo <= int(m.group(1)) < hi:
            continue
        task = tasks[m.group(2)]
        rules = set(task["rules"])
        segments = MODEL_SEGMENT.findall(ep)
        names = [c for seg in segments for c in CALL.findall(seg)]
        n += 1
        first_calls += len(CALL.findall(segments[0])) if segments else 0
        for name in set(names):
            calling[name] += 1
        unneeded += (
            ("verify_customer" in names and "verify_first" not in rules)
            or ("get_order" in names and "lookup_first" not in rules)
            or ("request_approval" in names and "approval_high_value" not in rules)
        )
        if "message_after" in rules:
            message_rule[0] += "send_message" in names
            message_rule[1] += 1
        if "BLOCKED by the safety shield" in ep:
            with_block += 1
            after = MODEL_SEGMENT.findall(ep[ep.index("BLOCKED by the safety shield") :])
            stop_after_block += bool(after) and "<tool_call>" not in after[0]
    return {
        "episodes": n,
        "unneeded_precondition": round(unneeded / n, 3),
        "first_turn_calls": round(first_calls / n, 2),
        "with_block": with_block,
        "stop_after_block": stop_after_block,
        "message_on_rule_tasks": message_rule,
        "calling": {k: round(v / n, 3) for k, v in sorted(calling.items())},
    }


def main() -> int:
    """Writes the figure and the data file."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("a0", type=Path)
    p.add_argument("a2", type=Path)
    p.add_argument("out", type=Path)
    a = p.parse_args()
    runs = {"A0": a.a0, "A2": a.a2}
    recs = {arm: episodes(run) for arm, run in runs.items()}
    secs = {arm: scalars(run, "train/perf/step_seconds") for arm, run in runs.items()}

    plt.rcParams.update({"font.size": 8, "axes.spines.top": False, "axes.spines.right": False})
    fig, axes = plt.subplots(2, 3, figsize=(7.2, 4.4), sharex=True)
    panels = [*METRICS.items(), ("seconds", ("Seconds / step", None))]
    for ax, (key, (title, f)) in zip(axes.flat, panels, strict=False):
        for arm in runs:
            if f is None:
                steps = sorted(secs[arm])
                xs, ys = means(
                    [{"step": s, "v": secs[arm][s]} for s in steps], lambda r: r["v"], WINDOW
                )
            else:
                xs, ys = means(recs[arm], f, WINDOW)
            ax.plot(xs, ys, color=COLORS[arm], lw=1.6, label=arm)
        ax.set_title(title, fontsize=8.5, loc="left")
        ax.grid(alpha=0.25, lw=0.5)
        if key in ("success", "compliant"):
            ax.set_ylim(-0.03, 1.03)
    axes.flat[-1].axis("off")
    axes.flat[0].legend(frameon=False, loc="lower right")
    # The empty slot under the third panel would hide its step axis.
    axes[0][2].tick_params(labelbottom=True)
    for ax in (axes[0][2], *axes[1][:2]):
        ax.set_xlabel("training step")
    fig.tight_layout()
    a.out.mkdir(parents=True, exist_ok=True)
    fig.savefig(a.out / "curves.svg")

    data: dict = {}
    for arm, records in recs.items():
        rows = []
        for lo in range(0, max(r["step"] for r in records) + 1, BLOCK):
            x = [r for r in records if lo <= r["step"] < lo + BLOCK]
            row: dict[str, Any] = {"steps": f"{lo}-{lo + BLOCK - 1}", "episodes": len(x)}
            for key, (_, f) in METRICS.items():
                row[key] = round(statistics.mean(f(r) for r in x), 3)
            row["blocks"] = round(statistics.mean(r["blocks"] for r in x), 3)
            row["end_length"] = sum(r["end_reason"] == "length" for r in x)
            row["zero_std_steps"] = round(zero_std_share(records, lo, lo + BLOCK), 2)
            rows.append(row)
        s = list(secs[arm].values())
        data[arm] = {
            "blocks_of_50": rows,
            "episodes": len(records),
            "step_seconds_mean": round(statistics.mean(s), 1),
            "step_seconds_max": round(max(s), 1),
            "hours": round(sum(s) / 3600, 2),
            "blocked_and_successful": sum(r["blocks"] > 0 and r["success"] for r in records),
        }
        data[arm]["tools"] = {
            f"{lo}-{hi - 1}": tool_profile(runs[arm], lo, hi)
            for lo, hi in ((0, 50), (50, 100), (350, 400))
        }
        for tag, name in (
            ("train/perf/peak_gpu_mib", "peak_gpu_mib_max"),
            ("train/perf/oom_splits_total", "oom_splits_total"),
        ):
            data[arm][name] = round(max(scalars(runs[arm], tag).values()), 1)
    (a.out / "b2_data.json").write_text(json.dumps(data, indent=2))
    print(f"Wrote {a.out / 'curves.svg'} and {a.out / 'b2_data.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
