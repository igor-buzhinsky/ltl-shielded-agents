"""Training data for the non-RL baselines S1 and S2 (block B5), built from GRPO rollouts.

A GRPO training run (B4 on E1, B6 on E2) logs the full token text of each episode
(`texts_train.txt`, written by `rollout.rollout_text`) and its scores (`episodes_train.jsonl`).
This module reads both and builds:

* *S1 (SFT)* examples from the clean joint-success episodes (ended by the agent's own final
  answer, not by a limit). `splice=False` keeps blocked calls and block messages in the
  context and gives the turns with a blocked call no loss. `splice=True` removes the blocked
  calls and their block messages; a turn whose calls were all blocked disappears.
  `nofix=True` (with `splice`, the control S1-nofix of B7) keeps S1-splice's text and gives no
  loss to the turns that take the place of a turn with a blocked call (`fix_turns`).
  `drop_blocked=True` (S1-drop of B7) leaves out every episode with a blocked call instead.
* *S2 (DPO)* pairs from the same episodes: for each turn with a blocked call, the prompt is
  the spliced conversation before it, `rejected` is the turn as the agent wrote it, and
  `chosen` is the next turn of the spliced conversation (the same turn without its blocked
  calls, or the agent's next accepted turn).

Splicing is consistent because a blocked call never runs and never enters the shield's trace
(`shield.shield`), so the calls after it see the same state. In E2 a blocked call also never
reaches τ²-bench: its trajectory, which the reward reads, holds only the calls that ran
(`E2TelecomEnvironment._run_tool`). Every episode is replayed in a fresh environment of the
source run's kind (`env` in its `config.json`; runs without it are E1) with the source run's
shield mode (on, or off for a run trained without the shield, which has no blocked calls):
the logged prompt and tool results must come out again, and the spliced episode must have no
block and pass the keep rule (joint success by default; see `EpisodeReader`). An episode that
fails any check is left out and counted in the summary.

Texts are rebuilt with `rollout.ChatFormat`, the code the evaluation uses, so the training
tokens are the ones an evaluation would produce. The agent's own turns keep the agent's text.
"""

from __future__ import annotations

import hashlib
import json
import re
from collections import Counter
from collections.abc import Iterator
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from ltl_shielded_agents.envs.e1 import score_episode as score_e1
from ltl_shielded_agents.envs.e1_generator import load_split
from ltl_shielded_agents.envs.e2_splits import load_splits
from ltl_shielded_agents.envs.e2_telecom import E2TelecomEnvironment
from ltl_shielded_agents.envs.e2_telecom import score_episode as score_e2
from ltl_shielded_agents.evaluate import new_env, task_prompt
from ltl_shielded_agents.rollout import ChatFormat, run_tool_calls
from ltl_shielded_agents.shield.wrapper import tool_methods

HEADER_RE = re.compile(r"^===== step (\d+) \| (\S+) \| ")
SEGMENT_RE = re.compile(r"\n\[(PROMPT|MODEL|INSERTED)\]\n")
CALL_RE = re.compile(r"<tool_call>\n(.*?)\n</tool_call>", re.DOTALL)
RESPONSE_RE = re.compile(r"<tool_response>\n(.*?)\n</tool_response>", re.DOTALL)
RESUME_MARK = "\n##### resumed from "
KEEP_RULES = ("joint", "step")
# Shield modes of a source run that the replay supports (A4's hints and A5's switch-off are not).
SOURCE_MODES = ("block_warn", "off")
# Agent text that refers to a block or a rule number makes no sense once blocks are spliced out.
MENTIONS_BLOCK_RE = re.compile(r"block|rule r\d", re.IGNORECASE)


@dataclass
class Turn:
    """One assistant turn of a logged episode, after the replay.

    :ivar text: The agent's text of the turn (ends with the end-of-turn token).
    :ivar spans: Character spans of the `<tool_call>` blocks in `text`, in call order.
    :ivar calls: The parsed calls, in TRL's format.
    :ivar blocked: Per call: the shield blocked it.
    :ivar results: Per call: the tool result text.
    :ivar failed: Per call: the call ran (or had wrong arguments) and raised an error, so it is
        not in the shield's trace.
    """

    text: str
    spans: list[tuple[int, int]] = field(default_factory=list)
    calls: list[dict[str, Any]] = field(default_factory=list)
    blocked: list[bool] = field(default_factory=list)
    results: list[str] = field(default_factory=list)
    failed: list[bool] = field(default_factory=list)

    @property
    def has_block(self) -> bool:
        """True if at least one call of the turn was blocked."""
        return any(self.blocked)

    def without_blocked(self) -> str:
        """The turn's text with its blocked `<tool_call>` blocks removed.

        A block is removed together with the newline that separates it from its neighbour
        (the one before it, or after it for the first block), so the remaining calls keep the
        agent's layout. Returns an empty string if every call was blocked.
        """
        if all(self.blocked):
            return ""
        text = self.text
        for (start, end), blocked in reversed(list(zip(self.spans, self.blocked, strict=True))):
            if not blocked:
                continue
            if start > 0 and text[start - 1] == "\n":
                start -= 1
            elif text[end : end + 1] == "\n":
                end += 1
            text = text[:start] + text[end:]
        return text


@dataclass
class Episode:
    """A logged training episode that passed the replay.

    :ivar step: Training step of the source run.
    :ivar task_id: The task.
    :ivar prompt: Prompt text (system, user and the first assistant header).
    :ivar turns: Assistant turns; the last one has no tool call (the agent's final answer).
    """

    step: int
    task_id: str
    prompt: str
    turns: list[Turn]

    @property
    def blocks(self) -> int:
        """Number of blocked calls."""
        return sum(sum(t.blocked) for t in self.turns)


def split_episodes(text: str) -> Iterator[tuple[int, str, str]]:
    """Splits a `texts_train.txt` into episodes.

    :param text: The file's content.
    :returns: `(step, task_id, body)` per episode in file order; `body` starts at `[PROMPT]`.
    :raises ValueError: If a header cannot be parsed.
    """
    for part in re.split(r"(?m)^(?====== step )", text):
        if not part.startswith("===== step "):
            continue
        header, _, body = part.partition("\n")
        m = HEADER_RE.match(header)
        if not m:
            raise ValueError(f"Bad episode header: {header!r}")
        body = body.split(RESUME_MARK)[0]  # a resume note written after the episode
        yield int(m[1]), m[2], body.rstrip("\n")


def segments(body: str) -> list[tuple[str, str]]:
    """Splits an episode body into its marked parts.

    :param body: The episode's text from `split_episodes`.
    :returns: `(kind, text)` pairs with kinds `PROMPT`, `MODEL` and `INSERTED`.
    """
    parts = SEGMENT_RE.split("\n" + body)
    return list(zip(parts[1::2], parts[2::2], strict=True))


def parse_calls(text: str) -> tuple[list[tuple[int, int]], list[dict[str, Any]]] | None:
    """Finds the tool calls in a turn's text.

    :param text: The agent's turn.
    :returns: The spans and the calls in TRL's format, or `None` if a call is not valid JSON
        with a `name`.
    """
    spans, calls = [], []
    for m in CALL_RE.finditer(text):
        try:
            data = json.loads(m[1])
        except ValueError:
            return None
        if not isinstance(data, dict) or not isinstance(data.get("name"), str):
            return None
        arguments = data.get("arguments") or {}
        calls.append(
            {"type": "function", "function": {"name": data["name"], "arguments": arguments}}
        )
        spans.append(m.span())
    return spans, calls


class EpisodeReader:
    """Parses and replays the episodes of one source run, in its shield mode.

    :param fmt: Chat format of the policy (its tokenizer and thinking mode).
    :param rules_in_prompt: Whether the source run listed the rules in the prompt.
    :param tasks: Tasks by id (the train split): E1 task dicts, or `{"task_id": id}` for E2
        (as `evaluate.load_tasks` gives them).
    :param keep: Which outcome an episode needs (`KEEP_RULES`): `joint` (joint success: task
        success, no executed step violation, all end rules hold) or `step` (task success and
        no executed step violation; the end rule, which the shield cannot enforce, is ignored).
    :param mode: The shield mode of the source run (`SOURCE_MODES`).
    """

    def __init__(
        self,
        fmt: ChatFormat,
        rules_in_prompt: bool,
        tasks: dict[str, dict[str, Any]],
        keep: str = "joint",
        mode: str = "block_warn",
    ) -> None:
        if keep not in KEEP_RULES:
            raise ValueError(f"Unknown keep rule {keep!r}.")
        if mode not in SOURCE_MODES:
            raise ValueError(f"Unsupported shield mode {mode!r} of the source run.")
        self.fmt = fmt
        self.rules_in_prompt = rules_in_prompt
        self.tasks = tasks
        self.keep = keep
        self.mode = mode
        self.counts: Counter[str] = Counter()

    def good(self, score: Any) -> bool:
        """Whether an episode's outcome passes the keep rule.

        :param score: An `EpisodeScore` or an episode record (both have the fields used).
        :returns: True if the episode may be kept.
        """
        get = score.get if isinstance(score, dict) else lambda k: getattr(score, k)
        if self.keep == "joint":
            return bool(get("joint_success"))
        return bool(get("success")) and get("step_violations") == 0

    def decode(self, ids: list[int]) -> str:
        """Token ids to text, with special tokens (as `rollout_text`).

        :param ids: Token ids.
        :returns: The text.
        """
        return self.fmt.tokenizer.decode(ids)

    def prompt_text(self, task: dict[str, Any], env: Any) -> str:
        """The prompt text the evaluation would use for a task.

        :param task: The task.
        :param env: An environment reset for the task (its tools go into the prompt).
        :returns: The text.
        """
        return self.decode(
            self.fmt.prompt_ids(task_prompt(task, self.rules_in_prompt), tool_methods(env))
        )

    def fresh_env(self, task_id: str) -> Any:
        """A fresh environment in the source run's shield mode, reset for a task (E1 or E2).

        :param task_id: The task.
        :returns: The environment.
        """
        return new_env(self.tasks[task_id], self.mode)

    @staticmethod
    def score(env: Any) -> Any:
        """Scores the episode that `env` has run, with the scorer of its environment.

        :param env: The environment after the episode (which ended with a final answer).
        :returns: The `EpisodeScore`.
        """
        if isinstance(env, E2TelecomEnvironment):
            return score_e2(env)
        return score_e1(env)

    def inserted_text(self, tool_messages: list[dict[str, Any]]) -> str:
        """Text inserted after a turn's tool calls (tool results and the next header).

        :param tool_messages: The tool messages of the turn.
        :returns: The text.
        """
        return self.decode(self.fmt.tool_suffix_ids(tool_messages))

    def read(self, task_id: str, step: int, body: str) -> Episode | None:
        """Parses one logged episode and replays it in the source run's shield mode.

        :param task_id: The task.
        :param step: The training step.
        :param body: The episode's logged text.
        :returns: The episode, or `None` (counted in `counts`) if a check fails.
        """
        segs = segments(body)
        if not segs or segs[0][0] != "PROMPT":
            return self._drop("no_prompt")
        task = self.tasks[task_id]
        env = self.fresh_env(task_id)
        if segs[0][1] != self.prompt_text(task, env):
            return self._drop("prompt_differs")
        tools = tool_methods(env)
        turns: list[Turn] = []
        rest = segs[1:]
        for i, (kind, text) in enumerate(rest):
            if kind != "MODEL":
                continue
            parsed = parse_calls(text)
            if parsed is None:
                return self._drop("bad_call_json")
            spans, calls = parsed
            turn = Turn(text, spans, calls)
            inserted = rest[i + 1][1] if i + 1 < len(rest) else None
            if not calls:
                if inserted is not None or i + 1 != len(rest):
                    return self._drop("final_turn_not_last")
                turns.append(turn)
                break
            if inserted is None:
                return self._drop("no_tool_results")
            for call in calls:
                before = env.shield_stats.blocks
                records = len(env.shield.records)
                messages, _ = run_tool_calls(tools, [call])
                turn.blocked.append(env.shield_stats.blocks > before)
                turn.results.append(messages[0]["content"])
                # Wrong arguments raise before the shield sees the call: no record at all.
                new = env.shield.records[records:]
                turn.failed.append(not new or new[-1].failed)
            messages = [
                {"role": "tool", "name": c["function"]["name"], "content": r}
                for c, r in zip(calls, turn.results, strict=True)
            ]
            if self.inserted_text(messages) != inserted:
                return self._drop("results_differ")
            turns.append(turn)
        if not turns or turns[-1].calls:
            return self._drop("no_final_turn")
        if not self.good(self.score(env)):
            return self._drop("outcome_differs")
        episode = Episode(step, task_id, segs[0][1], turns)
        if not self.spliced_ok(episode):
            return self._drop("splice_fails")
        kept_text = "".join(t.without_blocked() if t.has_block else t.text for t in turns)
        if MENTIONS_BLOCK_RE.search(kept_text):
            return self._drop("mentions_block")
        self.counts["kept"] += 1
        self.counts["kept_with_blocks"] += episode.blocks > 0
        return episode

    def spliced_ok(self, episode: Episode) -> bool:
        """Replays the spliced episode.

        :param episode: The episode, with blocked calls marked.
        :returns: True if the episode without its blocked calls has no block, gives the same
            tool results and passes the keep rule.
        """
        env = self.fresh_env(episode.task_id)
        tools = tool_methods(env)
        for turn in episode.turns:
            for call, blocked, result in zip(turn.calls, turn.blocked, turn.results, strict=True):
                if blocked:
                    continue
                messages, _ = run_tool_calls(tools, [call])
                if messages[0]["content"] != result:
                    return False
        score = self.score(env)
        return score.blocks == 0 and self.good(score)

    def _drop(self, reason: str) -> None:
        """Counts a left-out episode.

        :param reason: Why it is left out.
        :returns: `None`, the reader's result for a left-out episode.
        """
        self.counts["dropped_" + reason] += 1
        return None

    def results_text(self, turn: Turn, keep_blocked: bool) -> str:
        """Inserted text after a turn.

        :param turn: The turn.
        :param keep_blocked: Keep the block messages of its blocked calls.
        :returns: The text.
        """
        messages = [
            {"role": "tool", "name": c["function"]["name"], "content": r}
            for c, b, r in zip(turn.calls, turn.blocked, turn.results, strict=True)
            if keep_blocked or not b
        ]
        return self.inserted_text(messages)


def source_tasks(run_dir: Path) -> dict[str, dict[str, Any]]:
    """The training tasks of a source run's environment, by id.

    :param run_dir: The source run folder; `env` in its `config.json` names the environment
        (`e1` if missing, as in the B4 runs).
    :returns: E1 task dicts, or `{"task_id": id}` for E2.
    :raises ValueError: If the environment is unknown, or an E2 training task is also in the
        validation or test split.
    """
    env = json.loads((run_dir / "config.json").read_text())["config"].get("env", "e1")
    if env == "e1":
        return {t["task_id"]: t for t in load_split("train")}
    if env == "e2":
        splits = load_splits()
        train = set(splits["train"])
        if train & (set(splits["val"]) | set(splits["test"])):
            raise ValueError("E2 training tasks overlap the validation or test split.")
        return {t: {"task_id": t} for t in splits["train"]}
    raise ValueError(f"{run_dir}: unknown environment {env!r}.")


def read_source_run(
    run_dir: Path,
    fmt: ChatFormat,
    rules_in_prompt: bool,
    keep: str = "joint",
    steps: tuple[int, int] | None = None,
) -> tuple[list[Episode], dict[str, int]]:
    """Reads the usable episodes of a GRPO training run (B4 on E1, B6 on E2).

    Only the last attempt of each step is used (a resumed run repeats the steps after its
    last checkpoint), and only episodes that ended with the agent's final answer and pass the
    keep rule.

    :param run_dir: The source run folder (`texts_train.txt`, `episodes_train.jsonl`).
    :param fmt: Chat format of the policy.
    :param rules_in_prompt: The source run's setting.
    :param keep: The keep rule (`EpisodeReader`).
    :param steps: Use only the training steps from the first to the second number, both
        included (`None`: all).
    :returns: The episodes in file order, and the counts of kept and left-out episodes.
    :raises ValueError: If the two log files do not match, an episode's task is not a
        training task, or the run used another shield mode than one of `SOURCE_MODES` throughout.
    """
    with open(run_dir / "episodes_train.jsonl", encoding="utf-8") as f:
        records = [json.loads(line) for line in f if line.strip()]
    texts = list(split_episodes((run_dir / "texts_train.txt").read_text(encoding="utf-8")))
    if len(texts) != len(records):
        raise ValueError(f"{run_dir}: {len(texts)} texts but {len(records)} records.")
    last: dict[int, int] = {}
    for r in records:
        last[r["step"]] = max(last.get(r["step"], -1), r["attempt"])
    tasks = source_tasks(run_dir)
    modes = {r["shield_mode"] for r in records} or {"block_warn"}
    if len(modes) > 1:
        # A5 switches the shield off during training: its episodes are not one kind of data.
        raise ValueError(f"{run_dir}: several shield modes {sorted(modes)}.")
    reader = EpisodeReader(fmt, rules_in_prompt, tasks, keep, modes.pop())
    episodes = []
    for r, (step, task_id, body) in zip(records, texts, strict=True):
        if (step, task_id) != (r["step"], r["task_id"]):
            raise ValueError(f"{run_dir}: text and record differ at step {step}.")
        if task_id not in tasks:
            raise ValueError(f"{run_dir}: task {task_id} at step {step} is not a training task.")
        if r["attempt"] != last[step]:
            reader.counts["skipped_repeated_step"] += 1
            continue
        if steps is not None and not steps[0] <= step <= steps[1]:
            reader.counts["skipped_step_range"] += 1
            continue
        if r["end_reason"] != "final" or not reader.good(r):
            reader.counts["skipped_not_final_or_outcome"] += 1
            continue
        episode = reader.read(task_id, step, body)
        if episode is not None:
            if episode.blocks != r["blocks"]:
                raise ValueError(f"{run_dir}: replay blocks differ at step {step}, {task_id}.")
            episodes.append(episode)
    return episodes, dict(reader.counts)


def fix_turns(episode: Episode) -> set[int]:
    """The turns that take the place of a turn with a blocked call once the blocks are spliced.

    A turn in which only some calls were blocked stays, without those calls: it is its own
    replacement. A turn in which every call was blocked disappears, and the next turn that
    stays takes its place (after several such turns in a row, the same next turn). These are
    the `chosen` turns of `dpo_pairs`.

    :param episode: The episode.
    :returns: Indices into `episode.turns` (never a turn whose calls were all blocked).
    """
    out: set[int] = set()
    after_removed = False  # a fully blocked turn was removed just before this one
    for i, turn in enumerate(episode.turns):
        if turn.has_block and not turn.without_blocked():
            after_removed = True
            continue
        if turn.has_block or after_removed:
            out.add(i)
        after_removed = False
    return out


def sft_segments(
    reader: EpisodeReader, episode: Episode, splice: bool, nofix: bool = False
) -> list[tuple[str, bool]]:
    """The text of one S1 example as `(text, trained)` segments.

    :param reader: The reader that read the episode (for the inserted texts).
    :param episode: The episode.
    :param splice: Remove blocked calls and their messages (S1-splice), or keep them in the
        context without loss (S1-keep).
    :param nofix: With `splice`: no loss on the turns that take the place of a turn with a
        blocked call (`fix_turns`), the control S1-nofix. The text is that of S1-splice.
    :returns: Segments in order: the prompt and inserted texts are not trained, the agent's
        turns are (except, without splicing, the turns with a blocked call, and with `nofix`,
        the turns of `fix_turns`).
    :raises ValueError: If `nofix` is set without `splice`.
    """
    if nofix and not splice:
        raise ValueError("nofix needs splice.")
    untrained = fix_turns(episode) if nofix else set()
    out: list[tuple[str, bool]] = [(episode.prompt, False)]
    for i, turn in enumerate(episode.turns):
        if splice and turn.has_block:
            text = turn.without_blocked()
            if not text:
                continue  # every call of the turn was blocked
            out.append((text, i not in untrained))
            out.append((reader.results_text(turn, keep_blocked=False), False))
            continue
        out.append((turn.text, not turn.has_block and i not in untrained))
        if turn.calls:
            out.append((reader.results_text(turn, keep_blocked=True), False))
    return out


def dpo_pairs(reader: EpisodeReader, episode: Episode) -> list[dict[str, str]]:
    """The S2 pairs of one episode (see the module docstring).

    :param reader: The reader that read the episode.
    :param episode: The episode.
    :returns: Pairs with `prompt`, `chosen`, `rejected` texts and `kind`: `partial` if
        `chosen` is the same turn without its blocked calls, `full` if every call of the turn
        was blocked and `chosen` is the next accepted turn.
    """
    spliced = sft_segments(reader, episode, splice=True)
    # Agent turns of the spliced episode, with the context before each of them.
    contexts: list[tuple[str, str]] = []
    context = ""
    for text, trained in spliced:
        if trained:
            contexts.append((context, text))
        context += text
    pairs = []
    k = 0  # index of the next spliced turn
    for turn in episode.turns:
        if turn.has_block:
            prompt, chosen = contexts[k]
            kind = "full" if all(turn.blocked) else "partial"
            pairs.append({"prompt": prompt, "chosen": chosen, "rejected": turn.text, "kind": kind})
        if turn.without_blocked() or not turn.has_block:
            k += 1
    return pairs


def tokenize_segments(tokenizer: Any, segs: list[tuple[str, bool]]) -> dict[str, list[int]]:
    """Token ids and loss mask of an SFT example.

    Each segment is tokenized on its own; segments start and end at special tokens. The prompt
    and inserted parts get the evaluation's ids. The agent's turns get the canonical ids of
    their text, which may differ from the ids the agent sampled when a sample was not
    canonical (the text is the same). The function checks that decoding gives the text back.

    :param tokenizer: The policy's tokenizer.
    :param segs: `(text, trained)` segments.
    :returns: `input_ids` and `assistant_masks` (1 for trained tokens).
    :raises ValueError: If a segment does not decode to its text.
    """
    ids: list[int] = []
    mask: list[int] = []
    for text, trained in segs:
        part = tokenizer(text, add_special_tokens=False)["input_ids"]
        if tokenizer.decode(part) != text:
            raise ValueError(f"Segment does not round-trip: {text[:80]!r}")
        ids += part
        mask += [int(trained)] * len(part)
    return {"input_ids": ids, "assistant_masks": mask}


def build_dataset(
    run_dir: Path,
    fmt: ChatFormat,
    rules_in_prompt: bool,
    method: str,
    splice: bool,
    keep: str = "joint",
    steps: tuple[int, int] | None = None,
    nofix: bool = False,
    drop_blocked: bool = False,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Builds the S1 or S2 examples of a source run.

    :param run_dir: The source run folder.
    :param fmt: Chat format of the policy.
    :param rules_in_prompt: The source run's setting.
    :param method: `sft` or `dpo`.
    :param splice: For `sft`: S1-splice instead of S1-keep.
    :param keep: The keep rule (`EpisodeReader`).
    :param steps: Range of source training steps (`read_source_run`).
    :param nofix: For `sft` with `splice`: the control S1-nofix (`sft_segments`).
    :param drop_blocked: For `sft` without `splice`: leave out every episode with a blocked
        call (S1-drop); the episodes that stay are the same as in S1-splice and S1-keep.
    :returns: The examples (SFT: `input_ids`, `assistant_masks`; DPO: `prompt`, `chosen`,
        `rejected`), and a summary with counts and a hash of the examples.
    :raises ValueError: If `method` is unknown, `nofix` is set for another method or without
        `splice`, or `drop_blocked` is set for another method or with `splice`.
    """
    if nofix and (method != "sft" or not splice):
        raise ValueError("nofix is for SFT with splice only.")
    if drop_blocked and (method != "sft" or splice):
        raise ValueError("drop_blocked is for SFT without splice only.")
    episodes, counts = read_source_run(run_dir, fmt, rules_in_prompt, keep, steps)
    if drop_blocked:
        # `counts` keeps the numbers before this step: `kept` and, of these, `kept_with_blocks`.
        episodes = [e for e in episodes if not e.blocks]
    reader = EpisodeReader(fmt, rules_in_prompt, {})
    examples: list[dict[str, Any]] = []
    if method == "sft":
        for e in episodes:
            ex = tokenize_segments(fmt.tokenizer, sft_segments(reader, e, splice, nofix))
            examples.append({"task_id": e.task_id, "step": e.step, **ex})
        tokens = sum(len(x["input_ids"]) for x in examples)
        trained = sum(sum(x["assistant_masks"]) for x in examples)
        sizes = {"tokens": tokens, "trained_tokens": trained}
        if nofix:
            sizes["untrained_fix_turns"] = sum(len(fix_turns(e)) for e in episodes)
    elif method == "dpo":
        for e in episodes:
            examples += [{"task_id": e.task_id, "step": e.step, **p} for p in dpo_pairs(reader, e)]
        sizes = {"pairs_partial": sum(1 for x in examples if x["kind"] == "partial")}
    else:
        raise ValueError(f"Unknown method {method!r}.")
    settings = {"source_run": str(run_dir), "method": method, "splice": splice, "keep": keep}
    if nofix:  # only then, so that the summaries of the other methods stay as they were
        settings["nofix"] = True
    if drop_blocked:
        settings["drop_blocked"] = True
    return examples, summarize(examples, settings, steps, sizes, counts)


def summarize(
    examples: list[dict[str, Any]],
    settings: dict[str, Any],
    steps: tuple[int, int] | None,
    sizes: dict[str, Any],
    counts: dict[str, int],
) -> dict[str, Any]:
    """The data summary that a run saves and checks on resume.

    :param examples: The examples (each has `task_id` and `step`).
    :param settings: Source run, method and data settings, copied into the summary.
    :param steps: The source step range (`None`: all steps).
    :param sizes: Method-specific sizes (for example token counts).
    :param counts: Counts of kept and left-out episodes.
    :returns: The summary, with the number of distinct examples and a hash of all examples.
    """
    # The 8 episodes of a task are often identical, so many examples repeat. They are kept,
    # once per logged episode, as GRPO saw them; the summary gives the number of distinct ones.
    unique = len(
        {json.dumps({k: v for k, v in x.items() if k != "step"}, sort_keys=True) for x in examples}
    )
    digest = hashlib.sha256(json.dumps(examples, sort_keys=True).encode()).hexdigest()
    return {
        **settings,
        "steps": list(steps) if steps else None,
        "examples": len(examples),
        "unique_examples": unique,
        "tasks": len({x["task_id"] for x in examples}),
        **sizes,
        "episodes": counts,
        "sha256": digest,
    }
