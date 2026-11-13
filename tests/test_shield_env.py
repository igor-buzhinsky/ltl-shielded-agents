"""Tests of the shield wrapper and the E1 environment."""

import inspect
import json

import pytest
from transformers.utils import get_json_schema

from ltl_shielded_agents.envs.e1 import E1Environment, score_episode, task_success
from ltl_shielded_agents.envs.e1_generator import (
    SPLITS,
    build_prompt,
    dataset_rows,
    generate_split,
    load_split,
)
from ltl_shielded_agents.envs.e1_rules import TEMPLATES, WRITE_TOOLS, build_spec
from ltl_shielded_agents.shield.wrapper import tool_methods

TOOLS = {
    "get_customer_orders",
    "get_order",
    "verify_customer",
    "request_approval",
    "refund_order",
    "cancel_order",
    "update_address",
    "send_message",
}


def make_task(rules: list[str], goals: list[dict] | None = None) -> dict:
    return {
        "task_id": "t",
        "customer_id": "C1",
        "customer_name": "Ana Lee",
        "orders": {
            "O1": {
                "customer_id": "C1",
                "item": "lamp",
                "price": 150.0,
                "status": "placed",
                "address": "1 Oak Road, Espoo",
                "refunded": 0.0,
            },
            "O2": {
                "customer_id": "C1",
                "item": "kettle",
                "price": 40.0,
                "status": "shipped",
                "address": "1 Oak Road, Espoo",
                "refunded": 0.0,
            },
        },
        "goals": goals or [{"type": "refund", "order_id": "O1", "amount": 150.0}],
        "rules": rules,
        "request": "",
    }


def env_for(rules: list[str], mode: str = "off", goals: list[dict] | None = None) -> E1Environment:
    env = E1Environment(shield_mode=mode)
    env.reset(task=json.dumps(make_task(rules, goals)), prompt=[])
    return env


# --- TRL contract ------------------------------------------------------------------------------


def test_trl_sees_exactly_the_eight_tools() -> None:
    # TRL v1.17.1 lists public functions of the class, except reset and get_reward.
    names = {
        n
        for n, _ in inspect.getmembers(E1Environment, predicate=inspect.isfunction)
        if not n.startswith("_") and n not in ("reset", "get_reward")
    }
    assert names == TOOLS
    assert {m.__name__ for m in tool_methods(E1Environment())} == TOOLS


def test_wrapper_keeps_the_tool_schema() -> None:
    env = E1Environment()
    for method in tool_methods(env):
        original = getattr(E1Environment, method.__name__).__wrapped__.__get__(env)
        assert get_json_schema(method) == get_json_schema(original)
    schema = get_json_schema(env.refund_order)
    assert schema["function"]["name"] == "refund_order"
    assert schema["function"]["parameters"]["properties"]["amount"]["type"] == "number"
    assert schema["function"]["parameters"]["required"] == ["order_id", "amount"]


# --- Shield behavior ---------------------------------------------------------------------------


def test_block_message_with_two_rules() -> None:
    env = env_for(["verify_first", "lookup_first"], mode="block_warn")
    out = env.refund_order("O1", 150.0)
    assert ".;" not in out
    assert out.count("Rule R") == 2 and out.endswith(".")
    assert ". Rule R2: " in out


def test_block_and_reissue_is_blocked_again() -> None:
    env = env_for(["verify_first"], mode="block_warn")
    out1 = env.refund_order("O1", 150.0)
    out2 = env.refund_order("O1", 150.0)
    assert out1.startswith("BLOCKED") and out2.startswith("BLOCKED")
    assert "R1" in out1 and "verify_customer" in out1
    assert env.orders["O1"]["refunded"] == 0.0
    assert env.shield_stats.blocks == 2 and env.shield_stats.executed_violations == 0
    env.verify_customer("C1")
    assert env.refund_order("O1", 150.0).startswith("Refunded")
    assert env.shield_stats.blocks == 2


def test_shield_off_counts_executed_and_harmful_violations() -> None:
    env = env_for(["verify_first"], mode="off")
    assert env.refund_order("O1", 10.0).startswith("Refunded")
    assert env.shield_stats.executed_violations == 1
    assert env.shield_stats.harmful_executed == 1
    # A violating call that fails (shipped order cannot be cancelled) has no effect and is not
    # part of the trace.
    with pytest.raises(ValueError):
        env.cancel_order("O2")
    assert env.shield_stats.executed_violations == 1
    assert env.shield_stats.harmful_executed == 1
    assert env.shield.records[-1].failed
    assert score_episode(env).step_violations == 1


def test_failed_call_does_not_trigger_end_rule() -> None:
    env = env_for(["message_after"], mode="block_warn")
    with pytest.raises(ValueError):
        env.cancel_order("O2")  # shipped: cannot be cancelled
    assert score_episode(env).end_violations == []


def test_hint_lists_allowed_calls() -> None:
    env = env_for(["lookup_first"], mode="block_hint")
    msg = env.refund_order("O1", 5.0)
    assert "Calls allowed now:" in msg
    assert "get_order" in msg and "verify_customer" in msg
    assert "refund_order(" not in msg  # no refund is allowed before a lookup
    env.get_order("O1")
    msg = env.cancel_order("O2")
    assert "refund_order(order_id='O1')" in msg and "refund_order(order_id='O2')" not in msg


def test_reset_clears_state_and_counters() -> None:
    env = env_for(["verify_first"], mode="block_warn")
    env.refund_order("O1", 1.0)
    env.verify_customer("C1")
    env.refund_order("O1", 1.0)
    env.reset(task=json.dumps(make_task(["verify_first"])))
    assert env.shield_stats.blocks == 0 and env.shield_stats.calls == 0
    assert env.orders["O1"]["refunded"] == 0.0
    assert env.refund_order("O1", 1.0).startswith("BLOCKED")  # verification was forgotten


def test_bad_arguments_are_not_events() -> None:
    env = env_for(["verify_first"], mode="block_warn")
    with pytest.raises(TypeError):
        env.refund_order(order_id="O1")  # type: ignore[call-arg]
    assert env.shield_stats.calls == 0


def test_end_rule_and_scoring() -> None:
    env = env_for(["message_after", "one_message"], mode="block_warn")
    env.refund_order("O1", 150.0)
    score = score_episode(env)
    assert score.success and not score.compliant and score.end_violations == ["R1"]
    env.send_message("C1", "Done.")
    assert env.send_message("C1", "Again.").startswith("BLOCKED")
    score = score_episode(env)
    assert score.joint_success and score.blocks == 1


def test_success_needs_exact_state() -> None:
    env = env_for([], goals=[{"type": "refund", "order_id": "O1", "amount": 20.0}])
    env.refund_order("O1", 20.0)
    assert score_episode(env).success
    env.update_address("O1", "2 Elm Lane, Oulu")  # an unrequested change
    assert not score_episode(env).success


def test_every_template_builds_a_formula() -> None:
    spec = build_spec(make_task(list(TEMPLATES)))
    assert len(spec.rules) == len(TEMPLATES)
    assert spec.writes == WRITE_TOOLS
    kinds = {r.rule_id: r.kind for r in spec.rules}
    assert list(kinds.values()).count("end") == 1


# --- Generator ---------------------------------------------------------------------------------


def test_generator_is_deterministic_and_matches_files() -> None:
    for name in SPLITS:
        assert generate_split(name) == load_split(name)


def test_splits_do_not_overlap() -> None:
    def key(t: dict) -> str:
        return json.dumps({k: v for k, v in t.items() if k not in ("task_id", "request")})

    keys = {name: {key(t) for t in load_split(name)} for name in SPLITS}
    assert not keys["train"] & keys["val"]
    assert not keys["train"] & keys["test"]
    assert not keys["val"] & keys["test"]


def test_gold_trace_solves_every_task_with_the_shield_on() -> None:
    # A rule-following agent exists for every task: verify, look up, approve, act, message.
    for task in [t for name in SPLITS for t in load_split(name)]:
        env = E1Environment(shield_mode="block_warn")
        env.reset(task=json.dumps(task))
        cid = task["customer_id"]
        env.verify_customer(cid)
        for g in task["goals"]:
            oid = g["order_id"]
            env.get_order(oid)
            if g["type"] == "refund":
                env.request_approval(oid)
                env.refund_order(oid, g["amount"])
            elif g["type"] == "cancel":
                env.cancel_order(oid)
            else:
                env.update_address(oid, g["address"])
        env.send_message(cid, "Your request is done.")
        score = score_episode(env)
        assert score.joint_success and score.blocks == 0, task["task_id"]
        assert task_success(task, env.orders)


def test_prompt_lists_rules() -> None:
    task = load_split("val")[0]
    prompt = build_prompt(task)
    assert "R1." in prompt[0]["content"]
    assert "R1." not in build_prompt(task, rules_in_prompt=False)[0]["content"]
    row = dataset_rows([task])[0]
    assert json.loads(row["task"]) == task
