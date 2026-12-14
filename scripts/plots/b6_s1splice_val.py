r"""Validation joint success of S1-splice and S1-keep next to the GRPO arms (report 21).

Reads the `val.json` that `b6_g4_val.py` writes and draws, per method, one dot per seed for
joint success with the shield off (filled) and on (open), out of 160 episodes; the SFT start is
a dashed line. Also writes the numbers drawn, as a table, to `val_table.json`, with the per-task
sign tests of S1-splice against each GRPO arm (joint success, shield off), seed by seed and pooled
over the seeds. The pooled test treats the task-seed pairs as independent, although the tasks
repeat over seeds: it is a rough summary, not a planned test. Since Part V of report 21 also
S1-keep (the control without splicing): its sign tests against S1-splice and the GRPO arms of the
same seed, and per method, seed and mode the episodes with an R5 call (a payment request for a
bill that is not overdue) and the joint successes and R5 episodes in the three service tasks
where most GRPO adapters pay undue bills.

Usage::

    poetry run python scripts/plots/b6_s1splice_val.py reports/21-b6-s1-splice
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import matplotlib

matplotlib.use("svg")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)

# Method → labels of its seeds 0, 1, 2 in `val.json`.
METHODS = {
    "A0": ["a0", "a0s1", "a0s2"],
    "A2": ["a2", "a2s1", "a2s2"],
    "A3": ["a3", "a3s1", "a3s2"],
    "S1-splice": ["s1s0", "s1s1", "s1s2"],
    "S1-keep": ["s1k0", "s1k1", "s1k2"],
}
COLORS = {
    "A0": "#c0392b",
    "A2": "#888888",
    "A3": "#1f5fa8",
    "S1-splice": "#2e8b57",
    "S1-keep": "#d68910",
}
# The validation service tasks without an overdue bill: most GRPO adapters send a payment
# request in all their episodes and pay a bill that is not due (report 20).
SERVICE_TASKS = (
    "[service_issue]airplane_mode_on|break_apn_settings[PERSONA:Hard]",
    "[service_issue]airplane_mode_on|break_apn_settings|lock_sim_card_pin[PERSONA:None]",
    "[service_issue]airplane_mode_on|lock_sim_card_pin|unseat_sim_card[PERSONA:Hard]",
)
MARKERS = ["o", "s", "^"]  # seeds 0, 1, 2


def table(val: dict) -> dict:
    """Joint success and success per method, seed and shield mode.

    :param val: The content of `val.json`.
    :returns: `{method: {seed: {mode: counts}}}` for the seeds present; counts are joint
        success, success, episodes with an R5 call, and joint successes and R5 episodes in the
        three service tasks.
    """
    out: dict = {}
    for method, labels in METHODS.items():
        for seed, label in enumerate(labels):
            if label not in val:
                continue
            out.setdefault(method, {})[str(seed)] = {
                mode: counts(val[label][mode]) for mode in ("off", "block_warn")
            }
    out["SFT start"] = {
        mode: {k: val["sft"][mode][k]["k"] for k in ("joint_success", "success")}
        for mode in val["sft"]
        if mode in ("off", "block_warn")
    }
    return out


def counts(summary: dict) -> dict:
    """The counts drawn and tabled for one run and mode.

    :param summary: One mode of one run in `val.json`.
    :returns: Joint success, success, R5 episodes, and joint successes and R5 episodes in the
        service tasks.
    """
    out = {k: summary[k]["k"] for k in ("joint_success", "success", "with_r5_call")}
    out["service_joint_success"] = sum(
        summary["per_task_joint_successes"][t] for t in SERVICE_TASKS
    )
    out["service_r5"] = sum(summary["per_task_r5_calls"][t] for t in SERVICE_TASKS)
    return out


def sign_p(a: int, b: int) -> float:
    """Exact two-sided sign test.

    :param a: Pairs where the first method is better.
    :param b: Pairs where the second method is better.
    :returns: The p-value.
    """
    n = a + b
    if n == 0:
        return 1.0
    tail = sum(math.comb(n, i) for i in range(min(a, b) + 1)) / 2**n
    return min(1.0, 2 * tail)


def versus(val: dict, arm: str, seeds: list[int], first: str = "S1-splice") -> dict:
    """One method against another of the same seeds, per task (joint success, shield off).

    :param val: The content of `val.json`.
    :param arm: The second method, for example `A3`.
    :param seeds: The seeds to pool.
    :param first: The first method.
    :returns: Tasks where `first` is better, worse, equal, and the sign-test p-value.
    """
    better = worse = equal = 0
    for s in seeds:
        a, b = METHODS[first][s], METHODS[arm][s]
        # `b6_g4_val.py` keys a test "<x>-<y>-<mode>" in the order of its arguments; `better`
        # counts x.
        if f"{a}-{b}-off" in val["sign_tests"]:
            t = val["sign_tests"][f"{a}-{b}-off"]["joint_successes"]
            better += t["better"]
            worse += t["worse"]
        else:
            t = val["sign_tests"][f"{b}-{a}-off"]["joint_successes"]
            better += t["worse"]
            worse += t["better"]
        equal += t["equal"]
    return {"better": better, "worse": worse, "equal": equal, "p": sign_p(better, worse)}


def main(folder: Path) -> None:
    """Draws `val_s1splice.svg` and writes `val_table.json` in the report folder.

    :param folder: The report folder with `val.json`.
    """
    val = json.loads((folder / "val.json").read_text())
    t = table(val)
    seeds = [s for s in range(3) if METHODS["S1-splice"][s] in val]
    t["sign_tests_vs_s1splice"] = {
        arm: {
            **{f"seed {s}": versus(val, arm, [s]) for s in seeds},
            "pooled": versus(val, arm, seeds),
            "pooled seeds 1-2": versus(val, arm, [s for s in seeds if s > 0]),
        }
        for arm in ("A0", "A2", "A3")
    }
    keep_seeds = [s for s in range(3) if METHODS["S1-keep"][s] in val]
    if keep_seeds:
        t["sign_tests_s1keep_vs"] = {
            arm: {
                **{f"seed {s}": versus(val, arm, [s], "S1-keep") for s in keep_seeds},
                "pooled": versus(val, arm, keep_seeds, "S1-keep"),
            }
            for arm in ("S1-splice", "A0", "A2", "A3")
        }
    (folder / "val_table.json").write_text(json.dumps(t, indent=1))
    fig, ax = plt.subplots(figsize=(7.2, 3.2))
    for x, method in enumerate(METHODS):
        for seed, modes in t.get(method, {}).items():
            s = int(seed)
            dx = (s - 1) * 0.2
            off = modes["off"]["joint_success"]
            on = modes["block_warn"]["joint_success"]
            ax.plot(x + dx - 0.04, off, MARKERS[s], color=COLORS[method], ms=7)
            ax.plot(x + dx + 0.04, on, MARKERS[s], color=COLORS[method], ms=7, mfc="none")
    sft = t["SFT start"]["off"]["joint_success"]
    ax.axhline(sft, color="black", ls="--", lw=0.8)
    ax.text(0.5, sft + 3, "SFT start (off)", ha="center", fontsize=8)
    ax.set_xticks(range(len(METHODS)), list(METHODS))
    ax.set_xlim(-0.5, len(METHODS) - 0.5)
    ax.set_ylim(0, 165)
    ax.set_ylabel("joint success (of 160)")
    handles = [
        plt.Line2D([], [], marker=m, color="black", ls="", label=f"seed {i}")
        for i, m in enumerate(MARKERS)
    ]
    handles += [
        plt.Line2D([], [], marker="o", color="black", ls="", label="shield off"),
        plt.Line2D([], [], marker="o", color="black", mfc="none", ls="", label="shield on"),
    ]
    ax.legend(handles=handles, fontsize=7, loc="lower right", ncol=2)
    ax.grid(axis="y", lw=0.3)
    fig.tight_layout()
    fig.savefig(folder / "val_s1splice.svg")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
