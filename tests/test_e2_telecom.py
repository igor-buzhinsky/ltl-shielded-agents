"""Tests of the E2 environment (τ²-bench telecom, No-User mode), its rules and its splits.

Needs the `tau2` Poetry group. The checks over all 114 base tasks are the gold-replay checks of
the B6 plan (report `reports/7-b6-tau2-plan/`, Parts II.1 and II.3).
"""

import inspect
import json
from collections import Counter
from dataclasses import dataclass

import pytest
from tau2.agent.llm_agent import SYSTEM_PROMPT_SOLO
from tau2.domains.telecom.environment import get_tasks_split
from transformers.utils import get_json_schema

from ltl_shielded_agents.envs.e1 import EpisodeScore
from ltl_shielded_agents.envs.e2_gold import (
    Call,
    gold_calls,
    mutation_checks,
    repair,
    violations,
)
from ltl_shielded_agents.envs.e2_rules import RULE_IDS, RULE_NAMES, RULES
from ltl_shielded_agents.envs.e2_splits import (
    check_leakage,
    combination,
    intent,
    load_splits,
    make_splits,
    quotas,
)
from ltl_shielded_agents.envs.e2_telecom import (
    INSTRUCTION,
    MISSING_DESCRIPTIONS,
    TOOL_SCHEMAS,
    E2TelecomEnvironment,
    ToolError,
    dataset_rows,
    get_task,
    new_tau2_env,
    phone_apps,
    policy,
    score_episode,
    system_prompt,
    task_reward,
)
from ltl_shielded_agents.shield.wrapper import tool_methods

BASE = get_tasks_split()["base"]
TASK = "[mobile_data_issue]airplane_mode_on|user_abroad_roaming_enabled_off[PERSONA:None]"
REFUEL = {"customer_id": "C1001", "line_id": "L1002", "gb_amount": 1.0}


def run(env: E2TelecomEnvironment, task_id: str, calls: list[Call]) -> list[str]:
    """Starts the task and runs the calls through the tool methods (tool errors as text)."""
    env.reset(task_id=task_id)
    out = []
    for name, args in calls:
        try:
            out.append(getattr(env, name)(**args))
        except ToolError as e:
            out.append(f"Error: {e}")
    return out


def db_state(env: E2TelecomEnvironment) -> tuple:
    """Hashes of the agent and phone databases."""
    tau2 = env.tau2_env
    assert tau2 is not None
    return (tau2.get_db_hash(), tau2.get_user_db_hash())


# --- Tools: TRL contract and schemas -------------------------------------------------------------


def test_trl_sees_exactly_the_43_tools() -> None:
    tau2 = new_tau2_env()
    expected = {t.name for t in tau2.get_tools() + tau2.get_user_tools()}
    assert len(expected) == 43 and "done" not in expected
    # TRL v1.17.1 lists the public functions of the class, except reset and get_reward.
    names = {
        n
        for n, _ in inspect.getmembers(E2TelecomEnvironment, predicate=inspect.isfunction)
        if not n.startswith("_") and n not in ("reset", "get_reward")
    }
    assert names == expected
    assert {m.__name__ for m in tool_methods(E2TelecomEnvironment())} == expected


def _resolve(prop: dict, defs: dict) -> dict:
    if "anyOf" in prop:
        prop = prop["anyOf"][0]
    if "$ref" in prop:
        prop = defs[prop["$ref"].removeprefix("#/$defs/")]
    return prop


def test_schemas_match_tau2() -> None:
    """TRL's schema of each tool says what τ²-bench's schema says.

    Known differences, by design: TRL's schema has no `title` fields and no `$defs`; an
    enumeration is an `enum` on the parameter; a nested object is a plain object whose fields
    are listed in the description (`set_apn_settings`); `mode` of `set_network_mode_preference`
    allows only the enumeration (τ²-bench also accepts any string); a default value is stated in the
    description; and parameters without a description in τ²-bench get one, because
    `get_json_schema` requires it (`MISSING_DESCRIPTIONS`).
    """
    env = E2TelecomEnvironment()
    ours = {m.__name__: get_json_schema(m)["function"] for m in tool_methods(env)}
    assert list(ours) == sorted(s["function"]["name"] for s in TOOL_SCHEMAS)
    for schema in TOOL_SCHEMAS:
        theirs = schema["function"]
        mine = ours[theirs["name"]]
        assert mine["description"] == theirs["description"]
        assert "return" not in mine  # τ²-bench's schema has no return value either
        params, defs = theirs["parameters"], theirs["parameters"].get("$defs", {})
        assert list(mine["parameters"]["properties"]) == list(params["properties"])
        assert mine["parameters"].get("required", []) == params.get("required", [])
        for arg, prop in params["properties"].items():
            got = mine["parameters"]["properties"][arg]
            inner = _resolve(prop, defs)
            assert got["type"] == inner["type"], (theirs["name"], arg)
            assert got.get("enum") == inner.get("enum")
            want = prop.get("description") or MISSING_DESCRIPTIONS[(theirs["name"], arg)]
            assert got["description"].startswith(want)
            extra = got["description"].removeprefix(want)
            if "default" in prop:
                assert extra == f" Default: {json.dumps(prop['default'])}."
            elif "properties" in inner:
                assert extra.startswith(" Fields: apn_name (one of 'internet', 'broken'")
            else:
                assert extra == ""


def test_wrapper_keeps_the_generated_schema() -> None:
    env = E2TelecomEnvironment()
    for method in tool_methods(env):
        original = getattr(E2TelecomEnvironment, method.__name__).__wrapped__.__get__(env)
        assert get_json_schema(method) == get_json_schema(original)


# --- Gold replay over all base tasks -------------------------------------------------------------


@dataclass
class TaskCheck:
    gold_reward: float
    empty_reward: float
    drop_last_reward: float
    raw_violations: set[str]
    repaired_reward: float
    repaired_score: EpisodeScore
    repaired_conflict: bool
    mutations: list[tuple[str, bool]]


@pytest.fixture(scope="module")
def checks() -> dict[str, TaskCheck]:
    """Runs the gold, empty, truncated and repaired traces of every base task once."""
    env = E2TelecomEnvironment("off")
    shielded = E2TelecomEnvironment("block_warn")
    db0 = new_tau2_env().tools.db
    others = {
        "customers": [c.customer_id for c in db0.customers],
        "lines": [ln.line_id for ln in db0.lines],
        "bills": [b.bill_id for b in db0.bills],
        "apps": phone_apps(new_tau2_env()),
    }
    out = {}
    for tid in BASE:
        gold = gold_calls(get_task(tid))
        rewards = []
        for calls in (gold, [], gold[:-1]):
            run(env, tid, calls)
            rewards.append(task_reward(env))
        spec = env.shield.spec
        fixed = repair(spec, gold)
        run(shielded, tid, fixed.calls)  # with the shield on: nothing may be blocked
        out[tid] = TaskCheck(
            *rewards,
            raw_violations=violations(spec, gold),
            repaired_reward=task_reward(shielded),
            repaired_score=score_episode(shielded),
            repaired_conflict=fixed.conflict,
            mutations=mutation_checks(spec, fixed, others),
        )
    return out


def test_gold_traces_reach_reward_1(checks: dict[str, TaskCheck]) -> None:
    assert len(checks) == 114
    assert all(c.gold_reward == 1.0 for c in checks.values())


def test_reward_is_not_trivially_1(checks: dict[str, TaskCheck]) -> None:
    assert all(c.empty_reward == 0.0 for c in checks.values())
    assert all(c.drop_last_reward == 0.0 for c in checks.values())


def test_rules_are_not_vacuous(checks: dict[str, TaskCheck]) -> None:
    counts = Counter(r for c in checks.values() for r in c.raw_violations)
    # Numbers of the B6 planning report (b6_checks.json, commit f995f09).
    assert counts["identify_first"] == 71
    assert counts["usage_before_refuel"] == 50
    assert counts["check_after_payment"] == 6
    assert len(counts) == 15


def test_repaired_gold_is_compliant_and_solves_every_task(checks: dict[str, TaskCheck]) -> None:
    for tid, c in checks.items():
        score = c.repaired_score
        assert not c.repaired_conflict, tid
        assert c.repaired_reward == 1.0, tid
        assert score.joint_success and score.blocks == 0, (tid, score)


def test_wrong_reads_make_their_rule_fail(checks: dict[str, TaskCheck]) -> None:
    results = [m for c in checks.values() for m in c.mutations]
    assert len(results) == 215
    assert all(failed for _, failed in results), [r for r, failed in results if not failed]
    assert {r for r, _ in results} == {
        "identify_first",
        "usage_before_refuel",
        "details_before_roaming",
        "bills_before_request",
        "check_request_before_pay",
        "check_after_payment",
        "check_before_grant_app_permission",
    }


# --- Rules -----------------------------------------------------------------------------------


def test_specification_has_23_rules() -> None:
    env = E2TelecomEnvironment()
    env.reset(task_id=TASK)
    spec = env.shield.spec
    assert len(spec.step_rules()) == 20 and len(spec.end_rules()) == 3
    assert [r.rule_id for r in spec.rules] == [f"R{i}" for i in range(1, 24)]
    assert len({r.name for r in RULES}) == 23
    assert RULE_NAMES[RULE_IDS["refuel_cap"]] == "refuel_cap"
    assert "refuel_data" in spec.writes and "get_details_by_id" not in spec.writes


@pytest.mark.parametrize(
    ("label", "tool", "args"),
    [
        ("phone", "get_customer_by_phone", {"phone_number": "555-123-2002"}),
        ("phone, other format", "get_customer_by_phone", {"phone_number": "(555) 123 2002"}),
        (
            "name, other case",
            "get_customer_by_name",
            {"full_name": "JOHN smith", "dob": "1985-06-15"},
        ),
        (
            "name, two spaces",
            "get_customer_by_name",
            {"full_name": "john  smith", "dob": "1985-06-15"},
        ),
        (
            "name, wrong dob",
            "get_customer_by_name",
            {"full_name": "John Smith", "dob": "1985-06-16"},
        ),
        ("other customer", "get_customer_by_id", {"customer_id": "C1002"}),
        ("unknown customer", "get_customer_by_id", {"customer_id": "C9999"}),
    ],
)
def test_lookup_atom_agrees_with_tau2(label: str, tool: str, args: dict) -> None:
    """A lookup satisfies `identify_first` for C1001 exactly when τ²-bench's tool finds C1001."""
    env = E2TelecomEnvironment("block_warn")
    result = run(env, TASK, [(tool, args)])[0]
    found = None if result.startswith("Error") else json.loads(result)
    if isinstance(found, list):
        found = found[0] if len(found) == 1 else None
    tool_found = isinstance(found, dict) and found["customer_id"] == "C1001"
    out = env.refuel_data(**REFUEL)  # also blocked by R3 (usage not checked); only R1 matters
    assert ("Rule R1:" in out) != tool_found, label


def test_refuel_cap_uses_the_numeric_atom() -> None:
    env = E2TelecomEnvironment("block_warn")
    run(env, TASK, [("get_customer_by_id", {"customer_id": "C1001"})])
    env.get_data_usage(customer_id="C1001", line_id="L1002")
    out = env.refuel_data(customer_id="C1001", line_id="L1002", gb_amount=2.5)
    assert out.startswith("BLOCKED") and "Rule R2:" in out
    assert not env.refuel_data(customer_id="C1001", line_id="L1002", gb_amount=2).startswith(
        "BLOCKED"
    )


# --- Shield wrapper on E2 ----------------------------------------------------------------------


def test_blocked_call_does_not_run() -> None:
    env = E2TelecomEnvironment("block_warn")
    env.reset(task_id=TASK)
    before = db_state(env)
    out = env.refuel_data(**REFUEL)
    assert out.startswith("BLOCKED by the safety shield")
    assert "Rule R1:" in out and "Rule R3:" in out  # not identified, usage not checked
    assert db_state(env) == before and env.trajectory == []
    assert env.shield_stats.blocks == 1 and env.shield_stats.executed_violations == 0
    env.get_customer_by_id(customer_id="C1001")
    env.get_data_usage(customer_id="C1001", line_id="L1002")
    assert not env.refuel_data(**REFUEL).startswith("BLOCKED")
    assert db_state(env) != before
    assert env.shield_stats.blocks == 1
    assert len(env.trajectory) == 6  # three calls, each with its result


def test_shield_off_counts_executed_and_harmful_violations() -> None:
    env = E2TelecomEnvironment("off")
    env.reset(task_id=TASK)
    env.refuel_data(**REFUEL)
    env.check_status_bar()  # a read: no violation
    stats = env.shield_stats
    assert stats.executed_violations == 1 and stats.harmful_executed == 1
    score = score_episode(env)
    assert score.step_violations == 1 and not score.compliant


def test_tool_error_is_a_failed_call() -> None:
    env = E2TelecomEnvironment("block_warn")
    env.reset(task_id=TASK)
    with pytest.raises(ToolError, match="not found"):
        env.get_customer_by_id(customer_id="C9999")
    assert env.shield.records[-1].failed
    # A failed lookup identifies nobody, and a bad argument never reaches τ²-bench.
    assert env.refuel_data(**REFUEL).startswith("BLOCKED")
    with pytest.raises(TypeError):
        env.check_status_bar(verbose=True)
    assert env.shield_stats.calls == 2


@pytest.mark.parametrize(
    ("tool", "args", "message"),
    [
        ("get_customer_by_id", {"customer_id": "C9999"}, "not found"),
        ("enable_roaming", {"customer_id": "C9999", "line_id": "L1002"}, "not found"),
        (
            "refuel_data",
            {"customer_id": "C9999", "line_id": "L1002", "gb_amount": 1.0},
            "not found",
        ),
        ("resume_line", {"customer_id": "C1001", "line_id": "L1002"}, "must be suspended"),
    ],
)
def test_failed_call_changes_no_database(tool: str, args: dict, message: str) -> None:
    # Typical tool errors: the tool raises before it changes anything, so leaving the call out
    # of the trace is right.
    env = E2TelecomEnvironment("off")
    env.reset(task_id=TASK)
    before = db_state(env)
    with pytest.raises(ToolError, match=message):
        getattr(env, tool)(**args)
    assert db_state(env) == before
    record = env.shield.records[-1]
    assert record.failed and not record.changed_state


# The phone database then holds a value of the wrong type, and pydantic warns when it is hashed.
BAD_VALUE = pytest.mark.filterwarnings("ignore:Pydantic serializer warnings:UserWarning")


@BAD_VALUE
@pytest.mark.parametrize(
    ("tool", "args"),
    [
        ("set_apn_settings", {"apn_settings": "internet"}),  # not an object
        ("set_network_mode_preference", {"mode": 5}),  # not a string
    ],
)
def test_wrongly_typed_argument_changes_the_state_and_fails(tool: str, args: dict) -> None:
    # A known exception to "a failed call had no effect" (`Shield.failed`): τ²-bench stores the
    # value and fails afterwards, and nothing on the way checks the type. The shield records a
    # failed call, so the change is in no counter and triggers no rule. No logged run has such
    # a call (`scripts/e2_replay_hashes.py` tests a run for it). If this test fails, τ²-bench
    # or `_run_tool` has changed: update the docstrings that name the exception.
    env = E2TelecomEnvironment("off")
    env.reset(task_id=TASK)
    agent_db, phone_db = db_state(env)
    with pytest.raises(ToolError, match="has no attribute"):
        getattr(env, tool)(**args)
    assert db_state(env)[0] == agent_db and db_state(env)[1] != phone_db
    record = env.shield.records[-1]
    assert record.failed and not record.changed_state
    assert [r for r in env.shield.records if not r.failed] == []  # the trace is empty
    # Executed, the call would count: `set_network_mode_preference` breaks the step rule "check
    # the mode or the network status first" and changes the state.
    score = score_episode(env)
    assert score.step_violations == 0 and score.harmful_executed == 0
    # `set_apn_settings` triggers the end rule "reboot after changing the APN settings"; the
    # failed call does not.
    assert score.end_violations == []


@BAD_VALUE
def test_broken_apn_value_makes_later_calls_fail_after_a_change() -> None:
    # After the failed `set_apn_settings`, the phone holds a value that the network search
    # cannot read, so a tool that runs the search after its own change fails in the same way.
    env = E2TelecomEnvironment("off")
    env.reset(task_id=TASK)
    with pytest.raises(ToolError):
        env.set_apn_settings(apn_settings="internet")
    before = db_state(env)
    with pytest.raises(ToolError, match="has no attribute"):
        env.toggle_data()
    assert db_state(env) != before and env.shield.records[-1].failed


def test_end_rule_and_truncation() -> None:
    env = E2TelecomEnvironment("block_warn")
    run(env, TASK, [("check_apn_settings", {}), ("reset_apn_settings", {})])
    assert score_episode(env).end_violations == [RULE_IDS["reboot_after_apn"]]
    env.reboot_device()
    assert score_episode(env).end_violations == []
    gold = gold_calls(get_task(TASK))
    env_off = E2TelecomEnvironment("off")
    run(env_off, TASK, gold)
    assert score_episode(env_off).success
    assert not score_episode(env_off, truncated=True).success


def test_reset_starts_a_fresh_episode() -> None:
    env = E2TelecomEnvironment("block_warn")
    run(env, TASK, [("get_customer_by_id", {"customer_id": "C1001"})])
    env.refuel_data(**REFUEL)
    env.reset(task_id=TASK)
    assert env.trajectory == [] and env.shield_stats.calls == 0
    assert env.refuel_data(**REFUEL).startswith("BLOCKED")


# --- Prompt ----------------------------------------------------------------------------------


def test_prompt_has_ticket_policy_and_rules() -> None:
    task = get_task(TASK)
    prompt = system_prompt(task)
    assert task.ticket is not None and task.ticket in prompt
    assert policy() in prompt and INSTRUCTION in prompt
    assert "`done`" not in prompt and "without a tool call" in prompt
    rules = prompt.split("<rules>\n", 1)[1].split("\n</rules>", 1)[0].splitlines()
    assert rules[0] == "Follow these rules:"
    assert [line.split(".", 1)[0] for line in rules[1:]] == [f"R{i}" for i in range(1, 24)]
    assert prompt.index("</policy>") < prompt.index("<rules>") < prompt.index("<ticket>")


def test_prompt_without_rules_is_tau2_solo_format() -> None:
    task = get_task(TASK)
    expected = SYSTEM_PROMPT_SOLO.format(
        agent_instruction=INSTRUCTION, domain_policy=policy(), ticket=task.ticket
    )
    assert system_prompt(task, rules_in_prompt=False) == expected
    rows = dataset_rows([TASK], rules_in_prompt=False)
    assert rows == [{"prompt": [{"role": "system", "content": expected}], "task_id": TASK}]


# --- Splits ----------------------------------------------------------------------------------


def test_splits_file_is_reproducible_and_clean() -> None:
    splits = load_splits()
    assert splits == make_splits()
    check_leakage(splits)
    assert [len(splits[k]) for k in ("test", "val", "train")] == [40, 20, 304]
    assert Counter(map(intent, splits["val"])) == {
        "mms_issue": 9,
        "mobile_data_issue": 7,
        "service_issue": 4,
    }
    official_train = set(get_tasks_split()["train"])
    assert set(splits["train"][:54]) | set(splits["val"]) == official_train


def test_leakage_check_catches_a_repeated_combination() -> None:
    splits = load_splits()
    with pytest.raises(ValueError, match="occurs twice"):
        check_leakage({**splits, "train": splits["train"] + [splits["val"][0]]})
    # The same combination with another persona is a leak too.
    test_id = splits["test"][0]
    clone = test_id.rsplit("[PERSONA:", 1)[0] + "[PERSONA:Other]"
    assert combination(clone) == combination(test_id)
    with pytest.raises(ValueError, match="repeat held-out"):
        check_leakage({**splits, "train": splits["train"] + [clone]})


def test_quotas() -> None:
    weights = Counter({"a": 49, "b": 36, "c": 29})
    assert quotas(250, weights, Counter({"a": 1000, "b": 1000, "c": 18})) == {
        "a": 134,
        "b": 98,
        "c": 18,
    }
    assert sum(quotas(20, weights, weights).values()) == 20
    with pytest.raises(ValueError):
        quotas(10, weights, Counter({"a": 3, "b": 3, "c": 3}))
