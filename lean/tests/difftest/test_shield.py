"""Comparison 3: the Python shield, driven by the real `wrapper`, against `runCalls`.

The class `DiffEnv` is a subclass of `ShieldedEnvironment` (`shield/wrapper.py`). Its tools
are added with `add_tools`, so each call goes through the function `wrapper` of the study
repository: `propose`, then the tool body, then `executed` or `failed`. The tool body does
what the generated run says: return, change the state and return, raise, or change the state
and raise. In the Lean model the last two are both the outcome `raised`.
"""

from __future__ import annotations

from harness import (
    ENV_TOOLS,
    MAX_TRACE,
    STATS,
    TOOL_NAMES,
    Tables,
    configured,
    lean,
    lists_of,
    note_max,
    pools,
    rule_lists,
    values,
)
from hypothesis import given
from hypothesis import strategies as st

from ltl_shielded_agents.shield.formulas import (
    Rule,
    Spec,
    absence_after,
    at_most,
    call,
    eventually_end,
    make_event,
    precedence,
)
from ltl_shielded_agents.shield.shield import SHIELD_MODES, Shield
from ltl_shielded_agents.shield.wrapper import ShieldedEnvironment, add_tools

RESULT = object()
_MISSING = object()


class ToolError(Exception):
    """What a tool body raises when the run says `raised`."""


class DiffEnv(ShieldedEnvironment):
    """An environment whose tools do what the test tells them through `_next`."""

    def __init__(self, shield_mode: str) -> None:
        super().__init__(shield_mode)
        self._next: tuple[str, bool] = ("ran", False)
        self._bodies_run = 0

    def _body(self) -> object:
        self._bodies_run += 1
        outcome, changed = self._next
        if changed:
            self._mark_changed()
        if outcome == "raised":
            raise ToolError
        return RESULT


def ping(self):
    return self._body()


def pay(self, bill_id):
    return self._body()


def refuel(self, line_id, gb_amount=1):
    return self._body()


def note(self, x=None):
    return self._body()


def find(self, phone_number=None, full_name=None):
    return self._body()


def a(self):
    return self._body()


def b(self):
    return self._body()


def c(self):
    return self._body()


add_tools(DiffEnv, [ping, pay, refuel, note, find, a, b, c])
DEFAULTS = {"gb_amount": 1, "x": None, "phone_number": None, "full_name": None}


def drive(spec: Spec, mode: str, calls, candidates, with_candidates: bool = True) -> dict:
    """Runs the calls through `DiffEnv` and compares everything with the Lean model.

    :param calls: `(tool, arguments, outcome, changed)`; `outcome` is `"ran"` or `"raised"`.
    :param candidates: Events for `Monitor.allowed`.
    :returns: The Lean answer (for the fixed example).
    """
    tables = Tables()
    rules = [{"id": r.rule_id, "f": tables.encode(r.formula), "kind": r.kind} for r in spec.rules]
    # The event that `wrapper` will build: `make_event` on the arguments with the defaults.
    expected = [
        make_event(
            tool, {**{k: DEFAULTS[k] for k in DEFAULTS if k in ENV_TOOLS.get(tool, ())}, **args}
        )
        for tool, args, _, _ in calls
    ]
    lean_calls = [
        [tables.event(e), "ran", changed] if outcome == "ran" else [tables.event(e), "raised"]
        for e, (_, _, outcome, changed) in zip(expected, calls, strict=True)
    ]
    lean_candidates = [tables.event(e) for e in candidates]

    env = DiffEnv(mode)
    env._start_episode(spec, (lambda: candidates) if with_candidates else None)
    shield = env.shield
    probes = list(shield.monitor._order)
    answer = lean.ask(
        "shield",
        {
            "op": "shield",
            "v": tables.valuation(),
            "writes": [e.tool in spec.writes for e in tables.events],
            "rules": rules,
            "mode": mode,
            "calls": lean_calls,
            "candidates": lean_candidates,
            "probes": [tables.encode(g) for g in probes],
        },
    )

    def events(ids: list[int]) -> list:
        return [tables.events[i] for i in ids]

    # Before the first call.
    assert shield.end_violations() == answer["end_violations_empty"]
    assert Shield(spec, mode).end_violations() == answer["end_violations_empty"]
    assert shield.monitor.allowed(candidates) == events(answer["allowed_empty"])

    # The run, through `wrapper`.
    answers: list[bool] = []
    trace = []
    for (tool, args, outcome, changed), event in zip(calls, expected, strict=True):
        env._next = (outcome, changed)
        before = env._bodies_run
        try:
            result = getattr(env, tool)(**args)
        except ToolError:
            allowed = True
            assert outcome == "raised"
        else:
            allowed = result is RESULT
            if allowed:
                assert outcome == "ran"
                trace.append(event)
            else:
                assert isinstance(result, str) and result.startswith("BLOCKED")
        assert env._bodies_run == before + allowed  # the tool body ran exactly if allowed
        answers.append(allowed)

    assert answers == answer["answers"]
    assert trace == events(answer["trace"])
    assert [r.event for r in shield.records if not (r.blocked or r.failed)] == trace
    assert shield.monitor.steps == len(trace)
    stats = shield.stats
    assert [stats.calls, stats.blocks, stats.executed_violations, stats.harmful_executed] == answer[
        "stats"
    ]
    assert env.shield_stats is stats
    records = [
        {"event": tables.event(r.event), "violated": r.violated, "blocked": r.blocked,
         "changed_state": r.changed_state, "failed": r.failed}
        for r in shield.records
    ]  # fmt: skip
    assert records == answer["records"]
    assert [r.event for r in shield.records] == expected
    assert shield.step_violations() == answer["step_violations"]
    assert shield.end_violations() == answer["end_violations"]
    assert hasattr(shield, "_pending") == answer["pending"]
    assert shield.monitor.allowed(candidates) == events(answer["allowed"])
    assert [shield.monitor._final_value(g) for g in probes] == answer["probe_values"]

    STATS["shield: calls"] += len(calls)
    STATS["shield: calls blocked"] += stats.blocks
    STATS["shield: calls executed"] += len(trace)
    STATS["shield: calls that raised"] += sum(r.failed for r in shield.records)
    STATS["shield: executed calls that violate a rule"] += stats.executed_violations
    STATS["shield: harmful executed calls"] += stats.harmful_executed
    STATS[f"shield: cases in mode {mode}"] += 1
    STATS["shield: cases with a blocked call"] += stats.blocks > 0
    STATS["shield: cases with an executed violation"] += stats.executed_violations > 0
    STATS["shield: cases with end violations after the run"] += bool(answer["end_violations"])
    STATS["shield: cases with a repeated rule id"] += len({r.rule_id for r in spec.rules}) < len(
        spec.rules
    )
    STATS["shield: cases with no executed call"] += not trace
    STATS["shield: cases with no call"] += not calls
    STATS["shield: candidates checked"] += 2 * len(candidates)
    STATS["shield: candidates allowed"] += len(answer["allowed"]) + len(answer["allowed_empty"])
    note_max("shield: longest run", len(calls))
    return answer


@st.composite
def env_calls(draw):
    """One call of a tool of `DiffEnv`: `(tool, arguments, outcome, changed)`."""
    tool = draw(st.sampled_from(tuple(ENV_TOOLS)))
    args = {}
    for name in ENV_TOOLS[tool]:
        if name in DEFAULTS and draw(st.booleans()):
            continue  # use the default
        args[name] = draw(values)
    outcome = draw(st.sampled_from(("ran", "ran", "ran", "raised")))
    return tool, args, outcome, draw(st.booleans())


@st.composite
def env_events(draw):
    tool, args, _, _ = draw(env_calls())
    return make_event(tool, {**{k: DEFAULTS[k] for k in DEFAULTS if k in ENV_TOOLS[tool]}, **args})


@st.composite
def shield_cases(draw):
    pool = draw(pools())
    rules = draw(rule_lists(pool, min_size=0))
    spec = Spec(
        rules=tuple(Rule(rid, text, f, kind) for rid, text, f, kind in rules),
        writes=frozenset(draw(st.lists(st.sampled_from(TOOL_NAMES), max_size=3))),
    )
    mode = draw(st.sampled_from(SHIELD_MODES))
    calls = draw(lists_of(env_calls(), MAX_TRACE))
    candidates = draw(lists_of(env_events(), 6))
    return spec, mode, calls, candidates, draw(st.booleans())


@configured
@given(shield_cases())
def test_shield(case) -> None:
    drive(*case)


def test_shield_example() -> None:
    """The run of `LtlShield/ShieldExample.lean`, with the values that file states."""
    pa, pb, pc = call("a"), call("b"), call("c")
    spec = Spec(
        rules=(
            Rule("R1", "", precedence(pa, pb)),
            Rule("E1", "", eventually_end(pb), kind="end"),
            Rule("R2", "", at_most(1, pc)),
            Rule("R3", "", absence_after(pa, pc)),
        ),
        writes=frozenset({"a"}),
    )
    calls = [
        ("c", {}, "ran", False), ("a", {}, "ran", True), ("a", {}, "raised", False),
        ("b", {}, "raised", False), ("a", {}, "ran", True), ("b", {}, "ran", False),
        ("a", {}, "ran", False), ("c", {}, "ran", True),
    ]  # fmt: skip
    off = drive(spec, "off", calls, [])
    assert off["stats"] == [8, 0, 4, 2]
    assert off["step_violations"] == ["R1", "R3", "R1", "R3", "R3", "R2"]
    assert off["end_violations"] == [] and off["end_violations_empty"] == ["E1"]
    for mode in ("block_warn", "block_hint"):
        on = drive(spec, mode, calls, [])
        assert on["stats"] == [8, 5, 0, 0]
        assert on["step_violations"] == [] and on["end_violations"] == []
        assert len(on["trace"]) == 2
