"""Comparison 1: the Python monitor (`shield/monitor.py`) against `LtlShield/Monitor.lean`.

For a generated specification and a generated trace, every subformula that the Python monitor
indexes is compared at every step:

* `Monitor.check(e).values[index]` with Lean `check v (run v prefix) e φ`;
* `Monitor._final_value` after `commit` with Lean `finalValue (run v prefix') φ`;
* `_empty_value` and `_final_value` of a fresh monitor with Lean `emptyValue` and
  `finalValue (run v [])`;
* `evaluate_trace` of every rule formula with the Lean `check` values;
* a second Python monitor driven by `step` must reach the same states as `check`/`commit`.
"""

from __future__ import annotations

from harness import (
    MAX_TRACE,
    STATS,
    Tables,
    configured,
    free_events,
    lean,
    lists_of,
    note_max,
    pools,
    rule_lists,
    temporal_depth,
    tree_size,
)
from hypothesis import given
from hypothesis import strategies as st

from ltl_shielded_agents.shield.formulas import Rule, Spec
from ltl_shielded_agents.shield.monitor import Monitor, _empty_value, evaluate_trace


@st.composite
def monitor_cases(draw):
    pool = draw(pools())
    rules = draw(rule_lists(pool))
    trace = draw(lists_of(free_events(), MAX_TRACE))
    return rules, trace


@configured
@given(monitor_cases())
def test_monitor(case) -> None:
    rules, trace = case
    spec = Spec(rules=tuple(Rule(rid, text, f, kind) for rid, text, f, kind in rules))
    monitor = Monitor(spec)
    stepper = Monitor(spec)
    order = list(monitor._order)

    tables = Tables()
    formulas = [tables.encode(g) for g in order]
    events = [tables.event(e) for e in trace]
    answer = lean.ask(
        "monitor",
        {"op": "monitor", "v": tables.valuation(), "trace": events, "formulas": formulas},
    )["values"]
    assert len(answer) == len(order)

    # The empty trace.
    for g, row in zip(order, answer, strict=True):
        assert _empty_value(g) == row["empty"], ("empty", str(g))
        assert monitor._final_value(g) == row["emptyFinal"], ("empty final", str(g))
        assert len(row["check"]) == len(trace) and len(row["final"]) == len(trace)

    # Every step, every subformula.
    for i, e in enumerate(trace):
        result = monitor.check(e)
        assert len(result.values) == len(order)
        for g, row in zip(order, answer, strict=True):
            assert result.values[monitor._index[g]] == row["check"][i], ("check", i, str(g))
        monitor.commit(result)
        for g, row in zip(order, answer, strict=True):
            assert monitor._final_value(g) == row["final"][i], ("final", i, str(g))
        stepper.step(e)
        assert stepper.state == monitor.state
        STATS["monitor: values compared"] += 2 * len(order)

    # `evaluate_trace`, which builds its own monitor for one formula.
    for rule in spec.rules:
        row = answer[order.index(rule.formula)]
        assert evaluate_trace(rule.formula, trace) == row["check"], (
            "evaluate_trace",
            str(rule.formula),
        )

    # What the generated cases contain.
    distinct = len(order)
    as_trees = sum(tree_size(r.formula) for r in spec.rules)
    STATS["monitor: cases with a shared or repeated subformula"] += as_trees > distinct
    own = [set(Monitor(Spec(rules=(r,)))._order) for r in spec.rules]
    across = any(own[a] & own[b] for a in range(len(own)) for b in range(a + 1, len(own)))
    STATS["monitor: cases with a subformula shared by two rules"] += across
    STATS["monitor: cases with an empty trace"] += not trace
    STATS["monitor: steps"] += len(trace)
    STATS["monitor: values true"] += sum(x for row in answer for x in row["check"])
    STATS["monitor: values false"] += sum(not x for row in answer for x in row["check"])
    note_max("monitor: longest trace", len(trace))
    note_max("monitor: most subformulas in a case", distinct)
    note_max("monitor: largest temporal depth", max(temporal_depth(r.formula) for r in spec.rules))
