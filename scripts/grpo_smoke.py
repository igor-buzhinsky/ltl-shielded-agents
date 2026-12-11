"""One GRPO step of Qwen3-0.6B + LoRA with the shielded E1 environment (TASK_3, item 4).

Checks three things B2 needs, on the laptop GPU:

1. that a LoRA training step with TRL's `GRPOTrainer` and `environment_factory` fits in
   4 GB (peak memory is printed);
2. how long the step takes;
3. on a printed rollout, which tokens are trained: the blocked call must have mask 1 and the
   block message mask 0.

To make a block likely, the shield runs in `block_warn` mode and the prompt has no rules, so
the model does not know them. Usage::

    PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True poetry run python scripts/grpo_smoke.py \
        --out runs/grpo-smoke
"""

from __future__ import annotations

import argparse
import json
import time
from pathlib import Path
from typing import Any

import torch
from datasets import Dataset
from peft import LoraConfig
from trl import GRPOConfig, GRPOTrainer

from ltl_shielded_agents.envs.e1 import E1Environment, score_episode
from ltl_shielded_agents.envs.e1_generator import dataset_rows, load_split
from ltl_shielded_agents.evaluate import git_state


class RecordingTrainer(GRPOTrainer):
    """GRPOTrainer that keeps the last generated batch, to print token masks."""

    last_batch: dict[str, Any] | None = None

    def _generate_and_score_completions(self, inputs: Any) -> dict[str, Any]:
        """Runs TRL's method and keeps its output."""
        output = super()._generate_and_score_completions(inputs)
        self.last_batch = output
        return output


def joint_reward(environments: list[E1Environment], **kwargs: Any) -> list[float]:
    """Reward 1 for joint success, else 0 (a placeholder; B2 defines the arm rewards)."""
    return [float(score_episode(env).joint_success) for env in environments]


def pick_rows(n: int) -> list[dict[str, Any]]:
    """Training rows whose goals include a write, without rules in the prompt."""
    tasks = [t for t in load_split("train") if "verify_first" in t["rules"]][:n]
    return dataset_rows(tasks, rules_in_prompt=False)


def print_masked_rollout(trainer: RecordingTrainer, index: int) -> str:
    """Decodes one rollout as segments of equal mask, marked [TRAIN] or [MASKED]."""
    batch = trainer.last_batch
    assert batch is not None
    tok: Any = trainer.processing_class  # a tokenizer here; the stubs allow other classes
    ids = batch["completion_ids"][index].tolist()
    cmask = batch["completion_mask"][index].tolist()
    tmask = batch["tool_mask"][index].tolist()
    segments = []
    current: list[int] = []
    state = None
    for t, c, m in zip(ids, cmask, tmask, strict=True):
        if not c:
            continue
        s = "TRAIN" if m else "MASKED"
        if s != state and current:
            segments.append(f"[{state}] {tok.decode(current)}")
            current = []
        state = s
        current.append(t)
    if current:
        segments.append(f"[{state}] {tok.decode(current)}")
    return "\n".join(segments)


def main() -> int:
    """Runs one step and prints memory, time and a masked rollout."""
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", type=Path, default=Path("runs/grpo-smoke"))
    parser.add_argument("--num-generations", type=int, default=4)
    parser.add_argument("--max-completion-length", type=int, default=1024)
    parser.add_argument("--seed", type=int, default=0)
    parser.add_argument("--thinking", action="store_true")
    parser.add_argument(
        "--dtype", default="bfloat16", help="Weight dtype (TRL's default is float32)."
    )
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)

    rows = pick_rows(args.num_generations // 2 or 1)
    dataset = Dataset.from_list(rows)
    config = GRPOConfig(
        output_dir=str(args.out),
        max_steps=1,
        per_device_train_batch_size=args.num_generations,
        num_generations=args.num_generations,
        max_completion_length=args.max_completion_length,
        max_tool_calling_iterations=8,
        learning_rate=1e-5,
        bf16=True,
        gradient_checkpointing=True,
        use_vllm=False,
        logging_steps=1,
        report_to="none",
        save_strategy="no",
        chat_template_kwargs={"enable_thinking": args.thinking},
        temperature=1.0,
        seed=args.seed,
        # TRL loads a model given by name in float32 unless told otherwise (GRPOTrainer
        # docstring); bf16 weights halve the memory.
        model_init_kwargs={"dtype": args.dtype},
    )
    lora = LoraConfig(r=16, lora_alpha=32, target_modules="all-linear", task_type="CAUSAL_LM")
    trainer = RecordingTrainer(
        model="Qwen/Qwen3-0.6B",
        reward_funcs=joint_reward,  # type: ignore[arg-type]
        args=config,
        train_dataset=dataset,
        peft_config=lora,
        environment_factory=lambda: E1Environment(shield_mode="block_warn"),
    )
    init_mib = torch.cuda.memory_allocated() / 2**20
    print(f"GPU MiB after trainer init: {init_mib:.0f}", flush=True)
    torch.cuda.reset_peak_memory_stats()
    start = time.perf_counter()
    trainer.train()
    seconds = time.perf_counter() - start
    peak_mib = torch.cuda.max_memory_allocated() / 2**20

    batch = trainer.last_batch
    assert batch is not None
    lines = [
        f"step seconds: {seconds:.1f}",
        f"GPU MiB after init: {init_mib:.0f}",
        f"peak GPU MiB: {peak_mib:.0f}",
    ]
    shown = None
    assert trainer.environments is not None
    for i, env in enumerate(trainer.environments):
        stats = env.shield_stats
        lines.append(f"rollout {i}: calls {stats.calls}, blocks {stats.blocks}")
        if stats.blocks and shown is None:
            shown = i
    index = shown if shown is not None else 0
    lines.append(f"--- rollout {index} with masks ---")
    lines.append(print_masked_rollout(trainer, index))
    text = "\n".join(lines)
    print(text)
    (args.out / "smoke.txt").write_text(text)
    meta = {
        "git": git_state(),
        "args": {k: str(v) for k, v in vars(args).items()},
        "seconds": seconds,
        "peak_mib": peak_mib,
        "init_mib": init_mib,
        "log": trainer.state.log_history,
    }
    (args.out / "smoke.json").write_text(json.dumps(meta, indent=2, default=str))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
