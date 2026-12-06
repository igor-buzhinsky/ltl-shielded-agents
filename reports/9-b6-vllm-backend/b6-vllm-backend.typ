#import "../template.typ": *
#show: report.with(
  title: [B6: a vLLM backend for `lsa-eval`],
  subtitle: [About 30 times faster on E2; same outcomes as HF within noise; first-turn behaviour differs, consistent with bf16 numerics; no backend bug indicated],
  date: "06.12.2026",
)

#let D = json("vllm_smoke.json")
#let H = D.hf
#let V = D.vllm
#let G = D.forward_gaps
#let r3(x) = str(calc.round(x, digits: 3))

#howtoread

This short report answers two questions: does the new vLLM generation backend of `lsa-eval` give the same results as our HF loop, and how much cheaper is it? Part I says what was built. Part II compares a vLLM run with the HF run of G1 (report 8) on the same 160 episodes. Part III explains the one difference found, with two diagnostic GPU runs. Part IV says what this means for B6 and asks Igor for two decisions.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part.

Our numbers come from these runs (bucket `gs://lsa-runs-16212e/runs/`): `g1-qwen3-4b` (HF, commit #raw(H.commit.slice(0, 7))), `smoke-vllm-qwen3-4b` (vLLM, commit #raw(V.commit.slice(0, 7))), and the diagnostics `backend-check2-qwen3-4b` (commit `51ec54f`) and `forward-check-qwen3-4b` (commit `c0c7ef4`). A first diagnostic run, `backend-check-qwen3-4b` (commit `0983fd1`), had a bug in its forced token sequences and is not used. `scripts/b6_vllm_summary.py` collects the numbers into `vllm_smoke.json` next to this report. Read in vLLM 0.32.0's source: `vllm/entrypoints/llm.py`, `vllm/sampling_params.py`, `vllm/v1/core/sched/utils.py` (stop tokens), `vllm/v1/worker/gpu/sample/sampler.py`, `vllm/v1/sample/ops/topk_topp_sampler.py` and `vllm/config/lora.py`. No paper was read.

#outline(depth: 2, indent: 1.5em)

= What was built

#motivation G1 took 108 minutes of evaluation for 160 episodes on an A100 80 GB (report 8). Our HF loop (`RolloutRunner`) sends the whole context, about 11k tokens, to HF `generate` in every tool round, and every E2 episode starts with a prompt of about 9.7k tokens. vLLM keeps the keys and values it has already computed (*prefix caching*), so a round only computes the new tokens.

*Design.* `lsa-eval --backend vllm` (`src/ltl_shielded_agents/vllm_rollout.py`). `VllmRunner` is a subclass of `RolloutRunner` that replaces only one method, `generate`: token ids in, new token ids out, cut after the first end-of-turn token and at the turn's token limit. Everything else is inherited unchanged: the prompt tokens, the tokens inserted after tool calls, the parsing of tool calls, the limits and the end reasons (they repeat TRL 1.17.1's tool loop). A test runs the same scripted model output through both runners and gets identical rollouts. `hf` stays the default, so E1 results stay reproducible.

*Settings passed to vLLM:* the same temperature, top-p and top-k, min-p 0 and no repetition penalty (as HF with Qwen3's generation config), the same end-of-turn tokens, one request per episode and turn, with that episode's token limit. LoRA adapters (`--adapter`) go through vLLM's LoRA support instead of a merged copy of the model: nothing large is written, and the adapter is computed apart from the base weights, as PEFT does. Memory: vLLM may use 0.85 of the GPU (`--vllm-gpu-memory`) with sequences up to 16 384 tokens (`--vllm-max-model-len`; prompt at most about 9.7k plus 6 144). For Qwen3-14B in bf16 on an A100 80 GB that leaves about 34 GB of KV cache, about 210k tokens at 160 KiB per token (estimate: 0.85 × 80 GB minus about 30 GB of weights and the activations). A run checks at the start that every prompt plus the episode budget fits.

*One fix on the VM.* The first attempt failed while the engine started: vLLM's default sampler (FlashInfer) compiles a kernel at first use, which needs tools the VM does not have. `scripts/gcp/setup.sh` now sets `VLLM_USE_FLASHINFER_SAMPLER=0`, so vLLM uses its own top-k/top-p code (Triton). A one-off laptop check with the same vLLM version (not committed) showed that this code keeps the same number of tokens as HF's top-k and top-p on synthetic distributions; it checks one code path, not the whole sampler.

#summary[The vLLM backend changes only the generation step of our loop. Code review found no bug; unit tests cover the contract and the switch.]

= The smoke run against HF

*Settings.* Exactly those of G1: Qwen3-4B, the 20 validation tasks × 8 trials, shield off, temperature 0.7, top-p 0.8, top-k 20, 30 rounds, 512 tokens per turn, 6 144 tokens after the prompt, 16 episodes at a time, seed 0. The only change is `--backend vllm`. Each episode's prompt is identical to G1’s prompt for the same episode. The 20 tasks have only #D.distinct_prompts distinct prompts (several tasks share the ticket text), which matters for counting in II.2.

Choice: all 20 tasks, not a few. The first tasks of the split are all 0 of 8 in G1 and the only informative tasks are the last four, so a run on the first few tasks could not show agreement. With vLLM the full set still cost little (below).

== Outcomes and speed

#align(center, table(
  columns: 3, stroke: none, align: (left, right, right),
  table.hline(),
  [*Measure (shield off)*], [*HF (`g1-qwen3-4b`)*], [*vLLM (smoke run)*],
  table.hline(stroke: 0.5pt),
  [Success], [#H.success.k / 160 = #r3(H.success.rate)], [#V.success.k / 160 = #r3(V.success.rate)],
  [Tasks 0 of 8 / 8 of 8 / mixed], [#H.tasks.no_success / #H.tasks.all_success / #H.tasks.mixed], [#V.tasks.no_success / #V.tasks.all_success / #V.tasks.mixed],
  [Successes in the mixed task], [#H.per_task_success.at(16) of 8], [#V.per_task_success.at(16) of 8],
  [End reasons: final / round limit], [#H.end_reasons.final / #H.end_reasons.max_turns], [#V.end_reasons.final / #V.end_reasons.max_turns],
  [Calls per episode (mean)], [#calc.round(H.calls_mean, digits: 1)], [#calc.round(V.calls_mean, digits: 1)],
  [Transfer when gold is no transfer], [#calc.round(H.transfer_without_gold_transfer.rate * 100, digits: 1)%], [#calc.round(V.transfer_without_gold_transfer.rate * 100, digits: 1)%],
  [Episodes breaking a step rule], [#H.with_step_violation.k], [#V.with_step_violation.k],
  [Evaluation time], [#H.eval_wall_seconds s], [#V.eval_wall_seconds s],
  [Time per batch of 16], [#calc.min(..H.batch_seconds)–#calc.max(..H.batch_seconds) s], [#calc.min(..V.batch_seconds)–#calc.max(..V.batch_seconds) s],
  table.hline(),
))

The same 17 tasks have 0 of 8, the same 2 tasks have 8 of 8, and the same task is mixed. Success shows no detectable difference (Fisher's exact test on 21 vs 19 of 160: p = 0.87); the gap of two episodes is the one mixed task, 5 of 8 vs 3 of 8 (p = 0.62). G1’s verdict holds on the vLLM run too: success #r3(V.success.rate) < 0.15 and 5% mixed tasks < 30%.

Evaluation is #D.speedup_eval times faster. The batch times cover generation and tools only (6 419 of 6 474.5 s for HF, 161 of 217.7 s for vLLM; the rest is environment setup and scoring); generation alone is about 40 times faster. The whole vLLM job took 672 s, of which 204 s installing the environment, 218 s evaluating, and about 4 minutes downloading the model, starting the engine and uploading the results (job log in the run folder). vLLM's memory use is not recorded: it sits in vLLM's engine process.

== Where the runs differ

The first tool call differs. Per distinct prompt (counts over the episodes that share it):

#align(center, table(
  columns: 3, stroke: none, align: (left, left, left),
  table.hline(),
  [*Prompt (episodes)*], [*HF: first call*], [*vLLM: first call*],
  table.hline(stroke: 0.5pt),
  [mms, 7 tasks (56)], [`can_send_mms` 56], [`can_send_mms` 36, `check_network_status` 13, `check_apn_settings` 4, `check_status_bar` 3],
  [service, 4 tasks (32)], [`check_status_bar` 32], [`check_status_bar` 22, `get_customer_by_phone` 10],
  table.hline(),
))

Both shifts are beyond sampling noise (Fisher's exact test: mms p ≈ 2·10#super[−7], service p ≈ 0.001). The other three prompts (72 episodes) show no significant shift (p = 0.33 and 0.72 for the two with two first calls; the third is `can_send_mms` 16 of 16 in both). #V.episodes_using_account_tools of 160 vLLM episodes call an account tool against #H.episodes_using_account_tools in HF (Fisher p = 0.002); 10 of them start with a customer lookup and 7 call an account tool later, so later turns differ too. This does not change success: the 4 vLLM episodes with an account call that succeed are in the two transfer tasks, which are 8 of 8 in both runs, and the account-write tasks stay at 0. Tool errors are #H.tool_errors (HF, mostly the invented `check_data_usage`) against #V.tool_errors; malformed turns #H.malformed_turns against #V.malformed_turns.

#summary[On the same tasks and settings, vLLM gives the same outcomes as HF within noise, about 30 times faster. The first tool call differs on two of five prompts, more than sampling noise allows. Part III finds out why.]

= Why the first call differs

== Method

Two diagnostic runs on the two prompts that differ (module `backend_check.py`). Run 1 used tasks 0 and 1 (both with the mms prompt) and tasks 16 and 18 (both with the service prompt); run 2 used tasks 0 and 16:

+ The probability of each next token at the point where the first tool name starts (after `<tool_call>`, a newline and `{"name": "`), from each backend's forward pass on one sequence; and 64 sampled first turns per backend and task through our own `generate` methods, in batches of 16 copies of the prompt.
+ The same next-token probabilities under six forward-pass variants: HF and vLLM, each in bf16 (as in the runs) and in fp32 (32-bit floats, as a reference), plus bf16 with other code paths (HF's plain "eager" attention; vLLM in eager mode, without torch.compile and CUDA graphs).

== Results

The first-token choice reduces to two tokens per prompt: `can` vs `check` (mms prompt) and `check` vs `get` (service prompt). The table gives the log-odds between them (the logit difference; larger means the first token is more likely), and the probability that sampling with temperature 0.7, top-k 20 and top-p 0.8 picks the second token:

#align(center, table(
  columns: 5, stroke: none, align: (left, right, right, right, right),
  table.hline(),
  [*Forward pass*], [*mms: log-odds*], [*P(`check`)*], [*service: log-odds*], [*P(`get`)*],
  table.hline(stroke: 0.5pt),
  [HF fp32 (reference)], [#G.at("hf-fp32-sdpa").task0_can_minus_check], [#G.at("hf-fp32-sdpa").task0_p_check], [#G.at("hf-fp32-sdpa").task16_check_minus_get], [#G.at("hf-fp32-sdpa").task16_p_get],
  [vLLM fp32 (reference)], [#G.at("vllm-fp32").task0_can_minus_check], [#G.at("vllm-fp32").task0_p_check], [#G.at("vllm-fp32").task16_check_minus_get], [#G.at("vllm-fp32").task16_p_get],
  [HF bf16 (G1’s setting)], [#G.at("hf-bf16-sdpa").task0_can_minus_check], [#G.at("hf-bf16-sdpa").task0_p_check], [#G.at("hf-bf16-sdpa").task16_check_minus_get], [#G.at("hf-bf16-sdpa").task16_p_get],
  [HF bf16, eager attention], [#G.at("hf-bf16-eager").task0_can_minus_check], [#G.at("hf-bf16-eager").task0_p_check], [#G.at("hf-bf16-eager").task16_check_minus_get], [#G.at("hf-bf16-eager").task16_p_get],
  [vLLM bf16 (smoke run's setting)], [#G.at("vllm-bf16").task0_can_minus_check], [#G.at("vllm-bf16").task0_p_check], [#G.at("vllm-bf16").task16_check_minus_get], [#G.at("vllm-bf16").task16_p_get],
  [vLLM bf16, eager (no torch.compile)], [#G.at("vllm-bf16-eager").task0_can_minus_check], [#G.at("vllm-bf16-eager").task0_p_check], [#G.at("vllm-bf16-eager").task16_check_minus_get], [#G.at("vllm-bf16-eager").task16_p_get],
  table.hline(),
))

- *The two fp32 passes agree* (log-odds within 0.08). This indicates that the model, the weights, the tokens and the prompt are the same in both backends; the difference is consistent with bf16 forward-pass error.
- *All four bf16 variants are off*, by 0.3 to 1.5 nats of log-odds from the fp32 values, in both directions. HF's default and vLLM's default err in opposite directions, so their errors add up to the gap between them (1.25 and 1.0). HF's own two attention codes differ from each other as much as HF differs from vLLM. All bf16 log-odds are multiples of 0.25: the output logits are rounded to bf16, which alone accounts for up to about 0.25 (and for the exact ties, 0.0), but not for the larger errors.
- *Top-p turns small errors into large differences.* With top-p 0.8 a token is dropped when the more likely token alone has at least 80% after temperature. A shift of about 0.5 nats can move a prompt from "always A" to "B in 30–40% of episodes".
- *Neither bf16 backend matches the reference on both prompts in behaviour.* On the mms prompt, fp32 says "always `can_send_mms`", as HF does. On the service prompt, fp32 gives `get_customer_by_phone` about 25% of the time; vLLM's runs gave 27% (34 of 128 in the diagnostic, 10 of 32 in the smoke run), and HF gave 0%. So HF's "never looks up the customer" in report 8 is partly an artifact of HF's bf16 numerics.
- *Samples against predictions.* On the mms prompt, vLLM's samples match its own prediction (87 of 128 `can_send_mms` vs 0.67 predicted). On the service prompt they do not (`get` 34 of 128 = 0.27 vs 0.41 predicted from vLLM's single-sequence forward pass, binomial p ≈ 0.001). Something on vLLM's sampling path (batching, reading the prefix cache, or the sampler) differs from its single-sequence pass; which one was not tested. The prediction itself did not read the prefix cache: vLLM skips the cache for requests that ask for prompt log-probabilities (`vllm/sampling_params.py`).

#keyidea[No bug in either backend is indicated: in fp32 the two backends agree. At a context of about 10k tokens, bf16 rounding moves the decisive logits by up to about a nat, and top-p 0.8 turns such shifts into different behaviour. Different bf16 code (HF vs vLLM, attention kernels, batching) therefore gives measurably different first moves, while the outcomes stay the same within noise here.]

#failmodes[
- Only two of the five prompts and only the first turn were examined. Later turns differ too (7 of the 17 vLLM episodes with an account call start with phone tools), and they were not examined.
- vLLM's sampling path (batches of 16, prefix-cache hits, compiled kernels) was checked only through its samples, not through its logits; the prefix cache was not tested.
- The KV cache precision was not varied on its own (bf16 in both backends; the fp32 variants change it together with everything else).
- One model (Qwen3-4B), one sampling setting. Lower top-p or temperature would make the effect stronger or weaker.
]

#summary[The behavioural difference is consistent with bf16 forward-pass error amplified by top-p 0.8. fp32 agrees across backends. In sampling probability each bf16 backend is closer to the fp32 reference on one prompt (HF on mms, vLLM on service); in log-odds HF is slightly closer on both.]

= What this means for B6

#project[
- *Use vLLM for all B6 evaluations, and never compare an HF number with a vLLM number as if they came from the same evaluator.* Outcome rates agree within noise here, but behavioural rates (first calls, account-tool use, perhaps rule violations) depend on the backend. Every result table names its backend; E1 results stay on HF.
- *Report 8 now has a dated note (II.2):* "only 3 of 160 episodes call an account tool" holds for HF; vLLM gives 17 of 160 on the same tasks. The G1 verdict and the main reading (no success in a task that needs an account write) do not change.
- *Cost.* At this speed the Qwen3-14B probe (160 episodes) should take minutes of evaluation, not hours; my estimate is well below \$5. G2's data collection and the final evaluations become cheap too.
]

*Decisions for Igor:*
+ *Backend of the training rollouts.* If GRPO generates rollouts with HF (TRL's default) but the final evaluation uses vLLM, the trained policy is scored under slightly different numerics than it was trained on. I propose vLLM for both (TRL's colocated vLLM mode, used in B3 and B4), so that training rollouts and evaluation come from the same backend. The trainer's own log-probabilities (HF, bf16) still differ from vLLM's; TRL's importance-sampling correction handles that, as in B4. The colocated engine's settings (memory share, maximum length) also differ from the evaluation's. Alternative: HF for both, which keeps one numeric path but makes evaluation about 30 times slower.
+ *Keep bf16.* An fp32 evaluation would match the reference, but Qwen3-14B in fp32 has about 59 GB of weights, which leaves almost no KV cache on an A100 80 GB, and it is slower (not measured). I propose bf16 with the backend fixed (item 1) and the effect named as a limitation; where a behavioural rate decides something, an fp32 check on a subset of prompts is cheap.

*Cost of this session's GPU work:* five jobs (a failed first attempt, the smoke run, three diagnostics), #D.a100_hours A100-hours of job time ≈ \$3.70 at the reference price \$3.065 per hour (PLAN 3.3); job time only, from the first to the last stamp of each job log, so the billed time is somewhat higher.

*Next:* the zero-shot Qwen3-14B probe on validation with the vLLM backend (report 8, Part III, option 1), in a separate session.
