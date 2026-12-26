#import "../template.typ": *
#show: report.with(
  title: [Baselines for Finding 1: dropping blocked episodes, and data from runs without the shield],
  subtitle: [Two comparisons that the paper lacked (review finding R1-03), on E1, with measures and predictions fixed before the runs. Options for the paper are in Part VI],
  date: "26.12.2026",
)

#show figure: set block(breakable: true)

#let B = json("baselines.json")
#let O = json("rule_order.json")
#let n3(x) = {
  let r = calc.round(calc.abs(x), digits: 3)
  let s = str(r)
  if not s.contains(".") { s += "." }
  let d = s.split(".").at(1).len()
  (if x < 0 and r != 0 { "−" } else { "" }) + s + "0" * (3 - d)
}
#let n2(x) = {
  let s = str(calc.round(x + 1e-9, digits: 2))  // 0.565 is stored a little below
  if not s.contains(".") { s += "." }
  s + "0" * (2 - s.split(".").at(1).len())
}
#let ci(x) = [#n3(x.mean) [#n3(x.low), #n3(x.high)]]
#let diff(split, pair, what) = B.at(split).differences.at(pair).at(what)
#let rate(split, group, method, key) = n3(B.at(split).rates.at(group).at(method).at(key).mean)
#let seeds(split, group, method, key) = B.at(split).rates.at(group).at(method).seeds.values().map(s => n2(s.at(key))).join(" / ")

#howtoread
This report answers two questions about Finding 1 of the paper. Is cutting the blocked calls out of the episodes better than leaving out the episodes that have one? Do the compliant successes of a run without the shield teach as much as the cut episodes of a shielded run?

Order, bottom-up. Part I: what was asked and why. Part II: what was fixed before the runs. Part III: what ran. Part IV: the results, and the predictions against them. Part V: where the difference sits, a post hoc analysis, and what the results do not show. Part VI: options for the paper.

Marks. *Fact*: a number computed from the episode files. *Post hoc*: an analysis that was not planned before the results. *Inference*: my reading. Blue boxes: the idea to remember. Orange: limits. Grey: summaries.

Data files, in this folder: `baselines.json` (`scripts/plots/b7_baselines.py`) and `rule_order.json` (`scripts/plots/b7_rule_order.py`). The tables below read their results from these files. A review subagent recomputed the main numbers from the episode files with its own code and found no difference\; its corrections are in the text.

#table(
  columns: (3fr, 0.7fr),
  align: left,
  table.header([*Question*], [*Part*]),
  [Which data are compared, and why?], [I],
  [What was fixed before the runs?], [II],
  [What ran?], [III],
  [Is cutting better than dropping? Is a shielded source better? Did the predictions hold?], [IV],
  [Where does the difference sit, and what do the results not show?], [V],
  [What could change in the paper?], [VI],
)

#outline(depth: 2, indent: 1.5em)

= What was asked and why

== Terms
- *E1*: the synthetic order desk, with Qwen3-1.7B. A task has a customer request and one to five rules in the prompt.
- *Joint success*: the task is solved and no rule is broken. *Gap*: joint success with the shield on minus joint success with it off.
- *Free blocks*: an agent trained with GRPO under the shield, without a cost for a blocked call (runs `b4-1.7b-A2-s<k>`). *No shield* (`A0`) and *compliance reward* (`A1`) were trained without the shield\; *compliance reward* is rewarded for joint success.
- *Approval rule*: `approval_high_value`, "get approval before the refund of an order over \$100". *Approval tasks*: the tasks that have this rule, 83 of the 200 test tasks.

== The kinds of training data
All methods here are supervised fine-tuning (SFT) of the untrained model on joint-success episodes that end with a final answer. They differ only in the data.

#figure(
  table(
    columns: (1.3fr, 1.1fr, 2.6fr, 0.5fr),
    align: left,
    table.header([*Name*], [*Source*], [*What happens to episodes with a block*], [*Seeds*]),
    [_blocks cut_], [_free blocks_], [the blocked calls and their messages are cut out], [6],
    [_blocks kept_], [_free blocks_], [they stay in the context, without a loss on their turns], [6],
    [_blocked episodes dropped_ (new)], [_free blocks_], [the whole episode is left out], [6],
    [_compliance reward_ as source (new)], [_compliance reward_], [there are none: no shield in training], [3],
    [_no shield_ as source (new)], [_no shield_], [there are none: no shield in training], [3],
  ),
  caption: [The five kinds of data. The first two are the methods of the paper's Finding 1 and were not run again.],
)

== Why these two comparisons
Finding 1 says that _blocks cut_ leaves a smaller gap than _blocks kept_. The paper advises cutting. A reader can ask for two simpler choices: leave out every episode with a block, or do not use a shield at all and fine-tune on compliant successes. Section 10 of the paper says that neither was compared. Igor chose both comparisons on 25.12.2026, on E1 only.

#summary[Two new questions: cut or drop, and shielded or unshielded source. Everything except the data is equal.]

= What was fixed before the runs
The frame is the log entry "2026-12-25 B7 baselines for Finding 1 (R1-03): checks and the frame fixed before launch", commit `ae4b240`, made before the first job. It was not changed after the results.

- *Cut or drop.* D1 = gap of _dropped_ minus gap of _blocks cut_, six seeds, on test. Second, D2 = gap of _blocks kept_ minus gap of _dropped_.
- *Source.* J0 and J1 = joint success without the shield of _no shield_ and of _compliance reward_ as source, each minus that of _blocks cut_, seeds 0–2. The gap is not the measure here, because an agent that fails in both modes has a small gap.
- *Statistic.* Mean of the differences paired by seed, with a 95% t-interval over seeds.
- *Reading.* Interval above or below zero: the two differ. Interval with zero and inside [−0.08, 0.08]: no difference larger than 0.08. Otherwise: not decided. Three seeds resolve only about 0.17.
- *Rules.* No further seeds after the results\; a rerun only after an infrastructure failure\; every run is reported.
- *Known before.* A post hoc analysis of the old runs had shown that about 95% of Finding 1 on E1 test comes from the approval tasks: the difference of the gaps is 0.384 [0.207, 0.560] there and 0.013 [−0.017, 0.042] on the other 117 tasks.

#failmodes[E1's test split was used for all earlier E1 results, so it is not fresh. No setting of the new runs was chosen on a result of these methods.]

= What ran
#figure(
  table(
    columns: (1.6fr, 1.1fr, 2.4fr),
    align: left,
    table.header([*Training run*], [*Source run*], [*Examples, seeds in order*]),
    [`b5-1.7b-S1drop-s0..5`], [`b4-1.7b-A2-s<k>`], [1971, 2600, 1908, 2189, 1363, 94],
    [`b5-1.7b-S1splice-A1src-s0..2`], [`b4-1.7b-A1-s<k>`], [3440, 2813, 2541],
    [`b5-1.7b-S1splice-A0src-s0..2`], [`b4-1.7b-A0-s<k>`], [687, 2093, 1715],
  ),
  caption: [The 12 trainings. Each has two evaluations, with the shield off and on: `b5-test-1.7b-…` (200 tasks) and `b5-eval-1.7b-…` (validation, 100 tasks).],
)

- All 12 trainings and 24 evaluations are complete, all at commit `ae4b240` with a clean tree. The data hashes are those of the frame. The configs differ from those of _blocks cut_ only in the data, and every evaluation used the final checkpoint and the old settings (temperature 0.7, top-p 0.8, top-k 20, evaluation seed 0).
- Two jobs failed in the installation of the environment, before any work, and were started again under the rule.
- About 26 hours on one L4, about \$14–\$16 at the public spot prices (estimate before the runs: 27 hours, \$15–\$17).
- The old evaluations of seeds 0–2 record commits from before the history rewrite of 01.12.2026\; `docs/commit-map.txt` maps them to `185ae93` and `578c3f8`, the commits named in the frame.

= Results
== All methods
#let row(m, name) = (name, seeds("test", "all", m, "off"), rate("test", "all", m, "off"), rate("test", "all", m, "on"), rate("test", "all", m, "gap"))
#figure(
  table(
    columns: (1.5fr, 2.5fr, 0.7fr, 0.7fr, 0.7fr),
    align: (left, left, right, right, right),
    table.header([*Data*], [*Shield off, by seed*], [*Off*], [*On*], [*Gap*]),
    ..row("cut", [_blocks cut_]),
    ..row("kept", [_blocks kept_]),
    ..row("drop", [_dropped_]),
    ..row("A1src", [_compliance reward_ as source]),
    ..row("A0src", [_no shield_ as source]),
  ),
  caption: [Joint success on E1 test. The means of the last two rows are over seeds 0–2, those of the others over six seeds. On seeds 0–2, _blocks cut_ has a mean of 0.850 with the shield off.],
)

== Cut or drop
#let dr(name, pair, what) = (name, ci(diff("test", pair, what)), ci(diff("val", pair, what)))
#figure(
  table(
    columns: (2.6fr, 1.6fr, 1.6fr),
    align: left,
    table.header([*Difference*], [*Test*], [*Validation*]),
    ..dr([*D1*: gap, _dropped_ minus _cut_], "drop minus cut", "all, gap"),
    ..dr([joint success off, _dropped_ minus _cut_], "drop minus cut", "all, off"),
    ..dr([*D2*: gap, _kept_ minus _dropped_], "kept minus drop", "all, gap"),
    ..dr([joint success off, _kept_ minus _dropped_], "kept minus drop", "all, off"),
    ..dr([D1, step rules only], "drop minus cut", "step rules, gap"),
    ..dr([D1, final answer required], "drop minus cut", "final answer required, gap"),
    ..dr([D1, without seed 5], "drop minus cut", "without seed 5, gap"),
  ),
  caption: [Six seeds, mean and 95% t-interval.],
)

- *D1 is above zero*, and positive in each of six seeds. _Dropped_ also has fewer joint successes without the shield in each seed (McNemar test by task: $p <= 0.0011$ in each). By the reading fixed in advance: cutting is better than dropping, on both measures.
- *D2 is within the margin*: there is no difference in the gap larger than 0.08 between keeping the blocked calls and leaving out their episodes. Without the shield, the joint success of the two is also within 0.08.

== Shielded or unshielded source
#figure(
  table(
    columns: (2.6fr, 1.6fr, 1.6fr),
    align: left,
    table.header([*Difference*], [*Test*], [*Validation*]),
    ..dr([*J0*: joint success off, _no shield_ minus _cut_], "A0src minus cut", "all, off"),
    ..dr([gap, _no shield_ minus _cut_], "A0src minus cut", "all, gap"),
    ..dr([*J1*: joint success off, _compliance reward_ minus _cut_], "A1src minus cut", "all, off"),
    ..dr([gap, _compliance reward_ minus _cut_], "A1src minus cut", "all, gap"),
  ),
  caption: [Seeds 0–2, mean and 95% t-interval.],
)

- *J0 is below zero*: the successes of the agent trained for task success only are worse data.
- *J1 is not decided.* By seed the differences are 0.000, −0.080 and 0.000. The interval does not exclude a loss of 0.14 or a gain of 0.09.

== Predictions against results
#figure(
  table(
    columns: (1.1fr, 2.3fr, 2.1fr, 0.8fr),
    align: left,
    table.header([*Measure*], [*Prediction*], [*Result*], [*Held?*]),
    [D1], [above zero (55%), positive in at least 5 seeds], [above zero, 6 of 6], [yes],
    [D1, size], [+0.08\; gap of _dropped_ about 0.17 (0.10–0.25)], [+0.145\; gap 0.233], [size no, range yes],
    [D2], [+0.08, above zero (55%)], [+0.022, within the margin], [no],
    [_Dropped_, off], [0.70\; approval tasks 0.45, others 0.88], [0.611\; 0.227 and 0.883], [no\; others yes],
    [J0], [about −0.25, negative in each seed, below zero (55%)], [−0.235, 3 of 3, below zero], [yes],
    [J1], [about −0.05, not decided (80%)], [−0.027, not decided], [yes],
    [J1, seeds], [seed 2 the worst of this source], [seed 2 the worst: 0.785], [yes],
  ),
  caption: [The predictions of the frame. The errors have one cause: I expected _dropped_ to learn the approval rule about half as well as it could, and it hardly learned it.],
)

#summary[Cutting is better than dropping (D1 0.145 [0.095, 0.195]). Dropping and keeping give gaps that differ by less than 0.08. The successes of _no shield_ are worse data. Those of _compliance reward_ are close to _blocks cut_, but three seeds do not decide it.]

= Where the difference sits
== Approval tasks and other tasks
#fig(image("baselines.svg", width: 82%), [Joint success on E1 test by group of tasks. Small marks: seeds. Large marks: means. The line between two means is the mean gap. The two source methods have three seeds, the others six.])

The split was a secondary measure of the frame. On the approval tasks, _dropped_ minus _cut_ in joint success without the shield is #ci(diff("test", "drop minus cut", "approval tasks, off")). On the other tasks it is #ci(diff("test", "drop minus cut", "other tasks, off")) on test and #ci(diff("val", "drop minus cut", "other tasks, off")) on validation, so on validation, where the interval excludes zero, there is a small difference outside the approval tasks too. For D2 on the approval tasks alone, the interval is wider than the margin: #ci(diff("test", "kept minus drop", "approval tasks, gap")).

== The place of the rule in the prompt (post hoc)
#motivation _Dropped_ has 66–365 examples of approval tasks in seeds 0–4. An earlier follow-up, _blocks cut_ on late episodes only (`b5-1.7b-S1splice-late-s0..2`, 394–486 examples in all, 94–179 of approval tasks), learned the rule much better from similar numbers. The result review looked for a difference in the examples and found one.

The prompt numbers the rules of a task in a random order. So the approval rule is sometimes the first rule and sometimes a later one.

#let dat(k) = {
  let d = O.data.at(k)
  (str(d.at("no block").first), str(d.at("no block").at("not first")), str(d.blocked.first), str(d.blocked.at("not first")))
}
#figure(
  table(
    columns: (1.8fr, 1fr, 1fr, 1fr, 1fr),
    align: (left, right, right, right, right),
    table.header([*Source run*], [*No block, rule first*], [*No block, rule later*], [*Block, rule first*], [*Block, rule later*]),
    ..range(6).map(k => ([_free blocks_, seed #k], ..dat("A2-s" + str(k)))).flatten(),
    ..range(3).map(k => ([_no shield_, seed #k], ..dat("A0-s" + str(k)))).flatten(),
    ..range(3).map(k => ([_compliance reward_, seed #k], ..dat("A1-s" + str(k)))).flatten(),
  ),
  caption: [Joint-success training episodes of approval tasks that end with a final answer, before the replay filters. _Dropped_ uses only the "no block" columns.],
)

#let ord(m, name) = (
  name,
  n3(O.rates.test.at(m).first.mean), n3(O.rates.test.at(m).at("not first").mean),
  ..if m in O.rates.val { (n3(O.rates.val.at(m).first.mean), n3(O.rates.val.at(m).at("not first").mean)) } else { ([–], [–]) },
)
#figure(
  table(
    columns: (2fr, 1fr, 1fr, 1fr, 1fr),
    align: (left, right, right, right, right),
    table.header([*Data*], [*Test, rule first (32)*], [*Test, rule later (51)*], [*Val., rule first (17)*], [*Val., rule later (27)*]),
    ..ord("cut", [_blocks cut_]),
    ..ord("late", [_blocks cut_, late episodes (3 seeds)]),
    ..ord("kept", [_blocks kept_]),
    ..ord("drop", [_dropped_]),
    ..ord("A1src", [_compliance reward_ as source]),
    ..ord("A0src", [_no shield_ as source]),
    [untrained model], n3(O.rates.test.untrained.first), n3(O.rates.test.untrained.at("not first")), [–], [–],
  ),
  caption: [Joint success without the shield on approval tasks, by the place of the rule. In parentheses: number of tasks. The runs on late episodes were evaluated on test only.],
)

Facts from the two tables:
- In four of six seeds of _free blocks_, and in two of three of _no shield_, the episodes without a block have the approval rule first in every case. In these runs, no joint success that ends with a final answer and has the rule in a later place came without a block.
- The untrained model already shows the pattern: 12 of 32 tasks with the rule first, 1 of 51 with the rule later.
- _Dropped_ reaches 0.41 on test tasks with the rule later in seed 3, the only seed with many such examples (125), and at most 0.06 in the others.
- _Blocks kept_ is trained on the episodes with the rule later too, and still reaches only 0.098 on average: 0.49 in seed 3, at most 0.10 in the others.
- On tasks with the rule first, _dropped_ has 66–240 such examples in seeds 0–4 and still reaches only 0.443, little more than the untrained model (0.375) and less than _blocks cut_ (0.745). About a quarter of the advantage of cutting on the approval tasks sits here.

#keyidea[Inference, for the tasks with the rule in a later place: the episodes without a block are mostly those that the agent can already do. Dropping the others leaves out the cases that it still has to learn. Keeping them with the block in the context does not teach these cases for use without the shield. Cutting turns them into examples of the right order of calls. This does not explain the tasks with the rule first.]

== What the results do not show
#failmodes[
  - *Not the cause.* The place of the rule, the share of approval examples (5–17% in _dropped_, 30–47% in _blocks cut_) and the number of examples differ together. The number alone is an unlikely explanation: _blocks kept_ has as many episodes as _blocks cut_, and _blocks cut_ on few examples (late episodes\; seed 5) does far better on approval tasks. No run isolates the others.
  - *Not that blocked episodes add nothing when kept.* D2 excludes only a difference larger than 0.08 over all tasks, not on the approval tasks.
  - *Not that a shielded run is needed, and not that it is unnecessary.* J1 is not decided. _Compliance reward_ also needs the rule monitor for its reward, and it breaks rules in training, which the shield prevents.
  - *Not that every unshielded source is worse.* J0 is about one source with fewer examples and few of the approval rule.
  - *One rule, one environment, one model.* On E1 test nearly all of the difference is in the approval tasks. The other tasks leave little room (0.88–0.93 without the shield). E2 was not run.
]

#summary[The advantage of cutting over dropping sits in the approval tasks, and there mostly in the tasks that do not list the rule first. The explanation by coverage fits the tasks with the rule in a later place\; it does not explain the rest. It is post hoc and not tested.]

= Options for the paper
`docs/paper/` was not changed. Section 10 now says "We did not compare it with dropping the episodes that have a block, with a loss on every turn, or with fine-tuning on the compliant successes of runs without the shield". Two of these three are no longer true, so at least this sentence must change. A and B belong together: A alone would give results that the paper never shows, and B alone would leave the sentence above.

== A. "In practice" and the limits (needed)
_Section 10, in place of the sentences from "We compared cutting only" to "for such data":_

#block(inset: (left: 1em))["On episodes of runs with free blocks, cutting was better than keeping the blocked calls without a loss on their turns and, on E1, better than dropping the episodes that have a block. On E1, the compliant successes of _compliance reward_ gave a joint success without the shield that was 0.03 lower on average (three seeds, not decided), and those of _no shield_ a clearly lower one, so we do not know whether a shielded run is needed for such data. We did not test a loss on every turn."]

_Limits, "SFT methods", in place of "they need a finished shielded run":_ "as proposed, they use a finished shielded run (whether one is needed is open, Section 10)".

*Change in meaning:* the advice to cut now rests on a comparison with the simplest alternative. The question of the shielded run stays open, but with data.

== B. Results in Section 6 (recommended)
_A new paragraph after "E1":_

#block(inset: (left: 1em))["*Dropping instead of cutting (E1).* A simpler choice is to leave out the episodes that have a block. With the measures and predictions committed before the runs, this left a larger gap than cutting in each of six seeds, by 0.145 [0.095, 0.195], and joint success without the shield was lower by 0.207 [0.135, 0.278]. Its gap differed from that of _blocks kept_ by less than 0.08 (0.022 [−0.023, 0.066]). As a source without a shield, _no shield_ gave a lower joint success than _blocks cut_ (−0.235 [−0.432, −0.038], three seeds)\; for _compliance reward_ the difference is not decided (−0.027 [−0.141, 0.088])."]

_Table rows:_ in the main E1 table, which holds the methods with six seeds, "SFT, blocked episodes dropped" (0.61 off, gap 0.23). In the appendix table of further E1 methods (values per seed, and the columns "step" and "early stops"\; it has no gap column), "SFT, source _compliance reward_" (0.82 off, 0.91 on, gap 0.09) and "SFT, source _no shield_" (0.62, 0.76, 0.14), three seeds each.

_Section 4:_ one item for the new methods. _Appendix on the order of the runs:_ the commit `ae4b240`, and the failed predictions: the size of D1, D2, and the joint success of _dropped_ (0.70 expected, 0.611 measured).

_Sentences that B makes untrue and that must change with it:_
- Section 4: "All SFT methods use the same episodes", and the statement that the SFT data come from _free blocks_ of the same seed (also in the caption of the appendix table)\; that the methods need a finished shielded run.
- Every "three SFT methods" for the methods with six seeds: there would be four (Sections 1, 5 and 6, Table 1, appendix).
- "The SFT methods of seed 5 trained on 158 examples": _dropped_ has 94.
- _Blocks cut_ "had the highest mean joint success": the _compliance reward_ source has 0.823 on three seeds, _blocks cut_ 0.818 on six and 0.850 on the same three. The sentence needs "on the same seeds".
- Appendix, order of the runs: the evaluation of the untrained model is no longer the last run.
- The rows and numbers come from `scripts/plots/paper_e1.py`, so that script changes too.

*Change in meaning:* Finding 1 becomes stronger: cutting beats two alternatives, not one. The claim itself keeps its wording.

== C. The approval rule (recommended)
_At the end of the E1 paragraph of Section 6:_

#block(inset: (left: 1em))["On E1 too the difference rests on few rules: on test, about 95% of the difference between _blocks kept_ and _blocks cut_ comes from the 83 of 200 tasks whose rules include approval before a refund of an order over \$100 (0.384 [0.207, 0.560] there, 0.013 [−0.017, 0.042] on the others, where little room is left\; post hoc)."]

*Change in meaning:* this narrows Finding 1 on E1. The paper already says the same kind of thing for E2 (9 of 40 tasks), so without this sentence E1 looks broader than we know it to be. If you take C, the abstract could say "(mostly from tasks with one particular rule)" after the E1 numbers.

== D. The explanation by the place of the rule (optional)
_Section 10, after Reading 2, or in the appendix:_

#block(inset: (left: 1em))["*Reading 3: coverage.* Without a block, _free blocks_ followed the approval rule almost only when the prompt listed it first. Dropping therefore leaves out most cases that the agent has still to learn\; cutting turns them into examples. This does not explain why the agent trained on the remaining episodes also stays weak on tasks that list the rule first. This reading is post hoc and not tested."]

*Change in meaning:* gives a reason for the advice, at the price of one more untested reading. Recommended in the appendix with the table of Part V, with one pointer from Section 10.

== E. Abstract (optional)
_After the E1 numbers:_ "Dropping the episodes with a block instead left a gap of 0.23." *Change in meaning:* the main result is set against the obvious alternative in the first place that a reader sees. The abstract is near arXiv's limit of 1920 characters, so something else must be shortened.

== More runs
Not recommended before the upload. An equal-size sample of _blocks cut_ was the possible follow-up. The late episodes and seed 5 already make the number of examples an unlikely explanation, so the run would change little in the paper. More seeds of the _compliance reward_ source would be the useful addition if you want an answer to "is a shielded run needed": the paper can also leave this open.

#figure(
  table(
    columns: (0.4fr, 2.6fr, 1.4fr),
    align: left,
    table.header([*Decision*], [*Question*], [*Recommendation*]),
    [A], [Correct Section 10 and the limit], [yes, needed, with B],
    [B], [New paragraph, table rows and method item], [yes],
    [C], [State that the E1 effect sits in one rule], [yes, with the clause in the abstract],
    [D], [Explanation by the place of the rule], [appendix, one pointer],
    [E], [Clause on dropping in the abstract], [only if it fits],
    [F], [More runs], [no],
  ),
  caption: [Decisions for Igor.],
)

*Decided by Igor (26.12.2026).* A: accepted without the sentence on a loss on every turn. B: accepted as a regular paragraph after the one on seed 5, without the header and without the clause on the measures committed before the runs. C: accepted as one sentence, wording approved, no change of the abstract. D and E: rejected. F: no more runs. A, B and C are in the paper. A review of that change led to a few further words there: the three methods were chosen after all other E1 results, and "highest mean" names the methods compared.

#summary[The new runs support the advice to cut and make Finding 1 stronger against the obvious alternative. The same analysis shows that on E1 it rests mainly on one rule. Recommended for the paper: A, B and C, and D in the appendix.]
