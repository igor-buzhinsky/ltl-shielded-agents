import LtlShield.Formula

/-!
# Past-time LTL semantics on finite traces

TRUSTED SPECIFICATION. Changes to this file need Igor's approval (AGENTS.md).

A trace is a finite list of events, `tr : List E`. Positions are natural numbers from 0;
position `i` exists when `i < tr.length`. A valuation `v : A → E → Bool` says whether an atom
holds on an event (it stands for the Python method `Atom.holds`).

`sat v tr i φ` is the proposition "formula `φ` holds at position `i` of trace `tr`". It is the
textbook definition with explicit quantifiers over positions. It is a specification, not an
algorithm: nothing here says how to compute it.
-/

namespace LtlShield

variable {A E : Type}

/-- `sat v tr i φ`: formula `φ` holds at position `i` of trace `tr` under valuation `v`.

At a position that does not exist (`i ≥ tr.length`) every atom is false. -/
def sat (v : A → E → Bool) (tr : List E) : Nat → Formula A → Prop
  | _, .const b => b = true
  | i, .atom a => ∃ e, tr[i]? = some e ∧ v a e = true
  | i, .not φ => ¬ sat v tr i φ
  | i, .and φ ψ => sat v tr i φ ∧ sat v tr i ψ
  | i, .or φ ψ => sat v tr i φ ∨ sat v tr i ψ
  | i, .imp φ ψ => sat v tr i φ → sat v tr i ψ
  | i, .yesterday φ => ∃ j, j + 1 = i ∧ sat v tr j φ
  | i, .once φ => ∃ j, j ≤ i ∧ sat v tr j φ
  | i, .historically φ => ∀ j, j ≤ i → sat v tr j φ
  | i, .since φ ψ => ∃ j, j ≤ i ∧ sat v tr j ψ ∧ ∀ k, j < k → k ≤ i → sat v tr k φ

end LtlShield
