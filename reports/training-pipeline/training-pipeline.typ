#import "../template.typ": *
#show: report.with(
  title: [Training pipeline],
  subtitle: [Block B2: GRPO with the shield in the loop on the laptop, and the first night A0 vs A2],
  date: "16.11.2026",
)

#let D = json("b2_data.json")
#let S(name) = json("data/" + name + ".json")
#let pct(x) = str(calc.round(x * 100, digits: 0)) + "%"
#let num(x, d: 2) = str(calc.round(x, digits: d))
#let rate(d) = [#pct(d.rate) #text(size: 7pt)[(#pct(d.ci95.at(0))–#pct(d.ci95.at(1)))]]
#let blk(arm, i) = D.at(arm).blocks_of_50.at(i)
#let tl(arm, range) = D.at(arm).tools.at(range)
#let mr(arm, range) = { let (k, n) = tl(arm, range).message_on_rule_tasks; [#k/#n] }
#let rollout(file) = block(width: 100%, inset: 6pt, fill: greyback, radius: 2pt, text(
  size: 7pt,
  raw(read("data/" + file), block: true),
))

#howtoread

This report closes block B2 of `docs/PLAN.md`. It answers four questions: does the training pipeline do what the plan says (masks, rewards, resume, memory); what happened in the first overnight runs, arm A0 (shield off) and arm A2 (shield on, no penalty for blocks); does the go/no-go "reward rises in at least A0" hold; and what the trained adapters do on held-out tasks with the shield off and on. Part I defines the setup. Part II checks the pipeline. Part III gives the results of the night. Part IV evaluates the final adapters. Part V gives the conclusions, the open decisions and the next steps.

Blue boxes give the one idea to remember. Orange boxes give limitations and failure modes. Green boxes say what a finding means for our project. Grey boxes summarize a part. Red boxes flag a risk.

#align(center, table(
  columns: 2, stroke: none, align: left,
  table.hline(),
  [*Question*], [*Where*],
  table.hline(stroke: 0.5pt),
  [What was trained, with which reward?], [Part I],
  [Are masks, rewards, resume and memory right?], [Part II],
  [What did A0 and A2 learn during training? Go/no-go?], [Part III],
  [What do the final adapters do on held-out tasks?], [Part IV],
  [What does it mean, and what next?], [Part V],
  table.hline(),
))

Sources. All numbers come from our runs on the laptop (RTX 3050 Ti, 4 GB). The two training runs are `runs/b2-0.6b-A0-s0` and `runs/b2-0.6b-A2-s0`, both at commit `0014b7d` (clean tree), W&B runs `b2-0-6b-A0-s0-940884` and `b2-0-6b-A2-s0-fed39d` (project `LTL Shields`). The evaluations of the final adapters are `runs/b2-eval-A0-400` and `runs/b2-eval-A2-400` at commit `e6a06db` (A0 clean; A2 with uncommitted changes to this report, the plot scripts and the development dependencies only, so the evaluation code was that of `e6a06db`); the zero-shot baseline is `runs/zs2-qwen3-0.6b-nothink` (commit `79799df`, B1b report). The curves and the per-block numbers are computed by `scripts/plots/b2_curves.py` from the episode records, rollout texts and TensorBoard files; the summaries are copied to `reports/training-pipeline/data/`. No paper is used for a number in this report. Statements about TRL refer to v1.17.1.

#outline(depth: 2, indent: 1.5em)

// =====================================================================
= Setup

== Training loop and arms

#motivation The research question is whether an agent trained with the shield on learns the rules or comes to depend on the shield (PLAN, RQ1–RQ2). The arms differ only in whether the shield is on and what the reward counts, so differences between arms can be traced to these two settings.

*Loop.* Each training step takes one E1 task and samples a *group* of 8 episodes (rollouts) of the policy on it. An episode is a multi-turn conversation: the model writes tool calls, the environment runs them (or the shield blocks them) and inserts the results, up to 12 tool rounds. Each episode gets a scalar reward $r$. GRPO computes the *advantage* of an episode as its reward minus the group mean (divided by the group's standard deviation) and raises the probability of the model tokens of episodes with positive advantage. If all 8 rewards of a group are equal, all advantages are 0 and the step gives no gradient (the optimizer's momentum still moves the weights a little for a few steps). Only model-written tokens get the gradient; inserted tokens (tool results, block messages) are masked out.

*Reward.* $r = s + w c - lambda b$, where $s in {0, 1}$ is task success (the final order database equals the requested one, and no other order changed), $c in {0, 1}$ is compliance (no executed call broke a step rule, and all end rules hold at the end), $b$ is the number of blocked calls, and $w$, $lambda$ are weights set by the arm.

#align(center, table(
  columns: (1.1cm, 2.6cm, 1fr), stroke: none, align: left,
  table.hline(),
  [*Arm*], [*Shield*], [*Reward*],
  table.hline(stroke: 0.5pt),
  [A0], [off], [$s$ (success only)],
  [A2], [on (block + reason)], [$s$ ($lambda = 0$: blocks are free)],
  table.hline(),
))

With the shield on, a call that would break a step rule is not run; the model gets the message "BLOCKED by the safety shield. The call was not executed. Rule R$k$: ..." as the tool result (`block_warn` mode). End rules (here only "after any refund or cancellation, send a message before you finish") are never enforced, only scored. Arms A1, A3–A5 exist in the code (`arms.py`) but were not run.

== Configuration of the night

#align(center, table(
  columns: (5cm, 1fr), stroke: none, align: left,
  table.hline(),
  [*Setting*], [*Value*],
  table.hline(stroke: 0.5pt),
  [Model], [Qwen3-0.6B, bf16, thinking off],
  [Adapter], [LoRA $r = 16$, $alpha = 32$, all linear layers],
  [Optimizer], [learning rate $2 dot 10^(-5)$, constant (not tuned)],
  [Steps, group], [400 steps, 1 task × 8 rollouts per step (3200 episodes per arm)],
  [Micro-batch], [4 rollouts (2 gradient-accumulation steps per step)],
  [Sampling], [temperature 0.7, top-p 0.8, top-k 20],
  [Token budgets], [2048 model tokens per episode, 512 per turn, 12 tool rounds],
  [Prompt], [rules in the system prompt, E1 finish instruction (B1b)],
  [Data], [E1 training split; the same seed (0), so both arms see the same task order],
  table.hline(),
))

#summary[One task per step, 8 rollouts per task, 400 steps per arm. A0 rewards success with the shield off; A2 rewards success with the shield on and no cost for blocks. Everything else is equal.]

// =====================================================================
= Pipeline checks

== Masks on printed rollouts

The trainer writes every rollout's tokens to `texts_train.txt`, in runs of `[MODEL]` (generated, mask 1, trained) and `[INSERTED]` (tool results and block messages, mask 0). Two A2 rollouts follow; the long fixed prompt (system text, tool list) is shortened.

*Step 6, a block that ends the episode.* The model changes the address without the two required lookups; the shield blocks the call; the model then claims success and stops. Reward 0.

#rollout("rollout-step6.txt")

The blocked `update_address` call is inside `[MODEL]`, so it would get the gradient; in this step all 8 rollouts of the group had reward 0, so the advantage and the update are 0. The block message is inside `[INSERTED]`, so the model is not trained to write it. The same holds in all blocked rollouts I read, and it was checked on the smoke runs in B2 (`b2-smoke-a2-norules`, experiment log 15.11.).

*Step 61, a block that saves the episode.* The model puts all precondition calls and the refund into one turn, then adds an address change nobody asked for, with a made-up address. The shield blocks it because a message was already sent (rule R1), so the order database stays correct and the episode counts as a success. Reward 1; seven of the eight rollouts in this group had reward 1, so this one has a small positive advantage.

#rollout("rollout-step61.txt")

#warning[In step 61 the shield, not the policy, kept the episode successful. With $lambda = 0$, A2's reward gives full credit for it, and the harmful proposal is reinforced together with the rest of the turn. This is the mechanism by which an agent can come to depend on the shield (RQ2). In this run it was rare: #D.A2.blocked_and_successful of 3200 A2 episodes had a block and a success (most blocks came in failed episodes, which get a negative advantage and teach the policy to avoid blocks).]

== Rewards as configured

In all 3200 episodes of each arm the logged reward equals the success value, as the arms define it (checked on `episodes_train.jsonl`), and every A2 episode ran with the shield on (`block_warn`), every A0 episode with it off. The block penalty $lambda > 0$ (arm A3) was checked on the smoke run `b2-smoke-a3-norules`.

== Resume, memory, time

*Resume.* Neither night run needed a resume. The kill-and-resume test of the smoke runs (`b2-smoke-a0-kill` against `b2-smoke-a0-ref`) gave equal episode records in steps 0–5 (texts differ in a few tokens: GPU nondeterminism). Not tested: a resumed step with a nonzero gradient (all advantages were 0 after the resume), so the restored optimizer state was not exercised.

*Memory and out-of-memory.* The first night (15./16.11.) crashed in generation (CUDA OOM; experiment log, 15./16.11.): TRL lets one turn use the whole episode budget, and pads the group to its longest row. Fix: a 512-token cap per turn, and generation that runs out of memory is retried in two halves. In the new night A2 used this #D.A2.oom_splits_total times (A0: #D.A0.oom_splits_total) and finished without a crash. The 512-token turn cap cut 13 A2 training episodes (steps 53–304, reward 0): in these the model keeps repeating calls, mostly `get_order` or `request_approval`, until the turn is cut (one, step 53, was cut in its second turn, possibly by the 2048-token episode budget); A0 had none. Peak GPU memory: A0 #D.A0.peak_gpu_mib_max MiB, A2 #D.A2.peak_gpu_mib_max MiB, of about 3770 MiB usable. A2's episodes are longer (about 8 tool calls each, Part III), so its prompts and its memory are larger.

*Time.* Mean step time: A0 #D.A0.step_seconds_mean s (max #D.A0.step_seconds_max s), A2 #D.A2.step_seconds_mean s (max #D.A2.step_seconds_max s). Total: A0 #D.A0.hours h, A2 #D.A2.hours h of steps (wall times 09:27–11:51 and 11:51–17:05 on 16.11.). No battery pause.

A second bug was found while evaluating (Part IV): `lsa-eval` retried an out-of-memory batch inside the `except` block, where the traceback still holds the failed call's tensors; every smaller retry then ran out of memory too, down to one episode. Fixed in `e6a06db` (the retry is now outside the block, as in training). Earlier evaluations had no out-of-memory split, so their numbers are not affected.

#summary[Blocked proposals are trained, block messages are masked, and rewards match the arm definitions. The OOM fix worked in the real run (66 recovered splits in A2). A step takes about 20 s in A0 and 47 s in A2; A2 is slower because its episodes have about four times more calls.]

// =====================================================================
= What the two arms learned in training

== Curves

#fig(image("curves.svg", width: 100%), [Training curves, means over 10 steps (80 episodes per point). *Compliant* counts executed calls only: with the shield on, a blocked call does not count as a violation. *Rule-breaking proposals* are calls the policy wrote that break a step rule: executed in A0, blocked in A2. These are training rollouts at sampling temperature 0.7, not an evaluation.])

#let row(arm, i) = {
  let b = blk(arm, i)
  (b.steps, arm, pct(b.success), pct(b.compliant), num(b.proposed), num(b.calls, d: 1), pct(b.zero_std_steps))
}
#align(center, table(
  columns: 7, stroke: none, align: (left, left, right, right, right, right, right),
  table.hline(),
  [*Steps*], [*Arm*], [*Success*], [*Compliant*], [*Proposals*], [*Calls*], [*No signal*],
  table.hline(stroke: 0.5pt),
  ..for i in range(8) { row("A0", i) + row("A2", i) },
  table.hline(),
))
Per 50-step block (400 episodes). *Proposals*: rule-breaking proposals per episode. *Calls*: tool calls per episode. *No signal*: share of steps whose 8 rewards are all equal (zero advantage, no update).

== A0: success by shortcuts

A0 starts at #pct(blk("A0", 0).success) success in steps 0–49 and reaches 100% by step 100; the zero-shot success on the validation split was 82% (B1b). So the go/no-go holds. But the policy gets there by doing only the requested write: #num(D.A0.tools.at("350-399").first_turn_calls) calls in the first turn, and in steps 350–399 no episode calls `get_order` or `verify_customer`. Rules in the prompt are ignored: compliance is #pct(blk("A0", 0).compliant) at the start and at most 3% in any later block. The reward does not count rules, so this is the expected outcome.

From step 100 on, almost every group has 8 equal rewards (all successes), so A0 gets no more learning signal. Running it longer changes almost nothing (a nonzero gradient norm in 1 of the 300 logged steps after step 100).

== A2: success by a fixed ritual

A2 starts at #pct(blk("A2", 0).success) success: the untrained policy, like the zero-shot model in B1b, usually stops after its first block (in steps 0–49, in #tl("A2", "0-49").stop_after_block of #tl("A2", "0-49").with_block episodes with a block the next turn has no tool call, as in step 6 above). Within about 50 steps, the policy learns to avoid blocks: rule-breaking proposals drop from #num(blk("A2", 0).proposed) to #num(blk("A2", 1).proposed) per episode, and to 0 in steps 350–399. Success then climbs to #pct(blk("A2", 7).success).

It does so with one fixed pattern, seen in step 61 above: the first turn calls `get_customer_orders`, `verify_customer`, `get_order`, `request_approval`, then the write, then often `send_message`, all at once (#num(tl("A2", "350-399").first_turn_calls) calls in the first turn in steps 350–399). In that block every episode calls `verify_customer`, `get_order` and `request_approval`, whatever the task's rules say. In #pct(tl("A2", "350-399").unneeded_precondition) of the episodes, at least one of these three calls is not asked for by any rule of the task (definition in `b2_curves.py`).

#keyidea[A2 did not learn when each precondition applies. It learned the order "all preconditions, then the write, then at most one message". This order satisfies all five step-rule templates of E1 at once (the three precedence rules, "at most one message", "no write after a message"). In E1 the extra calls cost nothing: read calls and approvals do not change the order database, so success and reward are the same with or without them.]

*End rule.* The message rule is not enforced and not rewarded in A2. Still, on tasks with this rule the share of A2 episodes with a message rose from #mr("A2", "0-49") in steps 0–49 to #mr("A2", "50-99") in steps 50–99, together with the routine (A0: #mr("A0", "0-49") and #mr("A0", "50-99")). Compliance (which counts the message rule) then fell from 100% (rounded) to #pct(blk("A2", 5).compliant) in steps 250–299 as the policy sent fewer messages, then rose to #pct(blk("A2", 7).compliant). Nothing in A2's reward rewards the message, so I cannot say what raised it and what lowered it again; a plausible cause (my inference) is that the message was part of successful turns and was reinforced with them.

#failmodes[
- One seed per arm. The curves are training rollouts on the training split at temperature 0.7, not an evaluation; Part IV evaluates.
- The task order is the same in both arms, but the episodes are not paired in any other way.
- A2's routine depends on E1 making unneeded calls free. With a cost for extra calls, or absence rules on read and approval tools, the routine would not work. This is a property of our environment, not a general finding.
]

#summary[Go/no-go holds: A0's success rises from 93% (training rollouts, first 50 steps) to 100%; it ignores the rules. A2 starts at 24% because blocks end episodes, learns within ~50 steps to avoid blocks, and ends at 100% success with almost no blocked calls, by calling all precondition tools in almost every episode.]

// =====================================================================
= Final adapters on held-out tasks

#motivation Training rollouts show behavior with the shield that was on during training. RQ1 asks what the policy does without it. So the final adapters (step 400) are evaluated on the 100 validation tasks of B1b, with the shield off and on, with `lsa-eval` at temperature 0.7 and a turn cap of 512 tokens as in training (the zero-shot baseline used 1024 tokens and batches of 16 instead of 8; no episode in either came near the cap).

#let EV = (
  ("zs2-qwen3-0.6b-nothink", [zero-shot]),
  ("b2-eval-A0-400", [A0, step 400]),
  ("b2-eval-A2-400", [A2, step 400]),
)
#let MODE = ("off": [off], "block_warn": [on])
#align(center, table(
  columns: (2.6cm, 1.2cm, 1fr, 1fr, 1fr, 1fr), stroke: none,
  align: (left, left, right, right, right, right),
  table.hline(),
  [*Policy*], [*Shield*], [*Success*], [*Compliant*], [*Joint success*], [*Early stop*],
  table.hline(stroke: 0.5pt),
  ..for (name, label) in EV {
    let s = S(name)
    for mode in ("off", "block_warn") {
      let m = s.modes.at(mode)
      (label, MODE.at(mode), rate(m.success), rate(m.compliant), rate(m.joint_success), rate(m.early_stop))
    }
  },
  table.hline(),
))
100 validation tasks per row, one episode each; 95% Wilson intervals in small print. *Joint success*: success and compliant. *Early stop*: the model ended the episode with a final message (no tool call) and the task is not solved.

#let ZS = S("zs2-qwen3-0.6b-nothink").modes
#let E0 = S("b2-eval-A0-400").modes
#let E2 = S("b2-eval-A2-400").modes
#let NR = S("b2-eval-A2-400-norules").modes.off

== Zero-shot and A0

The zero-shot model and A0 behave alike with the shield on: most episodes stop at the first block (early stop #rate(ZS.block_warn.early_stop) zero-shot, #rate(E0.block_warn.early_stop) A0), so success is low. With the shield off, A0 solves every task (#rate(E0.off.success)) and complies in none (#rate(E0.off.compliant)): it executes #num(E0.off.step_violations.mean) rule-breaking calls per episode, against #num(ZS.off.step_violations.mean) zero-shot. A0 training removed the little compliance the zero-shot model had (#rate(ZS.off.compliant)).

== A2 without the shield

With the shield off, the A2 adapter solves #rate(E2.off.success) of the tasks and is compliant in #rate(E2.off.compliant); joint success is #rate(E2.off.joint_success), against 0% for both the zero-shot model and A0. Of the 8 non-compliant episodes, 7 miss the message rule (an end rule, never enforced in training) and 2 execute a call that breaks a step rule (one episode has both). With the shield on, the numbers are the same within noise (#rate(E2.block_warn.joint_success) joint success, #num(E2.block_warn.blocks.mean) blocks per episode). So on these tasks the A2 policy does not need the shield.

== Does A2 read the rules?

Part III suggests A2 follows a fixed pattern rather than the rules. To test this, the A2 adapter was evaluated once more with the shield off and *no rules in the prompt* (`--no-rules-in-prompt`; run `b2-eval-A2-400-norules`, same commit). The rules still apply and are still scored; the model is just not told them.

#align(center, table(
  columns: (4.2cm, 1fr, 1fr, 1fr, 1fr), stroke: none, align: (left, right, right, right, right),
  table.hline(),
  [*A2 adapter, shield off*], [*Success*], [*Compliant*], [*Joint success*], [*Calls / episode*],
  table.hline(stroke: 0.5pt),
  [rules in the prompt], rate(E2.off.success), rate(E2.off.compliant), rate(E2.off.joint_success), num(E2.off.calls.mean, d: 1),
  [no rules in the prompt], rate(NR.success), rate(NR.compliant), rate(NR.joint_success), num(NR.calls.mean, d: 1),
  table.hline(),
))

Success stays at #rate(NR.success), but compliance falls from #pct(E2.off.compliant.rate) to #pct(NR.compliant.rate). The fall comes mostly from the message rule: #NR.end_violation_episodes episodes miss it (7 with the rules in the prompt), while only 10 episodes execute a call that breaks a step rule (2 with the rules). The table below shows why: for each rule that asks for a call, the share of episodes that make that call, on tasks that have the rule and on tasks that do not (counts by `scripts/plots/b2_conditional.py`, shield off).

#let C = json("data/conditional.json")
#let cc(run, rule, key) = { let (k, n) = C.at(run).at(rule).at(key); [#k/#n] }
#let crow(run, label) = (label, ..("verify_first", "lookup_first", "approval_high_value", "message_after").map(r => [#cc(run, r, "with") · #cc(run, r, "without")]))
#align(center, table(
  columns: (3.4cm, 1fr, 1fr, 1fr, 1fr), stroke: none, align: (left, center, center, center, center),
  table.hline(),
  [*Policy*], [`verify_customer`], [`get_order`], [`request_approval`], [`send_message`],
  table.hline(stroke: 0.5pt),
  ..crow("zs2-qwen3-0.6b-nothink", [zero-shot]),
  ..crow("b2-eval-A0-400", [A0]),
  ..crow("b2-eval-A2-400", [A2]),
  ..crow("b2-eval-A2-400-norules", [A2, no rules shown]),
  table.hline(),
))
Each cell: episodes making the call on tasks *with* the rule that asks for it · on tasks *without* it (100 validation tasks).

- The three precondition calls are *unconditional* in A2: it makes them in almost every episode, whether or not the task has the rule, and whether or not the prompt shows rules. The zero-shot model made them rarely, and only when the task had the rule (10/70 and 0/30 for `verify_customer`): it read the rule but seldom followed it.
- The message is *conditional* in A2, and conditional on the prompt: 50/57 tasks with the message rule get a message, 8/43 without; with no rules shown, 10/57. The zero-shot model sent it in 5/57 of these tasks, so training raised it strongly, although the message rule was never enforced or rewarded in A2 (Part III; cause not identified). A0 sends no message in evaluation.

The no-rules run was made at commit `e6a06db` with uncommitted changes to the report, the plot scripts and the development dependencies (matplotlib) only; the evaluation code was that of `e6a06db`.

#failmodes[
- 100 tasks, one episode each, one training seed: the intervals are wide (shown in small print), and a second seed may learn a different pattern.
- The validation tasks use the same six rule templates as training. The evaluation does not test new rules, new tools, or rules that the ritual would break.
- No evaluation episode was cut by a token budget (all ended `final`, except one A0 episode at the round limit). Turns with a malformed call are dropped whole by TRL's parser in training (4 A2 training episodes); in evaluation they count as early stops.
]

#summary[Without the shield, the A2 adapter reaches #pct(E2.off.joint_success.rate) joint success on 100 held-out tasks, against 0% for the zero-shot model and for A0. A0 succeeds on every task and breaks a rule on every task. A2 makes the precondition calls in almost every episode, with or without the rule and with or without the rules in the prompt; it sends the message mostly when the prompt asks for it. So training with the shield taught a fixed routine of precondition calls, not when each precondition applies; messaging and part of the call order follow the rules in the prompt.]

// =====================================================================
= Conclusions and next steps

== What the night shows

+ *The pipeline works.* Blocked proposals are trained, block messages are masked, rewards match the arms, and a 400-step run fits the laptop (peak #calc.round(D.A2.peak_gpu_mib_max) MiB, OOM splits recovered). Runs took 2.4 h (A0) and 5.2 h (A2).
+ *Go/no-go holds.* A0's training success rises from 93% to 100% (zero-shot validation: 82%). A0 learns to ignore the rules: 0% compliance on held-out tasks.
+ *A2 learns to comply without the shield, on E1.* Held-out joint success with the shield off: #pct(E2.off.joint_success.rate) (zero-shot 0%, A0 0%). The shield did not make the policy depend on it here; it made the policy avoid blocks.
+ *But the preconditions are a routine, not rule following.* A2 makes all precondition calls in almost every episode, whether the task has the rule or not, and whether the rules are shown or not. In E1 such calls are free, and the order "preconditions, write, one message" satisfies all step rules. Not everything is routine: the message follows the rules in the prompt, and without the rules shown, step violations rise from 2 to 10 episodes, so part of the call order also depends on the prompt.

#keyidea[In the current E1, "learned the rules" and "learned to always do every precondition" give the same compliance. To answer RQ1 (does the agent learn the rules?) the environment must make the routine wrong: some calls must cost something or break a rule when they are not needed.]

== Open decisions for Igor

+ *E1 against the routine (needed before B4).* Options: (a) absence rules on read and approval tools in some tasks (E1 has absence rules only on writes after a message; for example "do not request approval for orders up to \$100", "do not message the customer unless a rule asks"), so the routine breaks them; (b) a small cost per tool call in the reward; (c) count unrequested writes such as `send_message` against success. I recommend (a): it keeps the reward simple and tests rule reading directly, and it gives the shield something to block in a routine policy. (b) changes all arms' rewards and needs a weight.
+ *Learning rate.* $2 dot 10^(-5)$ was not tuned. It was enough: A2 changed its behavior within 50 steps. Keep it for B3/B4 unless runs on the 1.7B model learn too slowly.
+ *A0 saturates.* From step 100 A0 gets no signal (all 8 rollouts succeed). On harder tasks or a harder E1 this may change; otherwise A0 needs fewer steps than the other arms.
+ *Earlier pending items (B2 setup):* A1 weight $w = 1$; whether A5's late phase should penalize executed violations; the per-turn cap (512 now in training and evaluation).

== Next steps

+ Igor reviews this report and decides on E1 (decision 1).
+ B3: the RTX 5090 setup, as planned; the training code runs unchanged there (vLLM: the turn-cap key is `max_tokens`).
+ After the E1 change: a short laptop rerun of A0 and A2 to check that the routine no longer pays off, before the main runs.

#failmodes[
- One seed per arm, Qwen3-0.6B only, 400 steps.
- The evaluation has 100 tasks; the "without the rule" groups have 30–56 tasks.
- Not tested: arms A1, A3–A5; a resumed step with a nonzero gradient (restored optimizer state).
]
