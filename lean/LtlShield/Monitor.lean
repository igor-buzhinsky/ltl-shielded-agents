import LtlShield.Semantics

/-!
# The monitor, structural version (model of `shield/monitor.py`)

MODEL of the Python class `Monitor` in `shield/monitor.py` of the study repository (commit
recorded in `docs/PLAN.md`). Each definition names the Python code it follows.

The Python monitor keeps one Boolean per subformula of the specification, in a list indexed by
the position of the subformula in `Monitor._order`. Here, the state is a function from *all*
formulas to `Bool`. So this model leaves out the indexing (`_index`, `_order`) and the sharing
of equal subformulas. No theorem says that the array form computes the same values (step M5,
which would have shown it, was dropped); the differential tests compare the two (Lean report 5).
-/

namespace LtlShield

variable {A E : Type}

/-- The state of the monitor: `none` before the first event; `some p` after at least one
event, where `p φ` is the value of formula `φ` at the last event.

Models `Monitor._prev : list[bool] | None` (`None` after `Monitor.reset`). -/
abbrev State (A : Type) := Option (Formula A → Bool)

/-- `check v prev e φ`: the value of `φ` at a new event `e`, given the state `prev` before it.

Models `Monitor.check` (the list `values` it returns) together with `Monitor._value`, one
equation per `isinstance` case. Python reads the values of the children at the new step from
the list `now`; here they are the recursive calls `check v prev e _`. Python reads the values
at the step before from `prev`; here they are `p _` when `prev = some p`. -/
def check (v : A → E → Bool) (prev : State A) (e : E) : Formula A → Bool
  -- `return f.value`
  | .const b => b
  -- `return f.holds(event)`
  | .atom a => v a e
  -- `return not now[ix[f.sub]]`
  | .not φ => !check v prev e φ
  -- `return now[ix[f.left]] and now[ix[f.right]]`
  | .and φ ψ => check v prev e φ && check v prev e ψ
  -- `return now[ix[f.left]] or now[ix[f.right]]`
  | .or φ ψ => check v prev e φ || check v prev e ψ
  -- `return (not now[ix[f.left]]) or now[ix[f.right]]`
  | .imp φ ψ => !check v prev e φ || check v prev e ψ
  -- `return prev is not None and prev[ix[f.sub]]`
  | .yesterday φ =>
    match prev with
    | none => false
    | some p => p φ
  -- `return now[ix[f.sub]] or (prev is not None and prev[ix[f]])`
  | .once φ =>
    check v prev e φ ||
      match prev with
      | none => false
      | some p => p (.once φ)
  -- `return now[ix[f.sub]] and (prev is None or prev[ix[f]])`
  | .historically φ =>
    check v prev e φ &&
      match prev with
      | none => true
      | some p => p (.historically φ)
  -- `return now[ix[f.right]] or (now[ix[f.left]] and prev is not None and prev[ix[f]])`
  | .since φ ψ =>
    check v prev e ψ ||
      (check v prev e φ &&
        match prev with
        | none => false
        | some p => p (.since φ ψ))

/-- `step v s e`: the state after the event `e` is executed in state `s`.

Models `Monitor.step` (that is, `check` followed by `commit`, which stores the new values as
`_prev`). The counter `Monitor.steps` and the list of violated rules are left out. -/
def step (v : A → E → Bool) (s : State A) (e : E) : State A :=
  some (check v s e)

/-- `run v tr`: the state after the events of `tr`, executed in order from a fresh monitor.

Models `Monitor.reset()` followed by `Monitor.step(e)` for each event `e` of `tr`.
`List.foldl f s [e₁, e₂, e₃]` is `f (f (f s e₁) e₂) e₃`. -/
def run (v : A → E → Bool) (tr : List E) : State A :=
  tr.foldl (step v) none

/-- `emptyValue φ`: the value that the monitor gives to `φ` when no event has happened yet.
Atoms, `Y`, `O` and `S` are false, `H` is true, the connectives are computed as usual.

Models the function `_empty_value` in `shield/monitor.py`. This is a convention of the Python
code. It is not derived from `sat`, because the empty trace has no position. -/
def emptyValue : Formula A → Bool
  | .const b => b
  | .atom _ => false
  | .not φ => !emptyValue φ
  | .and φ ψ => emptyValue φ && emptyValue ψ
  | .or φ ψ => emptyValue φ || emptyValue ψ
  | .imp φ ψ => !emptyValue φ || emptyValue ψ
  | .yesterday _ => false
  | .once _ => false
  | .historically _ => true
  | .since _ _ => false

/-- `finalValue s φ`: the value of `φ` at the last executed event, or `emptyValue φ` if there
was none.

Models `Monitor._final_value`, which `Monitor.end_violations` uses for the end rules. -/
def finalValue : State A → Formula A → Bool
  | none, φ => emptyValue φ
  | some p, φ => p φ

end LtlShield
