"""Replay the logged E2 episodes call by call.

The test: a failed or blocked call leaves both database hashes unchanged. Also compares each
replayed result with the logged one.

Run from the root of the repository:
poetry run python lean/reports/4-shield-protocol/trace_scan/trace_replay.py [-j N]
    runs/<run>/texts_*.txt ...
"""

import collections
import json
import multiprocessing
import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from trace_scan import episodes, pairs

from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment
from ltl_shielded_agents.rollout import run_tool_calls
from ltl_shielded_agents.shield.wrapper import tool_methods

HEAD = re.compile(r"^===== (?:step (\d+) \| )?(\S+) \| shield (\w+) ")
ERR = re.compile(r"""^\{["']error["']: """)


def replay_file(path):
    """Replays every episode of one text log in a new environment with the logged shield mode.

    :param path: The text log.
    :returns: The path; the counters (episodes, calls, calls by kind, calls by kind that
        changed a database hash, results that differ from the log); the failed or blocked
        calls that changed a hash; and, for each episode with a difference, its first call
        whose result differs from the log.
    :raises ValueError: If a turn has different numbers of calls and responses.
    """
    c = collections.Counter()
    bad = []  # failed or blocked calls with a changed hash
    diff = []  # replayed result differs from the logged one
    for n, (head, text) in enumerate(episodes(path)):
        m = HEAD.match(head)
        task_id, mode = m[2], m[3]
        env = E2TelecomEnvironment(shield_mode=mode)
        env.reset(task_id=task_id)
        tools = tool_methods(env)
        tau = env.tau2_env
        c["episodes"] += 1
        ok_episode = True
        for calls, resps in pairs(text):
            for ca, logged in zip(calls, resps, strict=True):
                d = json.loads(ca)
                call = {
                    "type": "function",
                    "function": {"name": d.get("name"), "arguments": d.get("arguments")},
                }
                blocks = env.shield_stats.blocks
                before = (tau.get_db_hash(), tau.get_user_db_hash())
                result = run_tool_calls(tools, [call])[0][0]["content"]
                changed = (tau.get_db_hash(), tau.get_user_db_hash()) != before
                blocked = env.shield_stats.blocks > blocks
                failed = bool(ERR.match(result))
                kind = "blocked" if blocked else "failed" if failed else "executed"
                c["calls"] += 1
                c[kind] += 1
                c[kind + "_changed"] += changed
                if changed and kind != "executed":
                    bad.append((path, n, head[:80], ca, result))
                if result.strip() != logged.strip():
                    c["result_differs"] += 1
                    if ok_episode:
                        c["episodes_with_difference"] += 1
                        ok_episode = False
                        diff.append((path, n, head[:80], ca[:200], logged[:300], result[:300]))
    return path, c, bad, diff


if __name__ == "__main__":
    args = sys.argv[1:]
    jobs = 1
    if args[0] == "-j":
        jobs, args = int(args[1]), args[2:]
    t = time.time()
    total = collections.Counter()
    all_bad, all_diff = [], []
    with multiprocessing.Pool(jobs) as pool:
        for path, c, bad, diff in pool.imap_unordered(replay_file, args):
            print(path, dict(c), f"{time.time() - t:.0f}s", flush=True)
            total += c
            all_bad += bad
            all_diff += diff
    print("TOTAL", dict(total))
    print("failed or blocked calls that changed a database:", len(all_bad))
    for b in all_bad[:50]:
        print("  BAD", b)
    print("episodes whose replay differs from the log:", len(all_diff))
    for x in all_diff[:15]:
        print("  DIFF", x)
    out = os.environ.get("REPLAY_OUT")
    if out:
        json.dump({"total": total, "bad": all_bad, "diff": all_diff}, open(out, "w"), indent=1)
