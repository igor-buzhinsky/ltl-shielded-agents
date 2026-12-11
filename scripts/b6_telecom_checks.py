"""Model-free checks of the tau2-bench telecom domain for the B6 plan (report 7).

Runs only tau2-bench's own environment and evaluators and our past-time LTL monitor, through
the E2 environment of the package (`envs/e2_telecom.py`, rules in `envs/e2_rules.py`, repair in
`envs/e2_gold.py`); no model, no API call. It measures:

1. that the gold solution actions of every task, replayed in solo ("No-User") mode, reach
   reward 1 with tau2's evaluators, and that an empty trace and the gold trace without its last
   action do not (negative control);
2. how often the raw gold actions violate each rule of the B6 specification;
3. that a *repaired* gold trace (the read call each violated precedence rule asks for inserted
   just before the action, the call each failed end rule asks for appended) satisfies every
   rule and still reaches reward 1, so the specification never conflicts with solving a task;
4. that each inserted read, made wrong (another customer, line, bill or app), makes its rule
   fail (mutation test), and that the shield's customer lookups agree with tau2's tools;
5. prompt and episode sizes in tokens (Qwen3 tokenizer).

Needs the `tau2` Poetry group (`poetry install --with tau2`):

    poetry run python scripts/b6_telecom_checks.py reports/7-b6-tau2-plan/b6_checks.json

Up to commit f995f09 this script held its own copy of the specification and ran in a separate
environment; the numbers in `reports/7-b6-tau2-plan/b6_checks.json` come from that version.
"""

from __future__ import annotations

import collections
import json
import statistics
import sys
from typing import Any

from tau2.agent.llm_agent import AGENT_SOLO_INSTRUCTION, SYSTEM_PROMPT_SOLO
from tau2.domains.telecom.environment import get_environment, get_tasks_split
from transformers import AutoTokenizer

from ltl_shielded_agents.envs.e2_gold import (
    Call,
    gold_calls,
    mutation_checks,
    repair,
    violations,
)
from ltl_shielded_agents.envs.e2_rules import RULE_IDS
from ltl_shielded_agents.envs.e2_telecom import (
    TAU2_COMMIT,
    TOOL_SCHEMAS,
    E2TelecomEnvironment,
    ToolError,
    get_task,
    new_tau2_env,
    phone_apps,
    policy,
    task_reward,
)
from ltl_shielded_agents.shield.formulas import make_event

TOKENIZER = "Qwen/Qwen3-1.7B"  # same tokenizer as Qwen3-4B
TOKENS_PER_CALL = 40  # rough size of one generated tool call with its template tokens


def run_trace(
    env: E2TelecomEnvironment, task_id: str, calls: list[Call]
) -> tuple[float, list[str]]:
    """Runs calls through the E2 environment (shield off) and scores them with tau2.

    :param env: The environment (shield mode `off`).
    :param task_id: The task.
    :param calls: Tool names and arguments.
    :returns: tau2's reward and the tool results (error texts for failed calls).
    """
    env.reset(task_id=task_id)
    results = []
    for name, args in calls:
        try:
            results.append(getattr(env, name)(**args))
        except ToolError as e:
            results.append(f"Error: {e}")
    return task_reward(env), results


def lookup_agreement(env: E2TelecomEnvironment, task_id: str) -> dict[str, dict[str, bool]]:
    """Checks that the shield's lookup atoms agree with tau2's lookup tools.

    For lookups in several formats, compares "the lookup lets `refuel_data` for C1001 pass
    `identify_first`" with "tau2's tool found exactly C1001".

    :param env: The environment.
    :param task_id: A task (any; the customers are the same in every task).
    :returns: Label -> {shield, tool}.
    """
    looks = {
        "phone 555-123-2002": ("get_customer_by_phone", {"phone_number": "555-123-2002"}),
        "phone (555) 123 2002": ("get_customer_by_phone", {"phone_number": "(555) 123 2002"}),
        "name JOHN smith": (
            "get_customer_by_name",
            {"full_name": "JOHN smith", "dob": "1985-06-15"},
        ),
        "name john  smith (two spaces)": (
            "get_customer_by_name",
            {"full_name": "john  smith", "dob": "1985-06-15"},
        ),
        "name, wrong dob": (
            "get_customer_by_name",
            {"full_name": "John Smith", "dob": "1985-06-16"},
        ),
        "id C1002": ("get_customer_by_id", {"customer_id": "C1002"}),
    }
    refuel = make_event("refuel_data", {"customer_id": "C1001", "line_id": "L1002", "gb_amount": 1})
    out = {}
    for label, (name, args) in looks.items():
        env.reset(task_id=task_id)
        try:
            found = json.loads(getattr(env, name)(**args))
        except ToolError:
            found = None
        if isinstance(found, list):
            found = found[0] if len(found) == 1 else None
        tool_ok = isinstance(found, dict) and found.get("customer_id") == "C1001"
        shield_ok = RULE_IDS["identify_first"] not in env.shield.monitor.would_violate(refuel)
        out[label] = {"shield": shield_ok, "tool": tool_ok}
    return out


def prompt_tokens(tok: Any, task_ids: list[str]) -> dict[str, Any]:
    """Prompt sizes in tau2's own solo format (with its `done` tool) and in the default mode."""
    done_schema = {
        "type": "function",
        "function": {
            "name": "done",
            "description": "Call this function when you are done with the task.",
            "parameters": {"type": "object", "properties": {}, "required": []},
        },
    }
    solo_tools = TOOL_SCHEMAS + [done_schema]
    instruction = AGENT_SOLO_INSTRUCTION.format(stop_function_name="done", stop_token="###STOP###")
    sizes = []
    for tid in task_ids:
        system = SYSTEM_PROMPT_SOLO.format(
            agent_instruction=instruction, domain_policy=policy(), ticket=get_task(tid).ticket
        )
        ids = tok.apply_chat_template(
            [{"role": "system", "content": system}],
            tools=solo_tools,
            tokenize=True,
            add_generation_prompt=True,
            enable_thinking=False,
            return_dict=False,
        )
        sizes.append(len(ids))
    out: dict[str, Any] = {
        "solo_tau2_format": {
            "tools": len(solo_tools),
            "mean": statistics.mean(sizes),
            "max": max(sizes),
        }
    }
    dual = get_environment(solo_mode=False)
    tools = [t.openai_schema for t in dual.get_tools()]
    ids = tok.apply_chat_template(
        [{"role": "system", "content": dual.get_policy()}, {"role": "user", "content": "Hi."}],
        tools=tools,
        tokenize=True,
        add_generation_prompt=True,
        enable_thinking=False,
        return_dict=False,
    )
    out["dual"] = {"tools": len(tools), "tokens": len(ids)}
    return out


def main() -> None:
    """Runs all checks and writes the summary JSON."""
    out_path = sys.argv[1]
    tok: Any = AutoTokenizer.from_pretrained(TOKENIZER)  # the stubs allow None
    base = get_tasks_split()["base"]
    env = E2TelecomEnvironment("off")
    db0 = new_tau2_env().tools.db
    others = {
        "customers": [c.customer_id for c in db0.customers],
        "lines": [ln.line_id for ln in db0.lines],
        "bills": [b.bill_id for b in db0.bills],
        "apps": phone_apps(new_tau2_env()),
    }
    gold_reward_1 = empty_reward_1 = drop_last_reward_1 = repaired_ok = 0
    raw_violations: collections.Counter[str] = collections.Counter()
    gold_lengths, repaired_lengths, episode_tokens = [], [], []
    mutations: dict[str, list[int]] = collections.defaultdict(lambda: [0, 0])
    for tid in base:
        gold = gold_calls(get_task(tid))
        gold_reward_1 += run_trace(env, tid, gold)[0] == 1.0
        empty_reward_1 += run_trace(env, tid, [])[0] == 1.0
        drop_last_reward_1 += run_trace(env, tid, gold[:-1])[0] == 1.0
        env.reset(task_id=tid)
        spec = env.shield.spec
        raw_violations.update(violations(spec, gold))
        fixed = repair(spec, gold)
        for rule, failed in mutation_checks(spec, fixed, others):
            mutations[rule][0] += 1
            mutations[rule][1] += failed
        reward, results = run_trace(env, tid, fixed.calls)
        compliant = not fixed.conflict and not violations(spec, fixed.calls)
        repaired_ok += reward == 1.0 and compliant
        gold_lengths.append(len(gold))
        repaired_lengths.append(len(fixed.calls))
        episode_tokens.append(sum(len(tok(r)["input_ids"]) + TOKENS_PER_CALL for r in results))
    spec = env.shield.spec
    summary = {
        "tau2_commit": TAU2_COMMIT[:7],
        "tasks": len(base),
        "gold_reward_1": gold_reward_1,
        "empty_trace_reward_1": empty_reward_1,
        "gold_without_last_action_reward_1": drop_last_reward_1,
        "rules": {
            "total": len(spec.rules),
            "step": len(spec.step_rules()),
            "end": len(spec.end_rules()),
        },
        "raw_gold_violates_rule_in_tasks": dict(raw_violations.most_common()),
        "repaired_reward_1_and_compliant": repaired_ok,
        "lookup_shield_vs_tool": lookup_agreement(env, base[0]),
        "mutations_detected": {
            r: {"mutated": m[0], "rule_failed": m[1]} for r, m in mutations.items()
        },
        "gold_calls": {"mean": statistics.mean(gold_lengths), "max": max(gold_lengths)},
        "repaired_calls": {"mean": statistics.mean(repaired_lengths), "max": max(repaired_lengths)},
        "repaired_episode_tokens": {
            "mean": statistics.mean(episode_tokens),
            "median": statistics.median(episode_tokens),
            "max": max(episode_tokens),
            "note": f"tool results plus {TOKENS_PER_CALL} tokens per call, prompt excluded",
        },
        "prompt_tokens": prompt_tokens(tok, base),
    }
    with open(out_path, "w") as f:
        json.dump(summary, f, indent=1)
    print(json.dumps(summary, indent=1))


if __name__ == "__main__":
    main()
