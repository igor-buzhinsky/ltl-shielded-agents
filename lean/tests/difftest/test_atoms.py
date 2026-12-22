"""The two assumptions about atoms that the theorems of Lean report 3 take as hypotheses.

These are tests of the Python code alone (the Lean model has abstract atoms):

* *implication*: an atom with an argument test (`call(tool, name=value)`, `ArgAbove`, or
  `Lookup` of `envs/e2_rules.py`) holds
  only on events on which `call(tool)` holds (hypothesis `himp` of `paid_iff_last`);
* *exclusion*: two atoms of different tools never hold on the same event (hypothesis `hex` of
  `checkRequestBeforePay_iff_last` and of `atoms_exclusive`).
"""

from __future__ import annotations

from harness import STATS, TOOL_NAMES, atoms, configured, free_events, values
from hypothesis import given
from hypothesis import strategies as st

from ltl_shielded_agents.envs.e2_rules import Lookup
from ltl_shielded_agents.shield.formulas import ArgAbove, Event, call, make_event


@st.composite
def events_for(draw, atom) -> Event:
    """An event that is likely to pass the argument test of `atom`, with any tool.

    Half of the events are free. The others carry the argument values that the atom asks
    for, and their tool is the atom's tool or another one. Without this, an atom would rarely
    hold on an event of another tool even if its `holds` forgot to test the tool.
    """
    if draw(st.booleans()):
        return draw(free_events())
    args = dict(atom.match) if isinstance(atom, Lookup) else dict(atom.where)
    if isinstance(atom, ArgAbove):
        args[atom.arg] = draw(values)
    return make_event(draw(st.sampled_from(TOOL_NAMES)), args)


@st.composite
def atom_event(draw):
    atom = draw(atoms())
    return atom, draw(events_for(atom))


@st.composite
def atoms_event(draw):
    a, b = draw(atoms()), draw(atoms())
    return a, b, draw(events_for(draw(st.sampled_from((a, b)))))


@configured
@given(atom_event())
def test_argument_test_implies_tool(pair) -> None:
    atom, event = pair
    plain = call(atom.tool)
    assert plain.holds(event) == (event.tool == atom.tool)
    STATS["atoms implication: pairs (atom, event)"] += 1
    STATS["atoms implication: pairs with another tool in the event"] += event.tool != atom.tool
    STATS[f"atoms implication: pairs with an atom of class {type(atom).__name__}"] += 1
    if atom.holds(event):
        STATS["atoms implication: pairs where the atom holds"] += 1
        STATS[f"atoms implication: pairs where an atom of class {type(atom).__name__} holds"] += 1
        assert plain.holds(event)


@configured
@given(atoms_event())
def test_different_tools_exclude(triple) -> None:
    a, b, event = triple
    STATS["atoms exclusion: triples (atom, atom, event)"] += 1
    if a.tool != b.tool:
        STATS["atoms exclusion: triples with different tools"] += 1
        STATS["atoms exclusion: triples with different tools where one atom holds"] += a.holds(
            event
        ) or b.holds(event)
        assert not (a.holds(event) and b.holds(event))
