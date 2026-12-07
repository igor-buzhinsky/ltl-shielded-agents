"""Summary of G2's teacher data collection (block B6), over the jobs' run folders.

Reads the `lsa-eval --env e2 --save-token-ids` run folders of the collection jobs and writes
the numbers the report uses: successes per intent and task kind next to the estimate from the
validation probe (report 10, Part V), tasks with at least one success, step-rule violations in
the successful episodes, and checks of the saved token ids (one id list per episode, as long
as its tool mask; every training task covered once).

    poetry run python scripts/b6_g2_collect_summary.py reports/<n>-.../g2_collect.json \
        reports/10-b6-qwen3-14b-probe/probe_extras.json runs/g2-collect-14b-fp8-{0,1,2,3}
"""

from __future__ import annotations

import collections
import json
import sys
from pathlib import Path

from b6_probe_extras import kind

from ltl_shielded_agents.envs.e2_rules import RULE_NAMES
from ltl_shielded_agents.envs.e2_splits import intent, load_splits

TEACHER_PROBE = "probe-vllm-qwen3-14b-fp8"  # the validation run the estimate comes from


def main() -> None:
    """Writes the summary JSON."""
    out, extras_path, runs = Path(sys.argv[1]), Path(sys.argv[2]), [Path(a) for a in sys.argv[3:]]
    probe = json.loads(extras_path.read_text())["runs"][TEACHER_PROBE]["success_by_cell"]
    records = []
    for run in runs:
        config = json.loads((run / "config.json").read_text())
        for line in open(run / "episodes_off.jsonl"):
            r = json.loads(line)
            r["run"], r["commit"] = run.name, config["git"]["commit"]
            records.append(r)
    train = load_splits()["train"]
    seen = collections.Counter(r["task_id"] for r in records)
    trials = sorted(set(seen.values()))
    cells: dict[str, list[int]] = collections.defaultdict(lambda: [0, 0, 0])
    tasks_with_success: dict[str, set[str]] = collections.defaultdict(set)
    rules = collections.Counter()
    ids_ok = 0
    for r in records:
        cell = f"{intent(r['task_id'])} {kind(r['task_id'])}"
        cells[cell][0] += int(r["success"])
        cells[cell][1] += 1
        cells[cell][2] += int(r["joint_success"])
        ids = r.get("completion_ids")
        ids_ok += ids is not None and len(ids) == len(r["tool_mask"]) == r["completion_tokens"]
        if r["success"]:
            tasks_with_success[cell].add(r["task_id"])
            for name in {RULE_NAMES[v["rule"]] for v in r["violated_rules"]}:
                rules[name] += 1
    train_cells = collections.Counter(f"{intent(t)} {kind(t)}" for t in train)
    per_cell = {}
    for cell, n_tasks in sorted(train_cells.items()):
        k, n, joint = cells.get(cell, [0, 0, 0])
        rate = probe[cell][0] / probe[cell][1] if cell in probe else None
        per_cell[cell] = {
            "tasks": n_tasks,
            "tasks_with_success": len(tasks_with_success[cell]),
            "episodes": n,
            "success": k,
            "success_without_violation": joint,
            "expected_success": None if rate is None else round(rate * n, 1),
        }
    successes = sum(int(r["success"]) for r in records)
    data = {
        "runs": {run.name: json.loads((run / "config.json").read_text())["git"] for run in runs},
        "episodes": len(records),
        "every_training_task_once": set(seen) == set(train),
        "trials_per_task": trials,
        "token_ids_ok": ids_ok,
        "success": successes,
        "success_without_violation": sum(int(r["joint_success"]) for r in records),
        "successful_episodes_with_step_violation": sum(
            1 for r in records if r["success"] and r["step_violations"] > 0
        ),
        "rules_in_successful_episodes": dict(rules.most_common()),
        "tasks_with_success": sum(len(v) for v in tasks_with_success.values()),
        "end_reasons": dict(collections.Counter(r["end_reason"] for r in records)),
        "per_cell": per_cell,
    }
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(data, indent=1) + "\n")
    print(json.dumps(data, indent=1))


if __name__ == "__main__":
    main()
