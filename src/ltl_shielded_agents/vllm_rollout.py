"""Rollouts with vLLM as the generation step (`lsa-eval --backend vllm`).

`VllmRunner` is a `RolloutRunner` with another `generate`: the multi-turn loop, the
tokenization (prompt ids, tool suffix ids), `parse_response`, the limits and the end reasons
are inherited unchanged, so both backends build the same tokens. Only the step "token ids in,
new ids out" runs in vLLM.

Why vLLM: every E2 episode starts with the same ~10k-token system prompt (one task's trials
share all of it), and every tool round sends the whole context again. vLLM's prefix caching
keeps the computed keys and values of earlier rounds and of the shared prompt, so each round
mostly computes only the new tokens; HF `generate` reads the whole context every round.

vLLM is installed only on the GCP VMs (Poetry group `vllm`), so this module imports it only
inside `load_vllm_runner`.
"""

from __future__ import annotations

import json
from collections.abc import Callable
from pathlib import Path
from typing import Any

from transformers import GenerationConfig

from ltl_shielded_agents.rollout import (
    ChatFormat,
    RolloutConfig,
    RolloutRunner,
    cut_turn,
    stop_token_ids,
)

# The LoRA ranks vLLM 0.32 accepts as `max_lora_rank` (`vllm/config/lora.py`).
VLLM_LORA_RANKS = (1, 8, 16, 32, 64, 128, 256, 320, 512)


def lora_rank_slot(rank: int) -> int:
    """The smallest `max_lora_rank` vLLM accepts that holds an adapter of rank `rank`.

    :param rank: The adapter's rank (`r` in `adapter_config.json`).
    :returns: An allowed `max_lora_rank`.
    :raises ValueError: If the rank is larger than vLLM allows.
    """
    for slot in VLLM_LORA_RANKS:
        if slot >= rank:
            return slot
    raise ValueError(f"LoRA rank {rank} is larger than vLLM allows ({VLLM_LORA_RANKS[-1]}).")


class VllmRunner(RolloutRunner):
    """A `RolloutRunner` whose generation step runs in a vLLM engine.

    :param engine: A `vllm.LLM` (or a test double with the same `generate`).
    :param tokenizer: The policy's tokenizer (HF).
    :param config: Generation settings.
    :param eos_ids: Tokens that end a turn (`stop_token_ids`), the same set as the HF backend.
    :param sampling_params: `vllm.SamplingParams` (passed in, so tests run without vLLM).
    :param max_model_len: The engine's `max_model_len`.
    :param lora_request: A `vllm.lora.request.LoRARequest` for an adapter, or `None`.
    """

    def __init__(
        self,
        engine: Any,
        tokenizer: Any,
        config: RolloutConfig,
        eos_ids: set[int],
        sampling_params: Callable[..., Any],
        max_model_len: int,
        lora_request: Any = None,
    ) -> None:
        # No HF model: only the chat format of the base class is set up.
        ChatFormat.__init__(self, tokenizer, config.enable_thinking)
        self.model = None  # the HF backend's model and padding are not used here
        self.engine = engine
        self.config = config
        self.eos_ids = set(eos_ids)
        self.sampling_params = sampling_params
        self.max_model_len = max_model_len
        self.lora_request = lora_request

    def generate(self, sequences: list[list[int]], max_new: list[int]) -> list[list[int]]:
        """Generates one turn for each sequence, cut after the first EOS (same contract as HF).

        A sequence with a limit of 0 gets no new tokens without asking vLLM (it needs at least
        one token per request).

        :param sequences: Token ids so far, one list per episode.
        :param max_new: Token limit per episode for this turn.
        :returns: The new token ids per episode, including the EOS token if one was produced.
        :raises ValueError: If a sequence plus its limit does not fit in `max_model_len`.
        """
        cfg = self.config
        todo = [i for i, limit in enumerate(max_new) if limit > 0]
        for i in todo:
            if len(sequences[i]) + max_new[i] > self.max_model_len:
                raise ValueError(
                    f"{len(sequences[i])} tokens plus a turn of {max_new[i]} do not fit in "
                    f"max_model_len {self.max_model_len}; raise --vllm-max-model-len."
                )
        stop = sorted(self.eos_ids)
        params = [
            self.sampling_params(
                n=1,
                temperature=cfg.temperature,
                top_p=cfg.top_p,
                top_k=cfg.top_k,
                min_p=0.0,
                repetition_penalty=1.0,
                max_tokens=max_new[i],
                stop_token_ids=stop,
                detokenize=False,  # the loop decodes the ids itself
            )
            for i in todo
        ]
        result: list[list[int]] = [[] for _ in sequences]
        if not todo:
            return result
        outputs = self.engine.generate(
            [{"prompt_token_ids": list(sequences[i])} for i in todo],
            params,
            use_tqdm=False,
            lora_request=self.lora_request,
        )
        for i, out in zip(todo, outputs, strict=True):
            result[i] = cut_turn(list(out.outputs[0].token_ids), max_new[i], self.eos_ids)
        return result


def load_vllm_runner(
    model: str,
    adapter: str,
    tokenizer: Any,
    config: RolloutConfig,
    gpu_memory: float,
    max_model_len: int,
    seed: int,
) -> VllmRunner:
    """Starts a vLLM engine for `model` (with an optional LoRA adapter) and wraps it.

    The adapter is applied by vLLM's LoRA support, not merged: no merged copy of the model is
    written, and the adapter is computed separately from the base weights, as PEFT does in the
    HF backend.

    :param model: Hugging Face model id.
    :param adapter: LoRA checkpoint folder (`adapter_config.json`, `adapter_model.safetensors`),
        or empty for the base model.
    :param tokenizer: The model's tokenizer (HF), used for the chat format.
    :param config: Generation settings.
    :param gpu_memory: Share of the GPU memory vLLM may use (weights, activations, KV cache).
    :param max_model_len: Longest sequence (prompt plus episode) vLLM must hold.
    :param seed: Seed of vLLM's sampler.
    :returns: The runner.
    """
    # vLLM is installed only on the GCP VMs (optional Poetry group `vllm`), not on the laptop.
    from vllm import LLM, SamplingParams  # noqa: PLC0415
    from vllm.lora.request import LoRARequest  # noqa: PLC0415

    lora_kwargs: dict[str, Any] = {}
    lora_request = None
    if adapter:
        rank = json.loads((Path(adapter) / "adapter_config.json").read_text())["r"]
        lora_kwargs = dict(enable_lora=True, max_loras=1, max_lora_rank=lora_rank_slot(rank))
        lora_request = LoRARequest("adapter", 1, str(Path(adapter).resolve()))
    engine = LLM(
        model=model,
        dtype="bfloat16",
        seed=seed,
        gpu_memory_utilization=gpu_memory,
        max_model_len=max_model_len,
        enable_prefix_caching=True,
        **lora_kwargs,
    )
    # The job log should show what the engine got: the quantization of the checkpoint (FP8
    # checkpoints run weight-only on GPUs without FP8 arithmetic) and the KV cache size.
    vllm_config = engine.llm_engine.vllm_config
    cache = vllm_config.cache_config
    print(
        f"vLLM engine: quantization {vllm_config.model_config.quantization}, KV cache "
        f"{cache.num_gpu_blocks} blocks × {cache.block_size} = "
        f"{(cache.num_gpu_blocks or 0) * (cache.block_size or 0)} tokens",
        flush=True,
    )
    eos_ids = stop_token_ids(GenerationConfig.from_pretrained(model), tokenizer)
    return VllmRunner(
        engine, tokenizer, config, eos_ids, SamplingParams, max_model_len, lora_request
    )
