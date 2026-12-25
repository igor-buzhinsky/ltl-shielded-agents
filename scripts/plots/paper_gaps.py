"""The figure of the gaps in the main text of the paper, from data files only.

The gap is joint success with the shield on minus joint success with the shield off, on the
test tasks. One panel per environment. Each has two pairs of methods: SFT with the blocked
calls kept and cut (Finding 1), and GRPO with free blocks and with a cost per block
(Finding 2). A thin line joins the two gaps of one seed, a thick line joins the two means. A
dashed line gives the gap of the model before the training (one run): the untrained model on
E1, the SFT start on E2.

Reads `reports/26-b7-e1-seeds/b7_frame.json` (E1, six seeds) and
`reports/22-b6-test/test.json` (E2, three seeds), the files behind the paper's two main
tables, and `reports/29-paper-review/untrained_e1.json` (the untrained model on E1). Writes
`docs/paper/figures/gaps.pdf`. No number is typed by hand.

Usage::

    poetry run python scripts/plots/paper_gaps.py
"""

from __future__ import annotations

import json
import statistics
from pathlib import Path

import matplotlib.pyplot as plt
from matplotlib.axes import Axes
from paper_e1 import FRAME, UNTRAINED, frame_values
from paper_e1 import OUT as PAPER
from paper_e1 import SEEDS as E1_SEEDS
from paper_e2 import SEEDS as E2_SEEDS
from paper_e2 import TEST, TEST_EPISODES, test_gap, test_run

FIGURE = PAPER / "figures/gaps.pdf"
# Pairs of method codes (left, right), the title of the pair and the two tick labels.
PAIRS = (
    (("S1-keep", "S1-splice"), "SFT", ("blocks\nkept", "blocks\ncut")),
    (("A2", "A3"), "GRPO with the shield", ("free\nblocks", "block\ncost")),
)
SFT_START = "g2-sft-qwen3-4b"  # its run in `test.json`
SEED_COLOR = "#8a8a8a"
MEAN_COLOR = "#1a1a1a"
BEFORE_COLOR = "#2a78d6"


def gaps(frame: dict, test: dict) -> dict[str, dict[str, list[float]]]:
    """The gap per environment, method and seed, as a rate.

    :param frame: Contents of `b7_frame.json`.
    :param test: Contents of `test.json`.
    :returns: Panel title -> method code -> one gap per seed.
    """
    codes = [code for pair, _, _ in PAIRS for code in pair]
    return {
        f"E1: order desk ({len(E1_SEEDS)} seeds)": {
            c: frame_values(frame, f"gap {c}") for c in codes
        },
        f"E2: τ²-bench telecom ({len(E2_SEEDS)} seeds)": {
            c: [test_gap(test, c, s) / TEST_EPISODES for s in E2_SEEDS] for c in codes
        },
    }


def gaps_before(untrained: dict, test: dict) -> list[float]:
    """The gap of the model before the training, per panel, as a rate.

    :param untrained: Contents of `untrained_e1.json`.
    :param test: Contents of `test.json`.
    :returns: The gap of the untrained model on E1 and of the SFT start on E2.
    """
    start = test_run(test, SFT_START)
    episodes = start["block_warn"]["joint_success"]["k"] - start["off"]["joint_success"]["k"]
    return [untrained["joint_success"]["gap"], episodes / TEST_EPISODES]


def draw_panel(ax: Axes, title: str, values: dict[str, list[float]], before: float) -> None:
    """Draws the two pairs of one environment.

    :param ax: The axes to draw into.
    :param title: Panel title.
    :param values: Method code -> one gap per seed.
    :param before: The gap of the model before the training.
    """
    ax.axhline(before, color=BEFORE_COLOR, lw=1.0, ls=(0, (4, 3)), zorder=1)
    # The label stands between the two pairs, where no line or point is.
    ax.text(
        1.35, before + 0.02, f"before: {before:.2f}", color=BEFORE_COLOR, ha="center", fontsize=7.5
    )
    ticks: list[float] = []
    labels: list[str] = []
    for i, ((left, right), pair_title, names) in enumerate(PAIRS):
        x = (2.0 * i, 2.0 * i + 1)
        for a, b in zip(values[left], values[right], strict=True):
            ax.plot(x, (a, b), color=SEED_COLOR, lw=0.9, marker="o", ms=3.5, zorder=2)
        means = (statistics.mean(values[left]), statistics.mean(values[right]))
        ax.plot(x, means, color=MEAN_COLOR, lw=2.4, marker="o", ms=6, zorder=3)
        for mean, at, side in ((means[0], x[0] - 0.12, "right"), (means[1], x[1] + 0.12, "left")):
            # The white box keeps the dashed line out of the number.
            ax.text(
                at,
                mean,
                f"{mean:.2f}",
                ha=side,
                va="center",
                fontsize=8,
                bbox={"facecolor": "white", "edgecolor": "none", "pad": 0.6},
                zorder=2.5,
            )
        ax.text(sum(x) / 2, 1.03, pair_title, ha="center", va="bottom", fontsize=8.5)
        ticks += x
        labels += names
    ax.axhline(0, color="#555555", lw=0.8)
    ax.set_xticks(ticks, labels, fontsize=8)
    ax.set_xlim(-0.6, 3.6)
    ax.set_ylim(-0.06, 1.12)  # room for the pair titles above the grid
    ax.set_title(title, fontsize=9.5)
    ax.spines[["top", "right", "bottom"]].set_visible(False)
    ax.tick_params(axis="x", length=0)
    ax.tick_params(axis="y", labelsize=8)
    ax.grid(axis="y", color="#e4e4e4", lw=0.6)
    ax.set_axisbelow(True)


def figure(values: dict[str, dict[str, list[float]]], before: list[float], path: Path) -> None:
    """Draws and saves the figure.

    :param values: Result of `gaps`.
    :param before: Result of `gaps_before`.
    :param path: Output PDF.
    """
    fig, axes = plt.subplots(1, 2, figsize=(6.6, 2.7), sharey=True)
    for ax, (title, panel), start in zip(axes, values.items(), before, strict=True):
        draw_panel(ax, title, panel, start)
    axes[0].set_ylabel("gap (shield on − off)", fontsize=8.5)
    fig.tight_layout()
    path.parent.mkdir(parents=True, exist_ok=True)
    # Without the date, the PDF rebuilds byte for byte.
    fig.savefig(path, metadata={"CreationDate": None})
    plt.close(fig)


def main() -> None:
    """Writes the figure."""
    test = json.loads(TEST.read_text())
    values = gaps(json.loads(FRAME.read_text()), test)
    figure(values, gaps_before(json.loads(UNTRAINED.read_text()), test), FIGURE)
    print(f"Wrote {FIGURE}")


if __name__ == "__main__":
    main()
