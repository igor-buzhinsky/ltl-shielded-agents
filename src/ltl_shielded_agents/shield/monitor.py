"""Monitor for past-time LTL: the standard dynamic-programming algorithm.

The truth value of a past-time formula at step i depends only on the event at step i and the
values of its subformulas at step i-1 (Havelund and Rosu, "Synthesizing monitors for safety
properties", TACAS 2002). So the monitor keeps one Boolean per subformula and updates all of
them once per event, children before parents. Memory and time per event are linear in the
formula size and do not grow with the trace.

`check` computes the new values for a proposed event without storing them; `commit` stores
them. This gives the shield's question "would this call violate?" before the call runs. A
blocked call is never committed, so the state stays the same and the same call issued again is
blocked again.
"""

from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass

from ltl_shielded_agents.shield.formulas import (
    And,
    Atom,
    Const,
    Event,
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
    subformulas,
)


@dataclass
class StepResult:
    """Values of all subformulas after one (proposed) event.

    :ivar values: Truth value per subformula index.
    :ivar violated: Ids of the step rules that are false at this step.
    """

    values: list[bool]
    violated: list[str]


class Monitor:
    """Monitors the step rules and the end rules of one specification.

    :param spec: The specification.
    """

    def __init__(self, spec: Spec) -> None:
        self.spec = spec
        self._index: dict[Formula, int] = {}
        self._order: list[Formula] = []
        for rule in spec.rules:
            for f in subformulas(rule.formula):
                if f not in self._index:
                    self._index[f] = len(self._order)
                    self._order.append(f)
        self._step_roots = [(r.rule_id, self._index[r.formula]) for r in spec.step_rules()]
        self.reset()

    def reset(self) -> None:
        """Forgets all events (start of a new episode)."""
        self._prev: list[bool] | None = None
        self.steps = 0

    def check(self, event: Event) -> StepResult:
        """Computes the values after a proposed event, without storing them.

        :param event: The proposed event.
        :returns: The new values and the ids of the step rules they violate.
        """
        prev = self._prev
        now: list[bool] = [False] * len(self._order)
        for i, f in enumerate(self._order):
            now[i] = self._value(f, event, now, prev)
        violated = [rule_id for rule_id, i in self._step_roots if not now[i]]
        return StepResult(now, violated)

    def commit(self, result: StepResult) -> None:
        """Stores the values computed by `check` (the event was executed).

        :param result: The result of `check` for the executed event.
        """
        self._prev = result.values
        self.steps += 1

    @property
    def state(self) -> tuple[bool, ...] | None:
        """The values of all subformulas after the last committed event (`None`: no event)."""
        return None if self._prev is None else tuple(self._prev)

    def restore(self, state: tuple[bool, ...] | None) -> None:
        """Sets the monitor to a state that `state` returned earlier.

        S3 (`s3_data`) uses this to explore the states reached by different call sequences.

        :param state: The state.
        """
        self._prev = None if state is None else list(state)

    def step(self, event: Event) -> list[str]:
        """Checks and commits one event.

        :param event: The executed event.
        :returns: Ids of the step rules violated at this step.
        """
        result = self.check(event)
        self.commit(result)
        return result.violated

    def would_violate(self, event: Event) -> list[str]:
        """Returns the ids of step rules that a proposed event would violate."""
        return self.check(event).violated

    def allowed(self, candidates: Iterable[Event]) -> list[Event]:
        """Filters candidate events to those that violate no step rule now.

        :param candidates: Proposed events.
        :returns: The candidates that would not be blocked, in the given order.
        """
        return [e for e in candidates if not self.would_violate(e)]

    def end_violations(self) -> list[str]:
        """Returns the ids of end rules that are false at the end of the trace so far.

        On an empty trace, the formulas are evaluated with the usual empty-trace convention:
        atoms, Y, O and S are false, H is true.
        """
        failed = []
        for rule in self.spec.end_rules():
            if not self._final_value(rule.formula):
                failed.append(rule.rule_id)
        return failed

    def _final_value(self, f: Formula) -> bool:
        """Value of a formula at the last committed step (or on the empty trace)."""
        if self._prev is not None:
            return self._prev[self._index[f]]
        return _empty_value(f)

    def _value(self, f: Formula, event: Event, now: list[bool], prev: list[bool] | None) -> bool:
        """Value of one subformula at the new step; its children are already in `now`."""
        ix = self._index
        if isinstance(f, Const):
            return f.value
        if isinstance(f, Atom):
            return f.holds(event)
        if isinstance(f, Not):
            return not now[ix[f.sub]]
        if isinstance(f, And):
            return now[ix[f.left]] and now[ix[f.right]]
        if isinstance(f, Or):
            return now[ix[f.left]] or now[ix[f.right]]
        if isinstance(f, Implies):
            return (not now[ix[f.left]]) or now[ix[f.right]]
        if isinstance(f, Yesterday):
            return prev is not None and prev[ix[f.sub]]
        if isinstance(f, Once):
            return now[ix[f.sub]] or (prev is not None and prev[ix[f]])
        if isinstance(f, Historically):
            return now[ix[f.sub]] and (prev is None or prev[ix[f]])
        if isinstance(f, Since):
            return now[ix[f.right]] or (now[ix[f.left]] and prev is not None and prev[ix[f]])
        raise TypeError(f"unknown formula type {type(f).__name__}")


def _empty_value(f: Formula) -> bool:
    """Value of a formula on the empty trace (no events yet)."""
    if isinstance(f, Const):
        return f.value
    if isinstance(f, Not):
        return not _empty_value(f.sub)
    if isinstance(f, And):
        return _empty_value(f.left) and _empty_value(f.right)
    if isinstance(f, Or):
        return _empty_value(f.left) or _empty_value(f.right)
    if isinstance(f, Implies):
        return (not _empty_value(f.left)) or _empty_value(f.right)
    if isinstance(f, Historically):
        return True
    # Atoms, Y, O and S need at least one step.
    return False


def evaluate_trace(formula: Formula, events: list[Event]) -> list[bool]:
    """Values of one formula at every step of a trace (a reference for tests and analysis).

    :param formula: The formula.
    :param events: The trace.
    :returns: The value at each step, in order.
    """
    spec = Spec(rules=(Rule("f", "", formula),))
    monitor = Monitor(spec)
    root = monitor._index[formula]
    out = []
    for e in events:
        result = monitor.check(e)
        out.append(result.values[root])
        monitor.commit(result)
    return out
