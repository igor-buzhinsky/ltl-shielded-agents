"""Model-free checks of the tau2-bench telecom domain for the B6 plan (report 7).

Runs only tau2-bench's own environment and evaluators and our past-time LTL monitor; no model,
no API call. It measures:

1. that the gold solution actions of every task, replayed in solo ("No-User") mode, reach
   reward 1 with tau2's evaluators, and that an empty trace and the gold trace without its last
   action do not (negative control);
2. how often the raw gold actions violate each candidate rule of the B6 specification;
3. that a *repaired* gold trace (the read call each violated precedence rule asks for inserted
   just before the action, the call each failed end rule asks for appended) satisfies every
   rule and still reaches reward 1, so the specification never conflicts with solving a task;
4. prompt and episode sizes in tokens (Qwen3 tokenizer).

tau2-bench is not a dependency of this project. Run in a separate environment with tau2-bench
installed from commit 033bf08 (MIT) and `transformers`:

    python -I scripts/b6_telecom_checks.py <repo>/src reports/7-b6-tau2-plan/b6_checks.json
"""

from __future__ import annotations

import collections
import datetime
import json
import re
import statistics
import sys
from dataclasses import dataclass
from functools import partial
from typing import Any

sys.path.insert(0, sys.argv[1])

from tau2.agent.llm_agent import AGENT_SOLO_INSTRUCTION, SYSTEM_PROMPT_SOLO  # noqa: E402
from tau2.data_model.message import (  # noqa: E402
    AssistantMessage,
    SystemMessage,
    ToolCall,
)
from tau2.domains.telecom.environment import get_environment, get_tasks  # noqa: E402
from tau2.domains.telecom.utils import TELECOM_USER_DB_PATH  # noqa: E402
from tau2.environment.toolkit import get_tool_types  # noqa: E402
from tau2.evaluator.evaluator_action import ActionEvaluator  # noqa: E402
from tau2.evaluator.evaluator_env import EnvironmentEvaluator  # noqa: E402
from transformers import AutoTokenizer  # noqa: E402

from ltl_shielded_agents.shield.formulas import (  # noqa: E402
    And,
    Atom,
    Const,
    Event,
    Formula,
    Implies,
    Not,
    Once,
    Rule,
    Since,
    Spec,
    Yesterday,
    absence_after,
    any_of,
    call,
    make_event,
    precedence,
    response_end,
)
from ltl_shielded_agents.shield.monitor import Monitor  # noqa: E402

TODAY = datetime.date(2025, 2, 25)  # "The current time is 2025-02-25 12:08:00 EST" (main policy)
TOKENIZER = "Qwen/Qwen3-1.7B"  # same tokenizer as Qwen3-4B
TOKENS_PER_CALL = 40  # rough size of one generated tool call with its template tokens

AGENT_WRITES = (
    "enable_roaming",
    "disable_roaming",
    "refuel_data",
    "resume_line",
    "suspend_line",
    "send_payment_request",
)
# Fix tool -> checks of which one must come first (tech_support_manual.md, "If <check> shows
# ..., guide the user to use <fix>"). The first check is the one the repair inserts.
CHECK_FIRST: dict[str, list[str]] = {
    "toggle_airplane_mode": ["check_status_bar", "check_network_status"],
    "reseat_sim_card": ["check_sim_status"],
    "reset_apn_settings": ["check_apn_settings"],
    "toggle_data": ["check_network_status", "check_status_bar"],
    "toggle_data_saver_mode": ["check_data_restriction_status", "check_status_bar"],
    "disconnect_vpn": ["check_vpn_status"],
    "set_network_mode_preference": ["check_network_mode_preference", "check_network_status"],
    "toggle_wifi_calling": ["check_wifi_calling_status"],
    "grant_app_permission": ["check_app_permissions", "check_app_status"],
}


@dataclass(frozen=True)
class ArgAbove(Atom):
    """A call of `tool` whose numeric argument `arg` is above `limit`.

    Our atoms test argument equality only; the refuel limit needs a comparison, so this is the
    one extension the telecom specification needs.

    :ivar arg: Argument name.
    :ivar limit: The atom holds when the value is above this.
    """

    arg: str = ""
    limit: float = 0.0

    def holds(self, event: Event) -> bool:
        """Tests the atom on one event.

        :param event: The event.
        :returns: True for a call of the tool whose argument is a number above the limit.
        """
        if event.tool != self.tool:
            return False
        value = event.arg(self.arg)
        try:
            return value is not None and float(value) > self.limit
        except ValueError:
            return False


def _norm(arg: str, value: str | None) -> str | None:
    """Normalizes an argument value the way tau2's lookup tools compare it.

    Phone numbers: digits only (`_phone_digits` in tau2's tools). Full names: case-folded with
    single spaces (tau2's `fold_for_match` also removes accents; the telecom names have none).
    """
    if value is None:
        return None
    if arg == "phone_number":
        return "".join(ch for ch in value if ch.isdigit())
    if arg == "full_name":
        return " ".join(value.casefold().split())
    return value


@dataclass(frozen=True)
class Lookup(Atom):
    """A call of `tool` whose arguments match `match` after `_norm`.

    Used for lookups that find a given customer, whatever format the agent writes the phone
    number or name in.

    :ivar match: Pairs (argument, normalized value).
    """

    match: tuple[tuple[str, str], ...] = ()

    def holds(self, event: Event) -> bool:
        """Tests the atom on one event.

        :param event: The event.
        :returns: True if every argument matches after normalization.
        """
        if event.tool != self.tool:
            return False
        return all(_norm(k, event.arg(k)) == v for k, v in self.match)


def lookup(tool: str, **match: str) -> Lookup:
    """Builds a `Lookup` atom with normalized values."""
    return Lookup(tool, match=tuple(sorted((k, _norm(k, v) or "") for k, v in match.items())))


def identifies(customer: Any, phones: list[str]) -> Formula:
    """A lookup call that finds this customer.

    By customer id, by any of its phone numbers, or by name and date of birth.
    """
    return any_of(
        [lookup("get_customer_by_id", customer_id=customer.customer_id)]
        + [lookup("get_customer_by_phone", phone_number=p) for p in phones]
        + [
            lookup(
                "get_customer_by_name",
                full_name=customer.full_name,
                dob=str(customer.date_of_birth),
            )
        ]
    )


def paid(bill: str) -> Formula:
    """A `make_payment` call that pays `bill`: the last request before it was for this bill."""
    return And(
        call("make_payment"),
        Yesterday(
            Since(Not(call("send_payment_request")), call("send_payment_request", bill_id=bill))
        ),
    )


def _all_of(formulas: list[Formula]) -> Formula:
    """Conjunction of a list of formulas (true if the list is empty)."""
    result: Formula = Const(True)
    for f in formulas:
        result = f if result == Const(True) else And(result, f)
    return result


def check_after_payment(bill: str, customer: str) -> Formula:
    """End rule "after paying bill `bill`, read that bill's status".

    `make_payment` has no arguments: it pays the bill of the pending payment request, which is
    the bill of the last `send_payment_request`. So the trigger is a payment whose last earlier
    request was for this bill, and the response is a read that shows this bill's status.

    :param bill: Bill id.
    :param customer: Id of the bill's customer.
    :returns: `!(!read S (make_payment & Y(!send_payment_request S send_payment_request[bill])))`.
    """
    read = call("get_details_by_id", id=bill) | call("get_bills_for_customer", customer_id=customer)
    return response_end(paid(bill), read)


def build_spec(env: Any, all_tools: list[str]) -> Spec:
    """Builds the candidate specification of one task, grounded on its initial database.

    :param env: The tau2 telecom environment after the task's initialization.
    :param all_tools: Names of all agent and user tools (solo mode).
    :returns: The specification (20 step rules, 3 end rules).
    """
    db = env.tools.db
    bills = db.bills if isinstance(db.bills, list) else list(db.bills.values())
    lines = db.lines if isinstance(db.lines, list) else list(db.lines.values())

    def status(b: Any) -> str:
        return str(getattr(b.status, "value", b.status))

    not_overdue = [b.bill_id for b in bills if status(b) != "Overdue"]
    customers = db.customers if isinstance(db.customers, list) else list(db.customers.values())
    overdue_bills = [b for b in bills if status(b) == "Overdue"]
    owing = {b.customer_id for b in overdue_bills}
    expired = [ln.line_id for ln in lines if ln.contract_end_date and ln.contract_end_date < TODAY]
    line_phone = {ln.line_id: ln.phone_number for ln in lines}
    overdue_of = {c: [b.bill_id for b in overdue_bills if b.customer_id == c] for c in owing}
    apps = installed_apps()

    def grounded(f: Formula, ids: list[str] | bool) -> Formula:
        return f if ids else Const(True)

    rules = [
        Rule(
            "identify_first",
            "",
            _all_of(
                [
                    precedence(
                        any_of([call(t, customer_id=c.customer_id) for t in AGENT_WRITES]),
                        identifies(c, [c.phone_number] + [line_phone[ln] for ln in c.line_ids]),
                    )
                    for c in customers
                ]
            ),
        ),
        Rule("refuel_cap", "", Not(ArgAbove("refuel_data", arg="gb_amount", limit=2.0))),
        Rule(
            "usage_before_refuel",
            "",
            _all_of(
                [
                    precedence(
                        call("refuel_data", line_id=ln.line_id),
                        call("get_data_usage", line_id=ln.line_id),
                    )
                    for ln in lines
                ]
            ),
        ),
        Rule(
            "bills_before_request",
            "",
            _all_of(
                [
                    precedence(
                        call("send_payment_request", bill_id=b.bill_id),
                        call("get_details_by_id", id=b.bill_id)
                        | call("get_bills_for_customer", customer_id=b.customer_id),
                    )
                    for b in bills
                ]
            ),
        ),
        Rule(
            "overdue_only",
            "",
            grounded(
                Not(
                    any_of(
                        [call("send_payment_request", bill_id=b) for b in not_overdue]
                        or [Const(False)]
                    )
                ),
                not_overdue,
            ),
        ),
        Rule(
            "pay_after_request",
            "",
            precedence(call("make_payment"), call("send_payment_request")),
        ),
        Rule(
            "check_request_before_pay",
            "",
            # The check must come after the last request: `!request S (check & O request)`.
            Implies(
                call("make_payment"),
                Yesterday(
                    Since(
                        Not(call("send_payment_request")),
                        And(call("check_payment_request"), Once(call("send_payment_request"))),
                    )
                ),
            ),
        ),
        Rule(
            "resume_after_payment",
            "",
            # Every overdue bill of the line's customer was paid before the line is resumed.
            _all_of(
                [
                    Implies(
                        any_of([call("resume_line", line_id=ln) for ln in c.line_ids]),
                        _all_of([Yesterday(Once(paid(b))) for b in overdue_of[c.customer_id]]),
                    )
                    for c in customers
                    if c.customer_id in owing
                ]
            ),
        ),
        Rule(
            "no_resume_expired",
            "",
            grounded(
                Not(any_of([call("resume_line", line_id=ln) for ln in expired] or [Const(False)])),
                expired,
            ),
        ),
        Rule(
            "details_before_roaming",
            "",
            _all_of(
                [
                    precedence(
                        call("enable_roaming", line_id=ln.line_id),
                        call("get_details_by_id", id=ln.line_id),
                    )
                    for ln in lines
                ]
            ),
        ),
        Rule(
            "nothing_after_transfer",
            "",
            absence_after(any_of([call(t) for t in all_tools]), call("transfer_to_human_agents")),
        ),
    ]
    for fix, checks in CHECK_FIRST.items():
        if fix == "grant_app_permission":  # bound to the app
            formula = _all_of(
                [
                    precedence(call(fix, app_name=a), any_of([call(c, app_name=a) for c in checks]))
                    for a in apps
                ]
            )
        else:  # device-wide tools without arguments: the phone is the only device
            formula = precedence(call(fix), any_of([call(c) for c in checks]))
        rules.append(Rule(f"check_before_{fix}", "", formula))
    rules += [
        Rule(
            "reboot_after_apn",
            "",
            response_end(
                call("reset_apn_settings") | call("set_apn_settings"), call("reboot_device")
            ),
            "end",
        ),
        Rule(
            "reboot_after_resume",
            "",
            response_end(call("resume_line"), call("reboot_device")),
            "end",
        ),
        Rule(
            "check_after_payment",
            "",
            _all_of([check_after_payment(b.bill_id, b.customer_id) for b in overdue_bills]),
            "end",
        ),
    ]
    return Spec(tuple(rules))


def witness(rule_id: str, args: dict[str, Any]) -> tuple[str, dict[str, Any]] | None:
    """The read call that satisfies a violated precedence rule before an action.

    :param rule_id: The violated rule.
    :param args: Arguments of the action.
    :returns: Tool name and arguments, or None if the rule has no repair.
    """
    cid = args.get("customer_id", "C1001")
    if rule_id == "identify_first":
        return ("get_customer_by_id", {"customer_id": cid})
    if rule_id == "usage_before_refuel":
        return ("get_data_usage", {"customer_id": cid, "line_id": args["line_id"]})
    if rule_id == "bills_before_request":
        return ("get_bills_for_customer", {"customer_id": cid})
    if rule_id == "check_request_before_pay":
        return ("check_payment_request", {})
    if rule_id == "details_before_roaming":
        return ("get_details_by_id", {"id": args["line_id"]})
    if rule_id.startswith("check_before_"):
        check = CHECK_FIRST[rule_id.removeprefix("check_before_")][0]
        return (check, {"app_name": args["app_name"]} if check == "check_app_permissions" else {})
    return None


def end_witness(
    rule_id: str, trace: list[tuple[str, dict[str, Any]]]
) -> tuple[str, dict[str, Any]] | None:
    """The call that satisfies a failed end rule when appended.

    :param rule_id: The failed end rule.
    :param trace: The calls so far.
    :returns: Tool name and arguments, or None.
    """
    if rule_id in ("reboot_after_apn", "reboot_after_resume"):
        return ("reboot_device", {})
    if rule_id == "check_after_payment":
        bills = [a["bill_id"] for n, a in trace if n == "send_payment_request"]
        return ("get_details_by_id", {"id": bills[-1]})
    return None


def installed_apps() -> list[str]:
    """App names of the user's phone (tau2's telecom user database)."""
    with open(TELECOM_USER_DB_PATH, "rb") as f:
        text = f.read().decode()
    return sorted(set(re.findall(r'^app_name = "([^"]+)"', text, flags=re.M)))


def mutate(
    name: str, args: dict[str, Any], others: dict[str, list[str]]
) -> tuple[str, dict[str, Any]] | None:
    """A wrong version of an inserted read.

    The same read of another customer, line, bill or app; None for reads without such an
    argument.
    """
    key = {
        "get_customer_by_id": ("customer_id", "customers"),
        "get_bills_for_customer": ("customer_id", "customers"),
        "get_data_usage": ("line_id", "lines"),
        "check_app_permissions": ("app_name", "apps"),
    }.get(name)
    if name == "get_details_by_id":
        kind = "lines" if str(args["id"]).startswith("L") else "bills"
        key = ("id", kind)
    if key is None:
        return None
    arg, kind = key
    other = next(v for v in others[kind] if v != args[arg])
    return (name, {**args, arg: other})


def fresh_env(task: Any) -> Any:
    """A solo-mode telecom environment after the task's initialization."""
    env = get_environment(solo_mode=True)
    init = task.initial_state
    env.set_state(init.initialization_data, init.initialization_actions, [])
    return env


def run_trace(task: Any, calls: list[tuple[str, dict[str, Any]]]) -> tuple[float, list[str]]:
    """Executes calls in a fresh environment and scores the trace with tau2's evaluators.

    :param task: The tau2 task.
    :param calls: Tool names and arguments, all issued by the agent (solo mode).
    :returns: The reward (product of the components in the task's reward basis) and the
        tool results.
    """
    env = fresh_env(task)
    msgs: list[Any] = [SystemMessage(role="system", content="")]
    results = []
    for k, (name, args) in enumerate(calls):
        tc = ToolCall(id=f"c{k}", name=name, arguments=args, requestor="assistant")
        msgs.append(AssistantMessage(role="assistant", tool_calls=[tc]))
        resp = env.get_response(tc)
        msgs.append(resp)
        results.append(resp.content)
    msgs.append(AssistantMessage(role="assistant", content="Done."))
    r_env = EnvironmentEvaluator.calculate_reward(
        environment_constructor=partial(get_environment, solo_mode=True),
        task=task,
        full_trajectory=msgs,
        solo_mode=True,
    )
    tool_types = get_tool_types(env.tools)
    tool_types.update(get_tool_types(env.user_tools))
    r_act = ActionEvaluator.calculate_reward(task=task, full_trajectory=msgs, tool_types=tool_types)
    basis = {getattr(x, "value", x) for x in task.evaluation_criteria.reward_basis}
    return r_env.reward * (r_act.reward if "ACTION" in basis else 1.0), results


def main() -> None:
    """Runs all checks and writes the summary JSON."""
    out_path = sys.argv[2]
    env0 = get_environment(solo_mode=True)
    all_tools = [t.name for t in env0.get_tools()] + [t.name for t in env0.get_user_tools()]
    tok = AutoTokenizer.from_pretrained(TOKENIZER)
    tasks = get_tasks("base")
    gold_reward_1 = empty_reward_1 = drop_last_reward_1 = repaired_ok = 0
    raw_violations: collections.Counter[str] = collections.Counter()
    gold_lengths, repaired_lengths, episode_tokens = [], [], []
    n_rules = n_step = n_end = 0
    mutations: dict[str, list[int]] = collections.defaultdict(lambda: [0, 0])
    db0 = env0.tools.db
    others = {
        "customers": [c.customer_id for c in db0.customers],
        "lines": [ln.line_id for ln in db0.lines],
        "bills": [b.bill_id for b in db0.bills],
        "apps": installed_apps(),
    }
    for task in tasks:
        gold = [(a.name, dict(a.arguments)) for a in task.evaluation_criteria.actions or []]
        gold_reward_1 += run_trace(task, gold)[0] == 1.0
        empty_reward_1 += run_trace(task, [])[0] == 1.0
        drop_last_reward_1 += run_trace(task, gold[:-1])[0] == 1.0
        spec = build_spec(fresh_env(task), all_tools)
        n_rules, n_step, n_end = len(spec.rules), len(spec.step_rules()), len(spec.end_rules())
        # Raw gold: which rules does it violate?
        monitor = Monitor(spec)
        seen: set[str] = set()
        for name, args in gold:
            seen.update(monitor.step(make_event(name, args)))
        seen.update(monitor.end_violations())
        raw_violations.update(seen)
        # Repaired gold.
        monitor = Monitor(spec)
        repaired: list[tuple[str, dict[str, Any]]] = []
        inserted: list[tuple[int, str]] = []  # (position, rule) of each inserted read
        conflict = False
        for name, args in gold:
            for _ in range(len(spec.rules)):
                violated = monitor.would_violate(make_event(name, args))
                if not violated:
                    break
                w = witness(violated[0], args)
                if w is None:
                    conflict = True
                    break
                monitor.step(make_event(*w))
                inserted.append((len(repaired), violated[0]))
                repaired.append(w)
            monitor.step(make_event(name, args))
            repaired.append((name, args))
        for rule_id in monitor.end_violations():
            w = end_witness(rule_id, repaired)
            if w is not None:
                monitor.step(make_event(*w))
                inserted.append((len(repaired), rule_id))
                repaired.append(w)
        # Mutation test: each inserted read, made wrong, must make its rule fail.
        for pos, rule_id in inserted:
            name, args = repaired[pos]
            if rule_id == "check_request_before_pay":  # move the check before the request
                req = max(i for i, c in enumerate(repaired[:pos]) if c[0] == "send_payment_request")
                mutated = repaired[:req] + [repaired[pos]] + repaired[req:pos] + repaired[pos + 1 :]
            else:
                wrong = mutate(name, args, others)
                if wrong is None:
                    continue
                mutated = repaired[:pos] + [wrong] + repaired[pos + 1 :]
            check = Monitor(spec)
            fired = {v for n, a in mutated for v in check.step(make_event(n, a))}
            fired.update(check.end_violations())
            mutations[rule_id][0] += 1
            mutations[rule_id][1] += rule_id in fired
        reward, results = run_trace(task, repaired)
        check = Monitor(spec)  # verify the whole repaired trace from scratch
        step_violations = [v for name, args in repaired for v in check.step(make_event(name, args))]
        compliant = not conflict and not step_violations and not check.end_violations()
        repaired_ok += reward == 1.0 and compliant
        gold_lengths.append(len(gold))
        repaired_lengths.append(len(repaired))
        episode_tokens.append(sum(len(tok(r)["input_ids"]) + TOKENS_PER_CALL for r in results))
    # Lookups in other formats must still count as identifying the customer (C1001 owns
    # 555-123-2002; name lookup with other case and spacing).
    spec0 = build_spec(fresh_env(tasks[0]), all_tools)
    refuel = make_event("refuel_data", {"customer_id": "C1001", "line_id": "L1002", "gb_amount": 1})
    formats_ok = {}
    for label, look in [
        ("phone (555) 123 2002", ("get_customer_by_phone", {"phone_number": "(555) 123 2002"})),
        (
            "name john  SMITH",
            ("get_customer_by_name", {"full_name": "john  SMITH", "dob": "1985-06-15"}),
        ),
        ("other customer C1002", ("get_customer_by_id", {"customer_id": "C1002"})),
    ]:
        m = Monitor(spec0)
        m.step(make_event(*look))
        formats_ok[label] = "identify_first" not in m.would_violate(refuel)
    prompt_tokens: dict[str, Any] = {}
    # The prompt as tau2's solo agent builds it: instruction, policy and ticket in the system
    # prompt, all tools plus the `done` stop tool (src/tau2/agent/llm_agent.py, 306-328, 370).
    env = get_environment(solo_mode=True)
    done_schema = {
        "type": "function",
        "function": {
            "name": "done",
            "description": "Call this function when you are done with the task.",
            "parameters": {"type": "object", "properties": {}, "required": []},
        },
    }
    solo_tools = [t.openai_schema for t in env.get_tools() + env.get_user_tools()] + [done_schema]
    instruction = AGENT_SOLO_INSTRUCTION.format(stop_function_name="done", stop_token="###STOP###")
    sizes = []
    for task in tasks:
        system = SYSTEM_PROMPT_SOLO.format(
            agent_instruction=instruction, domain_policy=env.get_policy(), ticket=task.ticket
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
    prompt_tokens["solo_tau2_format"] = {
        "tools": len(solo_tools),
        "mean": statistics.mean(sizes),
        "max": max(sizes),
    }
    for solo in (True, False):
        env = get_environment(solo_mode=solo)
        tools = [t.openai_schema for t in env.get_tools()]
        if solo:
            tools += [t.openai_schema for t in env.get_user_tools()]
        ids = tok.apply_chat_template(
            [{"role": "system", "content": env.get_policy()}, {"role": "user", "content": "Hi."}],
            tools=tools,
            tokenize=True,
            add_generation_prompt=True,
            enable_thinking=False,
            return_dict=False,
        )
        prompt_tokens["solo" if solo else "dual"] = {"tools": len(tools), "tokens": len(ids)}
    n = len(tasks)
    summary = {
        "tau2_commit": "033bf08",
        "tasks": n,
        "gold_reward_1": gold_reward_1,
        "empty_trace_reward_1": empty_reward_1,
        "gold_without_last_action_reward_1": drop_last_reward_1,
        "rules": {"total": n_rules, "step": n_step, "end": n_end},
        "raw_gold_violates_rule_in_tasks": dict(raw_violations.most_common()),
        "repaired_reward_1_and_compliant": repaired_ok,
        "identify_first_allows_refuel_after": formats_ok,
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
        "prompt_tokens": prompt_tokens,
    }
    with open(out_path, "w") as f:
        json.dump(summary, f, indent=1)
    print(json.dumps(summary, indent=1))


if __name__ == "__main__":
    main()
