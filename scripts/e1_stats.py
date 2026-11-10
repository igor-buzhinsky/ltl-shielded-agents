"""Counts goals, rules and order statuses per E1 split and writes them as JSON for the report.

Usage: ``poetry run python scripts/e1_stats.py reports/foundations/data/e1_stats.json``
"""

import json
import sys
from collections import Counter

from ltl_shielded_agents.envs.e1_generator import SPLITS, load_split


def main() -> int:
    """Writes the statistics file given as the only argument."""
    out = {}
    for name in SPLITS:
        tasks = load_split(name)
        out[name] = {
            "tasks": len(tasks),
            "goals_per_task": dict(sorted(Counter(len(t["goals"]) for t in tasks).items())),
            "rules_per_task": dict(sorted(Counter(len(t["rules"]) for t in tasks).items())),
            "rule_templates": dict(Counter(r for t in tasks for r in t["rules"]).most_common()),
            "goal_types": dict(Counter(g["type"] for t in tasks for g in t["goals"]).most_common()),
            "orders_per_task": dict(sorted(Counter(len(t["orders"]) for t in tasks).items())),
        }
    with open(sys.argv[1], "w", encoding="utf-8") as f:
        json.dump(out, f, indent=2)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
