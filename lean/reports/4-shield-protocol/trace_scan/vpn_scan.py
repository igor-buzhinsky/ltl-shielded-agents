"""All connect_vpn calls in the E2 text logs, and what the episode shows after them."""

import collections
import glob
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # trace_scan.py is next to this file
from trace_scan import episodes, pairs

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
c = collections.Counter()
per_run = collections.Counter()
rows = []
for run in runs:
    for path in sorted(glob.glob(run + "/texts_*.txt")):
        for n, (head, text) in enumerate(episodes(path)):
            seq = [
                (json.loads(ca)["name"], re_)
                for calls, resps in pairs(text)
                # B905: the lengths can differ; the calls or responses without a partner
                # are skipped, as before.
                for ca, re_ in zip(calls, resps)  # noqa: B905
            ]
            c["episodes"] += 1
            broken_task = "break_vpn" in head or "bad_vpn" in head
            for i, (name, resp) in enumerate(seq):
                if name == "check_vpn_status" and "poor" in resp:
                    c["check_vpn_status shows poor"] += 1
                    c["... in a task without break_vpn in its id"] += not broken_task
                if name != "connect_vpn":
                    continue
                c["connect_vpn calls"] += 1
                per_run[run] += 1
                c["connect_vpn: " + resp.splitlines()[0][:60]] += 1
                rows.append(
                    (
                        run,
                        os.path.basename(path),
                        n,
                        head[:230],
                        resp.splitlines()[0][:60],
                        [
                            (a, b[:110])
                            for a, b in seq[i + 1 :]
                            if "vpn" in a or a == "run_speed_test"
                        ][:6],
                    )
                )
for k, v in c.items():
    print(v, k)
print(dict(per_run))
for r in rows[:40]:
    print(r)
