import LtlShield.Semantics

/-!
# First laws of the semantics (step M1)

Every theorem here is a fact about `sat` alone. The *expansion laws* (`once_succ`,
`historically_succ`, `since_succ` and the `_zero` versions) say how the value of a temporal
operator at one position follows from the value one position earlier. They are the reason why
a monitor needs only the previous step, and step M2 uses them.

The proofs of `yesterday_zero`, `once_zero`, `once_succ` and `imp_iff_not_or` are commented
step by step (Lean report 1, Part V).
-/

namespace LtlShield

variable {A E : Type} (v : A → E → Bool) (tr : List E)

/-! ## Yesterday -/

/-- `Y φ` is false at the first position. -/
theorem yesterday_zero (φ : Formula A) : ¬ sat v tr 0 (.yesterday φ) := by
  -- Replace `sat` by its definition. Goal: `¬ ∃ j, j + 1 = 0 ∧ sat v tr j φ`.
  simp only [sat]
  -- `¬ P` means `P → False`. Assume `P` and take it apart: a `j` and the two facts about it.
  intro ⟨j, hj, _⟩
  -- `hj : j + 1 = 0` cannot be true. `omega` decides linear arithmetic over `Nat`.
  omega

/-- One position later, `Y φ` is `φ` at the position before. -/
theorem yesterday_succ (i : Nat) (φ : Formula A) :
    sat v tr (i + 1) (.yesterday φ) ↔ sat v tr i φ := by
  -- After unfolding: `(∃ j, j + 1 = i + 1 ∧ sat v tr j φ) ↔ sat v tr i φ`; `simp` sees `j = i`.
  simp [sat]

/-! ## Once -/

/-- At the first position, `O φ` is the same as `φ`. -/
theorem once_zero (φ : Formula A) : sat v tr 0 (.once φ) ↔ sat v tr 0 φ := by
  simp only [sat]
  -- Goal: `(∃ j, j ≤ 0 ∧ sat v tr j φ) ↔ sat v tr 0 φ`. Prove the two directions.
  constructor
  · -- Left to right. We get some `j ≤ 0` where `φ` holds; `j` must be 0.
    intro ⟨j, hj, h⟩
    have hj0 : j = 0 := by omega
    -- Replace `j` by `0` in `h`, then `h` is the goal.
    rw [hj0] at h
    exact h
  · -- Right to left. The witness is position 0.
    intro h
    exact ⟨0, by omega, h⟩

/-- Expansion law of `O`: `O φ` holds now iff `φ` holds now or `O φ` held at
the previous position. -/
theorem once_succ (i : Nat) (φ : Formula A) :
    sat v tr (i + 1) (.once φ) ↔ sat v tr (i + 1) φ ∨ sat v tr i (.once φ) := by
  simp only [sat]
  -- Goal: `(∃ j, j ≤ i + 1 ∧ sat v tr j φ) ↔ sat v tr (i + 1) φ ∨ ∃ j, j ≤ i ∧ sat v tr j φ`.
  constructor
  · intro ⟨j, hj, h⟩
    -- Two cases: the witness `j` is the new position, or an older one.
    by_cases hji : j = i + 1
    · left
      rw [hji] at h
      exact h
    · right
      -- `by omega` proves `j ≤ i` from `hj : j ≤ i + 1` and `hji : ¬ j = i + 1`.
      exact ⟨j, by omega, h⟩
  · intro h
    -- `h` is a disjunction; handle each side.
    cases h with
    | inl hnow => exact ⟨i + 1, by omega, hnow⟩
    | inr hold =>
      obtain ⟨j, hj, h⟩ := hold
      exact ⟨j, by omega, h⟩

/-! ## Historically -/

/-- At the first position, `H φ` is the same as `φ`. -/
theorem historically_zero (φ : Formula A) :
    sat v tr 0 (.historically φ) ↔ sat v tr 0 φ := by
  simp only [sat]
  constructor
  · intro h; exact h 0 (by omega)
  · intro h j hj
    have : j = 0 := by omega
    rw [this]; exact h

/-- Expansion law of `H`. -/
theorem historically_succ (i : Nat) (φ : Formula A) :
    sat v tr (i + 1) (.historically φ) ↔
      sat v tr (i + 1) φ ∧ sat v tr i (.historically φ) := by
  simp only [sat]
  constructor
  · intro h
    exact ⟨h (i + 1) (by omega), fun j hj => h j (by omega)⟩
  · intro ⟨h1, h2⟩ j hj
    by_cases hji : j = i + 1
    · rw [hji]; exact h1
    · exact h2 j (by omega)

/-! ## Since -/

/-- At the first position, `φ S ψ` is the same as `ψ`. -/
theorem since_zero (φ ψ : Formula A) : sat v tr 0 (.since φ ψ) ↔ sat v tr 0 ψ := by
  simp only [sat]
  constructor
  · intro ⟨j, hj, h, _⟩
    have : j = 0 := by omega
    rw [← this]; exact h
  · intro h
    exact ⟨0, by omega, h, fun k h1 h2 => by omega⟩

/-- Expansion law of `S`: `φ S ψ` holds now iff `ψ` holds now, or `φ` holds now and
`φ S ψ` held at the previous position. -/
theorem since_succ (i : Nat) (φ ψ : Formula A) :
    sat v tr (i + 1) (.since φ ψ) ↔
      sat v tr (i + 1) ψ ∨ (sat v tr (i + 1) φ ∧ sat v tr i (.since φ ψ)) := by
  simp only [sat]
  constructor
  · intro ⟨j, hj, hψ, hφ⟩
    by_cases hji : j = i + 1
    · left; rw [← hji]; exact hψ
    · right
      exact ⟨hφ (i + 1) (by omega) (by omega), j, by omega, hψ, fun k h1 h2 => hφ k h1 (by omega)⟩
  · intro h
    cases h with
    | inl h => exact ⟨i + 1, by omega, h, fun k h1 h2 => by omega⟩
    | inr h =>
      obtain ⟨hnow, j, hj, hψ, hφ⟩ := h
      refine ⟨j, by omega, hψ, fun k h1 h2 => ?_⟩
      by_cases hk : k = i + 1
      · rw [hk]; exact hnow
      · exact hφ k h1 (by omega)


/-! ## Relations between operators -/

/-- `φ → ψ` means the same as `¬φ ∨ ψ` (the Python monitor computes
`(not a) or b`). The proof needs a case split on whether `φ` holds: this is classical logic. -/
theorem imp_iff_not_or (i : Nat) (φ ψ : Formula A) :
    sat v tr i (.imp φ ψ) ↔ sat v tr i (.or (.not φ) ψ) := by
  simp only [sat]
  -- Goal: `(sat v tr i φ → sat v tr i ψ) ↔ ¬ sat v tr i φ ∨ sat v tr i ψ`.
  constructor
  · intro h
    by_cases hφ : sat v tr i φ
    · right
      exact h hφ
    · left
      exact hφ
  · intro h hφ
    cases h with
    | inl hnot => exact absurd hφ hnot
    | inr hψ => exact hψ

/-- `H φ` is `¬ O ¬φ`. -/
theorem historically_iff_not_once_not (i : Nat) (φ : Formula A) :
    sat v tr i (.historically φ) ↔ sat v tr i (.not (.once (.not φ))) := by
  -- After unfolding: "for all `j ≤ i`" against "there is no `j ≤ i` where `φ` fails".
  simp [sat]

/-- `O φ` is `true S φ`. -/
theorem once_iff_true_since (i : Nat) (φ : Formula A) :
    sat v tr i (.once φ) ↔ sat v tr i (.since (.const true) φ) := by
  -- After unfolding, the condition of `S` on the positions after `j` is `true = true`.
  simp [sat]

/-! ## The value at a position depends only on the trace up to that position -/

/-- Events added at the end of a trace do
not change the value at an existing position. -/
theorem sat_append (tr' : List E) (φ : Formula A) :
    ∀ i, i < tr.length → (sat v (tr ++ tr') i φ ↔ sat v tr i φ) := by
  -- One case per constructor of `Formula`. In a case, `ih` (or `ih1`, `ih2`) is the theorem
  -- for the direct subformulas, for every position `i`.
  induction φ with
  | const b =>
    intro i hi
    -- Both sides unfold to `b = true`; `simp` closes a goal `P ↔ P` itself.
    simp only [sat]
  | atom a =>
    intro i hi
    -- `List.getElem?_append_left hi : (tr ++ tr')[i]? = tr[i]?`
    simp only [sat, List.getElem?_append_left hi]
  | not φ ih =>
    intro i hi
    simp only [sat]
    -- After the rewrite both sides of the `↔` are the same, and `rw` closes such a goal itself.
    rw [ih i hi]
  | once φ ih =>
    intro i hi
    simp only [sat]
    constructor
    · intro ⟨j, hj, h⟩
      -- `(ih j _).mp` turns "holds in `tr ++ tr'`" into "holds in `tr`"; it needs `j < tr.length`.
      exact ⟨j, hj, (ih j (by omega)).mp h⟩
    · intro ⟨j, hj, h⟩
      exact ⟨j, hj, (ih j (by omega)).mpr h⟩
  | and φ ψ ih1 ih2 =>
    intro i hi
    simp only [sat]
    rw [ih1 i hi, ih2 i hi]
  | or φ ψ ih1 ih2 =>
    intro i hi
    simp only [sat]
    rw [ih1 i hi, ih2 i hi]
  | imp φ ψ ih1 ih2 =>
    intro i hi
    simp only [sat]
    rw [ih1 i hi, ih2 i hi]
  | yesterday φ ih =>
    intro i hi
    simp only [sat]
    constructor
    · intro ⟨j, hj, h⟩
      exact ⟨j, hj, (ih j (by omega)).mp h⟩
    · intro ⟨j, hj, h⟩
      exact ⟨j, hj, (ih j (by omega)).mpr h⟩
  | historically φ ih =>
    intro i hi
    simp only [sat]
    constructor
    · intro h j hj
      exact (ih j (by omega)).mp (h j hj)
    · intro h j hj
      exact (ih j (by omega)).mpr (h j hj)
  | since φ ψ ih1 ih2 =>
    intro i hi
    simp only [sat]
    -- The witness `j` and every `k` between `j` and `i` are positions of `tr`.
    constructor
    · intro ⟨j, hj, h, hk⟩
      exact ⟨j, hj, (ih2 j (by omega)).mp h, fun k h1 h2 => (ih1 k (by omega)).mp (hk k h1 h2)⟩
    · intro ⟨j, hj, h, hk⟩
      exact ⟨j, hj, (ih2 j (by omega)).mpr h, fun k h1 h2 => (ih1 k (by omega)).mpr (hk k h1 h2)⟩

end LtlShield
