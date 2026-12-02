#import "../template.typ": *
#show: report.with(
  title: [Reading and decisions],
  subtitle: [Block B1a: full-text readings, novelty check, code and licenses, training framework and model],
  date: "10.11.2026",
)

#howtoread

This report closes block B1a of `docs/PLAN.md`. It answers four questions: what the full-text readings changed in our claims, whether someone has already done the project, which code and benchmarks we may reuse, and which training framework, version and model family we use in B1b. Part I lists the readings and what they changed. Part II gives the novelty check. Part III gives code and licenses. Part IV goes through TRL's multi-turn GRPO code, with file and line references, and answers the questions of TASK_2, item 4. Part V gives the decisions and what changes in B1b.

Blue boxes give the one idea to remember. Orange boxes give limitations and failure modes. Green boxes say what a finding means for our project. Grey boxes summarize a part. Red boxes flag a risk.

#align(center, table(
  columns: 2, stroke: none, align: left,
  table.hline(),
  [*Question*], [*Where*],
  table.hline(stroke: 0.5pt),
  [What did the full readings change?], [Part I],
  [Has someone already trained an LLM agent with a shield in the loop?], [Part II],
  [Can we reuse AgentLTL, $tau^2$-bench and the ContrAgent contracts?], [Part III],
  [Does TRL do what our arms need (masks, shield message, penalty, LoRA, vLLM)?], [Part IV],
  [Which framework, version and model do we use?], [Part V],
  table.hline(),
))

Sources and reading level. Papers: the levels (full / partial with sections) are those recorded in `docs/LITERATURE.md` on 10.11.2026; each number below names its table or section. Code: I read TRL v1.17.1 (tag commit `44809ba`, 30.10.2026), $tau^2$-bench at commit `033bf08` (v2.0.0, 04.11.2026), the two AgentLTL repositories and the ContrAgent repository, in clones outside the project. I did not run any of this code; statements about memory and speed are marked as untested. Line numbers refer to `trl/trainer/grpo_trainer.py` unless another file is named.

#outline(depth: 2, indent: 1.5em)

// =====================================================================
= What the readings changed

== Readings done in B1a

#motivation The prior-art report of 07.11.2026 took some numbers from search summaries. The project rules allow only numbers from a full or partial reading. B1a read the papers our claims depend on.

#align(center, table(
  columns: (auto, auto, 1fr), stroke: none, align: left,
  table.hline(),
  [*Paper*], [*Level*], [*Main finding for us*],
  table.hline(stroke: 0.5pt),
  [Carr et al. 2023], [partial], [Table 1 confirms the shield-removal numbers: violations during / after learning 1867 / 502 for sudden switch-off and 27 / 5 for smooth switch-off (REINFORCE, 6 grid domains). The smooth arm keeps the shield on part of the time, so its "during" count is partly lower by construction (my inference).],
  [$tau^2$-bench], [partial], [Table 2 confirms the user-simulator error rates (GPT-4.1 as agent and simulator): total / critical errors 16% / 6% in telecom, 40% / 12% in retail, 47% / 13% in airline. The caption says telecom had no critical errors; the table says 6%.],
  [AgentSpec], [partial], [Rules see the current state and action, not the history; trajectory rules are a stated limitation (§6.3). No training.],
  [Jansen et al. 2020], [full], [The $delta$-shield threshold is relative to the best safety probability in the state, not absolute. No shield-removal experiment.],
  [ContrAgent v2], [full], [v2 (07.11.2026) changed the $tau^2$ joint#super[4] table. Claude 3.7's 0% comes almost entirely from one rule (text and tool call in the same turn). Contracts and code are public (Part III).],
  [Alshiekh et al. 2018], [partial], [Both update variants (penalty or executed reward) are argued to need the shield after learning (§5.2); no removal experiment is reported.],
  [Ahmed et al. 2023], [partial], [Pseudo-semantic loss; feasibility for S3 in @sec:s3.],
  table.hline(),
))

All claim changes in the prior-art report are listed in its section "Revisions of 10.11.2026" (commit `06d1201`). The paper draft `docs/paper/main.tex` and `docs/PLAN.md` (sections 2.1, 2.3, 2.4) were corrected in the same commit. In short: the Carr and $tau^2$ numbers are now verified; the ContrAgent table uses v2; the claim "strong agents violate procedures to succeed" is qualified; SiLR and MENTOR are added; the novelty claim is narrowed (Part II).

== Pseudo-semantic loss and the S3 baseline <sec:s3>

#motivation Baseline S3 (RQ6) puts the specification directly into the loss instead of the rollouts. The candidate method is the pseudo-semantic loss of Ahmed, Chang and Van den Broeck (NeurIPS 2023). Before we plan it, we need to know whether it is computable for our trajectories.

*Method* (§3, Eq. 6–8, Alg. 1, App. B). Let $y$ be one sequence sampled from the model and $alpha$ a Boolean constraint compiled into a circuit. The method replaces the model distribution by a fully factorized distribution around $y$: the product of the conditionals $p(tilde(y)_i | y_(-i))$ over positions $i$, where $y_(-i)$ is $y$ without position $i$. Under a factorized distribution, the circuit gives the probability of $alpha$ exactly. The loss is $-log$ of that probability. To get the conditionals, Alg. 1 builds every sequence at Hamming distance 1 from $y$ (sequence length × number of categories sequences) and runs the model on all of them (lines 9–12).

*LLM experiment* (§5). GPT-2, constraint "no word from a banned list", combined with SGEAT fine-tuning (Table 3). App. B says how the vocabulary was made small: the constraint is over 871 possibly-bad tokens plus one catch-all "good" token, and the pseudolikelihood uses only the top-10 good and top-470 toxic candidates, "due to the lack of computational resources". The code is public (github.com/UCLA-StarAI/PseudoSL); I did not read it.

#keyidea[The loss needs one forward pass per (position, candidate value) pair. Over full token vocabularies this is far too expensive for agent trajectories; over a small set of candidate values at a few positions it is cheap.]

#project[My inference: as written, one loss evaluation for a Qwen3 trajectory of $n$ tokens would need about $n × 150"k"$ forward passes, which is infeasible. A restricted version fits our setting: perturb only the positions of tool names in the trajectory, with the $m$ tool names of the environment as candidates ($k$ positions × $m$ sequences, for example $10 × 10$). Our DFA constraints are over tool-call events, so the circuit is over these $k$ variables. The authors' own top-k restriction for GPT-2 (App. B) is a precedent for such a restriction. S3 stays a stretch goal, in this restricted form.]

#refs #link("https://arxiv.org/pdf/2312.03905")[Ahmed et al. 2023]

#summary[The readings confirmed the two numbers that came from summaries (Carr Table 1, $tau^2$ Table 2) and changed four claims (ContrAgent v2 table, Claude 3.7 joint#super[4], Jansen threshold, novelty). All changes are in the prior-art report (commit `06d1201`). S3 is feasible only in a restricted, event-level form.]

// =====================================================================
= Novelty check

== Search and result

#motivation TASK_2 item 2 said: if someone already did the project, stop and discuss with Igor.

*Search* (10.11.2026, web search, six queries recorded in `docs/LITERATURE.md`). Topics: shields or runtime monitors active during RL training of LLM agents; evaluation without the shield; penalties for blocked calls; reward machines for agent post-training.

*Found.*
- *SiLR* (arXiv 2609.04629, 04.09.2026), read in part (abstract, §1, GRPO section, Table 6). An LLM ReAct agent for power-grid recovery is trained with GRPO (Qwen3-8B, LoRA, 9 scenarios, 5 seeds) while a runtime gate rejects actions in the rollouts. Three reward signals are compared; all three arms train with the same gate. Evaluated with the gate removed, recovery is 0.778 for the untrained model, 0.844, 0.733 and 0.667 for the three rewards (Table 6); the authors call the last two "gate-dependent behavior". All arms share a fixed penalty for a rejected step ($-max(0.3, c_"sev")$, where $c_"sev"$ grades the violation; Eq. 4). There is no arm trained without the gate, no sweep of the rejection penalty, no study of the rejection message, and no temporal-logic specification.
- *MENTOR* (arXiv 2610.17039): procedural shield with guidance at inference time; no agent training.
- *ToolSafe* (arXiv 2601.10156): trains the guardrail, not the agent. Clinical-code GRPO with rollout guardrails (arXiv 2607.11954): not read in full.

#keyidea[SiLR is the closest work: it trains with a gate in the rollouts and tests without it. It does not compare training *with and without* the gate, and it varies only the reward signal (its rejection penalty is fixed). Our contribution is that comparison, plus a sweep of the block penalty and the block message, on temporal-logic rules.]

*Outcome.* I stopped and reported SiLR to Igor. Igor approved continuing on 10.11.2026 (decision log in `docs/PLAN.md`). SiLR is cited in the paper draft and the plan, and its Table 6 is an analogue for hypothesis H1.

#failmodes[The search was by web search only. Preprints from the last days may not be indexed yet. The novelty check is repeated before submission (PLAN 2.1).]

#summary[No work found does our comparison; SiLR is close and is cited. Work continued with Igor's approval.]

// =====================================================================
= Code and licenses

== AgentLTL

*What exists.* The repository linked in arXiv v1 no longer exists. Two repositories are public: `AgentLTL/AgentLTL` (MIT, the monitoring library only) and `anonsubmission480/agentltl_procedural_compliance_iclr` (MIT, copyright "Anonymous Authors"). The second one has the benchmark, the data generator (`data_generation/`) and the training script (`training/run_grpo.py`).

*How it trains.* TRL 1.8.0 with the `tools=` argument (`run_grpo.py`, line 963); the tools are stateless arithmetic functions (`benchmark/tools/deterministic.py`). The harness (shield) is not active in training. The pinned versions are torch 2.6.0, transformers 5.13.0, trl 1.8.0, peft 0.19.1. Its trainer patches TRL's `_compute_loss` and `_generate_and_score_completions` and subclasses `GRPOTrainer` for debugging (`run_grpo.py`, from line 612); a faithful A1 baseline has to check these overrides. The library repository `AgentLTL/AgentLTL` has a `persistent_block` mode that never lets a re-issued blocked call through (`src/agentltl/enforcement.py`, line 51).

*What the generator does.* It builds ordering constraints over traces of arithmetic tools on generated graph topologies (`constraints.py`, `generate_training_data.py`).

#project[Reuse for E1. The MIT license allows reuse with the license notice. The generator's tools are stateless, so E1 cannot reuse its tasks unchanged: PLAN 2.4 asks for tools that change a persistent state. What has to change: the tools become methods of an environment object that holds the state (a ledger, an order database) and is reset per episode. TRL's `environment_factory` does this (Part IV). The constraint *patterns* (precedence, response, absence) can be reused as templates for E1 specifications. My recommendation: write our own E1 generator in the same spirit and cite AgentLTL; copy code only if a part saves real work, then with the MIT notice. The anonymous repository may disappear, as the v1 one did.]

== $tau^2$-bench

*License and version.* MIT. The current code is v2.0.0 ("$tau$-bench 2.0", commit `033bf08`, 04.11.2026), Python 3.12 or newer. It now also has multilingual and voice task packs; we use the English text tasks.

*Telecom domain.* 114 base tasks, split into train 74 and test 40 (`data/tau2/domains/telecom/split_tasks.json`; also a "small" split of 20 and the full 2285 generated tasks). The user simulator has its own tools (15 write and 15 read tools), because in telecom the user acts on the phone.

*Running it locally.* All model calls go through litellm. The default agent and user model is `gpt-4.1-2025-04-14` (`src/tau2/config.py`, lines 30–31); `--user-llm` and `--agent-llm` take any litellm model name, and extra arguments are passed through to litellm's `completion` (`src/tau2/utils/llm_utils.py`, line 677). So a local OpenAI-compatible server (for example vLLM) should work as the user simulator; this is my inference from the code, not tested. A gym interface (`src/tau2/gym/`, class `AgentGymEnv`) gives `reset()` and `step(action)` for the agent side, with `user_llm`, `user_llm_args` and a `solo_mode` without a user.

== ContrAgent contracts

The code is public under Apache-2.0 (github.com/SponsioLabs/ContrAgent). The $tau^2$-bench contracts are in `contragent/contracts/benchmark/tau2_bench.yaml`: 110 contracts, of which 74 carry a domain tag (27 retail, 16 airline, 30 telecom, 1 shared); the telecom part of the file has further untagged contracts.

#project[For E2, we can check our telecom specification against these 30 contracts instead of writing it from scratch. Apache-2.0 allows this with attribution.]

#summary[All three code bases are under permissive licenses (MIT, MIT, Apache-2.0). AgentLTL's tasks need persistent-state tools, so E1 gets its own generator in the same spirit. $tau^2$-bench runs with any litellm model as the user simulator. ContrAgent's telecom contracts are a ready cross-check for E2.]

// =====================================================================
= Training framework: TRL's multi-turn GRPO

== How a rollout is built <sec:loop>

#motivation Our arms need four things from the trainer: the shield's message must not be trained, the blocked call must be trained, the reward must see how many calls were blocked, and the tools must keep state within an episode. PLAN 2.1 assumed that TRL gives all four. This section checks the code.

*Environments.* `environment_factory` is a function with no arguments that returns an environment object (docstring, lines 268–282). Every public method other than `reset` and `get_reward` becomes a tool (collected at lines 735–744 and again per batch at 2470–2481); its schema is rendered from the type hints and the docstring when the prompt is tokenized. For each batch, the trainer takes one instance per rollout from a pool, so the instances are reused, and calls `reset(**row)` with the dataset row (lines 2447–2510, `reset` at 2494). If `reset` returns a string, it is appended to the last user message.

*The tool loop* (`_tool_call_loop`, lines 2021–2284).
+ The model generates one assistant turn. If it has tool calls, the turn is appended to the conversation (line 2050).
+ Each call runs the matching method with the parsed arguments (lines 2058–2062). An exception becomes the result `{"error": "<message>"}` (lines 2065–2068).
+ Each result becomes a message `{"role": "tool", "name": ..., "content": str(result)}` (lines 2092–2104; a list result is passed through for images). Its tokens, together with the chat-template tokens around it and the header of the next assistant turn, are computed once (`_get_tool_suffix_ids`, lines 1964–2019) and appended to the token ids. Earlier turns are not re-tokenized.
+ The model generates the next turn from these token ids (line 2206, one sample per rollout).
+ The loop ends at the first assistant turn without a tool call (lines 2269–2273), or at `max_tool_calling_iterations`, or when the total length would exceed `max_completion_length`, which counts model tokens *and* tool results. In the last case the tool results of that step are rolled back (lines 2122–2143): the rollout ends with the agent's call but without the result or block message.

*Masks.* `tool_mask` is 1 for every model-generated token and 0 for every token appended in step 3 (lines 2028, 2234). The loss mask is the completion mask times the tool mask (lines 2613 and 3148). The prompt is never in the loss.

*Advantage.* GRPO gives one advantage per rollout: reward minus the group mean, divided by the group standard deviation (lines 2884–2906). It is broadcast to all tokens of the rollout (line 3181). A comment there says that a subclass may supply per-token advantages instead (lines 3178–3180).

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let seg(x, w, name, body, frame, back) = {
      rect((x, 0), (x + w, 1), name: name, fill: back, stroke: 0.8pt + frame)
      content(name, text(size: 8pt, body))
    }
    seg(0, 2.2, "p", [prompt + tools], greyframe, greyback)
    seg(2.2, 2.6, "a1", [agent: call `refund`], kiframe, kiback)
    seg(4.8, 2.6, "s1", [shield: "blocked, \ verify first"], okframe, okback)
    seg(7.4, 2.6, "a2", [agent: call `verify_id`], kiframe, kiback)
    seg(10.0, 1.6, "t2", [tool result], greyframe, greyback)
    seg(11.6, 1.6, "a3", [agent: ...], kiframe, kiback)
    content((1.1, -0.45), anchor: "north", text(size: 8pt)[not in loss])
    content((3.5, -0.45), anchor: "north", text(size: 8pt, fill: kiframe)[mask 1: trained])
    content((6.1, -0.45), anchor: "north", text(size: 8pt, fill: okframe)[mask 0])
    content((8.7, -0.45), anchor: "north", text(size: 8pt, fill: kiframe)[mask 1])
    content((10.8, -0.45), anchor: "north", text(size: 8pt)[mask 0])
    content((12.4, -0.45), anchor: "north", text(size: 8pt, fill: kiframe)[mask 1])
    line((2.2, 1.4), (13.2, 1.4), mark: (start: ">", end: ">", fill: black, scale: 0.6))
    content((7.7, 1.55), anchor: "south", text(size: 8pt)[completion: one advantage for all trained tokens, from the episode reward])
  }),
  [Token layout of one rollout with a blocked call, as TRL builds it when the shield sits inside the environment's tool methods. Blue: generated by the policy and trained. Green and grey: inserted by the environment, masked.],
)

#keyidea[From reading the code (not run yet): in TRL, a shield is just a tool method that returns a block message instead of running the action. The blocked call stays in the context as a trained agent turn, the message is masked like any tool result, and every trained token was sampled from the current policy. This is the layout PLAN 2.1 assumed.]

== Answers to the questions of TASK_2, item 4

#align(center, table(
  columns: (3.3cm, 1fr, 3.6cm), stroke: none, align: left,
  table.hline(),
  [*Question*], [*Answer*], [*Where*],
  table.hline(stroke: 0.5pt),
  [Which tokens are masked?], [Prompt; every token inserted after a tool call (result, template tokens, next turn header). Optionally whole truncated rollouts (`mask_truncated_completions`).], [2028, 2234, 2604–2613, 3148],
  [How are tool results inserted?], [As a `tool` message with `str(result)`, tokenized once and appended to the token ids.], [2092–2104, 1964–2019],
  [Can a wrapper return a shield message?], [Yes: the method returns any string (or raises, which gives `{"error": ...}`). The trainer cannot tell it from a tool result.], [2058–2068],
  [Can the blocked call stay as a trained agent turn?], [Yes, by default: the assistant turn with the call is kept and has mask 1.], [2050, 2234],
  [Per-call penalty in the reward?], [Yes: reward functions get `environments=`, so they can read a block counter kept by the environment; or the environment defines `get_reward`.], [1666–1667, 735–775],
  [LoRA + co-located vLLM on one GPU?], [Supported in code: `vllm_mode="colocate"` is the default, `vllm_gpu_memory_utilization` defaults to 0.3, sleep mode is available; LoRA adapters are merged before each weight sync. *Not tested by us.*], [`grpo_config.py` 596, 658, 614; `vllm_generation.py` 454–480],
  [Without vLLM (HF `generate`)?], [Yes: `use_vllm=False` is the default and uses `model.generate` (line 1943); in the tool loop each turn is one more `generate` call. *Not tested by us* (speed and 4 GB memory to be measured in B1b/B2).], [`grpo_config.py` 589; 1903–1950, 2206],
  table.hline(),
))

== What TRL does not do, and what we must take care of

#failmodes[
- *No user turns.* The built-in loop alternates only between the agent and tools; it ends when the agent writes a turn without a tool call (lines 2269–2273). For E1 this is fine (tasks are given in the prompt). For $tau^2$-bench, the user simulator has to be either a tool (`send_message_to_user(text)` that steps `AgentGymEnv` and returns the user's reply) or a custom `rollout_func` that returns `env_mask` (lines 2293–2312, 2365–2367). The first keeps TRL's loop but changes how the agent talks to the user; the choice is for B6.
- *Credit is per episode.* A penalty $lambda$ per block lowers the advantage of every trained token of that rollout, not only of the blocked call. This is what PLAN 2.1 assumes. Per-call credit would need a subclass with per-token advantages (lines 3178–3180); not planned.
- *Experimental API.* `environment_factory` and `rollout_func` print a warning that the API may change (lines 656–671). We pin the exact version.
- *Pooled environments.* Instances are reused across batches (line 2447 ff.), so `reset` must clear all state, including the shield's DFA state and the block counter.
- *Schema from signatures.* Tool schemas come from the method's type hints and docstring. A shield wrapper around a method must keep both (for example with `functools.wraps`), or the model sees a wrong schema.
- *Chat templates.* Tool calling works only for known templates; Qwen3 is supported and TRL swaps in a training template that keeps earlier thinking blocks, so that appending turns does not change earlier tokens (line 824; `trl/chat_templates/README.md`).
- *Length budget.* `max_completion_length` counts tool results and block messages too; long block messages (A4 hints) use up budget.
]

#project[TRL passes all questions of TASK_2 item 4, so I did not study verl. The two real limits are the missing user turn (only for E2, with two known workarounds) and per-episode credit (which our design already assumes).]

#refs `trl/trainer/grpo_trainer.py`, `trl/trainer/grpo_config.py`, `trl/generation/vllm_generation.py`, `docs/source/openenv.md`, `docs/source/grpo_trainer.md` ("Agent Training"), all at TRL v1.17.1.

#summary[From reading the code, TRL v1.17.1 builds rollouts as our design needs: shield inside the environment's tool methods, block message masked, blocked call trained, block counter visible to the reward. LoRA with co-located vLLM and the plain HF `generate` path both exist in the code; neither is tested by us yet.]

// =====================================================================
= Decisions and next steps

== Framework and version

*Decision: TRL, pinned to exactly `trl==1.17.1`* (latest release, 30.10.2026), with transformers 5.13 or newer (the new-style response parser; older versions need the extra `jmespath` package), peft, and vLLM only on cloud VMs. No verl.

Reasons: TRL passes all checks of Part IV; our arms need no change to the trainer; AgentLTL (baseline A1) also uses TRL. We do not use AgentLTL's version 1.8.0: its training used only `tools=`, and we need `environment_factory` for persistent state. The exact pin matters because the multi-turn API is marked experimental.

== Model family

*Decision: Qwen3* (0.6B on the laptop, 1.7B for the main E1 runs, 4B for confirmation and E2), as in PLAN 2.4. Thinking mode off by default (`enable_thinking=False`), to be checked in the B1b zero-shot runs.

Reasons, from the TRL code and docs: Qwen3 is listed as tested for agent training (`docs/source/grpo_trainer.md`, "Supported Models") and is used in many TRL examples (as are Qwen2.5 models). It is text-only with standard attention, so HF `generate` on the laptop and vLLM on the cloud take the same path. AgentLTL (Qwen3-4B) and SiLR (Qwen3-8B) use the same family, which keeps comparisons simple. The newer Qwen3.5 small models (0.8B, 2B, 4B) are also supported by TRL, but they load as vision-language models (`Qwen3_5ForConditionalGeneration`) and mix linear-attention and full-attention layers (TRL's tiny-model scripts), which adds risk on the laptop path for no benefit we can name now. Thinking off saves completion budget; whether it costs task success is measured in B1b.

#failmodes[I have no measured comparison of tool-calling quality between Qwen3 and Qwen3.5 at these sizes. If Qwen3-1.7B solves too few E1 tasks zero-shot (the B1b go/no-go), Qwen3.5-2B is the first alternative to test.]

== What changes in the plan

- *B1b:* add the dependencies with the pins above. The shield is written as a wrapper around environment tool methods that keeps their signatures; the environment's `reset` clears the DFA state and counters. Zero-shot runs report thinking on/off for Qwen3-0.6B.
- *B2:* the checks "blocked proposal is trained, shield message is masked" are now known to hold in the code; B2 still verifies them on printed rollouts.
- *B5:* S3 only in the restricted, tool-name form (@sec:s3).
- *B6:* choose between the user-as-tool and `rollout_func` designs; the user simulator needs its own model endpoint (an API model has a cost; a local model needs a second vLLM server or GPU). To be planned with a cost estimate before B6.

#summary[TRL 1.17.1 (exact pin) with Qwen3, thinking off by default; no verl. E1 gets its own generator with persistent-state tools in the spirit of AgentLTL. S3 is feasible only in a restricted form. The user simulator for E2 needs a design and cost decision before B6.]
