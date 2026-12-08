"""Tests of the exact skip of zero-advantage rollouts (`zero_advantage.py`).

A tiny random Qwen3 model with a LoRA adapter is trained for one optimizer step on a
hand-made rollout batch, through TRL's real `training_step` and `compute_loss`, with and
without the skip; gradients and parameters after one AdamW step must agree.
"""

import pytest
import torch
from datasets import Dataset
from peft import LoraConfig, get_peft_model
from transformers import AutoTokenizer, Qwen3Config, Qwen3ForCausalLM
from trl import GRPOConfig, GRPOTrainer

from ltl_shielded_agents.zero_advantage import (
    SkipZeroAdvantage,
    rows_with_signal,
    select_rows,
)

GROUP = 8
ROWS = 16  # two groups, as in one GRPO step of B4/B6
PROMPT = 6
COMPLETION = 9
VOCAB = 128


class SkipTrainer(SkipZeroAdvantage, GRPOTrainer):
    """TRL's trainer with the skip, as `train.ShieldedGRPOTrainer` uses it."""


def no_reward(**_: object) -> list[float | None]:
    """Unused reward function (the test builds the rollout batch itself)."""
    return []


@pytest.fixture(scope="module")
def trainer(tmp_path_factory: pytest.TempPathFactory) -> SkipTrainer:
    try:
        tokenizer = AutoTokenizer.from_pretrained("Qwen/Qwen3-0.6B", local_files_only=True)
    except OSError:
        pytest.skip("Qwen3 tokenizer not in the local cache")
    torch.manual_seed(0)
    config = Qwen3Config(
        vocab_size=VOCAB,
        hidden_size=32,
        intermediate_size=64,
        num_hidden_layers=2,
        num_attention_heads=4,
        num_key_value_heads=2,
        head_dim=8,
        max_position_embeddings=64,
    )
    lora = LoraConfig(r=4, lora_alpha=8, target_modules="all-linear", task_type="CAUSAL_LM")
    model = get_peft_model(Qwen3ForCausalLM(config), lora)
    # A fresh LoRA has B = 0, so A gets no gradient; random B makes every gradient nonzero.
    for name, p in model.named_parameters():
        if "lora_B" in name:
            torch.nn.init.normal_(p, std=0.1)
    args = GRPOConfig(
        output_dir=str(tmp_path_factory.mktemp("grpo")),
        use_cpu=True,
        bf16=False,
        per_device_train_batch_size=1,
        gradient_accumulation_steps=ROWS,
        num_generations=GROUP,
        max_completion_length=COMPLETION,
        report_to=[],
    )
    t = SkipTrainer(
        model=model,
        reward_funcs=[no_reward],
        args=args,
        train_dataset=Dataset.from_list([{"prompt": "x"}] * ROWS),
        processing_class=tokenizer,
    )
    t.check_skip_is_exact()
    # The vLLM importance-sampling weight of the B6 runs (one weight per rollout).
    t.use_vllm = True
    t.vllm_importance_sampling_correction = True
    t._prepare_inputs = lambda inputs: inputs  # type: ignore[method-assign]
    return t


def group_advantages(rewards: list[float]) -> torch.Tensor:
    """GRPO advantages as TRL computes them (`scale_rewards="group"`)."""
    r = torch.tensor(rewards, dtype=torch.float32).view(-1, GROUP)
    mean = r.mean(dim=1, keepdim=True)
    std = r.std(dim=1, keepdim=True)
    return ((r - mean) / (std + 1e-4)).view(-1)


def rollout_batch(rewards: list[float]) -> dict[str, torch.Tensor]:
    """A rollout batch in the layout of TRL's `_generate_and_score_completions`."""
    g = torch.Generator().manual_seed(1)
    lengths = torch.randint(3, COMPLETION + 1, (ROWS,), generator=g)
    completion_mask = (torch.arange(COMPLETION) < lengths[:, None]).long()
    tool_mask = torch.ones(ROWS, COMPLETION, dtype=torch.long)
    tool_mask[:, 2] = 0  # a tool result inside the completion
    prompt_mask = torch.ones(ROWS, PROMPT, dtype=torch.long)
    prompt_mask[::3, :2] = 0  # left padding
    loss_mask = completion_mask * tool_mask
    completion_ids = torch.randint(1, VOCAB, (ROWS, COMPLETION), generator=g)
    # vLLM's candidate set per token (top-k): the sampled token, two others, -1 padding.
    others = torch.randint(1, VOCAB, (ROWS, COMPLETION, 2), generator=g)
    sampling_mask = torch.cat(
        [completion_ids[..., None], others, torch.full((ROWS, COMPLETION, 1), -1)], dim=-1
    )
    ratio = torch.rand(ROWS, 1, generator=g) + 0.5
    ratio[5] = 0.0  # dropped by the sequence mask
    return {
        "prompt_ids": torch.randint(1, VOCAB, (ROWS, PROMPT), generator=g),
        "prompt_mask": prompt_mask,
        "completion_ids": completion_ids,
        "sampling_mask": sampling_mask,
        "completion_mask": completion_mask,
        "tool_mask": tool_mask,
        "advantages": group_advantages(rewards),
        # Old log-probabilities a little off, so that ratios differ from 1 and some clip.
        "old_per_token_logps": -5.0 + 0.3 * torch.randn(ROWS, COMPLETION, generator=g),
        "importance_sampling_ratio": ratio,
        "num_items_in_batch": loss_mask.sum(),
    }


def one_step(
    trainer: SkipTrainer, batch: dict[str, torch.Tensor], skip: bool, micro: int
) -> tuple[dict[str, torch.Tensor], dict[str, torch.Tensor], float]:
    """One optimizer step from the same start: gradients, parameters after AdamW, loss sum."""
    model = trainer.model
    assert model is not None
    params = {n: p for n, p in model.named_parameters() if p.requires_grad}
    start = {n: p.detach().clone() for n, p in params.items()}
    trainer.skip_zero_advantage = skip
    trainer.current_gradient_accumulation_steps = ROWS // micro  # set by the training loop
    model.train()
    model.zero_grad(set_to_none=True)
    total = 0.0
    for i in range(0, ROWS, micro):
        part = {k: (v if k == "num_items_in_batch" else v[i : i + micro]) for k, v in batch.items()}
        total += trainer.training_step(model, part, None).item()
    grads = {}
    for n, p in params.items():
        assert p.grad is not None, f"{n} has no gradient"
        grads[n] = p.grad.detach().clone()
    torch.optim.AdamW(list(params.values()), lr=1e-2, weight_decay=0.01).step()
    after = {n: p.detach().clone() for n, p in params.items()}
    with torch.no_grad():
        for n, p in params.items():
            p.copy_(start[n])
    model.zero_grad(set_to_none=True)
    return grads, after, total


MIXED = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0] + [
    1.0
] * GROUP  # one group with signal, one without
EQUAL = [0.0] * GROUP + [1.0] * GROUP  # no signal at all


@pytest.mark.parametrize("rewards", [MIXED, EQUAL], ids=["mixed", "equal"])
def test_skip_gives_the_same_step_with_one_rollout_per_micro_batch(
    trainer: SkipTrainer, rewards: list[float]
) -> None:
    batch = rollout_batch(rewards)
    assert trainer.model is not None
    start = {n: p.detach().clone() for n, p in trainer.model.named_parameters() if p.requires_grad}
    trainer.skipped_rollouts = 0
    grads0, after0, loss0 = one_step(trainer, batch, skip=False, micro=1)
    assert trainer.skipped_rollouts == 0
    grads1, after1, loss1 = one_step(trainer, batch, skip=True, micro=1)
    zero_rows = int((batch["advantages"] == 0).sum())
    assert trainer.skipped_rollouts == zero_rows == (8 if rewards is MIXED else 16)
    assert loss0 == loss1
    for n in grads0:
        assert torch.equal(grads0[n], grads1[n]), n
        assert torch.equal(after0[n], after1[n]), n
    if rewards is MIXED:
        assert all(g.abs().sum() > 0 for g in grads1.values())
    else:  # zero gradients, but AdamW's weight decay still moves the weights
        assert all(torch.count_nonzero(g) == 0 for g in grads1.values())
        assert all(not torch.equal(after1[n], start[n]) for n in after1)


def test_skip_gives_the_same_step_with_mixed_micro_batches(trainer: SkipTrainer) -> None:
    # TRL shuffles the rollouts before it splits them, so micro-batches mix both kinds.
    order = torch.randperm(ROWS, generator=torch.Generator().manual_seed(2))
    batch = {
        k: (v if k == "num_items_in_batch" else v[order]) for k, v in rollout_batch(MIXED).items()
    }
    kinds = [set(batch["advantages"][i : i + 4].ne(0).tolist()) for i in range(0, ROWS, 4)]
    assert {True, False} in kinds
    grads0, after0, loss0 = one_step(trainer, batch, skip=False, micro=4)
    grads1, after1, loss1 = one_step(trainer, batch, skip=True, micro=4)
    assert loss0 == pytest.approx(loss1, abs=1e-6)
    # A smaller batch may use other CPU kernels, so the sums differ in the last bits; how much
    # depends on the CPU (CI differs from the laptop). Tolerances relative to each tensor's size.
    for n in grads0:
        scale = grads0[n].abs().max().item()
        torch.testing.assert_close(grads0[n], grads1[n], rtol=1e-4, atol=1e-5 * scale)
        # AdamW divides by the root of the second moment, so a tiny gradient difference can
        # move a weight by up to about lr times the relative difference.
        torch.testing.assert_close(after0[n], after1[n], rtol=1e-5, atol=1e-5)


def test_rows_with_signal_and_select_rows() -> None:
    assert rows_with_signal(torch.tensor([0.0, 1.0, -0.5])).tolist() == [False, True, True]
    assert rows_with_signal(torch.tensor([[0.0, 0.0], [0.0, 2.0]])).tolist() == [False, True]
    keep = torch.tensor([True, False])
    out = select_rows({"a": torch.tensor([[1], [2]]), "num_items_in_batch": torch.tensor(5)}, keep)
    assert out["a"].tolist() == [[1]] and out["num_items_in_batch"].item() == 5
    with pytest.raises(ValueError, match="num_images"):
        select_rows({"num_images": [1, 2]}, keep)


def test_check_refuses_a_loss_that_is_not_exact(trainer: SkipTrainer) -> None:
    trainer.loss_type = "grpo"
    try:
        with pytest.raises(ValueError, match="loss_type"):
            trainer.check_skip_is_exact()
    finally:
        trainer.loss_type = "dapo"
