import LtlShield.Monitor

/-!
# The shield protocol (model of `shield/shield.py`)

MODEL of the Python code of the study repository (commit recorded in `docs/PLAN.md`):

* `shield/formulas.py`: `Rule` and `Spec`;
* `shield/monitor.py`: the parts of `Monitor` that the shield uses and `Monitor.lean` left
  out: the list `StepResult.violated`, `commit`, `would_violate`, `allowed`, `end_violations`;
* `shield/shield.py`: `CallRecord`, `ShieldStats`, the modes, and the methods `reset`,
  `propose`, `executed`, `failed`, `end_violations`, `step_violations` of `Shield`;
* `shield/wrapper.py`: the function `wrapper` inside `_shield_method`, the only caller of
  `propose`, `executed` and `failed`. It is modelled by `callStep`.

Each definition names the Python code it follows. There are no proofs in this file. The
theorems are in `ShieldSteps.lean` and `ShieldCorrect.lean`.

Left out (the list with reasons is in Lean report 4, Part II):

* the text of the block message: `Shield.block_message`, `Shield.allowed_text`, the field
  `candidates`, and the field `text` of a rule. So `propose` returns only "allowed or not",
  and the two blocking modes behave in the same way;
* the fields `Rule.pattern` and `Monitor.steps`;
* the errors of the constructors (`ValueError` for an unknown rule kind or shield mode): the
  kinds and the modes are inductive types here, so an unknown one cannot be written.
-/

namespace LtlShield

variable {A E : Type}

/-! ## `shield/formulas.py`: rules and specifications -/

/-- The kind of a rule. A *step* rule must hold after every executed call; the shield enforces
it. An *end* rule must hold at the end of the episode; it is only scored.

Models the field `Rule.kind`, which is `"step"` or `"end"` (`end` is a keyword of Lean, so the
second kind is named `atEnd`). -/
inductive RuleKind where
  /-- `kind == "step"` -/
  | step
  /-- `kind == "end"` -/
  | atEnd
  deriving DecidableEq, Repr

/-- One rule of a specification: an id, a formula and a kind.

Models the class `Rule` in `shield/formulas.py` (fields `rule_id`, `formula`, `kind`). The
fields `text` and `pattern` are left out. Python does not require that ids differ, and nothing
here does. -/
structure Rule (A : Type) where
  /-- `rule_id` -/
  id : String
  /-- `formula` -/
  formula : Formula A
  /-- `kind` -/
  kind : RuleKind

/-- A specification: the list of rules, and which events are calls of a tool that writes.

Models the class `Spec` in `shield/formulas.py`. The Python field `writes` is a set of tool
names, and the shield only asks `event.tool in self.spec.writes`. Events are abstract here, so
`writes e` stands for the answer to this question for the event `e`. -/
structure Spec (A E : Type) where
  /-- `rules` -/
  rules : List (Rule A)
  /-- `writes e`: the event `e` is a call of a tool in the Python set `writes`. -/
  writes : E → Bool

/-- The rules that the shield enforces, in the order of the specification.

Models `Spec.step_rules`: `[r for r in self.rules if r.kind == "step"]`. -/
def Spec.stepRules (spec : Spec A E) : List (Rule A) :=
  spec.rules.filter (fun r => r.kind == .step)

/-- The rules that are scored only at the end of the episode.

Models `Spec.end_rules`: `[r for r in self.rules if r.kind == "end"]`. -/
def Spec.endRules (spec : Spec A E) : List (Rule A) :=
  spec.rules.filter (fun r => r.kind == .atEnd)

/-! ## `shield/monitor.py`: what the shield uses -/

/-- `violated v spec s e`: the ids of the step rules that are false at a new event `e`, given
the monitor state `s` before it. The ids come in the order of the step rules, and an id comes
once for each violated rule that has it.

Models the list `violated` computed in `Monitor.check`,
`[rule_id for rule_id, i in self._step_roots if not now[i]]`, and so also
`Monitor.would_violate`, which returns this list. -/
def violated (v : A → E → Bool) (spec : Spec A E) (s : State A) (e : E) : List String :=
  (spec.stepRules.filter (fun r => !check v s e r.formula)).map (·.id)

/-- What `Monitor.check` returns: the values of all formulas at the proposed event, and the
ids of the violated step rules.

Models the class `StepResult` in `shield/monitor.py`. As in `Monitor.lean`, the values are a
function on all formulas, not a list indexed by subformula. -/
structure StepResult (A : Type) where
  /-- `values` -/
  values : Formula A → Bool
  /-- `violated` -/
  violated : List String

/-- The whole result of `Monitor.check` for a proposed event `e` in state `s`. The state is
not changed.

Models `Monitor.check`: `return StepResult(now, violated)`. -/
def checkResult (v : A → E → Bool) (spec : Spec A E) (s : State A) (e : E) : StepResult A :=
  { values := check v s e, violated := violated v spec s e }

/-- The monitor state after a result of `checkResult` is stored.

Models `Monitor.commit`: `self._prev = result.values`. The counter `Monitor.steps` is left
out. Committing the result of a check of `e` gives the state `step v s e` of `Monitor.lean`
(`commit_checkResult` in `ShieldSteps.lean`). -/
def commit (result : StepResult A) : State A :=
  some result.values

/-- The candidate events that violate no step rule in state `s`, in the given order.

Models `Monitor.allowed`: `[e for e in candidates if not self.would_violate(e)]`. -/
def allowed (v : A → E → Bool) (spec : Spec A E) (s : State A) (candidates : List E) :
    List E :=
  candidates.filter (fun e => (violated v spec s e).isEmpty)

/-- The ids of the end rules that are false in state `s`: at the last executed event, or by
the convention `emptyValue` if there was none.

Models `Monitor.end_violations`: the loop over `self.spec.end_rules()` that collects
`rule.rule_id` when `self._final_value(rule.formula)` is false. -/
def endViolations (spec : Spec A E) (s : State A) : List String :=
  (spec.endRules.filter (fun r => !finalValue s r.formula)).map (·.id)

/-! ## `shield/shield.py`: modes, records, counters -/

/-- The mode of the shield.

Models the three strings of `SHIELD_MODES` in `shield/shield.py`. -/
inductive Mode where
  /-- `"off"`: every call runs; violations are counted. -/
  | off
  /-- `"block_warn"`: a violating call does not run. -/
  | blockWarn
  /-- `"block_hint"`: as `blockWarn`; the message also lists allowed calls (not modelled). -/
  | blockHint
  deriving DecidableEq, Repr

/-- `mode.blocks`: the shield stops violating calls in this mode.

Models the test `self.mode != "off"` in `Shield.propose`. -/
def Mode.blocks : Mode → Bool
  | .off => false
  | .blockWarn => true
  | .blockHint => true

/-- One proposed call and what happened to it.

Models the class `CallRecord` in `shield/shield.py`, with all five fields. -/
structure CallRecord (E : Type) where
  /-- `event`: the call. -/
  event : E
  /-- `violated`: ids of the step rules the call violates, in the state before the call. -/
  violated : List String
  /-- `blocked`: the shield stopped the call. -/
  blocked : Bool
  /-- `changed_state`: the call ran and changed the persistent state. -/
  changedState : Bool
  /-- `failed`: the call ran but raised an error. -/
  failed : Bool
  deriving DecidableEq, Repr

/-- The counters of one episode.

Models the class `ShieldStats` in `shield/shield.py`, with all four counters. -/
structure ShieldStats where
  /-- `calls` -/
  calls : Nat
  /-- `blocks` -/
  blocks : Nat
  /-- `executed_violations` -/
  executedViolations : Nat
  /-- `harmful_executed` -/
  harmfulExecuted : Nat
  deriving DecidableEq, Repr

/-- The state of the shield: the monitor state, the counters, the records and the pending
call.

Models the mutable part of the class `Shield`: `monitor` (only its `_prev`, as in
`Monitor.lean`), `stats`, `records`, and the attribute `_pending`. Python has no `_pending`
attribute until the first accepted `propose` and deletes it in `executed` and `failed`; here
this is `pending = none`. The fields `spec` and `mode`, which Python sets once in the
constructor, are arguments of the functions below. -/
structure Shield (A E : Type) where
  /-- `monitor._prev` -/
  monitor : State A
  /-- `stats` -/
  stats : ShieldStats
  /-- `records`, oldest first. -/
  records : List (CallRecord E)
  /-- `_pending`: the call accepted by the last `propose` and the result of its check. -/
  pending : Option (E × StepResult A)

namespace Shield

/-- The shield at the start of an episode: fresh monitor, counters zero, no records, no
pending call.

Models the construction `Shield(spec, mode)`: `__post_init__` makes the monitor and calls
`reset`; the attribute `_pending` does not exist yet. -/
def init : Shield A E :=
  { monitor := none, stats := ⟨0, 0, 0, 0⟩, records := [], pending := none }

/-- Clears the monitor state, the counters and the records. The pending call stays.

Models `Shield.reset`. The Python method does not touch `_pending`, so neither does this
function. -/
def reset (sh : Shield A E) : Shield A E :=
  { sh with monitor := none, stats := ⟨0, 0, 0, 0⟩, records := [] }

/-- `propose v spec mode sh e`: the shield decides about the proposed call `e`. The result is
the answer (`true`: the call may run) and the new state.

Models `Shield.propose`. The counter `calls` grows by one in both cases. If the call violates
a step rule and the mode blocks, then `blocks` grows by one and a record with `blocked = true`
is added; the pending call is not touched. Otherwise the call and the result of its check
become the pending call, and an older pending call is overwritten. The message that Python
returns with a blocked call is left out. -/
def propose (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (sh : Shield A E) (e : E) :
    Bool × Shield A E :=
  -- `self.stats.calls += 1`
  let stats := { sh.stats with calls := sh.stats.calls + 1 }
  -- `result = self.monitor.check(event)`
  let result := checkResult v spec sh.monitor e
  -- `if result.violated and self.mode != "off":`
  if !result.violated.isEmpty && mode.blocks then
    (false,
      { sh with
        stats := { stats with blocks := stats.blocks + 1 }
        records := sh.records ++
          [{ event := e, violated := result.violated, blocked := true,
             changedState := false, failed := false }] })
  else
    -- `self._pending = (event, result)`
    (true, { sh with stats := stats, pending := some (e, result) })

/-- `executed spec sh changed`: the pending call has run; `changed` says whether it changed
the persistent state. The result is `none` if there is no pending call.

Models `Shield.executed`. Python raises `AttributeError` at `self._pending` when there is no
pending call; this is the result `none`. Otherwise: the result of the check is committed to
the monitor, a record is added, and if the call violated a step rule, `executed_violations`
grows by one, and `harmful_executed` too when `changed` holds and the call is a write. -/
def executed (spec : Spec A E) (sh : Shield A E) (changed : Bool) : Option (Shield A E) :=
  match sh.pending with
  | none => none
  | some (e, result) =>
    some
      { -- `self.monitor.commit(result)`
        monitor := commit result
        -- `if result.violated:` ... `if changed_state and event.tool in self.spec.writes:`
        stats :=
          if result.violated.isEmpty then sh.stats
          else
            { sh.stats with
              executedViolations := sh.stats.executedViolations + 1
              harmfulExecuted :=
                sh.stats.harmfulExecuted + if changed && spec.writes e then 1 else 0 }
        records := sh.records ++
          [{ event := e, violated := result.violated, blocked := false,
             changedState := changed, failed := false }]
        -- `del self._pending`
        pending := none }

/-- `failed sh`: the pending call raised an error. The result is `none` if there is no
pending call.

Models `Shield.failed`. Only a record with `failed = true` is added and the pending call is
deleted. The monitor and the counters stay as they are. -/
def failed (sh : Shield A E) : Option (Shield A E) :=
  match sh.pending with
  | none => none
  | some (e, result) =>
    some
      { sh with
        records := sh.records ++
          [{ event := e, violated := result.violated, blocked := false,
             changedState := false, failed := true }]
        pending := none }

/-- The ids of the end rules that fail now.

Models `Shield.end_violations`: `return self.monitor.end_violations()`. -/
def endViolations (spec : Spec A E) (sh : Shield A E) : List String :=
  LtlShield.endViolations spec sh.monitor

/-- The ids of the step rules violated by the calls that ran, with repeats, oldest first.

Models `Shield.step_violations`:
`[rid for r in self.records if not (r.blocked or r.failed) for rid in r.violated]`. -/
def stepViolations (sh : Shield A E) : List String :=
  (sh.records.filter (fun r => !(r.blocked || r.failed))).flatMap (·.violated)

end Shield

/-! ## `shield/wrapper.py`: runs -/

/-- What happens to a call when the shield lets it run: it runs (`changed` says whether it
changed the persistent state), or it raises an error.

Models the two ways the line `result = fn(self, *args, **kwargs)` of `wrapper` can end that
`wrapper` handles (a return, or an exception of the class `Exception`), and the value
`self._state_version != version` that `wrapper` passes to `executed`. An exception that is not
an `Exception`, such as `KeyboardInterrupt`, is not modelled. -/
inductive Outcome where
  /-- The tool returned; `changed` is the argument `changed_state` of `Shield.executed`. -/
  | ran (changed : Bool)
  /-- The tool raised an exception. -/
  | raised
  deriving DecidableEq, Repr

/-- One tool call of the agent: the event, and the outcome it has if the shield lets it run.
If the shield blocks the call, the outcome is not used. -/
structure Call (E : Type) where
  /-- The proposed event. -/
  event : E
  /-- What the tool does if it is run. -/
  outcome : Outcome

/-- One call. The state is a pair: the shield, and the list of the events executed so far.
The event is added to this list exactly when the shield answers "allowed" and the outcome is
`ran`.

Models `wrapper` in `_shield_method` (`shield/wrapper.py`): `propose`; if the answer is "not
allowed", return; run the tool; on an exception call `failed`, otherwise call `executed`.

`getD sh` gives the value inside `some _` and `sh` for `none`. The case `none` does not occur
here, because an accepted `propose` leaves a pending call (`Shield.executed_propose`,
`Shield.failed_propose` in `ShieldSteps.lean`). -/
def callStep (v : A → E → Bool) (spec : Spec A E) (mode : Mode)
    (st : Shield A E × List E) (c : Call E) : Shield A E × List E :=
  match Shield.propose v spec mode st.1 c.event with
  | (false, sh) => (sh, st.2)
  | (true, sh) =>
    match c.outcome with
    | .ran changed => ((sh.executed spec changed).getD sh, st.2 ++ [c.event])
    | .raised => (sh.failed.getD sh, st.2)

/-- A *run*: the calls of one episode, in order, made through a fresh shield. The result is
the shield at the end and the list of the executed events.

Models `ShieldedEnvironment._start_episode` (a new `Shield`) followed by one call of
`wrapper` for each tool call of the agent. -/
def runCalls (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (calls : List (Call E)) :
    Shield A E × List E :=
  calls.foldl (callStep v spec mode) (Shield.init, [])

/-- The shield after a run. -/
def shieldAfter (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (calls : List (Call E)) :
    Shield A E :=
  (runCalls v spec mode calls).1

/-- The *executed trace* of a run: the events of the calls that the shield allowed and that
ran without an error, in order. Theorems T2-T5 speak about `sat` on this list. -/
def execTrace (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (calls : List (Call E)) :
    List E :=
  (runCalls v spec mode calls).2

/-- The shield's answer to a call `e` proposed after a run: `true` if `e` may run, `false`
if it is blocked. -/
def answer (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (calls : List (Call E))
    (e : E) : Bool :=
  (Shield.propose v spec mode (shieldAfter v spec mode calls) e).1

end LtlShield
