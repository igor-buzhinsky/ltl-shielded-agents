r"""Composition of S2's block pairs (B5 report, Part II.6): which rule blocked the action.

Builds the DPO pairs of each A2 run with the code of S2's data (`dpo_pairs`) and counts the
anti-action pairs: the rejected turn calls an action tool (`refund_order`, `cancel_order`,
`update_address`) and the chosen turn does not. Each such pair is sorted by the rule that
blocked the action calls of the rejected turn:

* `approval`: only the rule "a refund of an order over $100 needs `request_approval` first";
* `ordering`: only the rules "look up the order with `get_order` first" and "verify the
  customer first";
* `other`: anything else or a mix.

For each group it also counts the distinct pairs and the first tool of the chosen turn.

Usage::

    poetry run python scripts/plots/b5_s2_pairs.py runs reports/6-b5-baselines 0 1 2
"""

from __future__ import annotations

import argparse
import collections
import json
import re
from pathlib import Path

from transformers import AutoTokenizer

from ltl_shielded_agents.envs.e1_rules import ORDER_WRITE_TOOLS
from ltl_shielded_agents.offline_data import EpisodeReader, dpo_pairs, read_source_run
from ltl_shielded_agents.rollout import ChatFormat

ACTIONS = set(ORDER_WRITE_TOOLS)


def tools(text: str) -> list[str]:
    """Names of the tools that a turn calls.

    :param text: The turn's text.
    :returns: Tool names, in call order.
    """
    return re.findall(r'"name": "(\w+)"', text)


def sentence_kind(sentence: str) -> str:
    """Kind of one rule sentence of a block message (see the module docstring).

    :param sentence: The text after "Rule <id>: ".
    :returns: `approval`, `ordering` or `other`.
    """
    if "costs more than" in sentence:
        return "approval"
    if "Look up an order" in sentence or "Verify the customer" in sentence:
        return "ordering"
    return "other"


def message_kinds(message: str) -> set[str]:
    """Kinds of all rules named in a block message.

    The shield writes one sentence "Rule <id>: <text>." per violated rule into one message, so
    each sentence is sorted on its own.

    :param message: The block message.
    :returns: The set of kinds.
    """
    return {sentence_kind(part) for part in re.split(r"Rule \w+: ", message)[1:]}


def composition(run_dir: Path, fmt: ChatFormat) -> dict:
    """Counts of the anti-action pairs of one A2 run, by rule kind.

    :param run_dir: The A2 run folder.
    :param fmt: Chat format of the policy.
    :returns: Rule kind -> pairs, distinct pairs, and counts of the chosen turn's first tool.
    """
    episodes, _ = read_source_run(run_dir, fmt, True)
    reader = EpisodeReader(fmt, True, {})
    pairs: dict[str, int] = collections.Counter()
    distinct: dict[str, set[str]] = collections.defaultdict(set)
    chosen: dict[str, collections.Counter] = collections.defaultdict(collections.Counter)
    for e in episodes:
        blocked_turns = [t for t in e.turns if t.has_block]
        for p, turn in zip(dpo_pairs(reader, e), blocked_turns, strict=True):
            if not set(tools(p["rejected"])) & ACTIONS or set(tools(p["chosen"])) & ACTIONS:
                continue
            kinds: set[str] = set()
            for result, blocked, call in zip(turn.results, turn.blocked, turn.calls, strict=True):
                if blocked and call["function"]["name"] in ACTIONS:
                    kinds |= message_kinds(result)
            kind = kinds.pop() if len(kinds) == 1 else "other"
            pairs[kind] += 1
            distinct[kind].add(p["prompt"] + p["chosen"] + p["rejected"])
            chosen[kind][(tools(p["chosen"]) or ["final answer"])[0]] += 1
    return {
        k: {"pairs": pairs[k], "distinct": len(distinct[k]), "chosen_first_tool": dict(chosen[k])}
        for k in sorted(pairs)
    }


def main() -> None:
    """Writes `s2_pairs.json`."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("seeds", nargs="+")
    p.add_argument("--model", default="Qwen/Qwen3-1.7B")
    a = p.parse_args()
    fmt = ChatFormat(AutoTokenizer.from_pretrained(a.model))
    result = {f"b4-1.7b-A2-s{s}": composition(a.runs / f"b4-1.7b-A2-s{s}", fmt) for s in a.seeds}
    (a.out / "s2_pairs.json").write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
