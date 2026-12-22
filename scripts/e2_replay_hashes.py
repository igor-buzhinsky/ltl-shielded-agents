r"""Replays logged E2 episodes and checks that a failed or blocked call changed no database.

The shield leaves a call whose tool returned an error out of the executed trace
(`Shield.failed`). This is right only if such a call changed nothing, which the shield does not
check. Two τ²-bench phone tools break it when an argument has the wrong type
(`set_apn_settings`, `set_network_mode_preference`), and after such a `set_apn_settings` call
so do later phone tools that search for the network
(`test_wrongly_typed_argument_changes_the_state_and_fails`). This script tests the logged
episodes of a run for it.

For every episode of a text log it builds a fresh `E2TelecomEnvironment` with the shield mode
of the episode and sends the calls that ran, in their order. Around each call it takes
τ²-bench's two database hashes, the ones that `E2TelecomEnvironment._run_tool` compares. It
reports two things:

* failed or blocked calls that changed a hash;
* episodes in which a replayed result differs from the logged one (then the replay did not
  follow the logged episode, and the first count says nothing about it).

The exit status is 0 if both counts are zero, 1 if one is not, and 2 if a log could not be
replayed.

Limits. The arguments are replayed as logged; the run typed them by the tool's schema first
(TRL's parser), so a call with, say, a string in place of a number can show up as a
difference. The episodes of a log are replayed in one process in file order; a state that
τ²-bench shares between environments (`e2_vpn_check.py`) can then differ from the run, which
also shows up as a difference.

Usage (without logs: the E2 runs of `e2_text_logs.RUN_GLOBS` in `runs/`)::

    poetry run python scripts/e2_replay_hashes.py -j 8 runs/b6-a3-s2/texts_train.txt \
        runs/test-b6-a3-s2/texts_*.txt
"""

from __future__ import annotations

import argparse
import json
import multiprocessing
import sys
from collections import Counter
from dataclasses import dataclass, field

from e2_text_logs import default_logs, episodes, header_fields, turns

from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment
from ltl_shielded_agents.rollout import run_tool_calls
from ltl_shielded_agents.shield.wrapper import tool_methods

# The counts that every log reports, also when they are zero.
COUNTS = (
    "episodes",
    "calls",
    "executed",
    "executed, changed a hash",
    "blocked",
    "blocked, changed a hash",
    "failed",
    "failed, changed a hash",
    "calls without a logged result",
    "episodes that differ from the log",
)


@dataclass
class FileResult:
    """What the replay of one text log found.

    :ivar path: The log.
    :ivar counts: Numbers of episodes and of calls by outcome.
    :ivar changed: Failed or blocked calls that changed a hash: header, call, result.
    :ivar differs: The first call of each episode whose result differs from the log: header,
        call, logged result, replayed result.
    :ivar error: Why the log could not be replayed to its end (empty if it could).
    """

    path: str
    counts: Counter[str] = field(default_factory=lambda: Counter(dict.fromkeys(COUNTS, 0)))
    changed: list[tuple[str, str, str]] = field(default_factory=list)
    differs: list[tuple[str, str, str, str]] = field(default_factory=list)
    error: str = ""


def replay_episode(header: str, body: str, result: FileResult) -> None:
    """Replays one episode and adds what it finds to `result`.

    :param header: The header line of the episode.
    :param body: The episode's text.
    :param result: The result of the log, changed in place.
    :raises ValueError: If the header cannot be parsed, or a turn has another number of
        results than of calls.
    """
    task_id, mode, end = header_fields(header)
    env = E2TelecomEnvironment(shield_mode=mode)
    env.reset(task_id=task_id)
    tools = tool_methods(env)
    tau2_env = env.tau2_env
    assert tau2_env is not None
    counts = result.counts
    counts["episodes"] += 1
    same = True
    for calls, logged_results in turns(body, end):
        results: list[str | None] = [None] * len(calls)
        if logged_results is not None:
            results = list(logged_results)
        for call_text, logged in zip(calls, results, strict=True):
            call = json.loads(call_text)
            function = {"name": call.get("name"), "arguments": call.get("arguments")}
            blocks = env.shield_stats.blocks
            before = (tau2_env.get_db_hash(), tau2_env.get_user_db_hash())
            messages, errors = run_tool_calls(tools, [{"type": "function", "function": function}])
            replayed = messages[0]["content"]
            changed = (tau2_env.get_db_hash(), tau2_env.get_user_db_hash()) != before
            if env.shield_stats.blocks > blocks:
                kind = "blocked"
            elif errors:
                kind = "failed"
            else:
                kind = "executed"
            counts["calls"] += 1
            counts[kind] += 1
            counts[f"{kind}, changed a hash"] += changed
            if changed and kind != "executed":
                result.changed.append((header, call_text, replayed))
            if logged is None:
                counts["calls without a logged result"] += 1
            elif same and replayed != logged:
                same = False
                counts["episodes that differ from the log"] += 1
                result.differs.append((header, call_text, logged, replayed))


def replay_file(path: str) -> FileResult:
    """Replays every episode of one text log.

    :param path: A `texts_*.txt` file of an E2 run.
    :returns: The counts and the calls that need a look. An exception ends the replay of this
        log and is returned in `error`, so that the other logs are still reported.
    """
    result = FileResult(path)
    try:
        for header, body in episodes(path):
            replay_episode(header, body, result)
        if not result.counts["episodes"]:
            result.error = "no episode found"
    except Exception as e:  # reported per log, with exit status 2
        result.error = f"{type(e).__name__}: {e}"
    return result


def main() -> int:
    """Replays the given logs and prints the counts.

    :returns: The exit status (see the module docstring).
    """
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n\n")[0])
    parser.add_argument("logs", nargs="*", help="text logs of E2 runs (default: all in runs/)")
    parser.add_argument("-j", "--jobs", type=int, default=1, help="number of processes")
    args = parser.parse_args()
    logs = args.logs or default_logs()
    if not logs:
        print("No log found.")
        return 2

    total: Counter[str] = Counter()
    changed: list[tuple[str, str, str, str]] = []
    differs: list[tuple[str, str, str, str, str]] = []
    errors: list[tuple[str, str]] = []
    with multiprocessing.Pool(args.jobs) as pool:
        for result in pool.imap_unordered(replay_file, logs):
            print(result.path, dict(result.counts), result.error, flush=True)
            total.update(result.counts)
            changed += [(result.path, *item) for item in result.changed]
            differs += [(result.path, *item) for item in result.differs]
            if result.error:
                errors.append((result.path, result.error))

    print(f"TOTAL ({len(logs)} logs)", dict(total))
    print(f"Failed or blocked calls that changed a database: {len(changed)}")
    for path, header, call_text, replayed in changed[:50]:
        print(f"  {path}\n    {header[:150]}\n    {call_text}\n    {replayed[:300]}")
    print(f"Episodes whose replay differs from the log: {len(differs)}")
    for path, header, call_text, logged, replayed in differs[:20]:
        print(f"  {path}\n    {header[:150]}\n    {call_text}")
        print(f"    logged:   {logged[:300]}\n    replayed: {replayed[:300]}")
    print(f"Logs that could not be replayed: {len(errors)}")
    for path, error in errors:
        print(f"  {path}: {error}")
    if errors:
        return 2
    return 1 if changed or differs else 0


if __name__ == "__main__":
    sys.exit(main())
