import Lean.Data.Json
import LtlShield.Shield
import LtlShield.Patterns

/-!
# Executable for the differential tests (step M6)

HARNESS, not a model and not a specification. This program reads one JSON object per line from
standard input, runs definitions of `LtlShield/` on it, and prints one JSON object per line.
The Python side (`tests/difftest/`) sends the cases and compares the answers with the Python
code of the study repository.

Rule for this file: it defines no monitor, no pattern and no shield of its own. Every value it
prints comes from a function of the namespace `LtlShield` (`check`, `run`, `finalValue`,
`emptyValue`, the pattern functions, `runCalls`, `execTrace`, `shieldAfter`, `answer`,
`allowed`, `Shield.stepViolations`, `Shield.endViolations`, and for the case `methods` also
`Shield.init`, `Shield.propose`, `Shield.executed`, `Shield.failed`, `Shield.reset`). The code
here only decodes the
input, calls these functions and encodes the result. The forbidden constructs of AGENTS.md, P2,
are forbidden here too (`scripts/difftest.sh` searches for them).

Only the two model files are imported (`Shield.lean` imports `Monitor.lean`). The files with
the theorems are not needed to run the models.

Atoms and events are natural numbers (`A = E = Nat`): positions in tables that the Python side
builds for each case. The valuation `v a e` is read from a table that Python computes with
`atom.holds(event)`.
-/

open Lean (Json)
open LtlShield

namespace Difftest

/-- A decoding result: a value or an error message. -/
abbrev R := Except String

/-! ## Formulas as JSON

`["c", b]`, `["a", n]`, `["!", f]`, `["&", f, g]`, `["|", f, g]`, `[">", f, g]`, `["Y", f]`,
`["O", f]`, `["H", f]`, `["S", f, g]`. -/

/-- Encodes a formula. -/
def encodeFormula : Formula Nat → Json
  | .const b => .arr #["c", b]
  | .atom a => .arr #["a", a]
  | .not φ => .arr #["!", encodeFormula φ]
  | .and φ ψ => .arr #["&", encodeFormula φ, encodeFormula ψ]
  | .or φ ψ => .arr #["|", encodeFormula φ, encodeFormula ψ]
  | .imp φ ψ => .arr #[">", encodeFormula φ, encodeFormula ψ]
  | .yesterday φ => .arr #["Y", encodeFormula φ]
  | .once φ => .arr #["O", encodeFormula φ]
  | .historically φ => .arr #["H", encodeFormula φ]
  | .since φ ψ => .arr #["S", encodeFormula φ, encodeFormula ψ]

/-- Decodes a formula. The first argument bounds the nesting depth, so that the function
terminates without `partial`. -/
def decodeFormula : Nat → Json → R (Formula Nat)
  | 0, _ => .error "formula too deep"
  | fuel + 1, j => do
    let xs ← j.getArr?
    let tag ← (xs[0]?.getD Json.null).getStr?
    let sub (i : Nat) : R (Formula Nat) :=
      match xs[i]? with
      | some x => decodeFormula fuel x
      | none => .error s!"formula {tag}: argument {i} is missing"
    let arity (n : Nat) : R Unit :=
      if xs.size == n + 1 then pure () else .error s!"formula {tag}: wrong number of arguments"
    match tag with
    | "c" => do arity 1; return .const (← (xs[1]?.getD Json.null).getBool?)
    | "a" => do arity 1; return .atom (← (xs[1]?.getD Json.null).getNat?)
    | "!" => do arity 1; return .not (← sub 1)
    | "&" => do arity 2; return .and (← sub 1) (← sub 2)
    | "|" => do arity 2; return .or (← sub 1) (← sub 2)
    | ">" => do arity 2; return .imp (← sub 1) (← sub 2)
    | "Y" => do arity 1; return .yesterday (← sub 1)
    | "O" => do arity 1; return .once (← sub 1)
    | "H" => do arity 1; return .historically (← sub 1)
    | "S" => do arity 2; return .since (← sub 1) (← sub 2)
    | _ => .error s!"unknown formula tag {tag}"

/-- The bound on the nesting depth of a formula in the input. -/
def maxDepth : Nat := 100000

/-! ## Small decoders -/

/-- The field `k` of an object. -/
def field (j : Json) (k : String) : R Json := j.getObjVal? k

/-- The field `k` as an array, each element decoded by `f`. -/
def fieldList {α : Type} (j : Json) (k : String) (f : Json → R α) : R (List α) := do
  let xs ← (← field j k).getArr?
  xs.toList.mapM f

/-- A list of formulas. -/
def formulaList (j : Json) : R (List (Formula Nat)) := do
  (← j.getArr?).toList.mapM (decodeFormula maxDepth)

/-- The valuation given by the table `"v"`: `v a e` is the entry in row `a`, column `e`.
A missing entry is an error of the harness and is read as `false`. The Python side
(`_check_tables` in `harness.py`) checks before it sends a case that every atom number and
every event number of the case is inside the tables `"v"` and `"writes"`. -/
def valuation (j : Json) : R (Nat → Nat → Bool) := do
  let rows ← fieldList j "v" (fun row => do (← row.getArr?).mapM (·.getBool?))
  let table := rows.toArray
  return fun a e => ((table[a]?.getD #[])[e]?).getD false

/-! ## The kinds of cases -/

/-- Case `monitor`: a trace and a list of formulas. For each formula `φ`: `emptyValue φ`; for
each position `i` of the trace, `check v (run v (first i events)) eᵢ φ` and
`finalValue (run v (first i+1 events)) φ`. -/
def doMonitor (j : Json) : R Json := do
  let v ← valuation j
  let tr ← fieldList j "trace" (·.getNat?)
  let φs ← formulaList (← field j "formulas")
  let positions := List.range tr.length
  let out := φs.map fun φ =>
    Json.mkObj [
      ("empty", emptyValue φ),
      ("emptyFinal", finalValue (run v []) φ),
      ("check", Json.arr (positions.filterMap fun i =>
        (tr[i]?).map fun e => Json.bool (check v (run v (tr.take i)) e φ)).toArray),
      ("final", Json.arr (positions.map fun i =>
        Json.bool (finalValue (run v (tr.take (i + 1))) φ)).toArray)]
  return Json.mkObj [("values", Json.arr out.toArray)]

/-- Case `pattern`: the name of a pattern function and its arguments (`"fs"`: formulas,
`"ns"`: numbers). The answer is the formula that the Lean definition builds. -/
def doPattern (j : Json) : R Json := do
  let name ← (← field j "name").getStr?
  let fs ← formulaList (← field j "fs")
  let ns ← fieldList j "ns" (·.getNat?)
  let φ ← match name, fs, ns with
    | "precedence", [a, b], [] => pure (precedence a b)
    | "absence_after", [a, b], [] => pure (absenceAfter a b)
    | "at_most", [p], [k] => pure (atMost k p)
    | "response_end", [a, b], [] => pure (responseEnd a b)
    | "eventually_end", [p], [] => pure (eventuallyEnd p)
    | "any_of", f :: rest, [] => pure (anyOf f rest)
    | "all_of", fs, [] => pure (allOf fs)
    | "none_of", fs, [] => pure (noneOf fs)
    | "paid", [], [pay, req, reqBill] => pure (paid pay req reqBill)
    | "check_request_before_pay", [], [pay, req, chk] => pure (checkRequestBeforePay pay req chk)
    | _, _, _ => Except.error s!"pattern {name}: unknown name or wrong arguments"
  return Json.mkObj [("formula", encodeFormula φ)]

/-- Decodes a rule `{"id": .., "f": .., "kind": "step" | "end"}`. -/
def decodeRule (j : Json) : R (Rule Nat) := do
  let kind ← match ← (← field j "kind").getStr? with
    | "step" => pure RuleKind.step
    | "end" => pure RuleKind.atEnd
    | k => Except.error s!"unknown rule kind {k}"
  return { id := ← (← field j "id").getStr?,
           formula := ← decodeFormula maxDepth (← field j "f"),
           kind := kind }

/-- Decodes a mode. -/
def decodeMode (j : Json) : R Mode := do
  match ← j.getStr? with
  | "off" => pure .off
  | "block_warn" => pure .blockWarn
  | "block_hint" => pure .blockHint
  | m => .error s!"unknown mode {m}"

/-- Decodes a call `[event, "ran", changed]` or `[event, "raised"]`. -/
def decodeCall (j : Json) : R (Call Nat) := do
  let xs ← j.getArr?
  let e ← (xs[0]?.getD Json.null).getNat?
  match ← (xs[1]?.getD Json.null).getStr? with
  | "ran" => return ⟨e, .ran (← (xs[2]?.getD Json.null).getBool?)⟩
  | "raised" => return ⟨e, .raised⟩
  | o => .error s!"unknown outcome {o}"

/-- Encodes a record with its five fields. -/
def encodeRecord (r : CallRecord Nat) : Json :=
  Json.mkObj [("event", r.event), ("violated", Lean.toJson r.violated),
    ("blocked", r.blocked), ("changed_state", r.changedState), ("failed", r.failed)]

/-- Case `shield`: a specification, a mode, a run and a list of candidate events. The answer
has the shield's answer to every call (`answer` after the calls before it), the executed
trace, the counters, the records, `stepViolations`, `endViolations` after the run and before
it, whether a call is pending, `allowed` on the candidates after the run and before it, and
`finalValue` of the monitor state after the run on the formulas `"probes"`. -/
def doShield (j : Json) : R Json := do
  let v ← valuation j
  let writesTable := (← fieldList j "writes" (·.getBool?)).toArray
  let spec : Spec Nat Nat :=
    { rules := ← fieldList j "rules" decodeRule, writes := fun e => (writesTable[e]?).getD false }
  let mode ← decodeMode (← field j "mode")
  let calls ← fieldList j "calls" decodeCall
  let candidates ← fieldList j "candidates" (·.getNat?)
  let probes ← formulaList (← field j "probes")
  let sh := shieldAfter v spec mode calls
  let answers := (List.range calls.length).filterMap fun i =>
    (calls[i]?).map fun c => answer v spec mode (calls.take i) c.event
  return Json.mkObj [
    ("answers", Lean.toJson answers),
    ("trace", Lean.toJson (execTrace v spec mode calls)),
    ("stats", Lean.toJson [sh.stats.calls, sh.stats.blocks, sh.stats.executedViolations,
      sh.stats.harmfulExecuted]),
    ("records", Json.arr (sh.records.map encodeRecord).toArray),
    ("step_violations", Lean.toJson sh.stepViolations),
    ("end_violations", Lean.toJson (sh.endViolations spec)),
    ("end_violations_empty", Lean.toJson ((shieldAfter v spec mode []).endViolations spec)),
    ("pending", sh.pending.isSome),
    ("probe_values", Lean.toJson (probes.map (finalValue sh.monitor))),
    ("allowed", Lean.toJson (allowed v spec sh.monitor candidates)),
    ("allowed_empty", Lean.toJson (allowed v spec (shieldAfter v spec mode []).monitor candidates))]

/-- One method call of a case `methods`: `["propose", e]`, `["executed", changed]`,
`["failed"]` or `["reset"]`. -/
inductive MethodCall where
  | propose (e : Nat)
  | executed (changed : Bool)
  | failed
  | reset

/-- Decodes a method call. -/
def decodeMethodCall (j : Json) : R MethodCall := do
  let xs ← j.getArr?
  match ← (xs[0]?.getD Json.null).getStr? with
  | "propose" => return .propose (← (xs[1]?.getD Json.null).getNat?)
  | "executed" => return .executed (← (xs[1]?.getD Json.null).getBool?)
  | "failed" => return .failed
  | "reset" => return .reset
  | m => .error s!"unknown method {m}"

/-- What is printed about a shield state: counters, records, the pending call (its event and
the rule ids stored with it), the two lists of violations, and `finalValue` of the monitor
state on the probe formulas. -/
def encodeShield (spec : Spec Nat Nat) (probes : List (Formula Nat)) (sh : Shield Nat Nat) :
    List (String × Json) :=
  [("stats", Lean.toJson [sh.stats.calls, sh.stats.blocks, sh.stats.executedViolations,
      sh.stats.harmfulExecuted]),
   ("records", Json.arr (sh.records.map encodeRecord).toArray),
   ("pending", match sh.pending with
      | none => Json.null
      | some (e, result) => Json.mkObj [("event", e), ("violated", Lean.toJson result.violated)]),
   ("step_violations", Lean.toJson sh.stepViolations),
   ("end_violations", Lean.toJson (sh.endViolations spec)),
   ("probe_values", Lean.toJson (probes.map (finalValue sh.monitor)))]

/-- Case `methods`: the methods of the shield called one by one, in any order, from
`Shield.init`. For each call the answer has the result (`Shield.propose`: the Boolean;
`Shield.executed`, `Shield.failed`: `"ok"`, or `"none"` when the model returns `none`, and then
the state stays as it is; `Shield.reset`: `"ok"`) and the state after the call. -/
def doMethods (j : Json) : R Json := do
  let v ← valuation j
  let writesTable := (← fieldList j "writes" (·.getBool?)).toArray
  let spec : Spec Nat Nat :=
    { rules := ← fieldList j "rules" decodeRule, writes := fun e => (writesTable[e]?).getD false }
  let mode ← decodeMode (← field j "mode")
  let methodCalls ← fieldList j "calls" decodeMethodCall
  let probes ← formulaList (← field j "probes")
  let optional (r : Option (Shield Nat Nat)) (sh : Shield Nat Nat) : Json × Shield Nat Nat :=
    match r with
    | some sh' => ("ok", sh')
    | none => ("none", sh)
  let one (st : Shield Nat Nat × List Json) (c : MethodCall) : Shield Nat Nat × List Json :=
    let (result, sh) : Json × Shield Nat Nat :=
      match c with
      | .propose e =>
        let (answer, sh') := Shield.propose v spec mode st.1 e
        (Json.bool answer, sh')
      | .executed changed => optional (st.1.executed spec changed) st.1
      | .failed => optional st.1.failed st.1
      | .reset => ("ok", st.1.reset)
    (sh, st.2 ++ [Json.mkObj (("result", result) :: encodeShield spec probes sh)])
  let (_, out) := methodCalls.foldl one (Shield.init, [])
  return Json.mkObj [("steps", Json.arr out.toArray),
    ("start", Json.mkObj (encodeShield spec probes Shield.init))]

/-- One line of input to one line of output. An error becomes `{"error": ..}`. -/
def handle (line : String) : String :=
  let result : R Json := do
    let j ← Json.parse line
    match ← (← field j "op").getStr? with
    | "monitor" => doMonitor j
    | "pattern" => doPattern j
    | "shield" => doShield j
    | "methods" => doMethods j
    | op => .error s!"unknown op {op}"
  match result with
  | .ok j => j.compress
  | .error msg => (Json.mkObj [("error", msg)]).compress

end Difftest

/-- Reads lines until the end of the input (an empty read) and answers each one. The loop has
a fixed bound, so that no `partial` definition is needed. -/
def main : IO Unit := do
  let stdin ← IO.getStdin
  let stdout ← IO.getStdout
  for _ in [0:1000000000] do
    let line ← stdin.getLine
    if line.isEmpty then break
    stdout.putStrLn (Difftest.handle line)
    stdout.flush
