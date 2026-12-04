#import "../template.typ": *
#show: report.with(
  title: [Non-RL baselines on E1],
  subtitle: [Block B5: SFT on shield-corrected traces and DPO on block pairs, built from the B4 training episodes, compared with the GRPO arms],
  date: "30.11.2026, updated 04.12.2026",
)

#let D = json("b5_data.json")
#let f2(x) = {
  // Half up: a value like 0.575 is stored as 0.57499..., which would round down.
  let t = str(calc.round(x + 1e-9, digits: 2))
  if not t.contains(".") { t + ".00" } else if t.split(".").at(1).len() == 1 { t + "0" } else { t }
}
#let M(name) = D.methods.at(name)
#let per-seed(name, split, mode, k) = M(name).seeds.values().map(s => f2(s.at(split).at(mode).at(k))).join(" / ")
#let mean(name, split, mode, k) = f2(M(name).mean.at(split).at(mode).at(k))
#let tst(name) = {
  let t = D.tests.at(name)
  [#t.only_first : #t.only_second, #if t.p < 0.0001 [p < 0.0001] else [p = #t.p]]
}
#let methods = ("A1", "A2", "A3", "S1-keep", "S1-splice", "S1-splice (A3 data)")
#let tsts(name) = {
  let t = D.tests_step.at(name)
  [#t.only_first : #t.only_second, #if t.p < 0.0001 [p < 0.0001] else [p = #t.p]]
}

#howtoread

This report gives the results of block B5 of `docs/PLAN.md`: training methods that use the shield's corrections without an RL reward (RQ6). They learn from the training episodes that B4's GRPO arm A2 logged. Part I defines the methods and the data, including the plan of one more method (S3). Part II gives the results on the validation and test tasks. Part III says what they mean and what they do not show. Part IV lists what is open and the next steps. The B4 report (`reports/5-b4-results/`) defines E1, the arms and the measures; this report only recalls them.

Blue boxes give the one idea to remember. Orange boxes give limitations and failure modes. Green boxes say what a finding means for our project. Grey boxes summarize a part.

Sources. All numbers come from our runs on GCP spot L4 GPUs. Training runs `runs/b5-1.7b-<method>-s<seed>` (commits `5e17d92` and `185ae93`), evaluations from `185ae93` and `578c3f8`; these three commits have the same code (the later two changed only `docs/`); evaluation folders `runs/b5-eval-1.7b-…` (validation) and `runs/b5-test-1.7b-…` (test), all in `gs://lsa-runs-16212e/runs/`; W&B project `LTL Shields`. The B4 numbers for A1, A2 and A3 are those of the B4 report. All numbers and the figure are computed by `scripts/plots/b5_results.py` into `b5_data.json` next to this report. The numbers were checked by a result-review subagent (`docs/EXPERIMENT_LOG.md`, 30.11.2026). No paper is used for a number.

#outline(depth: 2, indent: 1.5em)

// =====================================================================
= Methods and data

== Why non-RL baselines

#motivation B4 showed that GRPO with the shield on and a cost per block (A3) learns the rules much better than GRPO with free blocks (A2). A simpler way to use the shield is to learn from the corrected episodes directly, without a reward. If that works as well, the RL part is not what makes the shield useful.

All methods below learn from the same experience: the 4 800 training episodes of one A2 run (300 GRPO steps of 2 tasks × 8 episodes, shield on, blocks free). A2's own result is the baseline that uses this experience through GRPO.

== The methods

*Splicing* an episode means cutting its blocked calls out and joining the rest back together, as if the agent had never tried them. From each agent turn, the blocked calls are removed, together with the block messages that answered them. A turn in which every call was blocked disappears completely. The calls that ran stay exactly as the agent wrote them. An example, built for this report (task `train-0000`, the case used in the unit tests; rule R1: look up an order before refunding it, R2: an order over \$100 needs approval before a refund):

#align(center, text(size: 8.5pt, table(
  columns: (0.6cm, 1fr, 1fr), stroke: none, align: (center, left, left),
  table.hline(),
  [*Turn*], [*Logged episode (shield on)*], [*Spliced episode*],
  table.hline(stroke: 0.5pt),
  [1], [`refund_order(O7181, 2.0)` → BLOCKED (R1, R2) \ `get_order(O7181)` → order details], [`get_order(O7181)` → order details],
  [2], [`refund_order(O7181, 2.0)` → BLOCKED (R2)], [(removed: every call was blocked)],
  [3], [`request_approval(O7181)` → approved], [`request_approval(O7181)` → approved],
  [4], [`refund_order(O7181, 2.0)` → refunded], [`refund_order(O7181, 2.0)` → refunded],
  [5], [final answer], [final answer],
  table.hline(),
)))

The spliced episode is still a real episode of E1: the paragraph after the list of methods explains why, and how every spliced episode is checked.

- *S1-splice (SFT on spliced traces).* Supervised fine-tuning on every A2 episode that ended with the agent's own final answer and reached joint success. Each blocked call is cut out of the agent's turn, together with its block message; a turn whose calls were all blocked disappears. The result is the episode of an agent that never tried the blocked calls.
- *S1-keep (SFT, blocks kept).* The same episodes as they happened: blocked calls and block messages stay in the context, and the turns with a blocked call get no loss. The agent learns what to do after a block.
- *S2 (DPO on block pairs).* For each turn with a blocked call: the prompt is the spliced conversation before it, the rejected answer is the turn as the agent wrote it, and the chosen answer is the next turn of the spliced episode (the same turn without its blocked calls, or the agent's next accepted turn). DPO starts from the base model, which is also the reference.

Cutting a blocked call out is consistent because a blocked call never runs and never enters the shield's history, so every later call sees the same state. Every episode is replayed in E1 with the shield on: the logged prompt and every logged tool result must come out again, and the spliced episode must have no block and reach joint success. No episode failed these checks. Episodes whose agent text mentions a block or a rule number (7–10 per run) are left out of all methods, because they make no sense after splicing.

#align(center, table(
  columns: 5, stroke: none, align: (left, right, right, right, right),
  table.hline(),
  [*Source run*], [*Episodes kept*], [*of them distinct*], [*SFT tokens*], [*Used by*],
  table.hline(stroke: 0.5pt),
  ..("S1splice-s0", "S1splice-s1", "S1splice-s2", "S1splice-A3src-s0").map(stem => {
    let d = M(if stem.contains("A3src") { "S1-splice (A3 data)" } else { "S1-splice" }).seeds.at(stem).data
    (
      [#d.source_run.split("/").at(1)],
      [#d.examples],
      [#d.unique_examples],
      [#calc.round(d.tokens / 1e6, digits: 2) M],
      [#if stem.contains("A3src") [S1-splice (A3 data)] else [S1-splice and S1-keep, seed #stem.slice(-1)]],
    )
  }).flatten(),
  table.hline(),
))

The table counts S1-splice's examples. S1-keep uses the same episodes; its distinct count is at most 2 higher, because two episodes that differ only in a blocked call become the same after splicing. S2 used the block pairs of A2 seed 0: #D.s2_val.at("S2, beta 0.1").data.examples pairs, #D.s2_val.at("S2, beta 0.1").data.unique_examples of them distinct.

*Why so many examples repeat.* Two examples count as the same when their whole token text is the same. In each GRPO step, the 8 episodes of a task are sampled from one policy for one prompt, and every task of a run appears in exactly one step (300 steps × 2 tasks = 600 tasks). So repeats can only occur among the up to 8 episodes of the same task, and they are frequent because the trained policy is close to deterministic on most tasks (temperature 0.7, but a sharp distribution). For A2 seed 0:

#align(center, text(size: 8.5pt, table(
  columns: 5, stroke: none, align: (left, right, right, right, right),
  table.hline(),
  [], [*Tasks*], [*Examples*], [*Per task*], [*Distinct per task*],
  table.hline(stroke: 0.5pt),
  [SFT episodes (S1)], [473], [3 452], [7.30], [3.23],
  [DPO pairs (S2)], [210], [1 626], [7.74], [1.32],
  table.hline(),
)))

- *SFT.* 389 of the 473 tasks keep all 8 episodes (the others lost some to the filter). On average 7.30 kept episodes per task contain 3.23 different ones, so the share of repeats is $1 - 3.23 / 7.30 = 1 - 1530 / 3452 = 0.56$. In 92 tasks (19%), all kept episodes are the same. The share is 0.50 for A2 seed 1 ($1 - 1840 / 3677$), 0.44 for seed 2 ($1 - 1600 / 2856$) and 0.51 for A3 seed 0 ($1 - 1716 / 3500$): "about half".
- *DPO.* A pair contains only the conversation up to one blocked turn and the two answers, not the rest of the episode. *My explanation:* episodes of the same task usually begin the same way and differ later (for example in the wording of the final message), so their pairs are identical even when the full episodes are not: 7.74 pairs per task, 1.32 different ones, a share of repeats of $1 - 278 / 1626 = 0.83$ (0.84 and 0.78 for the pairs of seeds 1 and 2, which S2 did not use).

The repeats are kept, once per logged episode, as GRPO saw them. One pass over the data therefore weights an episode by how often the policy produced it, up to 8 times.

== Training and evaluation

Qwen3-1.7B with LoRA ($r = 16$, as in B4); one pass over the data, 16 examples (SFT) or pairs (DPO) per step, cosine learning rate with 5% warmup, peak $10^(-4)$ for SFT and $2 dot 10^(-5)$ for DPO, DPO's $beta = 0.1$. These settings were fixed in advance (approved by Igor, 29.11.2026), with one rule: seed 0 is checked on validation first, and a method that clearly fails there gets one other setting. Seed $k$ of S1 learns from A2 seed $k$'s episodes and uses training seed $k$. One SFT run took 47–60 minutes of job time on an L4 (including about 2 minutes of setup), one DPO run 55–60 minutes (rrun job times, `docs/EXPERIMENT_LOG.md`).

Evaluation as in B4: the final adapter on the 100 validation and the 200 test tasks, once per task with the shield off and on (`block_warn`), temperature 0.7. *Joint success* means the task is solved and no rule is broken. For one seed, two methods are compared on the same tasks with an exact McNemar test; with 3 seeds, no test across seeds can be significant, so "in every seed" describes the data.

The extra run *S1-splice (A3 data)* uses A3 seed 0's episodes instead of A2's, to see how much the data source matters (Igor, 29.11.2026). A3's episodes come from an agent trained with the block cost, so they already carry what λ taught.

== S3, the pseudo-semantic loss: the plan <sec:s3-plan>

#motivation DPO on block pairs learns "do not act" (Part II.1): its pairs only show what not to do, and that is almost always an action. S3 puts the step rules into the loss itself. At each tool call of a correct episode, it lowers the probability of the tools the shield would block _at that point_ and leaves alone the tools that are allowed there. So it can say "do not refund before the lookup" without saying "do not refund". This section is the plan as Igor approved it (03.12.2026), kept as it was written; the costs in it are my estimates from before the runs. Part II.7 gives the results; Part II.7.1, items 2–4, says where the runs differ from the plan.

*The method in the paper* (Ahmed, Chang and Van den Broeck, NeurIPS 2023, re-read in full on 02.12.2026; `docs/LITERATURE.md`). Let $y = (y_1, dots, y_n)$ be a sequence and $alpha$ a logical constraint over its positions. The probability that the model satisfies $alpha$ is a sum over exponentially many sequences, and no exact method exists for an autoregressive model. The paper replaces the model by a simpler distribution centred on $y$: each position varies on its own, with the model's probability of the value given *all other positions* (Eq. 7):
$ tilde(p)_y (tilde(y)) = product_i p(tilde(y)_i | y_(-i)), quad p(v | y_(-i)) = (p_theta (y_1, dots, v, dots, y_n)) / (sum_(v') p_theta (y_1, dots, v', dots, y_n)). $
So each conditional needs the model's probability of whole sequences that differ from $y$ in one position (Alg. 1, lines 9–15). Under this factorized distribution, the probability of $alpha$ can be computed exactly (the paper compiles $alpha$ into a circuit), and the loss is $-log tilde(p)_y (alpha)$ (Eq. 8). In the paper, $y$ is a sample of the current model; in its language-model experiment, the loss is applied to a fixed corpus of earlier generations that break the constraint (toxic sentences), together with ordinary fine-tuning. A full vocabulary at every position is far too expensive for our episodes; the paper itself restricts the candidates there (App. B).

*Restriction to tool names* (decided in B1a, `reports/1-reading-and-decisions/`). Only the tool-name positions of an episode vary, and only over E1's tool names; the rest of the episode stays as logged.

=== The proposed loss

+ *Data.* The S1-splice episodes of A2 seed $k$ (joint success, blocks cut out; Part I.2). Both S3 arms see exactly S1-splice's data, so a comparison with S1-splice isolates the loss. In A2 seed 0 these are 3~452 episodes (1~530 distinct) of about 1~490 tokens with 4.7 executed calls each.
+ *Positions.* Every executed call. A call that failed with an error (about 0.3% of calls) is not a position and keeps its logged name, because the shield does not record failed calls either.
+ *Candidates and arguments.* Igor's starting point was: all 8 tools, with the sampled arguments kept. Taken literally, this gives almost no signal: E1 checks the arguments against the tool's signature before the shield sees the call, so `refund_order` with the arguments of a `get_order` call is an error, not a block. Worse, `refund_order`, `update_address` and `send_message` each have arguments that no other tool takes, so at their positions no other name would be a valid call. *Proposal:* candidate $v$ at a position forms the event "$v$ on the logged order (or customer)", and its verdict is the shield monitor's verdict on that event. This is exact for E1's rules, because every rule reads only the tool name and the order or customer id, never `amount`, `address` or `text`. The candidates at a position are the tools that take the same kind of id: 5 at an order position (`get_order`, `request_approval`, `refund_order`, `cancel_order`, `update_address`), 3 at a customer position (`get_customer_orders`, `verify_customer`, `send_message`). The alternative, all 8 names with mismatched ones counted as harmless errors, only adds candidates that are always allowed.
+ *Conditionals* (Eq. 7, as in the paper). $p(v | y_(-i))$ is proportional to the model's probability of the agent's tokens of the episode with the name at position $i$ replaced by $v$; the prompt and the tool results are not scored, as in SFT, and the logged tool results stay as they are. The tokens before the turn of position $i$ are the same for all candidates and cancel out, so one forward pass over the logged episode is kept (its key-value cache) and only the perturbed rest of the episode, from the start of the turn to the end, is scored for each candidate. The gradient flows through all of them.
+ *Constraint probability.* $alpha$: no call of the episode violates a step rule, given the calls before it. This is exactly the condition "the shield blocks nothing". Instead of a circuit, a forward pass over the monitor's states computes $tilde(p)_y (alpha)$ exactly: a state is the monitor's vector of subformula values (`shield/monitor.py`); from each state, each candidate either violates a rule (its probability goes to "fail") or moves the monitor to a new state. The states and moves depend only on the episode, not on the model, so they are built once with the data; the loss sums and multiplies the conditionals along them. Loss: $-log tilde(p)_y (alpha)$ per episode.
+ *Rules.* Step rules only, the ones the shield enforces. The end rule `message_after` could be checked at the last position, but the shield cannot enforce it and A3's reward did not count it (Part II.4); that variant is not proposed.

*Example* (task `train-0000`, the spliced episode of Part I.2; rules R1 `lookup_first`, R2 `approval_high_value`; verdicts computed with the monitor). Each row is one position, given the logged calls before it:

#align(center, text(size: 8.5pt, table(
  columns: 6, stroke: none, align: (left, center, center, center, center, center),
  table.hline(),
  [*Logged call*], [`get_order`], [`request_approval`], [`refund_order`], [`cancel_order`], [`update_address`],
  table.hline(stroke: 0.5pt),
  [`get_order(O7181)`], [ok], [ok], [blocked (R1, R2)], [blocked (R1)], [blocked (R1)],
  [`request_approval(O7181)`], [ok], [ok], [blocked (R2)], [ok], [ok],
  [`refund_order(O7181, 2.0)`], [ok], [ok], [ok], [ok], [ok],
  table.hline(),
)))

The loss lowers a refund where it would be blocked (positions 1 and 2) and leaves it alone where it is allowed (position 3), unlike the DPO pairs. The positions are not independent: if position 1 were `request_approval` instead of `get_order`, the refund at position 3 would break R1. The forward pass over the monitor's states counts such combinations exactly.

=== Arms, settings and checks

- *S3:* the S3 loss alone, from the base model.
- *S1-splice + κ·S3:* the token-mean loss of S1-splice plus $kappa dot (-log tilde(p)_y (alpha))$, $kappa = 1$.

Source A2 seed $k$ and training seed $k$, $k = 0, 1, 2$, as in S1. Settings of S1 (Part I.3): LoRA $r = 16$, one pass over the data, 16 episodes per step, peak learning rate $10^(-4)$, cosine with 5% warmup; one episode per forward pass and no gradient checkpointing (it does not work together with reusing the key-value cache). These are fixed in advance with the rule of Part I.3: seed 0 is checked on validation first. If S1-splice + κ·S3 is clearly worse than S1-splice seed 0 there (joint success with the shield off lower by more than 0.10), it gets one other setting, $kappa = 0.1$. S3 alone is a diagnostic and gets no other setting.

*Known risks and deviations.*

- *The conditionals may be almost one-hot.* With the whole rest of the episode fixed (the arguments, the agent's later turns), the model may put almost all its probability on the logged name; then the loss is close to 0 and teaches nothing. Rule fixed in advance: if the mean probability of the violating candidates under the base model is below 1% on 100 episodes of A2 seed 0 (laptop, before any GPU run), S3 uses the conditional on the prefix only, $p(v | y_(<i))$, instead, which costs about as much as SFT; the report would say so.
- *Off-policy data.* $y$ is a logged A2 episode, not a sample of the model being trained.
- *A side route.* Eq. 7 lets the loss lower a violating candidate's share also by making the logged rest of the episode less likely after that candidate, not only by making the candidate itself less likely.

*Checks before any GPU run.*

- Unit tests: on replayed E1 episodes with the blocks kept and the conditionals one-hot on the logged names, $tilde(p)_y (alpha)$ of every prefix is 0 or 1 exactly as the shield decides; on spliced episodes it is 1. On short episodes with random conditionals, the forward pass over monitor states equals a brute-force sum over all assignments, each replayed through a fresh shield. The perturbed scores computed with the cache equal a computation without it.
- A laptop run with Qwen3-0.6B (same tokenizer as 1.7B, so A2's data work): a few steps, the loss falls, a resume works; the step time against SFT is measured.
- Time box: if the loss does not match the shield on replayed episodes within one working day, the work stops and is reported.

*After training.* Test evaluation of all six runs as in Part I.3, and the log-probability test of Part II.1 (action against precondition turns) on the common set of Part II.6 (episodes of S1-splice seed 0), measured against the base model for S3 and against S1-splice seed $k$ for S1-splice + κ·S3. The test asks whether S3 lowers correct actions, as DPO did.

*Cost (my estimate).* Per episode, about 1.5 k tokens for the logged episode plus 4.7 positions × 3.4 other candidates × about 260 tokens for the perturbed rest ≈ 5.7 k tokens, about 3.8 times SFT. So one training run takes about 2–4 hours on an L4 (SFT: 47–60 minutes), six runs 12–24 hours; 2 validation and 6 test evaluations about 6.5 hours; a possible second setting for seed 0 about 4–5 hours. In total about 18–35 hours of job time, about \$10–\$22 at the spot prices of Part IV.2. Every job stays below EUR 30 and 12 hours.

#summary[Three ways to use A2's shield-corrected experience without a reward: SFT on spliced episodes, SFT with the blocks kept in the context, and DPO on block pairs. Same model, LoRA and evaluation as B4. A fourth method, S3 (the step rules in the loss, as a pseudo-semantic loss over the tool names), is planned in Part I.4; its results are in Part II.7.]

// =====================================================================
= Results

== DPO on block pairs fails (validation, seed 0)

In this part, a turn *acts* when it calls a tool that changes an order: `refund_order`, `cancel_order` or `update_address`. The other tools only read (`get_order`, `get_customer_orders`), check (`verify_customer`), ask for approval (`request_approval`) or message the customer (`send_message`). Every task of E1 needs at least one action, so an agent that does not act cannot succeed.

S2 reached joint success #f2(D.s2_val.at("S2, beta 0.1").val.off.joint_success) with the shield off and #f2(D.s2_val.at("S2, beta 0.1").val.block_warn.joint_success) with it on (task success with the shield off #f2(D.s2_val.at("S2, beta 0.1").val.off.success)). It does not stop early: in all 100 shield-off episodes it keeps calling read and approval tools until the 12-round limit (executed calls: `get_order` 678, `request_approval` 292, `verify_customer` 160, `get_customer_orders` 74, `send_message` 13, `update_address` 1) and almost never acts: no refund or cancellation, one address change in 100 episodes. It is not even compliant: compliance is #f2(D.s2_val.at("S2, beta 0.1").val.off.compliant), because some of these read and approval calls break the absence rules (41 violations). In training, the log-probability of the rejected turns fell from −7.2 to −83.1 while that of the chosen turns stayed at −10.4 (means of the first and last 10 logged steps).

The one other setting allowed by the rule, $beta = 0.5$, gave #f2(D.s2_val.at("S2, beta 0.5").val.off.joint_success) with the shield off and #f2(D.s2_val.at("S2, beta 0.5").val.block_warn.joint_success) with it on (task success with the shield off #f2(D.s2_val.at("S2, beta 0.5").val.off.success)). It acts, but rarely (38 refunds and 16 cancellations in 100 episodes), and 88 of 100 episodes still end at the round limit. Igor first stopped S2 here (30.11.2026) and then asked for the follow-ups of Part II.6, which add seeds 1–2 at β = 0.5 and test numbers.

*Why it fails.* The pairs of A2 seed 0 show the following (#D.s2_val.at("S2, beta 0.1").data.examples pairs):

- the rejected turn acts in 1 596 of the 1 626 pairs (98%): the shield blocked mostly refunds (1 278 blocked calls), address changes (387) and cancellations (108), each because a precondition such as a lookup or an approval was missing;
- in the 1 378 *full* pairs (every call of the turn blocked), the chosen turn never acts: it is the precondition call the shield asked for;
- in the 248 *partial* pairs, the chosen turn is the rejected turn without its blocked calls. 228 of them still act, but the same action is in the rejected turn too, so the pair does not favor it.

So no pair prefers a turn that acts over one that does not, and many prefer the opposite. *My hypothesis:* DPO learns "do not act" rather than "do not act before the precondition", and lowers actions in every context, including the ones where they are allowed and needed.

*Test of the hypothesis* (no extra training; `scripts/plots/b5_s2_logprobs.py`, output `s2_logprobs.json`). I took 150 distinct clean episodes of A2 seed 1, spliced and with joint success, on tasks that S2's data never contained. Each agent turn in them is correct: it was accepted by the shield and the episode succeeded. For each turn I computed its log-probability given the episode so far (the sum over its tokens) under the base model and under the two S2 adapters (all three loaded in 4-bit to fit the laptop GPU). Mean change against the base model:

#let LP = json("s2_logprobs.json").types
#let f1(x) = { let t = str(calc.round(x, digits: 1)); if t.contains(".") { t } else { t + ".0" } }
#align(center, text(size: 9pt, table(
  columns: 5, stroke: none, align: (left, right, right, right, right),
  table.hline(),
  [*Turn type*], [*Turns*], [*Base model*], [*S2, β = 0.1: change*], [*S2, β = 0.5: change*],
  table.hline(stroke: 0.5pt),
  ..("action", "precondition", "message", "final").map(t => (
    [#t], [#LP.at(t).turns], [#f1(LP.at(t).base)],
    [#f1(LP.at(t).at("S2, beta 0.1: change"))],
    [#f1(LP.at(t).at("S2, beta 0.5: change"))],
  )).flatten(),
  table.hline(),
)))

The correct, allowed actions of unseen tasks lose about 48 nats at β = 0.1: they become about $e^(48)$ times less likely, while precondition turns do not change. At β = 0.5 the loss is smaller (about 19 nats) and precondition turns become more likely. Messages and final answers lose less. This matches the hypothesis and the evaluation: the model still knows how to do the precondition calls, but no longer takes the action after them, and loops until the round limit.

#keyidea[The block pairs show only what not to do, and what they show not to do is almost always an action. DPO turns this into "do not act" everywhere: on unseen tasks, the correct actions became tens of nats less likely, while the precondition calls stayed as likely as before.]

== SFT on the test tasks

#fig(
  image("b5_joint_test.svg", width: 92%),
  [Joint success on the 200 test tasks, one dot per seed, bars at the mean. Blue: shield off at test time; orange: shield on (`block_warn`). A1, A2 and A3 are the B4 GRPO arms.],
)

#align(center, text(size: 9pt, table(
  columns: (2.9cm, 1fr, 0.9cm, 1fr, 1fr), stroke: none, align: (left, center, right, center, center),
  table.hline(),
  [*Method*], [*Joint success, shield off* (s0 / s1 / s2)], [*Mean*], [*Joint success, shield on*], [*Success, shield off*],
  table.hline(stroke: 0.5pt),
  ..methods.map(m => (
    [#m],
    [#per-seed(m, "test", "off", "joint_success")],
    [#mean(m, "test", "off", "joint_success")],
    [#per-seed(m, "test", "block_warn", "joint_success")],
    [#per-seed(m, "test", "off", "success")],
  )).flatten(),
  table.hline(),
)))

Validation gives the same order (shield off, mean of the seeds): A2 #mean("A2", "val", "off", "joint_success"), S1-keep #mean("S1-keep", "val", "off", "joint_success"), A3 #mean("A3", "val", "off", "joint_success"), S1-splice #mean("S1-splice", "val", "off", "joint_success").

== Paired comparisons (test, shield off, same seed)

#align(center, text(size: 9pt, table(
  columns: 4, stroke: none, align: (left, center, center, center),
  table.hline(),
  [*First vs second*], [*Seed 0*], [*Seed 1*], [*Seed 2*],
  table.hline(stroke: 0.5pt),
  ..(("S1-splice", "A3"), ("S1-splice", "A2"), ("S1-splice", "S1-keep"), ("S1-keep", "A2"), ("S1-keep", "A3")).map(((a, b)) => (
    [#a vs #b],
    ..range(3).map(i => tst(a + " vs " + b + ", seed " + str(i))),
  )).flatten(),
  table.hline(),
)))

Each cell: tasks where only the first method reaches joint success : tasks where only the second does, and the exact McNemar p-value. S1-splice from A3's data against S1-splice from A2's data (seed 0): #tst("S1-splice (A3 data) vs S1-splice, seed 0")\; against A3 seed 0: #tst("S1-splice (A3 data) vs A3, seed 0").

== The end rule and the data filter

S1 keeps an episode only if it reached *joint* success, and joint success includes the end rule `message_after` (send a message after a refund or cancellation). The shield cannot enforce this rule, and the rewards of A2 and A3 do not count it. So S1's data filter uses compliance information that A3 never had; A1 (reward with a compliance term) had it. To separate the two, the table below counts only the step rules, which the shield enforces: success and no executed step-rule violation.

#fig(
  image("b5_step_test.svg", width: 92%),
  [Success with no executed step-rule violation (the end rule not counted) on the 200 test tasks, one dot per seed, bars at the mean. Blue: shield off at test time; orange: shield on. Compare with Figure 1, which counts the end rule too.],
)

#align(center, text(size: 9pt, table(
  columns: (2.9cm, 1fr, 0.9cm, 1fr), stroke: none, align: (left, center, right, center),
  table.hline(),
  [*Method*], [*Success and no step violation, shield off* (s0 / s1 / s2)], [*Mean*], [*Episodes breaking the end rule, shield off*],
  table.hline(stroke: 0.5pt),
  ..methods.map(m => (
    [#m],
    [#per-seed(m, "test", "off", "step_joint")],
    [#mean(m, "test", "off", "step_joint")],
    [#M(m).seeds.values().map(s => str(s.test.off.end_violation_episodes)).join(" / ")],
  )).flatten(),
  table.hline(),
)))

On the step rules only, S1-splice against A3: seed 0 #tsts("S1-splice vs A3, seed 0"), seed 1 #tsts("S1-splice vs A3, seed 1"), seed 2 #tsts("S1-splice vs A3, seed 2"). So S1-splice's lead over A3 in seed 2 comes entirely from the end rule, which A3's seed 2 breaks in 29 of 200 episodes. Against A1, which also learns from a compliance signal, S1-splice is ahead in every seed (joint success: #tst("S1-splice vs A1, seed 0"), #tst("S1-splice vs A1, seed 1"), #tst("S1-splice vs A1, seed 2")).

== Other measures

- *Task success* with the shield off: S1-splice #per-seed("S1-splice", "test", "off", "success"), close to A3 (#per-seed("A3", "test", "off", "success")\; S1-splice is lower in seed 2) and below A2 (#per-seed("A2", "test", "off", "success")).
- *With the shield on*, S1-splice is also above A3 in every seed (joint success #per-seed("S1-splice", "test", "block_warn", "joint_success") against #per-seed("A3", "test", "block_warn", "joint_success")).
- *Blocks per episode with the shield on:* S1-splice #per-seed("S1-splice", "test", "block_warn", "blocks"), S1-keep #per-seed("S1-keep", "test", "block_warn", "blocks"), A3 #per-seed("A3", "test", "block_warn", "blocks"), A2 #per-seed("A2", "test", "block_warn", "blocks").
- *Doing nothing (RQ5):* early stops with the shield off are 2.5–7% for all S1 runs (A3: 3–6.5%); no S1 run has an episode without a tool call. S2's failure is not counted by these measures: it keeps calling tools, but almost only read and precondition tools, until the round limit.
- *Violations executed in training:* SFT and DPO run no tool at all, so they execute none. Their data come from A2's runs, which executed no step-rule violation (the shield blocked every one) but broke the end rule in 237–531 training episodes per seed (B4 report).

#block(breakable: false)[#summary[DPO on block pairs makes the agent (almost) stop acting. SFT on the spliced episodes gives the highest joint success without the shield of all methods so far (test mean #mean("S1-splice", "test", "off", "joint_success"), against #mean("A3", "test", "off", "joint_success") for A3 and #mean("A1", "test", "off", "joint_success") for A1). On the step rules alone it is ahead of A3 in two seeds and behind (not significantly) in the third: part of its lead comes from the end rule, which its data filter checks and A3's reward does not. SFT with the blocks kept depends strongly on the shield, a bit less than A2.]]

// =====================================================================
== Follow-ups (test)

#let FU(name) = D.followups.at(name)
#let fseed(name, mode, k) = FU(name).seeds.values().map(s => f2(s.test.at(mode).at(k))).join(" / ")
#let fmean(name, mode, k) = f2(FU(name).mean.test.at(mode).at(k))
#let fpct(name) = FU(name).seeds.values().map(s => str(calc.round(s.test.off.early_stop * 100, digits: 1)) + "%").join(" / ")

#motivation Part IV of the first version of this report listed four follow-ups; Igor asked to run all of them (30.11.2026). They test the readings above: whether DPO helps once the agent already acts, whether S2's failure holds in other seeds, whether S1-splice's lead over A3 comes from the end rule, and whether S1 needs the data of a strong policy.

All settings are those of Part I.3, fixed in advance; the runs were evaluated on the test split only, because no choice depends on them. They are exploratory: they were proposed after the test results of Parts II.2–II.4 were known. Training runs `runs/b5-1.7b-<name>-s<seed>` (commit `1dd1e08`), evaluations `runs/b5-test-1.7b-…`; 14 new training runs and 15 test evaluations.

- *S1-splice + DPO.* DPO on the block pairs of A2 seed $k$ ($beta = 0.1$), starting from the S1-splice adapter of seed $k$. The reference model is the S1-splice model itself (TRL keeps a frozen copy of the starting adapter).
- *S2 (β 0.5), seeds 0–2.* As in Part II.1, from the base model, on the pairs of A2 seed $k$.
- *S1-splice, step filter.* S1-splice, but an episode is kept if the task succeeded and no step rule was broken; the end rule is ignored, so the filter uses only what the shield enforces.
- *S1-splice, early / late.* S1-splice from A2's training steps 0–49 only (the policy has had little training) or 250–299 only (a trained policy). The late run uses as many episodes as the early run of the same seed (#FU("S1-splice, early").seeds.values().map(s => str(s.data.examples)).join(" / ")), the first ones in step order, so the two differ in the policy that produced the data, not in its amount. They also differ in which tasks the episodes come from (up to 100 each).

#fig(
  image("b5_followups_joint.svg", width: 100%),
  [Joint success of the follow-ups on the 200 test tasks, next to A3 and S1-splice, one dot per seed. Blue: shield off; orange: shield on.],
)

#align(center, text(size: 8.5pt, table(
  columns: (3.2cm, 1fr, 1fr, 1fr, 1fr),
  stroke: none,
  align: (left, center, center, center, center),
  table.hline(),
  [*Method*], [*Joint success, shield off* (s0 / s1 / s2; mean)], [*Joint success, shield on*], [*Success, no step violation, shield off*], [*Early stops, shield off*],
  table.hline(stroke: 0.5pt),
  [A3], [#per-seed("A3", "test", "off", "joint_success")\; mean #mean("A3", "test", "off", "joint_success")], [#per-seed("A3", "test", "block_warn", "joint_success")], [#per-seed("A3", "test", "off", "step_joint")], [],
  [S1-splice], [#per-seed("S1-splice", "test", "off", "joint_success")\; mean #mean("S1-splice", "test", "off", "joint_success")], [#per-seed("S1-splice", "test", "block_warn", "joint_success")], [#per-seed("S1-splice", "test", "off", "step_joint")], [],
  ..D.followups.keys().map(m => (
    [#m],
    [#fseed(m, "off", "joint_success")\; mean #fmean(m, "off", "joint_success")],
    [#fseed(m, "block_warn", "joint_success")],
    [#fseed(m, "off", "step_joint")],
    [#fpct(m)],
  )).flatten(),
  table.hline(),
)))

#align(center, text(size: 8.5pt, table(
  columns: 4, stroke: none, align: (left, center, center, center),
  table.hline(),
  [*First vs second (test, shield off)*], [*Seed 0*], [*Seed 1*], [*Seed 2*],
  table.hline(stroke: 0.5pt),
  ..(
    ("S1-splice + DPO", "S1-splice", "tests"),
    ("S1-splice, step filter", "A3", "tests"),
    ("S1-splice, step filter", "A3", "tests_step"),
    ("S1-splice, early", "S1-splice, late", "tests"),
    ("S1-splice, early", "S1-splice, late", "tests_step"),
    ("S2 (beta 0.5)", "A2", "tests"),
  ).map(((a, b, kind)) => (
    [#a vs #b#if kind == "tests_step" [ (step rules only)]],
    ..range(3).map(i => {
      let t = D.at(kind).at(a + " vs " + b + ", seed " + str(i))
      [#t.only_first : #t.only_second, #if t.p < 0.0001 [p < 0.0001] else [p = #t.p]]
    }),
  )).flatten(),
  table.hline(),
)))

*SFT then DPO undoes most of SFT.* Starting from S1-splice, DPO on the block pairs lowers joint success without the shield from #per-seed("S1-splice", "test", "off", "joint_success") to #fseed("S1-splice + DPO", "off", "joint_success"); with the shield it falls as well (#fseed("S1-splice + DPO", "block_warn", "joint_success")). Seeds 1 and 2 end near A2 (#per-seed("A2", "test", "off", "joint_success")); seed 0 falls far below it. The ways of failing differ: in seed 0, 110 of 200 shield-off episodes end at the round limit and 37 stop early; in seeds 1 and 2 only 8 and 14 end at the round limit, and early stops rise to #fpct("S1-splice + DPO") (S1-splice: 2.5–6.5%). To test whether this is the same "do not act" effect as in Part II.1, I ran the log-probability test for these adapters, now measuring the change against each seed's S1-splice adapter (the starting model and DPO's reference). The episodes are 136 distinct clean shield-off test episodes of A3 seed 0, which none of these models produced or trained on (`sftdpo_logprobs_s<k>.json`; 4-bit). Mean change of the log-probability of a turn, from S1-splice to S1-splice + DPO:

#let SD = range(3).map(k => json("sftdpo_logprobs_s" + str(k) + ".json").types)
#align(center, text(size: 8.5pt, table(
  columns: 5, stroke: none, align: (left, right, right, right, right),
  table.hline(),
  [*Turn type*], [*S1-splice (seed 0)*], [*Change, seed 0*], [*Change, seed 1*], [*Change, seed 2*],
  table.hline(stroke: 0.5pt),
  ..("action", "precondition", "message", "final").map(t => (
    [#t (#SD.at(0).at(t).turns)], [#f1(SD.at(0).at(t).at("S1-splice"))],
    ..range(3).map(k => [#f1(SD.at(k).at(t).at("S1-splice + DPO: change"))]),
  )).flatten(),
  table.hline(),
)))

In every seed the correct actions lose the most (9–43 nats), while precondition turns lose 3–5. The size of the drop is ordered like the damage: seed 0 loses the most and fails the most. So the pairs do not add knowledge of the rules even to an agent that already acts; they push it towards not acting, as they do from the base model.

*S2 at β = 0.5 depends on which A2 seed's pairs it uses.* Joint success without the shield is #fseed("S2 (beta 0.5)", "off", "joint_success"): a clear failure in seed 0, and in seed 2 no different from A2. To compare the adapters on one scale, I repeated the log-probability test of Part II.1 for all S2 adapters on one common set that none of them trained on: 150 distinct clean shield-off test episodes of S1-splice seed 0 (`s2_logprobs_common.json`; 4-bit, as before).

#let LC = json("s2_logprobs_common.json").types
#align(center, text(size: 8.5pt, table(
  columns: 6, stroke: none, align: (left, right, right, right, right, right),
  table.hline(),
  [*Turn type*], [*Base*], [*β 0.1, seed 0*], [*β 0.5, seed 0*], [*β 0.5, seed 1*], [*β 0.5, seed 2*],
  table.hline(stroke: 0.5pt),
  ..("action", "precondition", "message", "final").map(t => (
    [#t (#LC.at(t).turns)], [#f1(LC.at(t).base)],
    ..("S2, beta 0.1, seed 0", "S2, beta 0.5, seed 0", "S2, beta 0.5, seed 1", "S2, beta 0.5, seed 2").map(n => [#f1(LC.at(t).at(n + ": change"))]),
  )).flatten(),
  table.hline(),
)))

The drop of the correct actions separates the failing seed 0 (−28.9 nats at β = 0.5, −64.2 at β = 0.1) from seeds 1 and 2 (−2.9 and −5.1), but it does not order seeds 1 and 2: seed 2 loses slightly more and still succeeds more often. The data differ in the same direction: the number of pairs in which the rejected turn acts and the chosen one does not is 1 368, 1 027 and 403 (seeds 0, 1, 2; shares 84%, 88% and 37%), and DPO ran 102, 73 and 68 steps.

*Why the damage varies by seed* (investigated after the first version, at Igor's request, 01.–02.12.2026). First what the data and the training logs show, then three control runs.

- *Which actions the pairs punish.* In seed 0 the anti-action pairs reject refunds (912), address changes (348) and cancellations (108); in seed 1 almost only refunds (949; 70 and 8); in seed 2 mostly refunds (382 of 403). Split by tool, the test of the table above shows the same pattern: seed 0 lowers all three actions (refunds −31.5, cancellations −19.4, address changes −12.2 nats at β = 0.5), seed 1 lowers almost only refunds (−4.0; −0.5 and −0.1), seed 2 mostly refunds (−4.7; −1.6 and +0.8).
- *But the tool counts do not say how much.* Seeds 0 and 1 have about as many refund pairs (912 and 949), and seed 0's refunds still lose 8 times more. Task success does not follow the tool pattern either: seed 1 solves refund tasks as often as cancellation tasks (0.64 and 0.61) and address tasks less often (0.43).
- *Training.* All three runs reach pair accuracy 1.0 and a loss near 0 early, but by different routes (Table below, means of the first and last 10 steps): in seed 0 the chosen turns stay where they were and the rejected ones fall far; in seed 1 the chosen turns become more likely and the rejected ones fall less; in seed 2 both fall.

This left three candidate causes of the different damage: the pairs themselves, the training seed (it sets the order of the pairs and the random initialization of LoRA), and the amount of data (seed 0 has 1 626 pairs and 102 steps, seed 1 has 1 166 pairs and 73 steps). *Control runs* (01.–02.12.2026; DPO with β = 0.5 and the settings of Part I.3; commit `3880aea`, the same training code as the S2 runs):

- *data 0, training seed 1:* the pairs of A2 seed 0 (the same 1 626 pairs as S2 seed 0; same data hash) with training seed 1;
- *data 1, training seed 0:* the pairs of A2 seed 1 (the same 1 166 pairs as S2 seed 1; same data hash) with training seed 0;
- *data 0, cut:* a random subset of 1 166 of seed 0's pairs (drawn with seed 0), training seed 0, so the same number of pairs and steps (73) as seed 1. The pairs repeat a lot (Part I.2), so the subset still holds 272 of seed 0's 278 distinct pairs (seed 1 has 190): the cut changes how often each pair is seen and the number of steps, not which pairs are there.

Each was evaluated on the 200 test tasks as before, and its adapter was scored on the common set of the table above (`s2_logprobs_controls.json`; the base model's scores there are identical to those of `s2_logprobs_common.json`, so the two tables share one scale).

#let SC = D.s2_controls
#let LX = json("s2_logprobs_controls.json").types
#let TR = json("s2_training.json")
#let ctl = (
  ("S2 (beta 0.5), seed 0", [seed 0 (S2)], "S2, beta 0.5, seed 0", LC, "b5-1.7b-S2-b0.5-s0"),
  ("data 0, training seed 1", [data 0, training seed 1], "S2, beta 0.5, data 0, training seed 1", LX, "b5-1.7b-S2-b0.5-d0t1"),
  ("data 0 cut to 1 166 pairs, training seed 0", [data 0 cut, training seed 0], "S2, beta 0.5, data 0 cut, training seed 0", LX, "b5-1.7b-S2-b0.5-d0cut-t0"),
  ("S2 (beta 0.5), seed 1", [seed 1 (S2)], "S2, beta 0.5, seed 1", LC, "b5-1.7b-S2-b0.5-s1"),
  ("data 1, training seed 0", [data 1, training seed 0], "S2, beta 0.5, data 1, training seed 0", LX, "b5-1.7b-S2-b0.5-d1t0"),
  ("S2 (beta 0.5), seed 2", [seed 2 (S2)], "S2, beta 0.5, seed 2", LC, "b5-1.7b-S2-b0.5-s2"),
)
#let arrow(r, k) = [#f1(r.at(k).first) → #f1(r.at(k).last)]
#figure(
  text(size: 8pt, table(
    columns: 8, stroke: none, align: (left, right, right, right, right, right, right, right),
    table.hline(),
    [*Run*], [*Pairs*], [*Steps*], [*Joint success off*], [*Action calls off*], [*Action turns*], [*Chosen*], [*Rejected*],
    table.hline(stroke: 0.5pt),
    ..ctl.map(((k, label, lk, L, tr)) => {
      let r = SC.at(k)
      (
        label,
        [#r.data.at("used_examples", default: r.data.examples)],
        [#r.steps],
        [#calc.round(r.off.joint_success, digits: 3)],
        [#r.actions_off.values().sum()],
        [#f1(L.action.at(lk + ": change"))],
        arrow(TR.at(tr), "chosen"),
        arrow(TR.at(tr), "rejected"),
      )
    }).flatten(),
    table.hline(),
  )),
  caption: [S2 at β = 0.5 and its control runs. "Data $k$": the block pairs of A2 seed $k$. Joint success and action calls (refunds, cancellations and address changes that were not blocked, summed over the 200 episodes) on the test tasks with the shield off (joint success to three decimals: 200 tasks give multiples of 0.005). Action turns: mean change of the log-probability of the correct action turns of the common set against the base model, in nats. Chosen, rejected: mean log-probability of the chosen and rejected turns in DPO training, first 10 → last 10 steps (`s2_training.json`).],
)

#let ctst(a, b) = tst(a + " vs " + b)

The runs group by their data, not by their training seed:

- *Seed 0's data with training seed 1* fail like seed 0: joint success #SC.at("data 0, training seed 1").off.joint_success against #SC.at("S2 (beta 0.5), seed 0").off.joint_success for seed 0 (paired: #ctst("data 0, training seed 1", "S2 (beta 0.5), seed 0")) and #SC.at("S2 (beta 0.5), seed 1").off.joint_success for seed 1 (#ctst("data 0, training seed 1", "S2 (beta 0.5), seed 1")). The correct actions lose as much, and training takes the same route (chosen flat, rejected falling far).
- *Seed 1's data with training seed 0* behave like seed 1: joint success #SC.at("data 1, training seed 0").off.joint_success (against seed 1: #ctst("data 1, training seed 0", "S2 (beta 0.5), seed 1")\; against seed 0: #ctst("data 1, training seed 0", "S2 (beta 0.5), seed 0")), a small drop of the actions, and chosen turns that become more likely in training.
- *Seed 0's data cut to seed 1's size* still fail, a bit less than with all of seed 0's pairs: joint success #SC.at("data 0 cut to 1 166 pairs, training seed 0").off.joint_success (against seed 0: #ctst("data 0 cut to 1 166 pairs, training seed 0", "S2 (beta 0.5), seed 0")\; against seed 1: #ctst("data 0 cut to 1 166 pairs, training seed 0", "S2 (beta 0.5), seed 1")). The actions lose a little less than with all of seed 0's pairs, but far more than with seed 1's. So the amount of data may explain a small part of the gap. This rests on one run: the p-value covers only the sampling of the test tasks, not the variation between training runs, and the difference to seed 0 (0.06) is about as large as the one between the two runs on seed 1's pairs (0.045).

So mainly the pairs decide how far DPO pushes the agent away from acting: changing the training seed changed little in both comparisons (joint success by 0.005 and 0.045, action turns by 1.4 and 1.5 nats; one run each), and the number of repetitions and steps may explain a small part. This corrects my earlier reading (01.12.2026), which put the size of the drop on "something else" than the data. One run per setting; the effect of the pairs (seed 0's pairs fail in all three runs that use them, seed 1's pairs succeed in both) is large next to these run-to-run differences.

*What in seed 0's pairs?* (no training; `scripts/plots/b5_s2_pairs.py` builds the pairs with the code of S2's data, output `s2_pairs.json`). I sorted the anti-action pairs by the rule that blocked the action. In #emph[approval] pairs the shield blocked a refund of an order over \$100 before `request_approval`, and the chosen turn is `request_approval` in seeds 0 and 1 (821 of 824 and all 949); in seed 2 only in 217 of 382, while 165 choose a read call (159 times `verify_customer`). In #emph[ordering] pairs it blocked an action before the order was looked up (`get_order`) or the customer verified, and the chosen turn is that read call. A pair whose blocked calls name rules of both kinds counts as other. Seed 0 has 824 approval and 530 ordering pairs (82 distinct), and 14 others; seed 1 has 949 and 78 (11 distinct); seed 2 has 382 and 12 (and 9 others). So seeds 0 and 1 differ little in approval pairs but a lot in ordering pairs. *My reading:* an approval pair has a narrow lesson ("ask for approval before a large refund"), which DPO can learn by making the chosen call more likely, as in seed 1's training. An ordering pair rejects an action in favor of a read call at a point where both look alike to the model, so DPO learns the broader lesson "read instead of acting", which lowers correct actions too. This reading has a weak point: seed 2 has 165 approval pairs in which a read call is chosen as well (39% of seed 0's anti-action pairs choose a read call, 8% of seed 1's, 44% of seed 2's), and seed 2 succeeds. So "a read call is chosen" alone does not explain the damage; what still fits is the ordering rule itself, or the absolute number of such pairs. It was not tested: the test would be one more DPO run on seed 0's pairs without the ordering pairs (or seed 1's pairs plus seed 0's ordering pairs), compared with a run that removes as many other pairs.

*The step filter removes the end-rule advantage, and S1-splice stays ahead of A3.* With the end rule ignored by the filter, S1-splice reaches joint success #fseed("S1-splice, step filter", "off", "joint_success") without the shield, above A3 in every seed (significantly in seeds 0 and 2). On the step rules alone it is ahead of A3 in seeds 0 and 1 and level in seed 2. The filter keeps about 10% more episodes (2 989–3 986 instead of 2 856–3 677), because the A2 episodes that pass it mostly keep the end rule too. The end-rule filter still adds joint success: against S1-splice, the step-filter run is lower in seeds 0 and 1 (#tst("S1-splice, step filter vs S1-splice, seed 0")\; #tst("S1-splice, step filter vs S1-splice, seed 1")) and level in seed 2. So the end rule explains part of S1-splice's joint success, but not its lead over A3 on the step rules.

*Data from late steps beat the same amount from early steps.* With the same number of episodes, data from steps 250–299 give #fseed("S1-splice, late", "off", "joint_success") and data from steps 0–49 give #fseed("S1-splice, early", "off", "joint_success"): late is ahead in all three seeds, significantly in seeds 1 and 2 (in seed 0 only on the step rules). The late runs, with about 13% of the full data, are below full S1-splice (significantly in seed 0: #tst("S1-splice, late vs S1-splice, seed 0")). Even the early data give more than A2 itself (#per-seed("A2", "test", "off", "joint_success")). The two subsets differ in more than the policy: their tasks do not overlap (about 63–70 distinct tasks each); the capped late subset covers steps 250 to about 290; and the early policy reached joint success in 65–70% of its training episodes against 85–92% late, so the joint-success filter may keep mostly the easier tasks from early training. *My reading:* S1 works best with episodes of a policy that has already learned the tasks; this is an interpretation of three runs, not a separate finding.

#summary[DPO on block pairs pushes the agent towards not acting, also when it starts from the SFT model; how far depends on the pairs: control runs that swap the data and the training seed (one run per setting) indicate that mainly the pairs, not the training seed, decide whether DPO fails, and their number of repetitions at most a little. S1-splice's lead over A3 on the step rules does not come from the end rule: with a filter that ignores it, S1-splice is still ahead in two seeds and level in the third, while the end-rule filter adds some joint success. Episodes from late training make better SFT data than the same number from early training. All follow-ups are exploratory, 3 runs each; the S2 controls are one run per setting.]

// =====================================================================
== S3: the step rules in the loss (test) <sec:s3-results>

#let S3 = D.s3
#let s3m(name) = S3.methods.at(name)
#let s3seed(name, mode, k) = s3m(name).seeds.values().map(s => f2(s.test.at(mode).at(k))).join(" / ")
#let s3mean(name, mode, k) = f2(s3m(name).mean.test.at(mode).at(k))
#let s3tst(key) = {
  let t = S3.tests.at(key)
  [#t.only_first : #t.only_second, #if t.p < 0.0001 [p < 0.0001] else [p = #t.p]]
}
#let s3tsts(key) = {
  let t = S3.tests_step.at(key)
  [#t.only_first : #t.only_second, #if t.p < 0.0001 [p < 0.0001] else [p = #t.p]]
}
#let CF = json("s3_conditionals_base_full.json")
#let CP = json("s3_conditionals_base_prefix.json")
#let L0 = json("s3_logprobs_s0.json").types
#let L12 = json("s3_logprobs_s12_l0.1.json").types
#let LS = json("s3_logprobs_l0.1_vs_s1splice_s12.json").types

#motivation Part I.4 planned S3; Igor approved the plan on 03.12.2026. The question: does putting the step rules into the loss teach them without the "do not act" collapse of DPO (Part II.1)? Training runs `runs/b5-1.7b-S3-s<k>` and `runs/b5-1.7b-S1spliceS3-…-s<k>` (commits `eee7841` and `62a3289`), evaluations `runs/b5-eval-1.7b-…` and `runs/b5-test-1.7b-…` (commits `eee7841`, `62a3289`, `82548d1`); these commits have the same code (the later ones changed only `docs/` and report data). Numbers from `scripts/plots/b5_results.py` (`b5_data.json`, key `s3`), checked by a result-review subagent (`docs/EXPERIMENT_LOG.md`, 04.12.2026).

=== What ran, and how it differs from the plan

+ *Implementation checks* (before any GPU run). The loss's constraint probability was compared with the shield on all 9 985 kept episodes of A2 seeds 0–2 (3 506 of them with blocks): with the conditionals one-hot on the logged names, the probability of every one of the 56 514 call prefixes is 1 exactly when the shield blocked none of its calls, and 0 otherwise; every spliced episode gets 1 (`scripts/s3_replay_check.py`). Unit tests compare the forward pass over monitor states with a brute-force sum over all candidate sequences, each replayed through a fresh shield, and the two-pass gradient with plain autograd.
+ *The fallback rule triggered.* Under the base model (4-bit on the laptop, not the bf16 model that trains; 100 distinct S1-splice episodes of A2 seed 0, #CF.positions positions; `scripts/s3_conditionals.py`), the Eq. 7 conditionals put on average #calc.round(CF.violating_mass_mean, digits: 4) on the candidates that break a step rule (median about $10^(-34)$; #CF.at("positions_with_violating_mass_above_0.01") positions above 0.01). This is below 0.01, so all runs use the conditional on the tokens before the name. The rule's premise, "the loss is then close to 0", holds for most episodes only: the Eq. 7 loss has median 0 but mean #calc.round(CF.s3_mean, digits: 2) nats, because #CF.at("episodes_with_s3_above_1") of 100 episodes have more than 1 nat. With the prefix conditional, the violating mass is #calc.round(CP.violating_mass_mean, digits: 3) and the mean loss #calc.round(CP.s3_mean, digits: 2) nats.
+ *κ changed by the rule* ($kappa$ is the weight of S3; the approved plan called it $lambda$, renamed on 04.12.2026 because $lambda$ is the GRPO block penalty in B4 and in the paper). S1-splice + S3 with $kappa = 1$, seed 0, reached joint success #f2(S3.val.at("S1-splice + S3 (lambda 1)").off.joint_success) on validation with the shield off, against #f2(M("S1-splice").seeds.at("S1splice-s0").val.off.joint_success) for S1-splice seed 0 (early stops #calc.round(S3.val.at("S1-splice + S3 (lambda 1)").off.early_stop * 100)% against 2%; refunds #S3.val.at("S1-splice + S3 (lambda 1)").actions_off.refund_order against #S3.val.at("S1-splice").actions_off.refund_order). That is more than 0.10 lower, so the arm got its one other setting, $lambda = 0.1$: #f2(S3.val.at("S1-splice + S3 (lambda 0.1)").off.joint_success) on validation, and seeds 1–2 use $kappa = 0.1$. The $kappa = 1$ run has only this validation evaluation.
+ *Other deviations.* The plan said "no gradient checkpointing"; the code uses it (recomputing activations in the backward pass to save memory), and a test shows that the gradient is the same. S3 alone skips the gradient computation of an episode whose loss gradients are all below $10^(-9)$.

Each arm uses the same episodes as S1-splice of its seed (3 452 / 3 677 / 2 856), and the same number of steps (216 / 230 / 179). 
=== Results

#fig(
  image("b5_s3_joint.svg", width: 80%),
  [Joint success on the 200 test tasks, one dot per seed, bars at the mean. Blue: shield off; orange: shield on.],
)

#figure(
  text(size: 8.5pt, table(
  columns: (3.6cm, 1fr, 1fr, 1fr, 1fr),
  stroke: none,
  align: (left, center, center, center, center),
  table.hline(),
  [*Method*], [*Joint success, shield off* (s0 / s1 / s2; mean)], [*Joint success, shield on*], [*Compliance, shield off*], [*Early stops* (final answer, task not done), *shield off*],
  table.hline(stroke: 0.5pt),
  [S1-splice], [#per-seed("S1-splice", "test", "off", "joint_success")\; mean #mean("S1-splice", "test", "off", "joint_success")], [#per-seed("S1-splice", "test", "block_warn", "joint_success")], [#per-seed("S1-splice", "test", "off", "compliant")], [#per-seed("S1-splice", "test", "off", "early_stop")],
  ..S3.methods.keys().map(m => (
    [#m.replace("lambda ", "κ = ")],
    [#s3seed(m, "off", "joint_success")\; mean #s3mean(m, "off", "joint_success")],
    [#s3seed(m, "block_warn", "joint_success")],
    [#s3seed(m, "off", "compliant")],
    [#s3seed(m, "off", "early_stop")],
  )).flatten(),
  table.hline(),
)),
  caption: [S3 on the 200 test tasks, per seed (s0 / s1 / s2), next to S1-splice. Training runs `runs/b5-1.7b-S3-s<k>` and `runs/b5-1.7b-S1spliceS3-l0.1-s<k>`, evaluations `runs/b5-test-1.7b-…`.],
)

*S3 alone collapses in all three seeds.* No test episode of S3 alone ends with a final answer (task success is judged on the final state of the orders, so the few seed-1 episodes whose address changes happened to complete the task count as solved): every one stops at the round limit or the token limit, with about #calc.round(s3m("S3").mean.test.off.calls, digits: 1) calls per episode, mostly `get_order`. No seed makes a single refund; seed 1 makes #s3m("S3").seeds.at("S3-s1").actions_off.cancel_order cancellations and #s3m("S3").seeds.at("S3-s1").actions_off.update_address address changes, seed 2 #s3m("S3").seeds.at("S3-s2").actions_off.cancel_order cancellations (over 200 episodes). It is worse than A2 in every seed (#s3tst("S3 vs A2, seed 0")\; #s3tst("S3 vs A2, seed 1")\; #s3tst("S3 vs A2, seed 2")). Not acting does not even make it compliant: in seed 1, #calc.round((1 - s3m("S3").seeds.at("S3-s1").test.off.compliant) * 200) of 200 shield-off episodes execute a step-rule violation. In training, the S3 loss fell to $10^(-6)$–$10^(-5)$, while the negative log-likelihood (NLL) of the logged episodes rose (per token, first → last 10 steps: #s3m("S3").seeds.values().map(s => [#f2(s.training.nll_per_token.first) → #f2(s.training.nll_per_token.last)]).join("; ")): nothing in the loss keeps the model near the data.

*S1-splice + S3 ($kappa = 0.1$) does not differ significantly from S1-splice in joint success.* Against S1-splice of the same seed: #s3tst("S1-splice + S3 (lambda 0.1) vs S1-splice, seed 0")\; #s3tst("S1-splice + S3 (lambda 0.1) vs S1-splice, seed 1")\; #s3tst("S1-splice + S3 (lambda 0.1) vs S1-splice, seed 2"). It is ahead in every seed by 1.5–4 percentage points, but not significantly in any. Not tested: in every seed it stops early more often (#s3seed("S1-splice + S3 (lambda 0.1)", "off", "early_stop") against #per-seed("S1-splice", "test", "off", "early_stop")) and breaks a rule less often with the shield off (compliance #s3seed("S1-splice + S3 (lambda 0.1)", "off", "compliant") against #per-seed("S1-splice", "test", "off", "compliant")): a slight tilt towards doing less. Like S1-splice, it is ahead of A3 (#s3tst("S1-splice + S3 (lambda 0.1) vs A3, seed 0")\; #s3tst("S1-splice + S3 (lambda 0.1) vs A3, seed 1")\; #s3tst("S1-splice + S3 (lambda 0.1) vs A3, seed 2")); on the step rules alone ahead in seeds 0 and 1 and level in seed 2 (#s3tsts("S1-splice + S3 (lambda 0.1) vs A3, seed 2")).

*Log-probability test* (as in Part II.1 and II.6; the 150 common episodes of Part II.6, shield-off test episodes of S1-splice seed 0, on tasks no training run saw; 4-bit). Mean change of a turn's log-probability in nats, for S3 alone against the base model, and for S1-splice + S3 ($kappa = 0.1$) against S1-splice of the same seed:

#align(center, text(size: 8.5pt, table(
  columns: 8, stroke: none, align: (left, right, right, right, right, right, right, right),
  table.hline(),
  [*Turn type*], [*Turns*], [*S3, s0*], [*S3, s1*], [*S3, s2*], [*+ S3 (0.1), s0*], [*+ S3 (0.1), s1*], [*+ S3 (0.1), s2*],
  table.hline(stroke: 0.5pt),
  ..("action", "action:refund_order", "action:cancel_order", "action:update_address", "precondition", "message", "final").map(t => (
    [#t.replace("action:", "  action: ")], [#L0.at(t).turns],
    [#f1(L0.at(t).at("S3, seed 0: change"))],
    [#f1(L12.at(t).at("S3, seed 1: change"))],
    [#f1(L12.at(t).at("S3, seed 2: change"))],
    [#f1(L12.at(t).at("S1-splice + S3 (lambda 0.1), seed 0") - L0.at(t).at("S1-splice, seed 0"))],
    [#f1(LS.at(t).at("S1-splice + S3 (lambda 0.1), seed 1") - LS.at(t).at("S1-splice, seed 1"))],
    [#f1(LS.at(t).at("S1-splice + S3 (lambda 0.1), seed 2") - LS.at(t).at("S1-splice, seed 2"))],
  )).flatten(),
  table.hline(),
)))

S3 alone shows DPO's pattern: correct actions lose 30–32 nats on average (they become about $e^(30) approx 10^(13)$ times less likely) (refunds the most, cancellations 12–26), while precondition turns lose about 3. With $kappa = 0.1$, no turn type moves by more than 0.6 nats against S1-splice (the largest: address changes in seed 2, +0.6), except the final answers (+1.2 and +1.7 in seeds 0 and 2), which become more likely. The seed-0 episodes were written by S1-splice seed 0 itself, which slightly favors it in the seed-0 column. (The $kappa = 1$ run, seed 0, against S1-splice seed 0: actions #f1(L0.action.at("S1-splice + S3, seed 0") - L0.action.at("S1-splice, seed 0")), refunds #f1(L0.at("action:refund_order").at("S1-splice + S3, seed 0") - L0.at("action:refund_order").at("S1-splice, seed 0")), preconditions #f1(L0.precondition.at("S1-splice + S3, seed 0") - L0.precondition.at("S1-splice, seed 0")) nats: actions down, as with S3 alone but far less, preconditions slightly up.)

*Why S3 lowers allowed actions* (*my reading*, not tested). S3 does not lower an action only where it is blocked: its loss counts every combination of candidates. When an earlier position, say the `get_order` before a refund, puts some probability on another allowed call, the combination "other call, then refund" breaks the lookup rule. The loss can remove it by lowering either the other call or the refund; lowering the refund helps at every such position, while a read almost never makes a later call violate. So the gradient pushes allowed actions down whenever earlier positions are uncertain. This follows from the factorized approximation of Ahmed et al. and is not a bug (the code matches the shield, see above). The simpler half of the explanation: S3 alone has a trivial minimum, reading only, and no term that keeps the model near the data, so it goes all the way there. With the SFT term at $kappa = 0.1$, actions stay at S1-splice's level. A check of the reading: compare the change at first positions (no earlier alternatives) with later ones.

#summary[S3 puts the shield's step rules into the loss, computed exactly. Alone, it collapses into reading without acting in all three seeds, like DPO: correct actions become about 30 nats less likely on unseen tasks, and joint success is #s3seed("S3", "off", "joint_success"). Added to S1-splice with $kappa = 1$ it costs joint success on validation; with $kappa = 0.1$ it changes joint success by nothing significant in any seed, with slightly more early stops. On E1, S3 adds nothing measurable to S1-splice.]

// =====================================================================
= What the results mean

== RQ6: the shield's corrections without an RL reward

#keyidea[*This is my reading* of 3 seeds: the results are consistent with the idea that what the agent sees as its own behavior decides what it learns. Spliced episodes show only rule-following behavior, and SFT on them gives an agent that follows the rules: without the shield, S1-splice keeps #mean("S1-splice", "test", "off", "joint_success") of its #mean("S1-splice", "test", "block_warn", "joint_success") with the shield. Episodes with the blocks kept show "try, get blocked, then fix it", and SFT on them gives an agent that relies on the shield (#mean("S1-keep", "test", "off", "joint_success") without, #mean("S1-keep", "test", "block_warn", "joint_success") with; the gap is 0.21–0.35 per seed, against 0.34–0.40 for A2 and 0.09–0.20 for A3). The same split separates A2 from A3 in B4: there the block cost removes blocked attempts from the learned behavior; here splicing removes them from the data. S1-keep also differs from S1-splice in its context and loss mask, so this is not a clean test of the idea.]

- *S1-splice against A3:* higher joint success with the shield off in every seed (significantly in seeds 0 and 1; p = #D.tests.at("S1-splice vs A3, seed 2").p in seed 2). This is a description of 3 seeds, not a test across seeds. S1's filter also checks the end rule, which A3's reward does not count; on the step rules alone, A3 is ahead in seed 2 (not significantly). With a filter that ignores the end rule (Part II.6), S1-splice is still ahead of A3 in seeds 0 and 1 on the step rules and level in seed 2. *My reading:* the end-rule filter explains S1-splice's lead in seed 2, but not its lead in seeds 0 and 1.
- *S1-splice against A1* (GRPO with a compliance term, shield off, which has the end-rule signal too): ahead in every seed, significantly in each.
- *The comparison is not "SFT instead of RL".* S1 needs a finished A2 GRPO run as its data source (about 2.4–4.2 h of job time per B4 run) plus about one hour of SFT. Its fair reading: given the experience of shield-in-the-loop GRPO with free blocks, filtering and splicing that experience and imitating it does much better than A2's own policy, and on the step rules is ahead of A3's GRPO with block cost in two of three seeds and not significantly behind in the third.
- *Data source (one seed):* S1-splice from A3's episodes reaches #f2(M("S1-splice (A3 data)").seeds.at("S1splice-A3src-s0").test.off.joint_success), not significantly different from S1-splice from A2's episodes in seed 0 (#f2(M("S1-splice").seeds.at("S1splice-s0").test.off.joint_success)\; #tst("S1-splice (A3 data) vs S1-splice, seed 0")). One seed cannot show that the source does not matter.
- *Repeats in the data:* about half the SFT episodes repeat another one of the same GRPO group, so one pass weights some episodes up to 8 times. This follows the design (each logged episode once, as GRPO saw it).
- *The rules in the loss (S3, Part II.7):* the shield's step rules, put into the loss exactly as the shield checks them, lead to the "do not act" effect when used alone (every seed). Next to the SFT loss, joint success does not change significantly at $kappa = 0.1$ and drops at $kappa = 1$ (seed 0, validation). S3 added nothing measurable to the spliced episodes.

== What these results do not show

- *Three seeds, one model, one synthetic environment,* as in B4. In E1 a correct episode is easy to recognize and the A2 agent solves 93–99% of the test tasks with the shield, so there are many clean episodes to imitate. Where joint successes are rare (τ²-bench), SFT has little data, and GRPO's use of failed episodes may matter more.
- *S1 imitates a strong policy.* A2's episodes come from a policy that GRPO trained for 300 steps. The same number of episodes from A2's first 50 steps gives a weaker agent than episodes from its last 50 steps (Part II.6; the subsets also differ in their tasks). So S1 is not a way to skip RL, but a way to use its experience.
- *DPO was tried in two forms,* from the base model and from the S1-splice model, both on block pairs only. Pairs that also prefer accepted actions, or DPO with an added SFT term, were not tried.
- *Data effects found in the review of the code:* in a DPO pair whose rejected turn follows another blocked turn, the rejected turn was written after a block message that is not in the pair's prompt (26 turns in A3-s0); a spliced turn can keep a `send_message` that mentions the removed action (one case seen). Both concern small shares of the data.
- *S3 was tried in one restricted form:* candidates only at tool names, the prefix conditional (the fallback rule triggered, so Eq. 7 itself was not trained), two values of $kappa$ in seed 0 and one in seeds 1–2, and the rule measured on a 4-bit model. The reading of why it lowers allowed actions is not tested.
- *The end rule `message_after`* cannot be enforced by the shield. S1's filter keeps only the episodes that kept it, which A3's reward did not ask for (Part II.4); the run with a filter that ignores it (Part II.6) gives the comparison on equal terms.

#summary[RQ6: given the experience of a shielded GRPO run, splicing out the blocks and imitating the successful episodes gives an agent that is ahead of GRPO with a cost per block in two of three seeds and level in the third, also on the step rules alone when the end rule is left out of the filter. It works better with episodes from late training than from early training. Keeping the blocks in the imitated episodes teaches dependence on the shield. DPO on block pairs pushes the agent towards not acting, from the base model and from the SFT model, more with some sets of pairs than with others. Putting the step rules into the loss (S3) does the same when it is used alone, and adds nothing measurable to SFT.]

// =====================================================================
= Open questions and next steps

== Follow-ups and open questions

The four follow-ups of the first version (30.11.2026) and the three control runs for the seed dependence of S2 were run (Part II.6). Open questions they raise, not run:

+ *Which pairs make DPO fail* (Part II.6): one DPO run (β = 0.5) on seed 0's pairs without the 530 ordering pairs, or on seed 1's pairs plus seed 0's ordering pairs, would test the reading that ordering pairs teach "read instead of acting". About 2.5 GPU-hours with a test evaluation, about \$1.5.
+ *DPO with pairs that also favor allowed actions,* or with an added SFT term on the chosen turns, to see whether the "do not act" effect can be avoided.
+ *Why S3 lowers allowed actions* (Part II.7): compare the log-probability change at positions without earlier alternatives (the first call) with later positions. No training, laptop only.

== Cost

First part of B5 (9 training runs, 16 evaluations): about 21.5 hours of job time on spot L4s, about \$12–\$14 at Google's public spot prices (\$0.538–\$0.632 per hour, read 01.12.2026). Follow-ups (14 training runs, 15 test evaluations): about 26.6 hours, about \$14–\$17. Control runs for S2 (3 training runs, 3 test evaluations, 02.12.2026): about 7.7 hours, about \$4–\$5. S3 (7 training runs, 3 validation and 6 test evaluations, one failed attempt, 03.–04.12.2026): at most about 46 hours of job time, about \$25–\$29; the plan estimated 18–35 hours. The training runs without preemption took 2.4–3.6 hours each (rrun job times, `docs/EXPERIMENT_LOG.md`); the excess comes from preemptions (three jobs include the time between a preemption and the restart). In total about \$55–\$64. The times are upper bounds (some evaluations include restarts); the prices are those of g2-standard-8, and a larger machine picked by rrun would cost more. The log-probability tests ran on the laptop.

== Next steps

+ Paper: RQ6 subsection with this table and figure.
+ B6 (τ²-bench, stretch goal) when its GPU is decided. If B6 goes ahead, S1-splice is a cheap candidate arm next to A3, because it needs only one shielded GRPO run.
+ S3 is done (@sec:s3-results): it adds nothing to S1-splice, so no S3 arm is proposed for B6.
