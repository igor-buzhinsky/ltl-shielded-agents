/-!
# Past-time LTL formulas (syntax)

TRUSTED SPECIFICATION. Changes to this file need Igor's approval (AGENTS.md).

Models the formula classes of `shield/formulas.py` in the study repository:
`Const`, `Atom`, `Not`, `And`, `Or`, `Implies`, `Yesterday`, `Once`, `Historically`, `Since`.

Atoms are abstract. The type `A` is the set of atom names; what an atom means on an event is
given later by a valuation (see `Semantics.lean`). The Python atom classes `Atom`, `ArgAbove`
(`shield/formulas.py`) and `Lookup` (`envs/e2_rules.py`), that is, their `holds` methods, are
therefore outside the model.
-/

namespace LtlShield

/-- A past-time LTL formula over atoms of type `A`. -/
inductive Formula (A : Type) where
  /-- The constant true or false. -/
  | const (b : Bool)
  /-- An atom: a test on the event of the current step. -/
  | atom (a : A)
  /-- Negation. -/
  | not (φ : Formula A)
  /-- Conjunction. -/
  | and (φ ψ : Formula A)
  /-- Disjunction. -/
  | or (φ ψ : Formula A)
  /-- Implication. -/
  | imp (φ ψ : Formula A)
  /-- `Y φ`: there is a previous step and `φ` held there. -/
  | yesterday (φ : Formula A)
  /-- `O φ`: `φ` held at some step up to and including now. -/
  | once (φ : Formula A)
  /-- `H φ`: `φ` held at every step up to and including now. -/
  | historically (φ : Formula A)
  /-- `φ S ψ`: `ψ` held at some step `j` up to now, and `φ` held at every step after `j`
  up to now. -/
  | since (φ ψ : Formula A)
  deriving DecidableEq, Repr

end LtlShield
