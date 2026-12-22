import LtlShield.Formula

/-!
# Rule patterns (models of the pattern functions of the Python code)

MODEL of the functions that build rule formulas in the study repository (commit recorded in
`docs/PLAN.md`):

* `shield/formulas.py`: `any_of`, `precedence`, `absence_after`, `at_most`, `response_end`,
  `eventually_end`;
* `envs/e2_rules.py`: `paid`, `all_of`, `none_of`, and the formula of the rule
  `check_request_before_pay` in `rule_formulas`.

Each definition builds the same formula as the Python function it names. There are no proofs
in this file. What the formulas mean is proved in `PatternsCorrect.lean`.

Atoms are abstract here (`Formula.lean`). Where the Python code builds an atom with
`call(...)`, the Lean definition takes the atom as an argument, and the doc comment says which
Python atom the argument stands for.
-/

namespace LtlShield

variable {A : Type}

/-! ## `shield/formulas.py` -/

/-- `anyOf φ φs`: the disjunction of the non-empty list `φ :: φs`, built from the left:
`anyOf φ [ψ₁, ψ₂]` is `(φ ∨ ψ₁) ∨ ψ₂`.

Models `any_of` in `shield/formulas.py`: `result = formulas[0]`, then
`result = Or(result, f)` for each `f` of `formulas[1:]`. Python raises `ValueError` on the
empty list. The model takes the first formula and the list of the others as two arguments, so
the empty list cannot be written and the error case has no counterpart. -/
def anyOf (φ : Formula A) (φs : List (Formula A)) : Formula A :=
  φs.foldl .or φ

/-- Step rule "`trigger` only after `required`": `trigger → Y O required`.

Models `precedence` in `shield/formulas.py`. -/
def precedence (trigger required : Formula A) : Formula A :=
  .imp trigger (.yesterday (.once required))

/-- Step rule "no `trigger` after `earlier`": `trigger → ¬ Y O earlier`.

Models `absence_after` in `shield/formulas.py`. -/
def absenceAfter (trigger earlier : Formula A) : Formula A :=
  .imp trigger (.not (.yesterday (.once earlier)))

/-- `chain p n`: the value of the variable `chain` in `at_most` after `n` rounds of its loop.
Before the loop it is `p`. One round replaces `chain` by `p ∧ Y O chain`.

Models the lines `chain = p` and `for _ in range(k): chain = And(p, Yesterday(Once(chain)))`
of `at_most` in `shield/formulas.py`. -/
def chain (p : Formula A) : Nat → Formula A
  | 0 => p
  | n + 1 => .and p (.yesterday (.once (chain p n)))

/-- Step rule built by `at_most(k, p)`: the negation of the chain after `k` rounds.

Models `at_most` in `shield/formulas.py`. Python raises `ValueError` for `k < 0`. Here `k` is
a natural number, so a negative `k` cannot be written and the error case has no counterpart. -/
def atMost (k : Nat) (p : Formula A) : Formula A :=
  .not (chain p k)

/-- End rule "every `trigger` is followed later by a `response`": `¬ (¬response S trigger)`.

Models `response_end` in `shield/formulas.py`. -/
def responseEnd (trigger response : Formula A) : Formula A :=
  .not (.since (.not response) trigger)

/-- End rule "`p` happened at some step": `O p`.

Models `eventually_end` in `shield/formulas.py`. -/
def eventuallyEnd (p : Formula A) : Formula A :=
  .once p

/-! ## `envs/e2_rules.py` -/

/-- A payment that pays one given bill: `pay ∧ Y (¬req S reqBill)`.

Models `paid(bill)` in `envs/e2_rules.py`. The arguments stand for the Python atoms
`pay` = `call("make_payment")`, `req` = `call("send_payment_request")` and
`reqBill` = `call("send_payment_request", bill_id=bill)`. -/
def paid (pay req reqBill : A) : Formula A :=
  .and (.atom pay) (.yesterday (.since (.not (.atom req)) (.atom reqBill)))

/-- `allOf φs`: the conjunction of a list of formulas, `true` for the empty list.

Models `all_of` in `envs/e2_rules.py`: `result = Const(True)`, then for each `f` of the list
`result = f if result == Const(True) else And(result, f)`. The test `result == Const(True)`
is the reason for `[DecidableEq A]`: Lean must be able to decide whether two formulas are
equal, and for this it must be able to decide whether two atoms are equal. -/
def allOf [DecidableEq A] (φs : List (Formula A)) : Formula A :=
  φs.foldl (fun result f => if result = .const true then f else .and result f) (.const true)

/-- `noneOf φs`: the negated disjunction of a list of formulas, `true` for the empty list.

Models `none_of` in `envs/e2_rules.py`:
`Not(any_of(formulas)) if formulas else Const(True)`. -/
def noneOf : List (Formula A) → Formula A
  | [] => .const true
  | φ :: φs => .not (anyOf φ φs)

/-- The rule `check_request_before_pay` of E2: `pay → Y (¬req S (chk ∧ O req))`.

Models the formula assigned to `f["check_request_before_pay"]` in `rule_formulas` in
`envs/e2_rules.py`. The arguments stand for the Python atoms `pay` = `call("make_payment")`,
`req` = `call("send_payment_request")` and `chk` = `call("check_payment_request")`. -/
def checkRequestBeforePay (pay req chk : A) : Formula A :=
  .imp (.atom pay)
    (.yesterday (.since (.not (.atom req)) (.and (.atom chk) (.once (.atom req)))))

/-! ## The shapes of the formulas on small inputs

Each example was compared by eye with the text that Python prints for the same input
(`str` of the formula; 16 inputs, 17.12.2026, with `a = call("a")` and so on). The Python
text is in the comment. `rfl` proves an equation whose two sides compute to the same formula.
These examples guard the definitions against slips such as a swapped argument. They are not a
replacement for the differential tests of step M6. -/

section Shapes

variable (a b c : Formula A)

-- `any_of([a, b, c])`: `(a | b) | c`;  `any_of([a])`: `a`
example : anyOf a [b, c] = .or (.or a b) c := rfl
example : anyOf a [] = a := rfl
-- `precedence(a, b)`: `a -> (Y (O b))`
example : precedence a b = .imp a (.yesterday (.once b)) := rfl
-- `absence_after(a, b)`: `a -> (!(Y (O b)))`
example : absenceAfter a b = .imp a (.not (.yesterday (.once b))) := rfl
-- `at_most(0, a)`: `!a`
example : atMost 0 a = .not a := rfl
-- `at_most(1, a)`: `!(a & (Y (O a)))`
example : atMost 1 a = .not (.and a (.yesterday (.once a))) := rfl
-- `at_most(2, a)`: `!(a & (Y (O (a & (Y (O a))))))`
example : atMost 2 a =
    .not (.and a (.yesterday (.once (.and a (.yesterday (.once a)))))) := rfl
-- `response_end(a, b)`: `!((!b) S a)`
example : responseEnd a b = .not (.since (.not b) a) := rfl
-- `eventually_end(a)`: `O a`
example : eventuallyEnd a = .once a := rfl
-- `none_of([])`: `true`;  `none_of([a, b])`: `!(a | b)`
example : noneOf ([] : List (Formula A)) = .const true := rfl
example : noneOf [a, b] = .not (.or a b) := rfl

-- For `allOf`, the atoms are the numbers 0, 1, 2, so that Lean can decide the equality test.
-- `all_of([])`: `true`;  `all_of([a])`: `a`;  `all_of([a, b, c])`: `(a & b) & c`
example : allOf ([] : List (Formula Nat)) = .const true := by decide
example : allOf [.atom 0] = (.atom 0 : Formula Nat) := by decide
example : allOf [.atom 0, .atom 1, .atom 2] =
    (.and (.and (.atom 0) (.atom 1)) (.atom 2) : Formula Nat) := by decide
-- A `true` in the list is dropped only while the result is still `true`:
-- `all_of([Const(True), a, b])`: `a & b`;  `all_of([a, Const(True), b])`: `(a & true) & b`
example : allOf [.const true, .atom 0, .atom 1] =
    (.and (.atom 0) (.atom 1) : Formula Nat) := by decide
example : allOf [.atom 0, .const true, .atom 1] =
    (.and (.and (.atom 0) (.const true)) (.atom 1) : Formula Nat) := by decide

end Shapes

end LtlShield
