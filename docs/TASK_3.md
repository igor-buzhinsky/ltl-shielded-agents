# Task 3: Shield, E1 environment, zero-shot numbers (block B1b)

Draft by Claude, to be edited by Igor. Context: `docs/PLAN.md` (block B1b, sections 2.1, 2.4,
3.1) and the B1a report `reports/reading-and-decisions/` (approved 10.11.2026), which has the
framework and model decisions and the TRL facts this task builds on (Part IV: file and line
references for TRL v1.17.1). Expected size: about 2–3 days of agent work, laptop only, no cloud
spending.

This task runs in a new session. Read `AGENTS.md`, `docs/PLAN.md` (Status, 2.1, 2.4, 3.1, B1b,
6), the B1a report (Parts IV and V) and the last entries of `docs/EXPERIMENT_LOG.md` first.

1. Dependencies
    * Add the ML dependencies with Poetry: torch (CUDA build that works with the laptop's
      RTX 3050 Ti), transformers ≥ 5.13, `trl==1.17.1` (exact pin), peft, bitsandbytes (for the
      4-bit Qwen3-1.7B), wandb, tensorboard. No vLLM (cloud only, B3). Do not add `ltlf2dfa`
      as a runtime dependency; it is a dev/test dependency (it needs MONA; check how it installs
      and say so in the report if it is a problem).
    * All four checks pass afterwards; `poetry.lock` is committed.
2. Shield library (`src/ltl_shielded_agents/shield/` or similar small modules)
    * Specification format: past-time LTL safety rules over tool-call events (tool name and
      arguments), in a small readable format (Python dataclasses or YAML). Liveness parts
      ("eventually confirm") are only scored at the end of an episode, not enforced.
    * Monitor: the standard dynamic-programming algorithm for past-time LTL, one step per event,
      with the check "would this call violate?" before the call runs. Sound: it blocks every
      violating call, including the same call issued again (PLAN 2.4).
    * Block messages: reason only (arms A2/A3) and reason + allowed next calls (A4). Compute the
      allowed next calls from the monitor (tools whose call would not violate in the current
      state).
    * Wrapper: wraps an environment's tool methods so that a blocked call returns the block
      message instead of running; keeps each method's signature and docstring (TRL builds the
      tool schema from them; check this with TRL's own schema function in a test). Counts blocks
      and executed violations (shield off). `reset` clears the monitor state and the counters.
    * Tests: unit tests on hand-written traces, and property-based tests (hypothesis) that compare
      the monitor with DFAs from `ltlf2dfa` on random traces. Run one review subagent on the
      shield code before committing it.
3. E1 environment
    * Design first, then a check-in with Igor before the bulk of the implementation: a short
      note (in the chat, or a page in the report draft) with the domain, the tools, which tools
      change persistent state, the rule patterns, task and specification generation, and the
      success criterion. Use AgentLTL's constraint patterns (precedence, response, absence,
      bounded counts) as templates; write our own generator (B1a report, Part III). Cite
      AgentLTL; copy code only with its MIT notice.
    * Implementation as a TRL `environment_factory` class: tools are public methods with type
      hints and Google docstrings; state lives on the instance; `reset(**row)` builds the
      episode from a dataset row and clears everything (instances are pooled and reused).
      Outcome check from the final state; compliance check from the full trace (including
      liveness parts).
    * Fixed train / validation / test splits, generated with a fixed seed and saved as data
      files (small, committed) or regenerated deterministically.
    * Harmful executed calls (PLAN 2.4): define which violating calls change persistent state, so
      that RQ2 can count them.
4. Zero-shot evaluation on the laptop
    * An evaluation script that runs a model on a split with the shield off and on and writes
      per-episode records (JSONL) and a summary: task success, violations per episode, joint
      success, blocks per episode, refusal / early-stop rate, episode length. The same rollout
      code that TRL uses (HF `generate` path) or a simple loop that renders the same chat
      template; say which and why.
    * Models: Qwen3-0.6B (bf16, thinking on and off) and Qwen3-1.7B (4-bit). Validation split,
      enough episodes for a rough estimate (state the count and give binomial CIs). Every run
      saves its config and git commit in its run folder; log runs in `docs/EXPERIMENT_LOG.md`
      (cost EUR 0).
    * Go/no-go (PLAN B1b): the zero-shot agent solves some E1 tasks and violates some rules
      without the shield. If success is near zero or violations are absent, adjust task
      difficulty (or report that a larger model is needed) and say what was changed.
    * Also measure what B2 needs: memory and time per episode with HF `generate`, and whether a
      LoRA training step of Qwen3-0.6B fits in 4 GB (one smoke step with TRL's `GRPOTrainer`
      and the environment is enough; it also shows on printed tokens that the block message has
      mask 0 and the blocked call mask 1).
5. Paper, report and plan
    * Paper (`docs/paper/main.tex`): problem formulation section (shielded MDP as a wrapper
      environment, block-and-warn, metrics: success, compliance, joint success, executed
      violations, blocks, refusal rate). Results stay `\todo{}` except zero-shot numbers that
      link to runs.
    * Typst report `reports/foundations/` (following `docs/REPORTS.md`): shield design (with a
      CeTZ figure of the wrapper), E1 environment, zero-shot numbers with run ids and commit, the
      go/no-go result, memory and speed measurements, what B2 needs to change. Review it with
      one result-review subagent (config, metric, seeds, leakage, claim) before handing it over.
    * Update `docs/PLAN.md` (Status, decision log, B2 if the measurements change it).
    * Igor reviews the report before B2 starts.
