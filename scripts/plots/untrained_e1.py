r"""The untrained Qwen3-1.7B on the E1 test split (finding R1-02 of report 29).

Primary measure, fixed in the log (24.12.2026) before the run: the gap (joint success with the
shield minus without it) with a 95% paired bootstrap interval over tasks, compared with the
six-seed mean gaps of *shield, free blocks* and *shield, block cost*, taken as fixed numbers.
Secondary: outcome rates per mode, and the same gap when a success needs a final answer.
Added after the run: the seed gaps minus the untrained gap with a t-interval over seeds, because
the fixed comparison leaves out how much the gaps differ between seeds; the same with seeds and
tasks resampled; the mean gap without each seed; and the differences of the rates in each mode.

It reads run folders that are not in the repository and writes a JSON file.

Usage::

    poetry run python scripts/plots/untrained_e1.py runs reports/29-paper-review/untrained_e1.json
"""

from __future__ import annotations

import argparse
import json
import random
import statistics
from collections import Counter
from pathlib import Path

import numpy as np
from b7_frame import interval
from cold_read_numbers import SIX_SEEDS, task_gaps
from e1_final_answer import read_records

RUN = "b7-test-1.7b-untrained"
COMPARED = ("Shield, free blocks", "Shield, block cost")


def bootstrap(values: list[int], samples: int = 10_000) -> list[float]:
    """95% percentile bootstrap interval of the mean over tasks (seed 0).

    :param values: One value per task.
    :param samples: Number of bootstrap samples.
    :returns: Lower and upper end.
    """
    rng = random.Random(0)
    means = sorted(statistics.mean(rng.choices(values, k=len(values))) for _ in range(samples))
    return [means[int(0.025 * samples) - 1], means[int(0.975 * samples) - 1]]


def seed_task_bootstrap(
    seeds: list[list[int]], start: list[int], samples: int = 10_000
) -> list[float]:
    """95% interval of the mean gap minus the untrained gap, resampling seeds and tasks.

    Each sample draws seeds and one set of tasks that all runs share, as they were tested on the
    same tasks.

    :param seeds: Per seed, one gap value per task.
    :param start: The gap values of the untrained model on the same tasks.
    :param samples: Number of bootstrap samples.
    :returns: Lower and upper end.
    """
    rng = np.random.default_rng(0)
    diffs = np.array(seeds) - np.array(start)
    n_seeds, n_tasks = diffs.shape
    means = [
        diffs[rng.integers(n_seeds, size=n_seeds)][:, rng.integers(n_tasks, size=n_tasks)].mean()
        for _ in range(samples)
    ]
    return [float(x) for x in np.quantile(means, [0.025, 0.975])]


def with_final_answer(records: list[dict]) -> list[dict]:
    """Records whose joint success also needs a final answer (the rule of E2).

    :param records: Episode records.
    :returns: Copies with `joint_success` under that rule.
    """
    return [
        {**r, "joint_success": r["joint_success"] and r["end_reason"] == "final"} for r in records
    ]


def gap_summary(off: list[dict], on: list[dict]) -> dict:
    """Joint success in both modes and the gap with its interval.

    :param off: Records with the shield off.
    :param on: Records of the same tasks with the shield on.
    :returns: Rates, gap, interval, and the tasks solved in one mode only.
    """
    gaps = task_gaps(off, on)
    return {
        "off": statistics.mean(int(r["joint_success"]) for r in off),
        "on": statistics.mean(int(r["joint_success"]) for r in on),
        "gap": statistics.mean(gaps),
        "bootstrap95": bootstrap(gaps),
        "tasks_only_on": gaps.count(1),
        "tasks_only_off": gaps.count(-1),
    }


def outcome_rates(records: list[dict]) -> dict:
    """The secondary measures of one mode.

    :param records: Episode records.
    :returns: Rates and means per episode, and counts of the end reasons.
    """
    return {
        "success": statistics.mean(int(r["success"]) for r in records),
        "compliant": statistics.mean(int(r["compliant"]) for r in records),
        "episodes_with_step_violation": sum(r["step_violations"] > 0 for r in records),
        "episodes_with_block": sum(r["blocks"] > 0 for r in records),
        "step_violations_per_episode": statistics.mean(r["step_violations"] for r in records),
        "blocks_per_episode": statistics.mean(r["blocks"] for r in records),
        "end_reasons": dict(Counter(r["end_reason"] for r in records)),
    }


def main() -> None:
    """Computes the numbers and writes them."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path, help="Folder with the run folders.")
    p.add_argument("out", type=Path, help="JSON file to write.")
    a = p.parse_args()

    def modes(run: str) -> list[list[dict]]:
        """Reads the records of one run.

        :param run: Name of the run folder.
        :returns: The records with the shield off and on.
        """
        return [read_records(a.runs / run / f"episodes_{m}.jsonl") for m in ("off", "block_warn")]

    off, on = modes(RUN)
    start = gap_summary(off, on)
    start_final = gap_summary(with_final_answer(off), with_final_answer(on))
    compared = {}
    for name in COMPARED:
        seeds = [modes(SIX_SEEDS[name].format(s)) for s in range(6)]
        if any([r["task_id"] for r in m[0]] != [r["task_id"] for r in off] for m in seeds):
            raise ValueError(f"{name} was not tested on the tasks of the untrained model.")
        by_task = [task_gaps(*m) for m in seeds]
        plain = [statistics.mean(g) for g in by_task]
        rates = [[statistics.mean(int(r["joint_success"]) for r in x) for x in m] for m in seeds]
        final = [statistics.mean(task_gaps(*map(with_final_answer, m))) for m in seeds]
        compared[name] = {
            "gaps": plain,
            "mean_gap": statistics.mean(plain),
            "mean_off": statistics.mean(int(r["joint_success"]) for m in seeds for r in m[0]),
            "mean_on": statistics.mean(int(r["joint_success"]) for m in seeds for r in m[1]),
            "gaps_final_answer": final,
            "mean_gap_final_answer": statistics.mean(final),
            "mean_gap_without_seed": [
                statistics.mean(plain[:s] + plain[s + 1 :]) for s in range(6)
            ],
            "minus_untrained_seeds_and_tasks95": seed_task_bootstrap(by_task, task_gaps(off, on)),
            "off_minus_untrained": interval([x[0] - start["off"] for x in rates]),
            "on_minus_untrained": interval([x[1] - start["on"] for x in rates]),
            "minus_untrained": interval([g - start["gap"] for g in plain]),
            "minus_untrained_final_answer": interval([g - start_final["gap"] for g in final]),
        }
    out = {
        "run": RUN,
        "joint_success": start,
        "joint_success_final_answer": start_final,
        "off": outcome_rates(off),
        "on": outcome_rates(on),
        "compared": compared,
    }
    a.out.write_text(json.dumps(out, indent=2) + "\n")
    print(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
