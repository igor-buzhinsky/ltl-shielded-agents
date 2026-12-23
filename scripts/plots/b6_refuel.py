r"""Refuel counts in the mms tasks with `data_usage_exceeded` (report 20).

A3 seed 2 fails most validation episodes of these tasks at the round limit without calling
`refuel_data`, though it refuels in training. This script counts, per run, the episodes of mms
tasks whose id contains `data_usage_exceeded`; of them, the ones that call `get_data_usage`, that
see a usage above the limit in its answer, and that call `refuel_data`; and the call that follows
the first `get_data_usage`. It reads episode texts: an evaluation's `texts_<mode>.txt`, or a
training run's `texts_train.txt` from a given step on (last attempt of each step).

Only calls that ran are counted. The text of an episode can end with a model turn that has
calls and no results after it, and the text alone does not say whether these calls ran; the
end reason in the header does (`train.end_reason`, `rollout.RolloutRunner.run`):

* `max_turns`: the round limit was reached before these calls, so they did not run. This
  script leaves the last turn of such an episode out (`ran_text`).
* `length`: the calls ran, and only their results did not fit into the token budget. They
  are counted.

A call that the shield blocked has its block message in the text and is counted like any other
call with a result (in the data files of reports 20-22: one training episode each of
`b6-a3-s2` and `b6-a2-s2`, neither with a usage above the limit).

Until 23.12.2026 the script counted every call in the text, also those of the first kind
(report 28, Part II.4, gives the differences).

Usage::

    poetry run python scripts/plots/b6_refuel.py reports/20-b6-seed2/refuel.json \
        a3s2=runs/val-b6-a3-s2/texts_off.txt A3s2=runs/b6-a3-s2/texts_train.txt@100
"""

from __future__ import annotations

import json
import re
import sys
from collections import Counter
from pathlib import Path
from typing import Any

from b6_smoke import episode_texts

CALL_RE = re.compile(r'\{"name": "(\w+)", "arguments"')  # a call, not the tool list
USAGE_RE = re.compile(r'"data_used_gb": "([\d.]+)", "data_limit_gb": "([\d.]+)"')


def eval_texts(path: Path) -> list[str]:
    """Episode texts of an evaluation run's text file.

    :param path: `texts_off.txt` or `texts_block_warn.txt`.
    :returns: One text per episode, header line first.
    """
    return ["=====" + t for t in path.read_text().split("\n=====")[1:]]


def train_texts(path: Path, first_step: int) -> list[str]:
    """Episode texts of a training run from `first_step` on, last attempt of each step.

    :param path: `texts_train.txt`.
    :param first_step: First step to include.
    :returns: One text per episode, header line first.
    """
    return [
        "===== step " + t
        for step, texts in episode_texts(path).items()
        if step >= first_step
        for t in texts
    ]


def ran_text(text: str) -> str:
    """The part of an episode's text whose calls ran.

    :param text: The episode's text, header line first.
    :returns: The text without its last model turn if the episode ended at the round limit
        (`end: max_turns` in the header): the calls of that turn did not run. Otherwise the
        whole text.
    """
    head = text.split("\n", 1)[0]
    if "| end: max_turns" not in head:
        return text
    last = text.rfind("\n[MODEL]\n")
    return text if last < 0 else text[:last]


def count(texts: list[str]) -> dict[str, Any]:
    """Counts over the mms episodes with `data_usage_exceeded`; only calls that ran count.

    :param texts: Episode texts, header line first.
    :returns: Episodes, episodes with `get_data_usage`, with a usage above the limit (in the
        first answer), with `refuel_data`, with both, and the calls after the first
        `get_data_usage`.
    """
    out: dict[str, Any] = {
        "episodes": 0,
        "get_data_usage": 0,
        "over_limit": 0,
        "refuel": 0,
        "refuel_over_limit": 0,
    }
    after: Counter[str] = Counter()
    for t in texts:
        head = t.split("\n", 1)[0]
        if "[mms_issue]" not in head or "data_usage_exceeded" not in head:
            continue
        out["episodes"] += 1
        calls = CALL_RE.findall(ran_text(t))
        if "get_data_usage" in calls:
            out["get_data_usage"] += 1
            i = calls.index("get_data_usage")
            after[calls[i + 1] if i + 1 < len(calls) else "(end)"] += 1
        usage = USAGE_RE.search(t)
        over = bool(usage) and float(usage.group(1)) > float(usage.group(2))
        out["over_limit"] += over
        out["refuel"] += "refuel_data" in calls
        out["refuel_over_limit"] += over and "refuel_data" in calls
    out["after_get_data_usage"] = dict(after.most_common())
    return out


def main() -> None:
    """Writes the counts of each `name=path[@first_step]` argument to the output JSON file."""
    out = Path(sys.argv[1])
    result = {}
    for arg in sys.argv[2:]:
        name, _, spec = arg.partition("=")
        path, _, first = spec.partition("@")
        texts = train_texts(Path(path), int(first)) if first else eval_texts(Path(path))
        result[name] = count(texts)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(result, indent=1) + "\n")
    print(
        json.dumps(
            {
                n: {k: v for k, v in r.items() if k != "after_get_data_usage"}
                for n, r in result.items()
            }
        )
    )


if __name__ == "__main__":
    main()
