# Experiment log

One entry per run or group of runs, newest at the bottom. Write the entry *before* the run
(goal, config, expected cost) and complete it after (result, actual cost, conclusion).

Template:

```markdown
## YYYY-MM-DD <run name or group>

* Goal: what question this run answers (link to RQ / block in docs/PLAN.md).
* Commit: <hash> (clean tree). Config: <path or command>.
* Where: laptop overnight | rrun <job id>, <GPU>, spot, zone.
* Expected cost / time: EUR x / h hours. Actual: EUR y / h hours.
* Tracking: <W&B run URL>; run folder gs://.../runs/<name>/.
* Result: numbers with seeds / CIs.
* Reviewed by subagent: yes/no, findings.
* Conclusion and next step.
```

## Cloud spend

| Date | Job | Cost (EUR) | Running total |
|---|---|---|---|

(No runs yet.)

## 2026-11-10 B1b zero-shot E1 evaluations (zs-qwen3-*)

* Goal: B1b go/no-go (docs/PLAN.md, B1b): does the zero-shot agent solve some E1 tasks and
  violate some rules without the shield? Also: thinking on vs off for Qwen3-0.6B; memory and
  time per episode with HF `generate` (for B2).
* Commit (planned f02d2c2; actual): 0.6B no-think 0b82739 (clean); 1.7B 4-bit no-think and
  0.6B think 2179517 (dirty: paper/literature files only, no code); 1.7B 4-bit think f8128d2
  (clean). The first 1.7B no-think attempt (batch 6) ran out of GPU memory after 36 episodes
  and was deleted; 2179517 added the half-batch retry, the rerun used batch 4. Config: `scripts/zero_shot_b1b.sh`
  (4 runs: Qwen3-0.6B bf16 and Qwen3-1.7B 4-bit NF4, thinking off and on; validation split,
  first 100 tasks; shield modes off / block_warn, plus block_hint for thinking off).
* Where: laptop (RTX 3050 Ti 4 GB), sequential, `systemd-inhibit --what=sleep`.
* Expected cost / time: EUR 0 / about 4–5 hours (thinking runs dominate). Actual: see below.
* Tracking: run folders `runs/zs-qwen3-*/` (config.json with commit, episodes_<mode>.jsonl,
  summary.json); summaries copied to `reports/foundations/data/`.
* Pilots before the runs (not reported as results): `runs/pilot-06-nothink` (32 tasks),
  `runs/pilot-06-think` (12 tasks), at commits before f02d2c2; they were used only to choose
  batch sizes and token budgets.
* Actual: EUR 0 / about 13 h on the laptop (wall per run: 0.6B no-think 10 min, 1.7B no-think
  2.5 h, 0.6B think 3.9 h, 1.7B think 5.7 h). No out-of-memory batch splits in the runs that
  have the split logic (all but 0.6B no-think, which ran before it).
* Result (100 val tasks, one sample each; success / compliance / joint, shield off -> block_warn):
  0.6B no-think 22/73/0 -> 1/99/0; 0.6B think 95/9/6 -> 16/88/6; 1.7B 4-bit no-think
  66/59/39 -> 55/95/54; 1.7B 4-bit think 78/60/43 -> 63/97/62. Recovery after a precedence block: 0.6B
  0/22 (no think) and 7/86 (think), 1.7B 24/39 (no think) and 17/33 (think). Thinking mode has
  format failures (turn ends inside unclosed <think>): 0.6B 44 of 83 early stops with the shield
  on. Details, tables and CIs: `reports/foundations/` Part III;
  `scripts/zero_shot_analysis.py` (recovery, McNemar tests).
* GRPO smoke steps at f8128d2: `runs/grpo-smoke-{think,nothink-fp32,nothink-bf16}`; thinking
  bf16 103.5 s/step, peak 2250 MiB; masks correct (report Part IV).
* Reviewed by subagent: yes (result review of report, data and analysis script). All table
  numbers recomputed and correct; applied: Typst semicolon bug, thinking-mode format failures
  added, recovery split by rule pattern, step-time estimate corrected (smoke rollouts were
  short), wording of non-significant tests, compliance range, warn vs hint test.
* Conclusion: go (all configurations solve some tasks and break rules). B2 proposals in report
  Part V, for Igor to decide.

## 2026-11-13 B1b zero-shot rerun after the prompt change (zs2-qwen3-*)

* Goal: redo the four zero-shot evaluations of 2026-11-10 with (1) the reworded finish
  instruction ("Every message must contain a tool call until the request is fully handled. A
  message without a tool call ends the conversation, …"; Igor, after the printouts showed text
  replies that ended episodes early) and (2) block messages with one "Rule Rk: …." sentence per
  violated rule (was "…order.; R3: …"). Same tasks, models, sampling and budgets as `zs-*`, so
  the effect of the prompt change can be read off per task.
* Commit: see the run folders (clean tree). Config: `PREFIX=zs2 EXTRA="--battery-pause 50 60"
  scripts/zero_shot_b1b.sh`.
* Where: laptop (RTX 3050 Ti), `systemd-inhibit --what=sleep`; batches wait while the battery is
  below 50% until it is back at 60% (the charger does not keep up with GPU load); pauses are
  excluded from `wall_seconds` and reported as `battery_pause_seconds`.
* Expected cost / time: EUR 0 / about 13 h of GPU time (as the first runs) plus battery pauses.
* Commit: 79799df (clean). Actual: EUR 0 / about 7.0 h GPU time (0.6B no-think 0.2 h, 1.7B
  no-think 2.5 h, 0.6B think 2.6 h, 1.7B think 2.6 h); no battery pauses were needed.
* Result (100 val tasks, one sample each; success / compliance / joint, shield off -> block_warn;
  old prompt `zs` in brackets):
  0.6B no-think 82/12/0 -> 6/93/0 (22/73/0 -> 1/99/0); 1.7B 4-bit no-think 73/54/42 -> 67/97/66
  (66/59/39 -> 55/95/54); 0.6B think 96/5/3 -> 13/88/4 (95/9/6 -> 16/88/6); 1.7B 4-bit think
  65/63/35 -> 50/96/49 (78/60/43 -> 63/97/62). Paired tests and format failures:
  `scripts/zero_shot_analysis.py` (`prompt_old_vs_new`, `format_failures`).
* Findings: 0.6B no-think now acts (no tool call 67 -> 6 episodes, shield off) but breaks rules
  and never recovers from a block (1 of 83). 1.7B no-think: fewer early stops (shield on 15 ->
  4) and higher joint success with the shield on (54 -> 66, 7 vs 19 tasks, p = 0.03), but 83-84
  of 100 episodes now end at the 12-round limit. 1.7B think got worse (success shield off 78 ->
  65, p = 0.04): episodes whose last turn hides a well-formed tool call inside an unclosed
  `<think>` rose from 11 to 32 (off) and 13 to 42 (block_warn); TRL's Qwen3 response parser
  treats everything after an unclosed `<think>` as reasoning, so the call is never run and the
  episode ends. 0.6B think: no significant change.
* Reviewed by subagent: yes (result review before the report update, 14.11.2026).
* Conclusion: the prompt change helps thinking-off models and hurts 1.7B thinking-on through a
  format failure of the parser. Igor (14.11.): report Part III now uses the zs2 runs (with an
  old-vs-new section, III.4); TRL's parser is kept. Part V now proposes 0.6B thinking off for B2.
  Side finding: the thinking runs took 1.4-2.4x less wall time per episode than in `zs` at the
  same token counts; cause unknown.
