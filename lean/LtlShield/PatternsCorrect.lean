import LtlShield.Laws
import LtlShield.Patterns
import LtlShield.Count
import LtlShield.MonitorCorrect

/-!
# What the rule patterns mean (step M4)

Each theorem named `<pattern>_iff` is a *characterisation*: the pattern formula holds at
position `i` exactly when a plain statement about positions holds. The plain statement uses
only `sat` of the arguments of the pattern, quantifiers over positions, and `<`, `≤`. For
`atMost` it also uses the count `countBelow` (`Count.lean`).

Every characterisation holds at every position `i`, also at one that does not exist in the
trace. No theorem here has a hypothesis `i < tr.length`.

Facts about atoms that come from the Python method `Atom.holds` (two atoms of different tools
never hold on the same event; an atom with an argument test implies the atom without it) are
never built in. A theorem that needs such a fact takes it as a hypothesis on the valuation `v`.
One theorem, `responseEnd_iff_of_exclusive`, is stated for two formulas and so has a
hypothesis about these formulas on the trace; for two atoms it follows from a hypothesis on
`v` by `atoms_exclusive`.
-/

namespace LtlShield

variable {A E : Type} (v : A → E → Bool) (tr : List E)

/-! ## Unfolding one connective

`simp only [sat]` unfolds everything, atoms included. These three laws unfold one connective
and leave the rest as it is. Use them with `rw`. -/

/-- `¬φ` holds iff `φ` does not hold. True by the definition of `sat` (`Iff.rfl`). -/
theorem sat_not (i : Nat) (φ : Formula A) : sat v tr i (.not φ) ↔ ¬ sat v tr i φ :=
  Iff.rfl

/-- `φ ∧ ψ` holds iff both hold. -/
theorem sat_and (i : Nat) (φ ψ : Formula A) :
    sat v tr i (.and φ ψ) ↔ sat v tr i φ ∧ sat v tr i ψ :=
  Iff.rfl

/-- `φ → ψ` holds iff `ψ` holds whenever `φ` holds. -/
theorem sat_imp (i : Nat) (φ ψ : Formula A) :
    sat v tr i (.imp φ ψ) ↔ (sat v tr i φ → sat v tr i ψ) :=
  Iff.rfl

/-! ## Two building blocks: `Y O φ` and `Y (φ S ψ)` -/

/-- `Y O φ` holds at `i` iff `φ` holds at some position strictly before `i`. -/
theorem yesterday_once_iff (i : Nat) (φ : Formula A) :
    sat v tr i (.yesterday (.once φ)) ↔ ∃ j, j < i ∧ sat v tr j φ := by
  simp only [sat]
  -- Goal: `(∃ j, j + 1 = i ∧ ∃ j', j' ≤ j ∧ sat v tr j' φ) ↔ ∃ j, j < i ∧ sat v tr j φ`
  constructor
  · intro ⟨j, hj, j', hj', h⟩
    exact ⟨j', by omega, h⟩
  · intro ⟨j, hj, h⟩
    exact ⟨i - 1, by omega, j, by omega, h⟩

/-- `Y (φ S ψ)` holds at `i` iff `ψ` holds at some position `m` strictly
before `i`, and `φ` holds at every position strictly between `m` and `i`. -/
theorem yesterday_since_iff (i : Nat) (φ ψ : Formula A) :
    sat v tr i (.yesterday (.since φ ψ)) ↔
      ∃ m, m < i ∧ sat v tr m ψ ∧ ∀ k, m < k → k < i → sat v tr k φ := by
  simp only [sat]
  -- Goal: `(∃ j, j + 1 = i ∧ ∃ m, m ≤ j ∧ sat v tr m ψ ∧ ∀ k, m < k → k ≤ j → sat v tr k φ) ↔ ...`
  constructor
  · -- `j` is the position before `i`. Every bound `≤ j` becomes `< i`.
    intro ⟨j, hj, m, hm, hψ, hφ⟩
    refine ⟨m, by omega, hψ, ?_⟩
    intro k hmk hki
    exact hφ k hmk (by omega)
  · -- The position before `i` is `i - 1`. It exists because `m < i`.
    intro ⟨m, hm, hψ, hφ⟩
    refine ⟨i - 1, by omega, m, by omega, hψ, ?_⟩
    intro k hmk hki
    exact hφ k hmk (by omega)

/-! ## Precedence and absence -/

/-- `precedence trigger required` holds at `i` iff: if `trigger` holds at `i`,
then `required` holds at some position strictly before `i`. -/
theorem precedence_iff (i : Nat) (trigger required : Formula A) :
    sat v tr i (precedence trigger required) ↔
      (sat v tr i trigger → ∃ j, j < i ∧ sat v tr j required) := by
  -- Replace `precedence` by its definition, unfold the implication, then use the law for `Y O`.
  rw [precedence, sat_imp, yesterday_once_iff]

/-- `absenceAfter trigger earlier` holds at `i` iff: if `trigger` holds at `i`, then
`earlier` holds at no position strictly before `i`. -/
theorem absenceAfter_iff (i : Nat) (trigger earlier : Formula A) :
    sat v tr i (absenceAfter trigger earlier) ↔
      (sat v tr i trigger → ∀ j, j < i → ¬ sat v tr j earlier) := by
  rw [absenceAfter, sat_imp, sat_not, yesterday_once_iff]
  -- Goal: `(sat v tr i trigger → ¬∃ j, j < i ∧ sat v tr j earlier) ↔ ...`
  constructor
  · intro h ht j hj he
    exact h ht ⟨j, hj, he⟩
  · intro h ht ⟨j, hj, he⟩
    exact h ht j hj he

/-! ## Lists of formulas -/

/-- `anyOf φ φs` holds iff some formula of the list `φ :: φs` holds.
(`ψ ∈ φ :: φs` means: `ψ` is `φ` or a member of `φs`.) -/
theorem anyOf_iff (i : Nat) (φ : Formula A) (φs : List (Formula A)) :
    sat v tr i (anyOf φ φs) ↔ ∃ ψ, ψ ∈ φ :: φs ∧ sat v tr i ψ := by
  -- Induction on the list of the other formulas. `generalizing φ`: the induction hypothesis
  -- must hold for every first formula, because the fold changes it (as `pre` and `s` in
  -- `describes_foldl`).
  induction φs generalizing φ with
  | nil =>
    -- `anyOf φ []` is `φ`, and the only member of `[φ]` is `φ`.
    simp only [anyOf, List.foldl_nil, List.mem_singleton]
    constructor
    · intro h
      exact ⟨φ, rfl, h⟩
    · intro ⟨ψ, hψ, h⟩
      rw [hψ] at h
      exact h
  | cons χ φs ih =>
    -- `anyOf φ (χ :: φs)` is `anyOf (φ ∨ χ) φs`: one step of the fold.
    have hstep : anyOf φ (χ :: φs) = anyOf (.or φ χ) φs := rfl
    rw [hstep, ih (.or φ χ)]
    -- Goal: `(∃ ψ, ψ ∈ φ.or χ :: φs ∧ sat v tr i ψ) ↔ ∃ ψ, ψ ∈ φ :: χ :: φs ∧ sat v tr i ψ`.
    -- `List.mem_cons : a ∈ b :: l ↔ a = b ∨ a ∈ l`.
    simp only [List.mem_cons]
    constructor
    · intro ⟨ψ, hmem, h⟩
      cases hmem with
      | inl heq =>
        -- `ψ` is `φ ∨ χ`: one of the two holds.
        rw [heq] at h
        cases h with
        | inl hφ => exact ⟨φ, Or.inl rfl, hφ⟩
        | inr hχ => exact ⟨χ, Or.inr (Or.inl rfl), hχ⟩
      | inr hin => exact ⟨ψ, Or.inr (Or.inr hin), h⟩
    · intro ⟨ψ, hmem, h⟩
      cases hmem with
      | inl heq =>
        rw [heq] at h
        exact ⟨.or φ χ, Or.inl rfl, Or.inl h⟩
      | inr hrest =>
        cases hrest with
        | inl heq =>
          rw [heq] at h
          exact ⟨.or φ χ, Or.inl rfl, Or.inr h⟩
        | inr hin => exact ⟨ψ, Or.inr hin, h⟩

/-- `noneOf φs` holds iff no formula of the list holds. -/
theorem noneOf_iff (i : Nat) (φs : List (Formula A)) :
    sat v tr i (noneOf φs) ↔ ∀ ψ, ψ ∈ φs → ¬ sat v tr i ψ := by
  cases φs with
  | nil =>
    -- `noneOf []` is `true`, and the list has no members (`List.not_mem_nil`).
    simp only [noneOf, sat]
    constructor
    · intro _ ψ hψ
      exact absurd hψ List.not_mem_nil
    · intro _
      trivial
  | cons φ φs =>
    rw [noneOf, sat_not, anyOf_iff]
    constructor
    · intro h ψ hψ hs
      exact h ⟨ψ, hψ, hs⟩
    · intro h ⟨ψ, hψ, hs⟩
      exact h ψ hψ hs

/-- One round of the loop of `all_of`: the new `result` holds iff the old `result` and the
new formula `f` both hold. The two branches of the `if` differ only when the old result is
`true`, and then leaving it out changes nothing. -/
theorem allOf_step [DecidableEq A] (i : Nat) (r f : Formula A) :
    sat v tr i (if r = .const true then f else .and r f) ↔ sat v tr i r ∧ sat v tr i f := by
  by_cases h : r = .const true
  · -- The result so far is the constant `true`: it holds, so only `f` matters.
    rw [h]
    simp only [↓reduceIte, sat, true_and]
  · -- Otherwise the `if` takes the `else` branch, a conjunction.
    simp only [h, ↓reduceIte, sat_and]

/-- The loop of `all_of` started from any formula `r` in place of `Const(True)`: the result
holds iff `r` and every formula of the list hold. -/
theorem allOf_foldl [DecidableEq A] (i : Nat) (φs : List (Formula A)) (r : Formula A) :
    sat v tr i (φs.foldl (fun result f => if result = .const true then f else .and result f) r)
      ↔ sat v tr i r ∧ ∀ ψ, ψ ∈ φs → sat v tr i ψ := by
  induction φs generalizing r with
  | nil =>
    simp only [List.foldl_nil]
    constructor
    · intro h
      exact ⟨h, fun ψ hψ => absurd hψ List.not_mem_nil⟩
    · intro h
      exact h.1
  | cons χ φs ih =>
    rw [List.foldl_cons, ih, allOf_step]
    simp only [List.mem_cons]
    constructor
    · intro ⟨⟨hr, hχ⟩, hall⟩
      refine ⟨hr, ?_⟩
      intro ψ hψ
      cases hψ with
      | inl heq =>
        rw [heq]
        exact hχ
      | inr hin => exact hall ψ hin
    · intro ⟨hr, hall⟩
      exact ⟨⟨hr, hall χ (Or.inl rfl)⟩, fun ψ hin => hall ψ (Or.inr hin)⟩

/-- `allOf φs` holds iff every formula of the list holds. -/
theorem allOf_iff [DecidableEq A] (i : Nat) (φs : List (Formula A)) :
    sat v tr i (allOf φs) ↔ ∀ ψ, ψ ∈ φs → sat v tr i ψ := by
  rw [allOf, allOf_foldl]
  -- The start value `true` holds, so the first part of the conjunction can be dropped.
  simp only [sat, true_and]

/-! ## Response and "eventually" (end rules) -/

/-- `responseEnd trigger response` holds at `i` iff every position `j ≤ i`
where `trigger` holds has a position `k` *strictly after* it, `k ≤ i`, where `response` holds.

The direction from left to right is classical: from "there is no trigger without a later
response" it must produce a response position. -/
theorem responseEnd_iff (i : Nat) (trigger response : Formula A) :
    sat v tr i (responseEnd trigger response) ↔
      ∀ j, j ≤ i → sat v tr j trigger → ∃ k, j < k ∧ k ≤ i ∧ sat v tr k response := by
  simp only [responseEnd, sat]
  -- Goal: `(¬∃ j, j ≤ i ∧ sat v tr j trigger ∧ ∀ k, j < k → k ≤ i → ¬sat v tr k response) ↔ ...`
  constructor
  · intro h j hj ht
    -- Proof by contradiction: assume there is no such `k`, and derive `False`.
    apply Classical.byContradiction
    intro hno
    -- `h` is a negation, so `apply h` changes the goal `False` into the negated statement.
    apply h
    refine ⟨j, hj, ht, ?_⟩
    intro k hjk hki hr
    exact hno ⟨k, hjk, hki, hr⟩
  · intro h ⟨j, hj, ht, hall⟩
    obtain ⟨k, hjk, hki, hr⟩ := h j hj ht
    exact hall k hjk hki hr

/-- If `v` never makes the atoms `a` and `b` true on the same event, then the two
atoms never hold at the same position. -/
theorem atoms_exclusive (a b : A) (hex : ∀ e, ¬ (v a e = true ∧ v b e = true)) (j : Nat) :
    ¬ (sat v tr j (.atom a) ∧ sat v tr j (.atom b)) := by
  simp only [sat]
  intro ⟨⟨e, he, ha⟩, ⟨e', he', hb⟩⟩
  -- Both events are the event at position `j`, so they are equal.
  rw [he] at he'
  cases he'
  exact hex e ⟨ha, hb⟩

/-- If `trigger` and `response` never hold at the same position, then "strictly
after" in `responseEnd_iff` can be read as "at or after". -/
theorem responseEnd_iff_of_exclusive (i : Nat) (trigger response : Formula A)
    (hex : ∀ j, ¬ (sat v tr j trigger ∧ sat v tr j response)) :
    sat v tr i (responseEnd trigger response) ↔
      ∀ j, j ≤ i → sat v tr j trigger → ∃ k, j ≤ k ∧ k ≤ i ∧ sat v tr k response := by
  rw [responseEnd_iff]
  constructor
  · intro h j hj ht
    obtain ⟨k, hjk, hki, hr⟩ := h j hj ht
    exact ⟨k, by omega, hki, hr⟩
  · intro h j hj ht
    obtain ⟨k, hjk, hki, hr⟩ := h j hj ht
    -- `k = j` is impossible: `trigger` and `response` would both hold at `j`.
    by_cases hkj : k = j
    · rw [hkj] at hr
      exact absurd ⟨ht, hr⟩ (hex j)
    · exact ⟨k, by omega, hki, hr⟩

/-- `eventuallyEnd p` holds at `i` iff `p` holds at some position `j ≤ i`.
This is the definition of `sat` for `O`. -/
theorem eventuallyEnd_iff (i : Nat) (p : Formula A) :
    sat v tr i (eventuallyEnd p) ↔ ∃ j, j ≤ i ∧ sat v tr j p :=
  Iff.rfl

/-! ## At most `k` times -/

/-- The chain after `k` rounds holds at `i` iff `p` holds at `i` and at `k` or more positions
strictly before `i`. -/
theorem chain_iff (k i : Nat) (p : Formula A) :
    sat v tr i (chain p k) ↔ sat v tr i p ∧ k ≤ countBelow (fun j => sat v tr j p) i := by
  -- Induction on the number of rounds, for every position `i`.
  induction k generalizing i with
  | zero =>
    -- `chain p 0` is `p`, and `0 ≤ _` always holds.
    simp only [chain, Nat.zero_le, and_true]
  | succ k ih =>
    -- One round: `chain p (k + 1)` is `p ∧ Y O (chain p k)`. The law for `Y O` gives a
    -- position `j < i` where the shorter chain holds. `succ_le_countBelow_iff` says the same
    -- for the count. `simp only [ih]` uses the induction hypothesis at that position `j`.
    rw [chain, sat_and, yesterday_once_iff, succ_le_countBelow_iff]
    simp only [ih]

/-- `atMost k p` is false at `i` exactly when `p` holds at `i` and at `k` or
more positions strictly before `i`. -/
theorem atMost_iff (k i : Nat) (p : Formula A) :
    sat v tr i (atMost k p) ↔
      ¬ (sat v tr i p ∧ k ≤ countBelow (fun j => sat v tr j p) i) := by
  rw [atMost, sat_not, chain_iff]

/-- The same with the position `i` counted too: `atMost k p` holds at `i` iff, when
`p` holds at `i`, it holds at no more than `k` positions up to and including `i`. -/
theorem atMost_iff_count_le (k i : Nat) (p : Formula A) :
    sat v tr i (atMost k p) ↔
      (sat v tr i p → countBelow (fun j => sat v tr j p) (i + 1) ≤ k) := by
  rw [atMost_iff]
  constructor
  · intro h hp
    rw [countBelow_succ_of_pos _ i hp]
    -- If the count below `i` were `≥ k`, `h` would be contradicted.
    by_cases hk : k ≤ countBelow (fun j => sat v tr j p) i
    · exact absurd ⟨hp, hk⟩ h
    · omega
  · intro h ⟨hp, hk⟩
    have h1 := h hp
    rw [countBelow_succ_of_pos _ i hp] at h1
    omega

/-- `atMost k p` as an enforced step rule: it holds at every position up to `i` iff `p` holds
at no more than `k` positions up to and including `i`. -/
theorem atMost_all_iff (k i : Nat) (p : Formula A) :
    (∀ j, j ≤ i → sat v tr j (atMost k p)) ↔ countBelow (fun j => sat v tr j p) (i + 1) ≤ k := by
  constructor
  · intro h
    -- By contradiction: if the count is `≥ k + 1`, `succ_le_countBelow_iff` gives a position
    -- `j ≤ i` where `p` holds with `k` positions before it, and the rule is false there.
    apply Classical.byContradiction
    intro hgt
    have hk : k + 1 ≤ countBelow (fun j => sat v tr j p) (i + 1) := by omega
    obtain ⟨j, hj, hp, hcount⟩ := (succ_le_countBelow_iff _ k (i + 1)).mp hk
    exact (atMost_iff v tr k j p).mp (h j (by omega)) ⟨hp, hcount⟩
  · intro h j hj
    rw [atMost_iff]
    intro ⟨hp, hk⟩
    -- `p` holds at `j` and at `k` positions before it: the count up to `j` is `≥ k + 1`,
    -- and the count up to `i` is not smaller.
    have h1 := countBelow_succ_of_pos (fun j => sat v tr j p) j hp
    have h2 := countBelow_mono (fun j => sat v tr j p) (show j + 1 ≤ i + 1 by omega)
    omega

/-! ## The two E2 formulas -/

/-- `paid pay req reqBill` holds at `i` iff `pay` holds at `i`, and there is a
position `m` strictly before `i` where `reqBill` holds, with no `req` strictly between `m`
and `i`. -/
theorem paid_iff (i : Nat) (pay req reqBill : A) :
    sat v tr i (paid pay req reqBill) ↔
      sat v tr i (.atom pay) ∧
        ∃ m, m < i ∧ sat v tr m (.atom reqBill) ∧
          ∀ k, m < k → k < i → ¬ sat v tr k (.atom req) := by
  rw [paid, sat_and, yesterday_since_iff]
  -- The two sides differ only in `sat v tr k (.not (.atom req))` against
  -- `¬ sat v tr k (.atom req)`, which are the same by the definition of `sat`.
  exact Iff.rfl

/-- If the atom `reqBill` implies the atom `req` on every event, then in `paid_iff` the
position `m` is the *last* position before `i` where `req` holds: `req` holds at `m` and
nowhere between `m` and `i`. So `paid` says: the last payment request before `i` was for this
bill. -/
theorem paid_iff_last (i : Nat) (pay req reqBill : A)
    (himp : ∀ e, v reqBill e = true → v req e = true) :
    sat v tr i (paid pay req reqBill) ↔
      sat v tr i (.atom pay) ∧
        ∃ m, m < i ∧ sat v tr m (.atom req) ∧ sat v tr m (.atom reqBill) ∧
          ∀ k, m < k → k < i → ¬ sat v tr k (.atom req) := by
  rw [paid_iff]
  constructor
  · intro ⟨hpay, m, hm, hbill, hno⟩
    -- From `reqBill` at `m` to `req` at `m`: the same event, and `himp`.
    have hreq : sat v tr m (.atom req) := by
      obtain ⟨e, he, hv⟩ := hbill
      exact ⟨e, he, himp e hv⟩
    exact ⟨hpay, m, hm, hreq, hbill, hno⟩
  · intro ⟨hpay, m, hm, _, hbill, hno⟩
    exact ⟨hpay, m, hm, hbill, hno⟩

/-- If `P` holds at some position `≤ m`, then there is a last such position `l`: `P l` holds
and `P` holds nowhere after `l` up to `m`. Classical (a case split on `P (m + 1)`). -/
theorem exists_last (P : Nat → Prop) (m : Nat) (h : ∃ r, r ≤ m ∧ P r) :
    ∃ l, l ≤ m ∧ P l ∧ ∀ k, l < k → k ≤ m → ¬ P k := by
  induction m with
  | zero =>
    obtain ⟨r, hr, hP⟩ := h
    have hr0 : r = 0 := by omega
    rw [hr0] at hP
    refine ⟨0, Nat.le_refl 0, hP, ?_⟩
    intro k h1 h2
    omega
  | succ m ih =>
    by_cases hm : P (m + 1)
    · -- The last position is `m + 1` itself.
      refine ⟨m + 1, Nat.le_refl _, hm, ?_⟩
      intro k h1 h2
      omega
    · -- `P` fails at `m + 1`, so the given position is `≤ m`; use the induction hypothesis.
      obtain ⟨r, hr, hP⟩ := h
      have hr' : r ≤ m := by
        by_cases hrm : r = m + 1
        · rw [hrm] at hP
          exact absurd hP hm
        · omega
      obtain ⟨l, hl, hPl, hall⟩ := ih ⟨r, hr', hP⟩
      refine ⟨l, by omega, hPl, ?_⟩
      intro k h1 h2
      by_cases hkm : k = m + 1
      · rw [hkm]
        exact hm
      · exact hall k h1 (by omega)

/-- `checkRequestBeforePay pay req chk` holds at `i` iff: if `pay` holds at `i`, then there
is a position `m` strictly before `i` where `chk` holds, `req` holds at some position `≤ m`,
and `req` holds nowhere strictly between `m` and `i`. -/
theorem checkRequestBeforePay_iff (i : Nat) (pay req chk : A) :
    sat v tr i (checkRequestBeforePay pay req chk) ↔
      (sat v tr i (.atom pay) →
        ∃ m, m < i ∧ sat v tr m (.atom chk) ∧ (∃ r, r ≤ m ∧ sat v tr r (.atom req)) ∧
          ∀ k, m < k → k < i → ¬ sat v tr k (.atom req)) := by
  rw [checkRequestBeforePay, sat_imp, yesterday_since_iff]
  -- What is left differs only by the definition of `sat` for `∧`, `O` and `¬`, and by the
  -- grouping of `∧`.
  simp only [sat_and, sat_not, and_assoc]
  exact Iff.rfl

/-- If `v` never makes `chk` and `req` true on the same event, the rule says what its text
says: when `pay` holds at `i`, there is a last request position `l` before `i` (no `req`
between `l` and `i`) and a check position `m` strictly between `l` and `i`. -/
theorem checkRequestBeforePay_iff_last (i : Nat) (pay req chk : A)
    (hex : ∀ e, ¬ (v chk e = true ∧ v req e = true)) :
    sat v tr i (checkRequestBeforePay pay req chk) ↔
      (sat v tr i (.atom pay) →
        ∃ l m, l < m ∧ m < i ∧ sat v tr l (.atom req) ∧ sat v tr m (.atom chk) ∧
          ∀ k, l < k → k < i → ¬ sat v tr k (.atom req)) := by
  rw [checkRequestBeforePay_iff]
  constructor
  · intro h hpay
    obtain ⟨m, hm, hchk, hreq, hno⟩ := h hpay
    -- The last request at or before `m`.
    obtain ⟨l, hl, hreql, hlast⟩ := exists_last (fun r => sat v tr r (.atom req)) m hreq
    -- It is not `m` itself, because `chk` holds at `m`.
    have hlm : l ≠ m := by
      intro heq
      rw [heq] at hreql
      exact atoms_exclusive v tr chk req hex m ⟨hchk, hreql⟩
    refine ⟨l, m, by omega, hm, hreql, hchk, ?_⟩
    -- No request between `l` and `i`: up to `m` by `hlast`, after `m` by `hno`.
    intro k hlk hki
    by_cases hkm : k ≤ m
    · exact hlast k hlk hkm
    · exact hno k (by omega) hki
  · intro h hpay
    obtain ⟨l, m, hlm, hm, hreql, hchk, hno⟩ := h hpay
    refine ⟨m, hm, hchk, ⟨l, by omega, hreql⟩, ?_⟩
    intro k hmk hki
    exact hno k (by omega) hki

/-! ## What the characterisations give for the monitor (with T1) -/

/-- In the trace `tr ++ [e]`, an atom holds at the last position iff it holds
on the event `e`. -/
theorem sat_atom_last (e : E) (a : A) :
    sat v (tr ++ [e]) tr.length (.atom a) ↔ v a e = true := by
  -- The event at position `tr.length` of `tr ++ [e]` is `e`.
  have hlast : (tr ++ [e])[tr.length]? = some e := by simp
  simp only [sat, hlast]
  constructor
  · intro ⟨e', he', hv⟩
    cases he'
    exact hv
  · intro hv
    exact ⟨e, rfl, hv⟩

/-- An atom holds at some position before the end of `tr ++ [e]` iff it holds on
some event of `tr`. -/
theorem exists_sat_atom_before (e : E) (b : A) :
    (∃ j, j < tr.length ∧ sat v (tr ++ [e]) j (.atom b)) ↔ ∃ e', e' ∈ tr ∧ v b e' = true := by
  constructor
  · intro ⟨j, hj, h⟩
    -- Position `j` exists in `tr`, so the value there does not depend on `e` (`sat_append`).
    rw [sat_append v tr [e] (.atom b) j hj] at h
    obtain ⟨e', he', hv⟩ := h
    -- `List.mem_of_getElem? : l[i]? = some a → a ∈ l`
    exact ⟨e', List.mem_of_getElem? he', hv⟩
  · intro ⟨e', hmem, hv⟩
    -- `List.getElem?_of_mem : a ∈ l → ∃ i, l[i]? = some a`
    obtain ⟨j, hj⟩ := List.getElem?_of_mem hmem
    -- A position with an event is a position of the list.
    have hjlt : j < tr.length := by
      apply Classical.byContradiction
      intro hge
      rw [List.getElem?_eq_none (by omega)] at hj
      cases hj
    refine ⟨j, hjlt, ?_⟩
    rw [sat_append v tr [e] (.atom b) j hjlt]
    exact ⟨e', hj, hv⟩

/-- T1 with `precedence_iff`: after the events `tr`, the monitor accepts a
proposed event `e` for the rule `precedence a b` (two atoms) iff: if `e` is a trigger call,
then some event of `tr` is a required call. The right side speaks only about events. -/
theorem precedence_monitor (e : E) (a b : A) :
    check v (run v tr) e (precedence (.atom a) (.atom b)) = true ↔
      (v a e = true → ∃ e', e' ∈ tr ∧ v b e' = true) := by
  -- T1 (`check_after_run`): the monitor's answer is `sat` at the position of `e`.
  -- `precedence_iff`: what the formula means there. The last two rewrites turn the statements
  -- about positions into statements about events.
  rw [check_after_run, precedence_iff, sat_atom_last, exists_sat_atom_before]

/-- T1 with `responseEnd_iff`: at the end of the non-empty trace `tr ++ [e]`, the
monitor's value of an end rule `responseEnd trigger response` is true iff every trigger
position has a response position strictly after it. -/
theorem responseEnd_final (e : E) (trigger response : Formula A) :
    finalValue (run v (tr ++ [e])) (responseEnd trigger response) = true ↔
      ∀ j, j ≤ tr.length → sat v (tr ++ [e]) j trigger →
        ∃ k, j < k ∧ k ≤ tr.length ∧ sat v (tr ++ [e]) k response := by
  rw [run_correct, responseEnd_iff]

/-- T1 with `absenceAfter_iff`: after the events `tr`, the monitor accepts a proposed
event `e` for the rule `absenceAfter a b` (two atoms) iff: if `e` is a trigger call, then no
event of `tr` is a call of the kind `b`. -/
theorem absenceAfter_monitor (e : E) (a b : A) :
    check v (run v tr) e (absenceAfter (.atom a) (.atom b)) = true ↔
      (v a e = true → ∀ e', e' ∈ tr → ¬ v b e' = true) := by
  rw [check_after_run, absenceAfter_iff, sat_atom_last]
  constructor
  · intro h ha e' hmem hv
    -- An event of `tr` with `b` gives a position before the end where `b` holds.
    obtain ⟨j, hj, hs⟩ := (exists_sat_atom_before v tr e b).mpr ⟨e', hmem, hv⟩
    exact h ha j hj hs
  · intro h ha j hj hs
    obtain ⟨e', hmem, hv⟩ := (exists_sat_atom_before v tr e b).mp ⟨j, hj, hs⟩
    exact h ha e' hmem hv

end LtlShield
