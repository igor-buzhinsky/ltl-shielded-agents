"""Comparison 2: the Python pattern functions against `LtlShield/Patterns.lean`.

Python builds the formula with the function of the study repository. Lean builds it from the
same arguments with its definition and returns it. The two must be equal as formulas: the
returned formula is decoded and compared with `==`, and its encoding is compared too.
"""

from __future__ import annotations

import types

from harness import STATS, Tables, configured, lean, lists_of, pools, values
from hypothesis import given
from hypothesis import strategies as st

from ltl_shielded_agents.envs import e2_rules
from ltl_shielded_agents.shield import formulas as F
from ltl_shielded_agents.shield.formulas import Const, Formula, call

_BILLS: set[str] = set()


def compare(
    name: str, python: Formula, fs: list[Formula], ns_atoms: list[F.Atom] = (), k: int | None = None
) -> None:
    """Asks Lean for the pattern `name` on the given arguments and compares with `python`."""
    tables = Tables()
    request = {
        "op": "pattern",
        "name": name,
        "fs": [tables.encode(f) for f in fs],
        "ns": [tables.atom(a) for a in ns_atoms] + ([] if k is None else [k]),
    }
    answer = lean.ask(f"pattern {name}", request)["formula"]
    assert tables.decode(answer) == python, (name, str(python))
    assert tables.encode(python) == answer, (name, str(python))
    STATS[f"pattern {name}: formulas compared"] += 1


@st.composite
def arguments(draw, n: int):
    """`n` formulas from one pool (so they can be equal or share parts)."""
    pool = draw(pools(bounded=False, max_ops=12))
    return [draw(st.sampled_from(pool)) for _ in range(n)]


@st.composite
def formula_lists(draw, min_size: int):
    """A list of formulas from one pool, with the constants mixed in (for `all_of`)."""
    pool = draw(pools(bounded=False, max_ops=8))
    item = st.sampled_from(pool) | st.sampled_from([Const(True), Const(True), Const(False)])
    return draw(lists_of(item, 5, smallest=min_size))


@configured
@given(arguments(2))
def test_precedence(args) -> None:
    compare("precedence", F.precedence(*args), args)


@configured
@given(arguments(2))
def test_absence_after(args) -> None:
    compare("absence_after", F.absence_after(*args), args)


@configured
@given(arguments(1), st.integers(0, 8))
def test_at_most(args, k) -> None:
    compare("at_most", F.at_most(k, args[0]), args, k=k)


@configured
@given(arguments(2))
def test_response_end(args) -> None:
    compare("response_end", F.response_end(*args), args)


@configured
@given(arguments(1))
def test_eventually_end(args) -> None:
    compare("eventually_end", F.eventually_end(args[0]), args)


@configured
@given(formula_lists(1))
def test_any_of(fs) -> None:
    compare("any_of", F.any_of(fs), fs)


@configured
@given(formula_lists(0))
def test_all_of(fs) -> None:
    STATS["pattern all_of: cases with true in the list"] += Const(True) in fs
    STATS["pattern all_of: cases with the empty list"] += not fs
    compare("all_of", e2_rules.all_of(fs), fs)


@configured
@given(formula_lists(0))
def test_none_of(fs) -> None:
    STATS["pattern none_of: cases with the empty list"] += not fs
    compare("none_of", e2_rules.none_of(fs), fs)


@configured
@given(values | st.text(max_size=8) | st.integers())
def test_paid(bill) -> None:
    # Lean gets the same three atom numbers in every case; the bill changes the Python side.
    _BILLS.add(str(bill))
    STATS["pattern paid: distinct bill ids"] = len(_BILLS)
    # The three atoms that the doc comment of the Lean definition `paid` names.
    atoms = [
        call("make_payment"),
        call("send_payment_request"),
        call("send_payment_request", bill_id=bill),
    ]
    compare("paid", e2_rules.paid(bill), [], ns_atoms=atoms)


def test_check_request_before_pay() -> None:
    """One fixed case: the formula does not depend on the arguments of `rule_formulas`.

    `rule_formulas` is called with an empty database (an object with the three attributes it
    reads) and one tool name, because `any_of` needs a non-empty list for another rule.
    """
    db = types.SimpleNamespace(customers=[], lines=[], bills=[])
    python = e2_rules.rule_formulas(db, [], ["some_tool"])["check_request_before_pay"]
    # The three atoms that the doc comment of the Lean definition names.
    atoms = [call("make_payment"), call("send_payment_request"), call("check_payment_request")]
    compare("check_request_before_pay", python, [], ns_atoms=atoms)
