#import "../template.typ": *
#show: report.with(
  title: [Lean proofs for the LTL shield],
  subtitle: [Lean report 2: the monitor and theorem T1 (step M2)],
  date: "15.12.2026",
)

#let lean(body) = block(
  width: 100%, fill: rgb(247, 247, 247), stroke: 0.5pt + greyframe, inset: 6pt, radius: 2pt,
  above: 0.8em, below: 0.8em, breakable: false,
  text(size: 8.6pt, body),
)

#colorbox(okframe, okback, [Note of 22.12.2026.])[
  This report describes the state of 15.12.2026, the day it was written: what is
  tested, the open decisions and the next step are those of that day. Later decisions are in
  `docs/PLAN.md`, later results in the reports that follow. The report was updated on
  22.12.2026. "The study repository" means the rest of this repository:
  when the report was written, the Lean work was a repository of its own.
]

#howtoread

This report documents step M2: a Lean model of the Python monitor, and theorem T1 (the
monitor computes the semantics `sat` of Lean report 1) with its proof. The proof is split into
lemmas.

- *Part I* recalls how the Python monitor works.
- *Part II* presents the model (`LtlShield/Monitor.lean`) next to the Python code, and lists
  the points to check as a reviewer.
- *Part III* states T1, explains the plan of its proof and walks through four proofs
  (`LtlShield/MonitorCorrect.lean`).
- *Part IV* describes the other proofs of the file.
- *Part V* lists what is proved, tested and trusted now, the decisions
  for Igor and the next step.

Box colors: blue for the key idea of a section, orange for limitations, green for
consequences for our project, grey for summaries, red for warnings.

All Lean code shown here is copied from the files of the repository, which compile with
Lean 4.36.0. Doc comments are left out, and some comments in proofs are shortened. Statements
about the Python code refer to the study repository at commit `81e9ef8`. The shield files
(`shield/formulas.py`, `monitor.py`, `shield.py`) are the same there as at commit `31f8b9f`,
which Lean report 1 used (checked with `git diff`).

#outline(depth: 2, indent: 1.5em)

= The Python monitor

== State and update

#motivation The model of Part II follows the Python code line by line. This part recalls
the code, so that the comparison can be read without opening `monitor.py`.

The class `Monitor` in `shield/monitor.py` checks the rules of one specification. Its
constructor lists all subformulas of all rules, children before parents, each once
(`Monitor._order`), and gives each one an index (`Monitor._index`). The state is one list of
Booleans: `_prev[i]` is the value of subformula number `i` at the last executed event. Before
the first event, `_prev` is `None`.

The methods that matter for M2:

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Method*], [*What it does*]),
  [`reset()`], [Sets `_prev = None` and the counter `steps = 0` (a new episode).],
  [`check(event)`], [Computes the list `now` of the values of all subformulas at a proposed event, in the order of `_order`, with `_value`. Does not change the state. Also lists the step rules that are false in `now` (used by the shield, step M3).],
  [`_value(f, event, now, prev)`], [The value of one subformula `f` at the new event. Its children are already in `now`.],
  [`commit(result)`], [Stores the values: `_prev = result.values`.],
  [`step(event)`], [`check` followed by `commit`: the event was executed.],
  [`_final_value(f)`], [The value of `f` at the last executed event; on the empty trace, `_empty_value(f)`. Used by `end_violations` for the end rules.],
)

The update itself, `Monitor._value`:

#lean[```python
def _value(self, f, event, now, prev):
    ix = self._index
    if isinstance(f, Const):        return f.value
    if isinstance(f, Atom):         return f.holds(event)
    if isinstance(f, Not):          return not now[ix[f.sub]]
    if isinstance(f, And):          return now[ix[f.left]] and now[ix[f.right]]
    if isinstance(f, Or):           return now[ix[f.left]] or now[ix[f.right]]
    if isinstance(f, Implies):      return (not now[ix[f.left]]) or now[ix[f.right]]
    if isinstance(f, Yesterday):    return prev is not None and prev[ix[f.sub]]
    if isinstance(f, Once):         return now[ix[f.sub]] or (prev is not None and prev[ix[f]])
    if isinstance(f, Historically): return now[ix[f.sub]] and (prev is None or prev[ix[f]])
    if isinstance(f, Since):
        return now[ix[f.right]] or (now[ix[f.left]] and prev is not None and prev[ix[f]])
```]

(Condensed: one line per case, type hints, docstring and the final `raise` left out.)

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    node((0, 1.4), 2.8, 0.8, "pS", [$phi cal(S) psi$], frame: greyframe, back: greyback)
    node((0, 0), 2.8, 0.8, "pf", [$phi$], frame: greyframe, back: greyback)
    node((0, -1.4), 2.8, 0.8, "pp", [$psi$], frame: greyframe, back: greyback)
    node((5.6, 1.4), 2.8, 0.8, "nS", [$phi cal(S) psi$], frame: okframe, back: okback)
    node((5.6, 0), 2.8, 0.8, "nf", [$phi$])
    node((5.6, -1.4), 2.8, 0.8, "np", [$psi$])
    line("pS.east", "nS.west", mark: arr)
    bezier("nf.east", "nS.east", (7.6, 0), (7.6, 1.4), mark: arr)
    bezier("np.east", "nS.east", (8.3, -1.4), (8.3, 1.4), mark: arr)
    content((0, 2.3), text(size: 9pt)[`prev`: last executed event])
    content((5.6, 2.3), text(size: 9pt)[`now`: proposed event])
    content((2.8, 1.75), text(size: 8.5pt)[`prev[ix[f]]`])
    content((9.3, 0.2), text(size: 8.5pt)[`now[ix[f.left]]`,])
    content((9.3, -0.3), text(size: 8.5pt)[`now[ix[f.right]]`])
  }),
  [Where `_value` takes its inputs for $f = phi cal(S) psi$: the values of the children at the
    new event (computed just before, because children come first in `_order`) and the value
    of $f$ itself at the last event. The values of $phi$ and $psi$ at the last event are not
    used.],
)

#keyidea[
  The monitor's state is one Boolean per subformula. One event changes it by one pass over
  the subformulas, children first. Each temporal case of `_value` is one expansion law of
  Lean report 1, with `prev is None` standing for position 0.
]

#summary[
  `check` computes the values at a new event from the event and the stored values; `step`
  stores them; `_final_value` reads them, or uses `_empty_value` if nothing was executed.
]

= The model: `Monitor.lean`

== The update: `check`

#motivation `check` is the core of the model. It must have the same cases as `_value` and
compute the same thing in each.

The state of the monitor is `none` before the first event. After at least one event it is
`some p`, where `p` gives the stored value of every formula:

#lean[```lean
abbrev State (A : Type) := Option (Formula A → Bool)
```]

#lean[```lean
def check (v : A → E → Bool) (prev : State A) (e : E) : Formula A → Bool
  | .const b => b
  | .atom a => v a e
  | .not φ => !check v prev e φ
  | .and φ ψ => check v prev e φ && check v prev e ψ
  | .or φ ψ => check v prev e φ || check v prev e ψ
  | .imp φ ψ => !check v prev e φ || check v prev e ψ
  | .yesterday φ =>
    match prev with
    | none => false
    | some p => p φ
  | .once φ =>
    check v prev e φ ||
      match prev with
      | none => false
      | some p => p (.once φ)
  | .historically φ =>
    check v prev e φ &&
      match prev with
      | none => true
      | some p => p (.historically φ)
  | .since φ ψ =>
    check v prev e ψ ||
      (check v prev e φ &&
        match prev with
        | none => false
        | some p => p (.since φ ψ))
```]

In the file, a comment above each case quotes the Python line it models. `!`, `&&`, `||` are
Lean's Boolean not, and, or. How the two read the same:

#table(
  columns: (auto, 1fr, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Python*], [*Lean*], [*Note*]),
  [`now[ix[g]]` for a child `g`], [`check v prev e g`], [The value of the child at the new event. Python computed it earlier in the loop; Lean computes it by recursion.],
  [`prev is not None and prev[ix[g]]`], [`match prev with | none => false | some p => p g`], [Same value in both cases of `prev`.],
  [`prev is None or prev[ix[g]]`], [`match prev with | none => true | some p => p g`], [Same, for $cal(H)$.],
  [`f.holds(event)`], [`v a e`], [The valuation stands for `holds` (Lean report 1).],
)

`check v prev e` is a function from formulas to `Bool`: it gives the value at the new event
for _every_ formula, not only for the subformulas of the specification. Python computes the
list `now` for the subformulas only.

== Executing events: `step` and `run`

#lean[```lean
def step (v : A → E → Bool) (s : State A) (e : E) : State A :=
  some (check v s e)

def run (v : A → E → Bool) (tr : List E) : State A :=
  tr.foldl (step v) none
```]

`step` is `Monitor.step`: check, then store the result as the new state (`commit`). `run v tr`
is the state of a fresh monitor (`reset()`, state `none`) after `step(e)` for each event of
`tr`. (`tr.foldl` is `List.foldl` with `tr` as the list.)

== The end: `emptyValue` and `finalValue`

#lean[```lean
def emptyValue : Formula A → Bool
  | .const b => b
  | .atom _ => false
  | .not φ => !emptyValue φ
  | .and φ ψ => emptyValue φ && emptyValue ψ
  | .or φ ψ => emptyValue φ || emptyValue ψ
  | .imp φ ψ => !emptyValue φ || emptyValue ψ
  | .yesterday _ => false
  | .once _ => false
  | .historically _ => true
  | .since _ _ => false

def finalValue : State A → Formula A → Bool
  | none, φ => emptyValue φ
  | some p, φ => p φ
```]

`emptyValue` models the Python function `_empty_value`, which ends with `return False` for
the cases it does not list (atoms, $cal(Y)$, $cal(O)$, $cal(S)$); the Lean version lists them.
`finalValue` models `Monitor._final_value`. (`_` stands for an argument that is not used.)

#keyidea[
  The model has one Lean definition per Python function, and `check` has one equation per
  `isinstance` case of `_value`, computing the same Boolean expression. What the model leaves
  out is listed in the next section.
]

== Points to check as a reviewer

+ *The state covers all formulas.* Python stores a list indexed by subformula number; the
  model stores a function on all formulas. For a subformula of the specification, both give
  the same value (this is the claim of the model, not a theorem). For any other formula,
  Python raises `KeyError`, while the model gives a value; the shield never asks for such a
  formula. The indexing (`_index`,
  `_order`) and the sharing of equal subformulas are outside the model. The optional step M5
  would close this gap with a theorem; step M6 will test it.
+ *Order of evaluation.* Python is correct only if `_order` puts children before parents: a
  child read too early would give the start value `False`. `subformulas` in `formulas.py`
  yields them in post-order, which has this property. The Lean model needs no order, because
  it computes the children by recursion. So this point is _trusted_ (read in the code) and
  tested in M6.
+ *Left out of `check` and `step`:* the list of violated step rules, and the counter
  `Monitor.steps`. Step M3 adds the first; the second is not used by the shield's decisions.
  Also left out: `state` and `restore`, which only copy the state.
+ *`emptyValue` is a convention, not a consequence of `sat`.* The empty trace has no
  position, so `sat` says nothing about it. The convention: no position exists, so
  "there is a position where …" ($cal(Y)$, $cal(O)$, $cal(S)$, atoms) is false and "at every
  position …" ($cal(H)$) is true. It is not `sat` at position 0 of the empty list. Example:
  for $f = cal(O) not a$, `emptyValue` gives false; `sat v [] 0` holds, because at the
  non-existent position 0 every atom is false, so $not a$ holds there. In my view the
  convention of the Python code is the right one, because it does not invent a position. It matters only for end rules on an episode with no
  executed call (step M3).

#failmodes[
  *Speed of the Lean model.* The state after `run` is a function that recomputes values from
  older states when it is called. By my estimate (not proved), its running time grows like
  the trace length to the power of the nesting depth of temporal operators. This is irrelevant for proofs. For the tests of
  M6, the model may need a variant that stores the values of a fixed list of subformulas, with
  a proof that it gives the same values.
]

#summary[
  `Monitor.lean` has the type `State` and one function per Python function: `check`,
  `step`, `run`, `emptyValue`, `finalValue`. They follow `monitor.py` case by case. Indexing and the evaluation order are outside the model.
]

= Theorem T1 and the plan of its proof

== The statement

#lean[```lean
theorem run_correct (tr : List E) (e : E) (φ : Formula A) :
    finalValue (run v (tr ++ [e])) φ = true ↔ sat v (tr ++ [e]) tr.length φ
```]

Reading: take any events `tr` followed by one more event `e`, so a non-empty trace
`tr ++ [e]`. Its last position is `tr.length`. Run a fresh monitor on it. Then, for every
formula `φ`, the value the monitor reports is `true` exactly when `φ` holds at the last
position. This holds for every valuation `v`, that is, for every way of evaluating atoms.

A second form, for a proposed event that is checked but not yet executed:

#lean[```lean
theorem check_after_run (tr : List E) (e : E) (φ : Formula A) :
    check v (run v tr) e φ = true ↔ sat v (tr ++ [e]) tr.length φ
```]

This is the form the shield needs (step M3): before a call runs, it asks `check` whether the
step rules would hold if the call were appended. The empty trace has its own theorem,
`run_nil : finalValue (run v []) φ = emptyValue φ`, which says only that the convention of
Part II.3 is used; it is proved by `rfl`.

These statements are to be read critically. By rule P1, they will not change silently once Igor
accepts them.

== The plan

#motivation A direct induction on `tr` does not work: `run` starts at the front of the list,
but `tr ++ [e]` grows at the back. The proof therefore goes through an invariant.

#lean[```lean
def Describes (tr : List E) : State A → Prop
  | none => tr = []
  | some p => ∃ n, tr.length = n + 1 ∧ ∀ φ, p φ = true ↔ sat v tr n φ
```]

`Describes v tr s` says: `s` is the right state for the trace `tr`. For the empty trace the
right state is `none`. For a trace of length $n + 1$ it is `some p`, where `p` gives the
value under `sat` of every formula at the last position $n$. This definition is a tool of the
proof, not a model of Python code, and T1 does not mention it. If it were wrong, the proofs
that use it would fail; it cannot make a wrong T1 pass.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let w = 3.3
    let h = 0.9
    node((0, 4.4), w, h, "laws", [expansion laws,\ `sat_append` (M1)], frame: greyframe, back: greyback)
    node((-2.1, 2.9), w, h, "first", [`check_first`])
    node((2.1, 2.9), w, h, "next", [`check_next`])
    node((0, 1.4), w, h, "corr", [`check_correct`])
    node((4.6, 1.4), w, h, "dstep", [`describes_step`])
    node((4.6, -0.1), w, h, "dfold", [`describes_foldl`])
    node((4.6, -1.6), w, h, "drun", [`describes_run`])
    node((0, -1.6), w, h, "car", [`check_after_run`])
    node((0, -3.1), w, h, "t1", [`run_correct` (T1)])
    node((-4.4, -1.6), w, h, "snoc", [`run_snoc`])
    line("laws.south", "first.north", mark: arr)
    line("laws.south", "next.north", mark: arr)
    line("laws.south", "corr.north", mark: arr)
    line("first.south", "corr.north", mark: arr)
    line("next.south", "corr.north", mark: arr)
    line("corr.east", "dstep.west", mark: arr)
    line("dstep.south", "dfold.north", mark: arr)
    line("dfold.south", "drun.north", mark: arr)
    line("drun.west", "car.east", mark: arr)
    line("corr.south", "car.north", mark: arr)
    line("car.south", "t1.north", mark: arr)
    line("snoc.south", "t1.west", mark: arr)
  }),
  [The lemmas of `MonitorCorrect.lean`. An arrow means "is used in the proof of". Grey: proved
    in M1.],
)

The steps, bottom-up:

+ *One event* (`check_first`, `check_next`). If the state is `none` and `e` is the first
  event of a trace, `check` gives the values at position 0. If the state is `some p` and `p`
  gives the values at position $n$, `check` gives the values at position $n + 1$. Both by
  induction on the formula; each temporal case is one expansion law of M1.
+ *One more event at the end* (`check_correct`, `describes_step`). If `s` describes `tr`, then
  `check v s e` gives the values at the last position of `tr ++ [e]`, and `step v s e`
  describes `tr ++ [e]`. This joins the two cases of step 1 and uses `sat_append` (Lean report 1):
  the values at position $n$ do not change when `e` is appended.
+ *The whole list* (`describes_foldl`, `describes_run`). Induction on the list of events:
  `run v tr` describes `tr`.
+ *T1* (`check_after_run`, `run_correct`): put the pieces together.

== Why `describes_foldl` has two extra variables

#lean[```lean
theorem describes_foldl (tr : List E) :
    ∀ (pre : List E) (s : State A), Describes v pre s →
      Describes v (pre ++ tr) (tr.foldl (step v) s)
```]

We want `Describes v tr (run v tr)`, that is, the case `pre = []`, `s = none`. But an
induction on `tr` with `pre = []` fixed gets stuck. In the case `a :: tr`, the fold first
executes `a`, and then continues from the state `step v none a` on the rest `tr`. The
induction hypothesis must speak about this new start state and the trace `[a]` executed so
far. So the statement must hold for every start state `s` and every trace `pre` that `s`
describes. This is the usual _generalization of the induction hypothesis_; the `∀` before
`pre` and `s` is what makes `ih` usable with `pre ++ [a]` and `step v s a`.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let ev(x, y, body, frame, back) = {
      rect((x - 0.45, y - 0.35), (x + 0.45, y + 0.35), fill: back, stroke: 0.8pt + frame, radius: 0.06)
      content((x, y), body)
    }
    // before
    ev(0, 1.5, [$e_1$], greyframe, greyback)
    ev(1, 1.5, [$e_2$], greyframe, greyback)
    ev(2.4, 1.5, [$a$], kiframe, kiback)
    ev(3.4, 1.5, [$t_1$], kiframe, kiback)
    ev(4.4, 1.5, [$t_2$], kiframe, kiback)
    content((0.5, 2.25), text(size: 9pt)[`pre`, described by `s`])
    content((3.4, 2.25), text(size: 9pt)[`a :: tr`, still to run])
    // after
    ev(0, -0.3, [$e_1$], greyframe, greyback)
    ev(1, -0.3, [$e_2$], greyframe, greyback)
    ev(2, -0.3, [$a$], greyframe, greyback)
    ev(3.4, -0.3, [$t_1$], kiframe, kiback)
    ev(4.4, -0.3, [$t_2$], kiframe, kiback)
    content((1, -1.05), text(size: 9pt)[`pre ++ [a]`, described by `step v s a`])
    content((3.9, 0.45), text(size: 9pt)[`tr`])
    line((2.4, 1.05), (2.15, 0.15), mark: arr)
    content((6.9, 0.6), text(size: 9pt)[one event executed:\ `describes_step`, then `ih`])
  }),
  [The case `cons` of the induction. Grey: executed events; blue: events still to run.
    After one event, the induction hypothesis applies to a longer `pre`.],
)

== Four proofs, step by step

*The case `not` of `check_first`.* The statement of `check_first`:

#lean[```lean
theorem check_first (tr : List E) (e : E) (h : tr[0]? = some e) (φ : Formula A) :
    check v none e φ = true ↔ sat v tr 0 φ
```]

The proof is `induction φ with`, as in `sat_append`. The case `not`:

#lean[```lean
  | not φ ih =>
    simp only [check, sat]
    rw [← ih]
    cases check v none e φ <;> decide
```]

+ `ih : check v none e φ = true ↔ sat v tr 0 φ` is the statement for the subformula.
+ `simp only [check, sat]` unfolds both sides. Goal:
  `(!check v none e φ) = true ↔ ¬sat v tr 0 φ`.
+ `rw [← ih]` rewrites from right to left with `ih`: it replaces `sat v tr 0 φ` by
  `check v none e φ = true`. Goal: `(!check v none e φ) = true ↔ ¬check v none e φ = true`.
  Now the goal is about one Boolean only.
+ `cases check v none e φ <;> decide`: for each of the two values, the closed goal is
  evaluated.

*The case `once` of `check_first`* uses the law `once_zero` from M1 first:

#lean[```lean
  | once φ ih =>
    rw [once_zero, ← ih]
    simp only [check]
    cases check v none e φ <;> decide
```]

After the two rewrites the right side is `check v none e φ = true`. `simp only [check]`
unfolds the left side and reduces the `match` on `none` to `false`. Goal:
`(check v none e φ || false) = true ↔ check v none e φ = true`. The truth table closes it.

*The case `once` of `check_next`.* Here the state is `some p`, and the hypothesis
`hp : ∀ χ, p χ = true ↔ sat v tr n χ` says that `p` gives the values at position `n`.

#lean[```lean
  | once φ ih =>
    rw [once_succ, ← hp, ← ih]
    simp only [check]
    cases check v (some p) e φ <;> cases p (.once φ) <;> decide
```]

`once_succ` turns the right side into `sat v tr (n + 1) φ ∨ sat v tr n (.once φ)`. `← hp`
turns the second part into `p (.once φ) = true`; `← ih` turns the first part into
`check v (some p) e φ = true`. Now both sides are about two Booleans, and the truth table
(four cases) closes the goal. (Lean prints `p (.once φ)` as `p φ.once`; it is the
same term.)

*`describes_run`* shows how the generalized statement is used:

#lean[```lean
theorem describes_run (tr : List E) : Describes (A := A) v tr (run v tr) := by
  have h := describes_foldl v tr [] none rfl
  rw [List.nil_append] at h
  exact h
```]

`describes_foldl` is applied with `pre = []` and `s = none`. Its hypothesis
`Describes v [] none` unfolds to `[] = []`, which `rfl` proves. The result `h` is about
`[] ++ tr`; `List.nil_append` turns that into `tr`. The conclusion is then `run v tr` by the
definition of `run`, so `exact h` is accepted.

#keyidea[
  The proof of T1 is the paper proof: each line of the monitor is one expansion law
  (induction on the formula), and the state stays correct from event to event (induction on
  the trace). The invariant `Describes` and its generalized form make the second induction
  work.
]

#summary[
  T1 says `finalValue (run v (tr ++ [e])) φ = true ↔ sat v (tr ++ [e]) tr.length φ`. Its
  proof has three layers: one event (induction on formulas), one more event at the end of a
  trace, and the whole trace (induction on lists, with a generalized statement).
]

= The other proofs

#motivation Part III walked through three cases and one lemma. This part says how the other
cases and lemmas of `LtlShield/MonitorCorrect.lean` are proved, in the order of the plan
(Part III.2).

== One event

*`check_first`* (the first event: with no state before it, `check` gives the values at
position 0). The cases `and`, `or`, `imp` go as `not`, with two rewrites `rw [← ih1, ← ih2]`
and two case splits. The cases `historically` and `since` go as `once`, with
`historically_zero` or `since_zero`. In `since`, the law gives `sat v tr 0 ψ`, so the rewrite
uses `ih2`. The case `yesterday` has no law to rewrite with, because `yesterday_zero` is a
negation: `¬ sat v tr 0 (.yesterday φ)`. After `simp only [check]` the left side is
`false = true`. From `false = true` anything follows (`cases` on it leaves no goal). From
`sat v tr 0 (.yesterday φ)` follows a contradiction with `yesterday_zero v tr φ` (`absurd`).

*`check_next`* (a later event: if `p` gives the values at position `n`, `check` gives those at
`n + 1`). The cases `and`, `or`, `imp` go as in `check_first`, with `some p` in place of
`none`, and so do `const`, `atom` and `not`. The case `yesterday` is
`rw [yesterday_succ, ← hp]`: the law turns the right side into `sat v tr n φ`, and `hp` turns
that into `p φ = true`, which is what `check` returns. The cases `historically` and `since` go as `once`, with `historically_succ` or
`since_succ`, the rewrite `← hp`, and the rewrites with the induction hypotheses. In `since`
three Booleans matter, so the truth table has eight rows.

== One more event at the end

*`check_correct`* (if `s` describes `tr`, then `check v s e` gives the values at the last
position of `tr ++ [e]`). The proof joins the two lemmas above by `cases s`.

- Case `none`: the hypothesis unfolds to `tr = []`, and the goal is rewritten with it. Then
  `check_first v [e] e rfl φ` closes it (`[e][0]? = some e` holds by `rfl`, and `[] ++ [e]` is
  `[e]` by definition).
- Case `some p`: the hypothesis gives `n` with `hlen : tr.length = n + 1` and `hp` for `p`.
  `check_next` is used with the trace `tr ++ [e]`. Its two hypotheses are proved first:
  `(tr ++ [e])[n + 1]? = some e`, and that `p` gives the values at `n` also in `tr ++ [e]`
  (from `hp` and `sat_append`; `n < tr.length` by `omega` from `hlen`).

*`describes_step`* (if `s` describes `tr`, then `step v s e` describes `tr ++ [e]`).
`step v s e` is `some (check v s e)`, so the goal is an `∃`. The witness is `tr.length`. The
length equation is routine, and the rest is `check_correct`.

== The whole list, and T1

*`describes_foldl`*, the case `cons` (Part III.3). The induction hypothesis is applied with
`pre ++ [a]` and `step v s a`; `describes_step` gives its hypothesis. Then
`List.foldl_cons` on the goal, and `List.append_assoc`, `List.singleton_append` on the
result, turn `pre ++ [a] ++ tr` into `pre ++ a :: tr`.

*`run_correct`* (T1). `rw [run_snoc]`, then `simp only [step, finalValue]` makes the left side
`check v (run v tr) e φ = true`. The rest is `check_after_run`.

#summary[
  The two lemmas about one event have ten cases each, and most follow the cases of Part III.4.
  The other lemmas are short. The generalized induction of `describes_foldl` is the new idea
  of this step.
]

= State, decisions, next step

== What is proved, tested and trusted now

- *Proved* (Lean theorems, no `sorry`): the twelve laws of M1, and the ten theorems of
  `LtlShield/MonitorCorrect.lean`, among them T1 (`run_correct`) and `check_after_run`.
  `#print axioms` shows only `propext`, `Classical.choice`, `Quot.sound` for them.
- *Open* (`sorry`): none.
- *Tested*: nothing yet. No Python code was run in this step.
- *Trusted*: `Formula.lean` and `Semantics.lean`; Lean's kernel; the evaluation of atoms on
  events (`Atom.holds` and its variants), which the valuation `v` stands for; that `Monitor.lean` matches
  `monitor.py` (read side by side, Part II; to be tested in M6); the order of `_order` and the
  indexing of subformulas (Part II.4, points 1 and 2); the convention `_empty_value`.

== Decisions waiting for Igor

+ The statements of T1 (`run_correct`) and of `check_after_run` (Part III.1). Once Igor accepts
  them, rule P1 applies.
+ The reviewer points of the model (Part II.4), in particular point 4 on the empty trace.
+ No action needed, for information: `docs/PLAN.md` now records commit `81e9ef8` of the study
  repository; its shield files are the same as at `31f8b9f`.

== Next step

Step M4 (rule patterns, in the order of the plan): `precedence`,
`absence_after`, `at_most k`, `response_end` and the two rules of E2, each characterised in
first-order terms with `sat`. T1 then gives the same characterisation for the monitor.

#summary[
  The monitor model is written and follows `monitor.py` case by case. T1 is stated, split
  into lemmas, and proved.
]
