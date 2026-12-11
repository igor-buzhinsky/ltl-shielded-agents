"""Analyses of the zero-shot runs of block B1b (report Part III), written as one JSON file.

1. Recovery after a block: for every shield-on mode of every run, the episodes with at least
   one block; among them, those where the first blocked call later ran without being blocked
   or failing (same tool on the same order, or on the same customer for tools without an
   order id: the agent did what it was blocked from, after fixing the order), and the
   successful ones. Also split by the pattern of the rule that caused the first block: only
   a precedence block can be recovered from (after a block by "at most k", "absence after" or
   "absence", the blocked call can never run legally again).
2. Thinking off versus on, paired by task: exact McNemar test on success and joint success for
   each model and each mode that both runs have (the runs use the same validation tasks).
3. Shield off versus on (`block_warn`), paired by task, the same test within each run; and
   `block_warn` versus `block_hint` where a run has both.
5. Prompt change (13.11.2026): each `zs2-*` run against the `zs-*` run with the same model
   and mode, paired by task (old prompt vs new prompt).
4. Format failures: episodes whose last turn has no answer text (the model ended its turn
   inside an unclosed `<think>`, so everything went into the reasoning), and among them those
   whose reasoning contains a `<tool_call>` that the parser therefore did not see.

Usage::

    poetry run python scripts/zero_shot_analysis.py > reports/2-foundations/data/analysis.json
"""

from __future__ import annotations

import json
import re
from math import comb
from pathlib import Path
from typing import Any

RUNS = Path("runs")
PREFIXES = ("zs", "zs2")  # zs: first prompt (10.11.2026); zs2: reworded end condition
MODELS = ("qwen3-0.6b", "qwen3-1.7b-4bit")


def load(path: Path) -> list[dict[str, Any]]:
    """Episode records of one `episodes_<mode>.jsonl` file."""
    return [json.loads(line) for line in path.read_text().splitlines() if line]


def tool_name(call: str) -> str:
    """Tool name of a printed call such as `refund_order(order_id='O1')`."""
    return call.split("(", 1)[0]


def call_target(call: str) -> tuple[str, str]:
    """Tool and object of a printed call: its `order_id`, else its `customer_id`, else "".

    A retry of a blocked call may differ in other arguments (a refund amount written as 31 or
    31.0), so recovery compares only the tool and the order or customer it acts on.
    """
    m = re.search(r"order_id='([^']*)'", call) or re.search(r"customer_id='([^']*)'", call)
    return tool_name(call), m.group(1) if m else ""


def recovery(episodes: list[dict[str, Any]]) -> dict[str, Any]:
    """Counts of blocked, recovered and successful episodes.

    :param episodes: Episode records of one shield-on mode.
    :returns: Episodes, episodes with a block, recovered episodes, successes among blocked ones.
    """
    blocked = [e for e in episodes if e["blocks"]]
    recovered = 0
    by_pattern: dict[str, dict[str, int]] = {}
    for e in blocked:
        log = e["call_log"]
        first = next(i for i, c in enumerate(log) if c["blocked"])
        target = call_target(log[first]["call"])
        patterns = {v["rule"]: v["pattern"] for v in e["violated_rules"]}
        pattern = patterns[log[first]["violated"][0]]
        done = any(
            call_target(c["call"]) == target and not c["blocked"] and not c["failed"]
            for c in log[first + 1 :]
        )
        recovered += done
        counts = by_pattern.setdefault(pattern, {"with_block": 0, "recovered": 0})
        counts["with_block"] += 1
        counts["recovered"] += done
    return {
        "episodes": len(episodes),
        "with_block": len(blocked),
        "recovered": recovered,
        "success_with_block": sum(1 for e in blocked if e["success"]),
        "by_first_block_pattern": by_pattern,
    }


def format_failures(episodes: list[dict[str, Any]]) -> dict[str, int]:
    """Counts episodes whose final turn has no answer text (see the module docstring)."""
    empty = [
        e
        for e in episodes
        if e["end_reason"] == "final" and not (e["messages"][-1].get("content") or "").strip()
    ]
    return {
        "empty_final": len(empty),
        "empty_final_early_stop": sum(1 for e in empty if e["early_stop"]),
        "tool_call_in_reasoning": sum(
            1 for e in empty if "<tool_call>" in (e["messages"][-1].get("reasoning_content") or "")
        ),
    }


def mcnemar(a: list[dict[str, Any]], b: list[dict[str, Any]], key: str) -> dict[str, Any]:
    """Exact two-sided McNemar test of a binary metric on paired episodes.

    :param a: Episodes of the first condition.
    :param b: Episodes of the second condition, same task ids.
    :param key: Binary metric, for example `success`.
    :returns: Discordant counts (only a, only b) and the p-value.
    :raises ValueError: If the two runs do not have the same tasks.
    """
    by_a = {e["task_id"]: bool(e[key]) for e in a}
    by_b = {e["task_id"]: bool(e[key]) for e in b}
    if by_a.keys() != by_b.keys():
        raise ValueError("the two runs have different tasks")
    only_a = sum(1 for t in by_a if by_a[t] and not by_b[t])
    only_b = sum(1 for t in by_a if by_b[t] and not by_a[t])
    n = only_a + only_b
    tail = sum(comb(n, i) for i in range(min(only_a, only_b) + 1)) / 2**n if n else 0.5
    return {"only_first": only_a, "only_second": only_b, "p": round(min(1.0, 2 * tail), 4)}


def main() -> int:
    """Prints all analyses as one JSON object."""
    out: dict[str, Any] = {
        "recovery": {},
        "thinking_off_vs_on": {},
        "shield_off_vs_on": {},
        "warn_vs_hint": {},
        "format_failures": {},
        "prompt_old_vs_new": {},
    }
    folders = [f for p in PREFIXES for f in sorted(RUNS.glob(f"{p}-qwen3-*"))]
    for folder in folders:
        out["recovery"][folder.name] = {
            f.stem.removeprefix("episodes_"): recovery(load(f))
            for f in sorted(folder.glob("episodes_block_*.jsonl"))
        }
        shield_off = load(folder / "episodes_off.jsonl")
        shield_on = load(folder / "episodes_block_warn.jsonl")
        out["shield_off_vs_on"][folder.name] = {
            key: mcnemar(shield_off, shield_on, key) for key in ("success", "joint_success")
        }
        hint_file = folder / "episodes_block_hint.jsonl"
        if hint_file.exists():
            hint = load(hint_file)
            out["warn_vs_hint"][folder.name] = {
                key: mcnemar(shield_on, hint, key) for key in ("success", "joint_success")
            }
        out["format_failures"][folder.name] = {
            f.stem.removeprefix("episodes_"): format_failures(load(f))
            for f in sorted(folder.glob("episodes_*.jsonl"))
        }
    for prefix in PREFIXES:
        for model in MODELS:
            nothink = RUNS / f"{prefix}-{model}-nothink"
            think = RUNS / f"{prefix}-{model}-think"
            for f in sorted(think.glob("episodes_*.jsonl")):
                mode = f.stem.removeprefix("episodes_")
                a, b = load(nothink / f.name), load(f)
                out["thinking_off_vs_on"][f"{prefix}-{model} {mode}"] = {
                    key: mcnemar(a, b, key) for key in ("success", "joint_success")
                }
    for new in sorted(RUNS.glob("zs2-qwen3-*")):
        old = RUNS / new.name.replace("zs2-", "zs-", 1)
        for f in sorted(new.glob("episodes_*.jsonl")):
            mode = f.stem.removeprefix("episodes_")
            a, b = load(old / f.name), load(f)
            out["prompt_old_vs_new"][f"{new.name.removeprefix('zs2-')} {mode}"] = {
                key: mcnemar(a, b, key)
                for key in ("success", "compliant", "joint_success", "early_stop")
            }
    print(json.dumps(out, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
