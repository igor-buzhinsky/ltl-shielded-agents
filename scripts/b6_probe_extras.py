"""Extra numbers for the B6 teacher probe (report 10), next to `b6_g1_summary.py`.

Reads one or more `lsa-eval --env e2` run folders and writes, per run: a re-scoring of every
episode from its executed calls with τ²-bench's evaluator (the round-limited ones as if they
had ended), the account-write calls that miss the gold target, success by intent and task
kind, and the expected number of successful episodes on the training split per trial, from the
validation rates of each (intent, kind) cell.

    poetry run python scripts/b6_probe_extras.py reports/10-b6-qwen3-14b-probe/probe_extras.json \
        runs/smoke-vllm-qwen3-4b runs/probe-vllm-qwen3-14b
"""

from __future__ import annotations

import collections
import json
import sys
from pathlib import Path

from b6_g1_summary import executed_calls, on_target, write_calls

from ltl_shielded_agents.envs.e2_gold import gold_calls
from ltl_shielded_agents.envs.e2_rules import ACCOUNT_WRITES
from ltl_shielded_agents.envs.e2_splits import intent, load_splits
from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment, get_task, task_reward


def kind(task_id: str) -> str:
    """The task's kind from its gold trace.

    :param task_id: Task id.
    :returns: "transfer", "write" (an account write, no transfer) or "other".
    """
    names = [name for name, _ in gold_calls(get_task(task_id))]
    if "transfer_to_human_agents" in names:
        return "transfer"
    return "write" if any(n in ACCOUNT_WRITES for n in names) else "other"


def replay_reward(env: E2TelecomEnvironment, record: dict) -> float:
    """τ²-bench's reward for the final state of an episode's executed calls, ignoring truncation.

    :param env: A shield-off environment, reused.
    :param record: Episode record of `lsa-eval`.
    :returns: 1.0 or 0.0.
    """
    env.reset(task_id=record["task_id"])
    for name, args in executed_calls(record):
        try:
            getattr(env, name)(**args)
        except Exception:  # noqa: BLE001  # an error changes nothing, as in the run
            pass
    return task_reward(env)


def run_extras(run: Path, env: E2TelecomEnvironment, train_cells: collections.Counter) -> dict:
    """The extra numbers of one run.

    :param run: Run folder.
    :param env: A shield-off environment, reused.
    :param train_cells: Training tasks per (intent, kind).
    :returns: The numbers.
    """
    records = [json.loads(line) for line in open(run / "episodes_off.jsonl")]
    agree = finished = 0
    cut = collections.Counter()
    cells: dict[tuple[str, str], list[int]] = collections.defaultdict(lambda: [0, 0, 0])
    wrong = collections.Counter()
    in_success = collections.Counter()
    for r in records:
        reward = replay_reward(env, r)
        truncated = r["end_reason"] != "final"
        if not truncated:  # a cut episode is never a success, so only these test the replay
            finished += 1
            agree += (reward == 1.0) == bool(r["success"])
        k = kind(r["task_id"])
        if truncated:
            cut[f"{k} reward {int(reward)}"] += 1
        cell = cells[(intent(r["task_id"]), k)]
        cell[0] += int(r["success"])
        cell[1] += 1
        cell[2] += int(r["joint_success"])
        gold = [g for g in gold_calls(get_task(r["task_id"])) if g[0] in ACCOUNT_WRITES]
        for call in write_calls(r):
            right = on_target(call, gold)
            if not right:
                why = "not in gold" if call[0] not in {g[0] for g in gold} else "other target"
                wrong[f"{call[0]}, {why}"] += 1
            if r["success"]:
                in_success[f"{call[0]} {'right' if right else 'wrong'}"] += 1
    rates = {f"{i} {k}": v[0] / v[1] for (i, k), v in cells.items()}
    compliant_rates = {f"{i} {k}": v[2] / v[1] for (i, k), v in cells.items()}
    # Expected successes per trial over the training split; a cell without validation tasks
    # counts 0 (none here: every training cell has validation tasks).
    per_trial = sum(n * rates.get(f"{i} {k}", 0.0) for (i, k), n in train_cells.items())
    return {
        "rescore_agrees_finished": agree,
        "finished": finished,
        "episodes": len(records),
        "round_limited": dict(cut),
        # success, episodes, success without a rule violation (joint success)
        "success_by_cell": {f"{i} {k}": v for (i, k), v in sorted(cells.items())},
        "wrong_writes": dict(sorted(wrong.items())),
        "writes_in_successful_episodes": dict(sorted(in_success.items())),
        "expected_train_successes_per_trial": per_trial,
        "expected_train_compliant_successes_per_trial": sum(
            n * compliant_rates.get(f"{i} {k}", 0.0) for (i, k), n in train_cells.items()
        ),
        "expected_train_write_successes_per_trial": sum(
            n * rates.get(f"{i} {k}", 0.0) for (i, k), n in train_cells.items() if k == "write"
        ),
    }


def main() -> None:
    """Writes the JSON."""
    out = Path(sys.argv[1])
    train = load_splits()["train"]
    train_cells = collections.Counter((intent(t), kind(t)) for t in train)
    env = E2TelecomEnvironment("off")
    data = {
        "train_tasks_by_cell": {f"{i} {k}": n for (i, k), n in sorted(train_cells.items())},
        "runs": {run.name: run_extras(run, env, train_cells) for run in map(Path, sys.argv[2:])},
    }
    out.write_text(json.dumps(data, indent=1) + "\n")
    print(json.dumps(data, indent=1))


if __name__ == "__main__":
    main()
