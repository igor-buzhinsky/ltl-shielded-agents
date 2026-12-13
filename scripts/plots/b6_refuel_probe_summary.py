r"""Summary of the refuel probe jobs (report 20, Part IV).

Reads the `probe.jsonl` files that `ltl_shielded_agents.refuel_probe` writes (here copied from
the job logs, whose `PROBE` lines they are) and writes, per adapter and context set, the number
of contexts, the median and mean probability of `refuel_data` as the next call, the number of
contexts above 0.5, the median probability of the call the episode really made, and how many of
those calls were `refuel_data` (the next call, not later in the episode); for the ablations, the
median and maximum per label kind; for a self-check job, the probability of the real call at the
scored turns and at the refuel turns.

Usage::

    poetry run python scripts/plots/b6_refuel_probe_summary.py reports/20-b6-seed2/probe.json \
        runs/probe-refuel-b6-a3-s2/probe.jsonl runs/probe-refuel-b6-a3-s2-ckpt/probe.jsonl
"""

from __future__ import annotations

import json
import statistics
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

TARGET = "refuel_data"


def summarize(rows: list[dict[str, Any]]) -> dict[str, Any]:
    """Per (adapter, set) context statistics and per-label ablation statistics.

    :param rows: `PROBE` rows of one job.
    :returns: `contexts` keyed `adapter/set`, `ablations` keyed by label kind.
    """
    groups: dict[str, list[dict[str, Any]]] = defaultdict(list)
    drops: list[float] = []
    lasts: dict[str, list[float]] = defaultdict(list)
    own: list[float] = []
    own_refuel: list[float] = []
    for r in rows:
        if r["kind"] == "self":
            own.append(r["p"][r["actual"]])
            if r["actual"] == TARGET:
                own_refuel.append(r["p"][TARGET])
        elif r["kind"] == "context":
            groups[f"{r['adapter']}/{r['set']}"].append(r)
        elif r["label"].startswith("drop"):
            drops.append(r["p"][TARGET])
        else:
            lasts[r["label"]].append(r["p"][TARGET])
    out: dict[str, Any] = {"contexts": {}, "ablations": {}}
    if own:
        out["self_check"] = {
            "turns": len(own),
            "median_p_actual": statistics.median(own),
            "mean_p_actual": statistics.mean(own),
            "below_0.1": sum(p < 0.1 for p in own),
            "refuel_turns": len(own_refuel),
            "min_p_refuel_at_refuel_turns": min(own_refuel) if own_refuel else None,
        }
    for key, rs in groups.items():
        ps = [r["p"][TARGET] for r in rs]
        actual = [r["p"][r["actual"]] for r in rs if r["actual"]]
        out["contexts"][key] = {
            "n": len(rs),
            "median_p_refuel": statistics.median(ps),
            "mean_p_refuel": statistics.mean(ps),
            "above_half": sum(p > 0.5 for p in ps),
            "median_p_actual": statistics.median(actual) if actual else None,
            "actual_refuel": sum(r["actual"] == TARGET for r in rs),
        }
    if drops:
        out["ablations"]["drop one turn"] = {"n": len(drops), "max_p_refuel": max(drops)}
    for label, ps in lasts.items():
        out["ablations"][label] = {
            "n": len(ps),
            "median_p_refuel": statistics.median(ps),
            "max_p_refuel": max(ps),
        }
    return out


def main() -> None:
    """Writes the summary of each `probe.jsonl` argument to the output JSON file."""
    out = Path(sys.argv[1])
    result = {}
    for arg in sys.argv[2:]:
        rows = [json.loads(line) for line in Path(arg).read_text().splitlines()]
        result[Path(arg).parent.name] = summarize(rows)
    out.write_text(json.dumps(result, indent=1) + "\n")
    print(json.dumps(result, indent=1))


if __name__ == "__main__":
    main()
