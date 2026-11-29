# Task 2: Reading and decisions (block B1a)

Draft by Claude, to be edited by Igor. Context: `docs/PLAN.md`, block B1a, and section 6.2.
Expected size: about 2 days of agent work, laptop only, no cloud spending.

1. Full-text reading of key papers
    * Read the papers that still lack a full or partial reading in `docs/LITERATURE.md`:
      Carr et al. 2023 (verify the gradual-shield-removal numbers), τ²-bench (verify the
      user-simulator error rates per domain, which come from a secondary summary now), AgentSpec,
      Jansen et al. 2020. Ahmed et al. 2023 only at the level needed to decide whether S3 is
      feasible.
    * Finish the partial readings that our claims depend on: ContrAgent (full text, also: are the
      contracts for τ²-bench published?), Alshiekh et al. 2018 (the punishment / no-punishment
      update and what happens when the shield is removed, if reported).
    * Record each reading in `docs/LITERATURE.md` (level, date, claims with section or table
      numbers). Where a reading contradicts the prior-art report, the plan or the paper draft,
      fix them and list the change in the report (item 5).
    * Reading may be done by one subagent per paper that writes notes, as long as numbers that we
      use are checked against the text by the main session.
2. Novelty check
    * Focused search for preprints since 07.11.2026 (and anything missed before) on training LLM
      agents with a shield or runtime monitor active during RL. Record the date and the queries.
      If someone already did it, stop and discuss with Igor before item 3.
3. Code and licenses
    * AgentLTL: is the code and benchmark released, under which license, and can E1 reuse its
      generator or tasks? What would have to change for persistent-state tools (PLAN 2.4)?
    * τ²-bench: license, how the telecom domain and its user simulator run locally, which
      simulator models are supported.
4. Training framework
    * Read TRL's GRPO multi-turn code (`environment_factory`, `rollout_func`) at the latest
      release, in a clone in the scratchpad (do not add ML dependencies to the project yet; that is
      B1b). Answer with file and line references: which tokens are masked from the loss; how tool
      results are inserted; can a wrapper return a shield message instead of a tool result; can a
      blocked call stay in the context as an agent-generated, trained turn; can a per-call penalty
      be added to the reward; does it work with LoRA and co-located vLLM on one GPU, and without
      vLLM (HF `generate`) on the laptop.
    * Same questions briefly for verl, only if TRL fails one of them.
    * Decide TRL vs verl. Also decide the model family (Qwen3 vs newer small models with good tool
      calling; PLAN 2.4) and the TRL version to pin.
5. Report and plan
    * Short Typst report `reports/1-reading-and-decisions/` (following `docs/REPORTS.md`): what the
      readings changed, novelty check, licenses, framework and model decisions with evidence.
      Review it with one subagent before handing it to Igor.
    * Update `docs/PLAN.md` (Status, decision log, B1b if the decisions change it) and
      `docs/paper/main.tex` related work where readings changed a claim.
    * I will review the report before B1b starts.
