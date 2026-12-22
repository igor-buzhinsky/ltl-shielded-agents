#import "../template.typ": *
#show: report.with(
  title: [Lean proofs for the LTL shield],
  subtitle: [Lean report 3: the rule patterns (step M4)],
  date: "17.12.2026",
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
#let positions(y, n) = {
  import cetz.draw: *
  for k in range(n) { content((k * 1.35, y), text(size: 8pt, fill: greyframe, str(k))) }
}

#colorbox(okframe, okback, [Note of 22.12.2026.])[
  This report describes the state of 17.12.2026, the day it was written: what is
  tested, the open decisions and the next step are those of that day. Later decisions are in
  `docs/PLAN.md`, later results in the reports that follow. The report was updated on
  22.12.2026. "The study repository" means the rest of this repository:
  when the report was written, the Lean work was a repository of its own.
]

#howtoread

This report documents step M4. The Python code builds its rules from a few *pattern*
functions, such as `precedence(trigger, required)`. Step M4 answers: what does the formula
that a pattern builds mean, in plain terms about the positions of a trace? Each answer is a
Lean theorem, a *characterisation*. With T1 of Lean report 2, each one is also a statement about
the monitor.

- *Part I* recalls the Python pattern functions and collects what their docstrings claim.
- *Part II* presents the models (`LtlShield/Patterns.lean`) next to the Python code.
- *Part III* presents the count `countBelow` (`LtlShield/Count.lean`). It is a new trusted
  definition, so it needs a review.
- *Part IV* gives the characterisations (`LtlShield/PatternsCorrect.lean`), the assumptions
  about atoms, and the check of the docstring claims.
- *Part V* combines a characterisation with T1.
- *Part VI* describes seven more theorems and their proofs.
- *Part VII* lists what is proved, tested and trusted now, the decisions
  for Igor and the next step.

Box colors: blue for the key idea of a section, orange for limitations, green for
consequences for our project, grey for summaries, red for warnings.

All Lean code shown here is copied from the files of the repository, which compile with
Lean 4.36.0. Doc comments are left out, and some comments in proofs are shortened. Statements
about the Python code refer to the study repository at commit `81e9ef8`. The files
`shield/formulas.py`, `shield/monitor.py`, `shield/shield.py` and `envs/e2_rules.py` are the
same at its current commit `3d05cb4` (checked with `git diff 81e9ef8 HEAD` on 17.12.2026).

#outline(depth: 2, indent: 1.5em)

= The Python pattern functions

== The code

#motivation The models of Part II follow these functions line by line. This part shows the
code, so that the comparison can be read without opening the Python files.

From `shield/formulas.py` (docstrings, type hints and the two error checks left out; the
error checks are discussed in Part II):

#lean[```python
def any_of(formulas):                    # raises ValueError if the list is empty
    result = formulas[0]
    for f in formulas[1:]:
        result = Or(result, f)
    return result

def precedence(trigger, required):
    return Implies(trigger, Yesterday(Once(required)))

def absence_after(trigger, earlier):
    return Implies(trigger, Not(Yesterday(Once(earlier))))

def at_most(k, p):                       # raises ValueError if k < 0
    chain = p
    for _ in range(k):
        chain = And(p, Yesterday(Once(chain)))
    return Not(chain)

def response_end(trigger, response):
    return Not(Since(Not(response), trigger))

def eventually_end(p):
    return Once(p)
```]

From `envs/e2_rules.py`:

#lean[```python
def paid(bill):
    return And(
        call("make_payment"),
        Yesterday(
            Since(Not(call("send_payment_request")), call("send_payment_request", bill_id=bill))
        ),
    )

def all_of(formulas):
    result = Const(True)
    for f in formulas:
        result = f if result == Const(True) else And(result, f)
    return result

def none_of(formulas):
    return Not(any_of(formulas)) if formulas else Const(True)

# in rule_formulas:
f["check_request_before_pay"] = Implies(
    call("make_payment"),
    Yesterday(
        Since(
            Not(call("send_payment_request")),
            And(call("check_payment_request"), Once(call("send_payment_request"))),
        )
    ),
)
```]

`call(tool, **where)` builds an atom: it holds on an event that is a call of `tool` whose
arguments have the values in `where`.

== What the docstrings and comments claim

These are the claims that Part IV checks.

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Function*], [*Claim in the Python code*]),
  [`any_of`], [Disjunction of a non-empty list of formulas.],
  [`precedence`], [Step rule "trigger only after required". `required` is "what must have happened at an earlier step".],
  [`absence_after`], [Step rule "no trigger after earlier".],
  [`at_most`], [Step rule "p holds at most k times so far". "It is false exactly at the (k+1)-th step where p holds (and later ones)."],
  [`response_end`], [End rule "every trigger is followed later by a response"; "there is no trigger after which no response came".],
  [`eventually_end`], [End rule "p happened at some step".],
  [`paid`], [A `make_payment` call that pays `bill`: the bill "of the last `send_payment_request`".],
  [`all_of`, `none_of`], [Conjunction, and negated disjunction, of a list; true if the list is empty.],
  [`check_request_before_pay`], [Comment: "The check must come after the last request". Rule text: "Before make_payment, call check_payment_request after the last send_payment_request."],
  [Comment above the patterns], [Events are single tool calls, so two different tools never hold at the same step; the patterns rely on this.],
)

#keyidea[
  A pattern function is a small program that returns a formula. Its docstring says in words
  what the formula should mean. Nothing in the Python code connects the two. Step M4 makes
  the connection a theorem about a model of the program.
]

#summary[
  Six pattern functions in `formulas.py`, three helpers and one inline rule formula in
  `e2_rules.py`. Their docstrings give ten claims to check.
]

= The models: `Patterns.lean`

== The definitions

#motivation Each definition must build the same formula as its Python function. Compare each
with the code of Part I.

#lean[```lean
def anyOf (φ : Formula A) (φs : List (Formula A)) : Formula A :=
  φs.foldl .or φ

def precedence (trigger required : Formula A) : Formula A :=
  .imp trigger (.yesterday (.once required))

def absenceAfter (trigger earlier : Formula A) : Formula A :=
  .imp trigger (.not (.yesterday (.once earlier)))

def chain (p : Formula A) : Nat → Formula A
  | 0 => p
  | n + 1 => .and p (.yesterday (.once (chain p n)))

def atMost (k : Nat) (p : Formula A) : Formula A :=
  .not (chain p k)

def responseEnd (trigger response : Formula A) : Formula A :=
  .not (.since (.not response) trigger)

def eventuallyEnd (p : Formula A) : Formula A :=
  .once p
```]

#lean[```lean
def paid (pay req reqBill : A) : Formula A :=
  .and (.atom pay) (.yesterday (.since (.not (.atom req)) (.atom reqBill)))

def allOf [DecidableEq A] (φs : List (Formula A)) : Formula A :=
  φs.foldl (fun result f => if result = .const true then f else .and result f) (.const true)

def noneOf : List (Formula A) → Formula A
  | [] => .const true
  | φ :: φs => .not (anyOf φ φs)

def checkRequestBeforePay (pay req chk : A) : Formula A :=
  .imp (.atom pay)
    (.yesterday (.since (.not (.atom req)) (.and (.atom chk) (.once (.atom req)))))
```]

Notes for the comparison:

- *Loops.* `any_of` and `all_of` are loops that update `result`; the models are `List.foldl`
  with the loop body as the function. `.or` alone is the function
  `fun result f => .or result f`. In `at_most`, the loop runs `k` times and does not read the
  loop variable; `chain p n` is the value of the Python variable `chain` after `n` rounds, and
  `atMost k p` negates the value after `k` rounds.
- *Atoms as arguments.* Atoms are abstract in `Formula.lean`: the model does not know tool
  names. So `paid` and `checkRequestBeforePay` take their atoms as arguments. For `paid(bill)`:
  `pay` stands for `call("make_payment")`, `req` for `call("send_payment_request")`, `reqBill`
  for `call("send_payment_request", bill_id=bill)`. For the rule: `chk` stands for
  `call("check_payment_request")`. That `reqBill` is "`req` with one more test" is not known to
  the model; where a theorem needs it, it is a hypothesis (Part IV.6).

== How Python's errors are handled

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Python*], [*Model*]),
  [`any_of([])` raises `ValueError`], [`anyOf` takes the first formula and the list of the others as two arguments. The empty list cannot be written, so the error case has no counterpart. `any_of([a, b, c])` is `anyOf a [b, c]`.],
  [`at_most(k, p)` raises `ValueError` for `k < 0`], [`k : Nat`. A negative `k` cannot be written.],
  [`none_of([])` returns `Const(True)` and does not call `any_of`], [`noneOf []` is `.const true`; the case `φ :: φs` calls `anyOf φ φs`.],
)

So the models say nothing about the two error cases. A theorem about `anyOf` or `atMost`
covers exactly the calls of the Python functions that return a formula.

== Shapes on small inputs

`Patterns.lean` ends with 16 examples of this form:

#lean[```lean
-- `at_most(2, a)`: `!(a & (Y (O (a & (Y (O a))))))`
example : atMost 2 a =
    .not (.and a (.yesterday (.once (.and a (.yesterday (.once a)))))) := rfl
-- `all_of([a, Const(True), b])`: `(a & true) & b`
example : allOf [.atom 0, .const true, .atom 1] =
    (.and (.and (.atom 0) (.const true)) (.atom 1) : Formula Nat) := by decide
```]

The comment is the text that Python prints for the formula (`str`), which I produced by
running the Python functions on the same input and compared by eye. The Lean line is checked
by the build. This is a hand comparison, weaker than _tested_ in the sense of P3: 16
hand-picked inputs, compared by a person, not by a program. Step M6 replaces it with
generated inputs.

== Points to check as a reviewer

+ *Argument order.* `responseEnd trigger response` is `¬(¬response S trigger)`: the response
  is on the left of $cal(S)$. `paid` and `checkRequestBeforePay` have `¬req` on the left.
+ *`all_of` drops a `true` only at the start.* The test `result == Const(True)` is true before
  the first formula, and again if the formulas so far were all `Const(True)`. The model has the
  same test. Python's `==` on these dataclasses is structural equality, as is `=` on `Formula A`.
  (My reading of the dataclass semantics; not tested beyond the examples above.)
+ *Abstract atoms.* The model of `paid` has three unrelated atoms; Python's three atoms are
  related through `Atom.holds`. This is the trusted gap that Part IV.6 names.
+ *`rule_formulas` is not modelled.* Only the one formula `check_request_before_pay` is. How
  the other 22 rules of E2 are assembled from the patterns (which atoms, over which customers,
  lines and bills) is outside this step.

#summary[
  Eleven definitions, each naming its Python function. Loops are folds or a recursion on the
  number of rounds. Error cases cannot be written in the model. 16 shapes were compared with
  Python's output by eye.
]

= The count: `Count.lean`

== The definition

#motivation The claim of `at_most` speaks of "the (k+1)-th step where p holds". To state it,
we need the number of positions where a formula holds. Igor chose the form below on
17.12.2026. It is part of what the theorems about `atMost` mean, so it is _trusted_ like
`Semantics.lean`.

#lean[```lean
open Classical in
noncomputable def countBelow (P : Nat → Prop) : Nat → Nat
  | 0 => 0
  | n + 1 => countBelow P n + if P n then 1 else 0
```]

`P` is a property of positions. `countBelow P n` is the number of positions $j < n$ where
`P j` holds: below 0 there are none; below $n + 1$ there are those below $n$, plus one if `P`
holds at $n$. In the theorems, `P` is `fun j => sat v tr j p`: "`p` holds at position `j`".

Two readings to keep apart: `countBelow P i` counts strictly before `i`, and
`countBelow P (i + 1)` counts up to and including `i`.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    positions(0.75, 7)
    tracerow(0, (cn[], ck[`p`], cn[], ck[`p`], ck[`p`], cn[], ck[`p`]), label: [where `p` holds])
    tracerow(-0.9, (cn[0], cn[0], cn[1], cn[1], cn[2], cn[3], cn[3]), label: [`countBelow P i`])
    tracerow(-1.8, (cn[0], cn[1], cn[1], cn[2], cn[3], cn[3], cn[4]), label: [`countBelow P (i + 1)`])
    tracerow(-2.7, (cg[true], cg[true], cg[true], cb[false], cb[false], cg[true], cb[false]), label: [`atMost 1 p` at `i`])
  }),
  [A trace with seven positions; `p` holds at positions 1, 3, 4 and 6. The last row is the
    value of `atMost 1 p` by the theorem `atMost_iff` of Part IV.4: false where `p` holds and
    the count below is at least 1. At position 5 the formula is true again.],
)

== Facts about the count

All five are proved in `Count.lean` (the first two are short, and the proof of the first is commented).

#lean[```lean
theorem countBelow_succ_of_pos (n : Nat) (h : P n) :
    countBelow P (n + 1) = countBelow P n + 1
theorem countBelow_succ_of_neg (n : Nat) (h : ¬ P n) :
    countBelow P (n + 1) = countBelow P n
theorem countBelow_le (n : Nat) : countBelow P n ≤ n
theorem countBelow_mono {m n : Nat} (h : m ≤ n) : countBelow P m ≤ countBelow P n
theorem succ_le_countBelow_iff (k n : Nat) :
    k + 1 ≤ countBelow P n ↔ ∃ j, j < n ∧ P j ∧ k ≤ countBelow P j
```]

The last one says what "at least $k + 1$" means without an `if`: `P` holds at some position
$j < n$, and the count below $j$ is at least $k$. Applied $k + 1$ times it gives $k + 1$
different positions below $n$ where `P` holds. It is a check of the definition by a second
description, and it is the lemma that the proof for `atMost` uses.

#keyidea[
  `countBelow` is four lines, and its only unusual feature is the classical `if`. The facts
  above are proved, so the definition behaves as a count should: it grows by one exactly at
  the positions where `P` holds, never exceeds the number of positions, and never goes down.
]

#failmodes[
  The lemmas do not prove that `countBelow` "is" the count. This cannot be stated without a
  second definition of counting. What is trusted is that the four lines say what is meant.
]

#summary[
  `countBelow P n` counts the positions below `n` where `P` holds. It is trusted, used only
  in the four statements of Part IV.4 (`chain_iff` and the three about `atMost`), and comes
  with five proved facts.
]

= The characterisations: `PatternsCorrect.lean`

All theorems of this part have the variables `v` (valuation) and `tr` (trace) and hold for
every position `i`. No theorem has a hypothesis `i < tr.length`. At a position that does not
exist every atom is false (`Semantics.lean`), and the characterisations stay true there. So
there is no restriction to existing positions to keep in mind.

== Two building blocks

#motivation The patterns use $cal(Y) cal(O)$ and $cal(Y) (dot cal(S) dot)$. Both look one
step back and then further back. Together this is "strictly before".

#lean[```lean
theorem yesterday_once_iff (i : Nat) (φ : Formula A) :
    sat v tr i (.yesterday (.once φ)) ↔ ∃ j, j < i ∧ sat v tr j φ

theorem yesterday_since_iff (i : Nat) (φ ψ : Formula A) :
    sat v tr i (.yesterday (.since φ ψ)) ↔
      ∃ m, m < i ∧ sat v tr m ψ ∧ ∀ k, m < k → k < i → sat v tr k φ
```]

The proof of the first, commented:

#lean[```lean
  simp only [sat]
  -- Goal: `(∃ j, j + 1 = i ∧ ∃ j', j' ≤ j ∧ sat v tr j' φ) ↔ ∃ j, j < i ∧ sat v tr j φ`
  constructor
  · intro ⟨j, hj, j', hj', h⟩
    exact ⟨j', by omega, h⟩
  · intro ⟨j, hj, h⟩
    exact ⟨i - 1, by omega, j, by omega, h⟩
```]

From left to right, `j` is the position before `i` and `j'` a position up to `j`, so
$j' < i$. From right to left, the position before `i` is `i - 1`; it exists because $j < i$,
and `omega` proves `i - 1 + 1 = i` and `j ≤ i - 1` from this.

The file also has three laws that unfold one connective: `sat_not`, `sat_and`, `sat_imp`
(each proved by `Iff.rfl`). `simp only [sat]` would unfold everything, atoms included;
`rw [sat_imp]` unfolds one implication and leaves the rest readable.

== Precedence and absence

#lean[```lean
theorem precedence_iff (i : Nat) (trigger required : Formula A) :
    sat v tr i (precedence trigger required) ↔
      (sat v tr i trigger → ∃ j, j < i ∧ sat v tr j required) := by
  rw [precedence, sat_imp, yesterday_once_iff]

theorem absenceAfter_iff (i : Nat) (trigger earlier : Formula A) :
    sat v tr i (absenceAfter trigger earlier) ↔
      (sat v tr i trigger → ∀ j, j < i → ¬ sat v tr j earlier)
```]

Reading of the first: the rule holds at `i` iff, when `trigger` holds at `i`, `required`
holds at some position strictly before `i`. The proof is three rewrites: the definition, the
implication, the building block. After the third, both sides are the same and `rw` closes the
goal. The proof of the second is in Part VI.2.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    positions(0.75, 6)
    tracerow(0, (cn[], cg[`required`], cn[], cn[], ck[`trigger`], cn[]), label: [holds])
    tracerow(-1.3, (cn[], cn[], cn[], cn[], cb[#text(size: 7pt)[`trigger`,\ `required`]], cn[]), label: [violated at 4])
    content((1.35, -0.6), text(size: 8pt)[$j < i$])
    content((5.4, -0.6), text(size: 8pt)[$i = 4$])
  }),
  [`precedence trigger required` at position 4. Top: `required` at an earlier position. Bottom:
    `required` only at position 4 itself does not count, also when the same event satisfies
    both formulas.],
)

#keyidea[
  "Before" is strict in both patterns, because of $cal(Y)$. The comment in `formulas.py` says
  the patterns rely on "two different tools never hold at the same step". `precedence_iff` and
  `absenceAfter_iff` have no such hypothesis: the strict reading holds for all formulas
  `trigger`, `required`, `earlier` (proved for both).
]

A consequence for `absence_after` (my observation from the theorem): a position where
`trigger` and `earlier` both hold for the first time is allowed. In E2's
`nothing_after_transfer`, `trigger` is "any tool" and `earlier` is the transfer call. The
first transfer is allowed; any later call, a second transfer included, is forbidden.

== Lists of formulas

#lean[```lean
theorem anyOf_iff (i : Nat) (φ : Formula A) (φs : List (Formula A)) :
    sat v tr i (anyOf φ φs) ↔ ∃ ψ, ψ ∈ φ :: φs ∧ sat v tr i ψ

theorem allOf_iff [DecidableEq A] (i : Nat) (φs : List (Formula A)) :
    sat v tr i (allOf φs) ↔ ∀ ψ, ψ ∈ φs → sat v tr i ψ

theorem noneOf_iff (i : Nat) (φs : List (Formula A)) :
    sat v tr i (noneOf φs) ↔ ∀ ψ, ψ ∈ φs → ¬ sat v tr i ψ
```]

`anyOf_iff` has a commented proof in the file: induction on `φs` with `generalizing φ`. One
round of the fold turns `anyOf φ (χ :: φs)` into `anyOf (φ ∨ χ) φs`, so the induction
hypothesis is needed for the first formula `φ ∨ χ`, not for `φ`. This is the situation of
`describes_foldl` (Lean report 2).

`allOf_iff` is proved in two steps. `allOf_step`: one round of the loop gives a formula
that holds iff the old result and the new formula hold; the `if` only leaves out a `true`,
which changes nothing. `allOf_foldl`: the loop started from any formula `r`. So the shape
difference of Part II.4, point 2, has no effect on the meaning. The proof of `noneOf_iff` is in Part VI.2.

== At most `k` times

#lean[```lean
theorem chain_iff (k i : Nat) (p : Formula A) :
    sat v tr i (chain p k) ↔ sat v tr i p ∧ k ≤ countBelow (fun j => sat v tr j p) i

theorem atMost_iff (k i : Nat) (p : Formula A) :
    sat v tr i (atMost k p) ↔
      ¬ (sat v tr i p ∧ k ≤ countBelow (fun j => sat v tr j p) i)

theorem atMost_iff_count_le (k i : Nat) (p : Formula A) :
    sat v tr i (atMost k p) ↔
      (sat v tr i p → countBelow (fun j => sat v tr j p) (i + 1) ≤ k)

theorem atMost_all_iff (k i : Nat) (p : Formula A) :
    (∀ j, j ≤ i → sat v tr j (atMost k p)) ↔ countBelow (fun j => sat v tr j p) (i + 1) ≤ k
```]

- `chain_iff`: the chain after `k` rounds holds at `i` iff `p` holds at `i` and at `k` or more
  positions strictly before `i`. Proof by induction on `k`, for every `i`:

  #lean[```lean
  induction k generalizing i with
  | zero =>
    simp only [chain, Nat.zero_le, and_true]
  | succ k ih =>
    rw [chain, sat_and, yesterday_once_iff, succ_le_countBelow_iff]
    simp only [ih]
  ```]

  In the case `zero`, `Nat.zero_le : 0 ≤ n` makes the second part of the right side `True`,
  and `and_true` removes `∧ True`. In the step, the left side becomes `sat v tr i p ∧ ∃ j, j < i ∧ sat v tr j (chain p k)` and
  the right side `sat v tr i p ∧ ∃ j, j < i ∧ sat v tr j p ∧ k ≤ countBelow … j`. The
  induction hypothesis at position `j` makes them equal. `simp only [ih]` can rewrite under
  the `∃`, which `rw` cannot.
- `atMost_iff`: the formula is *false* at `i` exactly when `p` holds at `i` and at `k` or more
  positions before it. This is the docstring's "not (p now and p at k earlier steps)".
- `atMost_iff_count_le` (proof in Part VI.2): the same with position `i` counted.
- `atMost_all_iff`: the formula holds at *every* position up to `i` iff `p` holds at no more
  than `k` positions up to and including `i`.

#warning[
  The first line of the docstring, "p holds at most k times so far", is not what the formula
  says at one position. By `atMost_iff`, the formula is true at every position where `p` does
  not hold, however often `p` held before (position 5 in Figure 1). The line is correct for
  the rule as the shield enforces it, "true at every position so far": this is
  `atMost_all_iff`. The second claim, "false exactly at the (k+1)-th step where p holds (and
  later ones)", is proved by `atMost_iff` if "later ones" means "later steps where `p`
  holds". Consequence for a run with the shield off (my inference, not a theorem): the number
  of positions that violate the rule is the number of `p`-steps after the `k`-th, not the
  number of steps after the limit was passed.
]

== Response and "eventually"

#lean[```lean
theorem responseEnd_iff (i : Nat) (trigger response : Formula A) :
    sat v tr i (responseEnd trigger response) ↔
      ∀ j, j ≤ i → sat v tr j trigger → ∃ k, j < k ∧ k ≤ i ∧ sat v tr k response

theorem eventuallyEnd_iff (i : Nat) (p : Formula A) :
    sat v tr i (eventuallyEnd p) ↔ ∃ j, j ≤ i ∧ sat v tr j p
```]

Reading of the first: every position `j` up to `i` where `trigger` holds has a position `k`
*strictly after* it, up to `i`, where `response` holds. Igor's prompt for this step said "at or
after". The formula does not say that: a position where `trigger` and `response` both hold
does not answer its own trigger.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    positions(0.75, 6)
    tracerow(0, (cn[], ck[`trigger`], cn[], cg[`response`], cn[], cn[]), label: [holds at 5])
    tracerow(-1.3, (cn[], cn[], cn[], cb[#text(size: 7pt)[`trigger`,\ `response`]], cn[], cn[]), label: [false at 5])
    content((1.35, -0.6), text(size: 8pt)[$j$])
    content((4.05, -0.6), text(size: 8pt)[$j < k <= i$])
  }),
  [`responseEnd trigger response` at position 5. Bottom: a response at the trigger position
    itself is not "later".],
)

When the two never hold at the same position, the two readings agree:

#lean[```lean
theorem atoms_exclusive (a b : A) (hex : ∀ e, ¬ (v a e = true ∧ v b e = true)) (j : Nat) :
    ¬ (sat v tr j (.atom a) ∧ sat v tr j (.atom b))

theorem responseEnd_iff_of_exclusive (i : Nat) (trigger response : Formula A)
    (hex : ∀ j, ¬ (sat v tr j trigger ∧ sat v tr j response)) :
    sat v tr i (responseEnd trigger response) ↔
      ∀ j, j ≤ i → sat v tr j trigger → ∃ k, j ≤ k ∧ k ≤ i ∧ sat v tr k response
```]

`atoms_exclusive` turns an assumption about the valuation into the fact
about positions for two atoms. The hypothesis of `responseEnd_iff_of_exclusive` is
about two formulas at positions; for atoms it follows from `atoms_exclusive`.

The proof of `responseEnd_iff` is commented in the file. Its left-to-right direction is the first
use of `Classical.byContradiction` in the project:

#lean[```lean
  simp only [responseEnd, sat]
  -- Goal: `(¬∃ j, j ≤ i ∧ sat v tr j trigger ∧ ∀ k, j < k → k ≤ i → ¬sat v tr k response) ↔ ...`
  constructor
  · intro h j hj ht
    apply Classical.byContradiction
    intro hno
    apply h
    refine ⟨j, hj, ht, ?_⟩
    intro k hjk hki hr
    exact hno ⟨k, hjk, hki, hr⟩
  · intro h ⟨j, hj, ht, hall⟩
    obtain ⟨k, hjk, hki, hr⟩ := h j hj ht
    exact hall k hjk hki hr
```]

`h` says: there is no trigger without a later response. The goal is to produce a response
position `k`. Assume there is none (`hno`). Then `j` is a trigger without a later response,
which contradicts `h`.

`eventuallyEnd_iff` is the definition of `sat` for $cal(O)$, proved by `Iff.rfl`.

== The two E2 formulas and the assumptions about atoms

#motivation Here the relations between atoms matter. They are hypotheses on `v`, visible in
the statement, and never part of `sat`.

#lean[```lean
theorem paid_iff (i : Nat) (pay req reqBill : A) :
    sat v tr i (paid pay req reqBill) ↔
      sat v tr i (.atom pay) ∧
        ∃ m, m < i ∧ sat v tr m (.atom reqBill) ∧
          ∀ k, m < k → k < i → ¬ sat v tr k (.atom req)

theorem paid_iff_last (i : Nat) (pay req reqBill : A)
    (himp : ∀ e, v reqBill e = true → v req e = true) :
    sat v tr i (paid pay req reqBill) ↔
      sat v tr i (.atom pay) ∧
        ∃ m, m < i ∧ sat v tr m (.atom req) ∧ sat v tr m (.atom reqBill) ∧
          ∀ k, m < k → k < i → ¬ sat v tr k (.atom req)
```]

`paid_iff` (no hypothesis): `pay` holds at `i`; a request for the bill holds
at some `m` before `i`; no request holds strictly between `m` and `i`. This does not yet say
that `m` is a request. `paid_iff_last` adds it, under the hypothesis `himp`: on
every event, the atom "request for this bill" implies the atom "request". Then `m` is the last
request position before `i`, and it is for this bill. This is the docstring's claim.

#lean[```lean
theorem checkRequestBeforePay_iff (i : Nat) (pay req chk : A) :
    sat v tr i (checkRequestBeforePay pay req chk) ↔
      (sat v tr i (.atom pay) →
        ∃ m, m < i ∧ sat v tr m (.atom chk) ∧ (∃ r, r ≤ m ∧ sat v tr r (.atom req)) ∧
          ∀ k, m < k → k < i → ¬ sat v tr k (.atom req))

theorem checkRequestBeforePay_iff_last (i : Nat) (pay req chk : A)
    (hex : ∀ e, ¬ (v chk e = true ∧ v req e = true)) :
    sat v tr i (checkRequestBeforePay pay req chk) ↔
      (sat v tr i (.atom pay) →
        ∃ l m, l < m ∧ m < i ∧ sat v tr l (.atom req) ∧ sat v tr m (.atom chk) ∧
          ∀ k, l < k → k < i → ¬ sat v tr k (.atom req))
```]

The first is the formula read literally: a check at `m`, a request at or before `m`, no
request between `m` and `i`. The second is the rule text. Under the hypothesis `hex` (no event
is both a check and a request), there is a *last* request `l` before `i` and a check `m`
strictly between `l` and `i`. Both are proved. The second needs the lemma `exists_last`:
if a property holds at some position up to `m`, there is a last such position (induction on
`m`, classical).

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    positions(0.75, 7)
    tracerow(0, (cn[`req`], cn[], cg[`req`], cn[], cg[`chk`], cn[], ck[`pay`]), label: [holds at 6])
    tracerow(-1.3, (cn[`req`], cn[`chk`], cb[`req`], cn[], cn[], cn[], ck[`pay`]), label: [false at 6])
    content((2.7, -0.6), text(size: 8pt)[$l$: last request])
    content((5.4, -0.6), text(size: 8pt)[$m$: check])
    content((8.1, -0.6), text(size: 8pt)[$i$])
  }),
  [`checkRequestBeforePay` at a payment (position 6). Top: the check comes after the last
    request. Bottom: the check came before a newer request, so it does not count.],
)

The assumptions about atoms that appear as hypotheses in this step:

#table(
  columns: (1.15fr, 1.3fr, 1.35fr),
  stroke: 0.5pt + greyframe,
  table.header([*Hypothesis on `v`*], [*Stands for, in Python*], [*Used in*]),
  [`∀ e, v reqBill e = true → v req e = true`], [An event that satisfies `call("send_payment_request", bill_id=b)` satisfies `call("send_payment_request")`.], [`paid_iff_last`],
  [`∀ e, ¬ (v chk e = true ∧ v req e = true)`], [No event satisfies both `call("check_payment_request")` and `call("send_payment_request")`: atoms of different tools.], [`checkRequestBeforePay_iff_last`],
  [`∀ e, ¬ (v a e = true ∧ v b e = true)`], [The same for any two atoms `a`, `b` of different tools.], [`atoms_exclusive`, and through it `responseEnd_iff_of_exclusive` when it is applied to atoms],
)

#failmodes[
  The theorems with a hypothesis say nothing if the hypothesis is false for the real atoms.
  Both hypotheses look obvious from `Atom.holds` (it compares `event.tool` first, then the
  arguments in `where`), but `Atom.holds` is outside the model. So they are _trusted_ now and
  will be _tested_ in M6. The subclasses `ArgAbove` and `Lookup` have their own `holds`; both
  also compare the tool first (read in the code).
]

== The docstring claims, checked

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt + greyframe,
  table.header([*Function*], [*Result*]),
  [`any_of`], [Proved for the model: `anyOf_iff`.],
  [`precedence`], [Proved: `precedence_iff`. "Earlier" is strict, for all formulas.],
  [`absence_after`], [Proved: `absenceAfter_iff`. "After" is strict.],
  [`at_most`], [The claim "false exactly at the (k+1)-th step where p holds (and later ones)" is proved (`atMost_iff`), with "later ones" read as later steps where `p` holds. The summary line "at most k times so far" holds for the enforced rule (`atMost_all_iff`), not for the formula at one position. See the warning in Part IV.4.],
  [`response_end`], [Proved: `responseEnd_iff`. "Later" is strict.],
  [`eventually_end`], [Proved: `eventuallyEnd_iff`.],
  [`paid`], [The formula in the docstring is the formula built (`paid`, by reading). "Bill of the last request": proved under the hypothesis `himp` (`paid_iff_last`). That `make_payment` really pays that bill is a fact about the environment, outside the model.],
  [`all_of`, `none_of`], [Proved: `allOf_iff`, `noneOf_iff`.],
  [`check_request_before_pay`], [Proved under the hypothesis `hex`: `checkRequestBeforePay_iff_last`. Without `hex` the formula would accept one event that is both the check and the request.],
  [Comment "the patterns rely on different tools"], [Not needed for `precedence`, `absence_after`, `at_most`, `response_end`, `eventually_end`: their theorems have no hypothesis. The comment's own example is `p -> O q`; the patterns use `Y O`, which is strict by itself. Needed only for the reading of `check_request_before_pay` above, and for "at or after" in place of "strictly after" (`responseEnd_iff_of_exclusive`).],
)

#project[
  No claim was found false. Two are less precise than the theorems: the summary line of
  `at_most`, and the comment about different tools, which is stronger than needed. I suggest
  one change of wording in `formulas.py` (Igor's decision, Part VII.2); nothing in the study's
  results depends on it as far as I can see. `at_most` is used once, in E1
  (`at_most(1, send_message)`), as an enforced step rule.
]

#summary[
  Every pattern has a characterisation that holds at every position. All of them are proved.
  Two readings need a hypothesis about atoms, which is stated in the theorem.
]

= With T1: what the monitor computes

#motivation The characterisations are about `sat`. T1 (Lean report 2) says that the monitor
computes `sat`. Together they say what the monitor's answer means, with no formula and no
position in the statement.

== Two bridges from positions to events

#lean[```lean
theorem sat_atom_last (e : E) (a : A) :
    sat v (tr ++ [e]) tr.length (.atom a) ↔ v a e = true

theorem exists_sat_atom_before (e : E) (b : A) :
    (∃ j, j < tr.length ∧ sat v (tr ++ [e]) j (.atom b)) ↔ ∃ e', e' ∈ tr ∧ v b e' = true
```]

In the trace `tr ++ [e]`, the last position is `tr.length` and its event is `e`. The first
bridge: an atom holds there iff it holds on `e`. The second: an atom holds at some earlier
position iff it holds on some event of `tr`. It uses `sat_append` (Lean report 1).

== The monitor and `precedence`

#lean[```lean
theorem precedence_monitor (e : E) (a b : A) :
    check v (run v tr) e (precedence (.atom a) (.atom b)) = true ↔
      (v a e = true → ∃ e', e' ∈ tr ∧ v b e' = true) := by
  rw [check_after_run, precedence_iff, sat_atom_last, exists_sat_atom_before]
```]

Reading: the events `tr` were executed, and the agent proposes the call `e`. The monitor's
check of the rule `precedence a b` returns `true` iff: if `e` is a trigger call, then some
executed event is a required call.

The proof is four rewrites, each a theorem from above:

+ `check_after_run` (T1): the left side becomes
  `sat v (tr ++ [e]) tr.length (precedence (.atom a) (.atom b))`.
+ `precedence_iff`: it becomes
  `sat v (tr ++ [e]) tr.length (.atom a) → ∃ j, j < tr.length ∧ sat v (tr ++ [e]) j (.atom b)`.
+ `sat_atom_last` rewrites the premise to `v a e = true`.
+ `exists_sat_atom_before` rewrites the conclusion. Both sides are now the same.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    node((0, 0), 3.0, 0.9, "py", [`Monitor.check`\ (Python)], frame: greyframe, back: greyback)
    node((5.1, 0), 4.0, 0.9, "ck", [`check v (run v tr) e`\ (Lean model)])
    node((10.3, 0), 3.0, 0.9, "sat", [`sat` at the\ position of `e`], frame: okframe, back: okback)
    node((10.3, -1.9), 3.4, 0.9, "fo", [statement about\ events of `tr` and `e`], frame: okframe, back: okback)
    line("py.east", "ck.west", stroke: (dash: "dashed"), mark: arr)
    line("ck.east", "sat.west", mark: arr)
    line("sat.south", "fo.north", mark: arr)
    content((2.3, 0.35), text(size: 8pt)[trusted])
    content((7.95, 0.35), text(size: 8pt)[T1])
    content((9.9, -0.95), anchor: "east", text(size: 8pt)[`precedence_iff` and the bridges])
  }),
  [The chain for one rule. Solid arrows are theorems. The dashed arrow is the model relation:
    read side by side now, tested in M6.],
)

#keyidea[
  For a rule built by a pattern, T1 and the characterisation give a statement in which the
  formula has disappeared: "the monitor accepts `e` iff …" with a condition on the executed
  events. This is the form in which step M3 will state what the shield blocks.
]

Part VI has two more theorems of this kind: `responseEnd_final` for an end rule,
with `run_correct`, and `absenceAfter_monitor`.

#failmodes[
  `precedence_monitor` is stated for two atoms. E2's rules use disjunctions of atoms
  (`any_of`) and conjunctions over customers (`all_of`). The same proof works with
  `anyOf_iff` and `allOf_iff` added, but those theorems are not written; step M3 will state
  what it needs.
]

#summary[
  `precedence_monitor` joins T1 with `precedence_iff`: the monitor accepts a trigger call
  exactly when a required call was executed before.
]

= Seven more theorems

== Where they stand

#motivation Parts IV and V stated the main theorems of `LtlShield/PatternsCorrect.lean` and walked
through some proofs. This part describes the proofs of seven theorems that complete the
picture: two characterisations, three refinements, and two statements about the monitor. No
other theorem of this step uses them, except that `absenceAfter_monitor` uses
`absenceAfter_iff`.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let w = 3.9
    let h = 0.9
    let t(b) = text(size: 8.5pt, b)
    node((0, 3), w, h, "yo", t[`yesterday_once_iff`])
    node((-4.6, 1.5), w, h, "pre", t[`precedence_iff`])
    node((0, 1.5), w, h, "abs", t[`absenceAfter_iff`], frame: okframe, back: okback)
    node((4.6, 1.5), w, h, "ch", t[`chain_iff`, `atMost_iff`])
    node((4.6, 0), w, h, "cnt", t[`atMost_iff_count_le`], frame: okframe, back: okback)
    node((-4.6, 0), w, h, "pm", t[`precedence_monitor`])
    node((0, 0), w, h, "am", t[`absenceAfter_monitor`], frame: okframe, back: okback)
    node((-5.6, -2), 3.2, h, "any", t[`anyOf_iff`])
    node((-5.6, -3.5), 3.2, h, "none", t[`noneOf_iff`], frame: okframe, back: okback)
    node((0, -2), w, h, "re", t[`responseEnd_iff`])
    node((-1.9, -3.5), 3.5, h, "rex", t[`…_iff_of_exclusive`], frame: okframe, back: okback)
    node((1.9, -3.5), 3.5, h, "rf", t[`responseEnd_final`], frame: okframe, back: okback)
    node((5.8, -2), 3.2, h, "pd", t[`paid_iff`])
    node((5.8, -3.5), 3.2, h, "pl", t[`paid_iff_last`], frame: okframe, back: okback)
    line("yo.south", "pre.north", mark: arr)
    line("yo.south", "abs.north", mark: arr)
    line("yo.south", "ch.north", mark: arr)
    line("ch.south", "cnt.north", mark: arr)
    line("pre.south", "pm.north", mark: arr)
    line("abs.south", "am.north", mark: arr)
    line("any.south", "none.north", mark: arr)
    line("re.south", "rex.north", mark: arr)
    line("re.south", "rf.north", mark: arr)
    line("pd.south", "pl.north", mark: arr)
  }),
  [The seven theorems of this part (green) and the theorems they build on (blue). An arrow
    means "is used in the proof of". `responseEnd_final` and `absenceAfter_monitor` also use T1
    of Lean report 2.],
)

== The theorems and their proofs

*`absenceAfter_iff`*: the rule holds at `i` iff, when `trigger` holds at `i`, `earlier` holds
at no position strictly before `i`. The proof starts as that of `precedence_iff`, with
`sat_not` after `sat_imp`: `rw [absenceAfter, sat_imp, sat_not, yesterday_once_iff]`. The goal
is then
`(sat v tr i trigger → ¬∃ j, j < i ∧ sat v tr j earlier) ↔ (sat v tr i trigger → ∀ j, j < i → ¬ sat v tr j earlier)`.
Left to right: a negated `∃` is applied to the triple `⟨j, hj, he⟩`. Right to left: the triple
is taken apart, and `h ht j hj he` is a proof of `False`.

*`noneOf_iff`*: `noneOf φs` holds iff no formula of the list holds. Two cases of the list.
Case `nil`: `simp only [noneOf, sat]` unfolds both sides; the right side speaks about members
of `[]`, and `List.not_mem_nil` says there are none. Case `cons`:
`rw [noneOf, sat_not, anyOf_iff]` gives a negated `∃` on the left; the rest is as in
`absenceAfter_iff`.

*`responseEnd_iff_of_exclusive`*: if `trigger` and `response` never hold at the same position,
"strictly after" can be read as "at or after". After `rw [responseEnd_iff]`, both directions
take the witness `k` of the hypothesis. From strict to non-strict, the same `k` works. From
non-strict to strict, `k = j` must be excluded (`by_cases hkj : k = j`): if `k = j`, then
`trigger` and `response` both hold at `j`, which contradicts `hex j`.

*`atMost_iff_count_le`*: `atMost k p` holds at `i` iff, when `p` holds at `i`, the count up to
and including `i` is at most `k`. After `rw [atMost_iff]`, both directions use the fact
`countBelow_succ_of_pos _ i hp : countBelow … (i + 1) = countBelow … i + 1` for
`hp : sat v tr i p`. Left to right: a case split on
`k ≤ countBelow (fun j => sat v tr j p) i`; if it holds, `⟨hp, hk⟩` contradicts the
hypothesis, and if not, `omega` closes the goal. Right to left: `omega` finds the
contradiction between the rewritten hypothesis and `hk`.

*`paid_iff_last`*: under `himp`, the position `m` of `paid_iff` is a request position. After `rw [paid_iff]`, left to right
needs `sat v tr m (.atom req)`. By definition, `hbill : sat v tr m (.atom reqBill)` is
`∃ e, tr[m]? = some e ∧ v reqBill e = true`. The same event `e` with `himp e hv` gives the new
fact: `⟨e, he, himp e hv⟩`. Right to left drops the extra component.

*`responseEnd_final`*: the monitor's value of an end rule `responseEnd` after a non-empty
trace.

#lean[```lean
theorem responseEnd_final (e : E) (trigger response : Formula A) :
    finalValue (run v (tr ++ [e])) (responseEnd trigger response) = true ↔
      ∀ j, j ≤ tr.length → sat v (tr ++ [e]) j trigger →
        ∃ k, j < k ∧ k ≤ tr.length ∧ sat v (tr ++ [e]) k response := by
  rw [run_correct, responseEnd_iff]
```]

The proof is one line: `rw [run_correct, responseEnd_iff]`. After the two rewrites both sides are
the same.

*`absenceAfter_monitor`*: the monitor accepts `e` for `absenceAfter a b` iff, when `e` is a
trigger call, no executed event is a call of the kind `b`.

#lean[```lean
theorem absenceAfter_monitor (e : E) (a b : A) :
    check v (run v tr) e (absenceAfter (.atom a) (.atom b)) = true ↔
      (v a e = true → ∀ e', e' ∈ tr → ¬ v b e' = true)
```]

The proof follows
`precedence_monitor`, with the negation handled by hand. After
`rw [check_after_run, absenceAfter_iff, sat_atom_last]` the goal is
`(v a e = true → ∀ j, j < tr.length → ¬ sat v (tr ++ [e]) j (.atom b)) ↔ (v a e = true → ∀ e', e' ∈ tr → ¬ v b e' = true)`.
`exists_sat_atom_before` cannot be used with `rw` here, because the goal has `∀ … ¬` and not
`∃`. Its two directions are used as functions: `(exists_sat_atom_before v tr e b).mpr` turns
`⟨e', hmem, hv⟩` into a position, and `.mp` turns `⟨j, hj, hs⟩` into an event.

#summary[
  Seven theorems complete the step: the characterisations of `absence_after` and `none_of`,
  three refinements (`responseEnd_iff_of_exclusive`, `atMost_iff_count_le`, `paid_iff_last`),
  and two statements about the monitor.
]

= State, decisions, next step

== What is proved, tested and trusted now

- *Proved* (Lean theorems about the model, `#print axioms` shows no `sorryAx`): everything of
  Lean reports 1 and 2 (the twelve laws, T1), and in this step 35 theorems. In `Count.lean`: the
  five facts of Part III.2. In `PatternsCorrect.lean`: the seven theorems of Part VI, and `sat_not`, `sat_and`, `sat_imp`,
  `yesterday_once_iff`, `yesterday_since_iff`, `precedence_iff`, `anyOf_iff`, `allOf_step`,
  `allOf_foldl`, `allOf_iff`, `responseEnd_iff`, `atoms_exclusive`, `eventuallyEnd_iff`,
  `chain_iff`, `atMost_iff`, `atMost_all_iff`, `paid_iff`, `exists_last`,
  `checkRequestBeforePay_iff`, `checkRequestBeforePay_iff_last`, `sat_atom_last`,
  `exists_sat_atom_before`, `precedence_monitor`.
- *Open* (`sorry`): none.
- *Tested*: only a hand comparison, weaker than a test in the sense of P3: the shapes of the
  formulas on 16 hand-picked inputs (Part II.3), Python's printed formula compared by eye
  with a Lean equation that the build checks. For this I ran the
  Python pattern functions once with the study repository's `.venv`, without writing into
  that repository. Nothing else was tested.
- *Trusted*:
  - `Formula.lean`, `Semantics.lean`, and now `countBelow` in `Count.lean` (Part III);
  - Lean's kernel;
  - that `Patterns.lean` matches the Python functions (read side by side, Part II; the 16
    shapes; to be tested in M6);
  - the two assumptions about atoms of Part IV.6 (an atom with an argument test implies the
    atom of the same tool without it; atoms of different tools exclude each other). They
    follow from `Atom.holds` by reading; `Atom.holds`, `ArgAbove.holds` and `Lookup.holds`
    are outside the model. To be tested in M6;
  - that the atoms passed to `paid` and `checkRequestBeforePay` are the ones the doc comments
    name, and how `rule_formulas` builds the other rules of E2 (not modelled);
  - as before: that `Monitor.lean` matches `monitor.py`, the order and indexing of
    subformulas, the convention `_empty_value`.

== Decisions waiting for Igor

+ *The statements of this step.* The characterisations of Part IV and the two
  monitor statements of Part V are to be read critically. Once Igor accepts them, rule P1 freezes them. The
  ones where the wording matters most: `responseEnd_iff` ("strictly after", where the prompt
  said "at or after"), `atMost_iff` and `atMost_all_iff` (which of the two the docstring
  means), and the two hypotheses on `v`.
+ *The docstring of `at_most`* (study repository; I do not change it). Suggested wording, if
  the docstring is to match `atMost_iff`: "Step rule: false at a step where p holds and
  p held at k or more earlier steps. Enforced at every step, it means that p holds at most k
  times." No change of code.
+ *`countBelow`*: Igor chose the form. To confirm: the four lines of Part III.1 as written.
+ *Named assumptions or inline?* The hypotheses on `v` are written inline in each theorem
  (`∀ e, ¬ (v a e = true ∧ v b e = true)`). Step M3 or M6 may want named definitions
  (for example `Exclusive v a b`). I kept them inline, so that nothing new must be trusted.
  The alternative is names. One theorem differs: `responseEnd_iff_of_exclusive` is
  stated for two formulas, so its hypothesis is about these formulas at the positions of the
  trace, not about `v` (Part IV.5). For two atoms it follows from a hypothesis on `v` by
  `atoms_exclusive`. The alternative is to state it for atoms only.
+ *Rule P1 and `countBelow`.* `AGENTS.md`, P1, names `Formula.lean` and `Semantics.lean` as
  frozen. `Count.lean` says in its header that `countBelow` changes only with Igor's approval,
  and the layout table of `AGENTS.md` lists it as trusted. I did not change the text of P1;
  to decide: whether `countBelow` is added there.
+ No action needed, for information: `docs/PLAN.md` records that the Python files of this
  step are unchanged from `81e9ef8` to `3d05cb4`.

== Next step

Step M3 (shield protocol): a model of `propose` / `executed` / `failed`
and the modes, and theorems T2 to T5. The statements "the shield blocks a call iff …" will
use T1 and, for rules built by patterns, the characterisations of this report.

#summary[
  The patterns are modelled and characterised. 35 new theorems are proved.
  No docstring claim is false; the summary line of `at_most` is true
  only for the enforced rule. Two readings rest on assumptions about atoms, which are
  explicit hypotheses and are trusted until M6.
]
