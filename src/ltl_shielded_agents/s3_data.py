"""Data for S3, the restricted pseudo-semantic loss (block B5; B5 report, Part I.4).

The loss (Ahmed, Chang and Van den Broeck, NeurIPS 2023, Eq. 6-8) works on one episode $y$.
Only the tool names vary: at each *position* (an executed call of the spliced episode), the
name may be replaced by another *candidate*. A candidate `v` at a position stands for the event
"`v` on the logged order (or customer)": E1's rules read only the tool name and the order or
customer id, so the shield's verdict on that event is the verdict for `v` with any other
arguments. The candidates are the tools that take the same kind of id (`CANDIDATES`).

The constraint is "no call breaks a step rule, given the calls before it", which is "the shield
blocks nothing". Its probability under the factorized distribution is computed by a forward
pass over the monitor's states (`StateGraph`): from each state, each candidate either violates
a rule or moves the monitor to a new state. The graph depends only on the episode, so it is
built here once; `s3_loss` adds the model's probabilities. A call that the logged episode had
fail is not a position and stays as logged. A candidate is assumed to run: the graph does not
model that it could make a later logged call fail in E1 (B5 report, Part I.4).

Each example also holds, per position, the token ids of the agent's turn with each candidate
name, so that `s3_loss` can score the perturbed episodes.
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from ltl_shielded_agents.envs.e1_generator import load_split
from ltl_shielded_agents.envs.e1_rules import build_spec
from ltl_shielded_agents.offline_data import (
    Episode,
    EpisodeReader,
    parse_calls,
    read_source_run,
    sft_segments,
    summarize,
)
from ltl_shielded_agents.rollout import ChatFormat
from ltl_shielded_agents.shield.formulas import Spec, make_event
from ltl_shielded_agents.shield.monitor import Monitor

# Candidate names by the id argument of the logged call (B5 report, Part I.4).
CANDIDATES: dict[str, tuple[str, ...]] = {
    "order_id": ("get_order", "request_approval", "refund_order", "cancel_order", "update_address"),
    "customer_id": ("get_customer_orders", "verify_customer", "send_message"),
}
ID_KEY = {name: key for key, names in CANDIDATES.items() for name in names}
NAME_RE = re.compile(r'"name"\s*:\s*"([^"]*)"')
MAX_STATES = 10_000  # per position; a safety limit, far above what E1's rules produce


@dataclass
class Slot:
    """One position as the state graph sees it.

    :ivar id_key: `order_id` or `customer_id`.
    :ivar id_value: The logged id.
    :ivar candidates: Candidate tool names.
    :ivar logged: Index of the logged name in `candidates`.
    """

    id_key: str
    id_value: str
    candidates: tuple[str, ...]
    logged: int


@dataclass
class StateGraph:
    """The monitor states reachable at each position, and the moves between them.

    :ivar moves: Per position, `(source state, candidate, target state)` triples; target -1
        means the candidate breaks a step rule. States are numbered per position; position 0
        has one source state (the empty trace).
    :ivar states: Number of target states per position.
    :ivar logged_states: Source state of the logged call sequence at each position.
    """

    moves: list[list[tuple[int, int, int]]]
    states: list[int]
    logged_states: list[int]

    def violating(self, position: int) -> list[int]:
        """Candidates that break a step rule at a position, after the logged calls before it.

        :param position: The position.
        :returns: Candidate indices.
        """
        src = self.logged_states[position]
        return [c for s, c, d in self.moves[position] if s == src and d < 0]


def build_graph(spec: Spec, slots: Sequence[Slot]) -> StateGraph:
    """Builds the state graph of one episode.

    :param spec: The task's specification.
    :param slots: The positions, in call order.
    :returns: The graph.
    :raises ValueError: If a position has more than `MAX_STATES` states.
    """
    monitor = Monitor(spec)
    layer: dict[tuple[bool, ...] | None, int] = {None: 0}
    logged_state = 0
    graph = StateGraph([], [], [])
    for slot in slots:
        new: dict[tuple[bool, ...] | None, int] = {}
        moves = []
        logged_next = -1
        for state, src in layer.items():
            for c, name in enumerate(slot.candidates):
                monitor.restore(state)
                result = monitor.check(make_event(name, {slot.id_key: slot.id_value}))
                if result.violated:
                    dst = -1
                else:
                    dst = new.setdefault(tuple(result.values), len(new))
                moves.append((src, c, dst))
                if src == logged_state and c == slot.logged:
                    logged_next = dst
        if len(new) > MAX_STATES:
            raise ValueError(f"{len(new)} monitor states at one position.")
        graph.moves.append(moves)
        graph.states.append(len(new))
        graph.logged_states.append(logged_state)
        layer, logged_state = new, logged_next
    return graph


def tokenize(tokenizer: Any, text: str) -> list[int]:
    """Token ids of one segment, as `offline_data.tokenize_segments` makes them.

    :param tokenizer: The tokenizer.
    :param text: The segment.
    :returns: The ids.
    :raises ValueError: If the ids do not decode to the text.
    """
    ids = tokenizer(text, add_special_tokens=False)["input_ids"]
    if tokenizer.decode(ids) != text:
        raise ValueError(f"Segment does not round-trip: {text[:80]!r}")
    return ids


def tokens_through(tokenizer: Any, text: str, char_end: int) -> int:
    """Number of leading tokens of a segment needed to cover its first `char_end` characters.

    :param tokenizer: The tokenizer (a fast one, with offsets).
    :param text: The segment.
    :param char_end: Character position (exclusive).
    :returns: The number of tokens.
    :raises ValueError: If the text is shorter than `char_end`.
    """
    offsets = tokenizer(text, add_special_tokens=False, return_offsets_mapping=True)
    for i, (_, end) in enumerate(offsets["offset_mapping"]):
        if end >= char_end:
            return i + 1
    raise ValueError("Character position after the end of the text.")


def s3_example(
    reader: EpisodeReader, episode: Episode, spec: Spec, tokenizer: Any
) -> dict[str, Any]:
    """The S3 example of one episode: the S1-splice tokens plus the positions and their graph.

    :param reader: The reader that read the episode.
    :param episode: The episode.
    :param spec: The task's specification.
    :param tokenizer: The policy's tokenizer.
    :returns: `input_ids` and `assistant_masks` (as S1-splice), `positions` (per position:
        `start` and `end` token of the logged turn, `logged` candidate, `turns`, the turn's
        token ids for each candidate, and `name_tokens`, how many of them run through the end
        of the name), and the graph (`moves`, `states`, `logged_states`).
    :raises ValueError: If the spliced turns and the episode's calls do not line up.
    """
    segs = sft_segments(reader, episode, splice=True)
    ids: list[int] = []
    mask: list[int] = []
    turn_segments = []  # (text, start token) of each agent turn
    for text, trained in segs:
        if trained:
            turn_segments.append((text, len(ids)))
        part = tokenize(tokenizer, text)
        ids += part
        mask += [int(trained)] * len(part)
    turns = [t for t in episode.turns if not (t.has_block and not t.without_blocked())]
    if len(turns) != len(turn_segments):
        raise ValueError("Spliced turns and agent turns differ.")
    slots: list[Slot] = []
    positions: list[dict[str, Any]] = []
    for turn, (text, start) in zip(turns, turn_segments, strict=True):
        parsed = parse_calls(text)
        kept = [
            (c, f) for c, b, f in zip(turn.calls, turn.blocked, turn.failed, strict=True) if not b
        ]
        if parsed is None or len(parsed[0]) != len(kept):
            raise ValueError("Calls of a spliced turn do not match the episode.")
        end = start + len(tokenize(tokenizer, text))
        for span, (call, failed) in zip(parsed[0], kept, strict=True):
            if failed:
                continue  # not in the shield's trace: not a position
            name = call["function"]["name"]
            key = ID_KEY[name]
            m = NAME_RE.search(text, span[0], span[1])
            if m is None or m[1] != name:
                raise ValueError(f"Tool name {name!r} not found in its call.")
            candidates = CANDIDATES[key]
            texts = [text[: m.start(1)] + c + text[m.end(1) :] for c in candidates]
            turn_ids = [tokenize(tokenizer, x) for x in texts]
            name_tokens = [
                tokens_through(tokenizer, x, m.start(1) + len(c))
                for x, c in zip(texts, candidates, strict=True)
            ]
            logged = candidates.index(name)
            if turn_ids[logged] != ids[start:end]:
                raise ValueError("Turn tokens differ from the example's.")
            value = str(call["function"]["arguments"][key])
            slots.append(Slot(key, value, candidates, logged))
            positions.append(
                {
                    "start": start,
                    "end": end,
                    "logged": logged,
                    "turns": turn_ids,
                    "name_tokens": name_tokens,
                }
            )
    graph = build_graph(spec, slots)
    return {
        "input_ids": ids,
        "assistant_masks": mask,
        "positions": positions,
        "moves": graph.moves,
        "states": graph.states,
        "logged_states": graph.logged_states,
    }


def build_s3_dataset(
    run_dir: Path,
    fmt: ChatFormat,
    rules_in_prompt: bool,
    keep: str = "joint",
    steps: tuple[int, int] | None = None,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Builds the S3 examples of a source run (the spliced episodes of S1-splice).

    :param run_dir: The source run folder.
    :param fmt: Chat format of the policy.
    :param rules_in_prompt: The source run's setting.
    :param keep: The keep rule (`offline_data.EpisodeReader`).
    :param steps: Range of source training steps (`offline_data.read_source_run`).
    :returns: The examples and a summary (as `offline_data.build_dataset`).
    """
    episodes, counts = read_source_run(run_dir, fmt, rules_in_prompt, keep, steps)
    tasks = {t["task_id"]: t for t in load_split("train")}
    reader = EpisodeReader(fmt, rules_in_prompt, {})
    examples: list[dict[str, Any]] = []
    for e in episodes:
        ex = s3_example(reader, e, build_spec(tasks[e.task_id]), fmt.tokenizer)
        examples.append({"task_id": e.task_id, "step": e.step, **ex})
    positions = [len(x["positions"]) for x in examples]
    sizes = {
        "tokens": sum(len(x["input_ids"]) for x in examples),
        "trained_tokens": sum(sum(x["assistant_masks"]) for x in examples),
        "positions": sum(positions),
        "max_positions": max(positions, default=0),
        "max_states": max((max(x["states"], default=0) for x in examples), default=0),
        "violating_moves_after_logged": sum(
            len(StateGraph(x["moves"], x["states"], x["logged_states"]).violating(j))
            for x in examples
            for j in range(len(x["positions"]))
        ),
    }
    settings = {"source_run": str(run_dir), "method": "s3", "splice": True, "keep": keep}
    return examples, summarize(examples, settings, steps, sizes, counts)
