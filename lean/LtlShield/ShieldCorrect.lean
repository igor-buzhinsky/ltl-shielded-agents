import LtlShield.ShieldSteps
import LtlShield.Count
import LtlShield.PatternsCorrect

/-!
# Correctness of the shield protocol: theorems T2-T5 (step M3)

All theorems here are about a *run* (`runCalls` in `Shield.lean`): a list of calls made
through a fresh shield. `execTrace v spec mode calls` is the executed trace of the run,
`shieldAfter v spec mode calls` is the shield at its end, and `answer v spec mode calls e` is
the shield's answer to a call `e` proposed after the run.

* **T3** `answer_false_iff`: a proposed call is blocked iff the mode blocks and some step rule
  is false at the position of the call, when it is appended to the executed trace.
* **T2** `step_rules_hold`: if the mode blocks, every step rule holds at every position of the
  executed trace.
* **T4** `execTrace_blocked`, `shieldAfter_blocked`, `shieldAfter_raised` (these three in
  `ShieldSteps.lean`) and `execTrace_of_raised`: what a blocked or failed call changes.
  `answer_congr`, `execTrace_append_congr`: the answers and the rest of the run depend only on
  the executed trace.
* **T5** `executedViolations_eq`: the counter `executedViolations` is the number of positions
  of the executed trace where some step rule is false. It holds in every mode.

T2, T3 and T5 are stated with `sat` on the executed trace. The monitor state does not appear
in them. It appears in the proofs, through the invariant `monitor_after`.

Then: the records and the other counters, `end_violations`, `step_violations`, and examples
that combine T3 with a characterisation of `PatternsCorrect.lean`.
-/

namespace LtlShield

variable {A E : Type} (v : A → E → Bool) (spec : Spec A E) (mode : Mode)

/-! ## The invariant of a run -/

/-- The invariant of a run: the monitor state of the shield is the state that
`run` of `Monitor.lean` computes for the executed trace. With it, T1 applies to the shield. -/
theorem monitor_after (calls : List (Call E)) :
    (shieldAfter v spec mode calls).monitor = run v (execTrace v spec mode calls) := by
  -- Induction on the run, from the right (`snoc_induction`).
  induction calls using snoc_induction with
  | h0 =>
    -- No calls: the shield is `Shield.init` with the monitor state `none`, the trace is `[]`,
    -- and `run v []` computes to `none`.
    rfl
  | hs calls c ih =>
    -- `ih` is the statement for `calls`. One more call `c`: three things can happen to it.
    cases h : answer v spec mode calls c.event
    · -- Blocked: neither the monitor nor the trace changes.
      rw [shieldAfter_blocked v spec mode calls c h, execTrace_blocked v spec mode calls c h]
      exact ih
    · cases ho : c.outcome with
      | raised =>
        -- Accepted, raised an error: again neither changes.
        rw [shieldAfter_raised v spec mode calls c h ho, execTrace_raised v spec mode calls c h ho]
        exact ih
      | ran changed =>
        -- Accepted and ran: the monitor makes one step, the trace grows by the event.
        -- `run_snoc` says that `run` of the longer trace is one step after `run` of the
        -- shorter one. After `← ih` both sides are the same term, and `rw` closes the goal.
        rw [shieldAfter_ran v spec mode calls c changed h ho,
          execTrace_ran v spec mode calls c changed h ho, run_snoc, ← ih]

/-- After a run there is no pending call. -/
theorem pending_after (calls : List (Call E)) :
    (shieldAfter v spec mode calls).pending = none := by
  induction calls using snoc_induction with
  | h0 => rfl
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · rw [shieldAfter_blocked v spec mode calls c h]
      exact ih
    · cases ho : c.outcome with
      | raised => rw [shieldAfter_raised v spec mode calls c h ho]
      | ran changed => rw [shieldAfter_ran v spec mode calls c changed h ho]

/-! ## Theorem T3 -/

/-- THEOREM T3. After a run, a proposed call `e` is blocked iff the mode
blocks and some step rule is false at the position of `e` in the executed trace with `e`
appended. -/
theorem answer_false_iff (calls : List (Call E)) (e : E) :
    answer v spec mode calls e = false ↔
      mode.blocks = true ∧
        ∃ r, r ∈ spec.stepRules ∧
          ¬ sat v (execTrace v spec mode calls ++ [e]) (execTrace v spec mode calls).length
            r.formula := by
  -- `answer` is the first part of what `propose` returns. `propose_fst_false_iff` says when
  -- it is `false`, in terms of the monitor state. The invariant replaces the monitor state
  -- by `run v (execTrace ...)`, and `violated_ne_nil_iff` (T1) gives the statement with `sat`.
  rw [answer, Shield.propose_fst_false_iff, monitor_after, violated_ne_nil_iff]
  -- The two sides differ in the order of the two parts.
  exact And.comm

/-- T3, said for an allowed call: `e` may run iff, when the mode blocks, every step rule holds
at the position of `e` in the executed trace with `e` appended. -/
theorem answer_true_iff (calls : List (Call E)) (e : E) :
    answer v spec mode calls e = true ↔
      (mode.blocks = true →
        ∀ r, r ∈ spec.stepRules →
          sat v (execTrace v spec mode calls ++ [e]) (execTrace v spec mode calls).length
            r.formula) := by
  constructor
  · intro h hm r hr
    apply Classical.byContradiction
    intro hs
    have hf := (answer_false_iff v spec mode calls e).mpr ⟨hm, r, hr, hs⟩
    rw [h] at hf
    exact Bool.noConfusion hf
  · intro h
    cases ha : answer v spec mode calls e
    · obtain ⟨hm, r, hr, hs⟩ := (answer_false_iff v spec mode calls e).mp ha
      exact absurd (h hm r hr) hs
    · rfl

/-! ## Theorem T2 -/

/-- THEOREM T2. If the mode blocks, every step rule holds at every position of
the executed trace of every run. -/
theorem step_rules_hold (hon : mode.blocks = true) (calls : List (Call E)) :
    ∀ i, i < (execTrace v spec mode calls).length →
      ∀ r, r ∈ spec.stepRules → sat v (execTrace v spec mode calls) i r.formula := by
  induction calls using snoc_induction with
  | h0 =>
    -- The empty trace has no position.
    intro i hi
    exact absurd hi (Nat.not_lt_zero i)
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · -- Blocked: the trace is the old one.
      rw [execTrace_blocked v spec mode calls c h]
      exact ih
    · cases ho : c.outcome with
      | raised =>
        rw [execTrace_raised v spec mode calls c h ho]
        exact ih
      | ran changed =>
        -- The trace is the old one with `c.event` at the end.
        rw [execTrace_ran v spec mode calls c changed h ho]
        intro i hi r hr
        rw [List.length_append, List.length_singleton] at hi
        by_cases hlt : i < (execTrace v spec mode calls).length
        · -- An old position: the new event does not change the value there (`sat_append`),
          -- and the induction hypothesis gives it.
          rw [sat_append v _ [c.event] r.formula i hlt]
          exact ih i hlt r hr
        · -- The new position: the shield allowed the call, so by T3 every step rule holds.
          have heq : i = (execTrace v spec mode calls).length := by omega
          rw [heq]
          exact (answer_true_iff v spec mode calls c.event).mp h hon r hr

/-! ## Theorem T4 on runs: only the executed trace matters -/

/-- The shield's answer depends only on the executed trace: two runs with the
same executed trace give the same answer to every proposed call. -/
theorem answer_congr (calls₁ calls₂ : List (Call E)) (e : E)
    (h : execTrace v spec mode calls₁ = execTrace v spec mode calls₂) :
    answer v spec mode calls₁ e = answer v spec mode calls₂ e := by
  -- Two cases, by the answer after the second run. In each case, T3 turns both sides into
  -- statements about the executed traces, and these are equal by `h`.
  cases h2 : answer v spec mode calls₂ e
  · rw [answer_false_iff] at h2 ⊢
    rw [h]
    exact h2
  · rw [answer_true_iff] at h2 ⊢
    rw [h]
    exact h2

/-- THEOREM T4, a failed call in a run, part 1: a call whose tool raises an error leaves the
executed trace as it is, whether the shield allowed it or not. -/
theorem execTrace_of_raised (calls : List (Call E)) (c : Call E) (ho : c.outcome = .raised) :
    execTrace v spec mode (calls ++ [c]) = execTrace v spec mode calls := by
  cases h : answer v spec mode calls c.event
  · exact execTrace_blocked v spec mode calls c h
  · exact execTrace_raised v spec mode calls c h ho

/-- "The same call issued again is blocked again": if the shield blocks the call `c`
after a run, then it blocks the same event again right after that. -/
theorem blocked_again (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = false) :
    answer v spec mode (calls ++ [c]) c.event = false := by
  rw [answer_congr v spec mode (calls ++ [c]) calls c.event
    (execTrace_blocked v spec mode calls c h)]
  exact h

/-- The rest of a run depends only on the executed trace so far: if two runs have the same
executed trace, they still have the same executed trace after the same further calls. -/
theorem execTrace_append_congr (calls₁ calls₂ rest : List (Call E))
    (h : execTrace v spec mode calls₁ = execTrace v spec mode calls₂) :
    execTrace v spec mode (calls₁ ++ rest) = execTrace v spec mode (calls₂ ++ rest) := by
  induction rest using snoc_induction with
  | h0 =>
    rw [List.append_nil, List.append_nil]
    exact h
  | hs rest c ih =>
    rw [← List.append_assoc, ← List.append_assoc]
    -- The next call gets the same answer in both runs.
    have ha := answer_congr v spec mode (calls₁ ++ rest) (calls₂ ++ rest) c.event ih
    cases h2 : answer v spec mode (calls₂ ++ rest) c.event
    · rw [h2] at ha
      rw [execTrace_blocked v spec mode _ c ha, execTrace_blocked v spec mode _ c h2]
      exact ih
    · rw [h2] at ha
      cases ho : c.outcome with
      | raised =>
        rw [execTrace_raised v spec mode _ c ha ho, execTrace_raised v spec mode _ c h2 ho]
        exact ih
      | ran changed =>
        rw [execTrace_ran v spec mode _ c changed ha ho,
          execTrace_ran v spec mode _ c changed h2 ho, ih]

/-- A blocked call has no effect on what is executed later: the run with the blocked call `c`
and the run without it have the same executed trace, whatever calls follow. -/
theorem execTrace_skip_blocked (calls rest : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = false) :
    execTrace v spec mode (calls ++ [c] ++ rest) = execTrace v spec mode (calls ++ rest) :=
  execTrace_append_congr v spec mode (calls ++ [c]) calls rest
    (execTrace_blocked v spec mode calls c h)

/-- A failed call has no effect on what is executed later: the run with the call `c` whose
tool raises an error and the run without it have the same executed trace, whatever calls
follow. In particular, a failed call cannot satisfy a precedence rule for a later call. -/
theorem execTrace_skip_raised (calls rest : List (Call E)) (c : Call E)
    (ho : c.outcome = .raised) :
    execTrace v spec mode (calls ++ [c] ++ rest) = execTrace v spec mode (calls ++ rest) :=
  execTrace_append_congr v spec mode (calls ++ [c]) calls rest
    (execTrace_of_raised v spec mode calls c ho)

/-! ## Theorem T5 -/

/-- If two properties agree at every position below `n`, their counts below `n` are equal. -/
theorem countBelow_congr (P Q : Nat → Prop) (n : Nat) (h : ∀ j, j < n → (P j ↔ Q j)) :
    countBelow P n = countBelow Q n := by
  induction n with
  | zero => rfl
  | succ n ih =>
    have ih' := ih (fun j hj => h j (by omega))
    by_cases hP : P n
    · rw [countBelow_succ_of_pos P n hP, countBelow_succ_of_pos Q n ((h n (by omega)).mp hP), ih']
    · have hQ : ¬ Q n := fun hq => hP ((h n (by omega)).mpr hq)
      rw [countBelow_succ_of_neg P n hP, countBelow_succ_of_neg Q n hQ, ih']

/-- If a property holds at no position below `n`, its count below `n` is zero. -/
theorem countBelow_eq_zero (P : Nat → Prop) (n : Nat) (h : ∀ j, j < n → ¬ P j) :
    countBelow P n = 0 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    rw [countBelow_succ_of_neg P n (h n (by omega))]
    exact ih (fun j hj => h j (by omega))

/-- THEOREM T5. After a run, the counter `executedViolations` is the number of positions of
the executed trace at which some step rule is false. A position counts once, also when
several rules are false there. The theorem holds in every mode; "shield off" is the mode in
which the number can be positive (`executedViolations_on`). -/
theorem executedViolations_eq (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.executedViolations =
      countBelow
        (fun i => ∃ r, r ∈ spec.stepRules ∧ ¬ sat v (execTrace v spec mode calls) i r.formula)
        (execTrace v spec mode calls).length := by
  induction calls using snoc_induction with
  | h0 => rfl
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · rw [shieldAfter_blocked v spec mode calls c h, execTrace_blocked v spec mode calls c h]
      exact ih
    · cases ho : c.outcome with
      | raised =>
        rw [shieldAfter_raised v spec mode calls c h ho, execTrace_raised v spec mode calls c h ho]
        exact ih
      | ran changed =>
        rw [shieldAfter_ran v spec mode calls c changed h ho,
          execTrace_ran v spec mode calls c changed h ho, List.length_append,
          List.length_singleton]
        -- Below the new position, the count on the new trace is the count on the old trace,
        -- because the two traces agree there (`sat_append`).
        have hold : countBelow (fun i => ∃ r, r ∈ spec.stepRules ∧
              ¬ sat v (execTrace v spec mode calls ++ [c.event]) i r.formula)
              (execTrace v spec mode calls).length =
            countBelow (fun i => ∃ r, r ∈ spec.stepRules ∧
              ¬ sat v (execTrace v spec mode calls) i r.formula)
              (execTrace v spec mode calls).length := by
          apply countBelow_congr
          intro j hj
          constructor
          · intro ⟨r, hr, hs⟩
            rw [sat_append v _ [c.event] r.formula j hj] at hs
            exact ⟨r, hr, hs⟩
          · intro ⟨r, hr, hs⟩
            rw [← sat_append v _ [c.event] r.formula j hj] at hs
            exact ⟨r, hr, hs⟩
        rw [monitor_after]
        -- The new position adds one to both sides exactly when the list `violated` of the
        -- call is not empty (`violated_ne_nil_iff`).
        by_cases hv : violated v spec (run v (execTrace v spec mode calls)) c.event = []
        · have hno : ¬ ∃ r, r ∈ spec.stepRules ∧
              ¬ sat v (execTrace v spec mode calls ++ [c.event])
                (execTrace v spec mode calls).length r.formula := by
            rw [← violated_ne_nil_iff]
            exact fun hne => hne hv
          rw [countBelow_succ_of_neg _ _ hno, hold, ← ih]
          simp only [hv, List.isEmpty_nil, ↓reduceIte]
        · have hyes := (violated_ne_nil_iff v spec _ c.event).mp hv
          rw [countBelow_succ_of_pos _ _ hyes, hold, ← ih]
          have hne : (violated v spec (run v (execTrace v spec mode calls)) c.event).isEmpty
              = false := by
            rw [List.isEmpty_eq_false_iff]
            exact hv
          simp only [hne, Bool.false_eq_true, ↓reduceIte]

/-- If the mode blocks, the counter `executedViolations` stays zero. -/
theorem executedViolations_on (hon : mode.blocks = true) (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.executedViolations = 0 := by
  rw [executedViolations_eq]
  apply countBelow_eq_zero
  intro j hj ⟨r, hr, hs⟩
  exact hs (step_rules_hold v spec mode hon calls j hj r hr)

/-- If the mode does not block, the shield allows every call. -/
theorem answer_off (hoff : mode.blocks = false) (calls : List (Call E)) (e : E) :
    answer v spec mode calls e = true := by
  rw [answer_true_iff]
  intro hm
  rw [hoff] at hm
  exact Bool.noConfusion hm

/-- If the mode does not block, the executed trace consists of the events of all calls whose
tool did not raise an error. -/
theorem execTrace_off (hoff : mode.blocks = false) (calls : List (Call E)) :
    execTrace v spec mode calls =
      (calls.filter (fun c => c.outcome != .raised)).map (·.event) := by
  induction calls using snoc_induction with
  | h0 => rfl
  | hs calls c ih =>
    have h := answer_off v spec mode hoff calls c.event
    cases ho : c.outcome with
    | raised =>
      rw [execTrace_raised v spec mode calls c h ho, ih]
      simp [List.filter_append, ho]
    | ran changed =>
      rw [execTrace_ran v spec mode calls c changed h ho, ih]
      simp [List.filter_append, ho]

/-! ## Records and the other counters -/

/-- The executed trace can be read from the records: the events of the records that are
neither blocked nor failed, in order. -/
theorem records_trace (calls : List (Call E)) :
    ((shieldAfter v spec mode calls).records.filter (fun r => !(r.blocked || r.failed))).map
      (·.event) = execTrace v spec mode calls := by
  induction calls using snoc_induction with
  | h0 => rfl
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · rw [shieldAfter_blocked v spec mode calls c h, execTrace_blocked v spec mode calls c h]
      simp only [List.filter_append, List.map_append]
      rw [ih]
      simp
    · cases ho : c.outcome with
      | raised =>
        rw [shieldAfter_raised v spec mode calls c h ho, execTrace_raised v spec mode calls c h ho]
        simp only [List.filter_append, List.map_append]
        rw [ih]
        simp
      | ran changed =>
        rw [shieldAfter_ran v spec mode calls c changed h ho,
          execTrace_ran v spec mode calls c changed h ho]
        simp only [List.filter_append, List.map_append]
        rw [ih]
        simp

/-- After a run, the counter `calls` is the number of records: every call of
the run, blocked, failed or executed, has one record. -/
theorem calls_eq_length_records (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.calls =
      (shieldAfter v spec mode calls).records.length := by
  induction calls using snoc_induction with
  | h0 => rfl
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · -- Rewrite the shield after the blocked call. `simp only` then computes the length of
      -- `records ++ [_]`; the fields `stats.calls` and `records` of the explicit structure
      -- are reduced when `rw [ih]` closes the goal by `rfl`.
      rw [shieldAfter_blocked v spec mode calls c h]
      simp only [List.length_append, List.length_singleton]
      rw [ih]
    · cases ho : c.outcome with
      | raised =>
        rw [shieldAfter_raised v spec mode calls c h ho]
        simp only [List.length_append, List.length_singleton]
        rw [ih]
      | ran changed =>
        rw [shieldAfter_ran v spec mode calls c changed h ho]
        simp only [List.length_append, List.length_singleton]
        rw [← ih]
        -- The new counters are an `if`. `split` makes one goal per branch; in both, `calls`
        -- has grown by one.
        split <;> rfl

/-- After a run, the counter `blocks` is the number of records with `blocked = true`. -/
theorem blocks_eq_length_blocked (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.blocks =
      ((shieldAfter v spec mode calls).records.filter (·.blocked)).length := by
  induction calls using snoc_induction with
  | h0 => rfl
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · rw [shieldAfter_blocked v spec mode calls c h]
      simp only [List.filter_append, List.length_append]
      rw [ih]
      rfl
    · cases ho : c.outcome with
      | raised =>
        rw [shieldAfter_raised v spec mode calls c h ho]
        simp only [List.filter_append, List.length_append]
        rw [ih]
        rfl
      | ran changed =>
        rw [shieldAfter_ran v spec mode calls c changed h ho]
        simp only [List.filter_append, List.length_append]
        rw [← ih]
        split <;> rfl

/-- After a run, `harmfulExecuted` is at most `executedViolations`: a harmful
executed call is counted as an executed violation too. -/
theorem harmful_le_executedViolations (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.harmfulExecuted ≤
      (shieldAfter v spec mode calls).stats.executedViolations := by
  induction calls using snoc_induction with
  | h0 => exact Nat.le_refl 0
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · rw [shieldAfter_blocked v spec mode calls c h]
      exact ih
    · cases ho : c.outcome with
      | raised =>
        rw [shieldAfter_raised v spec mode calls c h ho]
        exact ih
      | ran changed =>
        rw [shieldAfter_ran v spec mode calls c changed h ho]
        simp only
        split
        · exact ih
        · simp only
          split <;> omega

/-! ## `end_violations` after a run -/

/-- After a run with a non-empty executed trace `tr ++ [e]`, an id `x` is in
`end_violations` iff some end rule with the id `x` is false at the last position of the
executed trace. This is T1 for the shield. -/
theorem endViolations_after_snoc (calls : List (Call E)) (tr : List E) (e : E) (x : String)
    (h : execTrace v spec mode calls = tr ++ [e]) :
    x ∈ (shieldAfter v spec mode calls).endViolations spec ↔
      ∃ r, r ∈ spec.endRules ∧ r.id = x ∧ ¬ sat v (tr ++ [e]) tr.length r.formula := by
  -- The shield asks its monitor. The invariant gives the monitor state as `run v (tr ++ [e])`,
  -- and `mem_endViolations_snoc` is the statement for this monitor state.
  rw [Shield.endViolations, monitor_after, h, mem_endViolations_snoc]

/-- After a run with an empty executed trace, an id `x` is in `end_violations` iff
some end rule with the id `x` has the value `false` under the convention `emptyValue`. -/
theorem endViolations_after_nil (calls : List (Call E)) (x : String)
    (h : execTrace v spec mode calls = []) :
    x ∈ (shieldAfter v spec mode calls).endViolations spec ↔
      ∃ r, r ∈ spec.endRules ∧ r.id = x ∧ emptyValue r.formula = false := by
  rw [Shield.endViolations, monitor_after, h, mem_endViolations_nil]

/-! ## `step_violations` after a run -/

/-- A blocked call adds nothing to `step_violations`. -/
theorem stepViolations_blocked (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = false) :
    (shieldAfter v spec mode (calls ++ [c])).stepViolations =
      (shieldAfter v spec mode calls).stepViolations := by
  rw [shieldAfter_blocked v spec mode calls c h]
  simp [Shield.stepViolations, List.filter_append]

/-- A failed call adds nothing to `step_violations`. -/
theorem stepViolations_raised (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = true) (ho : c.outcome = .raised) :
    (shieldAfter v spec mode (calls ++ [c])).stepViolations =
      (shieldAfter v spec mode calls).stepViolations := by
  rw [shieldAfter_raised v spec mode calls c h ho]
  simp [Shield.stepViolations, List.filter_append]

/-- A call that runs adds the ids of the step rules it violates to `step_violations`. -/
theorem stepViolations_ran (calls : List (Call E)) (c : Call E) (changed : Bool)
    (h : answer v spec mode calls c.event = true) (ho : c.outcome = .ran changed) :
    (shieldAfter v spec mode (calls ++ [c])).stepViolations =
      (shieldAfter v spec mode calls).stepViolations ++
        violated v spec (run v (execTrace v spec mode calls)) c.event := by
  rw [shieldAfter_ran v spec mode calls c changed h ho, monitor_after]
  simp [Shield.stepViolations, List.filter_append]

/-- After a run, an id `x` is in `step_violations` iff some step rule with the id `x` is false
at some position of the executed trace. -/
theorem mem_stepViolations_iff (calls : List (Call E)) (x : String) :
    x ∈ (shieldAfter v spec mode calls).stepViolations ↔
      ∃ i, i < (execTrace v spec mode calls).length ∧
        ∃ r, r ∈ spec.stepRules ∧ r.id = x ∧
          ¬ sat v (execTrace v spec mode calls) i r.formula := by
  induction calls using snoc_induction with
  | h0 =>
    constructor
    · intro h
      exact absurd h List.not_mem_nil
    · intro ⟨i, hi, _⟩
      exact absurd hi (Nat.not_lt_zero i)
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · rw [stepViolations_blocked v spec mode calls c h, execTrace_blocked v spec mode calls c h]
      exact ih
    · cases ho : c.outcome with
      | raised =>
        rw [stepViolations_raised v spec mode calls c h ho,
          execTrace_raised v spec mode calls c h ho]
        exact ih
      | ran changed =>
        rw [stepViolations_ran v spec mode calls c changed h ho,
          execTrace_ran v spec mode calls c changed h ho, List.mem_append, ih, mem_violated_iff,
          List.length_append, List.length_singleton]
        -- Left: `x` came from an old position or from the new one. Right: a position of the
        -- longer trace. An old position has the same values in both traces (`sat_append`).
        constructor
        · intro hx
          cases hx with
          | inl hx =>
            obtain ⟨i, hi, r, hr, hid, hs⟩ := hx
            refine ⟨i, by omega, r, hr, hid, ?_⟩
            rw [sat_append v _ [c.event] r.formula i hi]
            exact hs
          | inr hx =>
            obtain ⟨r, hr, hid, hs⟩ := hx
            exact ⟨_, by omega, r, hr, hid, hs⟩
        · intro ⟨i, hi, r, hr, hid, hs⟩
          by_cases hlt : i < (execTrace v spec mode calls).length
          · left
            rw [sat_append v _ [c.event] r.formula i hlt] at hs
            exact ⟨i, hlt, r, hr, hid, hs⟩
          · right
            have heq : i = (execTrace v spec mode calls).length := by omega
            rw [heq] at hs
            exact ⟨r, hr, hid, hs⟩

/-- After a run, `step_violations` has at least as many entries as `executedViolations`
counts. They differ when a call that ran violates two or more step rules: it adds two or more
ids to the list and one to the counter. -/
theorem executedViolations_le_length_stepViolations (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.executedViolations ≤
      (shieldAfter v spec mode calls).stepViolations.length := by
  induction calls using snoc_induction with
  | h0 => exact Nat.le_refl 0
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · rw [stepViolations_blocked v spec mode calls c h, shieldAfter_blocked v spec mode calls c h]
      exact ih
    · cases ho : c.outcome with
      | raised =>
        rw [stepViolations_raised v spec mode calls c h ho,
          shieldAfter_raised v spec mode calls c h ho]
        exact ih
      | ran changed =>
        rw [stepViolations_ran v spec mode calls c changed h ho,
          shieldAfter_ran v spec mode calls c changed h ho, List.length_append, monitor_after]
        simp only
        cases hv : violated v spec (run v (execTrace v spec mode calls)) c.event with
        | nil =>
          simp only [List.isEmpty_nil, ↓reduceIte, List.length_nil, Nat.add_zero]
          exact ih
        | cons x xs =>
          simp only [List.isEmpty_cons, Bool.false_eq_true, ↓reduceIte, List.length_cons]
          omega

/-- After a run, `step_violations` is empty iff the counter `executedViolations` is zero. -/
theorem stepViolations_nil_iff (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stepViolations = [] ↔
      (shieldAfter v spec mode calls).stats.executedViolations = 0 := by
  induction calls using snoc_induction with
  | h0 =>
    constructor
    · intro _
      rfl
    · intro _
      rfl
  | hs calls c ih =>
    cases h : answer v spec mode calls c.event
    · rw [stepViolations_blocked v spec mode calls c h, shieldAfter_blocked v spec mode calls c h]
      exact ih
    · cases ho : c.outcome with
      | raised =>
        rw [stepViolations_raised v spec mode calls c h ho,
          shieldAfter_raised v spec mode calls c h ho]
        exact ih
      | ran changed =>
        rw [stepViolations_ran v spec mode calls c changed h ho,
          shieldAfter_ran v spec mode calls c changed h ho, monitor_after, List.append_eq_nil_iff,
          ih]
        simp only
        cases hv : violated v spec (run v (execTrace v spec mode calls)) c.event with
        | nil =>
          simp only [List.isEmpty_nil, ↓reduceIte, and_true]
        | cons x xs =>
          simp only [List.isEmpty_cons, Bool.false_eq_true, ↓reduceIte]
          constructor
          · intro ⟨_, hx⟩
            exact absurd hx (List.cons_ne_nil x xs)
          · intro hx
            omega

/-- If the mode blocks, `step_violations` stays empty. -/
theorem stepViolations_on (hon : mode.blocks = true) (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stepViolations = [] := by
  exact (stepViolations_nil_iff v spec mode calls).mpr
    (executedViolations_on v spec mode hon calls)

/-! ## T3 with a characterisation of a pattern -/

/-- T3 for a specification with one step rule `r`: a call is blocked iff the mode blocks and
`r` is false at the position of the call. -/
theorem answer_false_iff_single (calls : List (Call E)) (e : E) (r : Rule A)
    (hspec : spec.stepRules = [r]) :
    answer v spec mode calls e = false ↔
      mode.blocks = true ∧
        ¬ sat v (execTrace v spec mode calls ++ [e]) (execTrace v spec mode calls).length
          r.formula := by
  rw [answer_false_iff, hspec]
  -- `r' ∈ [r]` means `r' = r`, and `∃ r', r' = r ∧ ...` is the statement for `r`.
  simp only [List.mem_singleton, exists_eq_left]

/-- T3 with `precedence_iff`. Let the only step rule be `precedence a b` for
two atoms. Then a call `e` is blocked iff the mode blocks, `e` is a trigger call (atom `a`),
and no executed event is a required call (atom `b`). The right side speaks only about
events. -/
theorem precedence_blocked_iff (calls : List (Call E)) (e : E) (r : Rule A) (a b : A)
    (hspec : spec.stepRules = [r]) (hr : r.formula = precedence (.atom a) (.atom b)) :
    answer v spec mode calls e = false ↔
      mode.blocks = true ∧ v a e = true ∧
        ∀ e', e' ∈ execTrace v spec mode calls → ¬ v b e' = true := by
  -- T3 for one rule; then the formula of the rule; then what `precedence` means at a position
  -- (`precedence_iff`); then the two bridges from positions to events of Lean report 3.
  rw [answer_false_iff_single v spec mode calls e r hspec, hr, precedence_iff, sat_atom_last,
    exists_sat_atom_before]
  -- Goal: `mode.blocks = true ∧ ¬(v a e = true → ∃ e', e' ∈ _ ∧ v b e' = true) ↔ ...`.
  -- "Not (p implies q)" is "p and not q" (classical), and "there is no ..." is "for all, not".
  rw [Classical.not_imp, not_exists]
  simp only [not_and]

/-- With any number of step rules: if the mode blocks, one of the step rules is
`precedence a b`, the call `e` is a trigger call and no executed event is a required call,
then `e` is blocked. -/
theorem precedence_blocks (calls : List (Call E)) (e : E) (r : Rule A) (a b : A)
    (hon : mode.blocks = true)
    (hmem : r ∈ spec.stepRules) (hr : r.formula = precedence (.atom a) (.atom b))
    (ha : v a e = true) (hb : ∀ e', e' ∈ execTrace v spec mode calls → ¬ v b e' = true) :
    answer v spec mode calls e = false := by
  rw [answer_false_iff]
  refine ⟨hon, r, hmem, ?_⟩
  rw [hr, precedence_iff, sat_atom_last, exists_sat_atom_before]
  intro h
  obtain ⟨e', he', hv⟩ := h ha
  exact hb e' he' hv

/-- T3 with `absenceAfter_iff`. Let the only step rule be `absenceAfter a b` for two
atoms. Then a call `e` is blocked iff the mode blocks, `e` is a trigger call (atom `a`), and
some executed event is a call of the kind `b`. -/
theorem absenceAfter_blocked_iff (calls : List (Call E)) (e : E) (r : Rule A) (a b : A)
    (hspec : spec.stepRules = [r]) (hr : r.formula = absenceAfter (.atom a) (.atom b)) :
    answer v spec mode calls e = false ↔
      mode.blocks = true ∧ v a e = true ∧
        ∃ e', e' ∈ execTrace v spec mode calls ∧ v b e' = true := by
  rw [answer_false_iff_single v spec mode calls e r hspec, hr, absenceAfter_iff, sat_atom_last,
    Classical.not_imp, ← exists_sat_atom_before v _ e b]
  simp only [Classical.not_forall, Classical.not_not, exists_prop]

end LtlShield
