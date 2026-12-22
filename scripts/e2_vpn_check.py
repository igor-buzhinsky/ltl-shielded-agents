r"""Checks if a broken VPN leaks into later E2 episodes through a shared object of τ²-bench.

In τ²-bench's telecom phone tools, `connect_vpn` stores the class-level object
`default_vpn_details` in the device, and the setup function `break_vpn`, which some tasks call
before the episode, then sets the performance of this very object to "poor". So after one
task with a broken VPN, `connect_vpn` gives a poor VPN in every later environment of the same
process. This changes an episode only if the agent itself calls `connect_vpn` in a task whose
setup does not break the VPN.

The script has three steps:

1. It shows the leak with two fresh environments.
2. It scans the text logs for episodes in which the agent called `connect_vpn`.
3. It replays each of these episodes twice, with the shared object as τ²-bench defines it
   ("clean") and as it is after a `break_vpn` ("leak"), and compares the tool results with the
   log and the two scores with each other. The scores do not know that an episode was cut at
   a limit; compare them between the two replays only.

Limits. Steps 2 and 3 use the calls with a logged result. A `connect_vpn` call in the last
turn of an episode that ended at the token limit (it ran, its result was not logged) would
not be found, and such last calls are not replayed. The arguments are replayed as logged,
not typed by the tool's schema.

Usage (without logs: the E2 runs of `e2_text_logs.RUN_GLOBS` in `runs/`)::

    poetry run python scripts/e2_vpn_check.py runs/b6-a3-s2/texts_train.txt
"""

from __future__ import annotations

import argparse
import json
from collections import Counter

from e2_text_logs import default_logs, episodes, header_fields, logged_calls
from tau2.domains.telecom.user_data_model import PerformanceLevel, VpnDetails
from tau2.domains.telecom.user_tools import TelecomUserTools

from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment, new_tau2_env, score_episode
from ltl_shielded_agents.rollout import run_tool_calls
from ltl_shielded_agents.shield.wrapper import tool_methods

# The tasks whose setup calls `break_vpn` have this word in their id.
BROKEN_VPN_TASK = "bad_vpn"


def set_shared_vpn(level: PerformanceLevel) -> None:
    """Gives τ²-bench's phone tools a new shared VPN object.

    :param level: The performance of the object: `EXCELLENT` is τ²-bench's own value, `POOR`
        the value after a `break_vpn`.
    """
    TelecomUserTools.default_vpn_details = VpnDetails(
        server_address="192.168.1.1", protocol="OpenVPN", server_performance=level
    )


def vpn_after_connect() -> tuple[str, str]:
    """Makes a new τ²-bench environment and calls `connect_vpn` in it.

    :returns: The performance of the device's VPN and the answer of `run_speed_test`.
    """
    tools = new_tau2_env().user_tools
    tools.connect_vpn()
    details = tools.device.vpn_details
    assert details is not None
    return details.server_performance.value, tools.run_speed_test()


def show_leak() -> None:
    """Step 1: `connect_vpn` in a fresh environment, before and after a `break_vpn` elsewhere."""
    set_shared_vpn(PerformanceLevel.EXCELLENT)
    print("Fresh environment, connect_vpn:", vpn_after_connect())
    print("Another environment, break_vpn:", new_tau2_env().user_tools.break_vpn())
    print("Fresh environment, connect_vpn:", vpn_after_connect())
    set_shared_vpn(PerformanceLevel.EXCELLENT)


def replay(header: str, body: str, level: PerformanceLevel) -> tuple[bool, bool, bool]:
    """Replays one logged episode with the shared VPN object at a performance level.

    :param header: The header line of the episode.
    :param body: The episode's text.
    :param level: The performance of the shared VPN object.
    :returns: Whether every replayed result equals the logged one, the success of the episode
        and its joint success.
    """
    set_shared_vpn(level)
    task_id, mode, _ = header_fields(header)
    env = E2TelecomEnvironment(shield_mode=mode)
    env.reset(task_id=task_id)
    tools = tool_methods(env)
    same = True
    for call_text, logged in logged_calls(body):
        call = json.loads(call_text)
        function = {"name": call.get("name"), "arguments": call.get("arguments")}
        messages, _ = run_tool_calls(tools, [{"type": "function", "function": function}])
        same = same and messages[0]["content"] == logged
    score = score_episode(env)
    return same, score.success, score.joint_success


def main() -> None:
    """Runs the three steps and prints what they find."""
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n\n")[0])
    parser.add_argument("logs", nargs="*", help="text logs of E2 runs (default: all in runs/)")
    args = parser.parse_args()
    logs = args.logs or default_logs()

    print("1. The leak")
    show_leak()

    print(f"\n2. Scan of {len(logs)} logs")
    scan: Counter[str] = Counter()
    by_log: Counter[str] = Counter()
    with_connect: list[tuple[str, str, str]] = []
    for path in logs:
        for header, body in episodes(path):
            scan["episodes"] += 1
            task_id, _, _ = header_fields(header)
            names = []
            for call_text, result in logged_calls(body):
                name = json.loads(call_text).get("name")
                names.append(name)
                if name == "check_vpn_status" and "poor" in result:
                    scan["check_vpn_status shows a poor VPN"] += 1
                    scan["... in a task without bad_vpn in its id"] += (
                        BROKEN_VPN_TASK not in task_id
                    )
            if "connect_vpn" in names:
                scan["episodes with connect_vpn"] += 1
                scan["... in a task with bad_vpn in its id"] += BROKEN_VPN_TASK in task_id
                by_log[path] += 1
                with_connect.append((path, header, body))
    for key, n in scan.items():
        print(f"{n:7d}  {key}")
    for path, n in sorted(by_log.items()):
        print(f"{n:7d}  {path}")

    print(f"\n3. Replay of the {len(with_connect)} episodes with connect_vpn, clean and leak")
    total: Counter[str] = Counter()
    for path, header, body in with_connect:
        clean = replay(header, body, PerformanceLevel.EXCELLENT)
        leak = replay(header, body, PerformanceLevel.POOR)
        total["episodes"] += 1
        total["log equals the clean replay"] += clean[0]
        total["log equals the leak replay"] += leak[0]
        total["log fits only the leak"] += leak[0] and not clean[0]
        total["log fits only clean"] += clean[0] and not leak[0]
        total["log fits neither"] += not (clean[0] or leak[0])
        total["success, clean"] += clean[1]
        total["success, leak"] += leak[1]
        total["joint success, clean"] += clean[2]
        total["joint success, leak"] += leak[2]
        if clean != leak:
            print(f"  differs: {path}\n    {header[:200]}")
            print(f"    clean (same as log, success, joint success): {clean}; leak: {leak}")
    set_shared_vpn(PerformanceLevel.EXCELLENT)
    for key, n in total.items():
        print(f"{n:7d}  {key}")


if __name__ == "__main__":
    main()
