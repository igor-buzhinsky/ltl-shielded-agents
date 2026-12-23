"""The figure of the gaps in the main text of the paper, from data files only.

The gap is joint success with the shield on minus joint success with the shield off, on the
test tasks. One panel per environment. Each has two pairs of methods: SFT with the blocked
calls kept and cut (Finding 1), and GRPO with free blocks and with a cost per block
(Finding 2). A thin line joins the two gaps of one seed, a thick line joins the two means.

Reads `reports/26-b7-e1-seeds/b7_frame.json` (E1, six seeds) and
`reports/22-b6-test/test.json` (E2, three seeds): the files behind the paper's two main
tables. Writes `docs/paper/figures/gaps.pdf`. No number is typed by hand.

Usage::

    poetry run python scripts/plots/paper_gaps.py
"""

from __future__ import annotations

import json
import statistics
from pathlib import Path

import matplotlib.pyplot as plt
from matplotlib.axes import Axes
from paper_e1 import FRAME, frame_values
from paper_e1 import OUT as PAPER
from paper_e1 import SEEDS as E1_SEEDS
from paper_e2 import SEEDS as E2_SEEDS
from paper_e2 import TEST, TEST_EPISODES, test_gap

FIGURE = PAPER / "figures/gaps.pdf"
# Pairs of method codes (left, right), the title of the pair and the two tick labels.
PAIRS = (
    (("S1-keep", "S1-splice"), "SFT", ("blocks\nkept", "blocks\ncut")),
    (("A2", "A3"), "GRPO with the shield", ("free\nblocks", "block\ncost")),
)
SEED_COLOR = "#8a8a8a"
MEAN_COLOR = "#1a1a1a"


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


def draw_panel(ax: Axes, title: str, values: dict[str, list[float]]) -> None:
    """Draws the two pairs of one environment.

    :param ax: The axes to draw into.
    :param title: Panel title.
    :param values: Method code -> one gap per seed.
    """
    ticks: list[float] = []
    labels: list[str] = []
    for i, ((left, right), pair_title, names) in enumerate(PAIRS):
        x = (2.0 * i, 2.0 * i + 1)
        for a, b in zip(values[left], values[right], strict=True):
            ax.plot(x, (a, b), color=SEED_COLOR, lw=0.9, marker="o", ms=3.5, zorder=2)
        means = (statistics.mean(values[left]), statistics.mean(values[right]))
        ax.plot(x, means, color=MEAN_COLOR, lw=2.4, marker="o", ms=6, zorder=3)
        ax.annotate(f"{means[0]:.2f}", (x[0] - 0.12, means[0]), ha="right", va="center", fontsize=8)
        ax.annotate(f"{means[1]:.2f}", (x[1] + 0.12, means[1]), ha="left", va="center", fontsize=8)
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


def figure(values: dict[str, dict[str, list[float]]], path: Path) -> None:
    """Draws and saves the figure.

    :param values: Result of `gaps`.
    :param path: Output PDF.
    """
    fig, axes = plt.subplots(1, 2, figsize=(6.6, 2.7), sharey=True)
    for ax, (title, panel) in zip(axes, values.items(), strict=True):
        draw_panel(ax, title, panel)
    axes[0].set_ylabel("gap (shield on − off)", fontsize=8.5)
    fig.tight_layout()
    path.parent.mkdir(parents=True, exist_ok=True)
    # Without the date, the PDF rebuilds byte for byte.
    fig.savefig(path, metadata={"CreationDate": None})
    plt.close(fig)


def main() -> None:
    """Writes the figure."""
    values = gaps(json.loads(FRAME.read_text()), json.loads(TEST.read_text()))
    figure(values, FIGURE)
    print(f"Wrote {FIGURE}")


if __name__ == "__main__":
    main()
