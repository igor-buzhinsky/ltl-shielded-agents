"""Zero-shot (or checkpoint) evaluation on E1 with the shield off and on.

For each shield mode, the script runs the model on the same tasks of one split and writes:

* `<run>/config.json`: the full configuration, git commit and dirty flag, library versions;
* `<run>/episodes_<mode>.jsonl`: one record per episode (scores, loop statistics, messages);
* `<run>/texts_<mode>.txt`: every episode's full token text (see `rollout_text`), for reading
  rollouts by eye; written batch by batch, so an interrupted run keeps the finished batches;
* `<run>/summary.json`: per-mode means with 95% Wilson intervals for rates.

Run `poetry run lsa-eval --help` for the options.
"""

from __future__ import annotations

import argparse
import dataclasses
import gc
import json
import math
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

from ltl_shielded_agents.envs.e1 import E1Environment, score_episode
from ltl_shielded_agents.envs.e1_generator import build_prompt, load_split
from ltl_shielded_agents.power import BatteryGuard
from ltl_shielded_agents.rollout import RolloutConfig, RolloutRunner, rollout_text


@dataclass
class EvalConfig:
    """Settings of one evaluation run.

    :ivar run_name: Name of the run folder under `runs/`.
    :ivar model: Hugging Face model id.
    :ivar adapter: Folder of a trained LoRA adapter (a `checkpoint-<step>` folder of
        `lsa-train`) to load on top of the model; empty means the base model.
    :ivar quant4: Load the model in 4-bit (bitsandbytes NF4, bf16 compute).
    :ivar split: Task split.
    :ivar n_tasks: Number of tasks (the first ones of the split).
    :ivar modes: Shield modes to run, each on the same tasks.
    :ivar rules_in_prompt: List the task's rules in the system prompt.
    :ivar batch_size: Episodes generated together.
    :ivar seed: Random seed (set again before each mode).
    :ivar battery_pause: `(low, high)`: before each batch, if the laptop battery is below
        `low` percent, wait until it is back at `high` percent (`None`: never wait).
    :ivar print_text: Also print every episode's full token text (prompt, model output,
        inserted tool results) to stdout; it is always written to `texts_<mode>.txt`.
    :ivar rollout: Generation settings.
    """

    run_name: str = "eval-debug"
    model: str = "Qwen/Qwen3-0.6B"
    adapter: str = ""
    quant4: bool = False
    split: str = "val"
    n_tasks: int = 100
    modes: list[str] = field(default_factory=lambda: ["off", "block_warn"])
    rules_in_prompt: bool = True
    batch_size: int = 16
    seed: int = 0
    print_text: bool = False
    battery_pause: tuple[int, int] | None = None
    rollout: RolloutConfig = field(default_factory=RolloutConfig)


def git_state() -> dict[str, Any]:
    """Returns the current commit and whether the working tree has changes."""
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


def episode_record(task: dict[str, Any], env: E1Environment, rollout: Any) -> dict[str, Any]:
    """Builds the JSONL record of one finished episode."""
    score = score_episode(env)
    record: dict[str, Any] = dataclasses.asdict(score)
    record.update(
        task_id=task["task_id"],
        n_goals=len(task["goals"]),
        n_rules=len(task["rules"]),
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


def run_batch(
    runner: RolloutRunner,
    batch: list[dict[str, Any]],
    mode: str,
    rules_in_prompt: bool,
    oom: dict[str, int],
    print_text: bool = False,
    text_out: TextIO | None = None,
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
    :returns: One record per task, in order.
    :raises torch.OutOfMemoryError: If a single episode does not fit.
    """
    envs = [E1Environment(shield_mode=mode) for _ in batch]
    for env, task in zip(envs, batch, strict=True):
        env.reset(task=json.dumps(task))
    prompts = [build_prompt(t, rules_in_prompt) for t in batch]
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
        args = (mode, rules_in_prompt, oom, print_text, text_out)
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
        episode_record(task, env, rollout)
        for task, env, rollout in zip(batch, envs, rollouts, strict=True)
    ]


def run(config: EvalConfig, out_root: Path = Path("runs")) -> dict[str, Any]:
    """Runs the evaluation and writes the run folder.

    :param config: The configuration.
    :param out_root: Parent folder of run folders.
    :returns: The summary.
    """
    out_dir = out_root / config.run_name
    out_dir.mkdir(parents=True, exist_ok=True)
    meta = {
        "config": dataclasses.asdict(config),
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
    (out_dir / "config.json").write_text(json.dumps(meta, indent=2))

    model, tokenizer = load_model(config)
    runner = RolloutRunner(model, tokenizer, config.rollout)
    tasks = load_split(config.split)[: config.n_tasks]
    summary: dict[str, Any] = {"run_name": config.run_name, "git": meta["git"], "modes": {}}
    guard = BatteryGuard(*config.battery_pause) if config.battery_pause else None
    for mode in config.modes:
        torch.manual_seed(config.seed)
        records: list[dict[str, Any]] = []
        oom = {"splits": 0}
        peak = 0
        start = time.perf_counter()
        paused = 0.0
        text_path = out_dir / f"texts_{mode}.txt"
        with open(text_path, "w", encoding="utf-8") as text_out:
            for b in range(0, len(tasks), config.batch_size):
                if guard is not None:
                    paused += guard.wait_if_low()
                batch = tasks[b : b + config.batch_size]
                torch.cuda.reset_peak_memory_stats()
                records.extend(
                    run_batch(
                        runner,
                        batch,
                        mode,
                        config.rules_in_prompt,
                        oom,
                        config.print_text,
                        text_out,
                    )
                )
                peak = max(peak, torch.cuda.max_memory_allocated())
                done = len(records)
                ok = sum(r["success"] for r in records)
                print(f"[{mode}] {done}/{len(tasks)} episodes, success {ok}/{done}", flush=True)
        wall = time.perf_counter() - start - paused  # battery pauses are not run time
        with open(out_dir / f"episodes_{mode}.jsonl", "w", encoding="utf-8") as f:
            for r in records:
                f.write(json.dumps(r) + "\n")
        mode_summary = summarize(records)
        mode_summary["wall_seconds"] = round(wall, 1)
        mode_summary["peak_gpu_mib"] = round(peak / 2**20)
        mode_summary["oom_splits"] = oom["splits"]
        mode_summary["battery_pause_seconds"] = round(paused)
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
    p = argparse.ArgumentParser(description="Evaluate a model on E1 with the shield off and on.")
    p.add_argument("--run-name", default=d.run_name)
    p.add_argument("--model", default=d.model)
    p.add_argument("--adapter", default=d.adapter, help="LoRA checkpoint folder of lsa-train.")
    p.add_argument("--quant4", action="store_true")
    p.add_argument("--split", default=d.split, choices=["train", "val", "test"])
    p.add_argument("--n-tasks", type=int, default=d.n_tasks)
    p.add_argument("--modes", nargs="+", default=d.modes)
    p.add_argument("--no-rules-in-prompt", dest="rules_in_prompt", action="store_false")
    p.add_argument("--batch-size", type=int, default=d.batch_size)
    p.add_argument("--seed", type=int, default=d.seed)
    p.add_argument(
        "--battery-pause",
        nargs=2,
        type=int,
        metavar=("LOW", "HIGH"),
        help="Before each batch, if the battery is below LOW %%, wait until it reaches HIGH %%.",
    )
    p.add_argument(
        "--print-text",
        action="store_true",
        help="Also print each episode's full text (prompt, model output, inserted tool results) "
        "to stdout; it is always saved to <run>/texts_<mode>.txt.",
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
        split=a.split,
        n_tasks=a.n_tasks,
        modes=a.modes,
        rules_in_prompt=a.rules_in_prompt,
        batch_size=a.batch_size,
        seed=a.seed,
        print_text=a.print_text,
        battery_pause=tuple(a.battery_pause) if a.battery_pause else None,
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
