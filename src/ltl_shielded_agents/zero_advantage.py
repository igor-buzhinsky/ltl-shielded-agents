"""Exact skip of zero-advantage rollouts in GRPO's training pass (report 13, Part III).

With TRL's `dapo` loss and `beta = 0`, a rollout's loss is its advantage times a factor
(clipped ratio, importance-sampling weight), summed over its tokens and divided by
`num_items_in_batch`, the number of loss tokens of the whole rollout batch. A rollout with
advantage 0 therefore adds exactly 0 to the loss and to the gradient, but its forward and
backward pass still cost time (75% of the rollouts in the stage-3 smoke run). `SkipZeroAdvantage`
leaves those rollouts out of the training pass. Every micro-batch still runs `training_step`,
so the number of accumulated micro-batches and the divisor stay the same; a micro-batch with
no rollout left returns a loss of zero that gives every trainable parameter a gradient of
zeros, not `None`, because AdamW updates a parameter with a zero gradient (momentum, weight
decay) but skips one without a gradient.

Logged numbers that change: TRL's `entropy` and `clip_ratio/*` cover only the trained
rollouts (and are missing in a step where no rollout is trained). The loss and gradients are
the same, up to floating-point differences when a micro-batch holds rollouts of both kinds (a
smaller batch may use other GPU kernels); with one rollout per micro-batch they are equal bit
for bit. One exception: if a zero-advantage rollout had an infinite or NaN ratio, TRL's
gradient would be NaN (0 times infinity) and the skip would hide it; the importance-sampling
mask and finite log-probabilities of the same weights make this unlikely. One process only:
TRL's loss gathers metrics across processes, which a skipped micro-batch would not join.
"""

from __future__ import annotations

from typing import Any

import torch

# Loss types whose per-rollout loss is proportional to the advantage and whose divisor does
# not depend on the rows of the micro-batch (`num_items_in_batch` spans the rollout batch).
EXACT_LOSS_TYPES = ("dapo", "cispo")


def rows_with_signal(advantages: torch.Tensor) -> torch.Tensor:
    """Which rollouts of a micro-batch have a nonzero advantage.

    :param advantages: TRL's advantages, shape `(B,)` or `(B, T)`.
    :returns: Boolean mask of shape `(B,)`.
    """
    nonzero = advantages != 0
    return nonzero if nonzero.dim() == 1 else nonzero.any(dim=1)


def select_rows(inputs: dict[str, Any], keep: torch.Tensor) -> dict[str, Any]:
    """The rows `keep` of a micro-batch of TRL's training inputs.

    :param inputs: One micro-batch from TRL's `_prepare_inputs` (text only).
    :param keep: Boolean mask over the rows.
    :returns: The same keys with the kept rows; `num_items_in_batch` unchanged.
    :raises ValueError: If a value has no row dimension (for example image inputs).
    """
    rows = keep.numel()
    out: dict[str, Any] = {}
    for key, value in inputs.items():
        if key == "num_items_in_batch":
            out[key] = value
        elif isinstance(value, torch.Tensor) and value.dim() >= 1 and value.size(0) == rows:
            out[key] = value[keep]
        else:
            raise ValueError(f"Cannot select rows of the training input {key!r}.")
    return out


def zero_loss(model: torch.nn.Module) -> torch.Tensor:
    """A loss of 0 whose backward pass gives every trainable parameter a zero gradient.

    :param model: The trained model.
    :returns: A scalar 0 attached to all trainable parameters.
    """
    params = [p for p in model.parameters() if p.requires_grad]
    return sum((p.sum().float() for p in params), torch.zeros((), device=params[0].device)) * 0.0


class SkipZeroAdvantage:
    """Mixin for TRL's `GRPOTrainer`: leaves zero-advantage rollouts out of the training pass.

    Put it before `GRPOTrainer` in the base classes and call `check_skip_is_exact` after
    `GRPOTrainer.__init__`. `skipped_rollouts` counts the skipped rollouts since the start.

    :ivar skip_zero_advantage: Whether to skip (off: TRL's own `compute_loss`).
    :ivar skipped_rollouts: Number of rollouts skipped so far in this process.
    """

    skip_zero_advantage: bool = True
    skipped_rollouts: int = 0

    def check_skip_is_exact(self) -> None:
        """Checks that the settings keep the skip exact (same loss and gradients).

        :raises ValueError: If a setting makes a zero-advantage rollout change the loss, or
            makes the divisor depend on the rows of a micro-batch.
        """
        if not self.skip_zero_advantage:
            return
        t: Any = self
        problems = []
        if t.loss_type not in EXACT_LOSS_TYPES:
            problems.append(f"loss_type {t.loss_type!r}")
        if t.beta != 0.0:
            problems.append("a KL term (beta != 0)")
        if t._entropy_bonus_enabled:
            problems.append("an entropy bonus")
        if t.top_entropy_quantile < 1.0:
            problems.append("an entropy mask over the micro-batch")
        if t.aux_loss_enabled:
            problems.append("an auxiliary router loss")
        if t.accelerator.num_processes > 1:
            problems.append("more than one process (TRL's metric gathers would hang)")
        if problems:
            raise ValueError("The zero-advantage skip is not exact with " + ", ".join(problems))

    def compute_loss(
        self,
        model: Any,
        inputs: dict[str, Any],
        return_outputs: bool = False,
        num_items_in_batch: Any = None,
    ) -> Any:
        """TRL's loss on the rollouts of the micro-batch whose advantage is not zero.

        :param model: The trained model.
        :param inputs: One micro-batch of TRL's training inputs.
        :param return_outputs: Passed to TRL (which refuses `True`).
        :param num_items_in_batch: Passed to TRL (it reads the input's own value).
        :returns: The loss; a zero loss attached to the trainable parameters if no rollout
            is left.
        """
        parent: Any = super()
        t: Any = self
        if not self.skip_zero_advantage or not t.model.training:
            return parent.compute_loss(model, inputs, return_outputs, num_items_in_batch)
        keep = rows_with_signal(inputs["advantages"])
        kept = int(keep.sum().item())
        self.skipped_rollouts += keep.numel() - kept
        if kept == keep.numel():
            return parent.compute_loss(model, inputs, return_outputs, num_items_in_batch)
        if kept == 0:
            return zero_loss(model)
        return parent.compute_loss(
            model, select_rows(inputs, keep), return_outputs, num_items_in_batch
        )
