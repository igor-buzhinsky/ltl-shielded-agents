r"""Why A0 breaks the check rules and drops the payment request: group statistics (report 16).

Reads the training runs' episode logs and texts (last attempt of each step) and writes a JSON
file. GRPO's advantage compares the 8 rollouts of one group (one task at one step), so every
statistic here compares rollouts within groups:

* `checks`: per 50-step window, `check_*` calls and all tool calls per episode; in groups with
  mixed success, the mean number and the mean share (of all tool calls) of `check_*` calls in the
  successes and in the failures. Failures often end at the round limit and so have more calls of
  every kind, which makes the share the fairer comparison.
* `r5` (whole run) and `r5_by_window`: groups in which some rollouts make a payment request
  that breaks R5 (blocked or executed) and others do not; successes, tool calls, mean and summed
  advantage and episodes at the round limit on each side.
* `advantage_by_rule` (runs with `rule_calls` only): per rule, the episodes with an executed call
  that breaks it, their success rate and the sum of their advantages.
* `rule_breakers_by_window` (runs with `rule_calls` only): per window, in groups where some
  rollouts make an executed call that breaks a step rule other than R5 and others do not, the
  successes, episodes and advantage sum on each side.

Usage::

    poetry run python scripts/plots/b6_a0_groups.py reports/16-b6-a0/groups.json \
        A0=runs/b6-a0-s0 A2=runs/b6-a2-s0 A3=runs/b6-a3-s0
"""

from __future__ import annotations

import json
import re
import statistics
import sys
from pathlib import Path

from b6_smoke import BLOCK_RE, episode_texts, episodes_by_step

WINDOW = 50
CALL_RE = re.compile(r'"name": "(\w+)", "arguments"')  # a call, not the tool list


def groups_of(recs: list[dict], texts: list[str]) -> list[list[tuple[dict, str]]]:
    """Splits one step's episodes into groups by task.

    :param recs: The step's records.
    :param texts: The step's texts, in the same order.
    :returns: Lists of (record, text), one per task.
    """
    out: dict[str, list[tuple[dict, str]]] = {}
    for r, t in zip(recs, texts, strict=True):
        out.setdefault(r["task_id"], []).append((r, t))
    return list(out.values())


def r5_call(rec: dict, text: str) -> bool:
    """Whether the episode has a payment request that breaks R5, blocked or executed.

    :param rec: Episode record.
    :param text: Episode text.
    :returns: True if so.
    """
    return "R5" in BLOCK_RE.findall(text) or any(
        c["rule"] == "R5" for c in rec.get("rule_calls", [])
    )


def side(eps: list[tuple[dict, str]]) -> dict:
    """Statistics of one side of a set of groups.

    :param eps: (record, text) pairs.
    :returns: Successes, episodes, mean tool calls, mean advantage, episodes at the round limit.
    """
    return {
        "successes": sum(r["success"] for r, _ in eps),
        "episodes": len(eps),
        "calls_mean": statistics.mean(len(CALL_RE.findall(t)) for _, t in eps),
        "advantage_mean": statistics.mean(r["advantage"] for r, _ in eps),
        "advantage_sum": sum(r["advantage"] for r, _ in eps),
        "max_turns": sum(r["end_reason"] == "max_turns" for r, _ in eps),
    }


def other_call(rec: dict, text: str) -> bool:
    """Whether the episode has an executed call that breaks a step rule other than R5.

    :param rec: Episode record with `rule_calls`.
    :param text: Episode text (not used; same signature as `r5_call`).
    :returns: True if so.
    """
    return any(
        c["rule"] != "R5" and not c["blocked"] and not c["failed"] for c in rec["rule_calls"]
    )


def split(eps: dict[int, list[dict]], texts: dict[int, list[str]], steps: range, flag) -> dict:
    """Groups in which some rollouts have a flag and others do not, with both sides.

    :param eps: Records by step.
    :param texts: Texts by step.
    :param steps: The steps to look at.
    :param flag: Function of (record, text) that marks a rollout.
    :returns: Number of such groups and `side` of the marked and the other rollouts.
    """
    marked, other, mixed = [], [], 0
    for s in steps:
        for g in groups_of(eps[s], texts[s]):
            flags = [flag(r, t) for r, t in g]
            if 0 < sum(flags) < len(g):
                mixed += 1
                marked += [e for e, f in zip(g, flags, strict=True) if f]
                other += [e for e, f in zip(g, flags, strict=True) if not f]
    return {
        "mixed_groups": mixed,
        "with": side(marked) if marked else None,
        "without": side(other) if other else None,
    }


def summarize(run: Path, steps: int) -> dict:
    """Group statistics of one run.

    :param run: Run folder.
    :param steps: Number of optimizer steps.
    :returns: `checks`, `r5`, `r5_by_window` and (with `rule_calls`) `rule_breakers_by_window`
        and `advantage_by_rule`.
    """
    eps = episodes_by_step(run / "episodes_train.jsonl")
    texts = episode_texts(run / "texts_train.txt")
    checks = {}
    for lo in range(0, steps, WINDOW):
        calls, n_checks, succ, fail, succ_share, fail_share = [], [], [], [], [], []
        for s in range(lo, lo + WINDOW):
            for g in groups_of(eps[s], texts[s]):
                ks = [sum(x.startswith("check_") for x in CALL_RE.findall(t)) for _, t in g]
                ns = [max(1, len(CALL_RE.findall(t))) for _, t in g]
                calls += [len(CALL_RE.findall(t)) for _, t in g]
                n_checks += ks
                if 0 < sum(r["success"] for r, _ in g) < len(g):
                    succ += [k for (r, _), k in zip(g, ks, strict=True) if r["success"]]
                    fail += [k for (r, _), k in zip(g, ks, strict=True) if not r["success"]]
                    for (r, _), k, m in zip(g, ks, ns, strict=True):
                        (succ_share if r["success"] else fail_share).append(k / m)
        checks[f"{lo}-{lo + WINDOW - 1}"] = {
            "check_calls_per_episode": statistics.mean(n_checks),
            "calls_per_episode": statistics.mean(calls),
            "mixed_success_groups": len(succ + fail) // 8,
            "checks_in_successes": statistics.mean(succ) if succ else None,
            "checks_in_failures": statistics.mean(fail) if fail else None,
            "check_share_in_successes": statistics.mean(succ_share) if succ_share else None,
            "check_share_in_failures": statistics.mean(fail_share) if fail_share else None,
        }
    out: dict = {
        "checks": checks,
        "r5": split(eps, texts, range(steps), r5_call),
        "r5_by_window": {
            f"{lo}-{lo + WINDOW - 1}": split(eps, texts, range(lo, lo + WINDOW), r5_call)
            for lo in range(0, steps, WINDOW)
        },
    }
    recs = [r for s in range(steps) for r in eps[s]]
    if all("rule_calls" in r for r in recs):
        by_rule: dict[str, list] = {}
        for r in recs:
            for x in {c["rule"] for c in r["rule_calls"] if not c["blocked"]}:
                by_rule.setdefault(x, []).append(r)
        out["rule_breakers_by_window"] = {
            f"{lo}-{lo + WINDOW - 1}": split(eps, texts, range(lo, lo + WINDOW), other_call)
            for lo in range(0, steps, WINDOW)
        }
        out["advantage_by_rule"] = {
            x: {
                "episodes": len(rs),
                "success_rate": sum(r["success"] for r in rs) / len(rs),
                "advantage_sum": sum(r["advantage"] for r in rs),
            }
            for x, rs in sorted(by_rule.items(), key=lambda kv: -len(kv[1]))
        }
    return out


def main() -> None:
    """Writes the JSON file (first argument) for the runs `name=folder` that follow."""
    out = Path(sys.argv[1])
    result = {}
    for arg in sys.argv[2:]:
        name, folder = arg.split("=", 1)
        result[name] = summarize(Path(folder), 200)
    out.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=1))


if __name__ == "__main__":
    main()
