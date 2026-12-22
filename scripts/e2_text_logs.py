"""Reads the text logs of E2 runs (`runs/<run>/texts_*.txt`): episodes, tool calls, results.

A text log holds one block per episode: a header line, the prompt, and then the model's turns
(`[MODEL]`) in turn with the text that the rollout inserted after them (`[INSERTED]`: the tool
results). Training writes it in `train.py`, evaluation in `evaluate.py`, both through
`rollout.rollout_text`. The scripts `e2_replay_hashes.py`, `e2_failed_calls.py` and
`e2_vpn_check.py` use this module.

Two things to know when a count is read:

* A training log of a run that was resumed holds the steps after the last checkpoint twice,
  once per attempt (`b6-a0-s0`: steps 147-150, `b6-a2-s2`: steps 67-70). `episodes` returns
  the episodes of all attempts: every one of them ran. The analyses of the reports use the
  last attempt of each step, so their episode counts are lower (128 episodes in these two
  runs).
* `default_logs` takes the runs of `RUN_GLOBS`, not every folder with E2 episodes: smoke
  runs and early probes (for example `b6-smoke-a2`, `g1-qwen3-4b`) are left out.
"""

from __future__ import annotations

import glob
import re
from collections.abc import Iterator
from pathlib import Path

# The run folders with E2 episodes: GRPO training, validation, test, the teacher collection,
# the validation of the SFT start and the two zero-shot validation references.
RUN_GLOBS = (
    "b6-a?-s?",
    "val-b6-*",
    "g4-val-b6-*",
    "test-*",
    "g2-collect-14b-fp8-?",
    "g2-val-sft-*",
    "smoke-vllm-qwen3-4b",
    "probe-vllm-qwen3-14b-fp8",
)
# "===== [step N | ]<task id> | shield <mode> | end: <reason> ...".
HEADER_RE = re.compile(r"^===== (?:step \d+ \| )?(\S+) \| shield (\w+) \| end: (\w+)")
SEGMENT_RE = re.compile(r"^\[(MODEL|INSERTED)\]\n", re.MULTILINE)
# Finds complete `<tool_call>` blocks. TRL's parser is stricter (it drops a turn with an
# unclosed block or bad JSON, and calls inside `<think>`), so for a turn without logged
# results this pattern can find a call that TRL did not run. For a turn with results, a
# difference shows as another number of results than of calls (`logged_calls`).
CALL_RE = re.compile(r"<tool_call>\s*(.+?)\s*</tool_call>", re.DOTALL)
RESPONSE_RE = re.compile(r"<tool_response>\n(.*?)\n</tool_response>", re.DOTALL)


def default_logs(runs_dir: str = "runs") -> list[str]:
    """The text logs of all E2 runs in a folder of run folders.

    :param runs_dir: The folder with the run folders.
    :returns: The paths of the `texts_*.txt` files of the runs of `RUN_GLOBS`, sorted.
    """
    logs: set[str] = set()
    for pattern in RUN_GLOBS:
        logs.update(glob.glob(f"{runs_dir}/{pattern}/texts_*.txt"))
    return sorted(logs)


def episodes(path: str) -> Iterator[tuple[str, str]]:
    """Splits a text log into episodes.

    :param path: A `texts_*.txt` file.
    :returns: `(header, body)` per episode, in file order.
    """
    header: str | None = None
    lines: list[str] = []
    with Path(path).open(errors="replace") as handle:
        for line in handle:
            if line.startswith("===== "):
                if header is not None:
                    yield header, "".join(lines)
                header, lines = line.strip(), []
            else:
                lines.append(line)
    if header is not None:
        yield header, "".join(lines)


def header_fields(header: str) -> tuple[str, str, str]:
    """The task, the shield mode and the end reason of an episode.

    :param header: The header line of the episode.
    :returns: The τ²-bench task id, the shield mode (`off`, `block_warn`) and the end reason
        (`final`, `max_turns`, `length`).
    :raises ValueError: If the header has another form.
    """
    match = HEADER_RE.match(header)
    if not match:
        raise ValueError(f"Bad episode header: {header!r}")
    return match[1], match[2], match[3]


def tool_calls(text: str) -> list[str]:
    """The tool calls of one model turn, as TRL's parser finds them.

    :param text: The text of the turn.
    :returns: The JSON texts of the calls, in their order.
    """
    # The whole turn is searched: in a few logged turns the model wrote a stray `</think>`
    # between two calls, and both calls ran.
    return CALL_RE.findall(text)


def turns(body: str, end: str = "final") -> list[tuple[list[str], list[str] | None]]:
    """The tool calls of an episode with their logged results, turn by turn.

    A last model turn can have calls without a result in the log. If the episode ended with
    `max_turns`, the round limit was reached and these calls did not run: they are left out.
    If it ended with `length`, the calls ran and their results were dropped, because they did
    not fit into the token budget (`rollout.RolloutRunner.run`, and TRL's loop in training):
    they are returned with `None` in place of the results. Nothing in the log confirms these
    calls (see the comment at `CALL_RE`).

    :param body: The episode's text.
    :param end: The end reason of the episode (`header_fields`).
    :returns: Per turn with tool calls that ran, the calls (JSON texts) and the logged results.
    """
    parts = SEGMENT_RE.split(body)
    out: list[tuple[list[str], list[str] | None]] = []
    calls: list[str] = []
    # `parts` is the prompt, then the kind and the text of each segment in turn.
    for kind, text in zip(parts[1::2], parts[2::2], strict=True):
        if kind == "MODEL":
            calls = tool_calls(text)
        else:
            out.append((calls, RESPONSE_RE.findall(text)))
            calls = []
    if calls and end == "length":
        out.append((calls, None))
    return out


def logged_calls(body: str) -> Iterator[tuple[str, str]]:
    """The tool calls of an episode that have a logged result.

    :param body: The episode's text.
    :returns: `(call, result)` pairs in their order; the call is its JSON text.
    :raises ValueError: If a turn has another number of results than of calls.
    """
    for calls, results in turns(body):
        if results is not None:
            yield from zip(calls, results, strict=True)
