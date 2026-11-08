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
