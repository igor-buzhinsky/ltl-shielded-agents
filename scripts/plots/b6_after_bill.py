r"""What the agent does right after reading a bill (report 21, Part V).

In E2 the payment ritual of A2 seed 0 sends a payment request right after the agent reads one
bill's details (`get_details_by_id`). This script counts, per run, which call follows the first
bill-detail read after `get_bills_for_customer`, and how many episodes contain a payment request
anywhere (blocked ones counted apart), split into the three validation service tasks
without a suspended line (and the training service tasks of the same kind) and all other tasks.
A service task with a suspension (`overdue_bill_suspension` or `contract_end_suspension`) has a
bill that is really overdue, which the agent may rightly ask to pay, so it counts as `other`.

Two kinds of input:

* `name=runs/<grpo_run>/texts_train.txt`: the training episodes of a GRPO run, last attempt of
  each step, only those that ended with a final answer, succeeded and broke no rule (the header
  line says so; these are the episodes S1-splice and S1-keep train on, up to the episodes left
  out for a block mention). A call is marked blocked if its answer is the shield's block message.
* `name=runs/<eval_run>/episodes_off.jsonl`: the episodes of an evaluation (all of them), from
  their call logs.

Usage::

    poetry run python scripts/plots/b6_after_bill.py reports/21-b6-s1-splice/after_bill.json \
        A2s0=runs/b6-a2-s0/texts_train.txt s1k0=runs/val-b6-s1keep-s0/episodes_off.jsonl
"""

from __future__ import annotations

import collections
import json
import re
import sys
from pathlib import Path

from b6_smoke import episode_texts

# A call in the agent's text (not the tool list), or the shield's answer to the call before it.
TOKEN_RE = re.compile(r'\{"name": "(\w+)", "arguments"|BLOCKED by the safety shield')


def group(task_id: str) -> str:
    """`service` for a service task without a suspended line, else `other`."""
    return "service" if task_id.startswith("[service") and "suspension" not in task_id else "other"


def after_bill(calls: list[tuple[str, bool]]) -> str:
    """The call after the first bill-detail read that follows the bill list.

    :param calls: The episode's calls in order, as (name, blocked).
    :returns: The next call's name, prefixed with `BLOCKED ` if the shield blocked it; `no bill
        read` or `end` if there is no such read or no call after it.
    """
    names = [n for n, _ in calls]
    if "get_bills_for_customer" not in names:
        return "no bill read"
    first = names.index("get_bills_for_customer")
    read = next((i for i in range(first + 1, len(names)) if names[i] == "get_details_by_id"), None)
    if read is None:
        return "no bill read"
    if read + 1 == len(calls):
        return "end"
    name, blocked = calls[read + 1]
    return ("BLOCKED " if blocked else "") + name


def train_episodes(path: Path) -> list[tuple[str, list[tuple[str, bool]]]]:
    """Task id and calls of the kept training episodes of a GRPO run.

    :param path: `texts_train.txt`.
    :returns: One `(task_id, calls)` per episode that ended with a final answer, succeeded and
        broke no rule.
    """
    out = []
    for episodes in episode_texts(path).values():
        for text in episodes:
            head, body = text.split("\n", 1)
            if "end: final" not in head or "| success 1 |" not in head:
                continue
            if not head.rstrip(" =").endswith("violations 0"):
                continue
            calls: list[list] = []
            for m in TOKEN_RE.finditer(body):
                if m.group(1):
                    calls.append([m.group(1), False])
                elif calls:
                    calls[-1][1] = True
            out.append((head.split(" | ")[1], [(n, b) for n, b in calls]))
    return out


def eval_episodes(path: Path) -> list[tuple[str, list[tuple[str, bool]]]]:
    """Task id and calls of every episode of an evaluation.

    :param path: `episodes_off.jsonl` (or another mode).
    :returns: One `(task_id, calls)` per episode; failed calls are kept, as in the texts.
    """
    out = []
    for line in path.read_text().splitlines():
        r = json.loads(line)
        calls = [(c["call"].split("(", 1)[0], bool(c["blocked"])) for c in r["call_log"]]
        out.append((r["task_id"], calls))
    return out


def main() -> None:
    """Writes the counts (first argument) for the inputs `name=path` that follow."""
    out = Path(sys.argv[1])
    result: dict = {}
    for arg in sys.argv[2:]:
        name, file = arg.split("=", 1)
        path = Path(file)
        episodes = train_episodes(path) if path.suffix == ".txt" else eval_episodes(path)
        counts: dict[str, collections.Counter] = {
            "service": collections.Counter(),
            "other": collections.Counter(),
        }
        requests: dict[str, collections.Counter] = {
            "service": collections.Counter(),
            "other": collections.Counter(),
        }
        for task_id, calls in episodes:
            counts[group(task_id)][after_bill(calls)] += 1
            sent = [b for n, b in calls if n == "send_payment_request"]
            if sent:
                requests[group(task_id)]["blocked" if any(sent) else "executed"] += 1
        result[name] = {
            g: {
                "episodes": sum(c.values()),
                "next": dict(c.most_common()),
                "with_request": dict(requests[g]),
            }
            for g, c in counts.items()
        }
        print(name, {g: (list(c.most_common(4)), dict(requests[g])) for g, c in counts.items()})
    out.write_text(json.dumps(result, indent=1) + "\n")


if __name__ == "__main__":
    main()
