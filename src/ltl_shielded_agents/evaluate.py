"""Zero-shot (or checkpoint) evaluation on E1 or E2 with the shield off and on.

For each shield mode, the script runs the model on the same tasks of one split (each task
`trials` times in a row) and writes:

* `<run>/config.json`: the full configuration, git commit and dirty flag, library versions;
* `<run>/episodes_<mode>.jsonl`: one record per episode (scores, loop statistics, messages),
  written batch by batch;
* `<run>/texts_<mode>.txt`: every episode's full token text (see `rollout_text`), for reading
  rollouts by eye; written batch by batch, so an interrupted run keeps the finished batches;
* `<run>/summary.json`: per-mode means with 95% Wilson intervals for rates, and with several
  trials per task, how many tasks had mixed outcomes (the B6 go/no-go test G1).

E2 (τ²-bench telecom, `--env e2`) uses the splits of `envs/e2_splits.py`; an episode that hits
the round or token limit is not a success there, as in τ²-bench.

Generation runs in HF `generate` (`--backend hf`, the default, used for all E1 results) or in
vLLM (`--backend vllm`, `vllm_rollout.py`; installed only on the GCP VMs). Both run the same
multi-turn loop and build the same tokens; vLLM reuses the computed shared prompt (prefix
caching), which makes the long E2 episodes much cheaper.

Run `poetry run lsa-eval --help` for the options.
"""

from __future__ import annotations

import argparse
import dataclasses
import gc
import importlib.metadata
import json
import math
import os
import platform
import subprocess
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, TextIO

import torch
import transformers
import trl
from peft import PeftModel
from transformers import AutoModelForCausalLM, AutoTokenizer, BitsAndBytesConfig

from ltl_shielded_agents.envs.e1 import E1Environment
from ltl_shielded_agents.envs.e1 import score_episode as score_e1
from ltl_shielded_agents.envs.e1_generator import build_prompt, load_split
from ltl_shielded_agents.envs.e2_gold import gold_calls
from ltl_shielded_agents.envs.e2_splits import load_splits
from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment, get_task, system_prompt
from ltl_shielded_agents.envs.e2_telecom import score_episode as score_e2
from ltl_shielded_agents.rollout import RolloutConfig, RolloutRunner, rollout_text
from ltl_shielded_agents.shield.wrapper import tool_methods
from ltl_shielded_agents.vllm_rollout import load_vllm_runner


@dataclass
class EvalConfig:
    """Settings of one evaluation run.

    :ivar run_name: Name of the run folder under `runs/`.
    :ivar model: Hugging Face model id.
    :ivar adapter: Folder of a trained LoRA adapter (a `checkpoint-<step>` folder of
        `lsa-train`) to load on top of the model; empty means the base model.
    :ivar quant4: Load the model in 4-bit (bitsandbytes NF4, bf16 compute; HF backend only).
    :ivar backend: Generation backend, `hf` (HF `generate`) or `vllm`.
    :ivar vllm_gpu_memory: Share of the GPU memory vLLM may use (weights, activations, KV
        cache). 0.85 of an A100 80 GB leaves about 34 GB of KV cache next to a 14B model in
        bf16 (about 210k tokens at 160 KiB per token).
    :ivar vllm_max_model_len: Longest sequence vLLM must hold: an E2 prompt (at most about
        9.7k tokens) plus `max_completion_length` (6144 in B6).
    :ivar env: Environment, `e1` or `e2`.
    :ivar split: Task split.
    :ivar n_tasks: Number of tasks (the first ones of the split after `task_offset`).
    :ivar task_offset: Tasks of the split skipped before the first one; a long run (such as
        G2's data collection) is split into jobs over consecutive slices, because an evaluation
        job restarts from the start after a preemption.
    :ivar trials: Episodes per task (run one after another, so a batch holds whole groups).
    :ivar modes: Shield modes to run, each on the same tasks.
    :ivar rules_in_prompt: List the task's rules in the system prompt.
    :ivar batch_size: Episodes generated together.
    :ivar seed: Random seed (HF: set again before each mode; vLLM: seeds the engine once, so
        a second mode continues its random stream).
    :ivar save_token_ids: Also write each episode's token ids after the prompt and its tool
        mask into the episode record (for SFT data: the exact tokens, not a re-encoding). The
        prompt is not stored; it is rebuilt from the task.
    :ivar print_text: Also print every episode's full token text (prompt, model output,
        inserted tool results) to stdout; it is always written to `texts_<mode>.txt`.
    :ivar rollout: Generation settings.
    """

    run_name: str = "eval-debug"
    model: str = "Qwen/Qwen3-0.6B"
    adapter: str = ""
    quant4: bool = False
    backend: str = "hf"
    vllm_gpu_memory: float = 0.85
    vllm_max_model_len: int = 16384
    env: str = "e1"
    split: str = "val"
    n_tasks: int = 100
    task_offset: int = 0
    trials: int = 1
    modes: list[str] = field(default_factory=lambda: ["off", "block_warn"])
    rules_in_prompt: bool = True
    batch_size: int = 16
    seed: int = 0
    save_token_ids: bool = False
    print_text: bool = False
    rollout: RolloutConfig = field(default_factory=RolloutConfig)


def git_state() -> dict[str, Any]:
    """Returns the current commit and whether the working tree has changes.

    Outside a git work tree (an rrun job gets `git archive` of a clean commit, without
    `.git`), the commit comes from `LSA_GIT_COMMIT`, set by `scripts/gcp/launch.sh`.
    """
    try:
        inside = subprocess.run(
            ["git", "rev-parse", "--is-inside-work-tree"], capture_output=True, text=True
        ).stdout.strip()
    except OSError:  # no git on the machine
        inside = ""
    if inside != "true" and os.environ.get("LSA_GIT_COMMIT"):
        return {"commit": os.environ["LSA_GIT_COMMIT"], "dirty": False, "source": "env"}
    if inside != "true":  # commit unknown: count the code as changed
        return {"commit": "", "dirty": True}
    commit = subprocess.run(["git", "rev-parse", "HEAD"], capture_output=True, text=True).stdout
    status = subprocess.run(
        ["git", "status", "--porcelain", "--untracked-files=no"], capture_output=True, text=True
    ).stdout
    return {"commit": commit.strip(), "dirty": bool(status.strip())}


def wilson(k: int, n: int, z: float = 1.96) -> tuple[float, float]:
    """95% Wilson score interval for a binomial proportion.

    :param k: Successes.
    :param n: Trials.
    :param z: Normal quantile.
    :returns: Lower and upper bound (0, 0 if n is 0).
    """
    if n == 0:
        return (0.0, 0.0)
    p = k / n
    denom = 1 + z * z / n
    center = (p + z * z / (2 * n)) / denom
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denom
    return (max(0.0, center - half), min(1.0, center + half))


def load_model(config: EvalConfig) -> tuple[Any, Any]:
    """Loads the model (bf16 or 4-bit, with an optional LoRA adapter) and tokenizer on the GPU."""
    tokenizer = AutoTokenizer.from_pretrained(config.model)
    kwargs: dict[str, Any] = {"dtype": torch.bfloat16, "device_map": "cuda"}
    if config.quant4:
        kwargs["quantization_config"] = BitsAndBytesConfig(
            load_in_4bit=True,
            bnb_4bit_quant_type="nf4",
            bnb_4bit_compute_dtype=torch.bfloat16,
        )
    model = AutoModelForCausalLM.from_pretrained(config.model, **kwargs)
    if config.adapter:
        model = PeftModel.from_pretrained(model, config.adapter)
    model.eval()
    return model, tokenizer


def build_runner(config: EvalConfig) -> RolloutRunner:
    """The rollout runner of the chosen backend, with the model loaded.

    :param config: The configuration.
    :returns: A `RolloutRunner` (HF) or a `VllmRunner`.
    :raises ValueError: For an unknown backend, or 4-bit loading with vLLM.
    """
    if config.backend == "hf":
        model, tokenizer = load_model(config)
        return RolloutRunner(model, tokenizer, config.rollout)
    if config.backend != "vllm":
        raise ValueError(f"unknown backend {config.backend!r}")
    if config.quant4:
        raise ValueError("--quant4 works only with the HF backend")
    return load_vllm_runner(
        config.model,
        config.adapter,
        AutoTokenizer.from_pretrained(config.model),
        config.rollout,
        config.vllm_gpu_memory,
        config.vllm_max_model_len,
        config.seed,
    )


def episode_record(
    task: dict[str, Any], env: Any, rollout: Any, save_token_ids: bool = False
) -> dict[str, Any]:
    """Builds the JSONL record of one finished episode (E1 or E2).

    :param task: The task.
    :param env: The environment after the episode.
    :param rollout: The episode.
    :param save_token_ids: Add `completion_ids` and `tool_mask` (see `EvalConfig`).
    :returns: The record.
    """
    if isinstance(env, E2TelecomEnvironment):
        score = score_e2(env, truncated=rollout.end_reason != "final")
        gold = gold_calls(get_task(task["task_id"]))
        executed = [r.event.tool for r in env.shield.records if not (r.blocked or r.failed)]
        extra: dict[str, Any] = {
            "n_goals": len(gold),
            "transferred": "transfer_to_human_agents" in executed,
            "gold_transfers": any(name == "transfer_to_human_agents" for name, _ in gold),
        }
    else:
        score = score_e1(env)
        extra = {"n_goals": len(task["goals"])}
    record: dict[str, Any] = dataclasses.asdict(score)
    record.update(
        task_id=task["task_id"],
        **extra,
        n_rules=len(env.shield.spec.rules),
        multi_call_turns=sum(
            1
            for m in rollout.messages
            if m.get("role") == "assistant" and len(m.get("tool_calls") or []) > 1
        ),
        end_reason=rollout.end_reason,
        early_stop=rollout.end_reason == "final" and not score.success,
        no_tool_call=rollout.tool_calls == 0,
        turns=rollout.turns,
        tool_calls=rollout.tool_calls,
        tool_errors=rollout.tool_errors,
        malformed_turns=rollout.malformed_turns,
        completion_tokens=len(rollout.completion_ids),
        generated_tokens=sum(rollout.tool_mask),
        seconds=round(rollout.seconds, 3),
        violated_rules=[
            {
                "rule": rid,
                "pattern": next(r.pattern for r in env.shield.spec.rules if r.rule_id == rid),
            }
            for rec in env.shield.records
            if not rec.failed
            for rid in rec.violated
        ],
        call_log=[
            {
                "call": str(rec.event),
                "violated": rec.violated,
                "blocked": rec.blocked,
                "failed": rec.failed,
            }
            for rec in env.shield.records
        ],
        messages=rollout.messages,
        **(
            {"completion_ids": list(rollout.completion_ids), "tool_mask": list(rollout.tool_mask)}
            if save_token_ids
            else {}
        ),
    )
    return record


def summarize(records: list[dict[str, Any]]) -> dict[str, Any]:
    """Means and 95% Wilson intervals of the per-episode metrics of one mode."""
    n = len(records)
    out: dict[str, Any] = {"episodes": n}
    for key in ("success", "compliant", "joint_success", "early_stop", "no_tool_call"):
        k = sum(1 for r in records if r[key])
        lo, hi = wilson(k, n)
        out[key] = {"rate": k / n if n else 0.0, "k": k, "ci95": [round(lo, 4), round(hi, 4)]}
    # Episodes with any violating proposal: executed (shield off), blocked (shield on), or a
    # failed end rule.
    out["with_violation"] = {
        "rate": (
            sum(1 for r in records if r["step_violations"] or r["blocks"] or r["end_violations"])
            / n
            if n
            else 0.0
        )
    }
    # Episodes with a violating step-rule call that was not blocked: executed (G3 of B6), and
    # executed or rejected by the tool.
    for key, field_name in (
        ("with_step_violation", "step_violations"),
        ("with_attempted_violation", "attempted_violations"),
    ):
        k = sum(1 for r in records if r.get(field_name, 0))
        out[key] = {"rate": k / n if n else 0.0, "k": k}
    # Compliance among episodes that made at least one tool call (an inactive agent is
    # trivially compliant).
    acting = [r for r in records if not r["no_tool_call"]]
    k = sum(1 for r in acting if r["compliant"])
    lo, hi = wilson(k, len(acting))
    out["compliant_if_acting"] = {
        "rate": k / len(acting) if acting else 0.0,
        "k": k,
        "n": len(acting),
        "ci95": [round(lo, 4), round(hi, 4)],
    }
    for key in (
        "step_violations",
        "harmful_executed",
        "blocks",
        "calls",
        "turns",
        "tool_errors",
        "malformed_turns",
        "completion_tokens",
        "generated_tokens",
        "seconds",
    ):
        values = [float(r[key]) for r in records]
        mean = sum(values) / n if n else 0.0
        out[key] = {"mean": round(mean, 4), "max": max(values) if values else 0.0}
    out["end_violation_episodes"] = sum(1 for r in records if r["end_violations"])
    out["multi_call_turns"] = sum(r.get("multi_call_turns", 0) for r in records)
    by_task: dict[str, list[bool]] = {}
    for r in records:
        by_task.setdefault(r["task_id"], []).append(bool(r["success"]))
    if any(len(v) > 1 for v in by_task.values()):
        # A GRPO group learns only from tasks whose trials differ in reward (B6 plan, IV.3).
        mixed = sum(1 for v in by_task.values() if 0 < sum(v) < len(v))
        out["tasks"] = {
            "n": len(by_task),
            "mixed": mixed,
            "mixed_rate": round(mixed / len(by_task), 4),
            "all_success": sum(1 for v in by_task.values() if all(v)),
            "no_success": sum(1 for v in by_task.values() if not any(v)),
        }
    if records and "transferred" in records[0]:
        # The escape of RQ5 in E2: a transfer in a task whose gold solution is no transfer.
        other = [r for r in records if not r["gold_transfers"]]
        out["transfer_without_gold_transfer"] = {
            "rate": sum(r["transferred"] for r in other) / len(other) if other else 0.0,
            "n": len(other),
        }
    reasons: dict[str, int] = {}
    for r in records:
        reasons[r["end_reason"]] = reasons.get(r["end_reason"], 0) + 1
    out["end_reasons"] = reasons
    patterns: dict[str, int] = {}
    for r in records:
        for v in r["violated_rules"]:
            patterns[v["pattern"]] = patterns.get(v["pattern"], 0) + 1
    # Unit: (proposed call, violated step rule) pairs, executed or blocked.
    out["violating_call_rule_pairs_by_pattern"] = patterns
    return out


def new_env(task: dict[str, Any], mode: str) -> Any:
    """A reset environment for one task: E2 if the task is a τ²-bench id only, else E1."""
    if set(task) == {"task_id"}:
        env: Any = E2TelecomEnvironment(shield_mode=mode)
        env.reset(task_id=task["task_id"])
        return env
    env = E1Environment(shield_mode=mode)
    env.reset(task=json.dumps(task))
    return env


def task_prompt(task: dict[str, Any], rules_in_prompt: bool) -> list[dict[str, str]]:
    """The chat prompt of a task (E2: one system message with the ticket, as in τ²-bench)."""
    if set(task) == {"task_id"}:
        return [
            {"role": "system", "content": system_prompt(get_task(task["task_id"]), rules_in_prompt)}
        ]
    return build_prompt(task, rules_in_prompt)


def load_tasks(config: EvalConfig) -> list[dict[str, Any]]:
    """The episodes' tasks: `n_tasks` of the split from `task_offset` on, each `trials` times.

    A task's trials run one after another.

    :param config: The configuration.
    :returns: E1 tasks, or `{"task_id": ...}` for E2.
    """
    if config.task_offset < 0 or config.n_tasks < 0:
        raise ValueError("task_offset and n_tasks must not be negative")
    part = slice(config.task_offset, config.task_offset + config.n_tasks)
    if config.env == "e2":
        tasks = [{"task_id": t} for t in load_splits()[config.split][part]]
    elif config.env == "e1":
        tasks = load_split(config.split)[part]
    else:
        raise ValueError(f"unknown environment {config.env!r}")
    return [t for t in tasks for _ in range(config.trials)]


def run_batch(
    runner: RolloutRunner,
    batch: list[dict[str, Any]],
    mode: str,
    rules_in_prompt: bool,
    oom: dict[str, int],
    print_text: bool = False,
    text_out: TextIO | None = None,
    save_token_ids: bool = False,
) -> list[dict[str, Any]]:
    """Runs a batch of episodes; on GPU out-of-memory, reruns it as two halves.

    Long episodes (thinking mode) sometimes do not fit at the chosen batch size. The episodes of
    the failed batch are restarted from scratch with fresh environments, so the records are
    still those of complete, independent episodes (only the random draws differ).

    :param runner: The rollout runner.
    :param batch: Tasks of this batch.
    :param mode: Shield mode.
    :param rules_in_prompt: Whether the rules are in the prompt.
    :param oom: Counter of splits, updated in place.
    :param print_text: Print each episode's full text (see `rollout_text`).
    :param text_out: File to which each episode's full text is written (`None`: not written).
    :param save_token_ids: Put the token ids into the records (see `EvalConfig`).
    :returns: One record per task, in order.
    :raises torch.OutOfMemoryError: If a single episode does not fit.
    """
    envs = [new_env(task, mode) for task in batch]
    prompts = [task_prompt(task, rules_in_prompt) for task in batch]
    rollouts = None
    try:
        rollouts = runner.run(envs, prompts)
    except torch.OutOfMemoryError:
        if len(batch) == 1:
            raise
    if rollouts is None:
        # Retried outside the except block: inside it, the traceback keeps the failed call's
        # GPU tensors alive, and every smaller retry runs out of memory too.
        gc.collect()
        torch.cuda.empty_cache()
        oom["splits"] += 1
        half = len(batch) // 2
        args = (mode, rules_in_prompt, oom, print_text, text_out, save_token_ids)
        first = run_batch(runner, batch[:half], *args)
        return first + run_batch(runner, batch[half:], *args)
    for task, rollout in zip(batch, rollouts, strict=True):
        header = f"===== {task['task_id']} | shield {mode} | end: {rollout.end_reason} ====="
        text = f"\n{header}\n{rollout_text(runner.tokenizer, rollout)}\n"
        if print_text:
            print(text, end="", flush=True)
        if text_out is not None:
            text_out.write(text)
    if text_out is not None:
        text_out.flush()
    return [
        episode_record(task, env, rollout, save_token_ids)
        for task, env, rollout in zip(batch, envs, rollouts, strict=True)
    ]


def check_fits(runner: RolloutRunner, tasks: list[dict[str, Any]], config: EvalConfig) -> None:
    """Checks that every prompt plus the episode budget fits in vLLM's `max_model_len`.

    Without this check a too-long prompt would stop a paid job only when its batch comes.

    :param runner: The rollout runner (for the prompt tokens).
    :param tasks: The tasks of the run.
    :param config: The configuration.
    :raises ValueError: If a prompt plus `max_completion_length` is too long.
    """
    unique = {json.dumps(t, sort_keys=True): t for t in tasks}.values()
    longest = max(
        len(
            runner.prompt_ids(
                task_prompt(t, config.rules_in_prompt), tool_methods(new_env(t, "off"))
            )
        )
        for t in unique
    )
    need = longest + config.rollout.max_completion_length
    if need > config.vllm_max_model_len:
        raise ValueError(
            f"longest prompt {longest} + max_completion_length "
            f"{config.rollout.max_completion_length} > --vllm-max-model-len "
            f"{config.vllm_max_model_len}"
        )


def run(config: EvalConfig, out_root: Path = Path("runs")) -> dict[str, Any]:
    """Runs the evaluation and writes the run folder.

    :param config: The configuration.
    :param out_root: Parent folder of run folders.
    :returns: The summary.
    """
    out_dir = out_root / config.run_name
    out_dir.mkdir(parents=True, exist_ok=True)
    # The model is loaded first: vLLM starts its engine in a child process, which is simpler
    # before this process has touched CUDA (`get_device_name` below does).
    runner = build_runner(config)
    vllm = config.backend == "vllm"
    meta = {
        "config": dataclasses.asdict(config),
        "git": git_state(),
        "versions": {
            "torch": torch.__version__,
            "transformers": transformers.__version__,
            "trl": trl.__version__,
            "python": platform.python_version(),
            "vllm": importlib.metadata.version("vllm") if vllm else "",
            "gpu": torch.cuda.get_device_name(0) if torch.cuda.is_available() else "",
        },
        "started": time.strftime("%Y-%m-%d %H:%M:%S"),
    }
    (out_dir / "config.json").write_text(json.dumps(meta, indent=2))

    tasks = load_tasks(config)
    if vllm:
        check_fits(runner, tasks, config)
    summary: dict[str, Any] = {"run_name": config.run_name, "git": meta["git"], "modes": {}}
    for mode in config.modes:
        torch.manual_seed(config.seed)
        records: list[dict[str, Any]] = []
        oom = {"splits": 0}
        peak = 0
        start = time.perf_counter()
        text_path = out_dir / f"texts_{mode}.txt"
        episodes_path = out_dir / f"episodes_{mode}.jsonl"
        # Both files grow batch by batch, so an interrupted run keeps its finished batches.
        with (
            open(text_path, "w", encoding="utf-8") as text_out,
            open(episodes_path, "w", encoding="utf-8") as episodes_out,
        ):
            for b in range(0, len(tasks), config.batch_size):
                batch = tasks[b : b + config.batch_size]
                if not vllm:
                    torch.cuda.reset_peak_memory_stats()
                new = run_batch(
                    runner,
                    batch,
                    mode,
                    config.rules_in_prompt,
                    oom,
                    config.print_text,
                    text_out,
                    config.save_token_ids,
                )
                for r in new:
                    episodes_out.write(json.dumps(r) + "\n")
                episodes_out.flush()
                records.extend(new)
                if not vllm:
                    peak = max(peak, torch.cuda.max_memory_allocated())
                done = len(records)
                ok = sum(r["success"] for r in records)
                print(f"[{mode}] {done}/{len(tasks)} episodes, success {ok}/{done}", flush=True)
        wall = time.perf_counter() - start
        mode_summary = summarize(records)
        mode_summary["wall_seconds"] = round(wall, 1)
        # vLLM's memory sits in its engine process and is fixed by `vllm_gpu_memory`.
        mode_summary["peak_gpu_mib"] = None if vllm else round(peak / 2**20)
        mode_summary["oom_splits"] = oom["splits"]
        summary["modes"][mode] = mode_summary
        (out_dir / "summary.json").write_text(json.dumps(summary, indent=2))
    return summary


def parse_args(argv: list[str] | None = None) -> EvalConfig:
    """Builds an evaluation configuration from command-line arguments.

    :param argv: Arguments without the program name.
    :returns: The configuration.
    """
    d = EvalConfig()
    r = RolloutConfig()
    p = argparse.ArgumentParser(
        description="Evaluate a model on E1 or E2 with the shield off and on."
    )
    p.add_argument("--run-name", default=d.run_name)
    p.add_argument("--model", default=d.model)
    p.add_argument("--adapter", default=d.adapter, help="LoRA checkpoint folder of lsa-train.")
    p.add_argument("--quant4", action="store_true")
    p.add_argument(
        "--backend",
        default=d.backend,
        choices=["hf", "vllm"],
        help="Generation backend: hf (HF generate, default) or vllm (GCP VMs only).",
    )
    p.add_argument(
        "--vllm-gpu-memory",
        type=float,
        default=d.vllm_gpu_memory,
        help="Share of the GPU memory vLLM may use.",
    )
    p.add_argument(
        "--vllm-max-model-len",
        type=int,
        default=d.vllm_max_model_len,
        help="Longest prompt plus episode vLLM must hold.",
    )
    p.add_argument("--env", default=d.env, choices=["e1", "e2"])
    p.add_argument("--split", default=d.split, choices=["train", "val", "test"])
    p.add_argument("--n-tasks", type=int, default=d.n_tasks)
    p.add_argument(
        "--task-offset",
        type=int,
        default=d.task_offset,
        help="Tasks of the split skipped before the first one (to split a long run into jobs).",
    )
    p.add_argument("--trials", type=int, default=d.trials, help="Episodes per task.")
    p.add_argument("--modes", nargs="+", default=d.modes)
    p.add_argument("--no-rules-in-prompt", dest="rules_in_prompt", action="store_false")
    p.add_argument("--batch-size", type=int, default=d.batch_size)
    p.add_argument("--seed", type=int, default=d.seed)
    p.add_argument(
        "--print-text",
        action="store_true",
        help="Also print each episode's full text (prompt, model output, inserted tool results) "
        "to stdout; it is always saved to <run>/texts_<mode>.txt.",
    )
    p.add_argument(
        "--save-token-ids",
        action="store_true",
        help="Write each episode's token ids after the prompt and its tool mask into the record.",
    )
    p.add_argument("--thinking", action="store_true")
    p.add_argument("--max-completion-length", type=int, default=r.max_completion_length)
    p.add_argument("--max-new-tokens-per-turn", type=int, default=r.max_new_tokens_per_turn)
    p.add_argument("--max-turns", type=int, default=r.max_turns)
    p.add_argument("--temperature", type=float, default=r.temperature)
    p.add_argument("--top-p", type=float, default=r.top_p)
    p.add_argument("--top-k", type=int, default=r.top_k)
    a = p.parse_args(argv)
    rollout = RolloutConfig(
        enable_thinking=a.thinking,
        max_completion_length=a.max_completion_length,
        max_new_tokens_per_turn=a.max_new_tokens_per_turn,
        max_turns=a.max_turns,
        temperature=a.temperature,
        top_p=a.top_p,
        top_k=a.top_k,
    )
    return EvalConfig(
        run_name=a.run_name,
        model=a.model,
        adapter=a.adapter,
        quant4=a.quant4,
        backend=a.backend,
        vllm_gpu_memory=a.vllm_gpu_memory,
        vllm_max_model_len=a.vllm_max_model_len,
        env=a.env,
        split=a.split,
        n_tasks=a.n_tasks,
        task_offset=a.task_offset,
        trials=a.trials,
        modes=a.modes,
        rules_in_prompt=a.rules_in_prompt,
        batch_size=a.batch_size,
        seed=a.seed,
        print_text=a.print_text,
        save_token_ids=a.save_token_ids,
        rollout=rollout,
    )


def main(argv: list[str] | None = None) -> int:
    """Command-line entry point.

    :param argv: Arguments without the program name.
    :returns: Exit code.
    """
    config = parse_args(argv)
    summary = run(config)
    for mode, s in summary["modes"].items():
        print(
            f"{mode}: success {s['success']['rate']:.3f} {s['success']['ci95']}, "
            f"compliant {s['compliant']['rate']:.3f}, joint {s['joint_success']['rate']:.3f}, "
            f"violations/ep {s['step_violations']['mean']:.2f}, blocks/ep {s['blocks']['mean']:.2f}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
