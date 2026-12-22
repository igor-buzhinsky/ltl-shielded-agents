"""Follow-up 2a: the logged E2 episodes, replayed through the Python shield and the Lean model.

For every logged episode of the study's E2 runs (text logs `texts_*.txt`), this script
1. builds a fresh `E2TelecomEnvironment` for the episode's task and shield mode, and replays
   the logged tool calls through the environment's tool methods (so through the real
   `wrapper`, the real shield, the real grounded specification and the real τ²-bench tools);
2. sends the specification and the run to the Lean executable (case kind `shield`) and
   compares the model's result with the Python shield: answers, executed trace, counters,
   records, `step_violations`, `end_violations`, the monitor state, the pending call;
3. compares the replay with the log: every tool result with the logged text, and the
   counters and the per-call log of `episodes_*.jsonl` with the replayed shield.

A difference does not stop the script; all differences are collected and printed.

What the run of an episode is, for the model: one call per logged tool call that reaches the
shield, with the outcome observed from outside the shield (see `replay_episode`).

Run with the Python environment of the study (see `scripts/replay_e2.sh`). Nothing is written
outside this directory.
"""

from __future__ import annotations

import collections
import glob
import inspect
import json
import multiprocessing
import os
import re
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
STUDY = Path(os.environ.get("DIFFTEST_STUDY", REPO.parent)).resolve()
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(Path(os.environ.get("DIFFTEST_STUDY_SRC", STUDY / "src")).resolve()))
sys.path.insert(0, str(STUDY / "scripts"))

from e2_text_logs import CALL_RE as CALL  # noqa: E402  (the study's reader of the text logs)
from e2_text_logs import RESPONSE_RE as RESP  # noqa: E402
from e2_text_logs import episodes  # noqa: E402
from harness import Tables, lean  # noqa: E402

from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment  # noqa: E402
from ltl_shielded_agents.shield.formulas import make_event  # noqa: E402
from ltl_shielded_agents.shield.wrapper import tool_methods  # noqa: E402

HEAD = re.compile(r"^===== (?:step (\d+) \| )?(\S+) \| shield (\w+) \| end: (\w+) ")
BLOCKED = "BLOCKED by the safety shield."
# The runs of the scan of Lean report 4, Part II.9.
RUN_GLOBS = (
    "b6-a?-s?", "val-b6-*", "g4-val-b6-*", "test-*", "g2-collect-14b-fp8-?", "g2-val-sft-*",
    "smoke-vllm-qwen3-4b", "probe-vllm-qwen3-14b-fp8",
)  # fmt: skip
LOGGED_COUNTERS = ("calls", "blocks", "step_violations", "attempted_violations", "harmful_executed")


def turns(text: str, end: str):
    """The tool calls of an episode with their logged results, turn by turn.

    As `turns` of the study's `scripts/e2_text_logs.py`. A last model turn can have calls with
    no response in the log. Whether these calls were run follows from the end reason in the
    episode's header, by the code of the study (`rollout.py`, the loop of `run`; `train.py`,
    `end_reason`, for TRL's loop):
    * `length`: the calls were run, and then their results were dropped because they did not
      fit into the token budget. They are returned here with `None` as the logged result.
    * `max_turns`: the round limit was reached before the calls were run. They are left out.
    """
    parts = re.split(r"^\[(MODEL|INSERTED)\]\n", text, flags=re.M)
    pending: list[str] = []
    for i in range(1, len(parts), 2):
        kind, body = parts[i], parts[i + 1]
        if kind == "MODEL":
            pending = CALL.findall(body)
        else:
            yield pending, RESP.findall(body)
            pending = []
    if pending and end == "length":
        yield pending, [None] * len(pending)


def replay_episode(
    task_id: str, mode: str, end: str, text: str, logged: dict | None, c: collections.Counter
):
    """Replays one episode and returns the list of differences (texts).

    The tool calls are run as `rollout.run_tool_calls` of the study runs them: the tool method
    is called with the logged arguments, and every exception becomes an error result.

    A logged call *reaches the shield* if the tool exists and the arguments fit the tool's
    signature; otherwise `wrapper` raises `TypeError` before `propose`, and the call is not
    part of the run. For a call that reaches the shield, the outcome is observed from outside:
    * blocked: the result is the block message;
    * raised: the tool method raised an exception;
    * ran: it returned another result; `changed` is whether `_state_version` grew.
    """
    diffs: list[str] = []
    env = E2TelecomEnvironment(shield_mode=mode)
    env.reset(task_id=task_id)
    shield = env.shield
    spec = shield.spec
    tools = {t.__name__: t for t in tool_methods(env)}

    run: list[tuple] = []  # (expected event, outcome, changed)
    answers: list[bool] = []
    for calls, responses in turns(text, end):
        for raw, logged_result in zip(calls, responses, strict=True):
            c["logged tool calls"] += 1
            c["logged results compared with the replay"] += logged_result is not None
            d = json.loads(raw)
            name, arguments = d.get("name"), d.get("arguments") or {}
            bound = None
            if name in tools and isinstance(arguments, dict):
                try:
                    bound = inspect.signature(tools[name]).bind(**arguments)
                    bound.apply_defaults()
                except TypeError:
                    bound = None
            version = env._state_version
            try:
                if name not in tools:
                    raise ValueError(f"Tool {name} not found.")
                result = str(tools[name](**arguments))
                raised = False
            except Exception as e:  # noqa: BLE001 - as `run_tool_calls`
                result = str({"error": str(e)})
                raised = True
            if logged_result is None:
                c["calls of a last turn without a logged result"] += 1
            elif result.strip() != logged_result.strip():
                c["results that differ from the log"] += 1
                diffs.append(f"result differs from the log: {raw[:120]}")
            if bound is None:
                c["calls that do not reach the shield"] += 1
                if not raised:
                    diffs.append(f"a call that should not reach the shield returned: {raw[:120]}")
                continue
            event = make_event(name, dict(bound.arguments))
            if raised:
                c["calls that raised"] += 1
                run.append((event, "raised", False))
                answers.append(True)
            elif result.startswith(BLOCKED):
                c["calls blocked"] += 1
                run.append((event, "ran", False))  # the outcome of a blocked call is not used
                answers.append(False)
            else:
                c["calls executed"] += 1
                changed = env._state_version != version
                c["calls executed that changed the state"] += changed
                run.append((event, "ran", changed))
                answers.append(True)
    c["calls in the runs"] += len(run)

    # --- The Lean model on the same specification and run.
    tables = Tables()
    rules = [{"id": r.rule_id, "f": tables.encode(r.formula), "kind": r.kind} for r in spec.rules]
    probes = list(shield.monitor._order)
    lean_calls = [
        [tables.event(e), "ran", changed] if outcome == "ran" else [tables.event(e), "raised"]
        for e, outcome, changed in run
    ]
    answer = lean.ask(
        "replay",
        {
            "op": "shield",
            "rules": rules,
            "mode": mode,
            "calls": lean_calls,
            "candidates": [],
            "probes": [tables.encode(g) for g in probes],
            "v": tables.valuation(),
            "writes": [e.tool in spec.writes for e in tables.events],
        },
    )
    stats = shield.stats
    trace = [e for (e, outcome, _), ok in zip(run, answers, strict=True) if ok and outcome == "ran"]
    records = [
        {"event": tables.event(r.event), "violated": r.violated, "blocked": r.blocked,
         "changed_state": r.changed_state, "failed": r.failed}
        for r in shield.records
    ]  # fmt: skip
    checks = {
        "answers": (answers, answer["answers"]),
        "executed trace": ([tables.event(e) for e in trace], answer["trace"]),
        "counters": (
            [stats.calls, stats.blocks, stats.executed_violations, stats.harmful_executed],
            answer["stats"],
        ),
        "records": (records, answer["records"]),
        "events of the records": ([r.event for r in shield.records], [e for e, _, _ in run]),
        "step_violations": (shield.step_violations(), answer["step_violations"]),
        "end_violations": (shield.end_violations(), answer["end_violations"]),
        "pending": (hasattr(shield, "_pending"), answer["pending"]),
        "monitor state": ([shield.monitor._final_value(g) for g in probes], answer["probe_values"]),
        "monitor steps": (shield.monitor.steps, len(answer["trace"])),
    }
    for name, (python, model) in checks.items():
        if python != model:
            diffs.append(f"Python and Lean differ in: {name}")
    c["episodes compared with the Lean model"] += 1
    c["blocked calls in the model's records"] += sum(r["blocked"] for r in answer["records"])
    c["executed violations in the model's counters"] += answer["stats"][2]
    c["harmful executed calls in the model's counters"] += answer["stats"][3]
    c["episodes with an end violation in the model"] += bool(answer["end_violations"])
    c["episodes with an executed violation in the model"] += answer["stats"][2] > 0
    c["episodes with a blocked call in the model"] += answer["stats"][1] > 0
    c["monitor values compared"] += len(probes)
    c["longest run"] = max(c["longest run"], len(run))
    c[f"episodes in mode {mode}"] += 1

    # --- The log of the study (`episodes_*.jsonl`) against the model.
    if logged is not None:
        model = dict(
            zip(
                ("calls", "blocks", "step_violations", "harmful_executed"),
                answer["stats"],
                strict=True,
            )
        )
        model["attempted_violations"] = sum(
            1 for r in answer["records"] if not r["blocked"] and r["violated"]
        )
        for key in LOGGED_COUNTERS:
            if logged[key] != model[key]:
                diffs.append(f"log and Lean differ in: {key} ({logged[key]} and {model[key]})")
        if logged["end_violations"] != answer["end_violations"]:
            diffs.append("log and Lean differ in: end_violations")
        c["episodes whose logged counters were compared with the model"] += 1
        if "call_log" in logged:
            model_log = [
                {"call": str(tables.events[r["event"]]), "violated": r["violated"],
                 "blocked": r["blocked"], "failed": r["failed"]}
                for r in answer["records"]
            ]  # fmt: skip
            if logged["call_log"] != model_log:
                diffs.append("log and Lean differ in: call_log")
            c["episodes whose logged call_log was compared with the model"] += 1
            c["logged call_log entries compared"] += len(model_log)
    return diffs


def replay_file(path: str):
    """Replays all episodes of one text log; returns the counters and the differences."""
    c: collections.Counter = collections.Counter()
    found: list[tuple] = []
    name = os.path.relpath(path, STUDY)
    jsonl = path.replace("texts_", "episodes_").replace(".txt", ".jsonl")
    rows = None
    if os.path.exists(jsonl):
        with open(jsonl) as h:
            rows = [json.loads(line) for line in h]
    heads = list(episodes(path))
    limit = int(os.environ.get("REPLAY_LIMIT", "0"))
    if rows is not None and len(rows) != len(heads):
        found.append(
            (name, -1, "the text log and the jsonl log have different numbers of episodes")
        )
        rows = None
    for n, (head, text) in enumerate(heads):
        if limit and n >= limit:
            break
        m = HEAD.match(head)
        task_id, mode, end = m[2], m[3], m[4]
        c[f"episodes that end with: {end}"] += 1
        logged = rows[n] if rows is not None else None
        if logged is not None and logged["task_id"] != task_id:
            found.append((name, n, "the text log and the jsonl log name different tasks"))
            logged = None
        if logged is not None and logged.get("shield_mode", mode) != mode:
            found.append((name, n, "the text log and the jsonl log name different modes"))
        c["episodes"] += 1
        if logged is not None and logged["end_reason"] != end:
            found.append((name, n, "the text log and the jsonl log name different end reasons"))
        for d in replay_episode(task_id, mode, end, text, logged, c):
            found.append((name, n, d))
        c["episodes with a difference"] = len({(p, k) for p, k, _ in found})
    c["text logs without a jsonl log"] += rows is None
    return name, c, found


def main() -> None:
    args = sys.argv[1:]
    jobs = 1
    if args[:1] == ["-j"]:
        jobs, args = int(args[1]), args[2:]
    if not args:
        runs = sorted({r for g in RUN_GLOBS for r in glob.glob(str(STUDY / "runs" / g))})
        args = sorted(p for r in runs for p in glob.glob(os.path.join(r, "texts_*.txt")))
    start = time.time()
    total: collections.Counter = collections.Counter()
    found: list[tuple] = []
    with multiprocessing.Pool(jobs) as pool:
        for path, c, f in pool.imap_unordered(replay_file, args):
            print(
                f"{path}: {c['episodes']} episodes, {len(f)} differences, "
                f"{time.time() - start:.0f}s",
                flush=True,
            )
            longest = max(total["longest run"], c["longest run"])
            total += c
            total["longest run"] = longest
            found += f
    print(f"\nText logs: {len(args)}")
    for key in sorted(total):
        print(f"{key}: {total[key]}")
    print(f"run time (s): {time.time() - start:.0f}")
    print(f"\nDIFFERENCES: {len(found)}")
    for item in found[:60]:
        print("  ", item)
    sys.exit(1 if found else 0)


if __name__ == "__main__":
    main()
