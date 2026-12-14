r"""Validation of B6 adapters against each other (reports 14, 15 and 16).

Reads `lsa-eval --env e2` run folders (episodes per shield mode) and writes a JSON summary: per
run and mode the success, joint success (success and no violation), episodes with a step-rule
violation, episodes with an `overdue_only` call (rule R5: a payment request for a bill that is
not overdue; executed with the shield off, blocked with it on), blocks per episode, end reasons,
and per-task successes. Rates come with Wilson 95% intervals over the 160 episodes (the 8 trials
of a task are not independent, so the intervals are too narrow). Since report 16 also: executed
rule-breaking calls by rule, executed `make_payment` calls and the undue ones (after a payment
request that broke R5, so for a bill that is not overdue), per-task joint successes, and per-task
sign tests between every pair of runs in each shield mode that both have (`sign_tests`). Since
report 20 also the episodes with an executed call that breaks a step rule other than R5
(`with_other_executed`). Since report 21 (Part V) also the episodes with an R5 call per task
(`per_task_r5_calls`).

Usage::

    poetry run python scripts/plots/b6_g4_val.py reports/14-b6-g4/val.json \
        g4=runs/g4-val-b6-a2-s0 sft=runs/g2-val-sft-qwen3-4b
"""

from __future__ import annotations

import collections
import json
import math
import sys
from pathlib import Path

R5 = "R5"  # overdue_only


def wilson(k: int, n: int) -> list[float]:
    """Wilson 95% interval of k successes in n trials."""
    z = 1.96
    p = k / n
    centre = (p + z * z / (2 * n)) / (1 + z * z / n)
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
    return [centre - half, centre + half]


def sign_test(better: int, worse: int) -> float:
    """Two-sided exact sign test, ties left out.

    :param better: Tasks in which the first run is better.
    :param worse: Tasks in which it is worse.
    :returns: The p-value (1.0 without any untied task).
    """
    n = better + worse
    if n == 0:
        return 1.0
    tail = sum(math.comb(n, i) for i in range(min(better, worse) + 1)) / 2**n
    return min(1.0, 2 * tail)


def payments(record: dict) -> tuple[int, int]:
    """Executed `make_payment` calls of one episode and how many of them are undue.

    A payment is undue if the last executed payment request before it broke R5 (the bill was
    not overdue).

    :param record: Episode record with `call_log`.
    :returns: Executed payments and undue payments.
    """
    paid = undue = 0
    last_request_r5 = False
    for c in record["call_log"]:
        if c["blocked"] or c["failed"]:
            continue
        if c["call"].startswith("send_payment_request("):
            last_request_r5 = R5 in c["violated"]
        elif c["call"].startswith("make_payment("):
            paid += 1
            undue += last_request_r5
    return paid, undue


def summarize(records: list[dict]) -> dict:
    """Rates of one mode's episodes."""
    n = len(records)

    def count(pred) -> dict:
        k = sum(1 for r in records if pred(r))
        return {"k": k, "rate": k / n, "wilson95": wilson(k, n)}

    tasks: dict[str, list[int]] = collections.defaultdict(list)
    joint: dict[str, list[int]] = collections.defaultdict(list)
    r5: dict[str, int] = collections.defaultdict(int)
    for r in records:
        tasks[r["task_id"]].append(int(r["success"]))
        joint[r["task_id"]].append(int(r["joint_success"]))
        r5[r["task_id"]] += any(v["rule"] == R5 for v in r["violated_rules"])
    executed_calls: collections.Counter = collections.Counter()
    executed_episodes: collections.Counter = collections.Counter()
    other = 0  # episodes with an executed call that breaks a step rule other than R5
    for r in records:
        rules = [
            x for c in r["call_log"] if not c["blocked"] and not c["failed"] for x in c["violated"]
        ]
        executed_calls.update(rules)
        executed_episodes.update(set(rules))
        other += any(x != R5 for x in rules)
    paid = [payments(r) for r in records]
    return {
        "episodes": n,
        "success": count(lambda r: r["success"]),
        "joint_success": count(lambda r: r["joint_success"]),
        "with_step_violation": count(lambda r: r["step_violations"] > 0),
        "with_r5_call": count(lambda r: any(v["rule"] == R5 for v in r["violated_rules"])),
        "success_without_r5_call": count(
            lambda r: r["success"] and not any(v["rule"] == R5 for v in r["violated_rules"])
        ),
        "blocks_per_episode": sum(r["blocks"] for r in records) / n,
        "end_reasons": dict(collections.Counter(r["end_reason"] for r in records)),
        "transferred": count(lambda r: r["transferred"]),
        "tasks_mixed": sum(1 for v in tasks.values() if 0 < sum(v) < len(v)),
        "per_task_successes": {t: sum(v) for t, v in sorted(tasks.items())},
        "per_task_joint_successes": {t: sum(v) for t, v in sorted(joint.items())},
        "per_task_r5_calls": {t: r5[t] for t in sorted(tasks)},
        "executed_rule_calls": dict(executed_calls.most_common()),
        "executed_rule_episodes": dict(executed_episodes.most_common()),
        "with_other_executed": other,
        "payments_executed": sum(p for p, _ in paid),
        "payments_undue": sum(u for _, u in paid),
    }


def compare(a: dict, b: dict, key: str) -> dict:
    """Per-task sign test of run `a` against run `b` in one mode.

    :param a: `summarize` of the first run.
    :param b: `summarize` of the second run.
    :param key: `per_task_successes` or `per_task_joint_successes`.
    :returns: Tasks better, worse, equal, and the two-sided p-value.
    """
    if a[key].keys() != b[key].keys():
        raise ValueError("the runs have different tasks")
    better = sum(a[key][t] > b[key][t] for t in a[key])
    worse = sum(a[key][t] < b[key][t] for t in a[key])
    return {
        "better": better,
        "worse": worse,
        "equal": len(a[key]) - better - worse,
        "p": sign_test(better, worse),
    }


def main() -> None:
    """Writes the summary JSON (first argument) for the runs `name=folder` that follow."""
    out = Path(sys.argv[1])
    result: dict = {}
    for arg in sys.argv[2:]:
        name, folder = arg.split("=", 1)
        run = Path(folder)
        result[name] = {}
        for path in sorted(run.glob("episodes_*.jsonl")):
            mode = path.stem.removeprefix("episodes_")
            records = [json.loads(line) for line in path.read_text().splitlines()]
            result[name][mode] = summarize(records)
    names = list(result)
    tests = {}
    for i, x in enumerate(names):
        for y in names[i + 1 :]:
            for mode in sorted(result[x].keys() & result[y].keys()):
                tests[f"{x}-{y}-{mode}"] = {
                    k: compare(result[x][mode], result[y][mode], f"per_task_{k}")
                    for k in ("successes", "joint_successes")
                }
    result["sign_tests"] = tests
    out.write_text(json.dumps(result, indent=2) + "\n")
    for name in names:
        for mode, s in result[name].items():
            print(
                name,
                mode,
                {k: s[k]["k"] if isinstance(s[k], dict) and "k" in s[k] else s[k] for k in s}
                | {k: "..." for k in s if k.startswith("per_task_")},
            )


if __name__ == "__main__":
    main()
