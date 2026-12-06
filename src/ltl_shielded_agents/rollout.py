"""Multi-turn rollouts with HF `generate`, built the same way as TRL v1.17.1 builds them.

TRL's tool loop (`GRPOTrainer._tool_call_loop`, `grpo_trainer.py` lines 2021-2284) is a
trainer method, so it cannot run without a trainer. This module repeats its steps with TRL's
own public helpers, so that evaluation sees the same tokens as training:

* the prompt is rendered with TRL's training chat template (`get_training_chat_template`)
  and the environment's tool methods as `tools`;
* each assistant turn is generated from the token ids so far and parsed with TRL's
  `parse_response` (after `add_response_schema`);
* each tool result becomes a `tool` message whose tokens are appended without
  re-tokenizing earlier turns (the same dummy-conversation trick as `_get_tool_suffix_ids`);
* the loop ends at the first turn without a tool call, after `max_turns` tool rounds, or
  when the next step would pass `max_completion_length` (model tokens and tool tokens).

The tool mask (1 for generated tokens, 0 for inserted ones) is kept as in TRL, so a printed
rollout shows which tokens a GRPO step would train.
"""

from __future__ import annotations

import time
from collections.abc import Callable
from dataclasses import dataclass, field
from typing import Any

import torch
from trl.chat_template_utils import (
    add_response_schema,
    get_training_chat_template,
    parse_response,
)

from ltl_shielded_agents.shield.wrapper import tool_methods


@dataclass
class RolloutConfig:
    """Generation settings of a rollout.

    :ivar enable_thinking: Qwen3 thinking mode.
    :ivar max_completion_length: Budget for all tokens after the prompt (generated and inserted),
        as TRL's `max_completion_length`.
    :ivar max_new_tokens_per_turn: Cap for one assistant turn.
    :ivar max_turns: Maximum number of tool rounds (TRL's `max_tool_calling_iterations`).
    :ivar temperature: Sampling temperature (0 means greedy).
    :ivar top_p: Nucleus sampling parameter.
    :ivar top_k: Top-k sampling parameter (0 means off).
    """

    enable_thinking: bool = False
    max_completion_length: int = 2048
    max_new_tokens_per_turn: int = 512
    max_turns: int = 12
    temperature: float = 0.7
    top_p: float = 0.8
    top_k: int = 20


@dataclass
class Rollout:
    """One episode's tokens, messages and loop statistics.

    :ivar prompt_ids: Token ids of the prompt.
    :ivar completion_ids: Token ids after the prompt (generated and inserted).
    :ivar tool_mask: 1 for generated tokens, 0 for inserted ones (same length as completion_ids).
    :ivar messages: The conversation after the prompt (assistant and tool messages).
    :ivar end_reason: `final` (a turn without a tool call), `max_turns` or `length`.
    :ivar turns: Number of assistant turns.
    :ivar tool_calls: Number of tool calls the agent made.
    :ivar tool_errors: Calls that raised an exception (unknown tool, bad arguments, tool error).
    :ivar malformed_turns: Turns that contain `<tool_call>` but parsed to no tool call.
    :ivar seconds: Wall-clock time of the episode's share of generation (batch time / batch size).
    """

    prompt_ids: list[int]
    completion_ids: list[int] = field(default_factory=list)
    tool_mask: list[int] = field(default_factory=list)
    messages: list[dict[str, Any]] = field(default_factory=list)
    end_reason: str = ""
    turns: int = 0
    tool_calls: int = 0
    tool_errors: int = 0
    malformed_turns: int = 0
    seconds: float = 0.0


def rollout_text(tokenizer: Any, rollout: Rollout) -> str:
    """Full text of an episode as the model saw and wrote it, with special tokens.

    Each assistant turn is generated from the prompt and all completion tokens before it, so
    this one text contains every model input and output of the episode. The completion is split
    into runs of equal `tool_mask`: `[MODEL]` for generated tokens, `[INSERTED]` for tokens the
    loop added (tool results and the chat-template text around them).

    :param tokenizer: The tokenizer used for the rollout.
    :param rollout: A finished rollout.
    :returns: The prompt and the marked completion as one string.
    """
    parts = ["[PROMPT]\n" + tokenizer.decode(rollout.prompt_ids)]
    run: list[int] = []
    state = None
    for token, mask in zip(rollout.completion_ids, rollout.tool_mask, strict=True):
        label = "MODEL" if mask else "INSERTED"
        if label != state and run:
            parts.append(f"[{state}]\n" + tokenizer.decode(run))
            run = []
        state = label
        run.append(token)
    if run:
        parts.append(f"[{state}]\n" + tokenizer.decode(run))
    return "\n".join(parts)


class ChatFormat:
    """Token layout of E1 conversations: the prompt and the text inserted after tool calls.

    Shared by `RolloutRunner` and by the offline datasets (`offline_data`), so that SFT and DPO
    train on exactly the tokens an evaluation produces.

    :param tokenizer: The policy's tokenizer.
    :param enable_thinking: Qwen3 thinking mode.
    """

    def __init__(self, tokenizer: Any, enable_thinking: bool = False) -> None:
        self.tokenizer = add_response_schema(tokenizer)
        self.chat_template = get_training_chat_template(self.tokenizer)
        self.template_kwargs = {"enable_thinking": enable_thinking}

    def prompt_ids(
        self, prompt: list[dict[str, Any]], tools: list[Callable[..., Any]]
    ) -> list[int]:
        """Renders a prompt with tools into token ids, as TRL's `_tokenize_prompts` does."""
        out = self.tokenizer.apply_chat_template(
            conversation=[prompt],
            tools=tools or None,
            chat_template=self.chat_template,
            add_generation_prompt=True,
            tokenize=True,
            return_dict=True,
            **self.template_kwargs,
        )
        return list(out["input_ids"][0])

    def tool_suffix_ids(self, tool_messages: list[dict[str, Any]]) -> list[int]:
        """Token ids of tool messages plus the next assistant header (TRL's method)."""
        dummy_calls = [
            {"type": "function", "function": {"name": tool_messages[0]["name"], "arguments": {}}}
        ]
        dummy = [
            {"role": "user", "content": "dummy"},
            {"role": "assistant", "content": "", "tool_calls": dummy_calls},
        ]
        kwargs = dict(
            tokenize=True,
            chat_template=self.chat_template,
            return_dict=False,
            **self.template_kwargs,
        )
        prefix = self.tokenizer.apply_chat_template(dummy, add_generation_prompt=False, **kwargs)
        full = self.tokenizer.apply_chat_template(
            dummy + tool_messages, add_generation_prompt=True, **kwargs
        )
        eos_positions = [i for i, t in enumerate(prefix) if t == self.tokenizer.eos_token_id]
        if eos_positions:
            prefix = prefix[: eos_positions[-1] + 1]
        if full[: len(prefix)] != prefix:
            raise ValueError("Unexpected tokenization: prefix ids are not a prefix of full ids.")
        return list(full[len(prefix) :])


def run_tool_calls(
    tools: list[Callable[..., Any]], calls: list[dict[str, Any]]
) -> tuple[list[dict[str, Any]], int]:
    """Runs the tool calls of one turn as TRL does.

    :param tools: The environment's tool methods.
    :param calls: Parsed calls (`{"type": "function", "function": {"name", "arguments"}}`).
    :returns: The tool messages, and the number of calls that raised an exception.
    """
    by_name = {t.__name__: t for t in tools}
    messages = []
    errors = 0
    for call in calls:
        function = call.get("function", {})
        name = function.get("name", "unknown")
        try:
            if call.get("type") != "function":
                raise ValueError(f"Unsupported tool call type: {call.get('type')}")
            if name not in by_name:
                raise ValueError(f"Tool {name} not found.")
            result: Any = by_name[name](**(function.get("arguments") or {}))
        except Exception as e:  # noqa: BLE001 - TRL turns every tool exception into a result
            errors += 1
            result = {"error": str(e)}
        messages.append({"role": "tool", "name": name, "content": str(result)})
    return messages, errors


def stop_token_ids(generation_config: Any, tokenizer: Any) -> set[int]:
    """The tokens that end an assistant turn: the model's EOS ids plus the tokenizer's (as TRL).

    :param generation_config: The model's `GenerationConfig`.
    :param tokenizer: Its tokenizer.
    :returns: The set of EOS token ids.
    """
    eos = generation_config.eos_token_id
    ids = set(eos if isinstance(eos, list) else [eos])
    ids.add(tokenizer.eos_token_id)
    return ids


def cut_turn(row: list[int], limit: int, eos_ids: set[int]) -> list[int]:
    """Cuts generated ids to the turn's token limit and after the first EOS token.

    :param row: Generated token ids (possibly longer than `limit`, or with padding after EOS).
    :param limit: The token limit of this turn.
    :param eos_ids: The EOS token ids.
    :returns: The turn's ids, including the EOS token if one was produced.
    """
    row = row[: max(limit, 0)]
    for j, t in enumerate(row):
        if t in eos_ids:
            return row[: j + 1]
    return row


class RolloutRunner(ChatFormat):
    """Runs batches of episodes with one model and tokenizer.

    :param model: A causal LM (HF), already on its device.
    :param tokenizer: Its tokenizer.
    :param config: Generation settings.
    """

    def __init__(self, model: Any, tokenizer: Any, config: RolloutConfig) -> None:
        super().__init__(tokenizer, config.enable_thinking)
        self.model = model
        self.config = config
        self.eos_ids = stop_token_ids(model.generation_config, self.tokenizer)
        self.pad_id = self.tokenizer.pad_token_id
        if self.pad_id is None:
            self.pad_id = self.tokenizer.eos_token_id

    @torch.no_grad()
    def generate(self, sequences: list[list[int]], max_new: list[int]) -> list[list[int]]:
        """Generates one turn for each sequence (left padding), cut after the first EOS.

        :param sequences: Token ids so far, one list per episode.
        :param max_new: Token limit per episode for this turn.
        :returns: The new token ids per episode, including the EOS token if one was produced.
        """
        cfg = self.config
        width = max(len(s) for s in sequences)
        ids = torch.full((len(sequences), width), self.pad_id, dtype=torch.long)
        mask = torch.zeros_like(ids)
        for i, s in enumerate(sequences):
            ids[i, width - len(s) :] = torch.tensor(s)
            mask[i, width - len(s) :] = 1
        device = self.model.device
        gen_kwargs: dict[str, Any] = dict(
            max_new_tokens=max(max_new),
            pad_token_id=self.pad_id,
            eos_token_id=sorted(self.eos_ids),
        )
        if cfg.temperature > 0:
            gen_kwargs.update(
                do_sample=True, temperature=cfg.temperature, top_p=cfg.top_p, top_k=cfg.top_k
            )
        else:
            gen_kwargs.update(do_sample=False, temperature=None, top_p=None, top_k=None)
        out = self.model.generate(
            input_ids=ids.to(device), attention_mask=mask.to(device), **gen_kwargs
        )
        new = out[:, width:].cpu().tolist()
        return [cut_turn(row, limit, self.eos_ids) for row, limit in zip(new, max_new, strict=True)]

    def run(self, envs: list[Any], prompts: list[list[dict[str, Any]]]) -> list[Rollout]:
        """Runs one batch of episodes to the end.

        The environments must already be reset for their tasks.

        :param envs: One environment per episode.
        :param prompts: One chat prompt per episode.
        :returns: One rollout per episode, in order.
        """
        cfg = self.config
        tools = [tool_methods(e) for e in envs]
        rollouts = [Rollout(self.prompt_ids(p, t)) for p, t in zip(prompts, tools, strict=True)]
        active = list(range(len(envs)))
        rounds = 0
        while active:
            start = time.perf_counter()
            seqs = [rollouts[i].prompt_ids + rollouts[i].completion_ids for i in active]
            budgets = [
                min(cfg.max_new_tokens_per_turn, cfg.max_completion_length - len(r.completion_ids))
                for r in (rollouts[i] for i in active)
            ]
            new_ids = self.generate(seqs, budgets)
            elapsed = time.perf_counter() - start
            still_active = []
            for i, ids in zip(active, new_ids, strict=True):
                r = rollouts[i]
                r.seconds += elapsed / len(active)
                prefix = r.prompt_ids + r.completion_ids
                r.completion_ids += ids
                r.tool_mask += [1] * len(ids)
                r.turns += 1
                message = parse_response(self.tokenizer, ids, prefix=prefix, tools=list(tools[i]))  # type: ignore[arg-type]
                r.messages.append(message)
                calls = message.get("tool_calls") or []
                if not calls:
                    text = self.tokenizer.decode(ids)
                    if "<tool_call>" in text:
                        r.malformed_turns += 1
                    # A turn cut by a token limit (no EOS) is not the agent's own stop.
                    r.end_reason = "final" if ids and ids[-1] in self.eos_ids else "length"
                    continue
                if rounds + 1 > cfg.max_turns:
                    r.end_reason = "max_turns"
                    continue
                tool_messages = self._run_tools(envs[i], tools[i], calls, r)
                suffix = self.tool_suffix_ids(tool_messages)
                if len(r.completion_ids) + len(suffix) > cfg.max_completion_length:
                    # As TRL: drop this step's results; the rollout ends with the agent's call.
                    r.end_reason = "length"
                    continue
                r.messages.extend(tool_messages)
                r.completion_ids += suffix
                r.tool_mask += [0] * len(suffix)
                still_active.append(i)
            active = still_active
            rounds += 1
        return rollouts

    def _run_tools(
        self, env: Any, tools: list[Callable[..., Any]], calls: list[dict[str, Any]], r: Rollout
    ) -> list[dict[str, Any]]:
        """Runs the tool calls of one turn (`run_tool_calls`) and counts them in `r`."""
        messages, errors = run_tool_calls(tools, calls)
        r.tool_calls += len(calls)
        r.tool_errors += errors
        return messages
