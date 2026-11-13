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
