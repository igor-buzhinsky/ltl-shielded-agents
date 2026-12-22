"""GRPO + LoRA training on E1 or E2 with the shield in the loop (docs/PLAN.md, B2 and B6).

The trainer is TRL's `GRPOTrainer` with `environment_factory` set to the shielded environment:
E1, or E2 (τ²-bench telecom, `--env e2`, training split of `data/e2/splits.json`). The
shield sits inside the environment's tool methods, so a blocked call stays in
the agent's turn (trained, mask 1) and the block message is a tool result (not trained,
mask 0). The arm (`arms.py`) sets the shield mode and the reward.

E2 builds each prompt as the evaluation does (`evaluate.task_prompt`, rules in the system
prompt); the trainer checks on every step that TRL's prompt tokens equal those of
`rollout.ChatFormat`, so training and evaluation see the same prompt. An E2 episode that ends at
the round or token limit is not a success (as in the evaluation). `--init-adapter` starts from a
trained LoRA adapter (for example the G2 SFT adapter) and trains it further; it is not merged.

Run folder `runs/<run_name>/`:

* `config.json`: full configuration, arm settings, git commit and dirty flag, versions;
  `resume_<k>.json` for the k-th restart;
* `checkpoint-<step>/`: TRL/transformers checkpoints (LoRA adapter, optimizer, scheduler,
  RNG states, trainer state), saved every `checkpoint_minutes` and at the end;
* `episodes_train.jsonl`: one record per training episode (step, task, reward, scores, end
  reason), for RQ2 counts such as executed violations during training;
* `texts_train.txt`: the full token text of every training episode (`rollout_text`), never
  committed;
* `tb/`: TensorBoard files (also W&B if `report_to` has `wandb`);
* `done.json`: written when the run has reached `max_steps`; a later start with the same
  budget then does nothing.

A run with an existing checkpoint in its folder continues from the latest complete one (same
step counter, optimizer and RNG state); partial checkpoints from a process killed while saving
are renamed to `incomplete-checkpoint-<step>`. A run stops after a step, with a checkpoint,
when it gets SIGTERM or when the next step might not end before `stop_at`.
Run `poetry run lsa-train --help` for the options.
"""

from __future__ import annotations

import argparse
import dataclasses
import gc
import hashlib
import json
import os
import platform
import re
import secrets
import signal
import time
from collections import deque
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Any

import torch
import transformers
import trl
from datasets import Dataset
from peft import LoraConfig, PeftModel
from transformers import AutoTokenizer, TrainerCallback, set_seed
from trl import GRPOConfig, GRPOTrainer
from trl.trainer.utils import create_model_from_path

from ltl_shielded_agents.arms import (
    ARMS,
    ArmSettings,
    arm_settings,
    episode_reward,
    shield_mode_at,
)
from ltl_shielded_agents.envs.e1 import E1Environment, EpisodeScore, score_episode
from ltl_shielded_agents.envs.e1_generator import dataset_rows, load_split
from ltl_shielded_agents.envs.e2_splits import load_splits
from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment
from ltl_shielded_agents.envs.e2_telecom import dataset_rows as e2_dataset_rows
from ltl_shielded_agents.envs.e2_telecom import score_episode as score_e2
from ltl_shielded_agents.evaluate import git_state, task_prompt
from ltl_shielded_agents.rollout import ChatFormat, Rollout, rollout_text
from ltl_shielded_agents.shield.wrapper import tool_methods
from ltl_shielded_agents.window import (
    DONE_FILE,
    adapter_folder,
    is_done,
    last_complete_checkpoint,
    next_clock_time,
    parse_clock,
    set_aside_incomplete,
)
from ltl_shielded_agents.zero_advantage import SkipZeroAdvantage


@dataclass
class TrainConfig:
    """Settings of one training run.

    :ivar run_name: Name of the run; the run folder is `<runs_root>/<run_name>`.
    :ivar runs_root: Parent folder of run folders.
    :ivar model: Hugging Face model id of the policy (the base model if `init_adapter` is set).
    :ivar env: Environment: `e1` (synthetic) or `e2` (τ²-bench telecom, No-User mode).
    :ivar init_adapter: Start from this LoRA adapter (a folder with `adapter_config.json`, or a
        finished run folder for its last checkpoint) and train it further; empty: a new adapter.
        `lora_r` and `lora_alpha` must then match the adapter's.
    :ivar arm: Training arm, one of `arms.ARMS`.
    :ivar block_penalty: Reward penalty lambda per blocked call (A3-A5) and per rule-breaking
        call that was not blocked, executed or failed (A5 after `anneal_step`, A6).
    :ivar compliance_weight: Reward weight of compliance (A1).
    :ivar anneal_step: Step from which the shield is off (A5).
    :ivar rules_in_prompt: List the task's rules in the system prompt.
    :ivar enable_thinking: Qwen3 thinking mode.
    :ivar seed: Random seed (data order, sampling, LoRA init).
    :ivar max_steps: Number of optimizer steps.
    :ivar num_generations: GRPO group size (rollouts per task).
    :ivar tasks_per_step: Tasks per optimizer step; all their rollouts are generated together.
    :ivar micro_batch: Rollouts per forward/backward pass (gradient accumulation covers the
        rest of the step).
    :ivar learning_rate: Constant learning rate of the LoRA parameters.
    :ivar lora_r: LoRA rank.
    :ivar lora_alpha: LoRA alpha.
    :ivar max_completion_length: Token budget of an episode after the prompt (generated and
        inserted), as in the B1b evaluations.
    :ivar max_tool_rounds: Maximum number of tool rounds (TRL's `max_tool_calling_iterations`).
    :ivar max_new_tokens_per_turn: Cap for one assistant turn. TRL's default is the whole
        `max_completion_length`, and since a batch is padded to its longest row, one runaway
        turn then grows the KV cache of all rollouts (OOM on the laptop, 16.11.2026).
    :ivar temperature: Sampling temperature (the B1b evaluations used 0.7, top-p 0.8, top-k 20).
    :ivar top_p: Nucleus sampling parameter.
    :ivar top_k: Top-k sampling parameter.
    :ivar use_vllm: Generate with vLLM in the training process (TRL's colocate mode) instead of
        HF `generate`. TRL then also corrects the loss for the small difference between vLLM's
        and the trained model's token probabilities (importance sampling, its default).
    :ivar vllm_gpu_memory: Share of the GPU memory that vLLM reserves (weights and KV cache).
    :ivar vllm_max_model_length: Longest prompt plus episode vLLM must hold (0: the model's
        maximum, 40960 for Qwen3, whose KV cache may not fit in `vllm_gpu_memory`).
    :ivar checkpoint_minutes: Save a checkpoint when this much time passed since the last one
        (0: after every step).
    :ivar stop_after_minutes: Save and stop after this much training time in this process
        (0: no limit); for fixed time windows.
    :ivar stop_at: Local clock time `HH:MM` (empty: none): save and stop before the next step
        that might not end by then (a hard stop at a fixed clock time).
    :ivar report_to: Trackers: `tensorboard`, `wandb`, or both, comma-separated.
    :ivar skip_zero_advantage: Leave rollouts with advantage 0 out of the training pass
        (`zero_advantage.SkipZeroAdvantage`; the same loss and gradients, less time).
    :ivar dry_run: Print the configuration and exit.
    """

    run_name: str = "debug"
    runs_root: Path = Path("runs")
    model: str = "Qwen/Qwen3-0.6B"
    env: str = "e1"
    init_adapter: str = ""
    arm: str = "A0"
    block_penalty: float = 0.0
    compliance_weight: float = 1.0
    anneal_step: int = 0
    rules_in_prompt: bool = True
    enable_thinking: bool = False
    seed: int = 0
    max_steps: int = 100
    num_generations: int = 8
    tasks_per_step: int = 2
    micro_batch: int = 8
    learning_rate: float = 2e-5
    lora_r: int = 16
    lora_alpha: int = 32
    max_completion_length: int = 2048
    max_tool_rounds: int = 12
    max_new_tokens_per_turn: int = 512
    temperature: float = 0.7
    top_p: float = 0.8
    top_k: int = 20
    use_vllm: bool = False
    vllm_gpu_memory: float = 0.35
    vllm_max_model_length: int = 8192
    checkpoint_minutes: float = 15.0
    stop_after_minutes: float = 0.0
    stop_at: str = ""
    report_to: str = "tensorboard"
    skip_zero_advantage: bool = True
    dry_run: bool = False

    @property
    def run_dir(self) -> Path:
        """The run folder."""
        return self.runs_root / self.run_name


# Fields that may change when a run is resumed: they control the process, not the training.
RESUMABLE_FIELDS = (
    "max_steps",
    "checkpoint_minutes",
    "stop_after_minutes",
    "stop_at",
    "vllm_gpu_memory",
    "report_to",
    "skip_zero_advantage",
    "dry_run",
)


def settings_of(config: TrainConfig) -> ArmSettings:
    """The arm settings of a configuration (see `arms.arm_settings`)."""
    return arm_settings(
        config.arm, config.block_penalty, config.compliance_weight, config.anneal_step
    )


def end_reason(
    messages: list[dict[str, Any]], last_token: int | None, eos_ids: set[int], max_rounds: int
) -> str:
    """Why a TRL multi-turn rollout ended (same labels as `rollout.Rollout.end_reason`).

    TRL's loop stops at a turn without a tool call (`final`), after `max_rounds` tool rounds
    (`max_turns`), or when the token budget is used up (`length`). The last two can both end
    with an assistant turn that has tool calls, and they differ in whether these calls ran:

    * `max_turns`: the calls of the last turn were not run.
    * `length`: the calls of the last turn were run, and TRL then dropped their results because
      they did not fit into the budget. The calls went through the shield and the tools: they
      count in the shield's counters and in the scores, but the messages and the text log end
      with the calls. (`length` is also the label of a turn that was cut before its end; such a turn
      has no call that ran.)

    :param messages: The rollout's messages after the prompt (TRL's `completions[i]`).
    :param last_token: The last completion token (`None` if the completion is empty).
    :param eos_ids: End-of-turn token ids.
    :param max_rounds: TRL's `max_tool_calling_iterations`.
    :returns: `final`, `max_turns` or `length`.
    """
    if not messages or messages[-1].get("role") != "assistant":
        return "length"  # the turn after a tool result was cut to nothing
    rounds = sum(
        1
        for m, nxt in zip(messages, messages[1:], strict=False)
        if m.get("role") == "assistant" and nxt.get("role") == "tool"
    )
    if messages[-1].get("tool_calls"):
        return "max_turns" if rounds >= max_rounds else "length"
    return "final" if last_token in eos_ids else "length"


def score_any(env: Any, reason: str) -> EpisodeScore:
    """Scores a finished episode of E1 or E2.

    :param env: The episode's environment.
    :param reason: The episode's end reason (`end_reason`).
    :returns: The score. In E2 an episode that did not end with a final turn is not a
        success, as in τ²-bench and in our evaluation (`evaluate.episode_record`).
    """
    if isinstance(env, E2TelecomEnvironment):
        return score_e2(env, truncated=reason != "final")
    return score_episode(env)


def rule_calls(env: Any) -> list[dict[str, Any]]:
    """The calls of an episode that broke a step rule, one entry per rule and call.

    The episode record keeps only counts otherwise; with the shield off (A0) no block message
    names the rule, so this is the only record of which rules the executed calls broke.

    :param env: The episode's environment (E1 or E2, with a shield).
    :returns: Dicts with `rule` (rule id), `blocked` and `failed` (the call ran and raised an
        error).
    """
    return [
        {"rule": rid, "blocked": rec.blocked, "failed": rec.failed}
        for rec in env.shield.records
        for rid in rec.violated
    ]


class EpisodeLog:
    """Scores the episodes of a batch, gives TRL their rewards, and writes them to the run folder.

    TRL calls `reward` (as a reward function) inside `_generate_and_score_completions`;
    `ShieldedGRPOTrainer` calls `write` after that method returns, when the token tensors of
    the same batch are available.

    :param settings: The arm.
    :param run_dir: The run folder.
    :param max_rounds: TRL's `max_tool_calling_iterations`.
    :param attempt: 0 for a fresh run, k for its k-th resume (steps after the last checkpoint
        are run again, so their episodes appear once per attempt).
    """

    __name__ = "episode_reward"  # TRL names reward functions by `__name__` in the logs

    def __init__(
        self, settings: ArmSettings, run_dir: Path, max_rounds: int, attempt: int = 0
    ) -> None:
        self.settings = settings
        self.attempt = attempt
        self.run_dir = run_dir
        self.max_rounds = max_rounds
        self.eos_ids: set[int] = set()
        self.pending: list[dict[str, Any]] = []

    def __call__(
        self,
        environments: list[Any],
        completions: list[list[dict[str, Any]]],
        completion_ids: list[list[int]],
        task_id: list[str],
        trainer_state: Any,
        log_metric: Any,
        **kwargs: Any,
    ) -> list[float]:
        """Reward function in TRL's signature: one reward per rollout.

        Also logs per-batch rates (success, compliance, blocks, executed violations, end
        reasons) through TRL's `log_metric`. TRL runs the tools before it checks the token
        budget, so an episode that ends with `length` may include calls whose results were
        dropped; they changed the environment and count in the scores.

        :param environments: One environment per rollout, after the episode.
        :param completions: The rollouts' messages after the prompt.
        :param completion_ids: The rollouts' completion token ids (without padding).
        :param task_id: Dataset column `task_id`, one per rollout.
        :param trainer_state: TRL's trainer state (its `global_step` is the finished steps).
        :param log_metric: TRL's callback for scalar metrics.
        :param kwargs: Other columns and TRL arguments (ignored).
        :returns: The rewards.
        """
        records = []
        for env, messages, ids, tid in zip(
            environments, completions, completion_ids, task_id, strict=True
        ):
            reason = end_reason(messages, ids[-1] if ids else None, self.eos_ids, self.max_rounds)
            score = score_any(env, reason)
            record: dict[str, Any] = {
                "step": trainer_state.global_step,
                "attempt": self.attempt,
                "task_id": tid,
                "shield_mode": env.shield_mode,
                "reward": episode_reward(self.settings, score),
                "end_reason": reason,
                "completion_tokens": len(ids),
                **dataclasses.asdict(score),
                "rule_calls": rule_calls(env),
            }
            records.append(record)
        n = len(records)

        def rate(key: str, value: Any = True) -> float:
            return sum(r[key] == value for r in records) / n

        def mean(key: str) -> float:
            return sum(r[key] for r in records) / n

        for key in ("success", "compliant", "joint_success"):
            log_metric(f"episodes/{key}", rate(key))
        for key in ("blocks", "step_violations", "harmful_executed", "calls"):
            log_metric(f"episodes/{key}", mean(key))
        for reason in ("final", "max_turns", "length"):
            log_metric(f"episodes/end_{reason}", rate("end_reason", reason))
        log_metric("episodes/shield_on", 1 - rate("shield_mode", "off"))
        self.pending = records
        return [r["reward"] for r in records]

    def write(self, tokenizer: Any, batch: dict[str, Any]) -> None:
        """Appends the pending episodes to `episodes_train.jsonl` and `texts_train.txt`.

        Each record gets the rollout's GRPO advantage (`advantage`) from the batch.

        :param tokenizer: The policy's tokenizer.
        :param batch: Output of TRL's `_generate_and_score_completions` for the same batch.
        """
        records, self.pending = self.pending, []
        if not records:
            return
        advantages = batch.get("advantages")
        if advantages is not None and advantages.dim() == 1:  # TRL's group advantage
            for r, a in zip(records, advantages.tolist(), strict=True):
                r["advantage"] = a
        with open(self.run_dir / "episodes_train.jsonl", "a", encoding="utf-8") as f:
            for r in records:
                f.write(json.dumps(r) + "\n")
        with open(self.run_dir / "texts_train.txt", "a", encoding="utf-8") as f:
            for i, r in enumerate(records):
                p_keep = batch["prompt_mask"][i].bool()
                c_keep = batch["completion_mask"][i].bool()
                rollout = Rollout(
                    prompt_ids=batch["prompt_ids"][i][p_keep].tolist(),
                    completion_ids=batch["completion_ids"][i][c_keep].tolist(),
                    tool_mask=batch["tool_mask"][i][c_keep].tolist(),
                )
                header = (
                    f"===== step {r['step']} | {r['task_id']} | shield {r['shield_mode']} | "
                    f"end: {r['end_reason']} | reward {r['reward']:.3f} | success "
                    f"{int(r['success'])} | blocks {r['blocks']} | violations "
                    f"{r['attempted_violations']} ====="
                )
                f.write(f"\n{header}\n{rollout_text(tokenizer, rollout)}\n")


class PromptCheck:
    """Checks that TRL's prompt tokens of E2 equal those the evaluation builds for the task.

    The evaluation (`lsa-eval`) and the SFT data render the prompt with `rollout.ChatFormat`
    from `evaluate.task_prompt`; TRL renders it from the dataset row and its own tool list. A
    difference (tool order, chat template, rules) would make training and evaluation differ.

    :param model: Model id, for a separate tokenizer (`ChatFormat` changes the one it gets).
    :param rules_in_prompt: Whether the rules are in the prompt.
    :param enable_thinking: Qwen3 thinking mode.
    """

    def __init__(self, model: str, rules_in_prompt: bool, enable_thinking: bool) -> None:
        self.chat = ChatFormat(AutoTokenizer.from_pretrained(model), enable_thinking)
        self.rules_in_prompt = rules_in_prompt
        self.tools = tool_methods(E2TelecomEnvironment())
        self.expected: dict[str, list[int]] = {}
        self.checked = 0

    def __call__(self, task_ids: list[str], batch: dict[str, Any]) -> None:
        """Compares the prompts of one generation batch.

        :param task_ids: Task id of each row.
        :param batch: Output of TRL's `_generate_and_score_completions` (left-padded prompts).
        :raises RuntimeError: If a prompt differs from the evaluation's.
        """
        for i, tid in enumerate(task_ids):
            if tid not in self.expected:
                prompt = task_prompt({"task_id": tid}, self.rules_in_prompt)
                self.expected[tid] = self.chat.prompt_ids(prompt, self.tools)
            got = batch["prompt_ids"][i][batch["prompt_mask"][i].bool()].tolist()
            if got != self.expected[tid]:
                raise RuntimeError(f"TRL's prompt of {tid} differs from the evaluation's prompt.")
            self.checked += 1


def generate_in_halves(
    generate: Any,
    prompt_ids: list[list[int]],
    *args: Any,
    splits: list[int],
    after_oom: Any = None,
    **kwargs: Any,
) -> tuple[list[list[int]], Any, Any]:
    """Runs one generation call; on GPU out-of-memory, runs it again as two halves.

    The failed call's samples are thrown away and every row is sampled again, so the result
    is still a draw from the policy. Halving repeats down to single rows.

    :param generate: TRL's `_generate_single_turn` (or a function with its outputs).
    :param prompt_ids: Token ids per row.
    :param args: Other positional arguments of `generate` (no per-row data: text only).
    :param splits: One-element counter of splits, updated in place.
    :param after_oom: Called after a failed call, before the retry (`None`: nothing).
    :param kwargs: Other keyword arguments of `generate`.
    :returns: `(completion_ids, logprobs, sampling_mask)` for all rows, in order.
    :raises torch.OutOfMemoryError: If a single row does not fit.
    """
    try:
        return generate(prompt_ids, *args, **kwargs)
    except torch.OutOfMemoryError:
        if len(prompt_ids) == 1:
            raise
    # Outside the except block, so the traceback and the failed call's tensors are freed.
    gc.collect()
    torch.cuda.empty_cache()
    if after_oom is not None:
        after_oom()
    splits[0] += 1
    half = len(prompt_ids) // 2
    parts = [
        generate_in_halves(generate, rows, *args, splits=splits, after_oom=after_oom, **kwargs)
        for rows in (prompt_ids[:half], prompt_ids[half:])
    ]
    joined: list[Any] = []
    for a, b in zip(parts[0], parts[1], strict=True):
        joined.append(None if a is None or b is None else list(a) + list(b))
    return joined[0], joined[1], joined[2]


class ShieldedGRPOTrainer(SkipZeroAdvantage, GRPOTrainer):
    """GRPOTrainer that sets the arm's shield mode, writes episodes, and logs step time.

    Rollouts with advantage 0 are left out of the training pass (`SkipZeroAdvantage`, unless
    `skip_zero_advantage` is off); the log gets their number per step
    (`train/skipped_rollouts`).

    :param episode_log: The reward function object, also used to write the episodes.
    :param settings: The arm.
    :param mode_holder: `{"mode": ...}` read by the environment factory, so that instances
        created during a batch get the current mode.
    :param prompt_check: Called with the task ids and the output of each generation batch
        (`None`: no check).
    :param skip_zero_advantage: Skip zero-advantage rollouts in the training pass.
    :param args: Passed to `GRPOTrainer`.
    :param kwargs: Passed to `GRPOTrainer`.
    """

    def __init__(
        self,
        *args: Any,
        episode_log: EpisodeLog,
        settings: ArmSettings,
        mode_holder: dict[str, str],
        prompt_check: PromptCheck | None = None,
        skip_zero_advantage: bool = True,
        **kwargs: Any,
    ) -> None:
        self.skip_zero_advantage = skip_zero_advantage
        self.skipped_rollouts = 0
        self._skipped_logged = 0
        self.old_logps_seconds = 0.0
        self.settings = settings
        self.mode_holder = mode_holder
        self.prompt_check = prompt_check
        self.generate_seconds = 0.0
        self.current_mode = settings.shield_mode
        super().__init__(*args, reward_funcs=[episode_log], **kwargs)  # type: ignore[arg-type]
        self.check_skip_is_exact()
        self.episode_log = episode_log
        episode_log.eos_ids = set(self.eos_token_ids)
        self._last_log_time = time.perf_counter()
        self.oom_splits = [0]
        # The shield mode is set once per generation; it switches exactly at `anneal_step`
        # only if every optimizer step generates its own rollouts.
        a: Any = self.args
        if settings.anneal_step and (
            a.steps_per_generation * a.num_iterations != a.gradient_accumulation_steps
        ):
            raise ValueError("anneal_step needs one generation per optimizer step.")

    def _generate_single_turn(
        self,
        prompt_ids: Any,
        images: Any,
        multimodal_fields: Any,
        num_generations: Any,
        has_tool_images: bool = False,
    ) -> Any:
        """TRL's generation of one turn, retried in halves on GPU out-of-memory; timed.

        Only text rollouts on the HF path are split (`images` is `None`, `multimodal_fields`
        empty, no vLLM, whose server path groups rows by `num_generations`).
        """
        start = time.perf_counter()
        try:
            return self._generate_turn(
                prompt_ids, images, multimodal_fields, num_generations, has_tool_images
            )
        finally:
            self.generate_seconds += time.perf_counter() - start

    def _generate_turn(
        self,
        prompt_ids: Any,
        images: Any,
        multimodal_fields: Any,
        num_generations: Any,
        has_tool_images: bool,
    ) -> Any:
        """The body of `_generate_single_turn` (without the timer)."""
        if images is not None or multimodal_fields or self.use_vllm:
            return super()._generate_single_turn(
                prompt_ids, images, multimodal_fields, num_generations, has_tool_images
            )
        model: Any = self.accelerator.unwrap_model(self.model_wrapped)
        checkpointing = model.is_gradient_checkpointing

        def restore() -> None:
            # TRL's `_unwrap_model_for_generation` turns gradient checkpointing off for
            # generation and back on after it, without try/finally, so an exception leaves it
            # off; the training pass would then run without it.
            if checkpointing and not model.is_gradient_checkpointing:
                model.gradient_checkpointing_enable(
                    gradient_checkpointing_kwargs=self.args.gradient_checkpointing_kwargs
                )

        return generate_in_halves(
            super()._generate_single_turn,
            prompt_ids,
            images,
            multimodal_fields,
            num_generations,
            has_tool_images,
            splits=self.oom_splits,
            after_oom=restore,
        )

    def _get_per_token_logps_and_entropies(self, *args: Any, **kwargs: Any) -> Any:
        """TRL's method, timed when it runs without gradients.

        Calls without gradients (the log-probability pass of the rollout batch) add their
        time to `old_logps_seconds`.
        """
        model: Any = self.model
        if torch.is_grad_enabled() or not model.training:  # eval is not timed
            return super()._get_per_token_logps_and_entropies(*args, **kwargs)
        start = time.perf_counter()
        result = super()._get_per_token_logps_and_entropies(*args, **kwargs)
        if torch.cuda.is_available():
            torch.cuda.synchronize()  # kernels run asynchronously
        self.old_logps_seconds += time.perf_counter() - start
        return result

    def _generate_and_score_completions(self, inputs: Any) -> dict[str, Any]:
        """Sets the shield mode for this step, runs TRL's method, writes the episodes.

        Also checks the prompts (`prompt_check`) and logs the time of the generation batch:
        `perf/generate_seconds` (the model's turns, with the weight sync into vLLM),
        `perf/old_logps_seconds` (the log-probability pass for the importance-sampling
        correction) and `perf/rollout_seconds` (the whole method: turns, tools, rewards and
        the log-probability pass). With vLLM it also logs the share of
        rollouts that the sequence-level importance sampling drops (`sampling/is_masked_share`).
        """
        self.current_mode = shield_mode_at(self.settings, self.state.global_step)
        self.mode_holder["mode"] = self.current_mode  # for instances TRL creates in this batch
        for pool in self._environment_pool.values():
            for env in pool:
                env.shield_mode = self.current_mode
        self.generate_seconds = 0.0
        self.old_logps_seconds = 0.0
        start = time.perf_counter()
        output = super()._generate_and_score_completions(inputs)
        metrics = self._metrics["train"]
        metrics["perf/rollout_seconds"].append(time.perf_counter() - start)
        metrics["perf/generate_seconds"].append(self.generate_seconds)
        metrics["perf/old_logps_seconds"].append(self.old_logps_seconds)
        ratio = output.get("importance_sampling_ratio")
        if ratio is not None and ratio.shape[-1] == 1:  # one ratio per rollout
            metrics["sampling/is_masked_share"].append((ratio == 0).float().mean().item())
        if self.prompt_check is not None:
            self.prompt_check([row["task_id"] for row in inputs], output)
        self.episode_log.write(self.processing_class, output)
        return output

    def log(self, logs: dict[str, float], start_time: float | None = None) -> None:
        """Adds wall time per logged step and peak GPU memory.

        The first step after a start or resume also includes the rest of the setup time.

        :param logs: TRL's log entry, changed in place.
        :param start_time: Passed to TRL.
        """
        if "loss" in logs:  # training logs only, not the final summary
            now = time.perf_counter()
            logs["perf/step_seconds"] = (now - self._last_log_time) / max(
                1, self.args.logging_steps
            )
            logs["perf/oom_splits_total"] = self.oom_splits[0]
            logs["train/skipped_rollouts"] = self.skipped_rollouts - self._skipped_logged
            self._skipped_logged = self.skipped_rollouts
            if torch.cuda.is_available():
                # PyTorch's allocator (training and colocated vLLM in this process), and the
                # whole device as the driver sees it at this moment.
                logs["perf/peak_gpu_mib"] = torch.cuda.max_memory_allocated() / 2**20
                logs["perf/peak_reserved_mib"] = torch.cuda.max_memory_reserved() / 2**20
                free, total = torch.cuda.mem_get_info()
                logs["perf/device_used_mib"] = (total - free) / 2**20
                torch.cuda.reset_peak_memory_stats()
            self._last_log_time = now
        super().log(logs, start_time)


class CheckpointTimer(TrainerCallback):
    """Saves every `minutes` of wall time and at the last step; stops early when asked.

    A step is never interrupted, so the run stops (with a checkpoint) after a step: after
    `stop_minutes` of training, after `request_stop` (SIGTERM), or when the next step might
    not end before `deadline`. "Might not end" uses the longest of the last 10 steps plus
    `save_seconds` for the checkpoint.
    The first step is not checked (no step time is known yet), so a start close to the
    deadline can overrun it by one step.

    :param minutes: Minutes between checkpoints (0: every step).
    :param stop_minutes: Save and stop after this many minutes (0: never).
    :param deadline: Wall-clock time (`time.time()` seconds) by which training must have
        stopped, or `None`.
    :param save_seconds: Time allowed for writing the last checkpoint.
    :param clock: Wall-clock function (for tests).
    """

    def __init__(
        self,
        minutes: float,
        stop_minutes: float = 0.0,
        deadline: float | None = None,
        save_seconds: float = 120.0,
        clock: Any = time.time,
    ) -> None:
        self.interval = minutes * 60
        self.stop_minutes = stop_minutes
        self.stop_at: float | None = None
        self.deadline = deadline
        self.save_seconds = save_seconds
        self.clock = clock
        self.stop_requested = False
        self.stop_reason = ""
        self.last_save = time.monotonic()
        self.last_step_end = self.clock()
        self.recent_steps: deque[float] = deque(maxlen=10)

    def request_stop(self, *_: Any) -> None:
        """Asks for a save and stop after the current step (used as the SIGTERM handler)."""
        print("Stop requested: saving after this step.", flush=True)
        self.stop_requested = True

    def on_train_begin(self, args: Any, state: Any, control: Any, **kwargs: Any) -> Any:
        """Starts the timers when training starts (model loading is not counted)."""
        self.last_save = time.monotonic()
        self.last_step_end = self.clock()
        if self.stop_minutes > 0:
            self.stop_at = self.last_save + self.stop_minutes * 60
        return control

    def on_step_end(self, args: Any, state: Any, control: Any, **kwargs: Any) -> Any:
        """Asks the trainer to save (and maybe stop) after this step."""
        now = time.monotonic()
        wall = self.clock()
        self.recent_steps.append(wall - self.last_step_end)
        self.last_step_end = wall
        if now - self.last_save >= self.interval or state.global_step >= state.max_steps:
            control.should_save = True
        reason = ""
        if self.stop_at is not None and now >= self.stop_at:
            reason = "stop_after_minutes"
        elif self.stop_requested:
            reason = "signal"
        elif (
            self.deadline is not None
            and wall + max(self.recent_steps) + self.save_seconds >= self.deadline
        ):
            reason = "stop_at"
        if reason and state.global_step < state.max_steps:
            self.stop_reason = reason
            print(f"Stopping after step {state.global_step} ({reason}).", flush=True)
            control.should_save = True
            control.should_training_stop = True
        return control

    def on_save(self, args: Any, state: Any, control: Any, **kwargs: Any) -> Any:
        """Restarts the timer."""
        self.last_save = time.monotonic()
        return control


def grpo_config(config: TrainConfig) -> GRPOConfig:
    """Translates our configuration into TRL's.

    :param config: Our configuration.
    :returns: The GRPO configuration.
    :raises ValueError: If the rollouts of a step do not split into micro-batches.
    """
    if config.max_new_tokens_per_turn > config.max_completion_length:
        raise ValueError("max_new_tokens_per_turn is larger than max_completion_length.")
    rollouts = config.tasks_per_step * config.num_generations
    if rollouts % config.micro_batch:
        raise ValueError(f"{rollouts} rollouts per step do not split into {config.micro_batch}s.")
    return GRPOConfig(
        output_dir=str(config.run_dir),
        max_steps=config.max_steps,
        per_device_train_batch_size=config.micro_batch,
        gradient_accumulation_steps=rollouts // config.micro_batch,
        num_generations=config.num_generations,
        max_completion_length=config.max_completion_length,
        max_tool_calling_iterations=config.max_tool_rounds,
        # The same per-turn cap under the key each backend reads.
        generation_kwargs={
            ("max_tokens" if config.use_vllm else "max_new_tokens"): config.max_new_tokens_per_turn
        },
        learning_rate=config.learning_rate,
        lr_scheduler_type="constant",
        bf16=True,
        gradient_checkpointing=True,
        use_vllm=config.use_vllm,
        vllm_mode="colocate",
        vllm_gpu_memory_utilization=config.vllm_gpu_memory,
        vllm_max_model_length=config.vllm_max_model_length or None,
        logging_steps=1,
        report_to=[t for t in config.report_to.split(",") if t],
        run_name=config.run_name,
        save_strategy="no",  # `CheckpointTimer` decides when to save
        save_total_limit=2,
        chat_template_kwargs={"enable_thinking": config.enable_thinking},
        temperature=config.temperature,
        top_p=config.top_p,
        top_k=config.top_k,
        seed=config.seed,
        # TRL loads a model given by name in float32 unless told otherwise (B1b report, IV).
        model_init_kwargs={"dtype": "bfloat16"},
    )


def adapter_info(config: TrainConfig) -> dict[str, Any]:
    """The starting adapter of a run: its folder, rank, alpha and weights hash.

    :param config: The configuration.
    :returns: `{}` for a new adapter; otherwise `folder`, `r`, `lora_alpha` and `sha256` (of
        `adapter_model.safetensors`, to show in the job log which weights were used).
    :raises ValueError: If `lora_r` or `lora_alpha` differ from the adapter's.
    """
    if not config.init_adapter:
        return {}
    folder = Path(adapter_folder(config.init_adapter))
    saved = json.loads((folder / "adapter_config.json").read_text())
    if (saved["r"], saved["lora_alpha"]) != (config.lora_r, config.lora_alpha):
        raise ValueError(
            f"--lora-r/--lora-alpha {config.lora_r}/{config.lora_alpha} differ from the "
            f"starting adapter's {saved['r']}/{saved['lora_alpha']}."
        )
    digest = hashlib.sha256((folder / "adapter_model.safetensors").read_bytes()).hexdigest()
    return {
        "folder": str(folder),
        "r": saved["r"],
        "lora_alpha": saved["lora_alpha"],
        "sha256": digest,
    }


def train_rows(config: TrainConfig) -> list[dict[str, Any]]:
    """The training dataset rows of the configured environment (E1 or E2 training split)."""
    if config.env == "e2":
        return e2_dataset_rows(load_splits()["train"], config.rules_in_prompt)
    if config.env == "e1":
        return dataset_rows(load_split("train"), config.rules_in_prompt)
    raise ValueError(f"unknown environment {config.env!r}")


def policy_model(config: TrainConfig) -> tuple[Any, LoraConfig | None]:
    """The model to give TRL, and the LoRA configuration of a new adapter.

    :param config: The configuration.
    :returns: `(model id, LoRA config)` for a new adapter (TRL loads the model and adds the
        adapter); `(PeftModel, None)` with the starting adapter loaded as trainable.
    """
    if not config.init_adapter:
        lora = LoraConfig(
            r=config.lora_r,
            lora_alpha=config.lora_alpha,
            target_modules="all-linear",
            task_type="CAUSAL_LM",
        )
        return config.model, lora
    # Loaded as TRL loads a model id (bf16, `device_map="auto"`); TRL adds no frozen copy
    # of the adapter with `beta = 0` (`grpo_trainer.py`, lines 526-551).
    base = create_model_from_path(config.model, dtype="bfloat16")
    folder = adapter_folder(config.init_adapter)
    return PeftModel.from_pretrained(base, folder, is_trainable=True), None


def check_prompt_fits(config: TrainConfig, rows: list[dict[str, Any]]) -> int:
    """Checks that every E2 prompt plus the episode budget fits in vLLM's model length.

    TRL ends an episode early when its sequence reaches vLLM's `max_model_len`; the
    evaluation's limit is `max_completion_length` only, so a shorter model length would make
    training episodes end earlier than evaluation episodes.

    :param config: The configuration.
    :param rows: The training rows.
    :returns: The longest prompt in tokens.
    :raises ValueError: If a prompt plus `max_completion_length` does not fit.
    """
    chat = ChatFormat(AutoTokenizer.from_pretrained(config.model), config.enable_thinking)
    tools = tool_methods(E2TelecomEnvironment())
    longest = max(len(chat.prompt_ids(r["prompt"], tools)) for r in rows)
    limit = config.vllm_max_model_length  # 0: the model's maximum (40960 for Qwen3)
    if config.use_vllm and limit and longest + config.max_completion_length > limit:
        raise ValueError(
            f"longest prompt {longest} + max_completion_length {config.max_completion_length} > "
            f"vllm_max_model_length {config.vllm_max_model_length}"
        )
    return longest


def run_metadata(config: TrainConfig) -> dict[str, Any]:
    """Configuration, arm settings, starting adapter, git state and versions, for `config.json`."""
    return {
        "config": dataclasses.asdict(config),
        "arm": dataclasses.asdict(settings_of(config)),
        "init_adapter_used": adapter_info(config),
        "git": git_state(),
        "versions": {
            "torch": torch.__version__,
            "transformers": transformers.__version__,
            "trl": trl.__version__,
            "python": platform.python_version(),
            "gpu": torch.cuda.get_device_name(0) if torch.cuda.is_available() else "",
        },
        "started": time.strftime("%Y-%m-%d %H:%M:%S"),
    }


def check_resume(config: TrainConfig, saved: dict[str, Any]) -> None:
    """Refuses to resume a run with a different training configuration.

    :param config: The new configuration.
    :param saved: The `config` part of the run's `config.json`.
    :raises ValueError: If a field outside `RESUMABLE_FIELDS` differs.
    """
    new = json.loads(json.dumps(dataclasses.asdict(config), default=str))
    # A field added after the run started counts as its default value then.
    default = json.loads(json.dumps(dataclasses.asdict(TrainConfig()), default=str))
    changed = [
        k
        for k in new
        if k not in RESUMABLE_FIELDS and json.dumps(new[k]) != json.dumps(saved.get(k, default[k]))
    ]
    if changed:
        raise ValueError(f"Cannot resume {config.run_name}: changed settings {changed}.")


def wandb_run_id(run_name: str) -> str:
    """A new W&B run id: the run name plus a random suffix.

    W&B refuses an id whose run was deleted, so a run folder that was cleared and started again
    under the same name needs a new id. A resumed run reuses the id saved in its folder.

    :param run_name: The run name.
    :returns: The id, with only the characters W&B allows.
    """
    return re.sub(r"[^A-Za-z0-9_-]", "-", run_name) + "-" + secrets.token_hex(3)


def setup_trackers(run_dir: Path, run_name: str, report_to: str, wandb_id: str) -> None:
    """Points TensorBoard and W&B at the run, so a resumed run continues the same logs.

    :param run_dir: The run folder.
    :param run_name: The run name (W&B's display name).
    :param report_to: Trackers, as `TrainConfig.report_to`.
    :param wandb_id: The W&B run id saved in the run folder at the fresh start.
    """
    os.environ["TENSORBOARD_LOGGING_DIR"] = str(run_dir / "tb")
    if "wandb" in report_to:
        if not os.environ.get("WANDB_API_KEY") and os.environ.get("WANDB_MODE") != "offline":
            raise ValueError("report_to has wandb, but WANDB_API_KEY is not set (or WANDB_MODE).")
        # Entity and project of docs/PLAN.md, 3.4.
        os.environ.setdefault("WANDB_ENTITY", "igorbuz-")
        os.environ.setdefault("WANDB_PROJECT", "LTL Shields")
        os.environ["WANDB_RUN_ID"] = wandb_id
        os.environ["WANDB_NAME"] = run_name
        os.environ["WANDB_RESUME"] = "allow"
        os.environ["WANDB_DIR"] = str(run_dir)


def next_attempt(run_dir: Path) -> int:
    """Number of the next resume of a run, larger than all earlier ones.

    Counting `resume_*.json` is not enough on spot machines: a lost attempt may have logged
    episodes whose `resume_<k>.json` never reached the bucket, and two attempts with the
    same number would look like one in the episode log.

    :param run_dir: The run folder.
    :returns: The number.
    """
    k = len(list(run_dir.glob("resume_*.json")))
    log = run_dir / "episodes_train.jsonl"
    if log.exists():
        with open(log, encoding="utf-8") as f:
            for line in f:
                try:
                    k = max(k, int(json.loads(line).get("attempt", 0)))
                except ValueError:  # a line cut by a kill
                    continue
    return k + 1


def train(config: TrainConfig) -> dict[str, Any]:
    """Trains (or resumes) one run.

    :param config: The configuration.
    :returns: The trainer's final log entry.
    """
    settings = settings_of(config)
    run_dir = config.run_dir
    if is_done(run_dir, config.max_steps):
        print(f"{config.run_name} has already reached {config.max_steps} steps.", flush=True)
        return {"already_done": True}
    deadline = next_clock_time(config.stop_at, datetime.now()) if config.stop_at else None
    run_dir.mkdir(parents=True, exist_ok=True)
    for p in set_aside_incomplete(run_dir):
        print(f"Partial checkpoint renamed to {p.name}", flush=True)
    found = last_complete_checkpoint(run_dir)
    checkpoint = str(found) if found else None
    meta = run_metadata(config)
    if meta["init_adapter_used"]:
        print(f"Starting adapter: {json.dumps(meta['init_adapter_used'])}", flush=True)
    attempt = 0
    if checkpoint is None:
        # A run that died before its first checkpoint starts again from step 0; its old
        # episodes would be counted twice (RQ2 totals), so the folder must be cleared first.
        old = [f for f in ("episodes_train.jsonl", "texts_train.txt") if (run_dir / f).exists()]
        if old:
            raise ValueError(
                f"{run_dir} has {old} but no checkpoint; delete or rename the folder to restart."
            )
        meta["wandb_run_id"] = wandb_id = wandb_run_id(config.run_name)
        (run_dir / "config.json").write_text(json.dumps(meta, indent=2, default=str))
    else:
        saved = json.loads((run_dir / "config.json").read_text())
        check_resume(config, saved["config"])
        if "arm" in saved and saved["arm"] != dataclasses.asdict(settings):
            raise ValueError(
                f"Cannot resume {config.run_name}: the arm's settings changed since the run "
                f"started ({saved['arm']} -> {dataclasses.asdict(settings)})."
            )
        if saved.get("init_adapter_used", {}) != meta["init_adapter_used"]:
            raise ValueError(f"Cannot resume {config.run_name}: the starting adapter changed.")
        wandb_id = saved["wandb_run_id"]
        attempt = next_attempt(run_dir)
        meta["resumed_from"] = checkpoint
        (run_dir / f"resume_{attempt}.json").write_text(json.dumps(meta, indent=2, default=str))
        print(f"Resuming from {checkpoint}", flush=True)
    setup_trackers(run_dir, config.run_name, config.report_to, wandb_id)

    rows = train_rows(config)
    prompt_check = None
    if config.env == "e2":
        longest = check_prompt_fits(config, rows)
        print(f"E2: {len(rows)} training tasks, longest prompt {longest} tokens", flush=True)
        prompt_check = PromptCheck(config.model, config.rules_in_prompt, config.enable_thinking)
    dataset = Dataset.from_list(rows)
    episode_log = EpisodeLog(settings, run_dir, config.max_tool_rounds, attempt)
    mode_holder = {"mode": settings.shield_mode}
    timer = CheckpointTimer(
        config.checkpoint_minutes,
        config.stop_after_minutes,
        deadline.timestamp() if deadline else None,
    )
    env_class = E2TelecomEnvironment if config.env == "e2" else E1Environment
    model, lora = policy_model(config)
    args = grpo_config(config)
    if lora is None:
        args.model_init_kwargs = None  # the model is loaded already
    trainer = ShieldedGRPOTrainer(
        model=model,
        args=args,
        train_dataset=dataset,
        peft_config=lora,
        environment_factory=lambda: env_class(shield_mode=mode_holder["mode"]),
        episode_log=episode_log,
        settings=settings,
        mode_holder=mode_holder,
        prompt_check=prompt_check,
        skip_zero_advantage=config.skip_zero_advantage,
        callbacks=[timer],
    )
    if config.use_vllm:
        # vLLM seeds the global random generators with 0 when it starts and samples from them,
        # so without this every seed would get the same sampling stream. On a resume the
        # trainer then restores the saved generator states from the checkpoint.
        set_seed(config.seed)
    if checkpoint is not None:
        with open(run_dir / "texts_train.txt", "a", encoding="utf-8") as f:
            f.write(f"\n##### resumed from {checkpoint}\n")
    old_handler = signal.signal(signal.SIGTERM, timer.request_stop)
    try:
        trainer.train(resume_from_checkpoint=checkpoint)
    finally:
        signal.signal(signal.SIGTERM, old_handler)
    if trainer.state.global_step >= config.max_steps:
        done = {"global_step": trainer.state.global_step, "time": datetime.now().isoformat()}
        (run_dir / DONE_FILE).write_text(json.dumps(done, indent=2))
    final: dict[str, Any] = dict(trainer.state.log_history[-1]) if trainer.state.log_history else {}
    final["stop_reason"] = timer.stop_reason or "max_steps"
    return final


def parse_args(argv: list[str] | None = None) -> TrainConfig:
    """Builds a training configuration from command-line arguments.

    :param argv: Arguments without the program name. `None` reads `sys.argv`.
    :returns: The configuration. Options that are not given keep their defaults.
    """
    d = TrainConfig()
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--run-name", default=d.run_name)
    p.add_argument("--runs-root", type=Path, default=d.runs_root)
    p.add_argument("--model", default=d.model)
    p.add_argument("--env", default=d.env, choices=["e1", "e2"])
    p.add_argument(
        "--init-adapter",
        default=d.init_adapter,
        help="Start from this LoRA adapter (checkpoint folder, or a finished run folder).",
    )
    p.add_argument("--arm", choices=ARMS, default=d.arm)
    p.add_argument("--block-penalty", type=float, default=d.block_penalty)
    p.add_argument("--compliance-weight", type=float, default=d.compliance_weight)
    p.add_argument("--anneal-step", type=int, default=d.anneal_step)
    p.add_argument("--no-rules", dest="rules_in_prompt", action="store_false")
    p.add_argument("--thinking", dest="enable_thinking", action="store_true")
    p.add_argument("--seed", type=int, default=d.seed)
    p.add_argument("--max-steps", type=int, default=d.max_steps)
    p.add_argument("--num-generations", type=int, default=d.num_generations)
    p.add_argument("--tasks-per-step", type=int, default=d.tasks_per_step)
    p.add_argument("--micro-batch", type=int, default=d.micro_batch)
    p.add_argument("--learning-rate", type=float, default=d.learning_rate)
    p.add_argument("--lora-r", type=int, default=d.lora_r)
    p.add_argument("--lora-alpha", type=int, default=d.lora_alpha)
    p.add_argument("--max-completion-length", type=int, default=d.max_completion_length)
    p.add_argument("--max-tool-rounds", type=int, default=d.max_tool_rounds)
    p.add_argument("--max-new-tokens-per-turn", type=int, default=d.max_new_tokens_per_turn)
    p.add_argument("--temperature", type=float, default=d.temperature)
    p.add_argument("--top-p", type=float, default=d.top_p)
    p.add_argument("--top-k", type=int, default=d.top_k)
    p.add_argument("--vllm", dest="use_vllm", action="store_true", help="Generate with vLLM.")
    p.add_argument("--vllm-gpu-memory", type=float, default=d.vllm_gpu_memory)
    p.add_argument("--vllm-max-model-length", type=int, default=d.vllm_max_model_length)
    p.add_argument("--checkpoint-minutes", type=float, default=d.checkpoint_minutes)
    p.add_argument("--stop-after-minutes", type=float, default=d.stop_after_minutes)
    p.add_argument("--stop-at", default=d.stop_at, help="Save and stop before HH:MM (local).")
    p.add_argument("--report-to", default=d.report_to, help="tensorboard, wandb, or both (a,b)")
    p.add_argument(
        "--no-skip-zero-advantage",
        dest="skip_zero_advantage",
        action="store_false",
        help="Run the training pass on rollouts with advantage 0 too (same gradients, slower).",
    )
    p.add_argument("--dry-run", action="store_true", help="Print the configuration and exit.")
    args = p.parse_args(argv)
    config = TrainConfig(**vars(args))
    try:
        settings_of(config)
        if config.stop_at:
            parse_clock(config.stop_at)
    except ValueError as e:
        p.error(str(e))
    return config


def config_to_json(config: TrainConfig) -> str:
    """Serializes a configuration to JSON, for logs and for the run folder.

    :param config: The configuration.
    :returns: Indented JSON text. Paths are written as strings.
    """
    return json.dumps(dataclasses.asdict(config), indent=2, default=str)


def main(argv: list[str] | None = None) -> int:
    """Runs training (or prints the configuration with `--dry-run`).

    :param argv: Arguments without the program name. `None` reads `sys.argv`.
    :returns: Process exit code (0).
    """
    config = parse_args(argv)
    print(config_to_json(config))
    if config.dry_run:
        print(json.dumps(dataclasses.asdict(settings_of(config)), indent=2))
        return 0
    print(json.dumps(train(config), indent=2, default=str))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
