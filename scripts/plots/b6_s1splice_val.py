r"""Validation joint success of S1-splice next to the GRPO arms (report 21).

Reads the `val.json` that `b6_g4_val.py` writes and draws, per method, one dot per seed for
joint success with the shield off (filled) and on (open), out of 160 episodes; the SFT start is
a dashed line. Also writes the numbers drawn, as a table, to `val_table.json`, with the per-task
sign tests of S1-splice against each GRPO arm (joint success, shield off), seed by seed and pooled
over the seeds. The pooled test treats the task-seed pairs as independent, although the tasks
repeat over seeds: it is a rough summary, not a planned test.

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
}
COLORS = {"A0": "#c0392b", "A2": "#888888", "A3": "#1f5fa8", "S1-splice": "#2e8b57"}
MARKERS = ["o", "s", "^"]  # seeds 0, 1, 2


def table(val: dict) -> dict:
    """Joint success and success per method, seed and shield mode.

    :param val: The content of `val.json`.
    :returns: `{method: {seed: {mode: {"joint_success": k, "success": k}}}}`, for the seeds present.
    """
    out: dict = {}
    for method, labels in METHODS.items():
        for seed, label in enumerate(labels):
            if label not in val:
                continue
            out.setdefault(method, {})[str(seed)] = {
                mode: {k: val[label][mode][k]["k"] for k in ("joint_success", "success")}
                for mode in ("off", "block_warn")
            }
    out["SFT start"] = {
        mode: {k: val["sft"][mode][k]["k"] for k in ("joint_success", "success")}
        for mode in val["sft"]
        if mode in ("off", "block_warn")
    }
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


def versus(val: dict, arm: str, seeds: list[int]) -> dict:
    """S1-splice against one GRPO arm of the same seeds, per task (joint success, shield off).

    :param val: The content of `val.json`.
    :param arm: `A0`, `A2` or `A3`.
    :param seeds: The seeds to pool.
    :returns: Tasks where S1-splice is better, worse, equal, and the sign-test p-value.
    """
    better = worse = equal = 0
    for s in seeds:
        # `b6_g4_val.py` keys a test "<first>-<second>-<mode>"; `better` counts the first.
        t = val["sign_tests"][f"{METHODS[arm][s]}-{METHODS['S1-splice'][s]}-off"]
        t = t["joint_successes"]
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
    (folder / "val_table.json").write_text(json.dumps(t, indent=1))
    fig, ax = plt.subplots(figsize=(6.4, 3.2))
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
