r"""Measures of the added E1 runs of B7, exactly as the frame fixes them (log, 17.12.2026).

Reads `b7_data.json` (written by `b5_results.py --b7`) and writes into the same folder:

* `b7_frame.json`: per seed and summarised, the primary measures P1 (gap of S1-keep minus gap
  of S1-splice; gap = joint success with the shield minus without it) and P2 (joint success
  without the shield, A3 minus A2) on test; the control's D (gap of S1-nofix minus the mean of
  the S1-keep and S1-splice gaps); the secondary measures; each with the six-seed mean and
  paired 95% t-interval, seeds 3–5 alone, seeds 0–2 alone, and the count of seeds whose value
  has the sign of the seed 0–2 mean; for P1 and P2 the verdict "repeated" or "did not repeat"
  and for D the reading (near S1-keep, near S1-splice, between);
* `b7_frame.svg`: the per-seed values of P1, P2 and D.

Usage::

    poetry run python scripts/plots/b7_frame.py reports/26-b7-e1-seeds
"""

from __future__ import annotations

import argparse
import json
import math
import statistics
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).parent))
import matplotlib.pyplot as plt  # noqa: E402
from b4_results import COLORS  # noqa: E402  (sets the backend)

OLD = (0, 1, 2)
NEW = (3, 4, 5)
SEEDS = OLD + NEW
# Two-sided 95% quantiles of Student's t by degrees of freedom (no scipy in the environment).
T975 = {1: 12.706205, 2: 4.302653, 3: 3.182446, 4: 2.776445, 5: 2.570582}
STEMS = {
    "A2": "A2-s{}",
    "A3": "A3-l1.0-s{}",
    "S1-keep": "S1keep-s{}",
    "S1-splice": "S1splice-s{}",
    "S1-nofix": "S1nofix-s{}",
}


def value(data: dict, method: str, seed: int, split: str, mode: str, key: str) -> float | None:
    """One rate of one method and seed (`None` if that evaluation is missing).

    :param data: `b7_data.json`.
    :param method: Method name.
    :param seed: Seed.
    :param split: `val` or `test`.
    :param mode: `off` or `block_warn`.
    :param key: Measure, for example `joint_success`.
    :returns: The value.
    """
    seeds = data["methods"].get(method, {}).get("seeds", {})
    entry = seeds.get(STEMS[method].format(seed))
    return None if entry is None else entry[split][mode][key]


def gap(data: dict, method: str, seed: int, split: str) -> float | None:
    """Joint success with the shield minus without it.

    :param data: `b7_data.json`.
    :param method: Method name.
    :param seed: Seed.
    :param split: Split.
    :returns: The gap, or `None`.
    """
    on = value(data, method, seed, split, "block_warn", "joint_success")
    off = value(data, method, seed, split, "off", "joint_success")
    return None if on is None or off is None else on - off


def interval(values: list[float]) -> dict[str, Any]:
    """Mean and paired 95% t-interval of seed values.

    :param values: One value per seed.
    :returns: `n`, `mean`, `sd`, `low`, `high` (no interval with fewer than two values).
    """
    n = len(values)
    out: dict[str, Any] = {"n": n, "mean": statistics.mean(values) if values else None}
    if n >= 2:
        sd = statistics.stdev(values)
        half = T975[n - 1] * sd / math.sqrt(n)
        out |= {"sd": sd, "low": out["mean"] - half, "high": out["mean"] + half}
    return out


def summary(per_seed: dict[int, float | None]) -> dict[str, Any]:
    """Six-seed, new-seed and old-seed summaries of one measure, and the agreeing counts.

    :param per_seed: Seed -> value (`None`: missing).
    :returns: The summaries; `agree_*` count the seeds with the sign of the seed 0–2 mean.
    """
    have = {k: v for k, v in per_seed.items() if v is not None}
    old = [have[k] for k in OLD if k in have]
    new = [have[k] for k in NEW if k in have]
    out: dict[str, Any] = {
        "per_seed": {str(k): v for k, v in per_seed.items()},
        "six": interval(old + new),
        "new": interval(new),
        "old": interval(old),
    }
    if old:
        sign = math.copysign(1, statistics.mean(old))
        out["agree_all"] = sum(1 for v in old + new if v * sign > 0)
        out["agree_new"] = sum(1 for v in new if v * sign > 0)
    return out


def repeated(s: dict[str, Any]) -> str | None:
    """The frame's verdict: same sign of the new seeds' mean and a six-seed interval without 0.

    :param s: A `summary` with all six seeds.
    :returns: `repeated`, `did not repeat`, or `None` while seeds are missing.
    """
    if s["six"]["n"] < 6:
        return None
    old, new, six = s["old"]["mean"], s["new"]["mean"], s["six"]
    same_sign = old * new > 0
    excludes_zero = six["low"] > 0 or six["high"] < 0
    return "repeated" if same_sign and excludes_zero else "did not repeat"


def reading(s: dict[str, Any], group: str = "six") -> str | None:
    """The frame's reading of the control from an interval of D.

    The six-seed interval decides; the frame states the readings of seeds 0–2 and 3–5 apart
    as description only.

    :param s: The `summary` of D.
    :param group: `six`, `old` or `new`.
    :returns: `near S1-keep`, `near S1-splice`, `between, not decided`, or `None` while
        seeds of the group are missing.
    """
    g = s[group]
    if g["n"] < (6 if group == "six" else 3):
        return None
    if g["low"] > 0:
        return "near S1-keep"
    if g["high"] < 0:
        return "near S1-splice"
    return "between, not decided"


def measures(data: dict, split: str) -> dict[str, dict[int, float | None]]:
    """Per seed: P1, P2, D and the secondary measures on one split.

    :param data: `b7_data.json`.
    :param split: `test` (primary) or `val` (secondary).
    :returns: Measure -> seed -> value.
    """

    def diff(a: float | None, b: float | None) -> float | None:
        return None if a is None or b is None else a - b

    out: dict[str, dict[int, float | None]] = {}
    for k in SEEDS:
        g = {m: gap(data, m, k, split) for m in STEMS}
        joint_off = {m: value(data, m, k, split, "off", "joint_success") for m in STEMS}
        step_off = {m: value(data, m, k, split, "off", "step_joint") for m in STEMS}
        mid = None
        if g["S1-keep"] is not None and g["S1-splice"] is not None:
            mid = (g["S1-keep"] + g["S1-splice"]) / 2
        rows = {
            "P1": diff(g["S1-keep"], g["S1-splice"]),
            "P2": diff(joint_off["A3"], joint_off["A2"]),
            "D": diff(g["S1-nofix"], mid),
            "S1-splice minus A3, joint success off": diff(joint_off["S1-splice"], joint_off["A3"]),
            "S1-splice minus A3, step-rule measure off": diff(
                step_off["S1-splice"], step_off["A3"]
            ),
            "gap A2 minus gap A3": diff(g["A2"], g["A3"]),
        }
        for m in STEMS:
            rows[f"gap {m}"] = g[m]
            rows[f"joint success off {m}"] = joint_off[m]
        for name, v in rows.items():
            out.setdefault(name, {})[k] = v
    return out


def main() -> None:
    """Writes `b7_frame.json` and `b7_frame.svg`."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("folder", type=Path)
    a = p.parse_args()
    data = json.loads((a.folder / "b7_data.json").read_text())
    out: dict[str, Any] = {}
    for split in ("test", "val"):
        out[split] = {name: summary(v) for name, v in measures(data, split).items()}
    test = out["test"]
    out["verdicts"] = {
        "P1": repeated(test["P1"]),
        "P2": repeated(test["P2"]),
        "control": reading(test["D"]),
        "control, seeds 0-2 (description)": reading(test["D"], "old"),
        "control, seeds 3-5 (description)": reading(test["D"], "new"),
    }
    (a.folder / "b7_frame.json").write_text(json.dumps(out, indent=2) + "\n")

    fig, axes = plt.subplots(1, 3, figsize=(7.2, 2.6), sharey=True)
    for ax, name in zip(axes, ("P1", "P2", "D"), strict=True):
        s = test[name]
        for group, color in ((OLD, "#888888"), (NEW, COLORS["block_warn"])):
            vals = [(k, s["per_seed"][str(k)]) for k in group if s["per_seed"][str(k)] is not None]
            ax.scatter([k for k, _ in vals], [v for _, v in vals], color=color, s=16, zorder=3)
        six = s["six"]
        if six.get("low") is not None:
            ax.axhspan(six["low"], six["high"], color=COLORS["off"], alpha=0.15, lw=0)
            ax.axhline(six["mean"], color=COLORS["off"], lw=1.2)
        ax.axhline(0, color="black", lw=0.6)
        ax.set_title(name, fontsize=9)
        ax.set_xticks(list(SEEDS))
        ax.set_xlabel("seed", fontsize=8)
        ax.spines[["top", "right"]].set_visible(False)
    axes[0].set_ylabel("difference (test)")
    fig.tight_layout()
    fig.savefig(a.folder / "b7_frame.svg")
    print(json.dumps(out["verdicts"]))
    for name in ("P1", "P2", "D"):
        print(name, json.dumps(test[name]["six"]), json.dumps(test[name]["new"]))


if __name__ == "__main__":
    main()
