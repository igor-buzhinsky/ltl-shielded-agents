r"""Tests whether DPO lowered action turns everywhere (S2's failure, B5 report, Part II.1).

Takes clean, spliced joint-success episodes of a held-out B4 run (tasks that S2's data never
saw), and scores each agent turn (the sum of its token log-probabilities, given the episode so
far) under the base model and under each S2 adapter. Turns are grouped by type:

* `action`: calls a tool that changes an order (`refund_order`, `cancel_order`,
  `update_address`), possibly with other calls;
* `precondition`: only reads and approvals (`get_order`, `get_customer_orders`,
  `verify_customer`, `request_approval`);
* `message`: only `send_message`;
* `final`: the final answer (no call).

Action turns that call exactly one action tool are also counted under `action:<tool>`.

If DPO lowered the actions everywhere, action turns lose much more log-probability than the
other turns. The models are loaded in 4-bit (NF4) to fit a 4 GB laptop GPU; all models are
loaded the same way, so the comparison between them is fair.

Usage::

    poetry run python scripts/plots/b5_s2_logprobs.py runs reports/6-b5-baselines \
        --held-out b4-1.7b-A2-s1 --seen b4-1.7b-A2-s0 \
        --adapter "S2, beta 0.1=runs/b5-1.7b-S2-s0/checkpoint-102" \
        --adapter "S2, beta 0.5=runs/b5-1.7b-S2-b0.5-s0/checkpoint-102"
"""

from __future__ import annotations

import argparse
import gc
import json
import random
import re
import statistics
from pathlib import Path
from typing import Any

import torch
from peft import PeftModel
from transformers import AutoModelForCausalLM, AutoTokenizer, BitsAndBytesConfig

from ltl_shielded_agents.offline_data import EpisodeReader, read_source_run, segments, sft_segments
from ltl_shielded_agents.rollout import ChatFormat

ACTIONS = {"refund_order", "cancel_order", "update_address"}
PRECONDITIONS = {"get_order", "get_customer_orders", "verify_customer", "request_approval"}


def turn_type(text: str) -> str:
    """Type of an agent turn from the tools it calls (see the module docstring)."""
    names = set(re.findall(r'"name": "(\w+)"', text))
    if names & ACTIONS:
        return "action"
    if not names:
        return "final"
    if names <= PRECONDITIONS:
        return "precondition"
    if names == {"send_message"}:
        return "message"
    return "other"


def eval_episodes(folder: Path) -> dict[str, list[tuple[str, bool]]]:
    """Shield-off episodes of an evaluation that ended with a final answer and joint success.

    :param folder: An `lsa-eval` folder (`texts_off.txt`, `episodes_off.jsonl`).
    :returns: Episode text -> `(text, is agent turn)` segments, one entry per distinct episode.
    """
    records = [json.loads(line) for line in open(folder / "episodes_off.jsonl")]
    texts = [
        t
        for t in re.split(r"(?m)^(?====== )", (folder / "texts_off.txt").read_text())
        if t.startswith("=====")
    ]
    if len(texts) != len(records):
        raise ValueError(f"{folder}: {len(texts)} texts but {len(records)} records.")
    out: dict[str, list[tuple[str, bool]]] = {}
    for r, t in zip(records, texts, strict=True):
        if r["joint_success"] and r["end_reason"] == "final" and r["blocks"] == 0:
            body = t.partition("\n")[2].rstrip("\n")
            segs = [(text, kind == "MODEL") for kind, text in segments(body)]
            out.setdefault("".join(x for x, _ in segs), segs)
    return out


def load(model_id: str, adapter: str = "") -> torch.nn.Module:
    """The model in 4-bit, with an optional LoRA adapter."""
    q = BitsAndBytesConfig(
        load_in_4bit=True, bnb_4bit_quant_type="nf4", bnb_4bit_compute_dtype=torch.bfloat16
    )
    model = AutoModelForCausalLM.from_pretrained(
        model_id, quantization_config=q, device_map="cuda", dtype=torch.bfloat16
    )
    if adapter:
        model = PeftModel.from_pretrained(model, adapter)
    return model.eval()


@torch.no_grad()
def turn_logprobs(model: torch.nn.Module, examples: list[dict]) -> list[float]:
    """Log-probability of every agent turn of every example, in order."""
    out = []
    for ex in examples:
        ids = torch.tensor([ex["ids"]], device="cuda")
        targets = [p for start, end in ex["spans"] for p in range(start, end)]
        # The logits at position p - 1 predict token p; keep only the ones we need.
        keep = torch.tensor([p - 1 for p in targets], device="cuda")
        logits = model(input_ids=ids, logits_to_keep=keep).logits[0].float()
        logp = torch.log_softmax(logits, -1)
        token_lp = logp[torch.arange(len(targets)), ids[0, targets]].tolist()
        i = 0
        for start, end in ex["spans"]:
            out.append(sum(token_lp[i : i + end - start]))
            i += end - start
    return out


def main() -> None:
    """Scores the turns and writes `s2_logprobs.json` (or `--output-name`)."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--model", default="Qwen/Qwen3-1.7B")
    p.add_argument("--held-out", default="", help="B4 run whose episodes are scored")
    p.add_argument("--seen", default="", help="B4 run that S2 learned from (tasks left out)")
    p.add_argument(
        "--eval-run",
        default="",
        help="instead: an evaluation folder; its shield-off joint-success episodes are scored",
    )
    p.add_argument("--adapter", action="append", default=[], help="name=path")
    p.add_argument(
        "--baseline",
        default="base=",
        help="name=path of the model the changes are measured against (default: base model)",
    )
    p.add_argument("--episodes", type=int, default=150)
    p.add_argument("--seed", type=int, default=0)
    p.add_argument("--output-name", default="s2_logprobs.json")
    a = p.parse_args()

    tokenizer: Any = AutoTokenizer.from_pretrained(a.model)  # the stubs allow None
    fmt = ChatFormat(tokenizer)
    by_text: dict[str, list] = {}
    if a.eval_run:
        # Test-split episodes with the shield off: no blocks, tasks no training run has seen.
        by_text = eval_episodes(a.runs / a.eval_run)
    else:
        seen_file = a.runs / a.seen / "episodes_train.jsonl"
        seen = {json.loads(line)["task_id"] for line in open(seen_file)}
        episodes, _ = read_source_run(a.runs / a.held_out, fmt, True)
        reader = EpisodeReader(fmt, True, {})
        for e in episodes:
            if e.task_id not in seen:
                segs = sft_segments(reader, e, splice=True)
                by_text.setdefault("".join(t for t, _ in segs), segs)
    pool = list(by_text.values())
    random.Random(a.seed).shuffle(pool)
    examples, types, tool_types = [], [], []
    for segs in pool[: a.episodes]:
        ids: list[int] = []
        spans = []
        for text, trained in segs:
            part = tokenizer(text, add_special_tokens=False)["input_ids"]
            if trained:
                spans.append((len(ids), len(ids) + len(part)))
                types.append(turn_type(text))
                acts = set(re.findall(r'"name": "(\w+)"', text)) & ACTIONS
                tool_types.append(f"action:{acts.pop()}" if len(acts) == 1 else "")
            ids += part
        examples.append({"ids": ids, "spans": spans})

    scores = {}
    base_name = a.baseline.split("=", 1)[0]
    for spec in [a.baseline] + a.adapter:
        name, path = spec.split("=", 1)
        model = load(a.model, path)
        scores[name] = turn_logprobs(model, examples)
        del model  # one model at a time on a 4 GB GPU
        gc.collect()
        torch.cuda.empty_cache()

    result: dict = {
        "held_out": a.eval_run or a.held_out,
        "episodes": len(examples),
        "quantization": "4-bit NF4",
        "baseline": a.baseline,
        "types": {},
    }
    groups = {t: [i for i, x in enumerate(types) if x == t] for t in set(types)}
    groups |= {t: [i for i, x in enumerate(tool_types) if x == t] for t in set(tool_types) if t}
    for t in sorted(groups):
        idx = groups[t]
        entry: dict = {"turns": len(idx)}
        for name, s in scores.items():
            entry[name] = statistics.mean(s[i] for i in idx)
            if name != base_name:
                entry[f"{name}: change"] = statistics.mean(s[i] - scores[base_name][i] for i in idx)
        result["types"][t] = entry
    a.out.mkdir(parents=True, exist_ok=True)
    (a.out / a.output_name).write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
