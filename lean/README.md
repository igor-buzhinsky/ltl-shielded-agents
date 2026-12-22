# Lean proofs for the past-time LTL shield

Lean 4 definitions and proofs about the runtime shield of this repository
(`src/ltl_shielded_agents/shield/` in the root): the semantics of past-time LTL on finite
traces, and models of the monitor, the shield protocol and the rule patterns, with proofs that
they match the semantics. Differential tests compare the models with the Python code.

* Plan and status: `docs/PLAN.md`.
* Reports (explanations of each step): `reports/`.
* Check all proofs: `scripts/check.sh` (needs [elan](https://github.com/leanprover/elan)).
* Differential tests against the Python code: `scripts/difftest.sh`.
* Rules for agents: `AGENTS.md`.
