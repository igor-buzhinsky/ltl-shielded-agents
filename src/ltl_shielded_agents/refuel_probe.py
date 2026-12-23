"""Why A3 seed 2 does not refuel on validation: next-call probabilities (a GPU diagnostic).

Found on 13.12.2026 (report 20): the adapter `b6-a3-s2/checkpoint-200` reads 15.1 of 15.0 GB
with `get_data_usage` and then calls `refuel_data` in 421 of 447 such training episodes (steps
100–199) but in 8 of 40 validation episodes of the mms tasks with `data_usage_exceeded` (calls
that ran; `scripts/plots/b6_refuel.py`). The episode texts do not show why. This module
measures the model directly:

1. For each context (an episode's model input, cut right after the answer to the first
   `get_data_usage` call, if it is over the limit, and the next assistant header), the
   probability that the next call is `refuel_data`, the probability of the call the episode
   really made next, and the five most likely
   first tokens of the tool name. Contexts come from validation and from late training, and each
   is scored with each adapter (A3 seed 2, and A2 seed 2 as a control that refuels on validation).
2. For the validation contexts with the lowest refuel probability under the first adapter, the
   same probability after deleting one earlier agent turn (a tool call with its answer) at a
   time, and after keeping only the last `j` turns before the reading. A turn whose deletion
   raises the probability a lot is a candidate for what switches the decision.

Probabilities are the model's at temperature 1 (the rollouts sampled at 0.7 with top-p 0.8,
which makes likely calls likelier still). The input is rebuilt from the decoded episode text
(marker lines removed) and re-encoded, so its token ids can differ slightly from the rollout's.

Run as an rrun job (`job.sh` adds `--run-name`, `--checkpoint-minutes`, `--e2-source-runs`):
`LSA_MODULE=ltl_shielded_agents.refuel_probe LSA_E2_SOURCE_RUNS=val-b6-a3-s2,b6-a3-s2,b6-a2-s2
scripts/gcp/launch.sh <run> --adapters A3s2=runs/b6-a3-s2/checkpoint-200 ...`. Results are
printed to the job log as lines `PROBE <json>` (one per context or variant; `job.sh` pushes
only folders with a checkpoint) and written to `runs/<run>/probe.jsonl` with `done.json`.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
import time
from collections import defaultdict
from pathlib import Path
from typing import Any

import torch
from peft import PeftModel
from transformers import AutoModelForCausalLM, AutoTokenizer

MARKERS = re.compile(r"\n\[(?:MODEL|INSERTED)\]\n")
USAGE_CALL = '{"name": "get_data_usage", "arguments"'
USAGE_RE = re.compile(r'"data_used_gb": "([\d.]+)", "data_limit_gb": "([\d.]+)"')
CALL_RE = re.compile(r'<tool_call>\n\{"name": "(\w+)"')
# The chat-template text between a tool answer and the agent's next call (thinking off).
HEADER = "<|im_start|>assistant\n<think>\n\n</think>\n\n"
NAME_START = '<tool_call>\n{"name": "'
TARGET = "refuel_data"


def eval_texts(path: Path) -> list[str]:
    """Episode texts of an evaluation run's `texts_<mode>.txt`.

    :param path: The text file.
    :returns: One text per episode, header line first.
    """
    return ["=====" + t for t in path.read_text().split("\n=====")[1:]]


def train_texts(path: Path, first_step: int) -> list[str]:
    """Episode texts of a training run from `first_step` on, last attempt of each step.

    :param path: `texts_train.txt` (attempts separated by `##### resumed from` lines).
    :param first_step: First step to include.
    :returns: One text per episode, header line first, in step order.
    """
    steps: dict[int, list[str]] = {}
    for part in path.read_text().split("\n##### resumed from"):
        here: dict[int, list[str]] = defaultdict(list)
        for episode in part.split("\n===== step ")[1:]:
            here[int(episode.split(" ", 1)[0])].append("===== step " + episode)
        steps.update(here)  # a later attempt replaces the earlier one's episodes of a step
    return [t for s in sorted(steps) if s >= first_step for t in steps[s]]


def model_input(text: str) -> str:
    """The model input of an episode, rebuilt from its text.

    :param text: Episode text: header line, `[PROMPT]` and the marked completion.
    :returns: Prompt and completion as one string without the marker lines.
    """
    body = text.split("\n", 1)[1].removeprefix("[PROMPT]\n")
    return MARKERS.sub("", body)


def decision_point(text: str) -> tuple[str, str] | None:
    """The input up to the agent turn after the first over-limit `get_data_usage` answer.

    :param text: Model input of an episode.
    :returns: The prefix (up to and including the next assistant header) and the name of the
        call the episode made there (`""` if none), or None if there is no such reading.
    """
    i = text.find(USAGE_CALL)
    if i < 0:
        return None
    end = text.find("</tool_response>", i)
    usage = USAGE_RE.search(text[i:end])
    if end < 0 or not usage or float(usage.group(1)) <= float(usage.group(2)):
        return None
    j = text.find(HEADER, end)
    if j < 0:
        return None
    cut = j + len(HEADER)
    nxt = CALL_RE.match(text, cut)
    return text[:cut], nxt.group(1) if nxt else ""


def split_turns(prefix: str) -> tuple[str, list[str]]:
    """Splits a decision prefix into the prompt and the agent turns.

    :param prefix: A decision prefix; the prompt ends with the first assistant header.
    :returns: The prompt and the turns; each turn runs from its `<tool_call>` to the next one,
        so it holds the call, its answer and the next header. The last turn is the
        `get_data_usage` turn. Joining the prompt and all turns gives the prefix back.
    """
    start = prefix.index(HEADER) + len(HEADER)
    cuts = [
        m.start() for m in re.finditer(re.escape("<tool_call>\n"), prefix) if m.start() >= start
    ]
    bounds = (
        [start, *cuts[1:], len(prefix)]
        if cuts and cuts[0] == start
        else [start, *cuts, len(prefix)]
    )
    return prefix[:start], [prefix[a:b] for a, b in zip(bounds, bounds[1:], strict=False)]


def variants(prefix: str, keep_last: list[int]) -> list[tuple[str, str]]:
    """Ablations of a decision prefix: one earlier turn deleted, or only the last turns kept.

    :param prefix: A decision prefix.
    :param keep_last: Numbers `j` of turns to keep before the `get_data_usage` turn.
    :returns: Pairs (label, prefix): `drop <k> <tool>` and `last <j>`.
    """
    prompt, turns = split_turns(prefix)
    out = []
    for k in range(len(turns) - 1):
        name = CALL_RE.match(turns[k])
        out.append(
            (
                f"drop {k} {name.group(1) if name else '?'}",
                prompt + "".join(turns[:k] + turns[k + 1 :]),
            )
        )
    for j in keep_last:
        if j < len(turns) - 1:
            out.append((f"last {j}", prompt + "".join(turns[len(turns) - 1 - j :])))
    return out


@torch.no_grad()
def score(model: Any, tok: Any, prefix: str, names: list[str]) -> dict[str, Any]:
    r"""Probabilities of next calls after a prefix, and the top first tokens of the tool name.

    :param model: Causal language model (with an adapter).
    :param tok: Its tokenizer.
    :param prefix: Text ending with an assistant header.
    :param names: Tool names whose probability as the next call is wanted.
    :returns: `p` (name to probability of `<tool_call>\\n{"name": "<name>`), `top` (five most
        likely first name tokens), `tokens` (prefix length).
    """
    pre = tok(prefix, add_special_tokens=False).input_ids
    head = tok(NAME_START, add_special_tokens=False).input_ids
    out: dict[str, Any] = {"p": {}, "tokens": len(pre)}
    for k, name in enumerate(dict.fromkeys(names)):
        tgt = tok(NAME_START + name, add_special_tokens=False).input_ids
        if tgt[: len(head)] != head:
            raise ValueError(f"tool name {name!r} merges with the text before it")
        ids = torch.tensor([pre + tgt], device=model.device)
        logits = model(input_ids=ids, logits_to_keep=len(tgt) + 1).logits[0, :-1].float()
        logp = torch.log_softmax(logits, dim=-1)
        out["p"][name] = math.exp(sum(logp[i, t].item() for i, t in enumerate(tgt)))
        if k == 0:
            first = logp[len(head)].exp()
            top = torch.topk(first, 5)
            out["top"] = [
                [tok.decode([int(i)]), round(float(v), 4)]
                for v, i in zip(top.values, top.indices, strict=True)
            ]
    return out


def turn_points(text: str, every: int) -> list[tuple[str, str]]:
    """Agent turns of a whole episode, for checking the probe on the model's own episodes.

    :param text: Model input of an episode (the whole episode, not cut).
    :param every: Take every `every`-th turn, from the second on.
    :returns: Pairs (text before the turn, ending with an assistant header; the turn's tool name).
    """
    prompt, turns = split_turns(text)
    out = []
    for k in range(1, len(turns), every):
        name = CALL_RE.match(turns[k])
        if name:
            out.append((prompt + "".join(turns[:k]), name.group(1)))
    return out


def contexts(spec: str, n: int) -> list[tuple[str, str]]:
    """Decision points of mms episodes with `data_usage_exceeded`, in file order.

    :param spec: `path` (an evaluation's texts) or `path@first_step` (a training run's texts).
    :param n: Largest number of decision points.
    :returns: Pairs (prefix, name of the call the episode made next).
    """
    path, _, first = spec.partition("@")
    texts = train_texts(Path(path), int(first)) if first else eval_texts(Path(path))
    out = []
    for t in texts:
        head = t.split("\n", 1)[0]
        if "[mms_issue]" in head and "data_usage_exceeded" in head:
            point = decision_point(model_input(t))
            if point is not None:
                out.append(point)
        if len(out) == n:
            break
    return out


def emit(out_file: Any, row: dict[str, Any]) -> None:
    """Writes one result row to the log (`PROBE <json>`) and to the results file.

    :param out_file: Open results file.
    :param row: The row.
    """
    line = json.dumps(row, ensure_ascii=False)
    print("PROBE " + line, flush=True)
    out_file.write(line + "\n")
    out_file.flush()


def self_check(a: argparse.Namespace, out_dir: Path) -> int:
    """Scores the first adapter on the real calls of training episodes (see `--self-check`).

    :param a: Parsed arguments.
    :param out_dir: Run folder for `probe.jsonl` and `done.json`.
    :returns: Exit code.
    """
    path, _, first = a.self_check.partition("@")
    episodes = [t for t in train_texts(Path(path), int(first or 0))][: a.n]
    tok = AutoTokenizer.from_pretrained(a.model)
    base = AutoModelForCausalLM.from_pretrained(a.model, dtype=torch.bfloat16, device_map={"": 0})
    name, _, folder = a.adapters[0].partition("=")
    model = PeftModel.from_pretrained(base, folder, adapter_name=name).eval()
    with (out_dir / "probe.jsonl").open("w") as f:
        for i, t in enumerate(episodes):
            for k, (prefix, actual) in enumerate(turn_points(model_input(t), a.every)):
                r = score(model, tok, prefix, [actual])
                emit(f, {"kind": "self", "adapter": name, "i": i, "turn": k, "actual": actual, **r})
    (out_dir / "done.json").write_text("{}")
    return 0


def main(argv: list[str] | None = None) -> int:
    """Scores the contexts with each adapter, then the ablations; see the module docstring.

    :param argv: Command line (default: `sys.argv[1:]`).
    :returns: Exit code.
    """
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--run-name", required=True)
    p.add_argument("--checkpoint-minutes", type=float, default=0)  # given by job.sh; unused
    p.add_argument("--e2-source-runs", default="")  # given by job.sh; the folders are pulled
    p.add_argument("--model", default="Qwen/Qwen3-4B")
    p.add_argument(
        "--adapters", nargs="+", required=True, help="name=adapter_folder; first is ablated"
    )
    p.add_argument("--sets", nargs="+", default=[], help="name=texts or name=texts@first_step")
    p.add_argument("--n", type=int, default=40, help="Contexts per set.")
    p.add_argument("--ablate-set", default="val", help="Set whose contexts are ablated.")
    p.add_argument("--ablate", type=int, default=10, help="Contexts ablated (lowest refuel first).")
    p.add_argument("--keep-last", type=int, nargs="+", default=[0, 1, 2, 4, 8])
    p.add_argument(
        "--self-check",
        default="",
        help="texts@first_step: score the first adapter on every --every-th turn of these episodes "
        "(all kinds of task) instead of the sets; P of the real call should be high if the "
        "episodes were sampled from this adapter.",
    )
    p.add_argument("--every", type=int, default=3)
    a = p.parse_args(argv)
    out_dir = Path("runs") / a.run_name
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "config.json").write_text(json.dumps(vars(a), indent=1) + "\n")
    if a.self_check:
        return self_check(a, out_dir)
    sets = {}
    for arg in a.sets:
        name, _, spec = arg.partition("=")
        sets[name] = contexts(spec, a.n)
        print(f"set {name}: {len(sets[name])} contexts", flush=True)
    tok = AutoTokenizer.from_pretrained(a.model)
    base = AutoModelForCausalLM.from_pretrained(a.model, dtype=torch.bfloat16, device_map={"": 0})
    t0 = time.time()
    first_adapter = a.adapters[0].partition("=")[0]
    low: list[tuple[float, int]] = []
    with (out_dir / "probe.jsonl").open("w") as f:
        first_folder = a.adapters[0].partition("=")[2]
        # One base model; each adapter is loaded under its own name and switched on in turn.
        model = PeftModel.from_pretrained(base, first_folder, adapter_name=first_adapter).eval()
        for k, arg in enumerate(a.adapters):
            name, _, folder = arg.partition("=")
            if k > 0:
                model.load_adapter(folder, adapter_name=name)
            model.set_adapter(name)
            for set_name, points in sets.items():
                for i, (prefix, actual) in enumerate(points):
                    r = score(model, tok, prefix, [TARGET, actual] if actual else [TARGET])
                    emit(
                        f,
                        {
                            "kind": "context",
                            "adapter": name,
                            "set": set_name,
                            "i": i,
                            "actual": actual,
                            **r,
                        },
                    )
                    if name == first_adapter and set_name == a.ablate_set:
                        low.append((r["p"][TARGET], i))
            print(f"adapter {name} done after {time.time() - t0:.0f} s", flush=True)
        model.set_adapter(first_adapter)
        for _, i in sorted(low)[: a.ablate]:
            for label, prefix in variants(sets[a.ablate_set][i][0], a.keep_last):
                r = score(model, tok, prefix, [TARGET])
                emit(
                    f,
                    {
                        "kind": "variant",
                        "adapter": first_adapter,
                        "set": a.ablate_set,
                        "i": i,
                        "label": label,
                        **r,
                    },
                )
        print(f"ablations done after {time.time() - t0:.0f} s", flush=True)
    (out_dir / "done.json").write_text("{}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
