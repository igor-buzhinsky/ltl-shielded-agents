"""Shared code of the differential tests (step M6): the Lean process, the encoding, the generators.

The tests compare the Python code of the study repository with the Lean models of `LtlShield/`.
The Lean side is the executable `difftest` (`tests/lean/Difftest.lean`). This module
* starts the executable and exchanges one JSON line per case with it (`lean`),
* numbers the atoms and the events of a case and encodes formulas (`Tables`),
* holds the Hypothesis strategies that generate the inputs,
* counts what was compared (`STATS`), for the numbers in the report.

Nothing here is a model of the shield: every Python value that a test compares comes from the
study repository's code.
"""

from __future__ import annotations

import atexit
import hashlib
import json
import os
import subprocess
from collections import Counter
from pathlib import Path

from hypothesis import HealthCheck, Phase, seed, settings
from hypothesis import strategies as st
from hypothesis.database import DirectoryBasedExampleDatabase

from ltl_shielded_agents.envs.e2_rules import lookup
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

REPO = Path(__file__).resolve().parents[2]
EXAMPLES = int(os.environ.get("DIFFTEST_EXAMPLES", "2000"))
SEED = int(os.environ.get("DIFFTEST_SEED", "20261221"))
EXE = Path(os.environ.get("DIFFTEST_EXE", REPO / ".lake" / "build" / "bin" / "difftest"))

STATS: Counter[str] = Counter()
_SEEN: dict[str, set[bytes]] = {}


def note_max(key: str, value: int) -> None:
    """Keeps the largest value seen under `key`."""
    STATS[key] = max(STATS[key], value)


def configured(fn):
    """Applies the common Hypothesis settings: number of examples, fixed seed, local database."""
    options = {}
    if os.environ.get("DIFFTEST_NO_SHRINK"):  # the mutation check: a failure is enough
        options = {"phases": (Phase.explicit, Phase.generate), "database": None}
    else:
        options = {"database": DirectoryBasedExampleDatabase(REPO / ".hypothesis" / "examples")}
    fn = settings(
        max_examples=EXAMPLES, deadline=None, suppress_health_check=list(HealthCheck), **options
    )(fn)
    return seed(SEED)(fn)


# --- The Lean process ----------------------------------------------------------------------------


class HarnessError(Exception):
    """The Lean executable could not decode a request, or it stopped."""


class _Lean:
    def __init__(self) -> None:
        self.process: subprocess.Popen[str] | None = None

    def ask(self, kind: str, request: dict) -> dict:
        """Sends one case to the Lean executable and returns its answer.

        :param kind: Name of the comparison, for the counters.
        :param request: The case; `request["op"]` selects what Lean computes.
        :returns: The decoded answer.
        """
        if self.process is None:
            self.process = subprocess.Popen(
                [str(EXE)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True
            )
            atexit.register(self.close)
        _check_tables(request)
        line = json.dumps(request, separators=(",", ":"))
        STATS[f"{kind}: cases sent to Lean"] += 1
        _SEEN.setdefault(kind, set()).add(hashlib.sha256(line.encode()).digest())
        STATS[f"{kind}: distinct cases"] = len(_SEEN[kind])
        assert self.process.stdin is not None and self.process.stdout is not None
        self.process.stdin.write(line + "\n")
        self.process.stdin.flush()
        out = self.process.stdout.readline()
        if not out:
            raise HarnessError("the Lean executable stopped")
        answer = json.loads(out)
        if "error" in answer:
            raise HarnessError(answer["error"])
        return answer

    def close(self) -> None:
        if self.process is not None:
            self.process.stdin.close()  # type: ignore[union-attr]
            self.process.wait(timeout=10)
            self.process = None


lean = _Lean()


def _check_tables(request: dict) -> None:
    """Checks that the tables of a request cover every atom and event number it uses.

    The Lean side reads a missing table entry as `false`. So a table that is too short (for
    example because it was computed before the last atom was numbered) must not be sent.
    """

    def atom_numbers(j) -> list[int]:
        if not isinstance(j, list):
            return []
        if len(j) == 2 and j[0] == "a":
            return [j[1]]
        return [n for x in j for n in atom_numbers(x)]

    if "v" not in request:
        return
    table = request["v"]
    used_atoms = atom_numbers(
        [request.get("formulas"), request.get("probes"), [r["f"] for r in request.get("rules", [])]]
    )
    calls = request.get("calls", [])
    if request["op"] == "methods":  # `["propose", event]`, `["executed", changed]`, ...
        events = [c[1] for c in calls if c[0] == "propose"]
    else:  # `[event, outcome, ...]`
        events = list(request.get("trace", [])) + [c[0] for c in calls]
    events += request.get("candidates", [])
    width = len(table[0]) if table else 0
    assert all(len(row) == width for row in table)
    assert all(0 <= a < len(table) for a in used_atoms)
    assert not table or all(0 <= e < width for e in events)
    if "writes" in request:
        assert all(0 <= e < len(request["writes"]) for e in events)


# --- Numbering of atoms and events, encoding of formulas -----------------------------------------


class Tables:
    """The atoms and the events of one case, numbered in the order of first use.

    Two Python atoms (or events) get the same number exactly if they are equal by `==`. Lean
    sees only the numbers, and the table `valuation()`, which Python computes with `holds`.
    """

    def __init__(self) -> None:
        self.atoms: list[Atom] = []
        self.events: list[Event] = []
        self._atom_ix: dict[Atom, int] = {}
        self._event_ix: dict[Event, int] = {}

    def atom(self, a: Atom) -> int:
        if a not in self._atom_ix:
            self._atom_ix[a] = len(self.atoms)
            self.atoms.append(a)
        return self._atom_ix[a]

    def event(self, e: Event) -> int:
        if e not in self._event_ix:
            self._event_ix[e] = len(self.events)
            self.events.append(e)
        return self._event_ix[e]

    def encode(self, f: Formula) -> list:
        """Encodes a formula as nested lists (the format is in `tests/lean/Difftest.lean`)."""
        if isinstance(f, Atom):
            return ["a", self.atom(f)]
        t = type(f)
        if t is Const:
            assert type(f.value) is bool
            return ["c", f.value]
        if t is Not:
            return ["!", self.encode(f.sub)]
        if t is Yesterday:
            return ["Y", self.encode(f.sub)]
        if t is Once:
            return ["O", self.encode(f.sub)]
        if t is Historically:
            return ["H", self.encode(f.sub)]
        tag = {And: "&", Or: "|", Implies: ">", Since: "S"}[t]
        return [tag, self.encode(f.left), self.encode(f.right)]

    def decode(self, j: list) -> Formula:
        """Decodes a formula that Lean returned, with the atoms of this table."""
        tag = j[0]
        if tag == "a":
            return self.atoms[j[1]]
        if tag == "c":
            return Const(j[1])
        if tag in ("!", "Y", "O", "H"):
            cls = {"!": Not, "Y": Yesterday, "O": Once, "H": Historically}[tag]
            return cls(self.decode(j[1]))
        cls2 = {"&": And, "|": Or, ">": Implies, "S": Since}[tag]
        return cls2(self.decode(j[1]), self.decode(j[2]))

    def valuation(self) -> list[list[bool]]:
        """`table[a][e]`: the Python value `atom.holds(event)`. Call it after all encoding."""
        table = [[a.holds(e) for e in self.events] for a in self.atoms]
        assert all(type(x) is bool for row in table for x in row)
        return table


# --- Generators ----------------------------------------------------------------------------------

# The tools that the shield test really calls (see `test_shield.py`), with their parameters.
ENV_TOOLS: dict[str, tuple[str, ...]] = {
    "ping": (),
    "pay": ("bill_id",),
    "refuel": ("line_id", "gb_amount"),
    "note": ("x",),
    "find": ("phone_number", "full_name"),
}
TOOL_NAMES = (*ENV_TOOLS, "other")
ARG_NAMES = ("bill_id", "line_id", "gb_amount", "x", "phone_number", "full_name")
# Argument values. `make_event` and `call` convert them with `str`, so `2` and `"2"` meet.
# The last four are for `Lookup`, which compares phone numbers by digits and names folded.
VALUES = (
    "B1", "B2", "L1", 0, 1, 2, "2", 3, 2.5, "2.0", 1000.0, -1, "nan", "inf", "abc", "", None, True,
    "555-123-2002", "(555) 123 2002", "José Díaz", "jose diaz",
)  # fmt: skip
LIMITS = (0.0, 1, 2.0, 2.5, -1.0, float("inf"))

MAX_TRACE = 12
COST_BUDGET = 20_000
MAX_TREE = 60

values = st.sampled_from(VALUES)


def sizes(largest: int) -> st.SearchStrategy[int]:
    """A length from 0 to `largest`, each with the same probability.

    `st.lists` alone prefers short lists; the tests draw the length first and then a list of
    exactly this length.
    """
    return st.sampled_from(range(largest + 1))


@st.composite
def lists_of(draw, items, largest: int, smallest: int = 0) -> list:
    """A list whose length is drawn evenly from `smallest` to `largest`."""
    n = max(smallest, draw(sizes(largest)))
    return draw(st.lists(items, min_size=n, max_size=n))


@st.composite
def free_events(draw) -> Event:
    """An event of any tool with any subset of the argument names (for the monitor test)."""
    tool = draw(st.sampled_from(TOOL_NAMES))
    names = draw(st.lists(st.sampled_from(ARG_NAMES), max_size=2, unique=True))
    return make_event(tool, {n: draw(values) for n in names})


@st.composite
def atoms(draw) -> Atom:
    """An atom of one of the three Python classes.

    `call(tool)`, `call(tool, name=value, ...)`, `ArgAbove` (rarely with `where`), or `Lookup`
    of `envs/e2_rules.py` (built with `lookup`, which normalizes the values).
    """
    tool = draw(st.sampled_from(TOOL_NAMES))
    kind = draw(
        st.sampled_from(("plain", "plain", "where", "where", "above", "above_where", "lookup"))
    )
    if kind == "plain":
        return call(tool)
    names = draw(st.lists(st.sampled_from(ARG_NAMES), min_size=1, max_size=2, unique=True))
    where = {n: draw(values) for n in names}
    if kind == "lookup":
        return lookup(tool, **{k: str(v) for k, v in where.items()})
    if kind == "where":
        return call(tool, **where)
    arg = draw(st.sampled_from(ARG_NAMES))
    limit = draw(st.sampled_from(LIMITS))
    if kind == "above":
        return ArgAbove(tool, arg=arg, limit=limit)
    return ArgAbove(tool, tuple(sorted((k, str(v)) for k, v in where.items())), arg, limit)


def _cost(op: str, kids: list[list[int]]) -> list[int]:
    """Number of calls that the Lean function `check` makes for a formula at each position.

    The Lean state is a function, without sharing, so a temporal operator at position `i`
    calls the state of position `i - 1` again. The generator uses this number to keep the
    cases small enough for the Lean model.
    """
    n = MAX_TRACE
    if op == "leaf":
        return [1] * n
    if op in ("not", "and", "or", "imp"):
        return [1 + sum(k[i] for k in kids) for i in range(n)]
    out: list[int] = []
    for i in range(n):
        before = out[i - 1] if i > 0 else 0
        if op == "Y":
            out.append(1 + (kids[0][i - 1] if i > 0 else 0))
        else:  # O, H, S
            out.append(1 + sum(k[i] for k in kids) + before)
    return out


_UNARY = {"not": Not, "Y": Yesterday, "O": Once, "H": Historically}
_BINARY = {"and": And, "or": Or, "imp": Implies, "S": Since}
# The operators and patterns that the generator applies; temporal operators are listed twice.
_OPS = (
    "not", "and", "or", "imp", "Y", "O", "H", "S",
    "Y", "O", "H", "S",
    "precedence", "absence_after", "at_most", "response_end",
)  # fmt: skip


@st.composite
def pools(draw, bounded: bool = True, max_ops: int = 10) -> list[Formula]:
    """A list of formulas in which later ones are built from earlier ones.

    Rules drawn from one pool share subformulas, and a formula can contain the same
    subformula several times. With `bounded`, a formula is kept only if the Lean model can
    evaluate it within `COST_BUDGET` calls at the last position of the longest trace.

    :returns: The pool, leaves first.
    """
    leaves: list[Formula] = list(draw(st.lists(atoms(), min_size=1, max_size=4)))
    if draw(st.booleans()):
        leaves.append(Const(draw(st.booleans())))
    pool: list[tuple[Formula, list[int], int]] = [(f, _cost("leaf", []), 1) for f in leaves]

    def add(op: str, kids: list[tuple[Formula, list[int], int]]) -> tuple[Formula, list[int], int]:
        cls = _UNARY.get(op) or _BINARY[op]
        f = cls(*(k[0] for k in kids))
        return f, _cost(op, [k[1] for k in kids]), 1 + sum(k[2] for k in kids)

    for _ in range(draw(sizes(max_ops))):
        op = draw(st.sampled_from(_OPS))
        pick = st.sampled_from(pool)
        if op in _UNARY:
            new = add(op, [draw(pick)])
        elif op in _BINARY:
            new = add(op, [draw(pick), draw(pick)])
        elif op == "precedence":
            a, b = draw(pick), draw(pick)
            new = add("imp", [a, add("Y", [add("O", [b])])])
            assert new[0] == precedence(a[0], b[0])
        elif op == "absence_after":
            a, b = draw(pick), draw(pick)
            new = add("imp", [a, add("not", [add("Y", [add("O", [b])])])])
            assert new[0] == absence_after(a[0], b[0])
        elif op == "response_end":
            a, b = draw(pick), draw(pick)
            new = add("not", [add("S", [add("not", [b]), a])])
            assert new[0] == response_end(a[0], b[0])
        else:  # at_most
            p, k = draw(pick), draw(st.integers(0, 6))
            chain = p
            for _ in range(k):
                chain = add("and", [p, add("Y", [add("O", [chain])])])
            new = add("not", [chain])
            assert new[0] == at_most(k, p[0])
        if bounded and (new[1][-1] > COST_BUDGET or new[2] > MAX_TREE):
            continue
        if not bounded and new[2] > 2000:
            continue
        pool.append(new)
    note_max("generator: largest formula (tree nodes)", max(p[2] for p in pool))
    return [p[0] for p in pool]


def tree_size(f: Formula) -> int:
    """Number of nodes of a formula as a tree (a repeated subformula counts each time)."""
    return 1 + sum(tree_size(c) for c in f.children())


def temporal_depth(f: Formula) -> int:
    """Largest number of nested temporal operators."""
    own = 1 if isinstance(f, Yesterday | Once | Historically | Since) else 0
    return own + max((temporal_depth(c) for c in f.children()), default=0)


RULE_IDS = ("R1", "R2", "R3", "E1", "")


@st.composite
def rule_lists(draw, pool: list[Formula], min_size: int = 1) -> list[tuple[str, str, Formula, str]]:
    """Rules `(id, text, formula, kind)` over one pool; ids and formulas may repeat."""
    formula = st.sampled_from(pool[-6:]) | st.sampled_from(pool)
    rule = st.tuples(
        st.sampled_from(RULE_IDS),
        st.sampled_from(("", "Do not do this.", "text")),
        formula,
        st.sampled_from(("step", "end")),
    )
    n = max(min_size, draw(st.sampled_from((0, 1, 1, 2, 2, 3, 4, 6))))
    return draw(st.lists(rule, min_size=n, max_size=n))
