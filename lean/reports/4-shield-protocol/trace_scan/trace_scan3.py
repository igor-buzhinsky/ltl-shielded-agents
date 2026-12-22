"""Every call of the two risky tools: argument type and kind of response.

Also counts the responses with 'has no attribute' anywhere.
"""

import collections
import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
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
attr = 0
unparsed = 0
ex = {}
for run in runs:
    for path in sorted(glob.glob(run + "/texts_*.txt")):
        for head, text in episodes(path):
            for calls, resps in pairs(text):
                # B905: the lengths can differ; the calls or responses without a partner
                # are skipped, as before.
                for ca, re_ in zip(calls, resps):  # noqa: B905
                    if "has no attribute" in re_ or "AttributeError" in re_:
                        attr += 1
                    try:
                        d = json.loads(ca)
                        name = d.get("name")
                        args = d.get("arguments")
                    except Exception:
                        unparsed += 1
                        continue
                    if name in ("set_apn_settings", "set_network_mode_preference"):
                        if not isinstance(args, dict):
                            key = (name, "args:" + type(args).__name__)
                        else:
                            v = args.get(
                                "apn_settings" if name == "set_apn_settings" else "mode",
                                "<missing>",
                            )
                            key = (
                                name,
                                type(v).__name__,
                                (
                                    json.dumps(v)[:90]
                                    if name[4] == "n"
                                    else (
                                        ",".join(sorted(v))
                                        if isinstance(v, dict)
                                        else json.dumps(v)[:60]
                                    )
                                ),
                            )
                        kind = (
                            "BLOCKED"
                            if re_.startswith("BLOCKED")
                            else "ERROR" if re.match(r"\{[\"']error", re_) else re_[:28]
                        )
                        c[key + (kind,)] += 1
                        ex.setdefault(key + (kind,), (run, head[:60], ca[:300], re_[:200]))
print("attribute errors:", attr, "unparsed calls:", unparsed)
for k, v in sorted(c.items(), key=str):
    print(v, k)
print()
for k, v in ex.items():
    if k[1] != "str" or "Failed" in k[-1] or k[-1] == "ERROR" or k[0] == "set_apn_settings":
        print(k, v)
