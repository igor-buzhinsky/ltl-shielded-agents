// Part V: decisions and next steps. Included by foundations.typ.
#import "../template.typ": *
#import "tables.typ": *
#let R = json("data/analysis.json").recovery.at("zs-qwen3-0.6b-think").block_warn

== What the numbers mean for B2 and later

#motivation PLAN B2 plans an overnight laptop run of Qwen3-0.6B, arms A0 (outcome reward) and A2 (shield on), with the go/no-go "reward rises in at least A0". GRPO learns only from groups of rollouts whose rewards differ, so each arm needs a start that is neither near 0 nor near 100%.

#align(center, table(
  columns: (3.6cm, 1fr, 1fr, 1fr), stroke: none, align: (left, right, right, right),
  table.hline(),
  [*Qwen3-0.6B, start of*], [*Reward*], [*Thinking off*], [*Thinking on*],
  table.hline(stroke: 0.5pt),
  [A0 (shield off)], [success], [#pct(S("zs-qwen3-0.6b-nothink").modes.off.success.rate)], [#pct(S("zs-qwen3-0.6b-think").modes.off.success.rate)],
  [A1 (shield off)], [success and compliance], [#pct(S("zs-qwen3-0.6b-nothink").modes.off.joint_success.rate) joint], [#pct(S("zs-qwen3-0.6b-think").modes.off.joint_success.rate) joint, #pct(S("zs-qwen3-0.6b-think").modes.off.compliant.rate) compliant],
  [A2 (shield on)], [success], [#pct(S("zs-qwen3-0.6b-nothink").modes.block_warn.success.rate)], [#pct(S("zs-qwen3-0.6b-think").modes.block_warn.success.rate)],
  table.hline(),
))
#align(center, text(size: 8pt)[Table V.1. Zero-shot rates of Part III, read as the starting reward of each arm.])

#v(0.5em)
Without thinking, 0.6B starts near 0 in every arm except A0. With thinking, A0 starts near its ceiling, while A1 and A2 have room to rise. A2 can only rise if the agent learns to recover after a block, which is the behavior the project is about.

== Proposals (for Igor to decide)

+ *B2 laptop runs: Qwen3-0.6B with thinking on.* Without thinking it seldom calls a tool and its shield-on success is 1–2%: almost every GRPO group would have zero reward variance. Cost (an estimate, not a measurement): the smoke step took about 100 s for 4 rollouts of about 500 tokens; zero-shot thinking episodes with the rules in the prompt are about 1000–1400 tokens and take 56–84 s each at batch 3 for generation alone (Table III.3). So a step of 4 rollouts may take 250–350 s, about 80–115 steps per 8-hour night. B2 measures this first.
+ *B2 overnight arms and go/no-go.* A0 with thinking starts at 95% success, so "reward rises in A0" can hardly be observed. I propose A0 vs A2 as planned, but with the go/no-go "reward rises in A2" (or in A1, if A1 is added), and A0 as the reference curve. Alternative: A1 vs A2, which compares the two ways to enforce the rules directly.
+ *Main E1 runs (B4, Qwen3-1.7B): keep thinking off*, as decided in B1a. Thinking on did not change success or joint success significantly at $n = 100$ (differences of about 10 points cannot be ruled out), more than doubles early stops with the shield on (15% to 37%, partly format failures), and costs 1.6–1.7 times the tokens and 3–4.5 times the wall time per episode on the laptop. Consequence: the laptop (0.6B, thinking on) and the cloud (1.7B, thinking off) run different modes; the B3 smoke run checks the cloud mode.
+ *Rules in the prompt for the main runs.* All zero-shot numbers are with the rules in the prompt, and even so compliance with the shield off, among episodes with a tool call, is 8–60%, so the shield has work to do. The variant without rules in the prompt (agent learns the rules only from blocks or rewards) stays an ablation for later.
+ *Keep 12 tool rounds and the token budgets.* Episodes rarely end at the token budget. Qwen3-1.7B without thinking often hits the round limit by repeating calls, often after the task is done; a longer limit would only lengthen these episodes.
+ *Format failures in thinking mode* (Part III): log them in B2 (share of turns that end inside the reasoning, and of tool calls hidden there). If they keep the reward low, options are a small format penalty or a parser that also reads tool calls inside unclosed reasoning; to decide in B2 from the logs.
+ *Load the policy in bf16* (`model_init_kwargs={"dtype": "bfloat16"}`); TRL's default is float32.
+ *Environment of new machines:* `python3-dev` (for Triton) and `mona` (for the cross-check tests) in the B3 bootstrap script.

#warning[Qwen3-0.6B almost never recovers after a block zero-shot (#R.recovered of #R.with_block blocked episodes with thinking on). If A2 does not learn recovery on the laptop either, B2's go/no-go fails for a reason that Qwen3-1.7B may not have (it recovers after half or more of its precedence blocks). Then the fallback is to check A2 on the cloud with 1.7B in B3 instead of more laptop work.]

== Next steps

- Igor reviews this report; proposals 1–4 above go into the PLAN decision log after that.
- B2: training pipeline (`train.py`), arm configs A0–A5, checkpoint/resume, logging; the overnight run as decided.
