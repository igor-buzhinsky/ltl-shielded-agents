r"""Checks S3's constraint probability against the shield on replayed B4 episodes.

For every kept episode of a source run, *with* its blocked calls, the positions are all calls
that did not fail. With the conditionals one-hot on the logged names, the probability of
"no call breaks a step rule" over the first j positions must be 1 if the shield blocked none
of the first j calls and 0 otherwise (`s3_loss.log_constraint_prob`, `s3_data.build_graph`).
The spliced episodes (S3's training data) must all get probability 1.

Usage::

    poetry run python scripts/s3_replay_check.py runs/b4-1.7b-A2-s0 runs/b4-1.7b-A2-s1
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import torch
from transformers import AutoTokenizer

from ltl_shielded_agents.envs.e1_generator import load_split
from ltl_shielded_agents.envs.e1_rules import build_spec
from ltl_shielded_agents.offline import source_settings
from ltl_shielded_agents.offline_data import EpisodeReader, read_source_run
from ltl_shielded_agents.rollout import ChatFormat
from ltl_shielded_agents.s3_data import CANDIDATES, ID_KEY, Slot, build_graph, s3_example
from ltl_shielded_agents.s3_loss import log_constraint_prob


def one_hot(slots: list[Slot]) -> list[torch.Tensor]:
    """Scores with all probability on the logged names.

    :param slots: The positions.
    :returns: Per position, 0 for the logged name and `-inf` for the others.
    """
    out = []
    for s in slots:
        x = torch.full((len(s.candidates),), float("-inf"))
        x[s.logged] = 0.0
        out.append(x)
    return out


def check_run(run: Path) -> dict[str, int]:
    """Checks all kept episodes of one source run.

    :param run: The source run folder.
    :returns: Counts of checked episodes, prefixes and mismatches.
    """
    src = source_settings(run)
    tokenizer = AutoTokenizer.from_pretrained(src["model"])
    fmt = ChatFormat(tokenizer, src["enable_thinking"])
    episodes, _ = read_source_run(run, fmt, src["rules_in_prompt"])
    tasks = {t["task_id"]: t for t in load_split("train")}
    reader = EpisodeReader(fmt, src["rules_in_prompt"], {})
    counts = {"episodes": 0, "with_blocks": 0, "prefixes": 0, "mismatches": 0, "spliced_not_1": 0}
    for e in episodes:
        spec = build_spec(tasks[e.task_id])
        slots, blocked = [], []
        for turn in e.turns:
            for c, b, f in zip(turn.calls, turn.blocked, turn.failed, strict=True):
                if f:
                    continue
                name = c["function"]["name"]
                key = ID_KEY[name]
                value = str(c["function"]["arguments"][key])
                slots.append(Slot(key, value, CANDIDATES[key], CANDIDATES[key].index(name)))
                blocked.append(b)
        graph = build_graph(spec, slots)
        scores = one_hot(slots)
        for j in range(1, len(slots) + 1):
            p = log_constraint_prob(scores[:j], graph.moves[:j], graph.states[:j]).exp().item()
            counts["prefixes"] += 1
            counts["mismatches"] += p != (0.0 if any(blocked[:j]) else 1.0)
        ex = s3_example(reader, e, spec, tokenizer)
        logged = [Slot("", "", tuple(p["turns"]), p["logged"]) for p in ex["positions"]]
        p = log_constraint_prob(one_hot(logged), ex["moves"], ex["states"]).exp().item()
        counts["spliced_not_1"] += p != 1.0
        counts["episodes"] += 1
        counts["with_blocks"] += any(blocked)
    return counts


def main() -> None:
    """Checks the given runs and prints the counts as JSON."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path, nargs="+")
    args = p.parse_args()
    print(json.dumps({str(r): check_run(r) for r in args.runs}, indent=2))


if __name__ == "__main__":
    main()
