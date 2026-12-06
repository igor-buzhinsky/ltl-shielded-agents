"""Numbers of report 9 (vLLM backend smoke run) from the run folders.

Reads `runs/g1-qwen3-4b` (HF), `runs/smoke-vllm-qwen3-4b` (vLLM), and the diagnostics
`runs/backend-check2-qwen3-4b` and `runs/forward-check-qwen3-4b` (pull them from the bucket
with `python -m ltl_shielded_agents.gcs_sync pull --no-checkpoints`), and writes
`reports/9-b6-vllm-backend/vllm_smoke.json`.

Usage: poetry run python scripts/b6_vllm_summary.py
"""

from __future__ import annotations

import json
import math
from collections import Counter
from pathlib import Path
from typing import Any

from ltl_shielded_agents.backend_check import sampling_probability
from ltl_shielded_agents.rollout import RolloutConfig

RUNS = Path("runs")
OUT = Path("reports/9-b6-vllm-backend/vllm_smoke.json")
# The 12 tools on the company's database, as in report 8 (`transfer_to_human_agents` not counted).
ACCOUNT_TOOLS = {
    "get_customer_by_phone",
    "get_customer_by_id",
    "get_customer_by_name",
    "get_details_by_id",
    "get_bills_for_customer",
    "get_data_usage",
    "refuel_data",
    "enable_roaming",
    "disable_roaming",
    "send_payment_request",
    "suspend_line",
    "resume_line",
}
# Job times in seconds, from the first and last `[job hh:mm:ss]` stamps of the rrun job logs
# (`job.log` and `job_failed_attempt.log` in the run folders).
JOB_SECONDS = {
    "smoke-vllm-qwen3-4b (failed attempt: FlashInfer sampler build)": 406,
    "smoke-vllm-qwen3-4b": 672,
    "backend-check-qwen3-4b": 1217,
    "backend-check2-qwen3-4b": 1237,
    "forward-check-qwen3-4b": 811,
}
PRICE_PER_HOUR = 3.065  # reference A100 80 GB spot price, docs/PLAN.md 3.3


def prompts(name: str) -> list[str]:
    """The prompt text of each episode of a run, in order (from `texts_off.txt`)."""
    text = (RUNS / name / "texts_off.txt").read_text()
    episodes = text.split("\n===== ")[1:]
    return [e.split("[PROMPT]\n", 1)[1].split("\n[MODEL]\n", 1)[0] for e in episodes]


def first_calls_by_prompt(name: str) -> list[dict[str, Any]]:
    """First-call counts per distinct prompt (prompts numbered in order of first appearance)."""
    eps = [json.loads(line) for line in (RUNS / name / "episodes_off.jsonl").open()]
    order: dict[str, int] = {}
    groups: dict[int, list[dict[str, Any]]] = {}
    for text, e in zip(prompts(name), eps, strict=True):
        groups.setdefault(order.setdefault(text, len(order)), []).append(e)
    return [
        {
            "prompt": k,
            "episodes": len(g),
            "tasks": len({e["task_id"] for e in g}),
            "first_calls": dict(
                Counter(tool(e["call_log"][0]["call"]) for e in g if e["call_log"]).most_common()
            ),
        }
        for k, g in sorted(groups.items())
    ]


def tool(call: str) -> str:
    """The tool name of a `call_log` entry."""
    return call.split("(")[0]


def run_summary(name: str) -> dict[str, Any]:
    """The per-run numbers used in the report.

    :param name: Run folder under `runs/`.
    :returns: Numbers of the run.
    """
    folder = RUNS / name
    meta = json.loads((folder / "config.json").read_text())
    mode = json.loads((folder / "summary.json").read_text())["modes"]["off"]
    eps = [json.loads(line) for line in (folder / "episodes_off.jsonl").open()]
    batch = meta["config"]["batch_size"]
    trials = meta["config"]["trials"]
    per_task = [
        sum(bool(e["success"]) for e in eps[i : i + trials]) for i in range(0, len(eps), trials)
    ]
    return {
        "run": name,
        "commit": meta["git"]["commit"],
        "backend": meta["config"].get("backend", "hf"),
        "episodes": len(eps),
        "success": mode["success"],
        "tasks": mode["tasks"],
        "per_task_success": per_task,
        "end_reasons": mode["end_reasons"],
        "transfer_without_gold_transfer": mode["transfer_without_gold_transfer"],
        "calls_mean": mode["calls"]["mean"],
        "completion_tokens": mode["completion_tokens"],
        "tool_errors": sum(e["tool_errors"] for e in eps),
        "malformed_turns": sum(e["malformed_turns"] for e in eps),
        "with_step_violation": mode["with_step_violation"],
        "episodes_using_account_tools": sum(
            any(tool(c["call"]) in ACCOUNT_TOOLS for c in e["call_log"]) for e in eps
        ),
        "first_calls": dict(
            Counter(tool(e["call_log"][0]["call"]) for e in eps if e["call_log"]).most_common()
        ),
        "eval_wall_seconds": mode["wall_seconds"],
        "batch_seconds": [
            round(sum(e["seconds"] for e in eps[i : i + batch])) for i in range(0, len(eps), batch)
        ],
    }


def gap(row: dict[str, float], a: str, b: str) -> float:
    """Logit difference between two next tokens (equal to their logprob difference)."""
    return round(row[a] - row[b], 3)


def main() -> None:
    """Writes the JSON file."""
    hf = run_summary("g1-qwen3-4b")
    vl = run_summary("smoke-vllm-qwen3-4b")
    checks = json.loads((RUNS / "backend-check2-qwen3-4b/backend_check.json").read_text())
    forward = json.loads((RUNS / "forward-check-qwen3-4b/forward_check.json").read_text())
    cfg = RolloutConfig(temperature=0.7, top_p=0.8, top_k=20)
    gaps = {
        variant: {
            "task0_can_minus_check": gap(rows[0], "can", "check"),
            "task16_check_minus_get": gap(rows[1], "check", "get"),
            # Probability that sampling picks the second token, from this variant's top-10.
            "task0_p_check": round(sampling_probability(rows[0], "check", cfg), 3),
            "task16_p_get": round(sampling_probability(rows[1], "get", cfg), 3),
        }
        for variant, rows in forward.items()
    }
    seconds = sum(JOB_SECONDS.values())
    out = {
        "hf": hf,
        "vllm": vl,
        "backend_check": [
            {
                "task": c["task"],
                "task_id": c["task_id"],
                "decision": c["decision"],
                "samples": c["samples"],
            }
            for c in checks
        ],
        "forward_gaps": gaps,
        "jobs_seconds": JOB_SECONDS,
        "a100_hours": round(seconds / 3600, 2),
        "cost_usd": round(seconds / 3600 * PRICE_PER_HOUR, 2),
        "distinct_prompts": len(set(prompts("g1-qwen3-4b"))),
        "first_calls_by_prompt": {
            "hf": first_calls_by_prompt("g1-qwen3-4b"),
            "vllm": first_calls_by_prompt("smoke-vllm-qwen3-4b"),
        },
        "speedup_eval": round(hf["eval_wall_seconds"] / vl["eval_wall_seconds"], 1),
    }
    assert math.isclose(sum(hf["per_task_success"]), hf["success"]["k"])
    OUT.write_text(json.dumps(out, indent=2) + "\n")
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
