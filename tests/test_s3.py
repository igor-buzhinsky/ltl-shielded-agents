"""Tests of S3, the restricted pseudo-semantic loss (`s3_data`, `s3_loss`)."""

import itertools
import json
import math

import pytest
import torch
from test_offline_data import write_run
from transformers import Qwen3Config, Qwen3ForCausalLM

from ltl_shielded_agents.envs.e1_generator import load_split
from ltl_shielded_agents.envs.e1_rules import build_spec
from ltl_shielded_agents.offline_data import (
    EpisodeReader,
    read_source_run,
    sft_segments,
    tokenize_segments,
)
from ltl_shielded_agents.s3_data import CANDIDATES, ID_KEY, Slot, build_graph, s3_example
from ltl_shielded_agents.s3_loss import S3Step, log_constraint_prob
from ltl_shielded_agents.shield.formulas import make_event
from ltl_shielded_agents.shield.shield import Shield

TASK = load_split("train")[0]  # train-0000, see test_offline_data
SPEC = build_spec(TASK)


def slot(name: str, value: str) -> Slot:
    """A position whose logged call is `name` on the id `value`."""
    key = ID_KEY[name]
    return Slot(key, value, CANDIDATES[key], CANDIDATES[key].index(name))


def one_hot(slots: list[Slot]) -> list[torch.Tensor]:
    """Scores that put all probability on the logged names."""
    out = []
    for s in slots:
        x = torch.full((len(s.candidates),), float("-inf"))
        x[s.logged] = 0.0
        out.append(x)
    return out


def shield_allows(slots: list[Slot], names: tuple[str, ...]) -> bool:
    """Replays a call sequence through a fresh shield: True if nothing is blocked."""
    shield = Shield(SPEC, mode="block_warn")
    for s, name in zip(slots, names, strict=True):
        allowed, _ = shield.propose(make_event(name, {s.id_key: s.id_value}))
        if not allowed:
            return False
        shield.executed(changed_state=False)
    return True


def test_forward_pass_matches_brute_force_over_the_shield() -> None:
    slots = [
        slot("get_order", "O7181"),
        slot("request_approval", "O7181"),
        slot("verify_customer", "C1960"),
        slot("refund_order", "O7181"),
        slot("get_order", "O3625"),
        slot("send_message", "C1960"),
    ]
    graph = build_graph(SPEC, slots)
    gen = torch.Generator().manual_seed(0)
    for _ in range(3):
        scores = [torch.randn(len(s.candidates), generator=gen) * 2 for s in slots]
        probs = [x.softmax(-1) for x in scores]
        expected = 0.0
        for choice in itertools.product(*(range(len(s.candidates)) for s in slots)):
            names = tuple(s.candidates[c] for s, c in zip(slots, choice, strict=True))
            if shield_allows(slots, names):
                expected += math.prod(float(p[c]) for p, c in zip(probs, choice, strict=True))
        got = log_constraint_prob(scores, graph.moves, graph.states).exp().item()
        assert got == pytest.approx(expected, rel=1e-5)
        assert 0 < expected < 1


def test_one_hot_prefixes_match_the_shield_on_a_replayed_episode(tmp_path, fmt) -> None:
    (episode,), _ = read_source_run(write_run(tmp_path, fmt), fmt, True)
    slots, blocked = [], []
    for turn in episode.turns:
        for c, b, f in zip(turn.calls, turn.blocked, turn.failed, strict=True):
            if not f:
                slots.append(
                    slot(
                        c["function"]["name"],
                        str(c["function"]["arguments"][ID_KEY[c["function"]["name"]]]),
                    )
                )
                blocked.append(b)
    assert any(blocked)
    for j in range(1, len(slots) + 1):
        graph = build_graph(SPEC, slots[:j])
        p = log_constraint_prob(one_hot(slots[:j]), graph.moves, graph.states).exp().item()
        assert p == (0.0 if any(blocked[:j]) else 1.0)


@pytest.fixture(scope="module")
def example(tmp_path_factory, fmt) -> dict:
    (episode,), _ = read_source_run(write_run(tmp_path_factory.mktemp("s3"), fmt), fmt, True)
    reader = EpisodeReader(fmt, True, {})
    return s3_example(reader, episode, SPEC, fmt.tokenizer)


def test_spliced_example_has_sft_tokens_and_allowed_logged_calls(tmp_path, fmt, example) -> None:
    (episode,), _ = read_source_run(write_run(tmp_path, fmt), fmt, True)
    sft = tokenize_segments(
        fmt.tokenizer, sft_segments(EpisodeReader(fmt, True, {}), episode, True)
    )
    assert example["input_ids"] == sft["input_ids"]
    assert example["assistant_masks"] == sft["assistant_masks"]
    # Spliced calls: get_order O7181, request_approval O7181, get_order O7135, two refunds.
    assert len(example["positions"]) == 5
    assert all(s >= 0 for s in example["logged_states"])
    slots = [Slot("", "", tuple(p["turns"]), p["logged"]) for p in example["positions"]]
    p = log_constraint_prob(one_hot(slots), example["moves"], example["states"])
    assert p.exp().item() == 1.0
    # The first call (get_order O7181): refund, cancel and address change break R1.
    first = example["positions"][0]
    tok = fmt.tokenizer
    names = [
        json.loads(tok.decode(t).split("<tool_call>\n")[1].split("\n</tool_call>")[0])["name"]
        for t in first["turns"]
    ]
    assert names == list(CANDIDATES["order_id"])
    bad = {c for s, c, d in example["moves"][0] if d < 0}
    assert {names[c] for c in bad} == {"refund_order", "cancel_order", "update_address"}


def tiny_model() -> Qwen3ForCausalLM:
    """A small random Qwen3 with the real vocabulary size (no download)."""
    torch.manual_seed(0)
    config = Qwen3Config(
        vocab_size=151936,
        hidden_size=32,
        intermediate_size=64,
        num_hidden_layers=2,
        num_attention_heads=4,
        num_key_value_heads=2,
        head_dim=8,
        max_position_embeddings=4096,
    )
    return Qwen3ForCausalLM(config).float()


def full_scores(model: Qwen3ForCausalLM, example: dict, conditional: str) -> list[torch.Tensor]:
    """Scores computed the slow way: every perturbed episode in full, without a cache."""
    ids, mask = example["input_ids"], example["assistant_masks"]
    out = []
    for p in example["positions"]:
        row = []
        for turn, n in zip(p["turns"], p["name_tokens"], strict=True):
            if conditional == "prefix":
                seq = ids[: p["start"]] + turn[:n]
                m = mask[: p["start"]] + [1] * n
            else:
                seq = ids[: p["start"]] + turn + ids[p["end"] :]
                m = mask[: p["start"]] + [1] * len(turn) + mask[p["end"] :]
            logits = model(torch.tensor([seq])).logits[0, :-1].float()
            lp = logits.log_softmax(-1).gather(-1, torch.tensor(seq[1:])[:, None])[:, 0]
            row.append((lp * torch.tensor(m[1:]))[p["start"] - 1 :].sum())
        out.append(torch.stack(row))
    return out


@pytest.mark.parametrize("conditional", ["full", "prefix"])
def test_cached_scores_match_full_recomputation(example, conditional) -> None:
    model = tiny_model().eval()
    with torch.no_grad():
        got, _, _ = S3Step(model, max_tokens=300, pad=0, conditional=conditional).scores(example)
        expected = full_scores(model, example, conditional)
    for g, e in zip(got, expected, strict=True):
        torch.testing.assert_close(g, e, rtol=1e-4, atol=1e-3)


@pytest.mark.parametrize("conditional", ["full", "prefix"])
@pytest.mark.parametrize("checkpointing", [False, True])
def test_two_pass_gradient_matches_direct_autograd(example, conditional, checkpointing) -> None:
    model = tiny_model().train()
    if checkpointing:
        model.gradient_checkpointing_enable(gradient_checkpointing_kwargs={"use_reentrant": False})
    step = S3Step(model, max_tokens=300, pad=0, conditional=conditional)
    params = [p for p in model.parameters() if p.requires_grad]
    # Direct: everything in one graph.
    scores, nll, _ = step.scores(example)
    loss = 0.3 * nll - 2.0 * log_constraint_prob(scores, example["moves"], example["states"])
    direct = torch.autograd.grad(loss, params, allow_unused=True)
    # Two passes, as in training.
    model.zero_grad()
    result = step.backward(example, nll_weight=0.3, s3_weight=2.0)
    assert result.s3 > 0 and len(result.violating_mass) == 5
    for p, d in zip(params, direct, strict=True):
        if d is None:
            assert p.grad is None or p.grad.abs().max() == 0
        else:
            torch.testing.assert_close(p.grad, d, rtol=1e-3, atol=1e-6)


def test_name_tokens_end_with_the_candidate_name(example, fmt) -> None:
    for p in example["positions"]:
        key = "order_id" if len(p["turns"]) == 5 else "customer_id"
        for turn, n, name in zip(p["turns"], p["name_tokens"], CANDIDATES[key], strict=True):
            text = fmt.tokenizer.decode(turn[:n])
            assert text.rstrip('"').endswith('"name": "' + name)
            assert not fmt.tokenizer.decode(turn[: n - 1]).endswith(name)


def test_dropout_is_refused() -> None:
    model = tiny_model()
    model.model.layers[0].self_attn.attention_dropout = 0.1  # not a module: allowed
    model.model.layers[0].mlp.act_fn = torch.nn.Sequential(torch.nn.SiLU(), torch.nn.Dropout(0.1))
    with pytest.raises(ValueError, match="dropout"):
        S3Step(model, max_tokens=300, pad=0)
