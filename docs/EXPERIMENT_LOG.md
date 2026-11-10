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
* Commit: f02d2c2 (clean tree; untracked `.vscode/` only). Config: `scripts/zero_shot_b1b.sh`
  (4 runs: Qwen3-0.6B bf16 and Qwen3-1.7B 4-bit NF4, thinking off and on; validation split,
  first 100 tasks; shield modes off / block_warn, plus block_hint for thinking off).
* Where: laptop (RTX 3050 Ti 4 GB), sequential, `systemd-inhibit --what=sleep`.
* Expected cost / time: EUR 0 / about 4–5 hours (thinking runs dominate). Actual: see below.
* Tracking: run folders `runs/zs-qwen3-*/` (config.json with commit, episodes_<mode>.jsonl,
  summary.json); summaries copied to `reports/foundations/data/`.
* Pilots before the runs (not reported as results): `runs/pilot-06-nothink` (32 tasks),
  `runs/pilot-06-think` (12 tasks), at commits before f02d2c2; they were used only to choose
  batch sizes and token budgets.
