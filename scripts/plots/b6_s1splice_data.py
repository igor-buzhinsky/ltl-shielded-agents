r"""Data of the S1-splice runs on E2 (report 21): what splicing keeps and removes.

For each source A2 run, rebuilds the S1-splice examples exactly as `lsa-offline --splice` does
(`offline_data.read_source_run`, `sft_segments`, `tokenize_segments`) and counts: kept and left-out
episodes, distinct examples, tasks, kept episodes per 50-step window, removed (blocked) calls by
tool and by rule, turns removed whole, and tokens. For A2 seed 0's payment ritual it also counts
the calls just before and after each removed `send_payment_request`. If the S1-splice run folder
is given, the counts are checked against the data summary that the run saved in `config.json`.

Usage::

    poetry run python scripts/plots/b6_s1splice_data.py reports/21-b6-s1-splice/data.json \
        s0=runs/b6-a2-s0:runs/b6-s1splice-s0 s1=runs/b6-a2-s1:runs/b6-s1splice-s1 \
        s2=runs/b6-a2-s2:runs/b6-s1splice-s2
"""

from __future__ import annotations

import collections
import json
import re
import statistics
import sys
from pathlib import Path

from transformers import AutoTokenizer

from ltl_shielded_agents.offline_data import (
    EpisodeReader,
    read_source_run,
    sft_segments,
    tokenize_segments,
)
from ltl_shielded_agents.rollout import ChatFormat

# The block message names the broken rules as "Rule R<k>:" (`shield.wrapper`).
RULE_RE = re.compile(r"Rule (R\d+):")


def source_stats(source: Path, sft_run: Path | None) -> dict:
    """Counts of one source run's S1-splice data.

    :param source: The A2 run folder.
    :param sft_run: The S1-splice run folder trained on it, or `None`.
    :returns: The counts.
    :raises ValueError: If the counts differ from the run's saved data summary.
    """
    config = json.loads((source / "config.json").read_text())["config"]
    fmt = ChatFormat(AutoTokenizer.from_pretrained(config["model"]), config["enable_thinking"])
    episodes, counts = read_source_run(source, fmt, config["rules_in_prompt"])
    reader = EpisodeReader(fmt, config["rules_in_prompt"], {})
    windows: collections.Counter[int] = collections.Counter()
    windows_blocks: collections.Counter[int] = collections.Counter()
    tools: collections.Counter[str] = collections.Counter()
    rules: collections.Counter[str] = collections.Counter()
    around: collections.Counter[str] = collections.Counter()
    distinct, tokens, trained = set(), [], []
    whole_turns = partial_turns = 0
    for e in episodes:
        w = min(e.step // 50, 3)
        windows[w] += 1
        windows_blocks[w] += e.blocks > 0
        ex = tokenize_segments(fmt.tokenizer, sft_segments(reader, e, splice=True))
        distinct.add((e.task_id, tuple(ex["input_ids"])))
        tokens.append(len(ex["input_ids"]))
        trained.append(sum(ex["assistant_masks"]))
        names = [
            c["function"]["name"] if c else "final" for t in e.turns for c in t.calls or [None]
        ]
        flags = [b for t in e.turns for b in (t.blocked or [False])]
        for t in e.turns:
            if not t.has_block:
                continue
            whole_turns += all(t.blocked)
            partial_turns += not all(t.blocked)
            for c, b, r in zip(t.calls, t.blocked, t.results, strict=True):
                if b:
                    tools[c["function"]["name"]] += 1
                    rules.update(set(RULE_RE.findall(r)))
        for i, (n, b) in enumerate(zip(names, flags, strict=True)):
            if b and n == "send_payment_request":
                before = names[i - 1] if i else "-"
                after = names[i + 1] if i + 1 < len(names) else "-"
                around[f"{before} > [request] > {after}"] += 1
    out = {
        "source": str(source),
        "episodes": counts,
        "kept": len(episodes),
        "distinct": len(distinct),
        "tasks": len({e.task_id for e in episodes}),
        "kept_with_blocks": sum(e.blocks > 0 for e in episodes),
        "kept_per_window50": [windows[i] for i in range(4)],
        "kept_with_blocks_per_window50": [windows_blocks[i] for i in range(4)],
        "removed_calls": sum(tools.values()),
        "removed_by_tool": dict(tools.most_common()),
        "removed_by_rule": dict(rules.most_common()),
        "turns_removed_whole": whole_turns,
        "turns_cut": partial_turns,
        "tokens_mean": statistics.mean(tokens),
        "tokens_max": max(tokens),
        "trained_tokens_mean": statistics.mean(trained),
        "tokens_total": sum(tokens),
        "around_removed_request": dict(around.most_common(5)),
    }
    if sft_run is not None:
        saved = json.loads((sft_run / "config.json").read_text())["data"]
        if (saved["examples"], saved["episodes"]) != (out["kept"], counts):
            raise ValueError(f"{sft_run}: saved data summary differs from the rebuilt data.")
        out["run_summary"] = {
            k: saved[k] for k in ("examples", "unique_examples", "tasks", "tokens", "sha256")
        }
    return out


def main(argv: list[str]) -> None:
    """Writes the counts of all given source runs.

    :param argv: Output JSON path, then `label=source[:sft_run]` items.
    """
    result = {}
    for item in argv[1:]:
        label, paths = item.split("=", 1)
        source, _, sft = paths.partition(":")
        result[label] = source_stats(Path(source), Path(sft) if sft else None)
        print(label, json.dumps({k: result[label][k] for k in ("kept", "distinct")}), flush=True)
    Path(argv[0]).write_text(json.dumps(result, indent=1))


if __name__ == "__main__":
    main(sys.argv[1:])
