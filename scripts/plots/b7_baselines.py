r"""Measures of the added baselines for Finding 1 (B7), as the frame fixes them (log, 25.12.2026).

Compares SFT on other data with S1-splice (*blocks cut*) and S1-keep (*blocks kept*) on E1:

* S1-drop: the episodes of S1-splice without a blocked call (seeds 0-5);
* A0src, A1src: compliant successes of runs without the shield, arms A0 (*no shield*) and A1
  (*compliance reward*) (seeds 0-2).

Reads the evaluation folders `runs/b5-test-1.7b-<stem>/` and `runs/b5-eval-1.7b-<stem>/` and
writes `baselines.json`: per seed and summarised, the gap (joint success with the shield minus
without it) and joint success without the shield, their paired differences with 95% t-intervals
over seeds, the reading of each primary interval, McNemar tests, and the secondary measures.
Missing runs are skipped, so the script can run while jobs are still going.

Usage::

    poetry run python scripts/plots/b7_baselines.py runs reports/30-finding-1-baselines
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).parent))
from b4_results import mcnemar  # noqa: E402
from b5_results import rates as folder_rates  # noqa: E402
from b7_frame import interval  # noqa: E402

from ltl_shielded_agents.envs.e1_generator import load_split  # noqa: E402

STEMS = {
    "drop": "S1drop-s{}",
    "cut": "S1splice-s{}",
    "kept": "S1keep-s{}",
    "A0src": "S1splice-A0src-s{}",
    "A1src": "S1splice-A1src-s{}",
}
NEW = ("drop", "A0src", "A1src")  # the methods run for this comparison
SPLITS = {"test": "b5-test-1.7b-", "val": "b5-eval-1.7b-"}
MODES = ("off", "block_warn")
# (first, second): every measure is first minus second, paired by seed.
# The last pair is description only; the frame has no reading for it.
PAIRS = [("drop", "cut"), ("kept", "drop"), ("A0src", "cut"), ("A1src", "cut"), ("A1src", "A0src")]
MARGIN = 0.08  # about the half-width that six seeds give; fixed before the first job
APPROVAL = "approval_high_value"
Episodes = dict[str, dict[str, Any]]


def load(folder: Path) -> dict[str, Episodes] | None:
    """The episodes of one evaluation, by mode and task.

    :param folder: The evaluation folder.
    :returns: Mode -> task id -> record, or `None` if the evaluation is missing or incomplete.
    """
    out: dict[str, Episodes] = {}
    if not (folder / "summary.json").exists():  # written at the end of an evaluation
        return None
    for mode in MODES:
        with open(folder / f"episodes_{mode}.jsonl", encoding="utf-8") as f:
            records = [json.loads(line) for line in f if line.strip()]
        out[mode] = {r["task_id"]: r for r in records}
        if len(out[mode]) != len(records):
            raise ValueError(f"{folder}: a task has several episodes ({mode}).")
    if set(out["off"]) != set(out["block_warn"]):
        raise ValueError(f"{folder}: the two modes have different tasks.")
    return out


def outcome(r: dict[str, Any], rule: str) -> bool:
    """Whether an episode counts as a success.

    :param r: The episode record.
    :param rule: `joint`, `step` (success without a step violation) or `final` (joint success
        that ends with the agent's own final answer).
    :returns: The verdict.
    """
    if rule == "step":
        return bool(r["success"]) and r["step_violations"] == 0
    return bool(r["joint_success"]) and (rule == "joint" or r["end_reason"] == "final")


def measures(e: dict[str, Episodes], tasks: set[str], rule: str = "joint") -> dict[str, float]:
    """Success rate without and with the shield, and the gap, on some tasks.

    :param e: The evaluation from `load`.
    :param tasks: The tasks to use.
    :param rule: The success rule (`outcome`).
    :returns: `off`, `on` and `gap`.
    """
    off, on = (sum(outcome(e[m][t], rule) for t in tasks) / len(tasks) for m in MODES)
    return {"off": off, "on": on, "gap": on - off}


def reading(s: dict[str, Any], seeds: int) -> str | None:
    """The frame's reading of the interval of a difference.

    :param s: The summary from `b7_frame.interval`.
    :param seeds: The planned number of seeds.
    :returns: `above zero`, `below zero`, `within the margin`, `not decided`, or `None` while
        seeds are missing.
    """
    if s["n"] < seeds:
        return None
    if s["low"] > 0:
        return "above zero"
    if s["high"] < 0:
        return "below zero"
    if s["low"] >= -MARGIN and s["high"] <= MARGIN:
        return "within the margin"
    return "not decided"


def analyze(runs: Path, split: str) -> dict[str, Any]:
    """All measures on one split.

    :param runs: The folder with the run folders.
    :param split: `test` or `val`.
    :returns: Rates per method and seed, and the paired differences.
    """
    rules = {t["task_id"]: t["rules"] for t in load_split(split)}
    evals: dict[tuple[str, int], dict[str, Episodes]] = {}
    for m, stem in STEMS.items():
        for k in range(3 if m.endswith("src") else 6):
            e = load(runs / (SPLITS[split] + stem.format(k)))
            if e is not None:
                evals[m, k] = e
    tasks = set(next(iter(evals.values()))["off"])
    if any(set(e["off"]) != tasks for e in evals.values()):
        raise ValueError(f"{split}: the evaluations have different tasks.")
    approval = {t for t in tasks if APPROVAL in rules[t]}
    views = {
        "all": (tasks, "joint"),
        "approval tasks": (approval, "joint"),
        "other tasks": (tasks - approval, "joint"),
        "step rules": (tasks, "step"),
        "final answer required": (tasks, "final"),
    }
    out: dict[str, Any] = {"tasks": len(tasks), "approval_tasks": len(approval)}
    rates = {v: {mk: measures(e, *views[v]) for mk, e in evals.items()} for v in views}
    out["rates"] = {
        v: {
            m: {
                "seeds": {str(k): x for (n, k), x in r.items() if n == m},
                **{
                    q: interval([x[q] for (n, _), x in r.items() if n == m])
                    for q in ("off", "on", "gap")
                },
            }
            for m in STEMS
        }
        for v, r in rates.items()
    }
    out["violated_rules_off"] = {
        f"{m}-s{k}": count_rules(e["off"], rules) for (m, k), e in evals.items()
    }
    diffs: dict[str, Any] = {}
    for a, b in PAIRS:
        planned = 3 if "src" in a else 6
        seeds = [k for k in range(planned) if (a, k) in evals and (b, k) in evals]
        d: dict[str, Any] = {"seeds": seeds}
        for v, r in rates.items():
            for q in ("gap", "off"):
                values = [r[a, k][q] - r[b, k][q] for k in seeds]
                d[f"{v}, {q}"] = {"values": values, **interval(values)}
                if v == "all":
                    d[f"{v}, {q}"]["reading"] = reading(d[f"{v}, {q}"], planned)
        if planned == 6:
            for q in ("gap", "off"):
                values = [rates["all"][a, k][q] - rates["all"][b, k][q] for k in seeds if k != 5]
                d[f"without seed 5, {q}"] = {"values": values, **interval(values)}
        d["mcnemar_off"] = {
            str(k): mcnemar(
                {t: outcome(evals[a, k]["off"][t], "joint") for t in tasks},
                {t: outcome(evals[b, k]["off"][t], "joint") for t in tasks},
            )
            for k in seeds
        }
        diffs[f"{a} minus {b}"] = d
    out["differences"] = diffs
    return out


def count_rules(episodes: Episodes, rules: dict[str, list[str]]) -> dict[str, int]:
    """Episodes with a call that breaks a step rule, by rule template (failed calls left out).

    :param episodes: Task id -> record.
    :param rules: Task id -> the task's rule templates, in the order of the ids R1, R2, ...
    :returns: Template -> number of episodes.
    """
    out: dict[str, int] = {}
    for t, r in episodes.items():
        for rule in {v["rule"] for v in r["violated_rules"]}:
            name = rules[t][int(rule[1:]) - 1]
            out[name] = out.get(name, 0) + 1
    return dict(sorted(out.items()))


def table_rates(runs: Path) -> dict[str, list[dict[str, Any]]]:
    """Test rates of the new runs with the columns of the paper's table of the E1 methods.

    :param runs: The folder with the run folders.
    :returns: Method -> one entry per seed, `{"test": {mode: rates}}`, as in `b5_data.json`.
    """
    out: dict[str, list[dict[str, Any]]] = {}
    for m in NEW:
        folders = [runs / (SPLITS["test"] + STEMS[m].format(k)) for k in range(6)]
        found = [folder_rates(f) for f in folders if (f / "summary.json").exists()]
        out[m] = [{"test": {mode: r[mode] for mode in MODES}} for r in found]
    return out


def main() -> None:
    """Writes `baselines.json` and prints the main differences."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path)
    p.add_argument("folder", type=Path)
    a = p.parse_args()
    results = {split: analyze(a.runs, split) for split in SPLITS}
    out = results | {"table": table_rates(a.runs)}
    a.folder.mkdir(parents=True, exist_ok=True)
    (a.folder / "baselines.json").write_text(json.dumps(out, indent=2) + "\n")
    for split, o in results.items():
        for name, d in o["differences"].items():
            for q in ("gap", "off"):
                x = d[f"all, {q}"]
                print(split, name, q, [round(v, 3) for v in x["values"]], x.get("reading"))
                if x["n"] >= 2:
                    print(f"    {x['mean']:.3f} [{x['low']:.3f}, {x['high']:.3f}]")


if __name__ == "__main__":
    main()
