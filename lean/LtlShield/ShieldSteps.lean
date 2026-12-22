import LtlShield.Shield
import LtlShield.MonitorCorrect

/-!
# The shield, one step at a time (facts used by `ShieldCorrect.lean`)

Three groups of facts about the model of `Shield.lean`:

1. *The monitor part.* With T1 (`check_after_run`, `run_correct`), the lists of violated
   rules say what `sat` says: `mem_violated_iff`, `violated_nil_iff`, `mem_allowed_iff`,
   `mem_endViolations_snoc`, `mem_endViolations_nil`.
2. *One method.* What `propose` returns and how it changes the state (`Shield.propose_blocked`
   is one half of theorem T4), and what `executed` and `failed` do with and without a pending
   call.
3. *One call of a run.* `runCalls_snoc` and, for each of the three things that can happen to
   a call (blocked, raised an error, ran), the executed trace and the shield after it.
-/

namespace LtlShield

variable {A E : Type} (v : A → E → Bool) (spec : Spec A E) (mode : Mode)

/-! ## The monitor part -/

/-- A rule is a step rule of `spec` iff it is a rule of `spec` with the kind `step`. -/
theorem mem_stepRules (r : Rule A) :
    r ∈ spec.stepRules ↔ r ∈ spec.rules ∧ r.kind = .step := by
  simp only [Spec.stepRules, List.mem_filter, beq_iff_eq]

/-- A rule is an end rule of `spec` iff it is a rule of `spec` with the kind `atEnd`. -/
theorem mem_endRules (r : Rule A) :
    r ∈ spec.endRules ↔ r ∈ spec.rules ∧ r.kind = .atEnd := by
  simp only [Spec.endRules, List.mem_filter, beq_iff_eq]

/-- Committing the result of a check of `e` is the function `step` of `Monitor.lean`. Both
sides compute to `some (check v s e)`. -/
theorem commit_checkResult (s : State A) (e : E) :
    commit (checkResult v spec s e) = step v s e :=
  rfl

/-- After the events `tr`, an id `x` is in the list of violated rules of a
proposed event `e` iff some step rule with the id `x` is false at the position of `e` in
`tr ++ [e]`. -/
theorem mem_violated_iff (tr : List E) (e : E) (x : String) :
    x ∈ violated v spec (run v tr) e ↔
      ∃ r, r ∈ spec.stepRules ∧ r.id = x ∧ ¬ sat v (tr ++ [e]) tr.length r.formula := by
  -- Membership in `(l.filter p).map f`: some `r ∈ l` has `p r = true` and `f r = x`.
  simp only [violated, List.mem_map, List.mem_filter]
  -- Goal: `(∃ r, (r ∈ spec.stepRules ∧ (!check v (run v tr) e r.formula) = true) ∧ r.id = x)
  --   ↔ ∃ r, r ∈ spec.stepRules ∧ r.id = x ∧ ¬sat v (tr ++ [e]) tr.length r.formula`.
  -- The two sides differ in the order of the parts and in `check` against `sat`: this is T1.
  constructor
  · intro ⟨r, ⟨hr, hc⟩, hx⟩
    refine ⟨r, hr, hx, ?_⟩
    rw [← check_after_run]
    -- Goal: `¬check v (run v tr) e r.formula = true`, and `hc` says its negation is `true`.
    intro h
    rw [h] at hc
    -- `hc : (!true) = true` is the false equation `false = true`.
    exact Bool.noConfusion hc
  · intro ⟨r, hr, hx, hs⟩
    refine ⟨r, ⟨hr, ?_⟩, hx⟩
    rw [← check_after_run] at hs
    -- Both values of `check ...`: for `false` the goal is `(!false) = true`.
    cases hc : check v (run v tr) e r.formula
    · rfl
    · exact absurd hc hs

/-- After the events `tr`, a proposed event `e` violates no rule (the list is empty) iff every
step rule holds at the position of `e` in `tr ++ [e]`. -/
theorem violated_nil_iff (tr : List E) (e : E) :
    violated v spec (run v tr) e = [] ↔
      ∀ r, r ∈ spec.stepRules → sat v (tr ++ [e]) tr.length r.formula := by
  constructor
  · intro h r hr
    -- By contradiction: a false step rule would put its id into the empty list.
    apply Classical.byContradiction
    intro hs
    have hx : r.id ∈ violated v spec (run v tr) e :=
      (mem_violated_iff v spec tr e r.id).mpr ⟨r, hr, rfl, hs⟩
    rw [h] at hx
    exact absurd hx List.not_mem_nil
  · intro h
    apply List.eq_nil_iff_forall_not_mem.mpr
    intro x hx
    obtain ⟨r, hr, _, hs⟩ := (mem_violated_iff v spec tr e x).mp hx
    exact hs (h r hr)

/-- The list of violated rules is not empty iff some step rule is false at the position of
`e` in `tr ++ [e]`. -/
theorem violated_ne_nil_iff (tr : List E) (e : E) :
    violated v spec (run v tr) e ≠ [] ↔
      ∃ r, r ∈ spec.stepRules ∧ ¬ sat v (tr ++ [e]) tr.length r.formula := by
  constructor
  · intro h
    obtain ⟨x, hx⟩ := List.exists_mem_of_ne_nil _ h
    obtain ⟨r, hr, _, hs⟩ := (mem_violated_iff v spec tr e x).mp hx
    exact ⟨r, hr, hs⟩
  · intro ⟨r, hr, hs⟩ h
    exact hs ((violated_nil_iff v spec tr e).mp h r hr)

/-- After the events `tr`, `allowed` keeps exactly the candidates `e` for which every
step rule holds at the position of `e` in `tr ++ [e]`. -/
theorem mem_allowed_iff (tr : List E) (candidates : List E) (e : E) :
    e ∈ allowed v spec (run v tr) candidates ↔
      e ∈ candidates ∧ ∀ r, r ∈ spec.stepRules → sat v (tr ++ [e]) tr.length r.formula := by
  rw [allowed, List.mem_filter, List.isEmpty_iff, violated_nil_iff]

/-- After a non-empty trace `tr ++ [e]`, an id `x` is in the list of end violations iff some
end rule with the id `x` is false at the last position. This is T1 (`run_correct`) for the
end rules. -/
theorem mem_endViolations_snoc (tr : List E) (e : E) (x : String) :
    x ∈ endViolations spec (run v (tr ++ [e])) ↔
      ∃ r, r ∈ spec.endRules ∧ r.id = x ∧ ¬ sat v (tr ++ [e]) tr.length r.formula := by
  -- As `mem_violated_iff`, with `finalValue` and `run_correct` in place of `check` and
  -- `check_after_run`.
  simp only [endViolations, List.mem_map, List.mem_filter]
  constructor
  · intro ⟨r, ⟨hr, hc⟩, hx⟩
    refine ⟨r, hr, hx, ?_⟩
    rw [← run_correct]
    intro h
    rw [h] at hc
    exact Bool.noConfusion hc
  · intro ⟨r, hr, hx, hs⟩
    refine ⟨r, ⟨hr, ?_⟩, hx⟩
    rw [← run_correct] at hs
    cases hc : finalValue (run v (tr ++ [e])) r.formula
    · rfl
    · exact absurd hc hs

/-- Before the first event, an id `x` is in the list of end violations iff some end rule with
the id `x` has the value `false` under the empty-trace convention `emptyValue`. -/
theorem mem_endViolations_nil (x : String) :
    x ∈ endViolations spec (run v ([] : List E)) ↔
      ∃ r, r ∈ spec.endRules ∧ r.id = x ∧ emptyValue r.formula = false := by
  simp only [endViolations, List.mem_map, List.mem_filter, run_nil, Bool.not_eq_eq_eq_not,
    Bool.not_true]
  constructor
  · intro ⟨r, ⟨hr, hc⟩, hx⟩
    exact ⟨r, hr, hx, hc⟩
  · intro ⟨r, hr, hx, hc⟩
    exact ⟨r, ⟨hr, hc⟩, hx⟩

/-! ## One method: `propose` -/

/-- `propose` when the call violates a step rule and the mode blocks: the answer is `false`,
`calls` and `blocks` grow by one and a record with `blocked = true` is added. -/
theorem Shield.propose_violating (sh : Shield A E) (e : E)
    (h : (!(violated v spec sh.monitor e).isEmpty && mode.blocks) = true) :
    Shield.propose v spec mode sh e =
      (false,
        { sh with
          stats := { sh.stats with calls := sh.stats.calls + 1, blocks := sh.stats.blocks + 1 }
          records := sh.records ++
            [{ event := e, violated := violated v spec sh.monitor e, blocked := true,
               changedState := false, failed := false }] }) := by
  simp only [Shield.propose, checkResult, h, ↓reduceIte]

/-- `propose` in the other case: the answer is `true`, `calls` grows by one and the call
becomes the pending call. -/
theorem Shield.propose_other (sh : Shield A E) (e : E)
    (h : (!(violated v spec sh.monitor e).isEmpty && mode.blocks) = false) :
    Shield.propose v spec mode sh e =
      (true,
        { sh with
          stats := { sh.stats with calls := sh.stats.calls + 1 }
          pending := some (e, checkResult v spec sh.monitor e) }) := by
  simp only [Shield.propose, checkResult, h, Bool.false_eq_true, ↓reduceIte]

/-- The answer of `propose` is `false` (blocked) iff the call violates some step rule in the
current monitor state and the mode blocks. -/
theorem Shield.propose_fst_false_iff (sh : Shield A E) (e : E) :
    (Shield.propose v spec mode sh e).1 = false ↔
      (violated v spec sh.monitor e ≠ [] ∧ mode.blocks = true) := by
  -- Two cases, by the value of the test in `propose`.
  cases h : (!(violated v spec sh.monitor e).isEmpty && mode.blocks)
  · rw [Shield.propose_other v spec mode sh e h]
    simp only [Bool.and_eq_false_iff, Bool.not_eq_false', List.isEmpty_iff] at h
    constructor
    · intro hf
      exact Bool.noConfusion hf
    · intro ⟨h1, h2⟩
      cases h with
      | inl h => exact absurd h h1
      | inr h =>
        rw [h2] at h
        exact Bool.noConfusion h
  · rw [Shield.propose_violating v spec mode sh e h]
    simp only [Bool.and_eq_true, Bool.not_eq_true', List.isEmpty_eq_false_iff] at h
    constructor
    · intro _
      exact h
    · intro _
      rfl

/-- THEOREM T4, the method `propose`. A blocked call changes exactly this: `calls` and
`blocks` grow by one, and one record with `blocked = true` is added. The monitor state, the
pending call and the other two counters stay as they are (`{ sh with ... }` copies every field
that is not listed). -/
theorem Shield.propose_blocked (sh : Shield A E) (e : E)
    (h : (Shield.propose v spec mode sh e).1 = false) :
    (Shield.propose v spec mode sh e).2 =
      { sh with
        stats := { sh.stats with calls := sh.stats.calls + 1, blocks := sh.stats.blocks + 1 }
        records := sh.records ++
          [{ event := e, violated := violated v spec sh.monitor e, blocked := true,
             changedState := false, failed := false }] } := by
  cases hc : (!(violated v spec sh.monitor e).isEmpty && mode.blocks)
  · rw [Shield.propose_other v spec mode sh e hc] at h
    exact Bool.noConfusion h
  · rw [Shield.propose_violating v spec mode sh e hc]

/-- An accepted call changes exactly this: `calls` grows by one, and the call with the result
of its check becomes the pending call. -/
theorem Shield.propose_allowed (sh : Shield A E) (e : E)
    (h : (Shield.propose v spec mode sh e).1 = true) :
    (Shield.propose v spec mode sh e).2 =
      { sh with
        stats := { sh.stats with calls := sh.stats.calls + 1 }
        pending := some (e, checkResult v spec sh.monitor e) } := by
  cases hc : (!(violated v spec sh.monitor e).isEmpty && mode.blocks)
  · rw [Shield.propose_other v spec mode sh e hc]
  · rw [Shield.propose_violating v spec mode sh e hc] at h
    exact Bool.noConfusion h

/-! ## One method: `executed`, `failed`, `reset`, and the pending call -/

/-- Without a pending call, `executed` gives `none` (Python raises `AttributeError`). -/
theorem Shield.executed_none (sh : Shield A E) (changed : Bool) (h : sh.pending = none) :
    sh.executed spec changed = none := by
  simp only [Shield.executed, h]

/-- Without a pending call, `failed` gives `none` (Python raises `AttributeError`). -/
theorem Shield.failed_none (sh : Shield A E) (h : sh.pending = none) : sh.failed = none := by
  simp only [Shield.failed, h]

/-- After an accepted `propose`, `executed` does not give `none`. So the
default value of `getD` in `callStep` is never used. (`o.isSome = true` says that `o` is
`some _`.) -/
theorem Shield.executed_propose (sh : Shield A E) (e : E) (changed : Bool)
    (h : (Shield.propose v spec mode sh e).1 = true) :
    ((Shield.propose v spec mode sh e).2.executed spec changed).isSome = true := by
  -- Write the state after `propose` in its explicit form; its pending call is `some _`.
  rw [Shield.propose_allowed v spec mode sh e h]
  -- `executed` on this state computes to `some _`, and `(some _).isSome` computes to `true`.
  rfl

/-- After an accepted `propose`, `failed` does not give `none`. -/
theorem Shield.failed_propose (sh : Shield A E) (e : E)
    (h : (Shield.propose v spec mode sh e).1 = true) :
    (Shield.propose v spec mode sh e).2.failed.isSome = true := by
  rw [Shield.propose_allowed v spec mode sh e h]
  rfl

/-- Two accepted calls of `propose` in a row, with no `executed` or `failed` between
them: the second call replaces the first one as the pending call. `calls` has grown by two,
and there is no record of the first call. -/
theorem Shield.propose_propose (sh : Shield A E) (e e' : E)
    (h : (Shield.propose v spec mode sh e).1 = true)
    (h' : (Shield.propose v spec mode (Shield.propose v spec mode sh e).2 e').1 = true) :
    (Shield.propose v spec mode (Shield.propose v spec mode sh e).2 e').2 =
      { sh with
        stats := { sh.stats with calls := sh.stats.calls + 2 }
        pending := some (e', checkResult v spec sh.monitor e') } := by
  rw [Shield.propose_allowed v spec mode _ e' h', Shield.propose_allowed v spec mode sh e h]

/-- `reset` keeps the pending call. True by the definition of `reset`. -/
theorem Shield.reset_pending (sh : Shield A E) : sh.reset.pending = sh.pending :=
  rfl

/-- `propose`, then `reset`, then `executed`: the monitor gets the values that were computed
*before* the reset, in the old monitor state `sh.monitor`. It is not the state `step v none e`
of a fresh monitor after `e`. No run does this (`wrapper` never calls `reset`). -/
theorem Shield.executed_after_reset (sh sh' : Shield A E) (e : E) (changed : Bool)
    (h : (Shield.propose v spec mode sh e).1 = true)
    (hx : (Shield.propose v spec mode sh e).2.reset.executed spec changed = some sh') :
    sh'.monitor = step v sh.monitor e := by
  rw [Shield.propose_allowed v spec mode sh e h] at hx
  simp only [Shield.reset, Shield.executed, Option.some.injEq] at hx
  rw [← hx]
  rfl

/-! ## One call of a run -/

/-- Induction on a list from the right: to prove `P l` for every list, prove it for `[]`, and
prove `P (l ++ [a])` from `P l`. A run grows at its end, so this is the induction that fits
runs. Use it as `induction calls using snoc_induction with | h0 => ... | hs calls c ih => ...`. -/
theorem snoc_induction {α : Type} {P : List α → Prop} (h0 : P [])
    (hs : ∀ l a, P l → P (l ++ [a])) (l : List α) : P l := by
  -- Ordinary induction proves `P l.reverse` for every `l`: `(a :: l).reverse` is
  -- `l.reverse ++ [a]`. Then use it for `l.reverse`, whose reverse is `l`.
  have h : ∀ l : List α, P l.reverse := by
    intro l
    induction l with
    | nil => exact h0
    | cons a l ih =>
      rw [List.reverse_cons]
      exact hs _ _ ih
  have h2 := h l.reverse
  rw [List.reverse_reverse] at h2
  exact h2

/-- A run with one more call at the end is the run without it, followed by `callStep`. -/
theorem runCalls_snoc (calls : List (Call E)) (c : Call E) :
    runCalls v spec mode (calls ++ [c]) =
      callStep v spec mode (runCalls v spec mode calls) c := by
  simp only [runCalls, List.foldl_append, List.foldl_cons, List.foldl_nil]

/-- `callStep` when `propose` answers `false`: the new shield is the one `propose` returns,
and the list of executed events stays as it is. -/
theorem callStep_blocked (st : Shield A E × List E) (c : Call E)
    (h : (Shield.propose v spec mode st.1 c.event).1 = false) :
    callStep v spec mode st c = ((Shield.propose v spec mode st.1 c.event).2, st.2) := by
  simp only [callStep]
  -- Name the pair that `propose` returns, and split it into its two parts.
  generalize Shield.propose v spec mode st.1 c.event = p at h ⊢
  obtain ⟨b, sh⟩ := p
  simp only at h
  subst h
  rfl

/-- `callStep` when `propose` answers `true` and the tool raises an error: `failed` is called,
and the list of executed events stays as it is. -/
theorem callStep_raised (st : Shield A E × List E) (c : Call E)
    (h : (Shield.propose v spec mode st.1 c.event).1 = true) (ho : c.outcome = .raised) :
    callStep v spec mode st c =
      ((Shield.propose v spec mode st.1 c.event).2.failed.getD
        (Shield.propose v spec mode st.1 c.event).2, st.2) := by
  simp only [callStep, ho]
  generalize Shield.propose v spec mode st.1 c.event = p at h ⊢
  obtain ⟨b, sh⟩ := p
  simp only at h
  subst h
  rfl

/-- `callStep` when `propose` answers `true` and the tool runs: `executed` is called, and the
event is added to the list of executed events. -/
theorem callStep_ran (st : Shield A E × List E) (c : Call E) (changed : Bool)
    (h : (Shield.propose v spec mode st.1 c.event).1 = true) (ho : c.outcome = .ran changed) :
    callStep v spec mode st c =
      (((Shield.propose v spec mode st.1 c.event).2.executed spec changed).getD
        (Shield.propose v spec mode st.1 c.event).2, st.2 ++ [c.event]) := by
  simp only [callStep, ho]
  generalize Shield.propose v spec mode st.1 c.event = p at h ⊢
  obtain ⟨b, sh⟩ := p
  simp only at h
  subst h
  rfl

/-- THEOREM T4, a blocked call in a run, part 1: the executed trace stays as it is. -/
theorem execTrace_blocked (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = false) :
    execTrace v spec mode (calls ++ [c]) = execTrace v spec mode calls := by
  rw [execTrace, runCalls_snoc, callStep_blocked v spec mode _ c h]
  rfl

/-- THEOREM T4, a blocked call in a run, part 2: what changes in the shield. `calls` and
`blocks` grow by one, and one record with `blocked = true` is added. The monitor state and the
other two counters stay as they are. -/
theorem shieldAfter_blocked (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = false) :
    shieldAfter v spec mode (calls ++ [c]) =
      { shieldAfter v spec mode calls with
        stats :=
          { (shieldAfter v spec mode calls).stats with
            calls := (shieldAfter v spec mode calls).stats.calls + 1
            blocks := (shieldAfter v spec mode calls).stats.blocks + 1 }
        records := (shieldAfter v spec mode calls).records ++
          [{ event := c.event
             violated := violated v spec (shieldAfter v spec mode calls).monitor c.event
             blocked := true, changedState := false, failed := false }] } := by
  rw [shieldAfter, runCalls_snoc, callStep_blocked v spec mode _ c h]
  exact Shield.propose_blocked v spec mode _ c.event h

/-- An accepted call that raises an error leaves the executed trace as it is. -/
theorem execTrace_raised (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = true) (ho : c.outcome = .raised) :
    execTrace v spec mode (calls ++ [c]) = execTrace v spec mode calls := by
  rw [execTrace, runCalls_snoc, callStep_raised v spec mode _ c h ho]
  rfl

/-- THEOREM T4, a failed call in a run: what changes in the shield. `calls` grows by one, and
one record with `failed = true` is added. The monitor state and the other three counters stay
as they are. There is no pending call afterwards. -/
theorem shieldAfter_raised (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = true) (ho : c.outcome = .raised) :
    shieldAfter v spec mode (calls ++ [c]) =
      { shieldAfter v spec mode calls with
        stats :=
          { (shieldAfter v spec mode calls).stats with
            calls := (shieldAfter v spec mode calls).stats.calls + 1 }
        records := (shieldAfter v spec mode calls).records ++
          [{ event := c.event
             violated := violated v spec (shieldAfter v spec mode calls).monitor c.event
             blocked := false, changedState := false, failed := true }]
        pending := none } := by
  have hp := Shield.propose_allowed v spec mode (shieldAfter v spec mode calls) c.event h
  rw [shieldAfter, runCalls_snoc, callStep_raised v spec mode _ c h ho]
  simp only [shieldAfter] at hp ⊢
  rw [hp]
  rfl

/-- An accepted call that runs is added at the end of the executed trace. -/
theorem execTrace_ran (calls : List (Call E)) (c : Call E) (changed : Bool)
    (h : answer v spec mode calls c.event = true) (ho : c.outcome = .ran changed) :
    execTrace v spec mode (calls ++ [c]) = execTrace v spec mode calls ++ [c.event] := by
  rw [execTrace, runCalls_snoc, callStep_ran v spec mode _ c changed h ho]
  rfl

/-- The shield after an accepted call that runs. The monitor makes one step. `calls` grows by
one. If the call violates a step rule, `executedViolations` grows by one, and
`harmfulExecuted` too when the call changed the state and is a write. One record is added.
There is no pending call afterwards. -/
theorem shieldAfter_ran (calls : List (Call E)) (c : Call E) (changed : Bool)
    (h : answer v spec mode calls c.event = true) (ho : c.outcome = .ran changed) :
    shieldAfter v spec mode (calls ++ [c]) =
      { monitor := step v (shieldAfter v spec mode calls).monitor c.event
        stats :=
          if (violated v spec (shieldAfter v spec mode calls).monitor c.event).isEmpty then
            { (shieldAfter v spec mode calls).stats with
              calls := (shieldAfter v spec mode calls).stats.calls + 1 }
          else
            { (shieldAfter v spec mode calls).stats with
              calls := (shieldAfter v spec mode calls).stats.calls + 1
              executedViolations := (shieldAfter v spec mode calls).stats.executedViolations + 1
              harmfulExecuted := (shieldAfter v spec mode calls).stats.harmfulExecuted +
                if changed && spec.writes c.event then 1 else 0 }
        records := (shieldAfter v spec mode calls).records ++
          [{ event := c.event
             violated := violated v spec (shieldAfter v spec mode calls).monitor c.event
             blocked := false, changedState := changed, failed := false }]
        pending := none } := by
  have hp := Shield.propose_allowed v spec mode (shieldAfter v spec mode calls) c.event h
  rw [shieldAfter, runCalls_snoc, callStep_ran v spec mode _ c changed h ho]
  simp only [shieldAfter] at hp ⊢
  rw [hp]
  rfl

end LtlShield
