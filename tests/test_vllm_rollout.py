"""The vLLM backend without vLLM: the generate contract with a fake engine, and the switch."""

import dataclasses
import json
import math
from types import SimpleNamespace
from typing import Any

import pytest
import torch

from ltl_shielded_agents import evaluate
from ltl_shielded_agents.backend_check import sampling_probability
from ltl_shielded_agents.envs.e1 import E1Environment
from ltl_shielded_agents.envs.e1_generator import build_prompt, load_split
from ltl_shielded_agents.evaluate import build_runner, parse_args
from ltl_shielded_agents.rollout import ChatFormat, RolloutConfig, RolloutRunner, cut_turn
from ltl_shielded_agents.vllm_rollout import VllmRunner, lora_rank_slot


class FakeParams(dict):
    """Stands in for `vllm.SamplingParams`: keeps the keyword arguments."""


class ScriptedEngine:
    """Stands in for `vllm.LLM`: returns the next scripted turn for every prompt."""

    def __init__(self, turns: list[list[int]]) -> None:
        self.turns = turns
        self.calls: list[tuple[list[dict], list[FakeParams], Any]] = []

    def generate(self, prompts: list[dict], params: list, use_tqdm: bool, lora_request: Any):
        assert use_tqdm is False and len(prompts) == len(params)
        new = self.turns[len(self.calls)]
        self.calls.append((prompts, params, lora_request))
        return [SimpleNamespace(outputs=[SimpleNamespace(token_ids=tuple(new))]) for _ in prompts]


class ScriptedHF:
    """Stands in for an HF causal LM: appends the next scripted turn to every row."""

    def __init__(self, turns: list[list[int]], eos: list[int]) -> None:
        self.turns = turns
        self.generation_config = SimpleNamespace(eos_token_id=eos)
        self.device = "cpu"
        self.n = 0

    def generate(self, input_ids: torch.Tensor, attention_mask: torch.Tensor, **kw: Any):
        new = torch.tensor([self.turns[self.n]] * input_ids.shape[0])
        self.n += 1
        return torch.cat([input_ids, new], dim=1)


def eos_ids(fmt: ChatFormat) -> list[int]:
    tok = fmt.tokenizer
    return [tok.convert_tokens_to_ids("<|im_end|>"), tok.convert_tokens_to_ids("<|endoftext|>")]


def vllm_runner(
    fmt: ChatFormat, engine: Any, config: RolloutConfig, max_len: int = 100, **kw: Any
) -> VllmRunner:
    return VllmRunner(engine, fmt.tokenizer, config, set(eos_ids(fmt)), FakeParams, max_len, **kw)


def test_lora_rank_slot() -> None:
    assert [lora_rank_slot(r) for r in (1, 2, 8, 16, 17, 512)] == [1, 8, 8, 16, 32, 512]
    with pytest.raises(ValueError):
        lora_rank_slot(513)


def test_cut_turn() -> None:
    assert cut_turn([1, 2, 9, 3], 10, {9}) == [1, 2, 9]
    assert cut_turn([1, 2, 9, 3], 2, {9}) == [1, 2]
    assert cut_turn([1, 2], 0, {9}) == []


def test_generate_contract(fmt: ChatFormat) -> None:
    eos = eos_ids(fmt)
    engine = ScriptedEngine([[5, 6, eos[1], 7, 8]])
    config = RolloutConfig(temperature=0.7, top_p=0.8, top_k=20)
    runner = vllm_runner(fmt, engine, config, lora_request="adapter")
    out = runner.generate([[1, 2], [3], [4, 4, 4]], [10, 0, 2])
    # Cut after the first EOS (kept) and at the limit; a limit of 0 gives no tokens.
    assert out == [[5, 6, eos[1]], [], [5, 6]]
    (prompts, params, lora), *rest = engine.calls
    assert not rest and lora == "adapter"
    assert prompts == [{"prompt_token_ids": [1, 2]}, {"prompt_token_ids": [4, 4, 4]}]
    assert [p["max_tokens"] for p in params] == [10, 2]
    p = params[0]
    assert (p["temperature"], p["top_p"], p["top_k"], p["n"]) == (0.7, 0.8, 20, 1)
    assert p["stop_token_ids"] == sorted(eos) and p["detokenize"] is False
    assert (p["min_p"], p["repetition_penalty"]) == (0.0, 1.0)
    assert runner.generate([[1]], [0]) == [[]] and len(engine.calls) == 1
    with pytest.raises(ValueError, match="max_model_len"):
        runner.generate([[1] * 95], [6])


def test_vllm_and_hf_runners_build_the_same_rollout(fmt: ChatFormat) -> None:
    """The same model output gives the same tokens, messages and end reason in both loops."""
    tok = fmt.tokenizer
    eos = eos_ids(fmt)
    call = {"name": "get_order", "arguments": {"order_id": "O7181"}}
    turns = [
        tok.encode("<tool_call>\n" + json.dumps(call) + "\n</tool_call>") + [eos[0]],
        tok.encode("Done.") + [eos[0]],
    ]
    task = load_split("train")[0]
    config = RolloutConfig(max_turns=5, max_completion_length=2048)
    results = []
    for runner in (
        RolloutRunner(ScriptedHF(turns, eos), tok, config),
        vllm_runner(fmt, ScriptedEngine(turns), config, max_len=100_000),
    ):
        envs = [E1Environment(shield_mode="off") for _ in range(2)]
        for env in envs:
            env.reset(task=json.dumps(task))
        results.append(runner.run(envs, [build_prompt(task)] * 2))
    hf, vllm = ([dataclasses.replace(r, seconds=0.0) for r in rs] for rs in results)
    assert hf == vllm
    assert hf[0].end_reason == "final" and hf[0].tool_calls == 1 and hf[0].turns == 2


def test_backend_options() -> None:
    config = parse_args([])
    assert config.backend == "hf"  # E1 results stay reproducible
    config = parse_args(
        ["--backend", "vllm", "--vllm-gpu-memory", "0.5", "--vllm-max-model-len", "20000"]
    )
    assert (config.backend, config.vllm_gpu_memory, config.vllm_max_model_len) == (
        "vllm",
        0.5,
        20000,
    )
    with pytest.raises(SystemExit):
        parse_args(["--backend", "sglang"])


def test_build_runner_switch(monkeypatch: pytest.MonkeyPatch, fmt: ChatFormat) -> None:
    seen: dict[str, Any] = {}

    def fake_vllm(*args: Any) -> str:
        seen["args"] = args
        return "vllm runner"

    monkeypatch.setattr(evaluate, "load_vllm_runner", fake_vllm)
    monkeypatch.setattr(
        evaluate, "AutoTokenizer", SimpleNamespace(from_pretrained=lambda m: f"tok:{m}")
    )
    config = parse_args(
        ["--backend", "vllm", "--model", "m", "--adapter", "a", "--seed", "3", "--temperature", "0"]
    )
    assert build_runner(config) == "vllm runner"
    assert seen["args"] == ("m", "a", "tok:m", config.rollout, 0.85, 16384, 3)

    monkeypatch.setattr(
        evaluate, "load_model", lambda c: (ScriptedHF([], eos_ids(fmt)), fmt.tokenizer)
    )
    runner = build_runner(parse_args([]))
    assert type(runner) is RolloutRunner

    with pytest.raises(ValueError, match="quant4"):
        build_runner(parse_args(["--backend", "vllm", "--quant4"]))
    with pytest.raises(ValueError, match="backend"):
        build_runner(dataclasses.replace(parse_args([]), backend="other"))


def test_check_fits(fmt: ChatFormat) -> None:
    config = parse_args(["--env", "e2", "--n-tasks", "2", "--max-completion-length", "6144"])
    runner = vllm_runner(fmt, ScriptedEngine([]), config.rollout)
    tasks = evaluate.load_tasks(config)
    evaluate.check_fits(runner, tasks, config)  # 16384 holds a ~9.7k prompt plus 6144
    with pytest.raises(ValueError, match="vllm-max-model-len"):
        evaluate.check_fits(runner, tasks, dataclasses.replace(config, vllm_max_model_len=12000))


def test_sampling_probability() -> None:
    cfg = RolloutConfig(temperature=1.0, top_p=0.8, top_k=3)
    logprobs = {1: math.log(0.5), 2: math.log(0.3), 3: math.log(0.15), 4: math.log(0.05)}
    # top-k keeps 1, 2, 3 (mass 0.95); top-p keeps 1 and 2 (0.5 + 0.3 >= 0.8).
    assert sampling_probability(logprobs, 1, cfg) == pytest.approx(0.5 / 0.8)
    assert sampling_probability(logprobs, 3, cfg) == 0.0
    assert sampling_probability(logprobs, 4, cfg) == 0.0
