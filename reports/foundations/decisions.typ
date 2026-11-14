// Part V: decisions and next steps. Included by foundations.typ.
#import "../template.typ": *
#import "tables.typ": *
#let R(run) = json("data/analysis.json").recovery.at(run).block_warn.by_first_block_pattern.precedence
#let N6 = S("zs2-qwen3-0.6b-nothink").modes
#let T6 = S("zs2-qwen3-0.6b-think").modes

== What the numbers mean for B2 and later

#motivation PLAN B2 plans an overnight laptop run of Qwen3-0.6B, arms A0 (outcome reward) and A2 (shield on), with the go/no-go "reward rises in at least A0". GRPO learns only from groups of rollouts whose rewards differ, so each arm needs a start that is neither near 0 nor near 100%.

#align(center, table(
  columns: (3.6cm, 1fr, 1fr, 1fr), stroke: none, align: (left, right, right, right),
  table.hline(),
  [*Qwen3-0.6B, start of*], [*Reward*], [*Thinking off*], [*Thinking on*],
  table.hline(stroke: 0.5pt),
  [A0 (shield off)], [success], [#pct(N6.off.success.rate)], [#pct(T6.off.success.rate)],
  [A1 (shield off)], [success and compliance], [#pct(N6.off.joint_success.rate) joint, #pct(N6.off.compliant.rate) compliant], [#pct(T6.off.joint_success.rate) joint, #pct(T6.off.compliant.rate) compliant],
  [A2 (shield on)], [success], [#pct(N6.block_warn.success.rate)], [#pct(T6.block_warn.success.rate)],
  table.hline(),
))
#align(center, text(size: 8pt)[Table V.1. Zero-shot rates of Part III, read as the starting reward of each arm.])

#v(0.5em)
In both modes A1 starts near 0 (the model almost never acts in the right order) and A2 starts low (6–13%), because the model almost never recovers after a block (#R("zs2-qwen3-0.6b-nothink").recovered of #R("zs2-qwen3-0.6b-nothink").with_block blocked episodes without thinking, #R("zs2-qwen3-0.6b-think").recovered of #R("zs2-qwen3-0.6b-think").with_block with thinking). A0 starts high in both modes, near its ceiling with thinking. A2 can only rise if the agent learns to recover after a block, which is the behavior the project is about.

A computation (not a measurement), assuming independent rollouts with a fixed success rate $p$: the share of GRPO groups of size $G$ whose rewards differ is $1 - p^G - (1-p)^G$. If the success rate differs between tasks, the true share is lower (the function is concave), so these numbers are upper bounds. For A2 this is 22% for thinking off at $G = 4$, 39% for thinking off at $G = 8$, and 43% for thinking on at $G = 4$. For A0 it is 80% for thinking off at $G = 8$ and 15% for thinking on at $G = 4$.

== Proposals (for Igor to decide)

+ *B2 laptop runs: Qwen3-0.6B with thinking off, groups of 8.* This changes the earlier proposal (thinking on), which was based on the first runs, where 0.6B without thinking seldom called a tool. With the new prompt it acts in both modes, and the remaining differences favor thinking off: the A2 start is low either way (6% vs 13%), and a group of 8 without thinking gives about as many groups with a learning signal as a group of 4 with thinking (computation above); an episode without thinking costs 14–22 times less wall time (Table III.3); there are no format failures; and it is the mode of the main runs, so laptop and RTX 5090 runs use the same mode. Cost (an estimate, not a measurement): generation alone for 8 episodes takes about 20–25 s at batch 8 (Table III.3); the training pass and generation through the LoRA model were not measured for such rollouts. B2 measures the step time first. Alternative: thinking on, groups of 4, as proposed before; about 125–190 steps per 8-hour night (estimate: 4 episodes of 37–58 s, Table III.3, for generation alone; the training pass not included).
+ *B2 overnight arms and go/no-go.* With thinking off, A0 starts at #pct(N6.off.success.rate), so "reward rises in at least A0" can be observed (it has 18 points of room). I propose A0 vs A2 as planned, with the go/no-go as planned, and A2's curve as the main result of the night. Alternative: A1 vs A2, which compares the two ways to enforce the rules directly; A1 starts at 0, so it may give no signal on 0.6B.
+ *Main E1 runs (B4, Qwen3-1.7B): keep thinking off*, as decided in B1a. With the shield on, thinking off has higher joint success (66% vs 49%, 33 vs 16 tasks, $p = 0.021$) and far fewer early stops (4% vs 49%; with thinking, most early stops are format failures); with the shield off the difference is not significant. This rests on one sample per task and depends on the prompt: with the old prompt, thinking on was nominally better with the shield on (Part III, failure modes). Thinking costs 1.2–1.3 times the tokens and 1.4–1.7 times the wall time per episode on the laptop.
+ *Rules in the prompt for the main runs.* All zero-shot numbers are with the rules in the prompt, and even so compliance with the shield off, among episodes with a tool call, is 3–63%, so the shield has work to do. The variant without rules in the prompt (agent learns the rules only from blocks or rewards) stays an ablation for later.
+ *Keep 12 tool rounds and the token budgets.* Episodes rarely end at the token budget. Qwen3-1.7B without thinking ends 83–84% of its episodes at the round limit, by repeating calls, most often after the task is done (Section III.2). A longer limit would only lengthen these episodes. Scoring uses the final state, so the looping costs time, not reward; B2 and B4 log the share of episodes at the limit to see whether training reduces it.
+ *Format failures in thinking mode* (Part III): Igor decided (14.11.) to keep TRL's parser. If a run uses thinking, log the share of turns that end inside the reasoning and of tool calls hidden there.
+ *Load the policy in bf16* (`model_init_kwargs={"dtype": "bfloat16"}`); TRL's default is float32.
+ *Environment of new machines:* `python3-dev` (for Triton) and `mona` (for the cross-check tests) in the B3 bootstrap script.

#warning[Qwen3-0.6B almost never recovers after a precedence block zero-shot (#R("zs2-qwen3-0.6b-nothink").recovered of #R("zs2-qwen3-0.6b-nothink").with_block blocked episodes with thinking off, #R("zs2-qwen3-0.6b-think").recovered of #R("zs2-qwen3-0.6b-think").with_block with thinking on). If A2 does not learn recovery on the laptop either, B2 says little about the shield arms, for a reason that Qwen3-1.7B may not have (it recovers after half or more of its precedence blocks). Then the fallback is to check A2 with 1.7B on the RTX 5090 in B3 instead of more laptop work.]

== Next steps

- Igor reviews this report; proposals 1–4 above go into the PLAN decision log after that.
- B2: training pipeline (`train.py`), arm configs A0–A5, checkpoint/resume, logging; the overnight run as decided.
