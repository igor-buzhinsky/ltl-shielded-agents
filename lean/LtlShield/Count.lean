/-!
# Counting positions

TRUSTED DEFINITION. `countBelow` appears in the statements of the theorems about `atMost`
(`PatternsCorrect.lean`), so what those theorems mean depends on it. Igor chose this form on
17.12.2026 (`docs/PLAN.md`). Changes need his approval, as for `Semantics.lean`.

The lemmas below are proved facts about the definition. The last one,
`succ_le_countBelow_iff`, says what "the count is at least `k + 1`" means without an `if`.
-/

namespace LtlShield

open Classical in
/-- `countBelow P n`: the number of positions `j < n` at which `P j` holds.

`P` is any property of positions, not a Boolean function. So Lean cannot compute the `if`: it
is decided by classical logic (`open Classical`), and the definition is marked
`noncomputable`. It is used in statements only, never run. -/
noncomputable def countBelow (P : Nat → Prop) : Nat → Nat
  | 0 => 0
  | n + 1 => countBelow P n + if P n then 1 else 0

variable (P : Nat → Prop)

/-- A position where `P` holds adds one to the count. -/
theorem countBelow_succ_of_pos (n : Nat) (h : P n) :
    countBelow P (n + 1) = countBelow P n + 1 := by
  -- Unfold one step of the definition. With `h : P n`, `simp` rewrites `P n` to `True`, and
  -- `↓reduceIte` turns `if True then 1 else 0` into `1`.
  simp only [countBelow, h, ↓reduceIte]

/-- A position where `P` does not hold adds nothing to the count. -/
theorem countBelow_succ_of_neg (n : Nat) (h : ¬ P n) :
    countBelow P (n + 1) = countBelow P n := by
  simp only [countBelow, h, ↓reduceIte, Nat.add_zero]

/-- The count does not exceed the number of positions. -/
theorem countBelow_le (n : Nat) : countBelow P n ≤ n := by
  induction n with
  | zero => exact Nat.le_refl 0
  | succ n ih =>
    by_cases h : P n
    · rw [countBelow_succ_of_pos P n h]
      omega
    · rw [countBelow_succ_of_neg P n h]
      omega

/-- The count does not go down when more positions are counted. -/
theorem countBelow_mono {m n : Nat} (h : m ≤ n) : countBelow P m ≤ countBelow P n := by
  induction n with
  | zero =>
    have hm : m = 0 := by omega
    rw [hm]
    exact Nat.le_refl _
  | succ n ih =>
    by_cases hm : m = n + 1
    · rw [hm]
      exact Nat.le_refl _
    · -- `m ≤ n`: use the induction hypothesis, then one more step of the count.
      have h1 : countBelow P m ≤ countBelow P n := ih (by omega)
      by_cases hP : P n
      · rw [countBelow_succ_of_pos P n hP]
        omega
      · rw [countBelow_succ_of_neg P n hP]
        exact h1

/-- The count below `n` is at least `k + 1` exactly when `P` holds at some position `j < n`
and the count below `j` is at least `k`. -/
theorem succ_le_countBelow_iff (k n : Nat) :
    k + 1 ≤ countBelow P n ↔ ∃ j, j < n ∧ P j ∧ k ≤ countBelow P j := by
  constructor
  · -- Left to right, by induction on `n`: look at the last counted position, `n`.
    induction n with
    | zero =>
      intro h
      -- `countBelow P 0` is `0` by definition, so `h : k + 1 ≤ 0`.
      have h0 : countBelow P 0 = 0 := rfl
      omega
    | succ n ih =>
      intro h
      by_cases hP : P n
      · -- `P n` holds: `n` itself is the position.
        rw [countBelow_succ_of_pos P n hP] at h
        exact ⟨n, by omega, hP, by omega⟩
      · -- `P n` does not hold: the count below `n` is already large enough.
        rw [countBelow_succ_of_neg P n hP] at h
        obtain ⟨j, hj, hPj, hk⟩ := ih h
        exact ⟨j, by omega, hPj, hk⟩
  · -- Right to left: the count below `j + 1` is one more than below `j`, and `j + 1 ≤ n`.
    intro ⟨j, hj, hPj, hk⟩
    have h1 : countBelow P (j + 1) = countBelow P j + 1 := countBelow_succ_of_pos P j hPj
    have h2 : countBelow P (j + 1) ≤ countBelow P n := countBelow_mono P (by omega)
    omega

end LtlShield
