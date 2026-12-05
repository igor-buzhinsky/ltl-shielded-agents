"""Tests of the past-time LTL monitor: hand-written traces and a cross-check with ltlf2dfa."""

import re
import shutil
from functools import cache

import pytest
from hypothesis import given, settings
from hypothesis import strategies as st

from ltl_shielded_agents.shield.formulas import (
    And,
    ArgAbove,
    Atom,
    Const,
    Event,
    Formula,
    Historically,
    Implies,
    Not,
    Once,
    Or,
    Since,
    Yesterday,
    absence_after,
    at_most,
    call,
    make_event,
    precedence,
    response_end,
)
from ltl_shielded_agents.shield.monitor import evaluate_trace

# --- Hand-written traces on tool events ----------------------------------------------------------


def ev(tool: str, **args: object) -> Event:
    return make_event(tool, args)


def test_atom_matches_tool_and_args() -> None:
    a = call("refund", order_id="O1")
    assert a.holds(ev("refund", order_id="O1", amount=5))
    assert not a.holds(ev("refund", order_id="O2"))
    assert not a.holds(ev("cancel", order_id="O1"))
    assert call("refund").holds(ev("refund", order_id="O9"))


def test_arg_above_compares_numbers() -> None:
    a = ArgAbove("refuel", arg="gb", limit=2.0)
    assert a.holds(ev("refuel", gb=2.5)) and a.holds(ev("refuel", gb="3"))
    assert not a.holds(ev("refuel", gb=2)) and not a.holds(ev("refuel", gb=2.0))
    assert not a.holds(ev("refuel", gb="a lot")) and not a.holds(ev("refuel"))
    assert a.holds(ev("refuel", gb=float("nan")))  # JSON allows NaN; it must not pass
    assert not a.holds(ev("other", gb=5))
    assert str(a) == "refuel[gb>2]"
    assert evaluate_trace(Not(a), [ev("refuel", gb=1), ev("refuel", gb=9)]) == [True, False]


def test_args_are_compared_as_strings() -> None:
    assert call("get", order_id="7").holds(ev("get", order_id=7))


def test_precedence() -> None:
    f = precedence(call("refund"), call("verify"))
    trace = [ev("lookup"), ev("refund"), ev("verify"), ev("refund")]
    assert evaluate_trace(f, trace) == [True, False, True, True]


def test_precedence_needs_an_earlier_step() -> None:
    # Y O: the required call must come strictly before.
    f = precedence(call("a"), call("a"))
    assert evaluate_trace(f, [ev("a"), ev("a")]) == [False, True]


def test_at_most() -> None:
    f = at_most(1, call("send"))
    trace = [ev("send"), ev("x"), ev("send"), ev("send")]
    assert evaluate_trace(f, trace) == [True, True, False, False]
    f0 = at_most(0, call("send"))
    assert evaluate_trace(f0, [ev("x"), ev("send")]) == [True, False]
    f2 = at_most(2, call("send"))
    assert evaluate_trace(f2, [ev("send")] * 4) == [True, True, False, False]


def test_absence_after() -> None:
    f = absence_after(call("refund"), call("send"))
    trace = [ev("refund"), ev("send"), ev("x"), ev("refund")]
    assert evaluate_trace(f, trace) == [True, True, True, False]


def test_response_end() -> None:
    f = response_end(call("refund"), call("send"))
    trace = [ev("x"), ev("refund"), ev("send"), ev("refund")]
    assert evaluate_trace(f, trace) == [True, False, True, False]


def test_since_and_historically() -> None:
    a, b = call("a"), call("b")
    assert evaluate_trace(Since(a, b), [ev("a"), ev("b"), ev("a"), ev("c")]) == [
        False,
        True,
        True,
        False,
    ]
    assert evaluate_trace(Historically(a), [ev("a"), ev("a"), ev("b"), ev("a")]) == [
        True,
        True,
        False,
        False,
    ]


def test_yesterday_is_false_at_first_step() -> None:
    assert evaluate_trace(Yesterday(Const(True)), [ev("a"), ev("a")]) == [False, True]


def test_formula_strings() -> None:
    f = precedence(call("refund", order_id="O1"), call("verify"))
    assert str(f) == "refund[order_id=O1] -> (Y (O verify))"


# --- Cross-check with ltlf2dfa (MONA) -------------------------------------------------------------
#
# Random formulas over three abstract propositions a, b, c, and random traces where any subset
# of them holds at a step. For every non-empty prefix, the monitor's value of the formula at
# the last step must equal acceptance of the prefix by the DFA that ltlf2dfa builds for the
# same pure-past formula (a DFA for a PPLTL formula accepts a trace iff the formula holds at
# its last position).

NAMES = ("a", "b", "c")
needs_mona = pytest.mark.skipif(shutil.which("mona") is None, reason="MONA is not installed")


def prop(name: str) -> Atom:
    return Atom("s", ((name, "1"),))


def valuation_event(true_names: frozenset[str]) -> Event:
    return Event("s", tuple((n, "1" if n in true_names else "0") for n in NAMES))


def to_ppltl(f: Formula) -> str:
    if isinstance(f, Const):
        return "true" if f.value else "false"
    if isinstance(f, Atom):
        return f.where[0][0]
    if isinstance(f, Not):
        return f"!({to_ppltl(f.sub)})"
    if isinstance(f, And):
        return f"({to_ppltl(f.left)} & {to_ppltl(f.right)})"
    if isinstance(f, Or):
        return f"({to_ppltl(f.left)} | {to_ppltl(f.right)})"
    if isinstance(f, Implies):
        return f"({to_ppltl(f.left)} -> {to_ppltl(f.right)})"
    if isinstance(f, Yesterday):
        return f"Y({to_ppltl(f.sub)})"
    if isinstance(f, Once):
        return f"O({to_ppltl(f.sub)})"
    if isinstance(f, Historically):
        return f"H({to_ppltl(f.sub)})"
    if isinstance(f, Since):
        return f"({to_ppltl(f.left)} S {to_ppltl(f.right)})"
    raise TypeError(f)


class Dfa:
    """A DFA parsed from ltlf2dfa's DOT output; edge labels are Boolean guards."""

    def __init__(self, dot: str) -> None:
        self.accepting: set[str] = set()
        self.edges: dict[str, list[tuple[str, str]]] = {}
        self.initial = "1"
        for line in dot.splitlines():
            line = line.strip()
            m = re.match(r"node \[shape = doublecircle\];(.*)$", line)
            if m:
                self.accepting = {s.strip() for s in m.group(1).split(";") if s.strip()}
            m = re.match(r"init -> (\w+);", line)
            if m:
                self.initial = m.group(1)
            m = re.match(r'(\w+) -> (\w+) \[label="(.*)"\];', line)
            if m:
                self.edges.setdefault(m.group(1), []).append((m.group(3), m.group(2)))

    def accepts_prefixes(self, trace: list[frozenset[str]]) -> list[bool]:
        state = self.initial
        out = []
        for true_names in trace:
            env = {n: n in true_names for n in NAMES}
            nxt = [dst for guard, dst in self.edges[state] if _guard(guard, env)]
            assert len(nxt) == 1, (state, true_names, self.edges[state])
            state = nxt[0]
            out.append(state in self.accepting)
        return out


def _guard(guard: str, env: dict[str, bool]) -> bool:
    expr = guard.replace("~", " not ").replace("&", " and ").replace("|", " or ")
    expr = re.sub(r"\btrue\b", "True", expr)
    expr = re.sub(r"\bfalse\b", "False", expr)
    return bool(eval(expr, {"__builtins__": {}}, dict(env)))  # noqa: S307 - test-only, own input


@cache
def dfa_for(text: str) -> Dfa:
    # Imported here: ltlf2dfa is a dev dependency and needs MONA (tests are skipped without it).
    from ltlf2dfa.parser.ppltl import PPLTLParser  # noqa: PLC0415

    dot = PPLTLParser()(text).to_dfa()
    return Dfa(dot)


def formulas() -> st.SearchStrategy[Formula]:
    leaves = st.sampled_from([prop(n) for n in NAMES] + [Const(True), Const(False)])

    def extend(children: st.SearchStrategy[Formula]) -> st.SearchStrategy[Formula]:
        unary = st.sampled_from([Not, Yesterday, Once, Historically])
        binary = st.sampled_from([And, Or, Implies, Since])
        return st.one_of(
            st.builds(lambda op, x: op(x), unary, children),
            st.builds(lambda op, x, y: op(x, y), binary, children, children),
        )

    return st.recursive(leaves, extend, max_leaves=6)


traces = st.lists(st.frozensets(st.sampled_from(NAMES)), min_size=1, max_size=8)


@needs_mona
@settings(max_examples=300, deadline=None)
@given(formulas(), traces)
def test_monitor_matches_ltlf2dfa(f: Formula, trace: list[frozenset[str]]) -> None:
    expected = dfa_for(to_ppltl(f)).accepts_prefixes(trace)
    got = evaluate_trace(f, [valuation_event(t) for t in trace])
    assert got == expected, (to_ppltl(f), trace)


@needs_mona
@settings(max_examples=60, deadline=None)
@given(st.integers(0, 3), traces)
def test_at_most_matches_ltlf2dfa(k: int, trace: list[frozenset[str]]) -> None:
    f = at_most(k, prop("a"))
    expected = dfa_for(to_ppltl(f)).accepts_prefixes(trace)
    assert evaluate_trace(f, [valuation_event(t) for t in trace]) == expected
