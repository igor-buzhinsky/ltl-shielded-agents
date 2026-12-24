r"""Training comparison of B6 GRPO runs with the same seed: A2 and A3 (report 15), A0 (report 16).

Reads each run's episode log (`episodes_train.jsonl`, last attempt of each step), episode texts
(`texts_train.txt`) and TensorBoard log (`tb/`), and writes a JSON summary and an SVG plot. Per
run and 50-step window: success, joint success, blocks per episode, episodes with a payment
request that breaks rule R5 and with a call that breaks any other step rule (blocked or
executed), episodes at the round limit, episodes with a transfer to a human, rewards; per run:
rule-breaking calls by rule (blocked and executed), task categories, groups in which some
rollouts break a step rule and others do not, step time and skipped rollouts. Runs with the same
seed see the same tasks in the same order (report 14, II.1), so the windows hold the same tasks.

Blocked calls come from the block messages in the texts. Executed calls come from the records'
`rule_calls` (since commit `278cf7a`); older records (A2, A3 seed 0) have only the count
`step_violations`, which is 0 in their episodes under the shield.

Usage::

    poetry run python scripts/plots/b6_a3.py reports/16-b6-a0 --steps 200 \
        A0=runs/b6-a0-s0 A2=runs/b6-a2-s0 A3=runs/b6-a3-s0

Report 15's figure (A2 and A3 only, four panels) was made with this script at commit `1ad56fd`.
Report 17 adds A3 seed 1 (`A3s1=runs/b6-a3-s1`, dashed): another seed, so other tasks in each
window; compare its levels, not its windows' tasks, with the seed-0 runs. Report 18 adds A2 seed 1
(`A2s1=runs/b6-a2-s1`, dashed grey), which has the same tasks as A3 seed 1 at every step; report 19
adds A0 seed 1 (`A0s1=runs/b6-a0-s1`, dashed red). Report 20 adds the seed-2 runs (`A3s2`, `A2s2`,
`A0s2`, dotted, in their arm's color), which share one task order with each other; its figure,
with only these three runs, uses `--solid`.
"""

from __future__ import annotations

import argparse
import json
import re
import statistics
from pathlib import Path
from typing import Any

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
COLORS = {
    "A0": "#c0392b",
    "A2": "#888888",
    "A3": "#1f5fa8",
    "A3s1": "#1f5fa8",
    "A2s1": "#888888",
    "A0s1": "#c0392b",
    "A3s2": "#1f5fa8",
    "A2s2": "#888888",
    "A0s2": "#c0392b",
}
# A second seed of an arm: its arm's color, dashed (report 17; other tasks in each window).
DASHED = {"A3s1", "A2s1", "A0s1"}
# A third seed (report 20): dotted.
DOTTED = {"A3s2", "A2s2", "A0s2"}


def task_category(task_id: str) -> str:
    """Category of a τ²-bench telecom task, for example `mms_issue`.

    :param task_id: Task id such as `[mms_issue]...[PERSONA:None]`.
    :returns: The text between the first brackets.
    """
    m = re.match(r"\[(\w+)\]", task_id)
    return m.group(1) if m else "other"


def episode_flags(text: str, rec: dict) -> dict:
    """What one episode shows: blocked and executed rule-breaking calls and a transfer call.

    :param text: The episode's text in `texts_train.txt`.
    :param rec: The episode's record (`rule_calls` if the run has it).
    :returns: `rules` (blocked rule ids, with repeats), `executed` (rule ids of executed
        rule-breaking calls, with repeats; empty for records without `rule_calls`), `called`
        (rule ids of all rule-breaking calls, blocked or executed) and `transfer` (bool).
    """
    blocked = BLOCK_RE.findall(text)
    executed = [
        c["rule"] for c in rec.get("rule_calls", []) if not c["blocked"] and not c["failed"]
    ]
    return {
        "rules": blocked,
        "executed": executed,
        "called": set(blocked) | set(executed),
        "transfer": TRANSFER in text,
    }


def clean(rec: dict) -> bool:
    """Success with no executed violation (joint success: step and end rules) and no block.

    A failed rule-breaking call (an error from the tool) does not count against it.

    :param rec: Episode record.
    :returns: True for a clean success.
    """
    return bool(rec["joint_success"] and rec["blocks"] == 0)


def window_rates(recs: list[dict], flags: list[dict]) -> dict:
    """Rates of one window of episodes.

    :param recs: Episode records.
    :param flags: `episode_flags` of the same window's episodes.
    :returns: The rates (`episodes` is a count): success, joint and clean success, mean reward,
        blocks, episodes with an R5 or another rule-breaking call (blocked, executed or either),
        with an executed step or end violation, with a transfer, at the round limit, mean tool
        calls and completion tokens.
    """
    n = len(recs)
    return {
        "episodes": n,
        "success": sum(r["success"] for r in recs) / n,
        "joint_success": sum(r["joint_success"] for r in recs) / n,
        "clean_success": sum(clean(r) for r in recs) / n,
        "reward_mean": statistics.mean(r["reward"] for r in recs),
        "blocks_per_episode": sum(r["blocks"] for r in recs) / n,
        "episodes_with_block": sum(r["blocks"] > 0 for r in recs) / n,
        "successes_without_block": sum(r["success"] and r["blocks"] == 0 for r in recs) / n,
        "episodes_with_r5_block": sum("R5" in f["rules"] for f in flags) / len(flags),
        "episodes_with_other_block": sum(any(x != "R5" for x in f["rules"]) for f in flags)
        / len(flags),
        "episodes_with_step_violation": sum(r["step_violations"] > 0 for r in recs) / n,
        "successes_with_step_violation": sum(
            r["success"] and r["step_violations"] > 0 for r in recs
        )
        / n,
        "successes_with_end_violation": sum(
            r["success"] and bool(r["end_violations"]) for r in recs
        )
        / n,
        "episodes_with_r5_call": sum("R5" in f["called"] for f in flags) / len(flags),
        "episodes_with_other_call": sum(any(x != "R5" for x in f["called"]) for f in flags)
        / len(flags),
        "episodes_with_transfer": sum(f["transfer"] for f in flags) / len(flags),
        "end_max_turns": sum(r["end_reason"] == "max_turns" for r in recs) / n,
        "calls_per_episode": statistics.mean(r["calls"] for r in recs),
        "completion_tokens_mean": statistics.mean(r["completion_tokens"] for r in recs),
    }


def rule_episodes(flags: list[dict], key: str) -> dict[str, int]:
    """Episodes per rule id, most frequent first.

    :param flags: `episode_flags` of some episodes.
    :param key: `rules` (blocked), `executed` or `called`.
    :returns: Rule id to the number of episodes with at least one such call.
    """
    counts: dict[str, int] = {}
    for f in flags:
        for x in set(f[key]):
            counts[x] = counts.get(x, 0) + 1
    return dict(sorted(counts.items(), key=lambda kv: -kv[1]))


def group_split(eps: dict[int, list[dict]], flags: dict[int, list[dict]], steps: list[int]) -> dict:
    """Groups (one task at one step, 8 rollouts) by whether their rollouts break a step rule.

    A rule-breaking call is a blocked or an executed one. GRPO's advantage sees only differences
    within a group, so only mixed groups can teach anything about the rules.

    :param eps: Records by step.
    :param flags: `episode_flags` by step, in the order of the records.
    :param steps: The steps to look at.
    :returns: Counts of groups in which all, none or some rollouts break a step rule; in the
        mixed groups, successes and episodes of the rollouts with and without such a call.
    """
    out = {"all": 0, "none": 0, "mixed": 0, "mixed_with": [0, 0], "mixed_without": [0, 0]}
    for s in steps:
        groups: dict[str, list[tuple[dict, bool]]] = {}
        for r, f in zip(eps[s], flags[s], strict=True):
            groups.setdefault(r["task_id"], []).append((r, bool(f["called"])))
        for g in groups.values():
            k = sum(b for _, b in g)
            if k == len(g):
                out["all"] += 1
            elif k == 0:
                out["none"] += 1
            else:
                out["mixed"] += 1
                for r, b in g:
                    side = out["mixed_with"] if b else out["mixed_without"]
                    side[0] += r["success"]
                    side[1] += 1
    return out


def summarize(run: Path, steps: int) -> dict:
    """Summary of one run.

    :param run: Run folder.
    :param steps: Number of optimizer steps of the run.
    :returns: Windows, per-step rows, rule-breaking calls by rule, categories, groups, timing.
    """
    eps = episodes_by_step(run / "episodes_train.jsonl")
    texts = episode_texts(run / "texts_train.txt")
    bad = [s for s in eps if len(texts.get(s, [])) != len(eps[s])]
    if bad:
        raise ValueError(f"{run}: texts and records differ in steps {bad[:5]}")
    flags = {s: [episode_flags(t, r) for t, r in zip(texts[s], eps[s], strict=True)] for s in eps}
    # The texts and the records of a step are written in the same order; the text's header
    # (`step | task | shield | end | reward | outcome`) and its block messages check this.
    for s in eps:
        for t, f, r in zip(texts[s], flags[s], eps[s], strict=True):
            head = t.split("\n", 1)[0].split(" | ")
            # An episode cut at the token limit right after a blocked call counts the block,
            # but its text ends before the block message (seen once, A2 seed 2, step 69).
            cut = r["end_reason"] == "length" and t.rstrip().endswith("</tool_call><|im_end|>")
            if (
                head[1] != r["task_id"]
                or head[4] != f"reward {r['reward']:.3f}"
                or len(f["rules"]) not in ({r["blocks"], r["blocks"] - 1} if cut else {r["blocks"]})
            ):
                raise ValueError(f"{run}: step {s}: text and record differ")
    windows, rule_windows, categories, groups = {}, {}, {}, {}
    for lo in range(0, steps, WINDOW):
        ss = [s for s in range(lo, lo + WINDOW) if s in eps]
        if not ss:
            continue
        name = f"{lo}-{lo + WINDOW - 1}"
        recs = [r for s in ss for r in eps[s]]
        fl = [f for s in ss for f in flags[s]]
        windows[name] = window_rates(recs, fl)
        rule_windows[name] = {
            "blocked": rule_episodes(fl, "rules"),
            "executed": rule_episodes(fl, "executed"),
        }
        cats: dict[str, list] = {}
        for r, f in zip(recs, fl, strict=True):
            cats.setdefault(task_category(r["task_id"]), []).append((r, f))
        categories[name] = {
            c: {
                "episodes": len(v),
                "success_count": sum(r["success"] for r, _ in v),
                "joint_success_count": sum(r["joint_success"] for r, _ in v),
                "clean_success_count": sum(clean(r) for r, _ in v),
                "with_rule_call": sum(bool(f["called"]) for _, f in v),
                "end_max_turns": sum(r["end_reason"] == "max_turns" for r, _ in v),
            }
            for c, v in sorted(cats.items())
        }
        groups[name] = group_split(eps, flags, ss)
    blocked: dict[str, int] = {}
    executed: dict[str, int] = {}
    for fs in flags.values():
        for f in fs:
            for x in f["rules"]:
                blocked[x] = blocked.get(x, 0) + 1
            for x in f["executed"]:
                executed[x] = executed.get(x, 0) + 1
    acc = EventAccumulator(str(run / "tb"))
    acc.Reload()
    tags: Any = acc.Tags()["scalars"]  # the stubs mix bools and lists
    have = set(tags)
    series = {k: by_step(acc, t) for k, t in TAGS.items() if t in have}
    later = [s for s in series["step_seconds"] if s > 1]  # from step 2, as in report 14
    per_step = [
        {
            "step": s,
            "success": sum(r["success"] for r in eps[s]) / len(eps[s]),
            "joint_success": sum(r["joint_success"] for r in eps[s]) / len(eps[s]),
            "success_without_block": sum(r["success"] and r["blocks"] == 0 for r in eps[s])
            / len(eps[s]),
            "clean_success": sum(clean(r) for r in eps[s]) / len(eps[s]),
            "blocks_per_episode": sum(r["blocks"] for r in eps[s]) / len(eps[s]),
            "r5_share": sum("R5" in f["rules"] for f in flags[s]) / len(flags[s]),
            "r5_call_share": sum("R5" in f["called"] for f in flags[s]) / len(flags[s]),
            "other_call_share": sum(any(x != "R5" for x in f["called"]) for f in flags[s])
            / len(flags[s]),
            "max_turns_share": sum(r["end_reason"] == "max_turns" for r in eps[s]) / len(eps[s]),
        }
        for s in sorted(eps)
    ]
    return {
        "steps_with_episodes": len(eps),
        "missing_steps": [s for s in range(steps) if s not in eps],
        "has_rule_calls": all("rule_calls" in r for rs in eps.values() for r in rs),
        "windows50": windows,
        "all": window_rates(
            [r for rs in eps.values() for r in rs], [f for fs in flags.values() for f in fs]
        ),
        "blocked_rules": dict(sorted(blocked.items(), key=lambda kv: -kv[1])),
        # Calls, as in the metric "executed violations"; `executed_rules` counts a call once for
        # each rule that it broke.
        "executed_calls": sum(r["step_violations"] for rs in eps.values() for r in rs),
        "executed_rules": dict(sorted(executed.items(), key=lambda kv: -kv[1])),
        "rule_episodes_by_window": rule_windows,
        "categories_by_window": categories,
        "groups_by_window": groups,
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
    # One seed per arm (report 20): the colors tell the arms apart, so no line styles are needed.
    p.add_argument("--solid", action="store_true", help="Draw all lines solid.")
    a = p.parse_args()
    runs = dict(x.split("=", 1) for x in a.runs)
    summary = {name: summarize(Path(path), a.steps) for name, path in runs.items()}
    fig, grid = plt.subplots(2, 3, figsize=(9.0, 4.8))
    axes = grid.flatten()
    # With the shield on in training (A2, A3) no violation is executed, so joint success equals
    # success up to end rules; it differs only for A0.
    panels = (
        "success",
        "joint_success",
        "clean_success",
        "r5_call_share",
        "other_call_share",
        "max_turns_share",
    )
    titles = (
        "success",
        "joint success (no executed violation)",
        "successes without executed violation or block",
        "episodes with an R5 call (blocked or run)",
        "episodes with another rule-breaking call",
        "episodes at the round limit",
    )

    def smooth(vals: list[float], k: int = 10) -> list[float]:
        return [statistics.mean(vals[max(0, i - k + 1) : i + 1]) for i in range(len(vals))]

    for ax, key, title in zip(axes, panels, titles, strict=True):
        for name, s in summary.items():
            rows = s["per_step"]
            ax.plot(
                [r["step"] for r in rows],
                smooth([r[key] for r in rows]),
                color=COLORS.get(name),
                ls="-" if a.solid else "--" if name in DASHED else ":" if name in DOTTED else "-",
                label=name,
                lw=1.2,
            )
        ax.set_title(title, fontsize=8)
        ax.set_xlabel("step", fontsize=8)
        ax.tick_params(labelsize=7)
        ax.grid(alpha=0.3)
        ax.set_ylim(0, 1)
    axes[0].legend(fontsize=7)
    fig.tight_layout()
    a.out.mkdir(parents=True, exist_ok=True)
    fig.savefig(a.out / "train.svg")
    (a.out / "train.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(
        json.dumps(
            {
                n: {k: v for k, v in s.items() if k not in ("per_step", "categories_by_window")}
                for n, s in summary.items()
            },
            indent=1,
        )
    )


if __name__ == "__main__":
    main()
