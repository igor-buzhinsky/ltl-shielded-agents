"""Follow-up 2b: the methods of the shield one by one, in any order, against the model.

`test_shield.py` drives the shield as `wrapper` does: `propose`, then `executed` or `failed`.
Here `propose`, `executed`, `failed` and `reset` of the Python class `Shield` are called
directly, in a generated order. So the sequences that `wrapper` never produces are compared
too: `executed` or `failed` without a pending call (Python raises `AttributeError`, the model
returns `none`), a second accepted `propose` (it overwrites the pending call), and `reset`
while a call is pending (the pending call stays).

After every call the whole state is compared: the four counters, the records, the pending
call, `step_violations`, `end_violations`, and the value of every subformula in the monitor.
"""

from __future__ import annotations

from harness import (
    STATS,
    TOOL_NAMES,
    Tables,
    configured,
    free_events,
    lean,
    lists_of,
    pools,
    rule_lists,
)
from hypothesis import given
from hypothesis import strategies as st

from ltl_shielded_agents.shield.formulas import Rule, Spec
from ltl_shielded_agents.shield.shield import SHIELD_MODES, Shield

MAX_CALLS = 14


@st.composite
def method_cases(draw):
    pool = draw(pools())
    rules = draw(rule_lists(pool, min_size=0))
    spec = Spec(
        rules=tuple(Rule(rid, text, f, kind) for rid, text, f, kind in rules),
        writes=frozenset(draw(st.lists(st.sampled_from(TOOL_NAMES), max_size=3))),
    )
    mode = draw(st.sampled_from(SHIELD_MODES))
    # A few events, so that the same call is often proposed again.
    events = draw(st.lists(free_events(), min_size=1, max_size=4))
    call = st.one_of(
        st.tuples(st.just("propose"), st.sampled_from(events)),
        st.tuples(st.just("propose"), st.sampled_from(events)),
        st.tuples(st.just("propose"), st.sampled_from(events)),
        st.tuples(st.just("executed"), st.booleans()),
        st.tuples(st.just("executed"), st.booleans()),
        st.tuples(st.just("failed")),
        st.tuples(st.just("reset")),
    )
    return spec, mode, draw(lists_of(call, MAX_CALLS))


def snapshot(shield: Shield, tables: Tables, probes: list) -> dict:
    """The state of the Python shield, in the form in which Lean prints the model's state."""
    pending = getattr(shield, "_pending", None)
    stats = shield.stats
    return {
        "stats": [stats.calls, stats.blocks, stats.executed_violations, stats.harmful_executed],
        "records": [
            {"event": tables.event(r.event), "violated": r.violated, "blocked": r.blocked,
             "changed_state": r.changed_state, "failed": r.failed}
            for r in shield.records
        ],  # fmt: skip
        "pending": (
            None
            if pending is None
            else {"event": tables.event(pending[0]), "violated": pending[1].violated}
        ),
        "step_violations": shield.step_violations(),
        "end_violations": shield.end_violations(),
        "probe_values": [shield.monitor._final_value(g) for g in probes],
    }


@configured
@given(method_cases())
def test_methods(case) -> None:
    spec, mode, calls = case
    shield = Shield(spec, mode)
    probes = list(shield.monitor._order)
    tables = Tables()
    rules = [{"id": r.rule_id, "f": tables.encode(r.formula), "kind": r.kind} for r in spec.rules]
    lean_calls = [[c[0], tables.event(c[1])] if c[0] == "propose" else list(c) for c in calls]
    answer = lean.ask(
        "methods",
        {
            "op": "methods",
            "rules": rules,
            "mode": mode,
            "calls": lean_calls,
            "probes": [tables.encode(g) for g in probes],
            "v": tables.valuation(),
            "writes": [e.tool in spec.writes for e in tables.events],
        },
    )
    assert len(answer["steps"]) == len(calls)
    assert snapshot(shield, tables, probes) == answer["start"]

    survived_reset = False  # the pending call was accepted before the last `reset`
    for i, (call, step) in enumerate(zip(calls, answer["steps"], strict=True)):
        had_pending = hasattr(shield, "_pending")
        name = call[0]
        if name == "propose":
            allowed, message = shield.propose(call[1])
            assert (message is None) == allowed
            result: object = allowed
            STATS["methods: accepted propose while a call is pending"] += allowed and had_pending
            survived_reset = survived_reset and not allowed
        elif name == "reset":
            shield.reset()
            result = "ok"
            STATS["methods: reset while a call is pending"] += had_pending
            survived_reset = had_pending
        else:
            try:
                shield.executed(call[1]) if name == "executed" else shield.failed()
                result = "ok"
            except AttributeError:
                result = "none"
            assert (result == "none") == (not had_pending)
            STATS[f"methods: {name} without a pending call"] += not had_pending
            STATS[f"methods: {name} of a call accepted before the last reset"] += survived_reset
            survived_reset = False
        assert result == step.pop("result"), (i, call)
        assert snapshot(shield, tables, probes) == step, (i, call)
        STATS[f"methods: calls of {name}"] += 1
    STATS[f"methods: cases in mode {mode}"] += 1
    STATS["methods: states compared"] += len(calls) + 1
