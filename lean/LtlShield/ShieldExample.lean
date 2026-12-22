import LtlShield.Shield
import LtlShield.Patterns

/-!
# One small run, computed by the model and compared with Python

One specification and one run of eight calls, in the three modes. Each `example` states what
the model computes: the executed trace, the counters, the records, `step_violations`,
`end_violations`. The expected values were copied from the output of the Python shield
(`shield/shield.py`, driven as `wrapper` in `shield/wrapper.py` drives it) on the same input,
19.12.2026, and compared by eye. The Python input is in the comments.

This guards the model against slips such as a counter that grows in the wrong branch. It is
one input, not a replacement for the differential tests of step M6.

Events and atoms are the numbers 0, 1, 2 for the tools `a`, `b`, `c`; the atom `n` holds on
the event `n`. `decide` proves a statement by computing both sides.
-/

namespace LtlShield.ShieldExample

/-- The atom `n` holds exactly on the event `n` (Python: `call("a")` on `make_event("a")`). -/
def v (a e : Nat) : Bool := a == e

/-- Python:
`Spec(rules=(Rule("R1", "", precedence(a, b)), Rule("E1", "", eventually_end(b), kind="end"),
Rule("R2", "", at_most(1, c)), Rule("R3", "", absence_after(a, c))), writes=frozenset({"a"}))`
with `a, b, c = call("a"), call("b"), call("c")`. -/
def spec : Spec Nat Nat :=
  { rules :=
      [ { id := "R1", formula := precedence (.atom 0) (.atom 1), kind := .step },
        { id := "E1", formula := eventuallyEnd (.atom 1), kind := .atEnd },
        { id := "R2", formula := atMost 1 (.atom 2), kind := .step },
        { id := "R3", formula := absenceAfter (.atom 0) (.atom 2), kind := .step } ]
    writes := fun e => e == 0 }

/-- The run: `c` runs; `a` runs and changes the state; `a` raises; `b` raises; `a` runs and
changes the state; `b` runs; `a` runs; `c` runs and changes the state. -/
def calls : List (Call Nat) :=
  [⟨2, .ran false⟩, ⟨0, .ran true⟩, ⟨0, .raised⟩, ⟨1, .raised⟩, ⟨0, .ran true⟩, ⟨1, .ran false⟩,
   ⟨0, .ran false⟩, ⟨2, .ran true⟩]

/-- A record without its event: `(violated, blocked, changedState, failed)`. -/
def brief (r : CallRecord Nat) : List String × Bool × Bool × Bool :=
  (r.violated, r.blocked, r.changedState, r.failed)

/-! ## Shield off -/

-- Python: trace `['c', 'a', 'a', 'b', 'a', 'c']`
example : execTrace v spec .off calls = [2, 0, 0, 1, 0, 2] := by decide
-- Python: `ShieldStats(calls=8, blocks=0, executed_violations=4, harmful_executed=2)`
example : (shieldAfter v spec .off calls).stats = ⟨8, 0, 4, 2⟩ := by decide
-- Python: `['R1', 'R3', 'R1', 'R3', 'R3', 'R2']`
example : (shieldAfter v spec .off calls).stepViolations =
    ["R1", "R3", "R1", "R3", "R3", "R2"] := by decide
-- Python: `[]`, and `['E1']` before the first call
example : (shieldAfter v spec .off calls).endViolations spec = [] := by decide
example : (shieldAfter v spec .off []).endViolations spec = ["E1"] := by decide
-- Python: the eight records, in order (the third and the fourth call failed)
example : (shieldAfter v spec .off calls).records.map brief =
    [([], false, false, false), (["R1", "R3"], false, true, false),
     (["R1", "R3"], false, false, true), ([], false, false, true),
     (["R1", "R3"], false, true, false), ([], false, false, false),
     (["R3"], false, false, false), (["R2"], false, true, false)] := by decide
-- Python: the events of the records are the eight calls, `c a a b a b a c`
example : (shieldAfter v spec .off calls).records.map (·.event) = [2, 0, 0, 1, 0, 1, 0, 2] := by
  decide

/-! ## Shield on (`block_warn`; Python gives the same output for `block_hint`) -/

-- Python: trace `['c', 'b']`
example : execTrace v spec .blockWarn calls = [2, 1] := by decide
-- Python: `ShieldStats(calls=8, blocks=5, executed_violations=0, harmful_executed=0)`
example : (shieldAfter v spec .blockWarn calls).stats = ⟨8, 5, 0, 0⟩ := by decide
-- Python: `[]` and `[]`
example : (shieldAfter v spec .blockWarn calls).stepViolations = [] := by decide
example : (shieldAfter v spec .blockWarn calls).endViolations spec = [] := by decide
-- Python: five blocked records, one failed record, two executed records
example : (shieldAfter v spec .blockWarn calls).records.map brief =
    [([], false, false, false), (["R1", "R3"], true, false, false),
     (["R1", "R3"], true, false, false), ([], false, false, true),
     (["R1", "R3"], true, false, false), ([], false, false, false),
     (["R3"], true, false, false), (["R2"], true, false, false)] := by decide

example : execTrace v spec .blockHint calls = [2, 1] := by decide
example : (shieldAfter v spec .blockHint calls).stats = ⟨8, 5, 0, 0⟩ := by decide

end LtlShield.ShieldExample
