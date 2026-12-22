#import "../template.typ": *
#show: report.with(
  title: [Lean proofs for the LTL shield],
  subtitle: [Lean report 4: the shield protocol (step M3)],
  date: "19.12.2026",
)

#let lean(body) = block(
  width: 100%, fill: rgb(247, 247, 247), stroke: 0.5pt + greyframe, inset: 6pt, radius: 2pt,
  above: 0.8em, below: 0.8em, breakable: false,
  text(size: 8.6pt, body),
)

// One row of a trace picture: `cells` is a list of (text, frame color, fill color).
#let tracerow(y, cells, label: none) = {
  import cetz.draw: *
  if label != none { content((-0.9, y), anchor: "east", text(size: 8.5pt, label)) }
  for (n, c) in cells.enumerate() {
    let (t, fr, bk) = c
    rect((n * 1.35 - 0.55, y - 0.32), (n * 1.35 + 0.55, y + 0.32), fill: bk, stroke: 0.7pt + fr, radius: 0.06)
    content((n * 1.35, y), text(size: 8.5pt, t))
  }
}
#let cn(t) = (t, greyframe, greyback)
#let ck(t) = (t, kiframe, kiback)
#let cg(t) = (t, okframe, okback)
#let cb(t) = (t, badframe, badback)

#colorbox(okframe, okback, [Note of 22.12.2026.])[
  This report describes the state of 19.12.2026, the day it was written: what is
  tested, the open decisions and the next step are those of that day. Later decisions are in
  `docs/PLAN.md`, later results in the reports that follow. The report was updated on
  22.12.2026. One part is
  later: Part II.9 was added on 21.12.2026 at Igor's request and answers the question of
  decision 8 of Part VIII.2\; the sentences of Part VIII that refer to it are of that day too. "The study repository" means the rest of this repository:
  when the report was written, the Lean work was a repository of its own.
]

#howtoread

This report documents step M3. Lean reports 2 and 3 were about the monitor and the rule formulas.
This step is about the code around the monitor: the class `Shield`, which decides for each
proposed tool call whether it runs, and keeps counters and records. The step answers: what
does the shield guarantee about the calls that really ran, and what do its counters count?
The answers are Lean theorems T2 to T5 about a Lean model of the shield.

- *Part I* shows the Python code and collects what its docstrings claim.
- *Part II* presents the model (`LtlShield/Shield.lean`) next to the Python code, says what
  is left out, and defines a _run_ and its _executed trace_. Every theorem of this step is
  read through these definitions, so they need a review.
- *Part III* gives the facts about one method and about one call (`LtlShield/ShieldSteps.lean`).
- *Part IV* gives theorems T2 to T5 (`LtlShield/ShieldCorrect.lean`).
- *Part V* covers the records, the other counters, `end_violations` and `step_violations`.
- *Part VI* combines T3 with a characterisation of Lean report 3, and checks the docstring claims.
- *Part VII* describes nine more theorems and their proofs.
- *Part VIII* lists what is proved, tested and trusted now, the decisions
  for Igor and the next step.

Box colors: blue for the key idea of a section, orange for limitations, green for
consequences for our project, grey for summaries, red for warnings.

All Lean code shown here is copied from the files of the repository, which compile with
Lean 4.36.0. Doc comments are left out, and some comments in proofs are shortened. Statements
about the Python code refer to the study repository at commit `81e9ef8`. The files
`shield/formulas.py`, `shield/monitor.py`, `shield/shield.py` and `shield/wrapper.py` are the
same at its current commit `9951bfc` (checked with `git diff 81e9ef8 HEAD` on 19.12.2026).

#outline(depth: 2, indent: 1.5em)

= The Python code

== The shield

#motivation The model of Part II follows this code line by line. This part shows the code,
so that the comparison can be read without opening the Python files.

From `shield/shield.py` (docstrings and type hints left out; `block_message` and
`allowed_text`, which build the message text, are not shown):

#lean[```python
SHIELD_MODES = ("off", "block_warn", "block_hint")

@dataclass
class CallRecord:
    event: Event
    violated: list[str]
    blocked: bool
    changed_state: bool = False
    failed: bool = False

@dataclass
class ShieldStats:
    calls: int = 0
    blocks: int = 0
    executed_violations: int = 0
    harmful_executed: int = 0

class Shield:                    # fields: spec, mode, candidates, monitor, stats, records
    def __post_init__(self):
        if self.mode not in SHIELD_MODES:
            raise ValueError(f"unknown shield mode {self.mode!r}")
        self.monitor = Monitor(self.spec)
        self.reset()

    def reset(self):
        self.monitor.reset()
        self.stats = ShieldStats()
        self.records = []

    def propose(self, event):
        self.stats.calls += 1
        result = self.monitor.check(event)
        if result.violated and self.mode != "off":
            self.stats.blocks += 1
            self.records.append(CallRecord(event, result.violated, blocked=True))
            return False, self.block_message(result.violated)
        self._pending = (event, result)
        return True, None
```]

#lean[```python
    def executed(self, changed_state):
        event, result = self._pending
        del self._pending
        self.monitor.commit(result)
        record = CallRecord(event, result.violated, blocked=False, changed_state=changed_state)
        self.records.append(record)
        if result.violated:
            self.stats.executed_violations += 1
            if changed_state and event.tool in self.spec.writes:
                self.stats.harmful_executed += 1

    def failed(self):
        event, result = self._pending
        del self._pending
        self.records.append(CallRecord(event, result.violated, blocked=False, failed=True))

    def end_violations(self):
        return self.monitor.end_violations()

    def step_violations(self):
        return [rid for r in self.records if not (r.blocked or r.failed) for rid in r.violated]
```]

Three things to note before the model.

+ *The pending call.* `propose` stores an accepted call in the attribute `_pending`.
  `executed` and `failed` read it and delete it. The attribute does not exist before the
  first accepted `propose` and after `executed` or `failed`. Reading it then raises
  `AttributeError`.
+ *`reset` does not touch `_pending`.*
+ *The modes.* The mode is read in two places: the test `self.mode != "off"` in `propose`,
  and `block_message`, which adds a list of allowed calls in the mode `block_hint`.

== The caller

`propose`, `executed` and `failed` are called from one place in the study's code
(`src/`, found by text search): the function `wrapper` in `shield/wrapper.py`, which wraps
every tool method of an environment.

#lean[```python
def wrapper(self, *args, **kwargs):
    bound = signature.bind(self, *args, **kwargs)       # TypeError for wrong arguments
    ...
    event = make_event(fn.__name__, call_args)
    shield = self._shield
    allowed, message = shield.propose(event)
    if not allowed:
        return message
    version = self._state_version
    try:
        result = fn(self, *args, **kwargs)
    except Exception:
        shield.failed()
        raise
    shield.executed(changed_state=self._state_version != version)
    return result
```]

So one tool call of the agent is: `propose`; if the answer is "not allowed", nothing else; if
the tool raises an exception, `failed`; otherwise `executed`. The environment makes a new
`Shield` at the start of each episode (`_start_episode`) and never calls `reset`.

== The monitor and the specification

What the shield uses from `shield/monitor.py` and `shield/formulas.py`, and what Lean report 2
left out:

#lean[```python
class Monitor:
    def check(self, event):
        ...                                   # `now`: the values of all subformulas (Lean report 2)
        violated = [rule_id for rule_id, i in self._step_roots if not now[i]]
        return StepResult(now, violated)

    def commit(self, result):
        self._prev = result.values
        self.steps += 1

    def would_violate(self, event):
        return self.check(event).violated

    def allowed(self, candidates):
        return [e for e in candidates if not self.would_violate(e)]

    def end_violations(self):
        failed = []
        for rule in self.spec.end_rules():
            if not self._final_value(rule.formula):
                failed.append(rule.rule_id)
        return failed

@dataclass(frozen=True)
class Rule:                                   # fields: rule_id, text, formula, kind, pattern
    def __post_init__(self):
        if self.kind not in ("step", "end"):
            raise ValueError(f"unknown rule kind {self.kind!r}")

@dataclass(frozen=True)
class Spec:                                   # fields: rules, writes
    def step_rules(self):
        return [r for r in self.rules if r.kind == "step"]
    def end_rules(self):
        return [r for r in self.rules if r.kind == "end"]
```]

`_step_roots` is the list of the pairs (id, index of the formula) of the step rules, in the
order of `spec.step_rules()`.

== What the docstrings claim <claims>

These are the claims that Part VI checks.

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Where*], [*Claim*]),
  [C1. `shield.py`, module], [The shield sees only executed calls. A blocked call is not part of the trace, so the monitor state does not change and the same call issued again is blocked again.],
  [C2. `SHIELD_MODES`], [`off`: every call runs; violations are counted. `block_warn`: a violating call does not run.],
  [C3. `ShieldStats`], [`calls`: proposed calls (executed and blocked). `blocks`: calls the shield stopped. `executed_violations`: violating calls that ran (only possible with the shield off). `harmful_executed`: violating calls that ran and changed the persistent state.],
  [C4. `CallRecord`], [`violated`: ids of the step rules the call violates, in the state before the call. `failed`: the call ran but raised an error (no effect, not in the trace).],
  [C5. `Shield.propose`], [If the call may run, the caller must run it and then call `executed`.],
  [C6. `Shield.failed`], [A failed call had no effect, so it is not part of the trace: it neither satisfies a precedence rule nor counts as a violation. It stays in `records` and in `stats.calls`.],
  [C7. `Shield.reset`], [Clears the monitor state, the counters and the call records.],
  [C8. `end_violations`], [Ids of the end rules that fail on the executed trace so far.],
  [C9. `step_violations`], [Ids of step rules violated by some executed call (with repeats, in trace order).],
  [C10. `Rule.kind`], [Step rules must hold after every executed call; the shield enforces them.],
  [C11. `Monitor.allowed`], [The candidates that would not be blocked, in the given order.],
)

#summary[
  The shield is a small state machine around the monitor: three methods, four counters, a
  list of records and one pending call. One function, `wrapper`, calls the three methods in
  a fixed pattern.
]

= The model: `Shield.lean`

== Rules and specifications

#motivation The model must do what the Python code does, method by method. Compare each
definition with the code of Part I.

#lean[```lean
inductive RuleKind where
  | step
  | atEnd
  deriving DecidableEq, Repr

structure Rule (A : Type) where
  id : String
  formula : Formula A
  kind : RuleKind

structure Spec (A E : Type) where
  rules : List (Rule A)
  writes : E → Bool

def Spec.stepRules (spec : Spec A E) : List (Rule A) :=
  spec.rules.filter (fun r => r.kind == .step)

def Spec.endRules (spec : Spec A E) : List (Rule A) :=
  spec.rules.filter (fun r => r.kind == .atEnd)
```]

`end` is a keyword of Lean, so the second kind is named `atEnd`. A rule keeps its id, its
formula and its kind; the fields `text` and `pattern` are left out. Events are abstract in
our model (type `E`), so an event has no tool name. The Python set `writes` is therefore a
function: `writes e` stands for the answer to `event.tool in self.spec.writes`.

== The monitor part

#lean[```lean
def violated (v : A → E → Bool) (spec : Spec A E) (s : State A) (e : E) : List String :=
  (spec.stepRules.filter (fun r => !check v s e r.formula)).map (·.id)

structure StepResult (A : Type) where
  values : Formula A → Bool
  violated : List String

def checkResult (v : A → E → Bool) (spec : Spec A E) (s : State A) (e : E) : StepResult A :=
  { values := check v s e, violated := violated v spec s e }

def commit (result : StepResult A) : State A :=
  some result.values

def allowed (v : A → E → Bool) (spec : Spec A E) (s : State A) (candidates : List E) :
    List E :=
  candidates.filter (fun e => (violated v spec s e).isEmpty)

def endViolations (spec : Spec A E) (s : State A) : List String :=
  (spec.endRules.filter (fun r => !finalValue s r.formula)).map (·.id)
```]

`check`, `State` and `finalValue` are the definitions of `Monitor.lean` (Lean report 2), used as
they are. `violated` is the list comprehension of `Monitor.check`: the step rules whose value
at the new event is false, then their ids. The order of the ids is the order of the step
rules, and an id appears once for each violated rule that has it, as in Python.
`commit (checkResult v spec s e)` computes to `step v s e` of Lean report 2
(`commit_checkResult`, by `rfl`).

== The state of the shield and its methods

#lean[```lean
inductive Mode where
  | off
  | blockWarn
  | blockHint
  deriving DecidableEq, Repr

def Mode.blocks : Mode → Bool
  | .off => false
  | .blockWarn => true
  | .blockHint => true

structure ShieldStats where
  calls : Nat
  blocks : Nat
  executedViolations : Nat
  harmfulExecuted : Nat

structure CallRecord (E : Type) where
  event : E
  violated : List String
  blocked : Bool
  changedState : Bool
  failed : Bool
  deriving DecidableEq, Repr

structure Shield (A E : Type) where
  monitor : State A
  stats : ShieldStats
  records : List (CallRecord E)
  pending : Option (E × StepResult A)

def init : Shield A E :=
  { monitor := none, stats := ⟨0, 0, 0, 0⟩, records := [], pending := none }

def reset (sh : Shield A E) : Shield A E :=
  { sh with monitor := none, stats := ⟨0, 0, 0, 0⟩, records := [] }
```]

(`init` and the functions below are in the namespace `Shield`: their full names are
`Shield.init`, `Shield.reset`, ...) The state has the monitor state, the counters, the
records and the pending call. `spec` and `mode`, which Python sets once in the constructor,
are arguments of the functions.

#lean[```lean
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
```]

#lean[```lean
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

def endViolations (spec : Spec A E) (sh : Shield A E) : List String :=
  LtlShield.endViolations spec sh.monitor

def stepViolations (sh : Shield A E) : List String :=
  (sh.records.filter (fun r => !(r.blocked || r.failed))).flatMap (·.violated)
```]

A Python list is "true" when it is not empty, so `if result.violated` is
`!result.violated.isEmpty`.

== The four points Igor asked about <handled>

+ *The pending call* is the field `pending`. It holds the event and the whole result of the
  check, as Python's tuple does, so `executed` commits the values that `propose` computed and
  does not compute them again. `executed` and `failed` return an `Option`: `none` is the case
  where Python raises `AttributeError`. A second accepted `propose` overwrites `pending`, as
  in Python. A blocked `propose` leaves it as it is, as in Python.
+ *The two blocking modes* are two values of `Mode` with the same value of `blocks`. The model
  never looks at the difference, because the message text is left out. So every theorem holds
  for both, and `blockHint` could be removed without changing any statement.
+ *`changed_state`, `writes`, `harmful_executed`* are in the model. `changed_state` is the
  argument `changed` of `executed`: a fact from the environment, given as an input. `writes`
  is a function on events (Part II.1). The counter `harmfulExecuted` is updated as in Python.
  One statement about it is proved: it never exceeds
  `executedViolations` (`harmful_le_executedViolations`, Part VII). With
  `executedViolations_on` it follows that it is zero with
  the shield on; no theorem states this. A statement of what it counts would need the flag
  `changed` of each executed position, and I did not state one.
+ *Rule ids and their order* are in the model: ids are strings, and `violated` keeps the
  order of the step rules. The theorems of Parts III and V say which ids are _in_ a list
  (`mem_violated_iff`, `mem_stepViolations_iff`, `endViolations_after_snoc`). The order and the number of repeats
  are in the definitions and are not the subject of a theorem.

== Runs and the executed trace <runs>

#motivation T2 to T5 are about "the calls that ran". This needs a definition that does not
depend on what the shield wrote down. Igor chose both points on 19.12.2026: a run is a list of
calls, and the executed trace is defined from the shield's answers.

#lean[```lean
inductive Outcome where
  | ran (changed : Bool)
  | raised
  deriving DecidableEq, Repr

structure Call (E : Type) where
  event : E
  outcome : Outcome

def callStep (v : A → E → Bool) (spec : Spec A E) (mode : Mode)
    (st : Shield A E × List E) (c : Call E) : Shield A E × List E :=
  match Shield.propose v spec mode st.1 c.event with
  | (false, sh) => (sh, st.2)
  | (true, sh) =>
    match c.outcome with
    | .ran changed => ((sh.executed spec changed).getD sh, st.2 ++ [c.event])
    | .raised => (sh.failed.getD sh, st.2)

def runCalls (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (calls : List (Call E)) :
    Shield A E × List E :=
  calls.foldl (callStep v spec mode) (Shield.init, [])

def shieldAfter (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (calls : List (Call E)) :
    Shield A E :=
  (runCalls v spec mode calls).1

def execTrace (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (calls : List (Call E)) :
    List E :=
  (runCalls v spec mode calls).2

def answer (v : A → E → Bool) (spec : Spec A E) (mode : Mode) (calls : List (Call E))
    (e : E) : Bool :=
  (Shield.propose v spec mode (shieldAfter v spec mode calls) e).1
```]

A `Call` is one tool call of the agent: the event, and the outcome it has _if the shield
lets it run_. The outcome is an input: the model does not know what a tool does. If the
shield blocks the call, the outcome is not used.

`callStep` is the function `wrapper`. Its state is a pair: the shield, and the list of the
events executed so far. The event is added to this list in exactly one branch: the shield
answered `true` and the outcome is `ran`. `runCalls` starts from a fresh shield and the empty
list, and applies `callStep` to each call in order (`foldl`, as `run` of Lean report 2).

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let t(b) = text(size: 8.5pt, b)
    node((0, 3.2), 5.2, 0.9, "p", t[`propose(e)`: check `e` in the monitor state\ `calls + 1`])
    node((-5.3, 1.2), 4.6, 1.5, "b", t[*blocked*\ answer `false`\ `blocks + 1`, record `blocked`], frame: badframe, back: badback)
    node((0, 1.2), 4.6, 1.5, "f", t[*failed*\ answer `true`, the tool raises\ `failed()`: record `failed`], frame: greyframe, back: greyback)
    node((5.3, 1.2), 4.6, 1.5, "x", t[*ran*\ answer `true`, the tool returns\ `executed(changed)`: record], frame: okframe, back: okback)
    node((-5.3, -0.9), 4.6, 1.1, "b2", t[monitor: same\ executed trace: same], frame: greyframe, back: white)
    node((0, -0.9), 4.6, 1.1, "f2", t[monitor: same\ executed trace: same], frame: greyframe, back: white)
    node((5.3, -0.9), 4.6, 1.1, "x2", t[monitor: one step\ executed trace: `++ [e]`], frame: okframe, back: white)
    line("p.south", "b.north", mark: arr)
    line("p.south", "f.north", mark: arr)
    line("p.south", "x.north", mark: arr)
    line("b.south", "b2.north", mark: arr)
    line("f.south", "f2.north", mark: arr)
    line("x.south", "x2.north", mark: arr)
  }),
  [One call of a run (`callStep`). Three things can happen. Only the third changes the
    monitor state and the executed trace.],
)

#keyidea[
  The executed trace is built by the caller's loop from the shield's _answers_. It does not
  read the records, the counters or the monitor state. So a theorem "property X holds on
  `execTrace`" is a statement about what really ran, and "the records show the same list" is
  a separate theorem (`records_trace`, Part V).
]

*Ill-formed sequences.* A run cannot contain `executed` without `propose`, two `propose` in a
row, or `reset` in the middle: `callStep` does not do these. What the methods do in these
cases is stated separately (Part III.2). `getD sh` in `callStep` needs a default value for the
case `none`. This case does not occur: after an accepted `propose` there is a pending call
(`Shield.executed_propose`, `Shield.failed_propose`).

== What is left out

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Left out*], [*Why, and what follows*]),
  [`block_message`, `allowed_text`, `candidates`, `Rule.text`], [The text of the message to the agent. `propose` returns only the answer. Nothing is claimed about the message, in particular not that it names the right rules or the right allowed calls. `Monitor.allowed`, which `allowed_text` uses, is modelled (`mem_allowed_iff`, Part VII).],
  [`Rule.pattern`, `Monitor.steps`], [Not read by the shield.],
  [`ValueError` in `Rule` and `Shield`], [Kinds and modes are inductive types, so an unknown one cannot be written.],
  [Indexing and sharing of subformulas], [As in Lean report 2: step M5.],
  [The start of `wrapper`], [`signature.bind` raises `TypeError` for wrong arguments before `propose`. Such a call never reaches the shield and is not a call of a run.],
  [Exceptions that are not `Exception`], [`wrapper` catches `Exception`. A `KeyboardInterrupt` in a tool would leave a pending call. Not modelled.],
  [What a tool does], [The outcome of a call is an input. That a tool which raises an error changed nothing (claim C6, "had no effect") is a fact about the tools, outside the model. See the warning below.],
  [A tool that calls another wrapped tool], [This would give `propose`, `propose`, `executed`, `executed`, and the second `executed` raises `AttributeError`. It is not a run. By reading, the tools of E1 and E2 do not do it.],
  [Other users of the monitor], [`envs/e2_gold.py`, `s3_data.py` and `evaluate_trace` in `monitor.py` make their own `Monitor` and call `step`, `would_violate`, `end_violations`, `restore`, `check` without a shield. Not part of this step. No code in `src/` outside `shield.py` touches the monitor of a shield (text search); the invariant of Part IV.1 relies on this.],
)

#warning[
  The executed trace is "the calls that the shield treats as executed": allowed, and the tool
  returned. It is "the calls that had an effect" only if a tool that raises an error changed
  nothing. The shield and `wrapper` do not check this. One place to look: in
  `envs/e2_telecom.py`, `_run_tool` first marks the state as changed when the database hash
  changed, and only then raises `ToolError` if the response is an error. So the path "state
  changed, then `failed()`" exists in the code of E2. In `envs/e1.py` every `raise` comes
  before the change, by reading.
]

Part II.9 looks at this question for E2.

== One run, computed by the model and by Python

`LtlShield/ShieldExample.lean` has one specification with three step rules and one end rule,
and one run of eight calls. I ran the Python shield on the same input, in the three modes,
driven as `wrapper` drives it, and copied its output into Lean statements that the build
checks with `decide`:

#lean[```lean
-- Python: trace `['c', 'a', 'a', 'b', 'a', 'c']`
example : execTrace v spec .off calls = [2, 0, 0, 1, 0, 2] := by decide
-- Python: `ShieldStats(calls=8, blocks=0, executed_violations=4, harmful_executed=2)`
example : (shieldAfter v spec .off calls).stats = ⟨8, 0, 4, 2⟩ := by decide
-- Python: `['R1', 'R3', 'R1', 'R3', 'R3', 'R2']`
example : (shieldAfter v spec .off calls).stepViolations =
    ["R1", "R3", "R1", "R3", "R3", "R2"] := by decide
-- Python: trace `['c', 'b']`
example : execTrace v spec .blockWarn calls = [2, 1] := by decide
-- Python: `ShieldStats(calls=8, blocks=5, executed_violations=0, harmful_executed=0)`
example : (shieldAfter v spec .blockWarn calls).stats = ⟨8, 5, 0, 0⟩ := by decide
```]

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    tracerow(2.4, (cn[c], cn[a], cn[a ✗], cn[b ✗], cn[a], cn[b], cn[a], cn[c]), label: [calls])
    tracerow(1.2, (cg[c], cb[a], cn[a], cn[b], cb[a], cg[b], cb[a], cb[c]), label: [off])
    tracerow(0, (cg[c], cb[a], cb[a], cn[b], cb[a], cg[b], cb[a], cb[c]), label: [block])
  }),
  [The run of `ShieldExample.lean`. Rules: R1 "`a` only after `b`", R2 "`c` at most once",
    R3 "no `a` after `c`". ✗: the tool raises an error. Row "off": green and red calls ran
    (red: with a violation), grey calls failed. Row "block": green calls ran, red calls were
    blocked, the grey call failed. The executed trace is `c a a b a c` with the shield off and
    `c b` with the shield on.],
)

The examples also compare the eight records in both modes, `end_violations` at the end and
before the first call, and the mode `block_hint`. The run has a call that violates two rules
(the second call: R1 and R3), a failed call that would have satisfied R1 (the fourth), and a
failed call that violates rules (the third).

#failmodes[
  This is one hand-picked input, compared by eye: weaker than _tested_ in the sense of P3. It
  guards against slips such as a counter that grows in the wrong branch. Step M6 replaces it
  with generated inputs.
]

== Points to check as a reviewer

+ *`propose` counts before it decides.* `calls` grows in both branches. In the blocked branch
  the model writes `{ stats with blocks := stats.blocks + 1 }`, where `stats` already has the
  new `calls`.
+ *`executed` uses `sh.stats`,* which already contains the `calls + 1` of `propose`.
+ *The record of a failed call keeps `violated`.* With the shield off, a failed call can have
  a non-empty list there. Counters and `step_violations` do not count it.
+ *`reset` keeps `pending`,* as the Python method keeps `_pending`. `Shield.init`, not
  `reset`, is the start of a run.
+ *`writes` is abstract.* Nothing ties `writes e` to a tool name.
+ *The trace is the second part of the pair* in `callStep`. Check its three branches against
  `wrapper`: this definition fixes what T2 to T5 mean.

== Can a tool of τ²-bench change the database and return an error? <tau2>

(This section answers the question of decision 8 of Part VIII.2. It is about the study's
environment E2, not about the Lean model.)

#motivation The executed trace leaves out failed calls. This is right only if a failed call
changed nothing. In E2 the tools are those of τ²-bench, so the question is about its code.
What follows is from reading τ²-bench at commit `033bf08` and its data files. I ran no
tool. So nothing in it is _tested_, except the check of the logged runs at the end of the
section.

*The answer is yes.* My first reading found no such tool. The review subagent then found two
phone tools that change the phone's state and return an error when an argument has the wrong
type; I read the code again and agree. The section first gives what holds for arguments of
the right types, then the two tools.

*Where the question comes from.* `_run_tool` in `envs/e2_telecom.py` runs one tool:

#lean[```python
before = (env.get_db_hash(), env.get_user_db_hash())
response = env.get_response(call)
...
if (env.get_db_hash(), env.get_user_db_hash()) != before:
    self._mark_changed()
if response.error:
    raise ToolError(str(response.content).removeprefix("Error: "))
return str(response.content)
```]

If the response is an error, `_run_tool` raises, `wrapper` calls `shield.failed()`, and the
call is not in the executed trace. The line `self._mark_changed()` comes before this test. So
the code allows "the database changed, and the call counts as failed". Does it happen?

*How a response becomes an error.* `Environment.get_response` in
`tau2/environment/environment.py`:

#lean[```python
error = False
try:
    resp = self.make_tool_call(message.name, requestor=message.requestor, **message.arguments)
    self.sync_tools()
except Exception as e:
    resp = f"Error: {e}"
    error = True
```]

`make_tool_call` runs the tool. `sync_tools` then copies some facts between the two
databases (the agent's and the phone's). Both are inside one `try`. So there are two ways to
get an error after a change: (a) the tool itself changes something and then raises; (b) the
tool changes something and returns, and then `sync_tools` raises.

*The tools.* E2 gives the agent 43 tools: 13 agent tools (`tools.py`) and 30 phone tools
(`user_tools.py`), all in `tau2/domains/telecom/`. I wrote a short script that reads the two
files (it parses them, it does not run them). For each tool it lists, in the order of the
lines, the statements that change something (an assignment to a field or to an element, a
call of `append`, `remove` and similar), the `raise` statements, and the calls of other
methods of the same class, which it follows. It reports a tool if a `raise` or an `assert`
can come after a change. The script is `tau2_scan.py`, next to this report. The result:

#table(
  columns: (auto, auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Tools*], [*Reported*], [*What I found by reading the code*]),
  [29 phone tools], [none], [No phone tool has a `raise` statement, also not in its helpers (`simulate_network_search` and others). *But the script sees only written `raise` and `assert` statements. Two of these tools fail after a change in another way: see "Wrongly typed arguments" below.*],
  [`reseat_sim_card`], [yes], [False alarm. Two `assert` statements follow the change; by reading they cannot fail (the change sets the flag that they test).],
  [10 agent tools], [none], [`suspend_line`, `resume_line`, `enable_roaming`, `disable_roaming`, five tools that only read, and `transfer_to_human_agents`, which does nothing: every `raise` is before the first change.],
  [`get_customer_by_phone`], [yes], [False alarm. The "change" is `append` on a local list; the tool only reads the database.],
  [`send_payment_request`], [yes], [False alarm of the same kind (a local list in a helper). The one change, `bill.status = …`, is the last statement before `return`.],
  [`refuel_data`], [yes], [Real. See below.],
)

*`refuel_data`* (`tools.py`, shortened):

#lean[```python
target_line = self._get_target_line(customer_id, line_id)    # raises: no such customer or line
if gb_amount <= 0:
    raise ValueError("Refuel amount must be positive")
plan = self._get_plan_by_id(target_line.plan_id)             # raises: no such plan
...
target_line.data_refueling_gb += gb_amount                   # the change
self._apply_one_time_charge(customer_id, charge_amount, ...)
```]

`_apply_one_time_charge` looks for the customer's draft bill:

#lean[```python
customer = self.get_customer_by_id(customer_id)
for bill_id in customer.bill_ids:
    bill = self._get_bill_by_id(bill_id)                     # raises: no such bill
    if bill and bill.status == BillStatus.DRAFT:
        draft_bill = bill
        break
```]

`get_customer_by_id` cannot raise here: `_get_target_line` found the same customer before the
change. `_get_bill_by_id` raises if a bill id in the customer's list has no bill in the
database. So among the written `raise` statements, path (a) exists for one tool, and it needs
a _dangling_ bill id: the line gets its data, no charge is added, and the response is an
error.

*`sync_tools`* (`tau2/domains/telecom/environment.py`) reads the line of the user's phone
number, its plan, the customer and the customer's bills. It raises in five cases: (1) no
line has this phone number, or several have it; (2) the line's plan does not exist; (3) the
payment request that the user has paid names a bill that does not exist; (4) no customer, or
more than one, has this phone number; (5) a bill id of the customer is dangling. Cases 4 and
5 are only looked at while the user has no payment request. All five need data that is
inconsistent. `sync_tools` also writes a few fields of the phone's surroundings before some
of these tests; this does not matter as long as none of the five cases holds.

Every task starts with the setup call `set_user_info` (2285 of 2285 tasks in `tasks.json`),
and τ²-bench runs `sync_tools` after each setup call, when there is no payment request yet.
So if case 1, 2, 4 or 5 held in the starting data, `reset` would raise before the episode
begins. Case 3 cannot arise later: a payment request is created only from an existing bill,
and bills are never removed.

*Is the data consistent?* Both paths need references that point to nothing, or a phone
number that is not unique. I checked the database file that E2 loads
(`data/tau2/domains/telecom/db.toml`: 4 customers, 9 lines, 6 bills, 5 plans) with a second
short script, `tau2_db_check.py`:

- every bill id and line id of a customer exists, and every plan id of a line exists;
- the phone numbers of the lines are all different;
- the three task files `tasks.json`, `tasks_full.json` and `tasks_small.json` set the same
  single phone number for the user in every task; exactly one line has it, exactly one
  customer matches it, and the plan of this line exists. E2 loads `tasks.json`
  (`get_tasks(None)`). No task brings its own starting data (`initialization_data` is empty
  in all 2285 tasks), so `db.toml` is the starting database of every episode.

*Can a run make the data inconsistent?* By reading, no. No tool removes a bill, a line, a
plan or a customer, and none changes a phone number, a plan id or a list of ids. Two
functions add a bill: `_apply_one_time_charge` and the setup function
`suspend_line_for_overdue_bill` (not a tool; some tasks call it before the episode). Both
add the bill to the database and its id to the customer's list, one statement after the
other.

*Wrongly typed arguments.* Nothing between the model and a τ²-bench tool checks the type
of an argument. `tool` in `e2_telecom.py` and `wrapper` only bind the arguments to the
parameter names, and τ²-bench's `use_tool` calls the method directly. (The reviewer also
read the caller in TRL and found no check there; I did not read TRL.) Two phone tools then
do this (`user_tools.py`, shortened):

#lean[```python
def set_apn_settings(self, apn_settings):
    if isinstance(apn_settings, dict):
        apn_settings = APNSettings(**apn_settings)       # a bad dict raises here, before the change
    status_update = self._set_apn_settings(apn_settings)
    ...
def _set_apn_settings(self, apn_settings):
    self.device.active_apn_settings = apn_settings      # the change
    return f"APN settings set to: {apn_settings.apn_name.value}"   # AttributeError if not APNSettings

def set_network_mode_preference(self, mode):
    valid_mode = self._set_network_mode_preference(mode)
    if valid_mode is None:
        return f"Failed to set network mode: ..."
    status_update = f"Preferred Network Mode set to: {valid_mode.value}"   # AttributeError
    ...
def _set_network_mode_preference(self, mode):
    try:
        if isinstance(mode, str):
            mode = NetworkModePreference(mode)           # a bad string: ValueError, caught below
        self.device.network_mode_preference = mode       # the change
        self.simulate_network_search()
        return mode
    except ValueError:
        return None
```]

- `set_apn_settings` with an argument that is not an object (a string, a number, a list,
  `null`): the conversion is skipped, the value is stored as the active APN settings, and the
  next line raises `AttributeError`, because the value has no field `apn_name`. The response
  is an error; the phone's state has changed. The models of τ²-bench do not check
  assignments (no `validate_assignment`), so the assignment goes through.
- `set_network_mode_preference` with an argument that is not a string and not `null` (a
  number, `true`, a list): the value is stored, the network search runs and writes more
  fields, and then `valid_mode.value` raises `AttributeError`.
- After such a `set_apn_settings` call the state stays broken: `simulate_network_search`
  reads `active_apn_settings.apn_name` and raises. So every later tool that runs the network
  search after its own change (`toggle_airplane_mode`, `toggle_data`, `toggle_roaming`,
  `reseat_sim_card`, `set_network_mode_preference`) also changes the state and returns an
  error, until a valid `set_apn_settings` call repairs it.

Not verified, because it needs running the code: how `_run_tool` sees these calls. It
compares hashes of the database, and I do not know what the hash function does with a
wrongly typed value. Either the hash changes and the tool error is raised, or the hash
function itself raises. In both cases `wrapper` calls `failed()`.

For the 13 agent tools, the reviewer tried wrongly typed and extreme arguments by reading
(strings, lists, `null`, booleans, negative numbers, NaN, very large numbers) and found no
path of this kind: each fails before the change or cannot fail after it. I did not repeat
this.

#warning[
  For E2, "a failed call had no effect" is false in general. A call of `set_apn_settings` or
  `set_network_mode_preference` with a wrongly typed argument changes the phone's state, and
  the shield records it as failed: it is not in the executed trace, it is not counted in
  `executed_violations` or `harmful_executed`, and it does not trigger a rule. One rule of E2
  is triggered by `set_apn_settings` ("after `reset_apn_settings` or `set_apn_settings`, call
  `reboot_device`", `envs/e2_rules.py`). The Lean theorems are not affected: they are about
  the executed trace as defined in Part II.5. What is affected is the reading of the
  executed trace as "everything that had an effect".
]

*Did the runs of the study hit this? No.* Another Claude session scanned
the text logs of the E2 runs in the study repository for it. The scripts are in `scripts/` of
the study repository (`e2_text_logs.py`, `e2_failed_calls.py`, `e2_replay_hashes.py`), and the
full result is in the folder `trace_scan/` next to this report (`trace_scan_results.txt`). In short:

- 1,057,471 tool calls were scanned: the nine GRPO training runs, the teacher collection,
  and the validation and test runs.
- `set_apn_settings` was called 3,970 times, always with an object, and every call
  succeeded. `set_network_mode_preference` was called 22,873 times, always with a string:
  22,843 calls succeeded and 30 were blocked by the shield. Neither tool has a failed call,
  and no response in any log mentions an attribute error. So the follow-on failures after a
  broken APN value did not happen either.
- All 4,794 failed calls in the logs (0.45% of the calls) are of four kinds: an invented
  tool name, an unexpected argument name, an unknown customer id, and `resume_line` on a
  line that is not suspended. By reading, each of these fails before any change.

The same session then replayed the logged episodes (`e2_replay_hashes.py`, section 8 of the
result file): a fresh E2 environment per episode, the logged calls in their order, and
τ²-bench's two database hashes taken around each call. Its result: 46,064 episodes and
1,065,244 calls (the two zero-shot validation references included); none of the 4,862
failed calls and none of the 8,155 blocked calls changed a hash; every replayed result
equals the logged one.

So in the logged runs the executed trace of E2 is "everything that had an effect", and the
warning above is a property of the code that these runs did not trigger. This is _tested_ in
the sense of P3 for these runs only, by the other session: the hashes cover what τ²-bench
keeps in its two databases, the replay used the current code and not the commit of each run,
and E1 was not looked at. What I did myself: I read the scripts and the result file,
and I ran the scan of the two tools again, with the same counts. I did not run the scan of
all failed calls or the replay again (the replay needs the study's Python environment).

#keyidea[
  In τ²-bench's telecom tools, checks come first and changes last, with exceptions. Two of
  them, the charge in `refuel_data` and `sync_tools`, raise only on inconsistent data, which
  E2 does not have. Two others, `set_apn_settings` and `set_network_mode_preference`, store an
  argument before they use it, and fail after the change when its type is wrong.
]

#failmodes[
  - *Read, not run.* I did not call a tool. The logged episodes of the study were scanned and
    replayed by another session (above)\; I repeated only the scan of the two tools.
  - *My own reading missed the two tools.* I had read the agent tools that write and relied
    on the script for the phone tools. The script cannot see an error without a `raise`
    statement. The reviewer read the phone tools one by one; I then read the two tools and
    `simulate_network_search` myself. There may be further paths of this kind that neither of
    us saw, in particular with arguments of unusual types.
  - *The script is a filter, not a proof.* It follows only calls of the form `self.f(…)`.
  - *Setup functions.* The tasks call 20 different setup functions before an episode (and
    some check functions). I read one, `suspend_line_for_overdue_bill`, the one that adds a
    bill. The reviewer read all 20 and reports that none removes a bill, a line, a plan or a
    customer, or changes an id list or the phone number of a line.
  - *The pinned commit.* All of this holds for `033bf08`, which `e2_telecom.py` names.
]

#project[
  With arguments of the right types, I found no way for a tool to change a database and
  return an error on the data that E2 uses. With a wrongly typed argument, two phone tools do
  it. A direct check would be an assertion in `_run_tool` (or a test over the logged
  episodes): if `response.error` is set, the two hashes are unchanged; the two calls above are
  the first test cases. This is an entry of
  the list in `docs/PLAN.md`.

  One more observation of the reviewer, outside this question, which I confirmed by reading:
  `connect_vpn` stores the class-level object `default_vpn_details` in the device, and the
  setup function `break_vpn` then changes this object. So after one task with a broken VPN,
  every later environment in the same process gets a poor VPN when it connects. I did not run
  it. It is in the list in `docs/PLAN.md` too.
]

#summary[
  One Lean function per Python method, on a state with four fields. A run is a list of calls
  with outcomes, driven by a model of `wrapper`. The executed trace is collected from the
  shield's answers. One run was compared with Python's output by eye. For E2, reading
  τ²-bench shows two tools that can change the state and still count as failed (Part II.9).
]

= One step at a time: `ShieldSteps.lean`

== The monitor part, with T1

#motivation The shield asks the monitor "which step rules would this call violate?". T1 of
Lean report 2 says what the monitor's values mean. Together: what the list `violated` means.

#lean[```lean
theorem mem_violated_iff (tr : List E) (e : E) (x : String) :
    x ∈ violated v spec (run v tr) e ↔
      ∃ r, r ∈ spec.stepRules ∧ r.id = x ∧ ¬ sat v (tr ++ [e]) tr.length r.formula

theorem violated_nil_iff (tr : List E) (e : E) :
    violated v spec (run v tr) e = [] ↔
      ∀ r, r ∈ spec.stepRules → sat v (tr ++ [e]) tr.length r.formula

theorem violated_ne_nil_iff (tr : List E) (e : E) :
    violated v spec (run v tr) e ≠ [] ↔
      ∃ r, r ∈ spec.stepRules ∧ ¬ sat v (tr ++ [e]) tr.length r.formula
```]

`run v tr` is the monitor state after the events `tr` (Lean report 2). In `tr ++ [e]`, the
position of `e` is `tr.length`. So: after the events `tr`, the id `x` is reported for a
proposed event `e` iff a step rule with this id is false at the position of `e`. The proof
of the first theorem is commented in the file: membership in `(l.filter p).map f`, then
`check_after_run`. The other two follow from it.

For the end rules, with `run_correct` and `run_nil` of Lean report 2:

#lean[```lean
theorem mem_endViolations_snoc (tr : List E) (e : E) (x : String) :
    x ∈ endViolations spec (run v (tr ++ [e])) ↔
      ∃ r, r ∈ spec.endRules ∧ r.id = x ∧ ¬ sat v (tr ++ [e]) tr.length r.formula

theorem mem_endViolations_nil (x : String) :
    x ∈ endViolations spec (run v ([] : List E)) ↔
      ∃ r, r ∈ spec.endRules ∧ r.id = x ∧ emptyValue r.formula = false
```]

== One method <method>

#lean[```lean
theorem Shield.propose_fst_false_iff (sh : Shield A E) (e : E) :
    (Shield.propose v spec mode sh e).1 = false ↔
      (violated v spec sh.monitor e ≠ [] ∧ mode.blocks = true)

theorem Shield.propose_blocked (sh : Shield A E) (e : E)
    (h : (Shield.propose v spec mode sh e).1 = false) :
    (Shield.propose v spec mode sh e).2 =
      { sh with
        stats := { sh.stats with calls := sh.stats.calls + 1, blocks := sh.stats.blocks + 1 }
        records := sh.records ++
          [{ event := e, violated := violated v spec sh.monitor e, blocked := true,
             changedState := false, failed := false }] }

theorem Shield.propose_allowed (sh : Shield A E) (e : E)
    (h : (Shield.propose v spec mode sh e).1 = true) :
    (Shield.propose v spec mode sh e).2 =
      { sh with
        stats := { sh.stats with calls := sh.stats.calls + 1 }
        pending := some (e, checkResult v spec sh.monitor e) }
```]

`Shield.propose_blocked` is theorem T4 for the method `propose`, for _every_ state `sh`, not
only a state reached by a run. Read the `{ sh with … }`: the fields `monitor` and `pending`
are not listed, so they are the old ones; of the counters, `calls` and `blocks` are listed.

The facts about the pending call:

#lean[```lean
theorem Shield.executed_none (sh : Shield A E) (changed : Bool) (h : sh.pending = none) :
    sh.executed spec changed = none

theorem Shield.failed_none (sh : Shield A E) (h : sh.pending = none) : sh.failed = none

theorem Shield.executed_propose (sh : Shield A E) (e : E) (changed : Bool)
    (h : (Shield.propose v spec mode sh e).1 = true) :
    ((Shield.propose v spec mode sh e).2.executed spec changed).isSome = true

theorem Shield.reset_pending (sh : Shield A E) : sh.reset.pending = sh.pending

theorem Shield.executed_after_reset (sh sh' : Shield A E) (e : E) (changed : Bool)
    (h : (Shield.propose v spec mode sh e).1 = true)
    (hx : (Shield.propose v spec mode sh e).2.reset.executed spec changed = some sh') :
    sh'.monitor = step v sh.monitor e
```]

The first two are the `AttributeError` of Python. The third (with `Shield.failed_propose`)
says that a run never meets this error. `Shield.propose_propose` (Part VII) states what two accepted `propose` in a row
do. The last one is an observation outside runs.

#warning[
  `propose`, then `reset`, then `executed` commits values that were computed _before_ the
  reset. The monitor is then in the state `step v sh.monitor e`: it remembers the old trace,
  while the counters and records were cleared. No run does this: `wrapper` never calls `reset`,
  and the environment makes a new `Shield` per episode. I report it because the docstring of
  `reset` (claim C7) does not mention the pending call. It is a property of the model that I
  read from the Python code; I did not run Python on it.
]

== One call of a run <onecall>

A run grows at its end. So the induction that fits runs goes from the right:

#lean[```lean
theorem snoc_induction {α : Type} {P : List α → Prop} (h0 : P [])
    (hs : ∀ l a, P l → P (l ++ [a])) (l : List α) : P l

theorem runCalls_snoc (calls : List (Call E)) (c : Call E) :
    runCalls v spec mode (calls ++ [c]) =
      callStep v spec mode (runCalls v spec mode calls) c
```]

To prove `P l` for every list: prove `P []`, and prove `P (l ++ [a])` from `P l`. ("snoc" is
"cons" read backwards: adding at the end.) In Lean report 2 we avoided this by generalising the
start state of a `foldl` (`describes_foldl`). Here the rule is proved once and used in every
proof about runs.

For each of the three things that can happen to the last call, two theorems: the executed
trace, and the shield. For a blocked call:

#lean[```lean
theorem execTrace_blocked (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = false) :
    execTrace v spec mode (calls ++ [c]) = execTrace v spec mode calls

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
             blocked := true, changedState := false, failed := false }] }
```]

For an accepted call whose tool raises an error:

#lean[```lean
theorem execTrace_raised (calls : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = true) (ho : c.outcome = .raised) :
    execTrace v spec mode (calls ++ [c]) = execTrace v spec mode calls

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
        pending := none }
```]

For an accepted call that runs:

#lean[```lean
theorem execTrace_ran (calls : List (Call E)) (c : Call E) (changed : Bool)
    (h : answer v spec mode calls c.event = true) (ho : c.outcome = .ran changed) :
    execTrace v spec mode (calls ++ [c]) = execTrace v spec mode calls ++ [c.event]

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
        pending := none }
```]

These six statements are long, but they are only the definitions of Part II unfolded once.
Every proof about runs has the same skeleton: `snoc_induction`, then `cases` on the answer,
then `cases` on the outcome, then a rewrite with the two theorems of the case.

#summary[
  With T1, the list `violated` means "the step rules that are false at the position of the
  proposed event". `propose` is described by three theorems, the pending call by five. One
  call of a run has three cases, each with an exact description of the trace and the shield.
]

= Theorems T2 to T5: `ShieldCorrect.lean`

== The invariant

#motivation T1 is about the monitor state `run v tr`. To use it for the shield, we must know
that the shield's monitor is in this state for the executed trace.

#lean[```lean
theorem monitor_after (calls : List (Call E)) :
    (shieldAfter v spec mode calls).monitor = run v (execTrace v spec mode calls) := by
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
          execTrace_ran v spec mode calls c changed h ho, run_snoc, ← ih]

theorem pending_after (calls : List (Call E)) :
    (shieldAfter v spec mode calls).pending = none
```]

After every run, the monitor state of the shield is the state that `run` computes for the
executed trace, and there is no pending call. The proof is the skeleton of Part III.3 with
nothing added: in two cases neither side changes, in the third both make one step
(`run_snoc` of Lean report 2). This is the only place where the proofs of T2, T3 and T5 look at
the monitor state. Their statements do not mention it.

== T3: when a call is blocked

#lean[```lean
theorem answer_false_iff (calls : List (Call E)) (e : E) :
    answer v spec mode calls e = false ↔
      mode.blocks = true ∧
        ∃ r, r ∈ spec.stepRules ∧
          ¬ sat v (execTrace v spec mode calls ++ [e]) (execTrace v spec mode calls).length
            r.formula := by
  rw [answer, Shield.propose_fst_false_iff, monitor_after, violated_ne_nil_iff]
  exact And.comm

theorem answer_true_iff (calls : List (Call E)) (e : E) :
    answer v spec mode calls e = true ↔
      (mode.blocks = true →
        ∀ r, r ∈ spec.stepRules →
          sat v (execTrace v spec mode calls ++ [e]) (execTrace v spec mode calls).length
            r.formula)
```]

*T3.* After any run, a proposed call `e` is blocked iff the mode blocks and some step rule is
false at the position of `e`, in the executed trace with `e` appended. The proof is four
rewrites: what `answer` is; when `propose` answers `false`; the invariant; T1 in the form
`violated_ne_nil_iff`.

The second theorem is the same fact for an allowed call. With the shield off, the condition
`mode.blocks = true` is false, so every call is allowed (`answer_off`).

== T2: the step rules hold on the executed trace

#lean[```lean
theorem step_rules_hold (hon : mode.blocks = true) (calls : List (Call E)) :
    ∀ i, i < (execTrace v spec mode calls).length →
      ∀ r, r ∈ spec.stepRules → sat v (execTrace v spec mode calls) i r.formula
```]

*T2.* If the mode blocks, then for every run, every step rule holds at _every_ position of
the executed trace. The proof is by induction on the run. A blocked or failed call does not
change the trace. A call that ran adds one position at the end. At the old positions, the
values are the old ones (`sat_append` of Lean report 1: a past-time formula does not see
later events), and the induction hypothesis gives them. At the new position, the shield
allowed the call, so by T3 every step rule holds there.

#keyidea[
  T2 is about every position, not only the last one. Both are true; "every position" is the
  stronger statement and the one Igor's prompt gave. It needs `sat_append`: a rule that held
  when its call ran still holds at that position after later calls.
]

== T4: blocked and failed calls <t4>

Igor's prompt asked for "exactly which counters and records do change". The table is read from
`shieldAfter_blocked`, `shieldAfter_raised` and `shieldAfter_ran` (Part III.3), with
`execTrace_blocked` and `execTrace_of_raised`:

#table(
  columns: (1.5fr, auto, auto, auto, auto, auto, 1.3fr, 1.3fr),
  stroke: 0.5pt + greyframe,
  table.header([*The call*], [*Monitor*], [*Exec. trace*], [`calls`], [`blocks`], [*e.v.*], [*h.e.*], [*New record*]),
  [is blocked], [same], [same], [+1], [+1], [same], [same], [`blocked`],
  [is allowed, raises], [same], [same], [+1], [same], [same], [same], [`failed`],
  [runs, violates nothing], [one step], [`++ [e]`], [+1], [same], [same], [same], [plain],
  [runs, violates a rule (shield off)], [one step], [`++ [e]`], [+1], [same], [+1], [+1 if `changed` and `writes e`], [plain, `violated` not empty],
)

(e.v.: the counter `executed_violations`\; h.e.: the counter `harmful_executed`.) Every call
of a run adds exactly one record. The record always has the event and the list
`violated` of the call in the monitor state before it.

#lean[```lean
theorem execTrace_of_raised (calls : List (Call E)) (c : Call E) (ho : c.outcome = .raised) :
    execTrace v spec mode (calls ++ [c]) = execTrace v spec mode calls

theorem answer_congr (calls₁ calls₂ : List (Call E)) (e : E)
    (h : execTrace v spec mode calls₁ = execTrace v spec mode calls₂) :
    answer v spec mode calls₁ e = answer v spec mode calls₂ e

theorem execTrace_append_congr (calls₁ calls₂ rest : List (Call E))
    (h : execTrace v spec mode calls₁ = execTrace v spec mode calls₂) :
    execTrace v spec mode (calls₁ ++ rest) = execTrace v spec mode (calls₂ ++ rest)

theorem execTrace_skip_blocked (calls rest : List (Call E)) (c : Call E)
    (h : answer v spec mode calls c.event = false) :
    execTrace v spec mode (calls ++ [c] ++ rest) = execTrace v spec mode (calls ++ rest)

theorem execTrace_skip_raised (calls rest : List (Call E)) (c : Call E)
    (ho : c.outcome = .raised) :
    execTrace v spec mode (calls ++ [c] ++ rest) = execTrace v spec mode (calls ++ rest)
```]

These are the consequences of T4 that do not mention the state of the shield.

- `answer_congr`: the answer to a proposed call depends only on the executed trace so far.
  Two runs with the same executed trace give the same answers. It follows from T3, because
  the right side of T3 mentions the run only through its executed trace.
- `execTrace_append_congr`: so does the rest of the run.
- `execTrace_skip_blocked`, `execTrace_skip_raised`: a blocked call, and a call whose tool
  raises an error, can be removed from a run without changing what is executed, now or later.
  In this sense such a call "has no effect". For example, a failed call of the required kind
  does not satisfy a precedence rule for a later call, because the later call gets the answer
  it would get without the failed one.
- "The same call issued again is blocked again" is the theorem `blocked_again` (Part VII).

#failmodes[
  The statements `shieldAfter_blocked` and `shieldAfter_raised` do mention the monitor state:
  T4 is a statement about the state. In them, the list `violated` of the new record is
  written with the monitor state of the shield. `mem_violated_iff` with `monitor_after` says
  what this list contains in terms of `sat`.
]

== T5: what `executed_violations` counts

#lean[```lean
theorem executedViolations_eq (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.executedViolations =
      countBelow
        (fun i => ∃ r, r ∈ spec.stepRules ∧ ¬ sat v (execTrace v spec mode calls) i r.formula)
        (execTrace v spec mode calls).length

theorem answer_off (hoff : mode.blocks = false) (calls : List (Call E)) (e : E) :
    answer v spec mode calls e = true

theorem execTrace_off (hoff : mode.blocks = false) (calls : List (Call E)) :
    execTrace v spec mode calls =
      (calls.filter (fun c => c.outcome != .raised)).map (·.event)
```]

*T5.* After any run, the counter `executedViolations` equals the number of positions of the
executed trace at which some step rule is false. The count is `countBelow` of Lean report 3:
`countBelow P n` is the number of positions `j < n` with `P j`. No new definition was needed.

Three remarks on the statement.

+ *A position counts once,* also when two rules are false there. This is not a choice of
  mine: Python adds one per call (`if result.violated: … += 1`), so the theorem would be false
  with any other reading. In the example run, the second call violates R1 and R3 and adds one.
+ *The theorem holds in every mode,* not only with the shield off. With the shield on, both
  sides are zero (`executedViolations_on`, Part VII). I state the general form because it is stronger and its proof is
  the same.
+ *With the shield off,* the executed trace is simply all calls whose tool did not raise an
  error (`execTrace_off`), so T5 then counts over these.

The proof is the induction on the run. In the case "ran", the trace grows by one position.
Below it, the count on the new trace equals the count on the old one, because the traces
agree there (`countBelow_congr` with `sat_append`). The new position adds one to the count
iff some step rule is false there, and one to the counter iff `violated` is not empty: the
same condition, by `violated_ne_nil_iff`.

#summary[
  T3: blocked iff the mode blocks and a step rule would be false at the new position. T2:
  with the shield on, all step rules hold at all positions of the executed trace. T4: a
  blocked or failed call changes `calls`, for a blocked call also `blocks`, and adds one
  record; it can be removed from the run without changing what is executed. T5:
  `executed_violations` is the number of positions of the executed trace with a false step
  rule. T2, T3 and T5 are stated with `sat` on the executed trace\; T4 describes the state and
  the executed trace.
]

= Records, counters, `end_violations`, `step_violations`

== Records and the counters `calls` and `blocks`

#lean[```lean
theorem records_trace (calls : List (Call E)) :
    ((shieldAfter v spec mode calls).records.filter (fun r => !(r.blocked || r.failed))).map
      (·.event) = execTrace v spec mode calls

theorem calls_eq_length_records (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.calls =
      (shieldAfter v spec mode calls).records.length

theorem blocks_eq_length_blocked (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.blocks =
      ((shieldAfter v spec mode calls).records.filter (·.blocked)).length
```]

The records that are neither blocked nor failed, read in order, give the executed trace. So
an analysis that reads `records` sees the trace that T2 to T5 are about. `calls` is the
number of records: every call of a run, blocked, failed or executed. `blocks` is the number
of blocked records.

== `end_violations`

#lean[```lean
theorem endViolations_after_snoc (calls : List (Call E)) (tr : List E) (e : E) (x : String)
    (h : execTrace v spec mode calls = tr ++ [e]) :
    x ∈ (shieldAfter v spec mode calls).endViolations spec ↔
      ∃ r, r ∈ spec.endRules ∧ r.id = x ∧ ¬ sat v (tr ++ [e]) tr.length r.formula := by
  rw [Shield.endViolations, monitor_after, h, mem_endViolations_snoc]
```]

If the executed trace is not empty, write it as `tr ++ [e]`. Then `end_violations` returns
the ids of the end rules that are false at its last position. This is T1 (`run_correct`)
through the invariant. If the executed trace is empty, the ids are those of the end rules
whose value is false under the convention `emptyValue` of Lean report 2 (`endViolations_after_nil`, Part VII). The executed
trace is also empty after a run in which every call was blocked or failed.

== `step_violations` and T5

#lean[```lean
theorem mem_stepViolations_iff (calls : List (Call E)) (x : String) :
    x ∈ (shieldAfter v spec mode calls).stepViolations ↔
      ∃ i, i < (execTrace v spec mode calls).length ∧
        ∃ r, r ∈ spec.stepRules ∧ r.id = x ∧
          ¬ sat v (execTrace v spec mode calls) i r.formula

theorem executedViolations_le_length_stepViolations (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stats.executedViolations ≤
      (shieldAfter v spec mode calls).stepViolations.length

theorem stepViolations_nil_iff (calls : List (Call E)) :
    (shieldAfter v spec mode calls).stepViolations = [] ↔
      (shieldAfter v spec mode calls).stats.executedViolations = 0
```]

An id is in `step_violations` iff a step rule with this id is false at some position of the
executed trace. Does the list agree with T5? In this sense:

- The list is empty iff the counter is zero.
- The list is at least as long as the counter is large.
- They are _not_ equal in general. A call that ran and violates two rules adds two ids to
  the list and one to the counter. In the example run: six ids, counter four. The length of
  `step_violations` counts pairs (position, violated rule); `executed_violations` counts
  positions.

Not proved: how often an id repeats in `step_violations`, and the order of the ids. Both are
fixed by the definitions.

#project[
  If an analysis of the study reports "number of violations", it matters which of the two
  numbers it uses. They are equal when no executed call violates two step rules, in
  particular for a specification with one step rule. By reading: `score_episode` in
  `envs/e1.py` and `envs/e2_telecom.py` computes its `step_violations` as the number of
  records that are neither blocked nor failed and have a non-empty `violated`. That is the
  number of positions, the reading of T5, and not the length of `Shield.step_violations()`.
  These two functions are not modelled.
]

#summary[
  `records` contains the executed trace. `calls` and `blocks` count records. `end_violations`
  is T1 for the end rules, with `emptyValue` on an empty executed trace. `step_violations`
  and `executed_violations` agree on "none", and differ when one call violates several rules.
]

= T3 with a pattern, and the docstring claims

== The shield and `precedence`

#motivation T3 speaks about `sat` of a formula. For a rule built by a pattern, Lean report 3 says
what `sat` means. Together: when a call is blocked, in terms of events only.

#lean[```lean
theorem answer_false_iff_single (calls : List (Call E)) (e : E) (r : Rule A)
    (hspec : spec.stepRules = [r]) :
    answer v spec mode calls e = false ↔
      mode.blocks = true ∧
        ¬ sat v (execTrace v spec mode calls ++ [e]) (execTrace v spec mode calls).length
          r.formula

theorem precedence_blocked_iff (calls : List (Call E)) (e : E) (r : Rule A) (a b : A)
    (hspec : spec.stepRules = [r]) (hr : r.formula = precedence (.atom a) (.atom b)) :
    answer v spec mode calls e = false ↔
      mode.blocks = true ∧ v a e = true ∧
        ∀ e', e' ∈ execTrace v spec mode calls → ¬ v b e' = true := by
  rw [answer_false_iff_single v spec mode calls e r hspec, hr, precedence_iff, sat_atom_last,
    exists_sat_atom_before]
  rw [Classical.not_imp, not_exists]
  simp only [not_and]
```]

Let the only step rule be `precedence a b` for two atoms. Then a call `e` is blocked iff the
mode blocks, `e` is a trigger call (the atom `a` holds on it), and no executed event is a
required call (atom `b`). "Executed" is the point: blocked and failed calls of the kind `b`
do not count, because they are not in the executed trace.

The proof is a chain of rewrites: T3 for one rule; the formula of the rule; `precedence_iff`
of Lean report 3; the two bridges from positions to events of Lean report 3, Part V. What is left is
logic: "not (p implies q)" is "p and not q" (`Classical.not_imp`), and "there is no …" is
"for all …, not" (`not_exists`, `not_and`).

The hypothesis `hspec` says that the specification has one step rule. With more rules, a
call can also be blocked by another rule, so only one direction holds: `precedence_blocks`. The same
example for `absence_after` is `absenceAfter_blocked_iff` (both in Part VII).

== The docstring claims, checked <checked>

The claims are those of Part I.4. "Proved" means: a Lean theorem about the model.

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Claim*], [*Result*]),
  [C1. Blocked: state unchanged, blocked again], [Proved for the model: `Shield.propose_blocked`, `execTrace_blocked`, `shieldAfter_blocked`. "Blocked again": `blocked_again`. It holds as long as no call was executed in between: the answer depends only on the executed trace (`answer_congr`). After an executed call, the same event may be allowed (precedence: after the required call ran). "Sees only executed calls" is about the monitor; the records and `calls` include every proposed call. The module docstring of `monitor.py` repeats the claim.],
  [C2. Modes], [`off`: every call is allowed (`answer_off`), and violations are counted (T5). Blocking modes: T3 and T2.],
  [C3. `calls`], [*Less precise than the theorems.* `calls` also counts calls that the shield allowed and whose tool raised an error (`shieldAfter_raised`, `calls_eq_length_records`). The docstring says "executed and blocked".],
  [C3. `blocks`], [Proved: `blocks_eq_length_blocked`.],
  [C3. `executed_violations`], [Proved: T5. "Only possible with the shield off": `executedViolations_on`. A call that violates several rules counts once.],
  [C3. `harmful_executed`], [*Less precise than the code.* The code counts a violating call that ran and changed the state only if its tool is in `spec.writes` (so does the model, and the docstring of `Spec.writes` says so). The docstring of the counter does not name this condition. No theorem says what it counts: only an upper bound is proved (`harmful_le_executedViolations`).],
  [C4. `violated`, `failed`], [`violated` "in the state before the call": by the three `shieldAfter_…` theorems. A failed call is not in the trace: `execTrace_of_raised`. "No effect" is an assumption about the tools.],
  [C5. "then call `executed`"], [*Less precise.* `wrapper` calls `failed` when the tool raises. The docstring does not say what happens if neither is called: the next accepted `propose` overwrites the pending call, and the first call has no record (`Shield.propose_propose`).],
  [C6. Failed call], [Proved for the model: not in the trace (`execTrace_of_raised`); satisfies no rule for later calls (`execTrace_skip_raised`); the counters other than `calls` do not change (`shieldAfter_raised`); not in `step_violations` (`stepViolations_raised`); stays in `records` and `calls`. One detail: its record keeps the list `violated`, which can be non-empty with the shield off. "Had no effect" is assumed, not checked: `wrapper` does not compare `_state_version` after an exception.],
  [C7. `reset`], [*Incomplete.* It clears the three things it names (by the definition) and keeps a pending call (`Shield.reset_pending`, `Shield.executed_after_reset`). Not reachable through `wrapper`.],
  [C8. `end_violations`], [Proved for a non-empty executed trace (`endViolations_after_snoc`). For an empty one, the convention `emptyValue` decides (`endViolations_after_nil`); the docstring of `Monitor.end_violations` says so, the one of `Shield.end_violations` does not.],
  [C9. `step_violations`], [Proved as membership: `mem_stepViolations_iff`. Repeats and order by the definition only.],
  [C10. Step rules are enforced], [Proved for the blocking modes: T2.],
  [C11. `Monitor.allowed`], [Proved: `mem_allowed_iff` says what `allowed` keeps, in terms of `sat`, for the monitor state `run v tr`. That these are the candidates the shield would not block follows with `monitor_after` and `answer_true_iff` for the blocking modes; no theorem states this link. With the shield off nothing is blocked, and `allowed` still filters.],
)

The docstrings of `executed` and `failed` say "the call accepted by the last `propose`".
More exactly it is the last _accepted_ `propose`: a blocked `propose` in between leaves the
pending call (`Shield.propose_blocked`). This cannot happen in a run.

#project[
  No claim was found false for the way the study uses the shield (through `wrapper`, one
  shield per episode). Five docstrings are less precise than the theorems or the code
  (`calls`, `harmful_executed`, `propose` with `executed` and `failed`, `reset`,
  `Shield.end_violations`), and one statement is an assumption about the tools ("a failed
  call had no effect"). I added these six entries to the list in `docs/PLAN.md` and changed
  nothing in the study repository.
]

#summary[
  With one precedence rule, "blocked" means: the shield is on, the call is a trigger, and no
  required call was executed. The docstring claims hold for runs; six points go to the list
  of docstrings to clarify.
]

= Nine more theorems

== Where they stand

#motivation Parts III to VI referred to nine theorems without their proofs: two in
`LtlShield/ShieldSteps.lean` and seven in `LtlShield/ShieldCorrect.lean`. This part gives
their statements in words and their proofs. No other theorem of this step uses them, except
that `stepViolations_on` uses `executedViolations_on`.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let w = 3.9
    let h = 0.9
    let t(b) = text(size: 8.5pt, b)
    node((-4.6, 4.5), w, h, "vn", t[`violated_nil_iff`])
    node((0, 4.5), w, h, "pa", t[`propose_allowed`])
    node((4.6, 4.5), w, h, "inv", t[`monitor_after`])
    node((-4.6, 3), w, h, "t22", t[`mem_allowed_iff`], frame: okframe, back: okback)
    node((0, 3), w, h, "t23", t[`propose_propose`], frame: okframe, back: okback)
    node((4.6, 3), w, h, "t27", t[`endViolations_after_nil`], frame: okframe, back: okback)
    node((-4.6, 1), w, h, "t3", t[T3 `answer_false_iff`])
    node((0, 1), w, h, "t2", t[T2 `step_rules_hold`])
    node((4.6, 1), w, h, "t5", t[T5 `executedViolations_eq`])
    node((-6.1, -0.7), 3.1, h, "t24", t[`blocked_again`], frame: okframe, back: okback)
    node((-2.9, -0.7), 3.1, h, "t29", t[`precedence_blocks`], frame: okframe, back: okback)
    node((2.3, -0.7), w, h, "t25", t[`executedViolations_on`], frame: okframe, back: okback)
    node((-4.6, -2.4), w, h, "t30", t[`absenceAfter_blocked_iff`], frame: okframe, back: okback)
    node((2.3, -2.4), w, h, "t28", t[`stepViolations_on`], frame: okframe, back: okback)
    node((6.6, -2.4), 3.4, h, "t26", t[`harmful_le_…`], frame: okframe, back: okback)
    line("vn.south", "t22.north", mark: arr)
    line("pa.south", "t23.north", mark: arr)
    line("inv.south", "t27.north", mark: arr)
    line("t3.east", "t2.west", mark: arr)
    line("t3.south", "t24.north", mark: arr)
    line("t3.south", "t29.north", mark: arr)
    line("t3.south", "t30.north", mark: arr)
    line("t2.south", "t25.north", mark: arr)
    line("t5.south", "t25.north", mark: arr)
    line("t25.south", "t28.north", mark: arr)
  }),
  [The nine theorems of this part (green) and the theorems they build on (blue). An arrow
    means "is used in the proof of". `harmful_le_executedViolations` is an induction on the run and uses the three `shieldAfter_…`
    theorems. T3 also uses `monitor_after`.],
)

== The theorems and their proofs

*`mem_allowed_iff`* (`ShieldSteps.lean`): after the events `tr`, `allowed` keeps exactly the
candidates for which every step rule holds at their position. One line of rewrites:
`allowed` is unfolded, then `List.mem_filter` (`x ∈ l.filter p ↔ x ∈ l ∧ p x = true`),
`List.isEmpty_iff` (`l.isEmpty = true ↔ l = []`) and `violated_nil_iff`. After the last
rewrite both sides are the same.

*`Shield.propose_propose`* (`ShieldSteps.lean`): two accepted `propose` in a row. The second
replaces the first as the pending call, `calls` has grown by two, and no record was added.
`Shield.propose_allowed` rewrites `(Shield.propose … sh e).2` into its explicit form when the
answer is `true`. The proof rewrites the outer `propose` first, then the inner one. The goal
is then an equation between two explicit structures that compute to the same value
(`calls + 1 + 1` and `calls + 2`), and `rw` closes it by `rfl`.

*`blocked_again`*: if the shield blocks the call `c` after a run, it blocks the same event
again right after. This is the claim of the module docstring.
`answer_congr v spec mode (calls ++ [c]) calls c.event hEq` is the equation
`answer … (calls ++ [c]) c.event = answer … calls c.event`, if `hEq` proves that the two runs
have the same executed trace. `execTrace_blocked v spec mode calls c h` is such a proof.

*`executedViolations_on`*: if the mode blocks, `executedViolations` is zero.
`rw [executedViolations_eq]` (T5) turns the goal into `countBelow … = 0`. With
`countBelow_eq_zero` the goal becomes "at no position `j` below the length does the property
hold". A rule `r` that is false at `j` contradicts T2
(`step_rules_hold v spec mode hon calls j hj r hr`).

*`harmful_le_executedViolations`*: after a run, `harmfulExecuted` is at most
`executedViolations`. An induction on the run with the skeleton of
`calls_eq_length_records`. In the cases "blocked" and "raised", `shieldAfter_blocked` or
`shieldAfter_raised` shows that the two counters are unchanged. In the case "ran", after
`shieldAfter_ran` the goal contains the `if` on `violated`. If nothing is violated, the
counters are the old ones. Otherwise `executedViolations` grows by one and `harmfulExecuted`
by one or by nothing (the inner `if changed && …`), and `omega` finishes both branches.

*`endViolations_after_nil`*: `end_violations` after a run with an empty executed trace. The
proof of `endViolations_after_snoc` with one name changed: `mem_endViolations_nil` in place
of `mem_endViolations_snoc`.

*`stepViolations_on`*: if the mode blocks, `step_violations` is empty. One line: the direction
`.mpr` of `stepViolations_nil_iff` turns a proof of `… executedViolations = 0` into a proof of
the goal, and `executedViolations_on` gives that proof.

*`precedence_blocks`*: with any number of step rules, a trigger call with no executed required
call is blocked, if the mode blocks and `precedence a b` is one of the rules. After
`rw [answer_false_iff]` (T3) the goal is a conjunction with an `∃` inside. The mode, the rule
and its membership are given, which leaves `¬ sat … r.formula`. As in Part VI.1:
`rw [hr, precedence_iff, sat_atom_last, exists_sat_atom_before]`. The goal is then
`¬ (v a e = true → ∃ e', e' ∈ … ∧ v b e' = true)`, and the hypotheses contradict the
implication.

*`absenceAfter_blocked_iff`*: with the only step rule `absenceAfter a b`, a call is blocked iff
the mode blocks, it is a trigger call, and some executed event is of the kind `b`. The proof
follows `precedence_blocked_iff` and uses `absenceAfter_iff` of Lean report 3. It starts with
`rw [answer_false_iff_single v spec mode calls e r hspec, hr, absenceAfter_iff, sat_atom_last, Classical.not_imp]`.
The left side is then
`mode.blocks = true ∧ v a e = true ∧ ¬ ∀ j, j < … → ¬ sat … j (.atom b)`. The bridge
`exists_sat_atom_before` has `∃ j, j < … ∧ sat …` on its left, which is not in the goal yet.
The proof rewrites the _right_ side of the goal backwards with the bridge and then turns
`¬ ∀ j, j < n → ¬ P j` into `∃ j, j < n ∧ P j`.

#summary[
  Nine theorems complete the step: what `allowed` keeps, two accepted `propose` in a row,
  "blocked again", zero violations and no `step_violations` with the shield on, the bound on
  `harmful_executed`, `end_violations` on an empty executed trace, and two more examples of T3
  with a pattern.
]

= State, decisions, next step

== What is proved, tested and trusted now

- *Proved* (Lean theorems about the model, `#print axioms` shows no `sorryAx`): everything of
  Lean reports 1 to 3 (the twelve laws, T1, the 35 theorems about patterns and the count), and in
  this step 66 theorems: the nine of Part VII and the following 57.
  - `ShieldSteps.lean` (30): `mem_stepRules`, `mem_endRules`, `commit_checkResult`,
    `mem_violated_iff`, `violated_nil_iff`, `violated_ne_nil_iff`, `mem_endViolations_snoc`,
    `mem_endViolations_nil`, `Shield.propose_violating`, `Shield.propose_other`,
    `Shield.propose_fst_false_iff`, `Shield.propose_blocked`, `Shield.propose_allowed`,
    `Shield.executed_none`, `Shield.failed_none`, `Shield.executed_propose`,
    `Shield.failed_propose`, `Shield.reset_pending`, `Shield.executed_after_reset`,
    `snoc_induction`, `runCalls_snoc`, `callStep_blocked`, `callStep_raised`, `callStep_ran`,
    and the six `execTrace_…` / `shieldAfter_…` theorems of Part III.3 (counted as six).
  - `ShieldCorrect.lean` (27): `monitor_after`, `pending_after`, `answer_false_iff` (T3),
    `answer_true_iff`, `step_rules_hold` (T2), `answer_congr`, `execTrace_of_raised`,
    `execTrace_append_congr`, `execTrace_skip_blocked`, `execTrace_skip_raised` (T4, with
    `Shield.propose_blocked`, `shieldAfter_blocked`, `shieldAfter_raised`),
    `countBelow_congr`, `countBelow_eq_zero`, `executedViolations_eq` (T5), `answer_off`,
    `execTrace_off`, `records_trace`, `calls_eq_length_records`, `blocks_eq_length_blocked`,
    `endViolations_after_snoc`, `stepViolations_blocked`, `stepViolations_raised`,
    `stepViolations_ran`, `mem_stepViolations_iff`,
    `executedViolations_le_length_stepViolations`, `stepViolations_nil_iff`,
    `answer_false_iff_single`, `precedence_blocked_iff`.
- *Open* (`sorry`): none. `scripts/check.sh` reports no theorem that depends on `sorry`.
- *Tested*: only a hand comparison, weaker than a test in the sense of P3. One specification
  and one run of eight calls, in three modes (Part II.7): the output of the Python shield,
  copied into 14 Lean examples that the build checks by computation. For this I ran the
  Python shield once with the system Python, without writing into the study repository.
  Nothing else was tested.
- *Trusted*:
  - `Formula.lean`, `Semantics.lean`, `countBelow` in `Count.lean`\; Lean's kernel;
  - that `Shield.lean` matches the Python code (read side by side, Part II; one run; to be
    tested in M6). In particular the definitions `callStep`, `runCalls` and `execTrace`,
    through which T2 to T5 are read;
  - that `wrapper` is the only caller of `propose`, `executed` and `failed`, and that every
    episode starts with a new `Shield`, that no other code touches the monitor of a shield,
    and that no tool calls another wrapped tool (text search and reading in `src/` of the
    study repository; tests and scripts are outside: one test calls `propose` and `executed`
    directly);
  - that a tool which raises an error changed nothing, and that the environment's flag
    `changed_state` is right (facts about the environments, outside the model). For E2 the
    first is known to fail for two tools with wrongly typed arguments (Part II.9);
  - `writes` as a function on events; the message text and everything else of Part II.6;
  - as before: that `Monitor.lean` and `Patterns.lean` match the Python code, the order and
    indexing of subformulas, `_empty_value`, the assumptions about atoms.

== Decisions waiting for Igor

+ *The statements of this step.* To be read critically: T2, T3, T5 (Part IV), the T4 statements
  (`Shield.propose_blocked`, `shieldAfter_blocked`, `shieldAfter_raised`, `execTrace_blocked`,
  `execTrace_of_raised`, `answer_congr`) and the definitions of Part II.5. Once Igor
  accepts them, rule P1 freezes the statements.
+ *T5 for every mode.* Igor's prompt said "with the shield off". I stated T5 without this
  hypothesis. The alternative is the hypothesis in the statement.
+ *T4 mentions the state.* Igor's prompt asked that no theorem mentions the monitor state. T2,
  T3 and T5 do not. The T4 statements about the shield do (Part IV.4). The state-free forms are
  `answer_congr` and the two `execTrace_skip_…` theorems. The others could be
  restated, for example with `run v (execTrace …)` in place of the monitor field.
+ *`Spec` has a second field.* Igor's prompt described a specification as a list of rules. The
  model adds `writes : E → Bool` for the counter `harmful_executed`. The alternative is to
  drop this counter and `writes` from the model.
+ *The count of `harmful_executed`.* Only an upper bound is stated. An exact statement needs
  the flag `changed` per executed position. To decide: whether it is wanted.
+ *The docstring list* (`docs/PLAN.md`) has six new entries (Part VI.2). Nothing was
  changed in the study repository. The entry about `reset` and the pending call could also be
  a one-line code change (`reset` deletes `_pending`); Igor's decision at the end of the
  analysis.
+ *`step_violations` against `executed_violations`* (Part V.3): they differ for calls that
  violate two rules. `score_episode` counts positions (by reading). To decide: whether I look at
  the rest of the analysis code.
+ *"A failed call had no effect" in E2* (warning in Part II.6): can a τ²-bench tool change
  the database and return an error? This is a question about the study's environment, not
  about the Lean model. Part II.9 answers it by reading: yes. With arguments of the right
  types I found no way\; with a wrongly typed argument, `set_apn_settings` and
  `set_network_mode_preference` change the phone's state and return an error. The logged E2
  runs contain no such call (result in `trace_scan/`). To decide: whether an assertion for it
  goes into the study's code\; it is in the list of `docs/PLAN.md`.

== Next step

Step M6 (differential tests): the Lean monitor, and now also the Lean
shield, compiled to an executable, and a Hypothesis harness that compares them with the
Python code on generated specifications and runs. This turns the "trusted: the model matches
the Python code" items into "tested".

#summary[
  The shield protocol is modelled, and T2 to T5 are proved for the model: 66 new theorems.
  With the shield on, the executed trace satisfies every
  step rule at every position. A call is blocked exactly when it would break one. Blocked and
  failed calls leave the monitor and the trace as they are. `executed_violations` counts the
  positions with a false step rule. No docstring claim is false for runs; six points are
  noted for clarification.
]
