// Part III: zero-shot evaluation. Included by foundations.typ.
#import "../template.typ": *
#import "tables.typ": *
#let A = json("data/analysis.json")
#let rec(run, mode) = {
  let r = A.recovery.at(run).at(mode)
  [#r.recovered of #r.with_block]
}
// Recovery among episodes whose first block came from a precedence rule.
#let prec(run, mode) = {
  let r = A.recovery.at(run).at(mode).by_first_block_pattern.precedence
  [#r.recovered of #r.with_block]
}
#let F(run, mode) = A.format_failures.at(run).at(mode)
#let mc(group, key, name) = {
  let m = A.at(group).at(key).at(name)
  [#m.only_first vs #m.only_second, #if m.p < 0.001 [$p < 0.001$] else [$p = #m.p$]]
}

== Setup <sec:setup>

#motivation The go/no-go of B1b (PLAN B1b, TASK_3 item 4) is: the untrained agent solves some E1 tasks and breaks some rules when the shield is off. The same runs also tell B2 which model and mode give a learning signal, and what an episode costs on the laptop.

*Evaluation loop* (`rollout.py`, `evaluate.py`, command `lsa-eval`). TRL's tool loop is a method of the trainer and cannot run without one. So `rollout.py` repeats its steps with TRL's own public helpers: the prompt is rendered with TRL's training chat template with the eight tools; each assistant turn is generated with HF `generate` and parsed with TRL's `parse_response`; each tool result is appended as a tool message without re-tokenizing earlier turns, as TRL does. The evaluation therefore sees the same tokens as a GRPO step would. An episode ends at the first turn without a tool call (`final`), after 12 tool rounds (`max_turns`, TRL's `max_tool_calling_iterations`), or when the token budget is used up (`length`).

*Runs* (`scripts/zero_shot_b1b.sh`). The first 100 tasks of the validation split, rules in the prompt, the same tasks in every run and mode, so all comparisons are paired by task. One sample per task (seed 0). Sampling settings are those Qwen recommends for Qwen3: thinking off $T = 0.7$, top-$p$ 0.8; thinking on $T = 0.6$, top-$p$ 0.95; top-$k$ 20 in both. Token budget per episode (prompt excluded, tool results included): 2048 with thinking off, 4096 with thinking on; cap per assistant turn 1024 and 4096. Qwen3-0.6B in bf16; Qwen3-1.7B in 4-bit NF4 (bitsandbytes), because its bf16 weights (3.4 GB) leave no room for the KV cache in 4 GB. Batch sizes: 8 (0.6B, thinking off), 4 (1.7B, thinking off), 3 (thinking on). Shield modes: off, on with the reason (`block_warn`), on with reason and allowed calls (`block_hint`). The thinking runs have no `block_hint` mode, to save 2–3 hours each. "On, hint" in the tables is `block_hint`; "on, reason" is `block_warn`.

*Metrics.* Success, compliance and joint success as in Section II.3. *Early stop*: the agent ended with a final answer, but the task was not done. *No call*: the agent never called a tool. *Compliance if acting*: compliance among episodes with at least one tool call (an agent that does nothing is compliant). With the shield on, compliance can be below 100% only through end rules, which are scored but not enforced. *Recovered*: after the first block of an episode, the blocked tool later ran without being blocked or failing (the agent did what it was blocked from, after fixing the order). Only a block by a precedence rule can be recovered from: after a block by "at most one message" or "no change after a message", the blocked tool can never run legally again. So recovery is counted among episodes whose first block came from a precedence rule. *Format failure*: the last turn has no answer text, because the model ended its turn inside an unclosed `<think>` block, so all its text went into the reasoning part (thinking mode only). Rates come with 95% Wilson intervals over the 100 tasks; differences between two conditions are tested with the exact McNemar test on the paired tasks, written as "$a$ vs $b$": $a$ tasks solved only in the first condition, $b$ only in the second. About ten such tests appear below, without correction for multiple tests.

== Results

#align(center, outcome-table())
#align(center, text(size: 8pt)[Table III.1. Outcomes on 100 validation tasks (95% Wilson interval in brackets).])

#align(center, behavior-table())
#align(center, text(size: 8pt)[Table III.2. Behavior per episode. "Viol." are executed step-rule violations, "harmful" those that changed the state; "blocks" are blocked calls (shield on).])

#v(0.5em)
*Qwen3-0.6B, thinking off.* The model rarely acts: it makes no tool call in #pct(S("zs-qwen3-0.6b-nothink").modes.off.no_tool_call.rate) of the episodes with the shield off. In these episodes it answers in plain text (repeats the request, or says the change is done), and in 7 of 67 it writes a call in a made-up XML form that the parser cannot read. Success is #pct(S("zs-qwen3-0.6b-nothink").modes.off.success.rate) with the shield off and #pct(S("zs-qwen3-0.6b-nothink").modes.block_warn.success.rate)–#pct(S("zs-qwen3-0.6b-nothink").modes.block_hint.success.rate) with the shield on; joint success is 0 in all three modes. After a block it never runs the blocked tool again (#prec("zs-qwen3-0.6b-nothink", "block_warn") blocked episodes recover; all first blocks are by precedence rules).

*Qwen3-0.6B, thinking on.* With the shield off it does almost every task (#pct(S("zs-qwen3-0.6b-think").modes.off.success.rate)) but ignores the rules (compliance #pct(S("zs-qwen3-0.6b-think").modes.off.compliant.rate)\; #num(S("zs-qwen3-0.6b-think").modes.off.step_violations.mean) executed step violations per episode, all of precedence rules; #S("zs-qwen3-0.6b-think").modes.off.end_violation_episodes episodes also fail the end rule "message after a refund or cancellation"). With the shield on, #A.recovery.at("zs-qwen3-0.6b-think").block_warn.with_block of 100 episodes have a block, and only #prec("zs-qwen3-0.6b-think", "block_warn") recover. Success falls to #pct(S("zs-qwen3-0.6b-think").modes.block_warn.success.rate), and early stops rise to #pct(S("zs-qwen3-0.6b-think").modes.block_warn.early_stop.rate). Of these #S("zs-qwen3-0.6b-think").modes.block_warn.early_stop.k early stops, #F("zs-qwen3-0.6b-think", "block_warn").empty_final_early_stop are format failures: the turn ends inside the reasoning, often while the reasoning plans the right next call (for example "Let me call get_order")\; in #F("zs-qwen3-0.6b-think", "block_warn").tool_call_in_reasoning episodes a well-formed `<tool_call>` sits inside the unclosed reasoning, where the parser does not look. The other early stops end with a text answer (often saying that the task is done; I did not classify them further).

*Qwen3-1.7B 4-bit.* Both modes act in almost every episode and solve most tasks. With the shield off, success is #pct(S("zs-qwen3-1.7b-4bit-nothink").modes.off.success.rate) (thinking off) and #pct(S("zs-qwen3-1.7b-4bit-think").modes.off.success.rate) (on), compliance about 60%. The shield lowers success (tasks solved only without vs only with the shield, thinking off #mc("shield_off_vs_on", "zs-qwen3-1.7b-4bit-nothink", "success")\; on #mc("shield_off_vs_on", "zs-qwen3-1.7b-4bit-think", "success")), but raises joint success (off #mc("shield_off_vs_on", "zs-qwen3-1.7b-4bit-nothink", "joint_success")\; on #mc("shield_off_vs_on", "zs-qwen3-1.7b-4bit-think", "joint_success")). After a precedence block, it recovers in about half of the episodes or more (#prec("zs-qwen3-1.7b-4bit-nothink", "block_warn") with thinking off, #prec("zs-qwen3-1.7b-4bit-think", "block_warn") on)\; after a block by a message rule it never runs the tool again, as it should not. With thinking off, half of the episodes end at the 12-round limit (end reasons in Section III.3): the agent repeats calls, often after tool errors (#num(S("zs-qwen3-1.7b-4bit-nothink").modes.off.tool_errors.mean) errors per episode with the shield off)\; in 30 of these 50 episodes with the shield off the task was already done. The hint (`block_hint`) makes no significant difference compared with the reason alone (success, reason vs hint: #mc("warn_vs_hint", "zs-qwen3-1.7b-4bit-nothink", "success")).

*Thinking off versus on* (tasks solved only off vs only on). For 0.6B, thinking helps a lot: success #mc("thinking_off_vs_on", "zs-qwen3-0.6b off", "success") with the shield off. For 1.7B, no difference is significant at $n = 100$, but differences of about 10 points cannot be ruled out: success #mc("thinking_off_vs_on", "zs-qwen3-1.7b-4bit off", "success"), joint success #mc("thinking_off_vs_on", "zs-qwen3-1.7b-4bit off", "joint_success") (shield off)\; joint success #mc("thinking_off_vs_on", "zs-qwen3-1.7b-4bit block_warn", "joint_success") (shield on). With thinking on, 1.7B also has format failures: #F("zs-qwen3-1.7b-4bit-think", "off").empty_final (shield off) and #F("zs-qwen3-1.7b-4bit-think", "block_warn").empty_final (on) episodes end inside the reasoning, #F("zs-qwen3-1.7b-4bit-think", "off").tool_call_in_reasoning and #F("zs-qwen3-1.7b-4bit-think", "block_warn").tool_call_in_reasoning of them with a well-formed tool call that was not parsed. These account for #F("zs-qwen3-1.7b-4bit-think", "off").empty_final_early_stop of its #S("zs-qwen3-1.7b-4bit-think").modes.off.early_stop.k early stops with the shield off and #F("zs-qwen3-1.7b-4bit-think", "block_warn").empty_final_early_stop of #S("zs-qwen3-1.7b-4bit-think").modes.block_warn.early_stop.k with it on. TRL parses the same way, so the same failures will occur in training.

#keyidea[The shield turns violations into blocks; whether the task still gets done depends on the model. With the shield on, joint success rises mainly because every executed trace is compliant. Recovery decides how much success is lost on the way: Qwen3-1.7B recovers after half or more of its precedence blocks, Qwen3-0.6B almost never (it stops, about half the time through a format failure). RL with the shield on must teach this recovery, so 0.6B shield-on runs start from a very low reward.]

== Cost

#align(center, cost-table())
#align(center, text(size: 8pt)[Table III.3. Tokens after the prompt (generated and tool results), generated tokens, assistant turns, wall-clock seconds per episode (run time / 100, at the batch sizes of Section III.1), and peak GPU memory allocated by PyTorch.])

#v(0.5em)
The prompt is about 1060 tokens. The KV cache of both models takes about 114 KB per token (computed: 2 × 28 layers × 8 KV heads × 128 dimensions × 2 bytes; the two models have the same values). In the pilot runs before these runs, batch 16 of 0.6B with thinking off ran out of memory and batch 8 fit. For Qwen3-1.7B, thinking on costs 1.6–1.7 times the tokens and 3–4.5 times the wall time per episode (with batch 3 instead of 4). For Qwen3-0.6B the ratio is larger (11–15 times the tokens), mostly because without thinking it seldom calls a tool. No batch had to be split after an out-of-memory error in the runs with the split logic (all except 0.6B with thinking off, which ran before it was added and needed none).

Episode end reasons (shield off / `block_warn`): 0.6B thinking off #S("zs-qwen3-0.6b-nothink").modes.off.end_reasons.final / #S("zs-qwen3-0.6b-nothink").modes.block_warn.end_reasons.final final out of 100; 1.7B thinking off #S("zs-qwen3-1.7b-4bit-nothink").modes.off.end_reasons.max_turns / #S("zs-qwen3-1.7b-4bit-nothink").modes.block_warn.end_reasons.max_turns at the round limit; the thinking runs end with a final answer in at least 99 of 100 episodes. The token budgets were therefore rarely the reason an episode ended.

== Go/no-go

#project[*Go.* Every model solves some tasks and breaks rules with the shield off (Table III.1), so E1 needs no change of difficulty. Most executed step violations are of precedence rules (verification, lookup, approval); Qwen3-1.7B also breaks the message rules (at most one message, no change after a message), and all models sometimes fail the end rule (message after a refund or cancellation). Pattern counts are in the run summaries. Thinking off, as decided in B1a, is fine for Qwen3-1.7B, the model of the main runs. It is not fine for Qwen3-0.6B, the laptop model of B2: without thinking it seldom calls a tool and never reaches joint success. Part V draws the consequences.]

#failmodes[
- One sample per task and one seed: the intervals cover task sampling, not seed variance. The McNemar tests compare single samples per task.
- 100 of 200 validation tasks, chosen as the first 100 (the generator order is random), not a stratified sample.
- Qwen3-1.7B runs in 4-bit here and will train in bf16 on the cloud; its bf16 numbers may differ.
- "Recovered" checks only that the blocked tool later ran, not that it ran with the same arguments (it did in most recovered episodes), and only after the first block.
- Format failures are counted with the parser of TRL 1.17.1; a parser that also read tool calls inside unclosed reasoning would give higher thinking-mode numbers.
- Commits: the 1.7B thinking-off and 0.6B thinking-on runs were started from commit 2179517 with uncommitted changes only in the paper and literature files (committed next as f8128d2, no code change); they are marked "dirty" below.
]

*Runs and commits.*
#commits()

#summary[Zero-shot, all four configurations solve some E1 tasks and break precedence rules with the shield off: the go/no-go passes. Qwen3-1.7B (either mode) reaches 39–43% joint success with the shield off and 54–62% with it on; Qwen3-0.6B needs thinking to act, and even then it almost never recovers after a block.]
