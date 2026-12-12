r"""Counts for reports 17 and 18 (the seed-1 runs next to the seed-0 runs) that `b6_a3.py` lacks.

Reads each run's episode log and texts (last attempt of each step) and writes one JSON file:

* `r9`: groups (one task at one step, 8 rollouts) in which some rollout's `resume_line` call is
  blocked by R9; rollouts in them with such a block, with exactly one, and their successes;
  groups in which only some rollouts have it.
* `windows`: per 50-step window, episodes with a blocked "check before fix" try (R10, R13, R16,
  R17, R19); episodes with an R5 block, how many of them call `transfer_to_human_agents`, and how
  many succeed; episodes with a transfer per task category.
* `transfer_groups`: per window, groups in which some rollouts transfer and others do not:
  successes, episodes and summed advantage on each side, and transfers that come after a block.
* `paired`: per-task mean success over a step range for the tasks that the first run and each
  other run both saw in that range; tasks better, worse and equal, with a two-sided sign test.
  Different seeds see different tasks in each window, so only these common tasks are compared.
* `paired_groups`: for each other run with the same task at every step (the same seed), per
  50-step window, the groups in which the first run has more successes, fewer, or as many; with a
  two-sided sign test; and the successes and blocks of both runs in those windows.

Usage::

    poetry run python scripts/plots/b6_a3_s1.py reports/17-b6-a3-s1/extra.json \
        A3s1=runs/b6-a3-s1 A3=runs/b6-a3-s0 A2=runs/b6-a2-s0 A0=runs/b6-a0-s0
"""

from __future__ import annotations

import json
import sys
from collections import Counter, defaultdict
from math import comb
from pathlib import Path
from typing import Any

from b6_a3 import TRANSFER, task_category
from b6_smoke import BLOCK_RE, episode_texts, episodes_by_step

CHECK_RULES = {"R10", "R13", "R16", "R17", "R19"}
WINDOW = 50
GROUP = 8
PAIRED_RANGES = ((0, 49), (100, 199))


def sign_test(better: int, worse: int) -> float:
    """Two-sided sign test, ties left out.

    :param better: Tasks where the first run is better.
    :param worse: Tasks where it is worse.
    :returns: The p-value (1 if there is no untied task).
    """
    n = better + worse
    if n == 0:
        return 1.0
    k = min(better, worse)
    return min(1.0, 2 * sum(comb(n, i) for i in range(k + 1)) / 2**n)


def groups(run: Path) -> list[tuple[int, list[tuple[dict, str]]]]:
    """The groups of a run: step and its 8 (record, text) pairs, in order.

    :param run: Run folder.
    :returns: One entry per group.
    :raises ValueError: If a group's records and texts do not name one and the same task.
    """
    eps = episodes_by_step(run / "episodes_train.jsonl")
    txt = episode_texts(run / "texts_train.txt")
    out = []
    for step in sorted(eps):
        recs, texts = eps[step], txt[step]
        if len(recs) != len(texts):
            raise ValueError(f"{run} step {step}: {len(recs)} records, {len(texts)} texts")
        for g in range(0, len(recs), GROUP):
            grp = list(zip(recs[g : g + GROUP], texts[g : g + GROUP], strict=True))
            task = grp[0][0]["task_id"]
            for r, t in grp:
                if r["task_id"] != task or not t.split("| ", 1)[1].startswith(task):
                    raise ValueError(f"{run} step {step}: group mixes tasks")
            out.append((step, grp))
    return out


def summarize(run: Path) -> dict[str, Any]:
    """All counts of one run (see the module docstring).

    :param run: Run folder.
    :returns: `r9`, `windows`, `transfer_groups`.
    """
    r9 = Counter()
    r9_tasks = set()
    win: dict[str, Counter] = defaultdict(Counter)
    tg: dict[str, dict[str, Any]] = defaultdict(
        lambda: {"groups": 0, "with": Counter(), "without": Counter(), "after_block": 0}
    )
    for step, grp in groups(run):
        lo = step // WINDOW * WINDOW
        w = f"{lo}-{lo + WINDOW - 1}"
        blocks = [BLOCK_RE.findall(t) for _, t in grp]
        n9 = [b.count("R9") for b in blocks]
        if any(n9):
            r9["groups"] += 1
            r9["groups_mixed"] += not all(n9)
            r9["rollouts"] += len(grp)
            r9["rollouts_with"] += sum(1 for x in n9 if x)
            r9["rollouts_with_one"] += sum(1 for x in n9 if x == 1)
            r9["successes_with"] += sum(
                r["success"] for (r, _), x in zip(grp, n9, strict=True) if x
            )
            r9_tasks.add(grp[0][0]["task_id"])
        tr = [TRANSFER in t for _, t in grp]
        if any(tr) and not all(tr):
            g = tg[w]
            g["groups"] += 1
            for (r, t), x in zip(grp, tr, strict=True):
                side = g["with" if x else "without"]
                side["successes"] += r["success"]
                side["episodes"] += 1
                side["advantage_sum"] += r["advantage"]
                if x:
                    g["after_block"] += bool(BLOCK_RE.findall(t[: t.find(TRANSFER)]))
        for (r, _), b, x in zip(grp, blocks, tr, strict=True):
            c = win[w]
            cat = task_category(r["task_id"])
            c["episodes"] += 1
            c["check_try"] += bool(CHECK_RULES & set(b))
            c[f"episodes_{cat}"] += 1
            c[f"transfer_{cat}"] += x
            if "R5" in b:
                c["r5_block"] += 1
                c["r5_block_transfer"] += x
                c["r5_block_success"] += r["success"]
                c[f"r5_block_{cat}"] += 1
    r9["tasks"] = len(r9_tasks)
    return {
        "r9": dict(r9),
        "windows": {
            k: dict(v) for k, v in sorted(win.items(), key=lambda kv: int(kv[0].split("-")[0]))
        },
        "transfer_groups": {
            k: {**v, "with": dict(v["with"]), "without": dict(v["without"])}
            for k, v in sorted(tg.items(), key=lambda kv: int(kv[0].split("-")[0]))
        },
    }


def task_success(run: Path, lo: int, hi: int) -> dict[str, float]:
    """Mean success per task over steps `lo` to `hi` (inclusive).

    :param run: Run folder.
    :param lo: First step.
    :param hi: Last step.
    :returns: Task id to its mean success.
    """
    d: dict[str, list[bool]] = defaultdict(list)
    for step, grp in groups(run):
        if lo <= step <= hi:
            for r, _ in grp:
                d[r["task_id"]].append(r["success"])
    return {k: sum(v) / len(v) for k, v in d.items()}


def paired(runs: dict[str, Path], lo: int, hi: int) -> dict[str, Any]:
    """The first run against each other run on the tasks both saw in steps `lo`–`hi`.

    :param runs: Name to run folder; the first is compared with the rest.
    :param lo: First step.
    :param hi: Last step.
    :returns: Per other run: tasks, mean successes, better/worse/equal, p, and per category.
    """
    names = list(runs)
    rates = {n: task_success(p, lo, hi) for n, p in runs.items()}
    base = rates[names[0]]
    out = {}
    for other in names[1:]:
        o = rates[other]
        common = sorted(set(base) & set(o))
        better = sum(base[t] > o[t] for t in common)
        worse = sum(base[t] < o[t] for t in common)
        cats: dict[str, list[float]] = defaultdict(lambda: [0, 0.0, 0.0])
        for t in common:
            c = cats[task_category(t)]
            c[0] += 1
            c[1] += base[t]
            c[2] += o[t]
        out[other] = {
            "tasks": len(common),
            "mean_first": sum(base[t] for t in common) / len(common),
            "mean_other": sum(o[t] for t in common) / len(common),
            "better": better,
            "worse": worse,
            "equal": len(common) - better - worse,
            "p": sign_test(better, worse),
            "by_category": {
                k: {"tasks": v[0], "mean_first": v[1] / v[0], "mean_other": v[2] / v[0]}
                for k, v in sorted(cats.items())
            },
        }
    return out


def paired_groups(runs: dict[str, Path]) -> dict[str, Any]:
    """The first run against each other run with the same tasks at every step, group by group.

    :param runs: Name to run folder; the first is compared with the rest.
    :returns: Per other run with the same task order: per window, groups better, worse and equal
        by successes, the sign test, and both runs' successes and blocks. Runs with another task
        order are left out.
    """
    names = list(runs)
    gs = {n: groups(p) for n, p in runs.items()}
    base = gs[names[0]]
    out = {}
    for other in names[1:]:
        o = gs[other]
        same = len(o) == len(base) and all(
            sa == sb and ga[0][0]["task_id"] == gb[0][0]["task_id"]
            for (sa, ga), (sb, gb) in zip(base, o, strict=True)
        )
        if not same:
            continue
        win: dict[str, Counter] = defaultdict(Counter)
        for (step, ga), (_, gb) in zip(base, o, strict=True):
            lo = step // WINDOW * WINDOW
            c = win[f"{lo}-{lo + WINDOW - 1}"]
            na = sum(r["success"] for r, _ in ga)
            nb = sum(r["success"] for r, _ in gb)
            c["groups"] += 1
            c["better"] += na > nb
            c["worse"] += na < nb
            c["successes_first"] += na
            c["successes_other"] += nb
            c["blocks_first"] += sum(r["blocks"] for r, _ in ga)
            c["blocks_other"] += sum(r["blocks"] for r, _ in gb)
        out[other] = {
            w: {**dict(c), "p": sign_test(c["better"], c["worse"])}
            for w, c in sorted(win.items(), key=lambda kv: int(kv[0].split("-")[0]))
        }
    return out


def main() -> None:
    """Writes the JSON file named by the first argument."""
    out = Path(sys.argv[1])
    runs = {}
    for arg in sys.argv[2:]:
        name, folder = arg.split("=", 1)
        runs[name] = Path(folder)
    result: dict[str, Any] = {n: summarize(p) for n, p in runs.items()}
    result["paired"] = {f"{lo}-{hi}": paired(runs, lo, hi) for lo, hi in PAIRED_RANGES}
    result["paired_groups"] = paired_groups(runs)
    out.write_text(json.dumps(result, indent=1) + "\n")
    print(json.dumps(result["paired"], indent=1))


if __name__ == "__main__":
    main()
