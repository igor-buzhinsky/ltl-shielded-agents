"""All failed tool calls (error results) in the E2 text logs, by run and tool."""

import collections
import glob
import json
import os
import pickle
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
from trace_scan import episodes, pairs

ERR = re.compile(r"""^\{["']error["']: """)
runs = sorted(
    set(
        glob.glob("runs/b6-a?-s?")
        + glob.glob("runs/val-b6-*")
        + glob.glob("runs/g4-val-b6-*")
        + glob.glob("runs/test-*")
        + glob.glob("runs/g2-collect-14b-fp8-?")
        + glob.glob("runs/g2-val-sft-*")
    )
)
out = []  # (run, file, episode index, head, turn index, call index, name, args, response)
tot = collections.Counter()
for run in runs:
    for path in sorted(glob.glob(run + "/texts_*.txt")):
        n = 0
        for head, text in episodes(path):
            n += 1
            tot[(run, "episodes")] += 1
            for t, (calls, resps) in enumerate(pairs(text)):
                if len(calls) != len(resps):
                    tot[(run, "mismatch")] += 1
                    continue
                # B905: the lengths are equal here.
                for k, (ca, re_) in enumerate(zip(calls, resps)):  # noqa: B905
                    tot[(run, "calls")] += 1
                    if ERR.match(re_):
                        try:
                            d = json.loads(ca)
                            name, args = d.get("name"), d.get("arguments")
                        except Exception:
                            name, args = "<unparsed>", ca
                        out.append((run, os.path.basename(path), n, head, t, k, name, args, re_))
                        tot[(run, "errors")] += 1
pickle.dump((out, tot), open(os.path.dirname(__file__) + "/errors.pkl", "wb"))
for run in runs:
    print(run, {k: tot[(run, k)] for k in ("episodes", "calls", "errors", "mismatch")})
