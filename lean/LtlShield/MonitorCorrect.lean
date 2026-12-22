import LtlShield.Laws
import LtlShield.Monitor

/-!
# Correctness of the monitor: theorem T1 (step M2)

T1 (`run_correct`): after any non-empty trace, the value that the monitor gives to a formula
is its value under `sat` at the last position. The proof goes bottom-up:

1. `check_first`, `check_next`: one event. If the state describes the position before (or
   there is none), `check` gives the values at the new position. Induction on the formula,
   one expansion law (`Laws.lean`) per temporal case.
2. `Describes`, `check_correct`, `describes_step`: the same, said with a trace that grows by
   one event at the end.
3. `describes_foldl`, `describes_run`: induction on the list of events.
4. `check_after_run`, `run_correct`: the theorems in their final form.
-/

namespace LtlShield

variable {A E : Type} (v : A → E → Bool)

/-! ## One event -/

/-- The first event: with no state before it,
`check` gives the value at position 0 of any trace whose first event is `e`. -/
theorem check_first (tr : List E) (e : E) (h : tr[0]? = some e) (φ : Formula A) :
    check v none e φ = true ↔ sat v tr 0 φ := by
  -- One case per constructor of `Formula`, as in `sat_append`.
  induction φ with
  | const b =>
    -- Both sides unfold to `b = true`.
    simp only [check, sat]
  | atom a =>
    simp only [check, sat]
    -- Goal: `v a e = true ↔ ∃ e', tr[0]? = some e' ∧ v a e' = true`.
    constructor
    · intro hv
      exact ⟨e, h, hv⟩
    · intro ⟨e', he', hv⟩
      -- `he' : tr[0]? = some e'` becomes `some e = some e'`.
      rw [h] at he'
      -- `cases` on an equation of two constructor values: `e'` is replaced by `e`.
      cases he'
      exact hv
  | not φ ih =>
    simp only [check, sat]
    -- Goal: `(!check v none e φ) = true ↔ ¬sat v tr 0 φ`. Rewrite `sat` back into `check`
    -- with the induction hypothesis `ih : check v none e φ = true ↔ sat v tr 0 φ`.
    rw [← ih]
    -- Goal: `(!check v none e φ) = true ↔ ¬check v none e φ = true`. Only the Boolean value
    -- of `check v none e φ` matters. `cases` tries both values; `decide` evaluates each of
    -- the two closed goals, such as `(!true) = true ↔ ¬true = true`.
    cases check v none e φ <;> decide
  | once φ ih =>
    -- Use the law for position 0 on the right side, then `ih`.
    rw [once_zero, ← ih]
    -- Unfold `check` on the left; the `match` on `none` is reduced at the same time.
    -- Goal: `(check v none e φ || false) = true ↔ check v none e φ = true`.
    simp only [check]
    cases check v none e φ <;> decide
  | and φ ψ ih1 ih2 =>
    simp only [check, sat]
    rw [← ih1, ← ih2]
    cases check v none e φ <;> cases check v none e ψ <;> decide
  | or φ ψ ih1 ih2 =>
    simp only [check, sat]
    rw [← ih1, ← ih2]
    cases check v none e φ <;> cases check v none e ψ <;> decide
  | imp φ ψ ih1 ih2 =>
    simp only [check, sat]
    rw [← ih1, ← ih2]
    cases check v none e φ <;> cases check v none e ψ <;> decide
  | yesterday φ _ =>
    -- Left side: `false = true`. Right side: false by `yesterday_zero`.
    simp only [check]
    constructor
    · intro hf
      cases hf
    · intro hs
      exact absurd hs (yesterday_zero v tr φ)
  | historically φ ih =>
    rw [historically_zero, ← ih]
    simp only [check]
    cases check v none e φ <;> decide
  | since φ ψ ih1 ih2 =>
    rw [since_zero, ← ih2]
    simp only [check]
    cases check v none e φ <;> cases check v none e ψ <;> decide

/-- A later event: if `p` gives the values at
position `n`, then `check` with the state `some p` gives the values at position `n + 1`. -/
theorem check_next (tr : List E) (n : Nat) (e : E) (h : tr[n + 1]? = some e)
    (p : Formula A → Bool) (hp : ∀ χ, p χ = true ↔ sat v tr n χ) (φ : Formula A) :
    check v (some p) e φ = true ↔ sat v tr (n + 1) φ := by
  induction φ with
  | const b =>
    simp only [check, sat]
  | atom a =>
    -- As in `check_first`.
    simp only [check, sat]
    constructor
    · intro hv
      exact ⟨e, h, hv⟩
    · intro ⟨e', he', hv⟩
      rw [h] at he'
      cases he'
      exact hv
  | not φ ih =>
    simp only [check, sat]
    rw [← ih]
    cases check v (some p) e φ <;> decide
  | yesterday φ _ =>
    -- The law turns the right side into `sat v tr n φ`; `hp φ` turns that into `p φ = true`.
    rw [yesterday_succ, ← hp]
    -- `check` on `.yesterday φ` with state `some p` is `p φ`; the two sides are now equal.
    simp only [check]
  | once φ ih =>
    -- Right side after the three rewrites: `check v (some p) e φ = true ∨ p (.once φ) = true`.
    rw [once_succ, ← hp, ← ih]
    simp only [check]
    -- Two Boolean values matter here, so two case splits: four closed goals.
    cases check v (some p) e φ <;> cases p (.once φ) <;> decide
  | and φ ψ ih1 ih2 =>
    simp only [check, sat]
    rw [← ih1, ← ih2]
    cases check v (some p) e φ <;> cases check v (some p) e ψ <;> decide
  | or φ ψ ih1 ih2 =>
    simp only [check, sat]
    rw [← ih1, ← ih2]
    cases check v (some p) e φ <;> cases check v (some p) e ψ <;> decide
  | imp φ ψ ih1 ih2 =>
    simp only [check, sat]
    rw [← ih1, ← ih2]
    cases check v (some p) e φ <;> cases check v (some p) e ψ <;> decide
  | historically φ ih =>
    rw [historically_succ, ← hp, ← ih]
    simp only [check]
    cases check v (some p) e φ <;> cases p (.historically φ) <;> decide
  | since φ ψ ih1 ih2 =>
    rw [since_succ, ← hp, ← ih1, ← ih2]
    simp only [check]
    cases check v (some p) e φ <;> cases check v (some p) e ψ <;>
      cases p (.since φ ψ) <;> decide

/-! ## A trace that grows by one event -/

/-- `Describes v tr s`: the state `s` is the right state for the trace `tr`.
For the empty trace this is the state `none`. For a trace with `n + 1` events it is a state
`some p` where `p` gives the value under `sat` of every formula at the last position `n`.

This is a tool for the proof (the invariant of the induction), not a model of Python code.
T1 below does not mention it. -/
def Describes (tr : List E) : State A → Prop
  | none => tr = []
  | some p => ∃ n, tr.length = n + 1 ∧ ∀ φ, p φ = true ↔ sat v tr n φ

/-- If `s` describes `tr`, then `check` with the state `s` gives the values at the
position of a new event `e` appended to `tr`. -/
theorem check_correct {tr : List E} {s : State A} (h : Describes v tr s) (e : E)
    (φ : Formula A) : check v s e φ = true ↔ sat v (tr ++ [e]) tr.length φ := by
  cases s with
  | none =>
    -- `h` says `tr = []`: the event `e` is the first one.
    simp only [Describes] at h
    rw [h]
    exact check_first v [e] e rfl φ
  | some p =>
    -- `p` gives the values at the last position `n` of `tr`; `e` is at position `n + 1`.
    obtain ⟨n, hlen, hp⟩ := h
    rw [hlen]
    have he : (tr ++ [e])[n + 1]? = some e := by
      rw [← hlen]
      simp
    -- `p` also gives the values at `n` in the longer trace (`sat_append`).
    have hp' : ∀ χ, p χ = true ↔ sat v (tr ++ [e]) n χ := by
      intro χ
      rw [hp χ, sat_append v tr [e] χ n (by omega)]
    exact check_next v (tr ++ [e]) n e he p hp' φ

/-- Executing an event keeps the invariant: if `s` describes `tr`, then the next
state describes `tr ++ [e]`. -/
theorem describes_step {tr : List E} {s : State A} (h : Describes v tr s) (e : E) :
    Describes v (tr ++ [e]) (step v s e) := by
  -- The new state is `some (check v s e)`; the last position of `tr ++ [e]` is `tr.length`.
  refine ⟨tr.length, ?_, ?_⟩
  · simp
  · intro φ
    exact check_correct v h e φ

/-! ## Induction on the list of events -/

/-- If `s` describes the events `pre` executed so far, then
after the further events `tr` the state describes `pre ++ tr`.

The statement holds for every `pre` and `s`, not only for `[]` and `none`. This is needed: the
induction hypothesis is used with `pre ++ [a]` in place of `pre`. -/
theorem describes_foldl (tr : List E) :
    ∀ (pre : List E) (s : State A), Describes v pre s →
      Describes v (pre ++ tr) (tr.foldl (step v) s) := by
  induction tr with
  | nil =>
    intro pre s h
    -- `pre ++ [] = pre`, and a fold over no events returns the start state.
    simp only [List.append_nil, List.foldl_nil]
    exact h
  | cons a tr ih =>
    intro pre s h
    -- The induction hypothesis with `pre ++ [a]` and the state after `a`.
    have h2 := ih (pre ++ [a]) (step v s a) (describes_step v h a)
    -- A fold over `a :: tr` executes `a` first; `(pre ++ [a]) ++ tr` is `pre ++ a :: tr`.
    simp only [List.foldl_cons]
    rw [List.append_assoc, List.singleton_append] at h2
    exact h2

/-- The state after `run` describes the trace. This is `describes_foldl` with
`pre = []` and `s = none`. (`(A := A)` tells Lean the type of atoms, which nothing in the
statement fixes otherwise.) -/
theorem describes_run (tr : List E) : Describes (A := A) v tr (run v tr) := by
  -- `rfl` proves `Describes v [] none`, which unfolds to `[] = []`.
  have h := describes_foldl v tr [] none rfl
  rw [List.nil_append] at h
  exact h

/-! ## Theorem T1 -/

/-- Running `tr ++ [e]` is running `tr` and then executing `e`. -/
theorem run_snoc (tr : List E) (e : E) :
    run (A := A) v (tr ++ [e]) = step v (run v tr) e := by
  simp only [run, List.foldl_append, List.foldl_cons, List.foldl_nil]

/-- After the events `tr`, the monitor's check of a proposed event `e` gives,
for every formula, its value at the position of `e` in `tr ++ [e]`. The shield (step M3) asks
exactly this before a call runs. -/
theorem check_after_run (tr : List E) (e : E) (φ : Formula A) :
    check v (run v tr) e φ = true ↔ sat v (tr ++ [e]) tr.length φ :=
  check_correct v (describes_run v tr) e φ

/-- THEOREM T1. After any non-empty trace `tr ++ [e]`, the monitor's value of every
formula `φ` is its value under `sat` at the last position, `tr.length`. -/
theorem run_correct (tr : List E) (e : E) (φ : Formula A) :
    finalValue (run v (tr ++ [e])) φ = true ↔ sat v (tr ++ [e]) tr.length φ := by
  rw [run_snoc]
  simp only [step, finalValue]
  exact check_after_run v tr e φ

/-- On the empty trace, the monitor uses the convention `emptyValue`. -/
theorem run_nil (φ : Formula A) : finalValue (run v ([] : List E)) φ = emptyValue φ := by
  rfl

end LtlShield
