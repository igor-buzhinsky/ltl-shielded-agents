// Part III: zero-shot evaluation. Included by foundations.typ.
#import "../template.typ": *
#import "tables.typ": *
#let A = json("data/analysis.json")
// Recovery among episodes whose first block came from a precedence rule.
#let prec(run, mode) = {
  let r = A.recovery.at(run).at(mode).by_first_block_pattern.precedence
  [#r.recovered of #r.with_block]
}
#let F(run, mode) = A.format_failures.at(run).at(mode)
#let pv(p) = if p < 0.001 [$p < 0.001$] else [$p = #p$]
#let mc(group, key, name) = {
  let m = A.at(group).at(key).at(name)
  [#m.only_first vs #m.only_second, #pv(m.p)]
}
// Shorthands for the current runs (prefix zs2).
#let N6 = S("zs2-qwen3-0.6b-nothink").modes
#let T6 = S("zs2-qwen3-0.6b-think").modes
#let N17 = S("zs2-qwen3-1.7b-4bit-nothink").modes
#let T17 = S("zs2-qwen3-1.7b-4bit-think").modes
#let O17 = S("zs-qwen3-1.7b-4bit-nothink").modes

// Table III.4: old prompt (zs) vs new prompt (zs2), per model and mode.
#let prompt-table() = {
  let pp(p) = if p < 0.001 [$p < 0.001$] else [$p = #calc.round(p, digits: 3)$]
  let cell(old, new, test) = [#pct(old) → #pct(new) \ #text(size: 7pt)[(#test.only_first vs #test.only_second, #pp(test.p))]]
  set text(size: 8.5pt)
  table(
    columns: (2.9cm, 1.5cm, 1fr, 1fr, 1fr),
    stroke: none, align: (left, left, right, right, right),
    table.hline(),
    [*Model*], [*Shield*], [*Success*], [*Joint success*], [*Early stop*],
    table.hline(stroke: 0.5pt),
    ..for (m, label) in MODELS {
      let old = S("zs-" + m).modes
      let new = S("zs2-" + m).modes
      for mode in ("off", "block_warn") {
        let t = A.prompt_old_vs_new.at(m + " " + mode)
        (
          label, MODE.at(mode),
          cell(old.at(mode).success.rate, new.at(mode).success.rate, t.success),
          cell(old.at(mode).joint_success.rate, new.at(mode).joint_success.rate, t.joint_success),
          cell(old.at(mode).early_stop.rate, new.at(mode).early_stop.rate, t.early_stop),
        )
      }
    },
    table.hline(),
  )
}

== Setup <sec:setup>

#motivation The go/no-go of B1b (PLAN B1b, TASK_3 item 4) is: the untrained agent solves some E1 tasks and breaks some rules when the shield is off. The same runs also tell B2 which model and mode give a learning signal, and what an episode costs on the laptop.

*Evaluation loop* (`rollout.py`, `evaluate.py`, command `lsa-eval`). TRL's tool loop is a method of the trainer and cannot run without one. So `rollout.py` repeats its steps with TRL's own public helpers: the prompt is rendered with TRL's training chat template with the eight tools; each assistant turn is generated with HF `generate` and parsed with TRL's `parse_response`; each tool result is appended as a tool message without re-tokenizing earlier turns, as TRL does. The evaluation therefore sees the same tokens as a GRPO step would. An episode ends at the first turn without a tool call (`final`), after 12 tool rounds (`max_turns`, TRL's `max_tool_calling_iterations`), or when the token budget is used up (`length`).

*Prompt.* The system prompt ends with the finish instruction "Every message must contain a tool call until the request is fully handled. A message without a tool call ends the conversation, so write one only as your final reply, when the request is handled or cannot be handled." A block message has one sentence "Rule R$k$: …." per violated rule. Both are from commit 79799df; the first runs had an older finish instruction, and Section III.4 compares the two.

*Runs* (`scripts/zero_shot_b1b.sh`, prefix `zs2`). The first 100 tasks of the validation split, rules in the prompt, the same tasks in every run and mode, so all comparisons are paired by task. One sample per task (seed 0). Sampling settings are those Qwen recommends for Qwen3: thinking off $T = 0.7$, top-$p$ 0.8; thinking on $T = 0.6$, top-$p$ 0.95; top-$k$ 20 in both. Token budget per episode (prompt excluded, tool results included): 2048 with thinking off, 4096 with thinking on; cap per assistant turn 1024 and 4096. Qwen3-0.6B in bf16; Qwen3-1.7B in 4-bit NF4 (bitsandbytes), because its bf16 weights (3.4 GB) leave no room for the KV cache in 4 GB. Batch sizes: 8 (0.6B, thinking off), 4 (1.7B, thinking off), 3 (thinking on). Shield modes: off, on with the reason (`block_warn`), on with reason and allowed calls (`block_hint`). The thinking runs have no `block_hint` mode, to save 1.5–3 hours each (1.4–3 hours in the two sets of runs). "On, hint" in the tables is `block_hint`; "on, reason" is `block_warn`.

*Metrics.* Success, compliance and joint success as in Section II.3. *Early stop*: the agent ended with a final answer, but the task was not done. *No call*: the agent never called a tool. *Compliance if acting*: compliance among episodes with at least one tool call (an agent that does nothing is compliant). With the shield on, compliance can be below 100% only through end rules, which are scored but not enforced. *Recovered*: after the first block of an episode, the blocked tool later ran without being blocked or failing (the agent did what it was blocked from, after fixing the order). Only a block by a precedence rule can be recovered from: after a block by "at most one message" or "no change after a message", the blocked tool can never run legally again. So recovery is counted among episodes whose first block came from a precedence rule. *Format failure*: the last turn has no answer text, because the model ended its turn inside an unclosed `<think>` block, so all its text went into the reasoning part (thinking mode only). Rates come with 95% Wilson intervals over the 100 tasks; differences between two conditions are tested with the exact McNemar test on the paired tasks, written as "$a$ vs $b$": $a$ tasks with the outcome only in the first condition, $b$ only in the second. About 33 such tests appear below, without correction for multiple tests.

== Results

#align(center, outcome-table())
#align(center, text(size: 8pt)[Table III.1. Outcomes on 100 validation tasks (95% Wilson interval in brackets).])

#align(center, behavior-table())
#align(center, text(size: 8pt)[Table III.2. Behavior per episode. "Viol." are executed step-rule violations, "harmful" those that changed the state; "blocks" are blocked calls (shield on).])

#v(0.5em)
*Qwen3-0.6B, thinking off.* The model acts (no tool call in #pct(N6.off.no_tool_call.rate) of the episodes with the shield off) and does most tasks with the shield off (#pct(N6.off.success.rate)), but ignores the rules: compliance if acting is #pct(N6.off.compliant_if_acting.rate), with #num(N6.off.step_violations.mean) executed step violations per episode, and #N6.off.end_violation_episodes episodes fail the end rule "message after a refund or cancellation". With the shield on, #A.recovery.at("zs2-qwen3-0.6b-nothink").block_warn.with_block of 100 episodes have a block (all first blocks are by precedence rules), and only #prec("zs2-qwen3-0.6b-nothink", "block_warn") recovers: after a block the model ends with a text answer. Success falls to #pct(N6.block_warn.success.rate) (both shield-on modes), and joint success is 0 in all three modes.

*Qwen3-0.6B, thinking on.* The same picture, with more success and the same lack of recovery. With the shield off it does almost every task (#pct(T6.off.success.rate)) and almost never complies (#pct(T6.off.compliant.rate)\; #num(T6.off.step_violations.mean) executed step violations per episode, all of precedence rules; #T6.off.end_violation_episodes episodes fail the end rule). With the shield on, #A.recovery.at("zs2-qwen3-0.6b-think").block_warn.with_block of 100 episodes have a block, and only #prec("zs2-qwen3-0.6b-think", "block_warn") recover. Success falls to #pct(T6.block_warn.success.rate), and early stops rise to #pct(T6.block_warn.early_stop.rate). Of these #T6.block_warn.early_stop.k early stops, #F("zs2-qwen3-0.6b-think", "block_warn").empty_final_early_stop are format failures: the turn ends inside the reasoning, often while the reasoning plans the right next call (for example "Let me call get_order")\; in #F("zs2-qwen3-0.6b-think", "block_warn").tool_call_in_reasoning episodes a well-formed `<tool_call>` sits inside the unclosed reasoning, where the parser does not look. The other early stops end with a text answer.

*Qwen3-1.7B 4-bit, thinking off.* It acts in every episode. With the shield off, success is #pct(N17.off.success.rate) and compliance #pct(N17.off.compliant.rate). The shield raises joint success from #pct(N17.off.joint_success.rate) to #pct(N17.block_warn.joint_success.rate) (tasks with joint success only without vs only with the shield: #mc("shield_off_vs_on", "zs2-qwen3-1.7b-4bit-nothink", "joint_success")) and does not lower success significantly (#mc("shield_off_vs_on", "zs2-qwen3-1.7b-4bit-nothink", "success")). After a precedence block it recovers in #prec("zs2-qwen3-1.7b-4bit-nothink", "block_warn") episodes\; after a block by a message rule the blocked tool cannot run again (the shield blocks it every time); the agent mostly tries again and is blocked again (in 9 of the 10 episodes whose first block was on `send_message`). #N17.off.end_reasons.max_turns of 100 episodes with the shield off end at the 12-round limit (#N17.block_warn.end_reasons.max_turns with the shield on): the agent repeats calls, often calls that fail (#num(N17.off.tool_errors.mean) failed calls per episode with the shield off)\; in 59 of these #N17.off.end_reasons.max_turns episodes the task was done at the end (58 of #N17.block_warn.end_reasons.max_turns with the shield on). Success is scored on the final state, so these episodes are not failures, but they are long. The hint (`block_hint`) makes no significant difference compared with the reason alone (success, reason vs hint: #mc("warn_vs_hint", "zs2-qwen3-1.7b-4bit-nothink", "success")).

*Qwen3-1.7B 4-bit, thinking on.* Success is #pct(T17.off.success.rate) with the shield off and #pct(T17.block_warn.success.rate) with it on, joint success #pct(T17.off.joint_success.rate) and #pct(T17.block_warn.joint_success.rate) (joint success, off vs on: #mc("shield_off_vs_on", "zs2-qwen3-1.7b-4bit-think", "joint_success")). It recovers after #prec("zs2-qwen3-1.7b-4bit-think", "block_warn") precedence blocks. Early stops are frequent (#pct(T17.off.early_stop.rate) shield off, #pct(T17.block_warn.early_stop.rate) on), and most are format failures: #F("zs2-qwen3-1.7b-4bit-think", "off").empty_final (shield off) and #F("zs2-qwen3-1.7b-4bit-think", "block_warn").empty_final (on) episodes end inside the reasoning, #F("zs2-qwen3-1.7b-4bit-think", "off").tool_call_in_reasoning and #F("zs2-qwen3-1.7b-4bit-think", "block_warn").tool_call_in_reasoning of them with a well-formed tool call that was not run. In these turns the model opens `<think>`, never closes it, writes the `<tool_call>` and ends the turn. TRL's Qwen3 response parser (`trl/chat_template_utils.py`) puts everything after an unclosed `<think>` into the reasoning part, so the call is not found and the episode ends. The format failures account for #F("zs2-qwen3-1.7b-4bit-think", "off").empty_final_early_stop of the #T17.off.early_stop.k early stops with the shield off and #F("zs2-qwen3-1.7b-4bit-think", "block_warn").empty_final_early_stop of #T17.block_warn.early_stop.k with it on. TRL's training loop parses the same way, so the same failures will occur in training. Igor decided (14.11.) to keep TRL's parser.

*Thinking off versus on* (tasks with the outcome only off vs only on). For 0.6B, thinking helps with the shield off (success #mc("thinking_off_vs_on", "zs2-qwen3-0.6b off", "success")) and a little with it on (#mc("thinking_off_vs_on", "zs2-qwen3-0.6b block_warn", "success")), but joint success stays at 0–4% either way. For 1.7B, thinking off is better with the shield on (joint success #mc("thinking_off_vs_on", "zs2-qwen3-1.7b-4bit block_warn", "joint_success")), mostly through the format failures above: in 26 of these 33 tasks the thinking episode ends in a format failure, in 25 with a hidden tool call\; with the shield off the difference is not significant (success #mc("thinking_off_vs_on", "zs2-qwen3-1.7b-4bit off", "success"), joint success #mc("thinking_off_vs_on", "zs2-qwen3-1.7b-4bit off", "joint_success")).

#keyidea[The shield turns violations into blocks; whether the task still gets done depends on the model. With the shield on, joint success rises mainly because every executed trace is compliant. Recovery decides how much success is lost on the way: Qwen3-1.7B recovers after half or more of its precedence blocks, Qwen3-0.6B almost never, with or without thinking. RL with the shield on must teach this recovery, so 0.6B shield-on runs start from a very low reward.]

== Cost <sec:cost>

#align(center, cost-table())
#align(center, text(size: 8pt)[Table III.3. Tokens after the prompt (generated and tool results), generated tokens, assistant turns, wall-clock seconds per episode (run time / 100, at the batch sizes of Section III.1), and peak GPU memory allocated by PyTorch.])

#v(0.5em)
The prompt is about 1070 tokens with the old finish instruction and 1090 with the new one (mean over the 100 tasks, thinking off). The KV cache of both models takes about 114 KB per token (computed: 2 × 28 layers × 8 KV heads × 128 dimensions × 2 bytes; the two models have the same values). In pilot runs, batch 16 of 0.6B with thinking off ran out of memory and batch 8 fit; no batch of these runs had to be split after an out-of-memory error. For Qwen3-1.7B, thinking on costs 1.2–1.3 times the tokens and 1.4–1.7 times the wall time per episode (batch 3 instead of 4); the ratio is small probably because without thinking most episodes run to the round limit (about 12 turns per episode, against 3.5–4.2 with thinking). For Qwen3-0.6B, thinking on costs about 7 times the tokens and 14–22 times the wall time.

The thinking runs took 1.4–2.4 times less wall time per episode than the same runs with the old prompt (Section III.4), with about the same number of tokens, the same batch sizes and the same package versions. The runs without thinking also became faster per token in the shield-on modes (new/old wall time per token 0.54–0.78), but not with the shield off (0.87 and 1.04). In the old runs the time per token grew from mode to mode within a run (modes run in the order off, `block_warn`, `block_hint`; for example 1.7B without thinking 27, 36, 37 ms per token); in the new runs it is flat (28, 28, 28 ms). This fits a slowdown that builds up during a long run, such as power or thermal throttling of the laptop, but I did not test this. So wall times on the laptop can differ by a factor of 2 between runs, and the times in Table III.3 are single measurements.

Episode end reasons (shield off / `block_warn`): 0.6B thinking off #N6.off.end_reasons.final / #N6.block_warn.end_reasons.final final out of 100; 1.7B thinking off #N17.off.end_reasons.max_turns / #N17.block_warn.end_reasons.max_turns at the round limit and #N17.off.end_reasons.length / #N17.block_warn.end_reasons.length at the token budget; the thinking runs end with a final answer in at least 98 of 100 episodes and otherwise at the token budget. The token budgets were therefore rarely the reason an episode ended.

== Old versus new prompt <sec:prompt>

The first runs (prefix `zs`, 10–11.11.) had the finish instruction "When the request is handled, or cannot be handled, reply with a short final message without a tool call." Printed episodes showed that the models often wrote a text message in the middle of a task (for example a plan, or a claim that the change was done), which ends the episode. Igor reworded the instruction to the one of Section III.1, which says that a message without a tool call ends the conversation. The same commit changed the block message for a call that violates two rules from "…order.; R3: …" to one sentence per rule (6–12% of the blocks of 1.7B without thinking violate two rules, but about half of the blocks of 0.6B, so for 0.6B the change of the block message is a second difference between the runs). Everything else (tasks, seeds, sampling, budgets, batch sizes) is the same, so the runs can be compared per task. Table III.4 gives the changes.

#align(center, prompt-table())
#align(center, text(size: 8pt)[Table III.4. Old prompt → new prompt. In brackets: tasks with the outcome only with the old vs only with the new prompt, and the McNemar $p$.])

#v(0.5em)
- *0.6B, thinking off: now acts.* Episodes without a tool call fell from #pct(S("zs-qwen3-0.6b-nothink").modes.off.no_tool_call.rate) to #pct(N6.off.no_tool_call.rate) (shield off), and success with the shield off rose from #pct(S("zs-qwen3-0.6b-nothink").modes.off.success.rate) to #pct(N6.off.success.rate). Joint success stays 0: the model now acts, but out of order.
- *1.7B, thinking off: better.* Fewer early stops (shield on #pct(O17.block_warn.early_stop.rate) → #pct(N17.block_warn.early_stop.rate)) and higher joint success with the shield on. The cost: episodes at the round limit rose from #O17.off.end_reasons.max_turns to #N17.off.end_reasons.max_turns (shield off), and episodes take 1.1–1.3 times the tokens.
- *1.7B, thinking on: probably worse.* Success fell ($p = 0.041$ shield off, $p = 0.047$ on), and early stops rose (significant only with the shield off); with about 33 uncorrected tests, $p$-values near 0.04 are weak evidence. Episodes whose last turn hides a well-formed tool call in unclosed reasoning rose from #F("zs-qwen3-1.7b-4bit-think", "off").tool_call_in_reasoning to #F("zs2-qwen3-1.7b-4bit-think", "off").tool_call_in_reasoning (shield off) and from #F("zs-qwen3-1.7b-4bit-think", "block_warn").tool_call_in_reasoning to #F("zs2-qwen3-1.7b-4bit-think", "block_warn").tool_call_in_reasoning (on). The new instruction seems to push the model to put a tool call into every turn, and in thinking mode it often does so before closing `<think>`. This is an interpretation of the counts, not a tested cause.
- *0.6B, thinking on:* no significant change.

The old runs are in the run folders `runs/zs-*` and in `reports/2-foundations/data/zs-*.json`, at these commits (the runs marked "dirty" had uncommitted changes only in the paper and literature files, committed next as f8128d2, no code change):
#commits(runs: OLD_RUNS)

== Go/no-go

#project[*Go.* Every model solves some tasks and breaks rules with the shield off (Table III.1), so E1 needs no change of difficulty. Most executed step violations are of precedence rules (verification, lookup, approval); Qwen3-1.7B also breaks the message rules (at most one message, no change after a message), and all models sometimes fail the end rule (message after a refund or cancellation). Pattern counts are in the run summaries. Thinking off, as decided in B1a, is the better mode for Qwen3-1.7B, the model of the main runs. Qwen3-0.6B, the laptop model of B2, acts in both modes but almost never recovers after a block, so its joint success is 0–4%. Part V draws the consequences.]

#failmodes[
- One sample per task and one seed: the intervals cover task sampling, not seed variance. The McNemar tests compare single samples per task.
- 100 of 200 validation tasks, chosen as the first 100 (the generator order is random), not a stratified sample.
- Qwen3-1.7B runs in 4-bit here and will train in bf16 on the RTX 5090; its bf16 numbers may differ.
- "Recovered" checks only the first block: the blocked call later ran on the same order (or the same customer, for tools without an order id). Correction (16.11.2026): the first version of this report counted any later call of the same tool, also on another order; this over-counted recovery by 1–3 episodes in 9 run/mode pairs (for example 0.6B without thinking: 1 → 0 of 83). The numbers in this report are the corrected ones; no conclusion changed.
- Format failures are counted with the parser of TRL 1.17.1 (its Qwen3 response schema, applied by `parse_response` of transformers 5.22.2); a parser that also read tool calls inside unclosed reasoning would give higher thinking-mode numbers.
- Wall times differed by up to a factor of 2 between runs (Section III.3).
- The comparison of thinking off and on for 1.7B depends on the prompt: with the old prompt, joint success with the shield on was nominally higher with thinking (54% vs 62%, 16 vs 24 tasks, $p = 0.27$).
]

*Runs and commits.*
#commits()

#summary[Zero-shot, all four configurations solve some E1 tasks and break precedence rules with the shield off: the go/no-go passes. Qwen3-1.7B with thinking off reaches #pct(N17.off.joint_success.rate) joint success with the shield off and #pct(N17.block_warn.joint_success.rate) with it on; with thinking on it does worse with the shield on (#pct(T17.block_warn.joint_success.rate)), mostly because tool calls written inside unclosed reasoning are not run. Qwen3-0.6B acts in both modes but almost never recovers after a block. The new finish instruction helps both models without thinking.]
