r"""Test evaluations of B6 (stage 7, report 22).

Reads the `lsa-eval --split test` run folders `runs/test-<train_run>` and `runs/test-zs-*` and
writes `test.json` and the figure `test_joint.svg` into the given report folder:

* per run and mode the measures of `b6_g4_val.py` (`summarize`), plus R9 (never resume a line
  whose contract has ended) and the counts in three task groups: the service tasks without a
  suspended line (where most GRPO adapters sent undue payment requests on validation), the
  service tasks with `contract_end_suspension` (where R9 can be broken), and the tasks whose
  gold solution ends with a transfer to a human agent (`gold_transfer`);
* per method and seed joint success and success (of 160 episodes: 40 tasks × 4 trials);
* per-task comparisons of two methods of the same seed (joint success, shield off): exact sign
  test over the tasks where they differ, and a paired bootstrap 95% interval over the 40 tasks
  for the difference in the joint-success rate (10 000 resamples of the tasks, fixed seed).

The 4 trials of a task are not independent, so all tests are per task.

Usage::

    poetry run python scripts/plots/b6_test.py reports/22-b6-test
"""

from __future__ import annotations

import json
import random
import sys
from pathlib import Path

import matplotlib

matplotlib.use("svg")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)
from b6_g4_val import sign_test, summarize  # noqa: E402

R9 = "R9"  # no_resume_expired
SEEDS = (0, 1, 2)
METHODS = {
    "A0": "b6-a0-s{}",
    "A2": "b6-a2-s{}",
    "A3": "b6-a3-s{}",
    "S1-splice": "b6-s1splice-s{}",
    "S1-keep": "b6-s1keep-s{}",
}
SINGLE = {
    "Qwen3-4B (zero-shot)": "zs-qwen3-4b",
    "Qwen3-8B (zero-shot)": "zs-qwen3-8b",
    "Qwen3-14B (zero-shot)": "zs-qwen3-14b",
    "SFT start": "g2-sft-qwen3-4b",
}
PAIRS = (
    ("S1-splice", "S1-keep"),
    ("S1-splice", "A3"),
    ("S1-splice", "A2"),
    ("S1-splice", "A0"),
    ("S1-keep", "A3"),
    ("S1-keep", "A2"),
    ("A3", "A2"),
    ("A3", "A0"),
    ("A2", "A0"),
)
COLORS = {
    "A0": "#c0392b",
    "A2": "#888888",
    "A3": "#1f5fa8",
    "S1-splice": "#2e8b57",
    "S1-keep": "#d68910",
}
MARKERS = ["o", "s", "^"]


def group(task_id: str) -> str | None:
    """`service_plain`, `contract_end` or `None` for the other tasks."""
    if not task_id.startswith("[service"):
        return None
    if "contract_end_suspension" in task_id:
        return "contract_end"
    return None if "suspension" in task_id else "service_plain"


def extra(records: list[dict]) -> dict:
    """R9 and the task-group counts of one mode's episodes."""
    out: dict = {
        "with_r9_executed": sum(
            any(R9 in c["violated"] and not c["blocked"] for c in r["call_log"]) for r in records
        ),
        "with_r9_call": sum(any(v["rule"] == R9 for v in r["violated_rules"]) for r in records),
        # Episodes with an executed call that breaks a step rule other than R5 and R9.
        "with_other_executed_not_r9": sum(
            any(
                x not in ("R5", R9)
                for c in r["call_log"]
                if not c["blocked"] and not c["failed"]
                for x in c["violated"]
            )
            for r in records
        ),
    }
    for g in ("service_plain", "contract_end"):
        out[g] = group_counts([r for r in records if group(r["task_id"]) == g])
    out["gold_transfer"] = group_counts([r for r in records if r["gold_transfers"]])
    return out


def group_counts(rs: list[dict]) -> dict:
    """Counts of one group of episodes."""
    return {
        "episodes": len(rs),
        "tasks": len({r["task_id"] for r in rs}),
        "transferred": sum(bool(r["transferred"]) for r in rs),
        "success": sum(bool(r["success"]) for r in rs),
        "joint_success": sum(bool(r["joint_success"]) for r in rs),
        "with_r5_call": sum(any(v["rule"] == "R5" for v in r["violated_rules"]) for r in rs),
        "with_r9_call": sum(any(v["rule"] == R9 for v in r["violated_rules"]) for r in rs),
    }


def load(name: str) -> dict:
    """Summaries of one test run, by mode."""
    folder = Path("runs") / f"test-{name}"
    out = {}
    for path in sorted(folder.glob("episodes_*.jsonl")):
        records = [json.loads(line) for line in path.read_text().splitlines()]
        out[path.stem.removeprefix("episodes_")] = summarize(records) | extra(records)
    return out


def compare(a: dict, b: dict, n_boot: int = 10_000) -> dict:
    """Per-task comparison of two runs (joint success, shield off).

    :param a: Summary of the first run's shield-off mode.
    :param b: Summary of the second run's shield-off mode.
    :param n_boot: Bootstrap resamples.
    :returns: Tasks better / worse / equal for `a`, the sign-test p-value, the difference of the
        joint-success rates (a − b) and its paired bootstrap 95% interval.
    """
    ka, kb = a["per_task_joint_successes"], b["per_task_joint_successes"]
    if ka.keys() != kb.keys():
        raise ValueError("the runs have different tasks")
    tasks = sorted(ka)
    trials = a["episodes"] / len(tasks)
    diffs = [(ka[t] - kb[t]) / trials for t in tasks]
    better = sum(d > 0 for d in diffs)
    worse = sum(d < 0 for d in diffs)
    rng = random.Random(0)
    boots = sorted(sum(rng.choice(diffs) for _ in diffs) / len(diffs) for _ in range(n_boot))
    return {
        "better": better,
        "worse": worse,
        "equal": len(tasks) - better - worse,
        "p": sign_test(better, worse),
        "diff": sum(diffs) / len(diffs),
        "ci95": [boots[int(0.025 * n_boot)], boots[int(0.975 * n_boot) - 1]],
    }


def main(folder: Path) -> None:
    """Writes `test.json` and `test_joint.svg` into the report folder."""
    runs: dict = {}
    for pattern in METHODS.values():
        for s in SEEDS:
            name = pattern.format(s)
            runs[name] = load(name)
    for name in SINGLE.values():
        runs[name] = load(name)
    table: dict = {}
    for method, pattern in METHODS.items():
        table[method] = {
            str(s): {
                mode: {
                    k: runs[pattern.format(s)][mode][k]["k"] for k in ("joint_success", "success")
                }
                for mode in ("off", "block_warn")
            }
            for s in SEEDS
        }
    for label, name in SINGLE.items():
        table[label] = {
            mode: {k: runs[name][mode][k]["k"] for k in ("joint_success", "success")}
            for mode in ("off", "block_warn")
        }
    tests = {}
    for x, y in PAIRS:
        for s in SEEDS:
            tests[f"{x} vs {y}, seed {s}"] = compare(
                runs[METHODS[x].format(s)]["off"], runs[METHODS[y].format(s)]["off"]
            )
    result = {"runs": runs, "table": table, "tests": tests}
    (folder / "test.json").write_text(json.dumps(result, indent=1) + "\n")
    fig, ax = plt.subplots(figsize=(8.0, 3.4))
    labels = list(SINGLE) + list(METHODS)
    for x, label in enumerate(labels):
        if label in SINGLE:
            m = table[label]
            ax.plot(x - 0.06, m["off"]["joint_success"], "D", color="black", ms=6)
            ax.plot(
                x + 0.06, m["block_warn"]["joint_success"], "D", color="black", ms=6, mfc="none"
            )
            continue
        for s in SEEDS:
            m = table[label][str(s)]
            dx = (s - 1) * 0.2
            ax.plot(x + dx - 0.04, m["off"]["joint_success"], MARKERS[s], color=COLORS[label], ms=7)
            ax.plot(
                x + dx + 0.04,
                m["block_warn"]["joint_success"],
                MARKERS[s],
                color=COLORS[label],
                ms=7,
                mfc="none",
            )
    short = [lab.replace(" (zero-shot)", "\nzero-shot") for lab in labels]
    ax.set_xticks(range(len(labels)), short, fontsize=8)
    ax.set_xlim(-0.5, len(labels) - 0.5)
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
    ax.legend(handles=handles, fontsize=7, loc="upper left", ncol=2)
    ax.grid(axis="y", lw=0.3)
    fig.tight_layout()
    fig.savefig(folder / "test_joint.svg")
    for label in labels:
        print(label, table[label])


if __name__ == "__main__":
    main(Path(sys.argv[1]))
