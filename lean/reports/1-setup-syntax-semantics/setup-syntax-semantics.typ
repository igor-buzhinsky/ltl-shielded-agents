#import "../template.typ": *
#show: report.with(
  title: [Lean proofs for the LTL shield],
  subtitle: [Lean report 1: setup, syntax and semantics (steps M0 and M1)],
  date: "14.12.2026",
)

#let lean(body) = block(
  width: 100%, fill: rgb(247, 247, 247), stroke: 0.5pt + greyframe, inset: 6pt, radius: 2pt,
  above: 0.8em, below: 0.8em, breakable: false,
  text(size: 8.6pt, body),
)

#colorbox(okframe, okback, [Note of 22.12.2026.])[
  This report describes the state of 14.12.2026, the day it was written: what is
  tested, the open decisions and the next step are those of that day. Later decisions are in
  `docs/PLAN.md`, later results in the reports that follow. The report was updated on
  22.12.2026. "The study repository" means the rest of this repository:
  when the report was written, the Lean work was a repository of its own.
]

#howtoread

This report documents the first two steps of the work: the Lean installation and project (M0),
and the Lean definitions of past-time LTL formulas and of their meaning on finite traces (M1).

- *Part I* says what a Lean proof about the shield can show and what it cannot.
- *Part II* lists what was installed and how to run it.
- *Part III* and *Part IV* present the two definitions: syntax and semantics.
- *Part V* presents the first theorems (the expansion laws) and walks through one proof.
- *Part VI* lists the other laws of `Laws.lean`.
- *Part VII* lists what is proved, tested and trusted now, the proposed safeguards, and the
  next step.

Box colors: blue for the key idea of a section, orange for limitations, green for
consequences for our project, grey for summaries, red for warnings.

All Lean code shown here is copied from the files of the repository, which compile with
Lean 4.36.0. Doc comments are left out, and proof states are shortened to the hypotheses that
matter. Statements about the Python code refer to the study repository at commit
`31f8b9f`.

#outline(depth: 2, indent: 1.5em)

= What a Lean proof shows here

== Three objects and the links between them

#motivation The study says that its shield is sound: it blocks every call that violates a
rule. This sentence is about Python code. Lean cannot read Python code. So we must be exact
about which object a theorem is about.

There are three objects.

+ *The Python code*: `shield/monitor.py` (the monitor), `shield/shield.py` (the protocol
  around it), `shield/formulas.py` (formulas and rule patterns).
+ *A Lean model* of that code: Lean functions written by us that follow the Python functions
  case by case. Steps M2 and M3 will write it.
+ *A specification*: the textbook meaning of a past-time LTL formula at a position of a
  finite trace, with quantifiers over positions. Step M1 (this report) writes it.

The steps of the plan (`docs/PLAN.md`), for reference: M0 setup; M1 syntax and semantics; M2
model of the monitor and its correctness theorem; M3 model of the shield protocol and its
soundness theorems; M4 meaning of the rule patterns; M5 the array form of the monitor
(optional); M6 differential tests of the Python code against the Lean model.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    node((0, 0), 3.6, 1.5, "py", [Python code\ `monitor.py`, `shield.py`], frame: greyframe, back: greyback)
    node((5.4, 0), 3.4, 1.5, "model", [Lean model\ (M2, M3)])
    node((10.8, 0), 3.6, 1.5, "spec", [Specification\ `sat` (M1)], frame: okframe, back: okback)
    line("py.east", "model.west", mark: (start: ">", end: ">", fill: black, scale: 0.8))
    line("model.east", "spec.west", mark: (start: ">", end: ">", fill: black, scale: 0.8))
    content((2.7, 1.25), text(size: 8.5pt)[_tested_ (M6),\ read side by side])
    content((8.1, 1.25), text(size: 8.5pt)[_proved_\ (Lean theorems)])
    content((10.8, -1.25), text(size: 8.5pt)[_trusted_: short, read by Igor])
    content((0, -1.25), text(size: 8.5pt)[not visible to Lean])
  }),
  [The three objects. Lean checks only the right link. The left link is made by keeping the
    model close to the Python code and by differential tests.],
)

The right link is a mathematical theorem, and Lean checks its proof completely. The left link
is not a theorem. We make it as strong as we can in two ways: the model follows the Python
code function by function, so that a reader can compare them; and step M6 runs the Python
monitor and the compiled Lean model on the same generated formulas and traces and compares
the results.

#keyidea[
  The result of the whole work will be: "the Python monitor is _tested_ against a Lean model
  that is _proved_ correct with respect to a short _trusted_ specification". It will not be
  "the Python code is verified".
]

== Why the specification must be short and readable

A theorem says "the model agrees with the specification". If the specification is wrong, the
theorem is true and useless. Nothing checks the specification except a reader. For this
reason the specification is two short files (`Formula.lean`, 42 lines, and `Semantics.lean`, 36 lines, comments included; the
definition of `sat` itself is 11 lines), it uses only quantifiers over positions and no clever encoding, and Part IV goes
through it line by line.

#failmodes[
  What stays outside every theorem we plan: how an atom is evaluated on a real tool call
  (`Atom.holds`, the number parsing in `ArgAbove`, the name matching in `Lookup`); Python's
  equality and hashing of formula objects; the wrapper that connects the shield to TRL; the
  grounding of the rules on a task's database.
]

#summary[
  Lean will prove statements about a Lean model. The model is tied to the Python code by
  side-by-side reading and by tests. The specification is trusted, so it must be small and
  Igor should read it critically.
]

= Setup (step M0)

== What was installed

- *elan*, the Lean version manager, in `~/.elan` (it added one line to `~/.profile` that puts
  `~/.elan/bin` on the `PATH`; a new terminal session picks it up).
- *Lean 4.36.0* with its build tool *Lake*, as an elan toolchain. The file `lean-toolchain`
  in the repository pins this version: elan reads it and uses exactly this Lean.
- No Lean library besides the one that ships with Lean (no Mathlib), as decided.

Nothing was installed system-wide, and nothing was changed in the study repository.

== Files of the repository

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Path*], [*Content*]),
  [`lean-toolchain`, `lakefile.toml`], [Lean version; the Lake project (one library, `LtlShield`)],
  [`LtlShield.lean`], [Root file. It imports every module, so one build checks everything],
  [`LtlShield/Formula.lean`], [Syntax of formulas (Part III). Trusted],
  [`LtlShield/Semantics.lean`], [Meaning of formulas (Part IV). Trusted],
  [`LtlShield/Laws.lean`], [First theorems: the laws of the semantics (Parts V, VI)],
  [`scripts/check.sh`], [Build plus safety checks (Part VII)],
  [`AGENTS.md`, `docs/PLAN.md`, `docs/REPORTS.md`], [Rules for agents; plan, status, decisions; report rules],
  [`reports/`], [These reports],
)

== How to work with it

`lake build` checks all files. A wrong proof is a build error with the file,
the line and the goal that was not proved. `scripts/check.sh` does the build and three more
checks (Part VII.2).

#summary[
  Lean 4.36.0 is installed through elan and pinned. `lake build` checks everything.
]

= Syntax: `Formula.lean`

== The definition

#motivation The Python code has one frozen dataclass per operator: `Const`, `Atom`, `Not`,
`And`, `Or`, `Implies`, `Yesterday`, `Once`, `Historically`, `Since`. The Lean type has one
constructor for each.

#lean[```lean
inductive Formula (A : Type) where
  | const (b : Bool)
  | atom (a : A)
  | not (φ : Formula A)
  | and (φ ψ : Formula A)
  | or (φ ψ : Formula A)
  | imp (φ ψ : Formula A)
  | yesterday (φ : Formula A)
  | once (φ : Formula A)
  | historically (φ : Formula A)
  | since (φ ψ : Formula A)
  deriving DecidableEq, Repr
```]

Reading: `Formula A` is the type of formulas over atoms of type `A`. A constructor is written
with a dot, for example `.since (.not (.atom r)) (.atom t)` is the formula $(not r) cal(S) t$.
In `since φ ψ`, the first argument is the left operand, as in the Python class
`Since(left, right)`: "`φ` since `ψ`".

The line `deriving DecidableEq, Repr` asks Lean to generate an equality test for formulas (if
atoms have one) and a printer. The equality test is not needed in this step. Step M5 needs it,
because the Python monitor uses formulas as dictionary keys.

== Design choices

- *Atoms are abstract.* `A` is any type. The Python classes `Atom`, `ArgAbove` and `Lookup`
  differ only in how `holds(event)` is computed. In Lean, this computation is a parameter of
  the semantics (the valuation `v`, Part IV). So every theorem will hold for every way of
  evaluating atoms, and the three Python `holds` methods stay outside the model. (`Atom` and
  `ArgAbove` are in `shield/formulas.py`, `Lookup` is in `envs/e2_rules.py`.)
- *Implication is a constructor*, not an abbreviation for $not phi or psi$, because the Python
  code has a class `Implies` and the monitor has a case for it. The model should have the same
  cases as the code. The theorem `imp_iff_not_or` in `Laws.lean` proves that the two
  readings agree.
- *No future operators.* The Python code has none.

#summary[
  `Formula A` mirrors the ten Python formula classes, one constructor each, with abstract
  atoms.
]

= Semantics: `Semantics.lean`

== Traces, positions, valuations

- A _trace_ is a finite list of events: `tr : List E`, where `E` is any type of events. In the
  study, an event is one executed tool call.
- A _position_ is a natural number, counted from 0. Position `i` _exists_ in `tr` when
  `i < tr.length`.
- `tr[i]?` is the Lean notation for safe indexing. Its value is `some e` if position `i`
  exists and holds the event `e`, and `none` otherwise.
- A _valuation_ `v : A → E → Bool` says whether an atom holds on an event. `v a e` stands for
  the Python call `a.holds(e)`.

== The definition

`sat v tr i φ` is the proposition "formula `φ` holds at position `i` of trace `tr` under
valuation `v`".

#lean[```lean
def sat (v : A → E → Bool) (tr : List E) : Nat → Formula A → Prop
  | _, .const b        => b = true
  | i, .atom a         => ∃ e, tr[i]? = some e ∧ v a e = true
  | i, .not φ          => ¬ sat v tr i φ
  | i, .and φ ψ        => sat v tr i φ ∧ sat v tr i ψ
  | i, .or φ ψ         => sat v tr i φ ∨ sat v tr i ψ
  | i, .imp φ ψ        => sat v tr i φ → sat v tr i ψ
  | i, .yesterday φ    => ∃ j, j + 1 = i ∧ sat v tr j φ
  | i, .once φ         => ∃ j, j ≤ i ∧ sat v tr j φ
  | i, .historically φ => ∀ j, j ≤ i → sat v tr j φ
  | i, .since φ ψ      => ∃ j, j ≤ i ∧ sat v tr j ψ ∧ ∀ k, j < k → k ≤ i → sat v tr k φ
```]

(In the file, the right-hand sides are not aligned in columns, and a line
`variable {A E : Type}` before the definition declares the two type parameters.) The function is defined by cases on the position and the formula. The recursion is on
the formula: each right-hand side uses `sat` only on direct subformulas, at any position.

Line by line, in the usual notation, with $tau$ for the trace:

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Formula*], [*Holds at position $i$ iff*]),
  [`const b`], [`b` is `true`],
  [`atom a`], [position $i$ exists and the atom holds on its event],
  [$not phi$, $phi and psi$, $phi or psi$, $phi -> psi$], [the same connective on the values at $i$],
  [$cal(Y) phi$], [there is $j$ with $j + 1 = i$ and $phi$ holds at $j$],
  [$cal(O) phi$], [there is $j <= i$ where $phi$ holds],
  [$cal(H) phi$], [$phi$ holds at every $j <= i$],
  [$phi cal(S) psi$], [there is $j <= i$ where $psi$ holds, and $phi$ holds at every $k$ with $j < k <= i$],
)

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let xs = (0, 1.6, 3.2, 4.8, 6.4, 8.0)
    let labels = ($0$, $dots.c$, $j$, $j+1$, $dots.c$, $i$)
    line((-0.8, 0), (8.8, 0), stroke: 0.6pt + greyframe)
    for (n, x) in xs.enumerate() {
      let isj = n == 2
      let isphi = n >= 3
      circle((x, 0), radius: 0.28,
        fill: if isj { okback } else if isphi { kiback } else { greyback },
        stroke: 0.8pt + (if isj { okframe } else if isphi { kiframe } else { greyframe }))
      content((x, -0.75), labels.at(n))
    }
    content((3.2, 0.75), text(fill: okframe)[$psi$ holds])
    line((4.5, 0.55), (8.3, 0.55), stroke: 0.8pt + kiframe)
    content((6.4, 0.95), text(fill: kiframe)[$phi$ holds at each of these])
    content((0.8, 0.75), text(fill: greyframe, size: 9pt)[no condition])
  }),
  [$phi cal(S) psi$ at position $i$. The witness $j$ may be $i$ itself; then the blue range is
    empty and only "$psi$ holds at $i$" remains.],
)

== Points to check as a reviewer

+ *Since is the strong, reflexive version.* $psi$ must hold at some $j <= i$ ($j = i$ is
  allowed), and $phi$ is required strictly after $j$, up to and including $i$. $phi$ is not
  required at $j$. This follows the docstring of the Python class `Since`.
+ *Once and Historically include the current position* ($j <= i$).
+ *Yesterday* is written as "there is $j$ with $j + 1 = i$" and not with $i - 1$. Subtraction
  on `Nat` is cut off at 0 in Lean ($0 - 1 = 0$), which would make $cal(Y) phi$ at position 0
  wrongly equal to $phi$ at position 0. With $j + 1 = i$, there is no such $j$ for $i = 0$, so
  $cal(Y) phi$ is false at the first position. The theorem `yesterday_zero` proves it.
+ *Positions that do not exist.* `sat` is defined for every natural number `i`, also for
  $i >=$ `tr.length`. There, every atom is false, and the other operators follow their
  definitions. This choice keeps the definition free of side conditions. Theorems that matter
  will be stated for existing positions only.
+ *The quantifiers range over all natural numbers, bounded by $i$ only.* They do not mention
  the length of the trace. So the value at an existing position $i$ depends only on the events
  at positions $0, dots, i$ (the theorem `sat_append` of Part VI proves this).
+ *The empty trace has no position.* The Python method `end_violations` uses a convention for
  the empty trace (`_empty_value`). This convention is not part of `sat`. Step M2 will define
  it separately and state what it corresponds to.
+ *Nothing says that events are tool calls.* The comment in `formulas.py` notes that two atoms
  on different tools never hold at the same step. This is a property of the valuation, not of
  the semantics. It will be a hypothesis of those pattern theorems in M4 that need it.

#failmodes[
  The semantics is a definition, so Lean accepts it whatever it says. I checked it in two
  ways. First, the expansion laws of Part V hold for it (proved). Second, I wrote a first
  version of the M2 monitor that follows `Monitor._value`, and proved privately that it
  agrees with `sat` on every non-empty trace; this first version is not in the repository\;
  M2 will add the monitor and this proof to it. Neither check replaces Igor's reading of these lines.
]

#summary[
  `sat` is the textbook semantics of past-time LTL at a position of a finite trace, as a
  proposition with quantifiers over positions. It is the reference for all later theorems.
]

= First theorems: the expansion laws

== Why these laws

#motivation The definition of $cal(O)$, $cal(H)$ and $cal(S)$ looks at all positions up to
$i$. A monitor cannot do this in constant time per event. The monitoring algorithm of the
Python code (Havelund and Roşu's dynamic programming) rests on the fact that each of these
operators can be computed from the current event and the values at the previous position.

The _expansion laws_ state this fact. For every position $i$:

#table(
  columns: (auto, 1fr, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Operator*], [*At position 0*], [*At position $i + 1$*]),
  [$cal(Y) phi$], [false], [$phi$ at $i$],
  [$cal(O) phi$], [$phi$ at 0], [$phi$ at $i + 1$, or $cal(O) phi$ at $i$],
  [$cal(H) phi$], [$phi$ at 0], [$phi$ at $i + 1$, and $cal(H) phi$ at $i$],
  [$phi cal(S) psi$], [$psi$ at 0], [$psi$ at $i + 1$, or ($phi$ at $i + 1$ and $phi cal(S) psi$ at $i$)],
)

Compare with `Monitor._value` in `monitor.py` (condensed here to one line per case), where `now` holds the values at the new step
and `prev` those at the step before (`prev is None` at the first step):

#lean[```python
if isinstance(f, Yesterday):    return prev is not None and prev[ix[f.sub]]
if isinstance(f, Once):         return now[ix[f.sub]] or (prev is not None and prev[ix[f]])
if isinstance(f, Historically): return now[ix[f.sub]] and (prev is None or prev[ix[f]])
if isinstance(f, Since):
    return now[ix[f.right]] or (now[ix[f.left]] and prev is not None and prev[ix[f]])
```]

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    node((0, 1.2), 2.6, 0.8, "p1", [$cal(O) phi$ at $i$])
    node((0, 0), 2.6, 0.8, "p0", [$phi$ at $i$], frame: greyframe, back: greyback)
    node((5.5, 1.2), 2.6, 0.8, "n1", [$cal(O) phi$ at $i + 1$], frame: okframe, back: okback)
    node((5.5, 0), 2.6, 0.8, "n0", [$phi$ at $i + 1$])
    line("p1.east", "n1.west", mark: arr)
    line("n0.north", "n1.south", mark: arr)
    content((0, 2.05), text(size: 9pt)[previous position (`prev`)])
    content((5.5, 2.05), text(size: 9pt)[new position (`now`)])
    content((2.75, 1.5), text(size: 9pt)[or])
  }),
  [The expansion law of $cal(O)$ as a data flow. The value at the new position needs one value
    from the previous position and one from the new position. The grey box is not needed.],
)

#keyidea[
  Each line of the monitor's update is one expansion law. So the proof that the monitor is
  correct (M2) will be: induction along the trace, and at each step the matching expansion
  law. The laws themselves are facts about `sat` only, which is why they belong to M1.
]

== A worked proof, step by step

The theorem `once_succ` in `Laws.lean`:

#lean[```lean
theorem once_succ (i : Nat) (φ : Formula A) :
    sat v tr (i + 1) (.once φ) ↔ sat v tr (i + 1) φ ∨ sat v tr i (.once φ) := by
  simp only [sat]
  constructor
  · intro ⟨j, hj, h⟩
    by_cases hji : j = i + 1
    · left
      rw [hji] at h
      exact h
    · right
      exact ⟨j, by omega, h⟩
  · intro h
    cases h with
    | inl hnow => exact ⟨i + 1, by omega, hnow⟩
    | inr hold =>
      obtain ⟨j, hj, h⟩ := hold
      exact ⟨j, by omega, h⟩
```]

The first two lines are the statement: for every position `i` and formula `φ` (and for the
`v` and `tr` that the file declares once for all theorems), the left side holds iff the right
side holds. After `:= by` comes the tactic proof.

+ `simp only [sat]` unfolds the definition. The goal becomes
  #lean[```lean
  ⊢ (∃ j, j ≤ i + 1 ∧ sat v tr j φ) ↔ sat v tr (i + 1) φ ∨ ∃ j, j ≤ i ∧ sat v tr j φ
  ```]
  Lean unfolded `sat` for `once` on both sides and stopped at `sat … φ`, because `φ` is a
  variable and no equation of `sat` applies to it.
+ `constructor` splits the `↔` into two goals: left to right, then right to left. Each `·`
  starts the proof of one goal.
+ Left to right. `intro ⟨j, hj, h⟩` assumes the left side and takes it apart. The goal is now
  #lean[```lean
  j : Nat
  hj : j ≤ i + 1
  h : sat v tr j φ
  ⊢ sat v tr (i + 1) φ ∨ ∃ j, j ≤ i ∧ sat v tr j φ
  ```]
+ The witness `j` is either the new position or an older one: `by_cases hji : j = i + 1`.
  - In the first case we prove the left side of the `∨` (`left`). `rw [hji] at h` turns
    `h` into `sat v tr (i + 1) φ`, which is the goal: `exact h`.
  - In the second case we prove the right side (`right`). We must give a witness and two
    proofs: `⟨j, by omega, h⟩`. The middle one is a proof of `j ≤ i`; `omega` finds it from
    `hj` and `hji`.
+ Right to left. `intro h` assumes the disjunction, `cases h` handles its two sides. If `φ`
  holds at `i + 1` (`hnow`), the witness is `i + 1`. If there is an older witness `j ≤ i`
  (`hold`), the same `j` works, and `omega` proves `j ≤ i + 1`.

The proof is the usual paper argument: split on whether the witness is the last position.
The tactics only write it down in a form that Lean can check.

#failmodes[
  A shorter proof exists for some of these laws: `simp [sat]` proves `yesterday_zero` in one
  step by search. `Laws.lean` uses such a proof for three short laws (`yesterday_succ`,
  `historically_iff_not_once_not`, `once_iff_true_since`), where the unfolded statement is the
  whole argument, and explicit steps where the argument is the point.
]

#summary[
  The expansion laws express $cal(Y)$, $cal(O)$, $cal(H)$, $cal(S)$ at a position through the
  previous position. Each matches one line of the Python monitor. `Laws.lean` proves all of
  them; the proofs of `yesterday_zero`, `once_zero` and `once_succ` are commented step by step.
]

= The other laws

#motivation Part V walked through `once_succ`. The proofs of `yesterday_zero`, `once_zero`
and `imp_iff_not_or` in `Laws.lean` are commented in the same way. The file proves eight more
theorems. They are listed here, because later steps use most of them.

== The theorems

#table(
  columns: (auto, 1fr, auto),
  stroke: 0.5pt + greyframe,
  table.header([*Theorem*], [*What it says*], [*Needed for*]),
  [`yesterday_succ`], [At position $i + 1$, $cal(Y) phi$ holds iff $phi$ holds at $i$.], [M2],
  [`historically_zero`], [At position 0, $cal(H) phi$ is the same as $phi$. This is `once_zero` with `∀` in place of `∃`.], [M2],
  [`historically_succ`], [The expansion law of $cal(H)$. Mirror of `once_succ`.], [M2],
  [`since_zero`], [At position 0, $phi cal(S) psi$ is the same as $psi$.], [M2],
  [`since_succ`], [The expansion law of $cal(S)$: $phi cal(S) psi$ holds at $i + 1$ iff $psi$ holds at $i + 1$, or $phi$ holds at $i + 1$ and $phi cal(S) psi$ holds at $i$.], [M2],
  [`historically_iff_not_once_not`], [$cal(H) phi$ is $not cal(O) not phi$. One direction needs classical reasoning.], [nothing],
  [`once_iff_true_since`], [$cal(O) phi$ is $"true" cal(S) phi$.], [nothing],
  [`sat_append`], [Events added at the end of a trace do not change the value at an existing position.], [M2 and later],
)

The first five are the expansion laws of the table in Part V.1 that Part V did not prove.
The next two relate operators to each other. No later theorem uses them; they are two more
checks that `sat` reads the operators as the literature does (Part IV.3).

The statement of `sat_append`:

#lean[```lean
theorem sat_append (tr' : List E) (φ : Formula A) :
    ∀ i, i < tr.length → (sat v (tr ++ tr') i φ ↔ sat v tr i φ) := by
```]

Its proof is an induction on the formula, with one case per constructor of `Formula`. The
induction hypothesis must hold for every position, because the temporal cases use it at the
positions $j <= i$. For this reason `∀ i` stands after the colon and not among the arguments.

== How the proofs go

Except for `yesterday_succ` (one `simp [sat]`), each proof of an expansion law starts with
`simp only [sat]` and follows the paper argument,
as `once_succ` does. For `since_succ`, left to right: the witness $j$ of the left side is the
new position, and then $psi$ holds now; or it is an older one, and then the same $j$ is the
witness for position $i$, and $phi$ holds now because $i + 1$ is in the range after $j$. Right
to left, in the second case, a position $k$ with $j < k <= i + 1$ is the new position or lies
in the old range.

In `sat_append`, the cases `and`, `or`, `imp` rewrite with the two induction hypotheses, as
the case `not` does with one. The cases `yesterday` and `historically` go as the case `once`.
The induction hypothesis needs `j < tr.length`, which `omega` proves from `j ≤ i` and
`i < tr.length`. The case `since` uses both hypotheses: one for $psi$ at $j$, one for $phi$ at
the positions $k$.

#summary[
  `Laws.lean` proves twelve theorems about `sat`: the eight expansion laws, three relations
  between operators, and `sat_append`. M2 will use the expansion laws and `sat_append`.
]

= State, safeguards, next step

== What is proved, tested and trusted now

- *Proved* (Lean theorems about `sat`): the twelve theorems of `LtlShield/Laws.lean` (Parts V
  and VI).
- *Open* (`sorry`): none.
- *Tested*: nothing yet. No Python code was run in this step.
- *Trusted*: `Formula.lean` and `Semantics.lean` (to be read by Igor, Part IV.3); Lean's kernel.

Nothing proved so far is about the monitor or the shield. This step only fixed the reference.

== Safeguards

*In force* (Igor's decisions, written into `AGENTS.md`): the study repository is read-only;
one subagent review for each non-trivial change of code or of a report; Typst reports,
bottom-up; no private information in commits; commits only on his request.

*Proposed* (I follow them already; Igor accepts, changes or rejects each):

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Rule*], [*Content and reason*]),
  [P1. Frozen specification], [`Formula.lean`, `Semantics.lean` and every theorem statement that a report presented change only with Igor's approval. Reason: weakening a statement or the specification is the easy way to make a proof pass, and Lean would not object.],
  [P2. Proof rules], [No `axiom`, `unsafe`, `opaque`, `partial`, `native_decide`, `implemented_by`, `extern` in the library; `scripts/check.sh` fails on them. A theorem counts as proved only if `#print axioms` shows no `sorryAx`. Reason: these are the ways in which a compiling file can contain an unproved claim.],
  [P3. Honest claims], [_proved_, _tested_, _trusted_ with fixed meanings; each report lists all three and the open `sorry`s. Never "the Python code is verified".],
  [P4. Pin the Python code], [Each model definition names the Python function it follows; `docs/PLAN.md` records the commit of the study repository. Reason: the study code may change while we work.],
  [P5. Dependencies and installs], [I ask before adding a Lake dependency (Mathlib included), installing software outside the repository, or changing the Lean version.],
  [P6. Session end], [`scripts/check.sh` passes, status in `docs/PLAN.md` is updated, the report is built.],
)

`scripts/check.sh` implements the mechanical parts: the build; a text search for the
forbidden constructs of P2 (a search can be evaded, so it is a net, not a proof); the axiom
audit of P2, which runs `#print axioms` on every theorem of the library, lists the theorems
that still depend on `sorry`, and fails on any other unexpected axiom; and a search for
home-directory paths and e-mail addresses in files that git would track.

== Decisions waiting for Igor

+ The proposed rules P1 to P6.
+ Whether I may commit at the end of each step without asking each time (after
  `scripts/check.sh` passes). Now the rule is: only on request. Nothing is committed yet.
+ Igor's review of the semantics (Part IV.3), in particular points 1, 4 and 6.

== Next step: M2

M2 writes the monitor as a Lean function that follows `Monitor._value`, and proves theorem
T1: after any non-empty trace, the monitor's value of each formula equals `sat` at the last
position. I will write the definitions and the statements, split into lemmas of the size of
the laws above (first step, later steps, the induction along the trace). Their proofs use
the expansion laws from this step.

#summary[
  M0 and M1 are done. The reference semantics exists and compiles; twelve laws are proved.
  Three decisions wait for Igor.
]
