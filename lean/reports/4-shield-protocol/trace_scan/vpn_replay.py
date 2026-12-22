"""Replay the logged E2 episodes with an agent's connect_vpn call twice.

Once with the shared VPN object as τ²-bench defines it (excellent) and once as it is after a
break_vpn (poor). Compare the results with the log and the scores with each other.
"""

import collections
import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tau2.domains.telecom.user_data_model import PerformanceLevel, VpnDetails
from tau2.domains.telecom.user_tools import TelecomUserTools
from trace_scan import episodes, pairs

from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment, score_episode
from ltl_shielded_agents.rollout import run_tool_calls
from ltl_shielded_agents.shield.wrapper import tool_methods

HEAD = re.compile(r"^===== (?:step (\d+) \| )?(\S+) \| shield (\w+) ")
runs = sorted(
    set(
        glob.glob("runs/b6-a?-s?")
        + glob.glob("runs/val-b6-*")
        + glob.glob("runs/g4-val-b6-*")
        + glob.glob("runs/test-*")
        + glob.glob("runs/g2-collect-14b-fp8-?")
        + glob.glob("runs/g2-val-sft-*")
        + ["runs/smoke-vllm-qwen3-4b", "runs/probe-vllm-qwen3-14b-fp8"]
    )
)


def replay(head, turns, level):
    """Replays one logged episode with the shared VPN object set to a performance level.

    :param head: The head line of the episode (gives the task id and the shield mode).
    :param turns: The pairs (tool calls, tool responses) of the episode, from `pairs`.
    :param level: The `PerformanceLevel` of the shared VPN object.
    :returns: Whether every replayed result equals the logged one (spaces at the ends
        ignored), the success of the episode and its joint success.
    :raises ValueError: If a turn has different numbers of calls and responses.
    """
    TelecomUserTools.default_vpn_details = VpnDetails(
        server_address="192.168.1.1", protocol="OpenVPN", server_performance=level
    )
    m = HEAD.match(head)
    env = E2TelecomEnvironment(shield_mode=m[3])
    env.reset(task_id=m[2])
    tools = tool_methods(env)
    same = True
    for calls, resps in turns:
        for ca, logged in zip(calls, resps, strict=True):
            d = json.loads(ca)
            call = {
                "type": "function",
                "function": {"name": d.get("name"), "arguments": d.get("arguments")},
            }
            same &= run_tool_calls(tools, [call])[0][0]["content"].strip() == logged.strip()
    s = score_episode(env)
    return same, s.success, s.joint_success


c = collections.Counter()
per = collections.defaultdict(collections.Counter)
changed = []
for run in runs:
    for path in sorted(glob.glob(run + "/texts_*.txt")):
        for n, (head, text) in enumerate(episodes(path)):
            if '"name": "connect_vpn"' not in text.split("[MODEL]", 1)[-1]:
                continue
            turns = pairs(text)
            if not any('"connect_vpn"' in ca for calls, _ in turns for ca in calls):
                continue
            good = replay(head, turns, PerformanceLevel.EXCELLENT)
            poor = replay(head, turns, PerformanceLevel.POOR)
            k = per[run]
            k["episodes"] += 1
            k["log = clean replay"] += good[0]
            k["log = leak replay"] += poor[0]
            k["log fits only the leak"] += poor[0] and not good[0]
            k["log fits only clean"] += good[0] and not poor[0]
            k["log fits neither"] += not (good[0] or poor[0])
            k["success clean"] += good[1]
            k["success leak"] += poor[1]
            k["joint clean"] += good[2]
            k["joint leak"] += poor[2]
            k["task has break_vpn"] += "break_vpn" in head or "bad_vpn" in head
            if good[1:] != poor[1:]:
                changed.append((run, os.path.basename(path), n, head[:200], good, poor))
tot = collections.Counter()
for run, k in per.items():
    print(run, dict(k))
    tot += k
print("TOTAL", dict(tot))
print("episodes whose score differs between clean and leak:", len(changed))
for x in changed:
    print("  ", x)
