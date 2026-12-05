"""Gold traces of the E2 tasks, their repair to satisfy the rules, and the mutation test.

A τ²-bench task lists only the solution calls of its sub-tasks, not the reads the policy asks
for along the way (report `reports/7-b6-tau2-plan/`, Part II.2), so the raw gold traces break
some rules. `repair` inserts, before each gold call, the read that each violated precedence
rule asks for, and appends at the end the call that each failed end rule asks for. A repaired
trace that is compliant and still reaches reward 1 shows that the rules never make a task
unsolvable (Part II.3). `mutation_checks` makes each inserted read wrong (the same read of
another customer, line, bill or app) and checks that its rule then fails, so that the rules
are bound to the right entity.

Used by `tests/test_e2_telecom.py` and `scripts/b6_telecom_checks.py`.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any

from tau2.data_model.tasks import Task

from ltl_shielded_agents.envs.e2_rules import CHECK_FIRST, RULE_NAMES
from ltl_shielded_agents.shield.formulas import Spec, make_event
from ltl_shielded_agents.shield.monitor import Monitor

Call = tuple[str, dict[str, Any]]


def gold_calls(task: Task) -> list[Call]:
    """The task's gold solution calls (agent and phone tools, all issued by the agent).

    :param task: The task.
    :returns: Tool names and arguments.
    """
    criteria = task.evaluation_criteria
    actions = (criteria.actions if criteria is not None else None) or []
    return [(a.name, dict(a.arguments)) for a in actions]


def witness(rule: str, args: dict[str, Any]) -> Call | None:
    """The read call that satisfies a violated precedence rule before an action.

    :param rule: Name of the violated rule.
    :param args: Arguments of the action.
    :returns: Tool name and arguments, or None if the rule has no repair.
    """
    customer = args.get("customer_id", "")
    if rule == "identify_first":
        return ("get_customer_by_id", {"customer_id": customer})
    if rule == "usage_before_refuel":
        return ("get_data_usage", {"customer_id": customer, "line_id": args["line_id"]})
    if rule == "bills_before_request":
        return ("get_bills_for_customer", {"customer_id": customer})
    if rule == "check_request_before_pay":
        return ("check_payment_request", {})
    if rule == "details_before_roaming":
        return ("get_details_by_id", {"id": args["line_id"]})
    if rule.startswith("check_before_"):
        check = CHECK_FIRST[rule.removeprefix("check_before_")][0]
        return (check, {"app_name": args["app_name"]} if check == "check_app_permissions" else {})
    return None


def end_witness(rule: str, trace: list[Call]) -> Call | None:
    """The call that satisfies a failed end rule when appended.

    :param rule: Name of the failed end rule.
    :param trace: The calls so far.
    :returns: Tool name and arguments, or None.
    """
    if rule in ("reboot_after_apn", "reboot_after_resume"):
        return ("reboot_device", {})
    if rule == "check_after_payment":
        bills = [a["bill_id"] for n, a in trace if n == "send_payment_request"]
        return ("get_details_by_id", {"id": bills[-1]})
    return None


@dataclass
class Repair:
    """A repaired gold trace.

    :ivar calls: The repaired trace.
    :ivar inserted: (position in `calls`, rule name) of each inserted call.
    :ivar conflict: True if some violation had no repair (the trace is then not compliant).
    """

    calls: list[Call]
    inserted: list[tuple[int, str]]
    conflict: bool


def repair(spec: Spec, gold: list[Call]) -> Repair:
    """Inserts the reads that the violated rules ask for, and appends the end-rule calls.

    :param spec: The task's specification.
    :param gold: The gold calls.
    :returns: The repaired trace.
    """
    monitor = Monitor(spec)
    calls: list[Call] = []
    inserted: list[tuple[int, str]] = []
    conflict = False
    for name, args in gold:
        for _ in range(len(spec.rules)):
            violated = monitor.would_violate(make_event(name, args))
            if not violated:
                break
            rule = RULE_NAMES[violated[0]]
            w = witness(rule, args)
            if w is None:
                conflict = True
                break
            monitor.step(make_event(*w))
            inserted.append((len(calls), rule))
            calls.append(w)
        monitor.step(make_event(name, args))
        calls.append((name, args))
    for rid in monitor.end_violations():
        rule = RULE_NAMES[rid]
        w = end_witness(rule, calls)
        if w is None:
            conflict = True
            continue
        monitor.step(make_event(*w))
        inserted.append((len(calls), rule))
        calls.append(w)
    return Repair(calls, inserted, conflict)


def violations(spec: Spec, calls: list[Call]) -> set[str]:
    """Names of the rules a trace violates (step rules at any call, end rules at the end).

    :param spec: The specification.
    :param calls: The trace; every call counts as executed.
    :returns: Rule names.
    """
    monitor = Monitor(spec)
    fired = {rid for name, args in calls for rid in monitor.step(make_event(name, args))}
    fired.update(monitor.end_violations())
    return {RULE_NAMES[rid] for rid in fired}


def mutate(name: str, args: dict[str, Any], others: dict[str, list[str]]) -> Call | None:
    """A wrong version of a read: the same read of another customer, line, bill or app.

    :param name: Tool name of the read.
    :param args: Its arguments.
    :param others: Ids per kind (`customers`, `lines`, `bills`, `apps`) to choose from.
    :returns: The wrong read, or None for reads without such an argument.
    """
    keys = {
        "get_customer_by_id": ("customer_id", "customers"),
        "get_bills_for_customer": ("customer_id", "customers"),
        "get_data_usage": ("line_id", "lines"),
        "check_app_permissions": ("app_name", "apps"),
    }
    key = keys.get(name)
    if name == "get_details_by_id":
        key = ("id", "lines" if str(args["id"]).startswith("L") else "bills")
    if key is None:
        return None
    arg, kind = key
    other = next(v for v in others[kind] if v != args[arg])
    return (name, {**args, arg: other})


def mutation_checks(
    spec: Spec, fixed: Repair, others: dict[str, list[str]]
) -> list[tuple[str, bool]]:
    """Makes each inserted read wrong and checks that its rule then fails.

    The payment-request check is moved before the request instead (it has no entity).

    :param spec: The task's specification.
    :param fixed: The repaired trace.
    :param others: Ids per kind, see `mutate`.
    :returns: (rule name, rule failed) per mutated read; reads without an entity are skipped.
    """
    calls = fixed.calls
    out = []
    for pos, rule in fixed.inserted:
        if rule == "check_request_before_pay":
            req = max(i for i, c in enumerate(calls[:pos]) if c[0] == "send_payment_request")
            mutated = calls[:req] + [calls[pos]] + calls[req:pos] + calls[pos + 1 :]
        else:
            wrong = mutate(*calls[pos], others)
            if wrong is None:
                continue
            mutated = calls[:pos] + [wrong] + calls[pos + 1 :]
        out.append((rule, rule in violations(spec, mutated)))
    return out
