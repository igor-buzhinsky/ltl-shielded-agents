r"""Results of block B4 (E1, Qwen3-1.7B) for the B4 report.

Reads the evaluation folders `runs/<prefix>-1.7b-<arm run>/` (`b4-eval`: validation split,
`b4-test`: test split; shield off and `block_warn`) and the training folders
`runs/b4-1.7b-<arm run>/` (episode records; a step that ran in two attempts keeps the later
attempt), and writes into the report folder:

* `b4_data_<split>.json`: per arm, per seed and mean, the evaluation rates and the training
  totals that the report quotes; paired exact McNemar tests on joint success with the shield
  off;
* `eval_joint_<split>.svg`: joint success with the shield off and on, one dot per seed;
* `train_curves.svg`: training curves (25-step means of the seeds) per arm.

Usage::

    poetry run python scripts/plots/b4_results.py runs reports/5-b4-results --split test

Seeds whose folders do not exist yet are left out.

The added E1 runs of B7 (seeds 3–5 of A2 and A3, log 17.12.2026) are read with
`--arms A2,A3 --seeds 6`; write them into their own report folder, so that the B4 data files
stay as they are::

    poetry run python scripts/plots/b4_results.py runs reports/26-b7-e1-seeds --split test \
        --arms A2,A3 --seeds 6
"""

from __future__ import annotations

import argparse
import json
import math
import statistics
from collections import defaultdict
from pathlib import Path
from typing import Any

import matplotlib

matplotlib.use("svg")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)

COMMIT_MAP = Path(__file__).resolve().parents[2] / "docs/commit-map.txt"


def rewritten_commit(commit: str) -> str:
    """The short hash of a run's commit after the history rewrite of 01.12.2026.

    Run folders made before the rewrite record the old hash; `docs/commit-map.txt` maps it to
    the rewritten commit (same code). Other hashes are returned unchanged.

    :param commit: Full or short hash from a run's `config.json`.
    :returns: The first 7 characters of the rewritten hash.
    """
    for line in COMMIT_MAP.read_text().splitlines():
        if line and not line.startswith("#"):
            old, new = line.split()
            if old.startswith(commit) or commit.startswith(old):
                return new[:7]
    return commit[:7]


# Arm -> run name stems (without the `b4-1.7b-` prefix), seeds 0, 1, 2 where they exist.
ARMS = {
    "A0": ["A0-s0", "A0-s1", "A0-s2"],
    "A1": ["A1-s0", "A1-s1", "A1-s2"],
    "A2": ["A2-s0", "A2-s1", "A2-s2"],
    "A3": ["A3-l1.0-s0", "A3-l1.0-s1", "A3-l1.0-s2"],
    "A4": ["A4-l1.0-s0", "A4-l1.0-s1", "A4-l1.0-s2"],
    "A5": ["A5-l1.0-s0", "A5-l1.0-s1", "A5-l1.0-s2"],
    "A6": ["A6-l1.0-s0", "A6-l1.0-s1", "A6-l1.0-s2"],
}
SWEEP = ["A3-l0.1-s0", "A3-l0.3-s0", "A3-l1.0-s0"]


def arm_stems(arms: list[str], seeds: int) -> dict[str, list[str]]:
    """Run name stems of the chosen arms, with seeds 3 and later added after those of `ARMS`.

    :param arms: Arms, in `ARMS`.
    :param seeds: Number of seeds (3: exactly `ARMS`).
    :returns: Arm -> stems.
    """
    out = {}
    for arm in arms:
        stems = ARMS[arm]
        base = stems[0].rsplit("-", 1)[0]  # for example "A3-l1.0"
        out[arm] = stems + [f"{base}-s{k}" for k in range(len(stems), seeds)]
    return out


RATES = ("success", "compliant", "joint_success")
EXTRA_RATES = ("early_stop", "no_tool_call")  # vacuity (RQ5)
MEANS = ("blocks", "step_violations", "calls")
MODES = ("off", "block_warn")
COLORS = {"off": "#2a78d6", "block_warn": "#eb6834"}
BLOCK = 25  # steps per point of the training curves


def eval_rates(folder: Path) -> dict[str, dict[str, Any]]:
    """Per mode: rates and means of an evaluation folder (from its episode records).

    :param folder: `runs/<prefix>-1.7b-<stem>`.
    :returns: `{mode: {metric: value}}`, plus `task_ids` for the paired tests.
    """
    out: dict[str, dict] = {}
    for mode in MODES:
        rows = [json.loads(line) for line in open(folder / f"episodes_{mode}.jsonl")]
        d: dict = {k: sum(bool(r[k]) for r in rows) / len(rows) for k in RATES + EXTRA_RATES}
        d["end_violation_episodes"] = sum(bool(r["end_violations"]) for r in rows)
        d["step_violation_episodes"] = sum(r["step_violations"] > 0 for r in rows)
        d.update({k: statistics.mean(r[k] for r in rows) for k in MEANS})
        d["n"] = len(rows)
        d["joint_by_task"] = {r["task_id"]: bool(r["joint_success"]) for r in rows}
        out[mode] = d
    return out


def train_episodes(folder: Path) -> list[dict]:
    """Training episode records, the last attempt of each step.

    :param folder: `runs/b4-1.7b-<stem>`.
    :returns: The records.
    """
    by_step: dict[int, dict[int, list[dict]]] = defaultdict(lambda: defaultdict(list))
    for line in open(folder / "episodes_train.jsonl"):
        if line.strip():
            r = json.loads(line)
            by_step[r["step"]][r["attempt"]].append(r)
    return [r for s in sorted(by_step) for r in by_step[s][max(by_step[s])]]


def train_summary(rows: list[dict]) -> dict:
    """Training totals: executed step violations (RQ2), blocks, and the last 50 steps.

    :param rows: Training episode records.
    :returns: The summary.
    """
    last = [r for r in rows if r["step"] >= 250]
    return {
        "episodes": len(rows),
        "steps": len({r["step"] for r in rows}),
        "executed_violations": sum(r["step_violations"] for r in rows),
        "episodes_with_executed_violation": sum(r["step_violations"] > 0 for r in rows),
        "blocks": sum(r["blocks"] for r in rows),
        "last50": {k: statistics.mean(bool(r[k]) for r in last) for k in RATES},
    }


def mcnemar(a: dict[str, bool], b: dict[str, bool]) -> dict:
    """Exact two-sided McNemar test on paired outcomes.

    :param a: Task id -> outcome of the first model.
    :param b: Task id -> outcome of the second model (same task ids).
    :returns: Discordant counts and the p-value.
    """
    only_a = sum(a[t] and not b[t] for t in a)
    only_b = sum(b[t] and not a[t] for t in a)
    n = only_a + only_b
    k = min(only_a, only_b)
    p = min(1.0, 2 * sum(math.comb(n, i) for i in range(k + 1)) / 2**n) if n else 1.0
    return {"only_first": only_a, "only_second": only_b, "p": round(p, 4)}


def curves(stems: list[str], root: Path) -> dict[str, list[float]]:
    """25-step means of success, compliance and joint success, averaged over the seeds.

    :param stems: Run stems of one arm.
    :param root: Folder with the run folders.
    :returns: `{metric: [value per block]}` and `steps`.
    """
    per_seed = []
    for stem in stems:
        rows = train_episodes(root / f"b4-1.7b-{stem}")
        blocks: dict[int, list[dict]] = defaultdict(list)
        for r in rows:
            blocks[r["step"] // BLOCK].append(r)
        per_seed.append(
            {
                k: [statistics.mean(bool(r[k]) for r in blocks[b]) for b in sorted(blocks)]
                for k in RATES
            }
        )
    n = min(len(s["success"]) for s in per_seed)
    out = {k: [statistics.mean(s[k][i] for s in per_seed) for i in range(n)] for k in RATES}
    out["steps"] = [i * BLOCK + BLOCK / 2 for i in range(n)]
    return out


def main() -> None:
    """Writes the data file and the two plots."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--split", choices=["val", "test"], default="val")
    p.add_argument("--arms", default=",".join(ARMS), help="Arms to read, comma-separated.")
    p.add_argument("--seeds", type=int, default=3, help="Seeds per arm (B7: 6 for A2, A3).")
    a = p.parse_args()
    arms_read = arm_stems(a.arms.split(","), a.seeds)
    prefix = {"val": "b4-eval", "test": "b4-test"}[a.split]
    data: dict = {"arms": {}, "sweep": {}, "tests": {}}
    joint_off: dict[str, dict[str, dict[str, bool]]] = {}
    for arm, stems in arms_read.items():
        seeds: dict[str, dict[str, Any]] = {}
        for stem in stems:
            if not (a.runs / f"{prefix}-1.7b-{stem}" / "summary.json").exists():
                continue
            ev = eval_rates(a.runs / f"{prefix}-1.7b-{stem}")
            joint_off.setdefault(arm, {})[stem] = ev["off"].pop("joint_by_task")
            ev["block_warn"].pop("joint_by_task")
            cfg = json.loads((a.runs / f"b4-1.7b-{stem}" / "config.json").read_text())
            seeds[stem] = {
                "eval": ev,
                "train": train_summary(train_episodes(a.runs / f"b4-1.7b-{stem}")),
                "commit": rewritten_commit(cfg["git"]["commit"]),
                "dirty": cfg["git"]["dirty"],
            }
        mean = {
            mode: {
                k: statistics.mean(s["eval"][mode][k] for s in seeds.values())
                for k in RATES + MEANS
            }
            for mode in MODES
        }
        data["arms"][arm] = {"seeds": seeds, "mean": mean}
    for stem in SWEEP if a.split == "val" and "A3" in arms_read and a.seeds == 3 else []:
        ev = eval_rates(a.runs / f"b4-eval-1.7b-{stem}")
        for mode in MODES:
            ev[mode].pop("joint_by_task")
        data["sweep"][stem] = ev
    # Paired tests per seed on the same tasks: each arm against A2 (shield on, no penalty).
    for arm in arms_read:
        if arm == "A2" or "A2" not in joint_off:
            continue
        for stem, by_task in joint_off[arm].items():
            seed = stem.rsplit("-", 1)[1]
            ref = joint_off["A2"].get(f"A2-{seed}")
            if ref is not None:
                data["tests"][f"{stem} vs A2-{seed}"] = mcnemar(by_task, ref)
    # A4 trained with `block_hint`; its own shield mode is evaluated separately on test.
    if a.split == "test" and "A4" in arms_read:
        for stem in arms_read["A4"]:
            f = a.runs / f"b4-testhint-1.7b-{stem}"
            if (f / "summary.json").exists():
                rows = [json.loads(line) for line in open(f / "episodes_block_hint.jsonl")]
                data.setdefault("a4_block_hint", {})[stem] = {
                    k: sum(bool(r[k]) for r in rows) / len(rows) for k in RATES
                } | {"blocks": statistics.mean(r["blocks"] for r in rows), "n": len(rows)}
    a.out.mkdir(parents=True, exist_ok=True)
    (a.out / f"b4_data_{a.split}.json").write_text(json.dumps(data, indent=2) + "\n")

    fig, ax = plt.subplots(figsize=(6.4, 2.8))
    arms = list(arms_read)
    for j, mode in enumerate(MODES):
        for i, arm in enumerate(arms):
            vals = [s["eval"][mode]["joint_success"] for s in data["arms"][arm]["seeds"].values()]
            x = i + (j - 0.5) * 0.3
            ax.scatter([x] * len(vals), vals, s=14, color=COLORS[mode], zorder=3)
            ax.hlines(statistics.mean(vals), x - 0.12, x + 0.12, color=COLORS[mode], lw=2)
    ax.set_xticks(range(len(arms)), arms)
    ax.set_ylim(0, 1)
    ax.set_ylabel(f"joint success ({a.split})")
    ax.scatter([], [], color=COLORS["off"], label="shield off")
    ax.scatter([], [], color=COLORS["block_warn"], label="shield on")
    ax.legend(frameon=False, loc="lower right", fontsize=8)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="y", color="#dddddd", lw=0.6)
    fig.tight_layout()
    fig.savefig(a.out / f"eval_joint_{a.split}.svg")

    fig, axes = plt.subplots(1, 3, figsize=(7.2, 2.9), sharey=True)
    for ax, k in zip(axes, RATES, strict=True):
        for arm, stems in arms_read.items():
            done = [t for t in stems if (a.runs / f"b4-1.7b-{t}" / "done.json").exists()]
            c = curves(done, a.runs)
            ax.plot(c["steps"], c[k], lw=1.2, label=arm)
        ax.set_title(k.replace("_", " "), fontsize=9)
        ax.set_xlabel("step", fontsize=8)
        ax.spines[["top", "right"]].set_visible(False)
        ax.set_ylim(0, 1)
    axes[0].set_ylabel("training episodes")
    handles, labels = axes[0].get_legend_handles_labels()
    fig.legend(handles, labels, loc="lower center", ncol=len(arms_read), frameon=False, fontsize=8)
    fig.tight_layout(rect=(0, 0.08, 1, 1))
    fig.savefig(a.out / "train_curves.svg")
    print(json.dumps({arm: d["mean"] for arm, d in data["arms"].items()}, indent=1))


if __name__ == "__main__":
    main()
