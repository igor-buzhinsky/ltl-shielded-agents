"""Figure of report 30: joint success on E1 test for the five kinds of SFT data (B7).

Two panels: the tasks with the approval rule and the other tasks. Per method, a small mark is one
seed and a large mark the mean, without the shield and with it. The length of the line between the
two means is the mean gap. Reads `baselines.json`, written by `b7_baselines.py`.

Usage::

    poetry run python scripts/plots/b7_baselines_plot.py reports/30-finding-1-baselines
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import matplotlib.pyplot as plt
from matplotlib.axes import Axes

METHODS = {
    "cut": "blocks\ncut",
    "kept": "blocks\nkept",
    "drop": "blocked\nepisodes\ndropped",
    "A1src": "source:\ncompliance\nreward",
    "A0src": "source:\nno shield",
}
PANELS = {"approval tasks": "with the approval rule", "other tasks": "without it"}
# Mode -> color, marker and legend text.
MODES = {
    "off": ("#257de0", "o", "without the shield"),
    "block_warn": ("#f47230", "s", "with the shield"),
}
KEYS = {"off": "off", "block_warn": "on"}


def draw_panel(ax: Axes, rates: dict, title: str) -> None:
    """Draws the methods of one group of tasks.

    :param ax: The axes to draw into.
    :param rates: Method -> rates of this group, from `baselines.json`.
    :param title: Panel title.
    """
    for x, method in enumerate(METHODS):
        entry = rates[method]
        ends = [entry[key]["mean"] for key in KEYS.values()]
        ax.plot([x, x], ends, color="#52514e", lw=1.2, zorder=2)
        for mode, (color, marker, _) in MODES.items():
            seeds = [seed[KEYS[mode]] for seed in entry["seeds"].values()]
            ax.scatter([x - 0.22] * len(seeds), seeds, s=11, color=color, marker=marker, alpha=0.55)
            mean = entry[KEYS[mode]]["mean"]
            ax.scatter(x, mean, s=48, color=color, marker=marker, edgecolor="white", zorder=3)
            offset = -0.012 if mode == "off" else 0.012  # apart when the two means are close
            side = "top" if mode == "off" else "bottom"
            ax.text(x + 0.14, mean + offset, f"{mean:.2f}", va=side, fontsize=8, color="#0b0b0b")
    ax.set_xticks(range(len(METHODS)), list(METHODS.values()), fontsize=7.5)
    ax.set_xlim(-0.5, len(METHODS) - 0.4)
    ax.set_ylim(0, 1.05)
    ax.set_title(title, fontsize=9.5)
    ax.spines[["top", "right"]].set_visible(False)
    ax.tick_params(axis="both", length=0, labelsize=7.5)
    ax.grid(axis="y", color="#e4e4e4", lw=0.6)
    ax.set_axisbelow(True)


def main() -> None:
    """Writes the figure."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="Report folder with `baselines.json`")
    folder = parser.parse_args().folder
    test = json.loads((folder / "baselines.json").read_text())["test"]
    counts = {
        "approval tasks": test["approval_tasks"],
        "other tasks": test["tasks"] - test["approval_tasks"],
    }
    # Fixed ids, so that the file rebuilds byte for byte.
    plt.rcParams["svg.hashsalt"] = "b7-baselines"
    fig, axes = plt.subplots(1, 2, figsize=(7.4, 3.3), sharey=True)
    for ax, (group, title) in zip(axes, PANELS.items(), strict=True):
        draw_panel(ax, test["rates"][group], f"{counts[group]} tasks {title}")
    axes[0].set_ylabel("joint success", fontsize=8.5)
    handles = [
        plt.Line2D([], [], color=color, marker=marker, ls="", ms=6, label=label)
        for color, marker, label in MODES.values()
    ]
    fig.legend(handles=handles, loc="lower center", ncol=2, frameon=False, fontsize=8)
    fig.tight_layout(rect=(0, 0.06, 1, 1))
    fig.savefig(folder / "baselines.svg", metadata={"Date": None})
    print(f"Wrote {folder / 'baselines.svg'}")


if __name__ == "__main__":
    main()
