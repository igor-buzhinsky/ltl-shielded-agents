// Part IV: GRPO smoke step. Included by foundations.typ.
#import "../template.typ": *
#let M(name) = json("data/smoke-" + name + ".json")
#let row(name, label) = {
  let m = M(name)
  (
    label, m.args.dtype, m.args.max_completion_length,
    str(calc.round(m.init_mib)), str(calc.round(m.peak_mib)), str(calc.round(m.seconds, digits: 1)),
    str(m.log.at("tools/call_frequency")), str(calc.round(m.log.at("completions/mean_length"))),
  )
}

== Setup

#motivation B2 trains Qwen3-0.6B with LoRA on the laptop. Before writing the pipeline, we need to know that one GRPO step with TRL's `GRPOTrainer`, our environment and the shield runs at all, fits in 4 GB, and trains the right tokens.

`scripts/grpo_smoke.py` runs one step (`max_steps=1`) of TRL 1.17.1 `GRPOTrainer` with `environment_factory` set to `E1Environment(shield_mode="block_warn")`; HF `generate` (no vLLM); LoRA rank 16, $alpha = 32$, all linear layers; gradient checkpointing; 4 generations of one training task with a `verify_first` rule (the step used one task), *without rules in the prompt*, so that the agent is likely to be blocked. The reward is a placeholder (1 for joint success, else 0); B2 defines the arm rewards. A subclass of the trainer keeps the last generated batch, so the script can print one rollout's tokens with TRL's masks.

== Memory and time

#align(center, table(
  columns: 8, stroke: none, align: (left, left, right, right, right, right, right, right),
  table.hline(),
  [*Thinking*], [*Weights*], [*Budget*], [*MiB after init*], [*Peak MiB*], [*Step s*], [*Calls / rollout*], [*Tokens / rollout*],
  table.hline(stroke: 0.5pt),
  ..row("nothink-fp32", [off]),
  ..row("nothink-bf16", [off]),
  ..row("think", [on]),
  table.hline(),
))
#align(center, text(size: 8pt)[Table IV.1. One GRPO step, 4 rollouts. "Budget" is `max_completion_length`; "tokens" is TRL's mean completion length. Memory is the PyTorch allocation peak.])

#v(0.5em)
- *TRL loads a model given by name in float32* unless `model_init_kwargs` says otherwise (`GRPOTrainer` docstring). Our first smoke step did this. With `{"dtype": "bfloat16"}` the model takes half the memory after init, as Table IV.1 shows.
- *All three steps fit in 4 GB.* The largest peak is the float32 one. With bf16, the thinking step peaks well below 4 GB, but its rollouts were short (about 500 tokens, budget 1536); with the rules in the prompt, zero-shot thinking episodes of 0.6B are about 1000–1500 tokens (Table III.3), and a step with such rollouts was not measured.
- *The steps had zero reward everywhere* (no rollout reached joint success), so the advantage, the loss and the gradient norm were 0. The forward and backward passes still ran, so the memory numbers include them; but a step with a real gradient was not observed.
- *Time.* With thinking on, one step of 4 rollouts took about 100 s. I did not measure how this splits between generation (HF `generate` through the LoRA model, one turn at a time) and the training pass. Without thinking (and with the old finish instruction, Section III.4), the model made no tool call in any rollout, so those steps are short and say little.
- Triton (used by TRL's chunked log-probability kernel) compiles a C helper at the first step and needs the Python headers (`python3-dev`). For the smoke step I unpacked the Ubuntu package into `~/.local/opt` and set `C_INCLUDE_PATH`; Igor has since installed `python3-dev` system-wide on the laptop (15.11.), and the local copy is removed. New machines need `python3-dev` in the bootstrap script (B3).

== Masks on a printed rollout

The script prints the rollout's completion tokens in runs of equal `tool_mask`: `[TRAIN]` for tokens the model generated (mask 1, they get the policy gradient), `[MASKED]` for tokens TRL inserted (mask 0). Excerpt from the thinking step (rollout 0, end of the first turn and the tool results; full text in `data/smoke-think.txt`):

#block(width: 100%, inset: 6pt, fill: greyback, radius: 2pt, text(size: 7.5pt, raw(
  read("data/smoke-think.txt").split("\n").slice(18, 34).join("\n"),
  block: true,
)))

The two `refund_order` calls were proposed before `verify_customer`, so the shield blocked them. They are in the `[TRAIN]` segment: the policy gradient reaches the blocked proposal, as PLAN 2.4 requires (arms A2–A4 can only learn from a block through these tokens). The block messages are in the `[MASKED]` segment: the model is not trained to produce them. Rollouts 1 and 2 of this step also had blocks; the script prints only the first rollout with a block.

The second turn, not shown, is the failure that led to the new finish instruction (Section III.4): the model writes "The customer ID C2578 has been verified. Proceed with the refunds." and stops, without calling `verify_customer` or retrying the refunds.

#failmodes[
- One step, 4 rollouts, one seed: the times are single measurements, and a step's time depends on how long its rollouts are. An earlier thinking step at an uncommitted state, on other rollouts, took 42 s.
- Memory with LoRA on Qwen3-1.7B (bf16 or 4-bit) on the laptop was not measured; B2 does not need it, and the RTX 5090 runs (B3) measure their own.
]

#summary[A GRPO + LoRA step of Qwen3-0.6B with the shielded E1 environment runs with TRL 1.17.1 and fits in 4 GB in bf16 with thinking on, for rollouts of about 500 tokens. The blocked call has mask 1 and the block message mask 0. B2 must load the model in bf16 (TRL's default is float32). One step of 4 short thinking rollouts took about 100 s; B2 rollouts will be longer (Part V).]
