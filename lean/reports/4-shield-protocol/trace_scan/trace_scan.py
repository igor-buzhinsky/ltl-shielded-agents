"""Scan E2 text logs: pair tool calls with their responses, classify the responses."""
import json, re, sys, collections, glob, pickle, os
CALL = re.compile(r"<tool_call>\n(.*?)\n</tool_call>", re.S)
RESP = re.compile(r"<tool_response>\n(.*?)\n</tool_response>", re.S)
def episodes(path):
    head, buf = None, []
    with open(path, errors="replace") as h:
        for line in h:
            if line.startswith("===== "):
                if head is not None: yield head, "".join(buf)
                head, buf = line.strip(), []
            else: buf.append(line)
    if head is not None: yield head, "".join(buf)
def pairs(text):
    # skip the prompt: start at the first [MODEL]
    parts = re.split(r"^\[(MODEL|INSERTED)\]\n", text, flags=re.M)
    out = []; i = 1
    pending = []
    while i < len(parts):
        kind, body = parts[i], parts[i+1]; i += 2
        if kind == "MODEL":
            pending = CALL.findall(body)
        else:
            resps = RESP.findall(body)
            out.append((pending, resps)); pending = []
    return out
if __name__ == "__main__":
    res = []
    for path in sys.argv[1:]:
        n = 0
        for head, text in episodes(path):
            n += 1
            for calls, resps in pairs(text):
                res.append((path, n, head, calls, resps))
    pickle.dump(res, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "pairs.pkl"), "wb"))
    mism = sum(1 for r in res if len(r[3]) != len(r[4]))
    print("turns", len(res), "count mismatch", mism)
    c = collections.Counter()
    for path, n, head, calls, resps in res:
        if len(calls) != len(resps): continue
        for ca, re_ in zip(calls, resps):
            try: name = json.loads(ca)["name"]
            except Exception: name = "<unparsed>"
            if not (re_.startswith("{") or re_.startswith("[")):
                c[(name, re_[:70])] += 1
    for k, v in c.most_common(80): print(v, k)
