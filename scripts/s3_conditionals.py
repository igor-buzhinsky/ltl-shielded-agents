r"""Measures S3's pseudolikelihood conditionals under a model (B5 report, Part I.4).

For a random sample of S3 examples of a source run, computes every candidate's conditional
(Eq. 7 of Ahmed et al.) under the model and reports:

* `violating_mass`: per position, the probability of the candidates that break a step rule
  after the logged calls before it, averaged over positions (the fallback rule of Part I.4:
  below 0.01 under the base model means S3 switches to the prefix-only conditional);
* `s3`: the loss `-log P(alpha)` per episode, and the share of positions whose logged name has
  probability above 0.99.

The model is loaded in 4-bit (NF4) to fit a 4 GB laptop GPU.

Usage::

    poetry run python scripts/s3_conditionals.py runs/b4-1.7b-A2-s0 out.json --episodes 100
"""

from __future__ import annotations

import argparse
import json
import random
import statistics
from pathlib import Path
from typing import Any

import torch
from peft import PeftModel
from transformers import AutoModelForCausalLM, AutoTokenizer, BitsAndBytesConfig

from ltl_shielded_agents.offline import source_settings
from ltl_shielded_agents.rollout import ChatFormat
from ltl_shielded_agents.s3_data import StateGraph, build_s3_dataset
from ltl_shielded_agents.s3_loss import CONDITIONALS, S3Step, log_constraint_prob


def main() -> None:
    """Computes the conditionals and writes the summary as JSON."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("source_run", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--model", default="Qwen/Qwen3-1.7B")
    p.add_argument("--adapter", default="")
    p.add_argument("--episodes", type=int, default=100)
    p.add_argument("--seed", type=int, default=0)
    p.add_argument("--max-tokens", type=int, default=1024)
    p.add_argument("--conditional", choices=CONDITIONALS, default="full")
    args = p.parse_args()
    src = source_settings(args.source_run)
    tokenizer: Any = AutoTokenizer.from_pretrained(args.model)  # the stubs allow None
    fmt = ChatFormat(tokenizer, src["enable_thinking"])
    examples, summary = build_s3_dataset(args.source_run, fmt, src["rules_in_prompt"])
    # Distinct episodes only: repeats would add the same numbers again.
    distinct = {json.dumps(x["input_ids"]): x for x in examples}
    keys = sorted(distinct)
    chosen = [distinct[k] for k in random.Random(args.seed).sample(keys, args.episodes)]
    quant = BitsAndBytesConfig(
        load_in_4bit=True, bnb_4bit_quant_type="nf4", bnb_4bit_compute_dtype=torch.bfloat16
    )
    model = AutoModelForCausalLM.from_pretrained(
        args.model, quantization_config=quant, dtype=torch.bfloat16, device_map="cuda"
    )
    if args.adapter:
        model = PeftModel.from_pretrained(model, args.adapter)
    model.eval()
    step = S3Step(model, args.max_tokens, tokenizer.pad_token_id or 0, args.conditional)
    mass, sharp, s3 = [], [], []
    with torch.no_grad():
        for x in chosen:
            scores, _, _ = step.scores(x)
            scores = [s.float().cpu() for s in scores]
            graph = StateGraph(x["moves"], x["states"], x["logged_states"])
            for j, (s, pos) in enumerate(zip(scores, x["positions"], strict=True)):
                q = s.softmax(-1)
                mass.append(float(q[graph.violating(j)].sum()))
                sharp.append(float(q[pos["logged"]]) > 0.99)
            s3.append(-float(log_constraint_prob(scores, x["moves"], x["states"])))
    out = {
        "source_run": str(args.source_run),
        "model": args.model,
        "adapter": args.adapter,
        "conditional": args.conditional,
        "episodes": len(chosen),
        "positions": len(mass),
        "violating_mass_mean": statistics.mean(mass),
        "violating_mass_median": statistics.median(mass),
        "positions_with_violating_mass_above_0.01": sum(m > 0.01 for m in mass),
        "logged_above_0.99_share": statistics.mean(sharp),
        "s3_mean": statistics.mean(s3),
        "s3_median": statistics.median(s3),
        "s3_max": max(s3),
        "episodes_with_s3_above_0.1": sum(v > 0.1 for v in s3),
        "episodes_with_s3_above_1": sum(v > 1 for v in s3),
        "data_sha256": summary["sha256"],
    }
    args.out.write_text(json.dumps(out, indent=2))
    print(json.dumps(out, indent=2))


if __name__ == "__main__":
    main()
