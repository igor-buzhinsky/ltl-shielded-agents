"""Follow-up 3a: the monitor on *all* small formulas and *all* short traces.

No random generation here. The formulas are all formulas with at most `OPS` operators over
two atoms (and, in a second set with one operator less, over two atoms and the two
constants). The events are four real events on which the two atoms take all four combinations
of values. The traces are all 256 traces of four events; a past-time formula at position `i`
depends only on the events up to `i`, so the values on these traces cover every trace of
length 1 to 4.

For every formula, every trace and every position, three Python values are compared with the
Lean model:
* the `check` value and the stored value in one Python monitor that holds *all* formulas as
  rules (so equal subformulas are shared as much as possible);
* `evaluate_trace` of the formula alone (a monitor of its own, no sharing with others).
"""

from __future__ import annotations

import itertools
import os

from harness import STATS, Tables, lean

from ltl_shielded_agents.shield.formulas import (
    And,
    Const,
    Formula,
    Historically,
    Implies,
    Not,
    Once,
    Or,
    Rule,
    Since,
    Spec,
    Yesterday,
    call,
    make_event,
)
from ltl_shielded_agents.shield.monitor import Monitor, _empty_value, evaluate_trace

OPS = int(os.environ.get("DIFFTEST_EXHAUSTIVE_OPS", "2"))
LENGTH = 4
UNARY = (Not, Yesterday, Once, Historically)
BINARY = (And, Or, Implies, Since)

P = call("t", x="1")
Q = call("t", y="1")
EVENTS = [make_event("t", args) for args in ({}, {"x": 1}, {"y": 1}, {"x": 1, "y": 1})]


def formulas_by_operators(leaves: list[Formula], most: int) -> list[Formula]:
    """All formulas over `leaves` with at most `most` operators, each once."""
    by_count: list[list[Formula]] = [list(leaves)]
    for n in range(1, most + 1):
        level: list[Formula] = [op(f) for op in UNARY for f in by_count[n - 1]]
        for i in range(n):
            level += [op(f, g) for op in BINARY for f in by_count[i] for g in by_count[n - 1 - i]]
        by_count.append(level)
    return [f for level in by_count for f in level]


def run_exhaustive(name: str, formulas: list[Formula]) -> None:
    assert len(set(formulas)) == len(formulas)
    # All four combinations of the two atoms occur.
    assert sorted((P.holds(e), Q.holds(e)) for e in EVENTS) == sorted(
        itertools.product((False, True), repeat=2)
    )
    spec = Spec(rules=tuple(Rule(str(n), "", f) for n, f in enumerate(formulas)))
    monitor = Monitor(spec)
    assert set(monitor._order) == set(formulas)  # the set is closed under subformulas
    index = [monitor._index[f] for f in formulas]
    tables = Tables()
    encoded = [tables.encode(f) for f in formulas]
    event_ids = [tables.event(e) for e in EVENTS]

    for trace in itertools.product(range(len(EVENTS)), repeat=LENGTH):
        events = [EVENTS[k] for k in trace]
        answer = lean.ask(
            f"exhaustive ({name})",
            {
                "op": "monitor",
                "v": tables.valuation(),
                "trace": [event_ids[k] for k in trace],
                "formulas": encoded,
            },
        )["values"]
        assert len(answer) == len(formulas)
        monitor.reset()
        for i, e in enumerate(events):
            result = monitor.check(e)
            assert [result.values[k] for k in index] == [row["check"][i] for row in answer], (
                trace,
                i,
            )
            monitor.commit(result)
            assert [monitor._prev[k] for k in index] == [row["final"][i] for row in answer], (
                trace,
                i,
            )
        for f, row in zip(formulas, answer, strict=True):
            assert evaluate_trace(f, events) == row["check"], (trace, str(f))
        if trace == (0,) * LENGTH:
            for f, row in zip(formulas, answer, strict=True):
                assert _empty_value(f) == row["empty"] == row["emptyFinal"], str(f)
        STATS[f"exhaustive ({name}): traces"] += 1
        STATS[f"exhaustive ({name}): values compared"] += 3 * LENGTH * len(formulas)
    STATS[f"exhaustive ({name}): formulas"] = len(formulas)


def test_exhaustive_atoms() -> None:
    """All formulas with at most `OPS` operators over the two atoms."""
    run_exhaustive(f"2 atoms, at most {OPS} operators", formulas_by_operators([P, Q], OPS))


def test_exhaustive_atoms_and_constants() -> None:
    """All formulas with at most `OPS - 1` operators over the two atoms and the constants."""
    leaves = [P, Q, Const(True), Const(False)]
    run_exhaustive(
        f"2 atoms and 2 constants, at most {OPS - 1} operators",
        formulas_by_operators(leaves, OPS - 1),
    )
