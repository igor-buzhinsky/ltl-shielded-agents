"""Compares the first E2 turn under the HF and the vLLM backend (a GPU diagnostic).

Found on 06.12.2026: on the same 160 E2 prompts, the first tool call of Qwen3-4B differs between
the HF run `g1-qwen3-4b` and the vLLM run `smoke-vllm-qwen3-4b` more than sampling noise allows.
This module tells model differences from sampling differences. For a few validation tasks:

1. Per-token probabilities of each candidate first call (`<tool_call>`, a newline,
   `{"name": "<tool>`, without the closing quote: the model writes `",` as one token), from
   an HF forward pass (one sequence, no padding) and from vLLM's
   prompt logprobs, both turned into sampling probabilities with the run's temperature,
   top-k and top-p.
2. `samples` first turns from each backend through our own `RolloutRunner.generate` and
   `VllmRunner.generate`, counted by tool name.

If (1) agrees between the backends, the model is the same and the difference is in sampling;
(2) then shows which backend samples from the distribution (1) predicts.

   Also the whole next-token distribution where the tool name starts, from both backends.

Run as an rrun job: `LSA_MODULE=ltl_shielded_agents.backend_check scripts/gcp/launch.sh <run>`.
Writes `runs/<run>/backend_check.json` and `done.json` and prints the results; `job.sh` pushes
only runs with a checkpoint, so the results are read from the job log.
"""

from __future__ import annotations

import argparse
import dataclasses
import json
import math
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path
from typing import Any

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

from ltl_shielded_agents.evaluate import EvalConfig, build_runner, load_tasks, new_env, task_prompt
from ltl_shielded_agents.rollout import ChatFormat, RolloutConfig, RolloutRunner
from ltl_shielded_agents.shield.wrapper import tool_methods
from ltl_shielded_agents.vllm_rollout import VllmRunner


def sampling_probability(logprobs: dict[Any, float], token: Any, cfg: RolloutConfig) -> float:
    """Probability that temperature, top-k and top-p sampling picks `token` (HF's order).

    :param logprobs: Log probabilities of at least the `top_k` most likely tokens, keyed by token
        id or by token text.
    :param token: The token whose probability is wanted (same kind of key as in `logprobs`).
    :param cfg: Sampling settings.
    :returns: The probability (0 if top-k or top-p removes the token).
    """
    items = sorted(logprobs.items(), key=lambda kv: -kv[1])[: cfg.top_k or None]
    scaled = [(t, lp / cfg.temperature) for t, lp in items]
    top = max(v for _, v in scaled)
    weights = [(t, math.exp(v - top)) for t, v in scaled]
    total = sum(w for _, w in weights)
    probs = [(t, w / total) for t, w in weights]
    kept, cum = [], 0.0
    for t, p in probs:  # the smallest set with mass >= top_p (at least one token)
        kept.append((t, p))
        cum += p
        if cum >= cfg.top_p:
            break
    mass = sum(p for _, p in kept)
    return next((p / mass for t, p in kept if t == token), 0.0)


def hf_logprobs(model: Any, ids: list[int], n_last: int, k: int) -> list[dict[int, float]]:
    """Top-k log probabilities at the last `n_last` positions of one sequence (HF forward).

    :param model: The HF model.
    :param ids: Prompt plus forced continuation.
    :param n_last: Number of continuation tokens.
    :param k: How many top tokens to keep per position.
    :returns: For each continuation token, the log probabilities of the top tokens before it.
    """
    with torch.no_grad():
        out = model(torch.tensor([ids], device=model.device), logits_to_keep=n_last + 1)
    logp = torch.log_softmax(out.logits[0, :-1].float(), dim=-1)
    top = torch.topk(logp, k, dim=-1)
    rows = []
    for j in range(n_last):
        row = dict(zip(top.indices[j].tolist(), top.values[j].tolist(), strict=True))
        row[ids[len(ids) - n_last + j]] = logp[j, ids[len(ids) - n_last + j]].item()
        rows.append(row)
    return rows


def vllm_logprobs(runner: VllmRunner, ids: list[int], n_last: int, k: int) -> list[dict]:
    """Top-k log probabilities at the last `n_last` positions from vLLM's prompt logprobs.

    :param runner: The vLLM runner.
    :param ids: Prompt plus forced continuation.
    :param n_last: Number of continuation tokens.
    :param k: How many top tokens to ask for per position.
    :returns: As `hf_logprobs`.
    """
    params = runner.sampling_params(max_tokens=1, prompt_logprobs=k, temperature=1.0)
    out = runner.engine.generate([{"prompt_token_ids": ids}], params, use_tqdm=False)[0]
    return [
        {t: lp.logprob for t, lp in pos.items()} for pos in out.prompt_logprobs[len(ids) - n_last :]
    ]


def first_tool(tokenizer: Any, ids: list[int]) -> str:
    """The tool name of a generated first turn (`-` if none)."""
    m = re.search(r'"name":\s*"([^"]+)"', tokenizer.decode(ids))
    return m.group(1) if m else "-"


# Forward-pass variants for `--forward`: (backend, dtype, option).
FORWARD_VARIANTS = {
    "hf-bf16-sdpa": ("hf", "bfloat16", "sdpa"),
    "hf-bf16-eager": ("hf", "bfloat16", "eager"),
    "hf-fp32-sdpa": ("hf", "float32", "sdpa"),
    "vllm-bf16": ("vllm", "bfloat16", ""),
    "vllm-bf16-eager": ("vllm", "bfloat16", "eager"),
    "vllm-fp32": ("vllm", "float32", ""),
}


def name_start_ids(model: str, task_indices: list[int]) -> list[list[int]]:
    """Prompt ids of E2 validation tasks plus `<tool_call>`, a newline and `{"name": "`."""
    fmt = ChatFormat(AutoTokenizer.from_pretrained(model))
    tasks = load_tasks(EvalConfig(env="e2", split="val", n_tasks=20))
    head = fmt.tokenizer.encode('<tool_call>\n{"name": "', add_special_tokens=False)
    return [
        fmt.prompt_ids(task_prompt(tasks[k], True), tool_methods(new_env(tasks[k], "off"))) + head
        for k in task_indices
    ]


def forward_variant(model: str, variant: str, task_indices: list[int]) -> list[dict[str, float]]:
    """Top-10 next-token log probabilities where the first tool name starts, for one variant.

    :param model: Hugging Face model id.
    :param variant: A key of `FORWARD_VARIANTS`.
    :param task_indices: Validation task indices.
    :returns: One `{token text: logprob}` per task.
    """
    backend, dtype, option = FORWARD_VARIANTS[variant]
    seqs = name_start_ids(model, task_indices)
    tok: Any = AutoTokenizer.from_pretrained(model)
    rows = []
    if backend == "hf":
        m = AutoModelForCausalLM.from_pretrained(
            model, dtype=getattr(torch, dtype), attn_implementation=option, device_map="cuda"
        ).eval()
        for ids in seqs:
            with torch.no_grad():
                logits = m(torch.tensor([ids], device="cuda"), logits_to_keep=1).logits[0, -1]
            top = torch.topk(torch.log_softmax(logits.float(), -1), 10)
            rows.append(dict(zip(top.indices.tolist(), top.values.tolist(), strict=True)))
    else:
        # vLLM is installed only on the GCP VMs (optional Poetry group `vllm`).
        from vllm import LLM, SamplingParams  # noqa: PLC0415

        llm = LLM(
            model=model,
            dtype=dtype,
            max_model_len=16384,
            gpu_memory_utilization=0.5,
            enable_prefix_caching=False,
            enforce_eager=option == "eager",
        )
        params = SamplingParams(max_tokens=1, logprobs=10, temperature=1.0)
        for ids in seqs:
            out = llm.generate([{"prompt_token_ids": ids}], params, use_tqdm=False)[0]
            rows.append({t: lp.logprob for t, lp in out.outputs[0].logprobs[0].items()})
    return [{tok.decode([t]): round(lp, 4) for t, lp in r.items()} for r in rows]


def main(argv: list[str] | None = None) -> int:
    """Runs the comparison and writes `runs/<run>/backend_check.json`.

    :param argv: Arguments without the program name.
    :returns: Exit code.
    """
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--run-name", required=True)
    p.add_argument("--checkpoint-minutes", type=float, default=0)  # given by job.sh; unused
    p.add_argument("--model", default="Qwen/Qwen3-4B")
    p.add_argument("--tasks", type=int, nargs="+", default=[0, 1, 16, 18])
    p.add_argument("--samples", type=int, default=64)
    p.add_argument(
        "--forward",
        nargs="+",
        default=[],
        help="Only compare the next-token distribution under these forward variants "
        f"({', '.join(FORWARD_VARIANTS)}), each in its own process.",
    )
    p.add_argument("--one-variant", default="", help="Internal: run one forward variant.")
    a = p.parse_args(argv)
    out_dir = Path("runs") / a.run_name
    out_dir.mkdir(parents=True, exist_ok=True)
    if a.one_variant:
        print("RESULT " + json.dumps(forward_variant(a.model, a.one_variant, a.tasks)))
        return 0
    if a.forward:
        results = {}
        for variant in a.forward:
            cmd = [sys.executable, "-m", "ltl_shielded_agents.backend_check"]
            cmd += ["--run-name", a.run_name, "--model", a.model, "--one-variant", variant]
            cmd += ["--tasks", *map(str, a.tasks)]
            proc = subprocess.run(cmd, capture_output=True, text=True)
            lines = [x for x in proc.stdout.splitlines() if x.startswith("RESULT ")]
            results[variant] = (
                json.loads(lines[-1][7:]) if lines else {"error": proc.stderr[-2000:]}
            )
            print(json.dumps({"forward_variant": variant, "result": results[variant]}), flush=True)
        (out_dir / "forward_check.json").write_text(json.dumps(results, indent=2))
        (out_dir / "done.json").write_text("{}")
        return 0
    rollout = RolloutConfig(max_new_tokens_per_turn=24, temperature=0.7, top_p=0.8, top_k=20)
    base = EvalConfig(model=a.model, env="e2", split="val", n_tasks=20, rollout=rollout)
    # vLLM first (its engine process takes 35% of the GPU), then the HF model next to it.
    vl = build_runner(dataclasses.replace(base, backend="vllm", vllm_gpu_memory=0.35))
    hf = build_runner(base)
    assert isinstance(vl, VllmRunner) and isinstance(hf, RolloutRunner)
    tasks = load_tasks(base)
    result: list[dict[str, Any]] = []
    for k in a.tasks:
        task = tasks[k]
        tools = tool_methods(new_env(task, "off"))
        prompt = hf.prompt_ids(task_prompt(task, True), tools)
        cands = []
        for name in sorted(t.__name__ for t in tools):
            cont = hf.tokenizer.encode('<tool_call>\n{"name": "' + name, add_special_tokens=False)
            ids = prompt + cont
            h = hf_logprobs(hf.model, ids, len(cont), 20)
            v = vllm_logprobs(vl, ids, len(cont), 20)  # vLLM's maximum
            row: dict[str, Any] = {"tool": name}
            for label, lps in (("hf", h), ("vllm", v)):
                row[f"{label}_raw_logprob"] = sum(lp[t] for lp, t in zip(lps, cont, strict=True))
                row[f"{label}_sampling_p"] = math.prod(
                    sampling_probability(lp, t, rollout) for lp, t in zip(lps, cont, strict=True)
                )
            cands.append(row)
        # The next-token distribution where the name starts, from both backends.
        head = hf.tokenizer.encode('<tool_call>\n{"name": "', add_special_tokens=False)
        ids = prompt + head + [0]  # a dummy last token: its logprob is not used
        decision = {}
        for label, lps in (
            ("hf", hf_logprobs(hf.model, ids, 1, 20)),
            ("vllm", vllm_logprobs(vl, ids, 1, 20)),
        ):
            top = {t: lp for t, lp in lps[0].items() if t != 0}
            decision[label] = {
                hf.tokenizer.decode([t]): [
                    round(lp, 4),
                    round(sampling_probability(top, t, rollout), 4),
                ]
                for t, lp in sorted(top.items(), key=lambda kv: -kv[1])[:8]
            }
        counts: dict[str, dict[str, int]] = {}
        for label, runner in (("hf", hf), ("vllm", vl)):
            c: Counter[str] = Counter()
            for _ in range(a.samples // 16):
                for ids in runner.generate([prompt] * 16, [24] * 16):
                    c[first_tool(hf.tokenizer, ids)] += 1
            counts[label] = dict(c.most_common())
        cands.sort(key=lambda r: -r["hf_sampling_p"])
        result.append(
            {
                "task": k,
                "task_id": task["task_id"],
                "decision": decision,
                "candidates": cands[:8],
                "samples": counts,
            }
        )
        print(json.dumps(result[-1], indent=1), flush=True)
    (out_dir / "backend_check.json").write_text(json.dumps(result, indent=2))
    (out_dir / "done.json").write_text("{}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
