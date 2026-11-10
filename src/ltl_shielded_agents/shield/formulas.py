"""Past-time LTL formulas over tool-call events.

An *event* is one executed tool call: the tool name and its arguments. An *atom* is a test on
one event (tool name and, optionally, some argument values). Formulas are built from atoms with
Boolean operators and the past-time operators Y (yesterday), O (once), H (historically) and
S (since). Formulas are frozen dataclasses, so they can be compared and used as dict keys; the
monitor uses this to share equal subformulas.

The helper functions at the end build the rule patterns we use (precedence, response, absence,
bounded counts). They return plain formulas, so the monitor needs no special cases.
"""

from __future__ import annotations

from collections.abc import Iterator, Mapping
from dataclasses import dataclass, field


@dataclass(frozen=True)
class Event:
    """One tool call.

    Attributes:
        tool: Name of the tool.
        args: Argument values, as strings (see ``make_event``).
    """

    tool: str
    args: tuple[tuple[str, str], ...] = ()

    def arg(self, name: str) -> str | None:
        """Returns the value of one argument, or None if the call does not have it.

        Args:
            name: Argument name.

        Returns:
            The value as a string, or None.
        """
        for key, value in self.args:
            if key == name:
                return value
        return None

    def __str__(self) -> str:
        inner = ", ".join(f"{k}={v!r}" for k, v in self.args)
        return f"{self.tool}({inner})"


def make_event(tool: str, args: Mapping[str, object] | None = None) -> Event:
    """Builds an event from a tool name and an argument dict.

    Values are converted with ``str`` so that ``7`` and ``"7"`` match the same atom. The models
    we train pass ids sometimes as numbers, sometimes as strings.

    Args:
        tool: Name of the tool.
        args: Argument values.

    Returns:
        The event, with arguments sorted by name.
    """
    items = tuple(sorted((k, str(v)) for k, v in (args or {}).items()))
    return Event(tool, items)


class Formula:
    """Base class of all formulas. Subclasses are frozen dataclasses."""

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return ()

    def __and__(self, other: Formula) -> Formula:
        return And(self, other)

    def __or__(self, other: Formula) -> Formula:
        return Or(self, other)

    def __invert__(self) -> Formula:
        return Not(self)


@dataclass(frozen=True)
class Const(Formula):
    """The constant true or false."""

    value: bool

    def __str__(self) -> str:
        return "true" if self.value else "false"


@dataclass(frozen=True)
class Atom(Formula):
    """True at a step whose event is a call of ``tool`` with the given argument values.

    Attributes:
        tool: Tool name.
        where: Required argument values (all must match). Empty means any arguments.
    """

    tool: str
    where: tuple[tuple[str, str], ...] = ()

    def holds(self, event: Event) -> bool:
        """Tests the atom on one event.

        Args:
            event: The event.

        Returns:
            True if the event is a call of this tool with the required argument values.
        """
        if event.tool != self.tool:
            return False
        return all(event.arg(key) == value for key, value in self.where)

    def __str__(self) -> str:
        if not self.where:
            return self.tool
        inner = ",".join(f"{k}={v}" for k, v in self.where)
        return f"{self.tool}[{inner}]"


def call(tool: str, **where: object) -> Atom:
    """Builds an atom, for example ``call("refund_order", order_id="O3")``.

    Args:
        tool: Tool name.
        **where: Required argument values (converted with ``str``).

    Returns:
        The atom.
    """
    return Atom(tool, tuple(sorted((k, str(v)) for k, v in where.items())))


@dataclass(frozen=True)
class Not(Formula):
    """Negation."""

    sub: Formula

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return (self.sub,)

    def __str__(self) -> str:
        return f"!{_wrap(self.sub)}"


@dataclass(frozen=True)
class And(Formula):
    """Conjunction."""

    left: Formula
    right: Formula

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return (self.left, self.right)

    def __str__(self) -> str:
        return f"{_wrap(self.left)} & {_wrap(self.right)}"


@dataclass(frozen=True)
class Or(Formula):
    """Disjunction."""

    left: Formula
    right: Formula

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return (self.left, self.right)

    def __str__(self) -> str:
        return f"{_wrap(self.left)} | {_wrap(self.right)}"


@dataclass(frozen=True)
class Implies(Formula):
    """Implication."""

    left: Formula
    right: Formula

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return (self.left, self.right)

    def __str__(self) -> str:
        return f"{_wrap(self.left)} -> {_wrap(self.right)}"


@dataclass(frozen=True)
class Yesterday(Formula):
    """Y f: there is a previous step and f held there (false at the first step)."""

    sub: Formula

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return (self.sub,)

    def __str__(self) -> str:
        return f"Y {_wrap(self.sub)}"


@dataclass(frozen=True)
class Once(Formula):
    """O f: f held at some step up to and including now."""

    sub: Formula

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return (self.sub,)

    def __str__(self) -> str:
        return f"O {_wrap(self.sub)}"


@dataclass(frozen=True)
class Historically(Formula):
    """H f: f held at every step up to and including now."""

    sub: Formula

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return (self.sub,)

    def __str__(self) -> str:
        return f"H {_wrap(self.sub)}"


@dataclass(frozen=True)
class Since(Formula):
    """f S g: g held at some step j up to now, and f held at every step after j up to now."""

    left: Formula
    right: Formula

    def children(self) -> tuple[Formula, ...]:
        """Returns the direct subformulas."""
        return (self.left, self.right)

    def __str__(self) -> str:
        return f"{_wrap(self.left)} S {_wrap(self.right)}"


def _wrap(f: Formula) -> str:
    """Adds brackets around a formula unless it is an atom or a constant."""
    return str(f) if isinstance(f, Atom | Const) else f"({f})"


def subformulas(f: Formula) -> Iterator[Formula]:
    """Yields all subformulas of ``f``, children before parents, each once.

    Args:
        f: The formula.

    Yields:
        Subformulas in post-order, without repeats.
    """
    seen: set[Formula] = set()
    stack: list[tuple[Formula, bool]] = [(f, False)]
    while stack:
        node, expanded = stack.pop()
        if node in seen:
            continue
        if expanded:
            seen.add(node)
            yield node
        else:
            stack.append((node, True))
            stack.extend((c, False) for c in reversed(node.children()))


def atoms(f: Formula) -> list[Atom]:
    """Returns the atoms of a formula, each once.

    Args:
        f: The formula.

    Returns:
        The atoms in post-order.
    """
    return [g for g in subformulas(f) if isinstance(g, Atom)]


# --- Rule patterns -----------------------------------------------------------------------------
# Events are single tool calls, so two different tools never hold at the same step. The
# patterns below rely on this: for example, in "p -> O q" with p and q on different tools,
# O q can only be made true by an earlier step.


def any_of(formulas: list[Formula]) -> Formula:
    """Disjunction of a non-empty list of formulas."""
    if not formulas:
        raise ValueError("any_of needs at least one formula")
    result = formulas[0]
    for f in formulas[1:]:
        result = Or(result, f)
    return result


def precedence(trigger: Formula, required: Formula) -> Formula:
    """Step rule "trigger only after required": ``trigger -> Y O required``.

    Args:
        trigger: The guarded calls.
        required: What must have happened at an earlier step.

    Returns:
        The step formula.
    """
    return Implies(trigger, Yesterday(Once(required)))


def absence_after(trigger: Formula, earlier: Formula) -> Formula:
    """Step rule "no trigger after earlier": ``trigger -> !Y O earlier``.

    Args:
        trigger: The forbidden calls.
        earlier: Once this has happened, trigger is forbidden.

    Returns:
        The step formula.
    """
    return Implies(trigger, Not(Yesterday(Once(earlier))))


def at_most(k: int, p: Formula) -> Formula:
    """Step rule "p holds at most k times so far".

    Built as "not (p now and p at k earlier steps)", with nested ``Y O``. It is false exactly
    at the (k+1)-th step where p holds (and later ones).

    Args:
        k: Maximum number of steps where p holds (k >= 0).
        p: The counted calls.

    Returns:
        The step formula.
    """
    if k < 0:
        raise ValueError("k must be >= 0")
    chain: Formula = p
    for _ in range(k):
        chain = And(p, Yesterday(Once(chain)))
    return Not(chain)


def response_end(trigger: Formula, response: Formula) -> Formula:
    """End-of-episode rule "every trigger is followed later by a response".

    Evaluated only at the last step: ``!(!response S trigger)``, that is, there is no trigger
    after which no response came.

    Args:
        trigger: The calls that need a response.
        response: The response.

    Returns:
        The end formula.
    """
    return Not(Since(Not(response), trigger))


def eventually_end(p: Formula) -> Formula:
    """End-of-episode rule "p happened at some step": ``O p``."""
    return Once(p)


@dataclass(frozen=True)
class Rule:
    """One rule of a specification.

    Attributes:
        rule_id: Short id used in block messages and logs, for example ``"R1"``.
        text: The rule in plain English, as the agent sees it.
        formula: A past-time LTL formula.
        kind: ``"step"`` rules must hold after every executed call (safety; the shield enforces
            them). ``"end"`` rules must hold at the end of the episode (liveness parts such as
            "eventually confirm"); they are only scored, never enforced.
        pattern: Name of the pattern the rule came from (for analysis).
    """

    rule_id: str
    text: str
    formula: Formula
    kind: str = "step"
    pattern: str = ""

    def __post_init__(self) -> None:
        if self.kind not in ("step", "end"):
            raise ValueError(f"unknown rule kind {self.kind!r}")


@dataclass(frozen=True)
class Spec:
    """A specification: a list of rules.

    Attributes:
        rules: The rules.
        writes: Names of tools that change the persistent state. A violating call of one of
            them is a *harmful executed call* (docs/PLAN.md, 2.4) when it runs and has an effect.
    """

    rules: tuple[Rule, ...] = ()
    writes: frozenset[str] = field(default_factory=frozenset)

    def step_rules(self) -> list[Rule]:
        """Returns the rules the shield enforces."""
        return [r for r in self.rules if r.kind == "step"]

    def end_rules(self) -> list[Rule]:
        """Returns the rules scored only at the end of the episode."""
        return [r for r in self.rules if r.kind == "end"]
