r"""Lists the failed tool calls in the text logs of E2 runs, and every call of two phone tools.

A failed call is a call whose logged result is an error text. For a tool exception the shield
treats it as a call without effect (`Shield.failed`). The count is wider than the shield's:
it also has calls that never reach a tool or the shield (a tool name that does not exist,
arguments that do not fit the signature). This scan shows which tools fail and with which
messages, so that each kind can be checked in the τ²-bench code: does the tool fail before it
changes anything?

The second table is about the two phone tools that are known to change the phone's state and
then fail when an argument has the wrong type: `set_apn_settings` (argument not an object) and
`set_network_mode_preference` (argument not a string). It lists their calls by argument type
and by kind of result.

The scan only reads the logs. `e2_replay_hashes.py` runs the calls again and compares the
database hashes; it is the stronger check.

Usage (without logs: the E2 runs of `e2_text_logs.RUN_GLOBS` in `runs/`)::

    poetry run python scripts/e2_failed_calls.py runs/test-b6-a3-s2/texts_*.txt
"""

from __future__ import annotations

import argparse
import json
import re
from collections import Counter
from typing import Any

from e2_text_logs import default_logs, episodes, logged_calls

# A tool exception is logged as the text of the dictionary `{"error": message}`
# (`rollout.run_tool_calls`).
ERROR_RE = re.compile(r"^\{'error': ")
BLOCKED = "BLOCKED by the safety shield."
# The tools of the second table, with the argument that τ²-bench stores before it is checked.
STORED_ARGUMENT = {"set_apn_settings": "apn_settings", "set_network_mode_preference": "mode"}
# Ids and numbers differ between calls of one kind: replace them in the messages.
NUMBER_RE = re.compile(r"[A-Z]?\d[\d\-.]*")


def result_kind(result: str) -> str:
    """Blocked, failed or executed, read from the logged result of a call.

    :param result: The logged result.
    :returns: `blocked`, `failed` or `executed`.
    """
    if result.startswith(BLOCKED):
        return "blocked"
    return "failed" if ERROR_RE.match(result) else "executed"


def argument_form(value: Any) -> str:
    """The type of a stored argument and a short form of its value.

    :param value: The argument as logged (parsed JSON).
    :returns: For an object its type and field names, else its type and value.
    """
    if isinstance(value, dict):
        return "object with " + ", ".join(sorted(value))
    return f"{type(value).__name__} {json.dumps(value)[:60]}"


def main() -> None:
    """Scans the given logs and prints the tables."""
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n\n")[0])
    parser.add_argument("logs", nargs="*", help="text logs of E2 runs (default: all in runs/)")
    args = parser.parse_args()
    logs = args.logs or default_logs()

    totals: Counter[str] = Counter()
    failed: Counter[tuple[str, str]] = Counter()
    stored: Counter[tuple[str, str, str]] = Counter()
    for path in logs:
        counts: Counter[str] = Counter(episodes=0, calls=0, failed=0, blocked=0)
        for _, body in episodes(path):
            counts["episodes"] += 1
            for call_text, result in logged_calls(body):
                call = json.loads(call_text)
                name = str(call.get("name"))
                kind = result_kind(result)
                counts["calls"] += 1
                if kind != "executed":
                    counts[kind] += 1
                if kind == "failed":
                    failed[(name, NUMBER_RE.sub("N", result)[:110])] += 1
                if name in STORED_ARGUMENT:
                    arguments = call.get("arguments")
                    form = "arguments are not an object"
                    if isinstance(arguments, dict):
                        form = argument_form(arguments.get(STORED_ARGUMENT[name], "<missing>"))
                    shown = result.splitlines()[0][:40] if kind == "executed" else kind
                    stored[(name, form, shown)] += 1
        print(path, dict(counts))
        totals.update(counts)

    print(f"\nTOTAL ({len(logs)} logs)", dict(totals))
    print("\nFailed calls by tool and message (N: an id or a number):")
    for (name, message), n in sorted(failed.items(), key=lambda item: (item[0][0], -item[1])):
        print(f"{n:7d}  {name}: {message}")
    print("\nCalls of the two tools by stored argument and result:")
    for (name, form, shown), n in sorted(stored.items()):
        print(f"{n:7d}  {name} | {form} | {shown}")


if __name__ == "__main__":
    main()
