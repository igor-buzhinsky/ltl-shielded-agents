"""The S3 loss and its training step (block B5; B5 report, Part I.4; data in `s3_data`).

For an episode $y$ with positions $i$ (executed calls) and candidate names $v$, the
pseudolikelihood conditional of Ahmed et al. (Eq. 7) is

    p(v | y_-i) = softmax over v of score(i, v),

where `score(i, v)` is the log-probability of the agent's tokens of the episode with the name
at position i replaced by v (prompt and tool results are not scored, as in SFT). Tokens before
the turn of position i are the same for every v and cancel, so `score` sums the agent tokens
from the start of that turn to the end. The loss is `-log P(alpha)`, with `P(alpha)` from
`log_constraint_prob`.

`conditional="prefix"` uses instead the conditional on the tokens before the name only: `score`
then sums the turn's tokens from its start through the token that completes the name. This is
the fallback of the B5 report, Part I.4, chosen because under the base model the Eq. 7
conditionals put less than 1% on the violating candidates.

Computing all perturbed episodes with gradients at once would not fit in memory, so a step has
two passes (`S3Step`): scores without gradients, then the gradient of the loss with respect to
each score, then the scores again with gradients, chunk by chunk, each chunk weighted by its
score gradients. The perturbed rests reuse the keys and values of the logged episode's forward
pass; their gradients with respect to these keys and values are collected and passed back
through that forward pass at the end. This gives the exact gradient of the loss.

The caches used here never grow (`CaptureLayer`, `PrefixLayer`): a layer that gradient
checkpointing recomputes in the backward pass gets the same keys and values again. This lets
S3 run with (non-reentrant) gradient checkpointing, which it needs to fit in memory.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any

import torch
from torch.utils.checkpoint import checkpoint
from transformers import Trainer
from transformers.cache_utils import Cache, DynamicLayer

LOGIT_CHUNK = 512  # tokens per output-layer chunk (the full logits would not fit)
CONDITIONALS = ("full", "prefix")
# Memory of a cached token (keys and values) against a token run with gradients, about 1/18 for
# Qwen3-1.7B (114 KB against about 2 MB).
PREFIX_SHARE = 16
# S3 alone skips pass 2 of an episode whose loss gradients with respect to all scores are below
# this (most episodes: every candidate is allowed, or almost all mass is on allowed ones).
SKIP_BELOW = 1e-9


def log_constraint_prob(
    scores: list[torch.Tensor], moves: list[list[Any]], states: list[int]
) -> torch.Tensor:
    """Log-probability that no call breaks a step rule, under the factorized distribution.

    :param scores: Per position, the candidates' scores (unnormalized log-probabilities).
    :param moves: Per position, `(source, candidate, target)` moves (`s3_data.StateGraph`).
    :param states: Number of target states per position.
    :returns: A scalar; `-inf` if no candidate sequence is allowed.
    """
    alpha = [scores[0].new_zeros(())] if scores else []  # the empty trace, probability 1
    for logits, layer, n in zip(scores, moves, states, strict=True):
        logq = logits.float().log_softmax(-1)
        incoming: list[list[torch.Tensor]] = [[] for _ in range(n)]
        for src, c, dst in layer:
            if dst >= 0:
                incoming[dst].append(alpha[src] + logq[c])
        alpha = [torch.logsumexp(torch.stack(x), 0) for x in incoming]
    if not alpha:
        return torch.tensor(float("-inf")) if scores else torch.tensor(0.0)
    return torch.logsumexp(torch.stack(alpha), 0)


def _token_logprobs(
    head: torch.nn.Module, hidden: torch.Tensor, targets: torch.Tensor
) -> torch.Tensor:
    """Log-probabilities of the targets from final hidden states (one chunk).

    :param head: The output layer.
    :param hidden: Final hidden states, `[tokens, size]`.
    :param targets: Token ids, `[tokens]`.
    :returns: `[tokens]` float32 log-probabilities.
    """
    logits = head(hidden).float()
    return logits.log_softmax(-1).gather(-1, targets.unsqueeze(-1)).squeeze(-1)


def token_logprobs(
    head: torch.nn.Module, hidden: torch.Tensor, targets: torch.Tensor
) -> torch.Tensor:
    """Log-probabilities of target tokens, computed in chunks so the logits stay small.

    :param head: The output layer.
    :param hidden: Final hidden states, `[batch, length, size]`.
    :param targets: Token ids, `[batch, length]`; position t is predicted from `hidden[:, t]`.
    :returns: `[batch, length]` float32 log-probabilities.
    """
    flat_h = hidden.reshape(-1, hidden.shape[-1])
    flat_t = targets.reshape(-1)
    parts = []
    for i in range(0, flat_t.shape[0], LOGIT_CHUNK):
        h, t = flat_h[i : i + LOGIT_CHUNK], flat_t[i : i + LOGIT_CHUNK]
        if torch.is_grad_enabled():
            parts.append(checkpoint(_token_logprobs, head, h, t, use_reentrant=False))
        else:
            parts.append(_token_logprobs(head, h, t))
    return torch.cat(parts).reshape(targets.shape)


class CaptureLayer(DynamicLayer):
    """Cache layer of the main pass: keeps the last keys and values, returns them unchanged."""

    captured: tuple[torch.Tensor, torch.Tensor]

    def update(
        self, key_states: torch.Tensor, value_states: torch.Tensor, *args: Any, **kwargs: Any
    ) -> tuple[torch.Tensor, torch.Tensor]:
        """Keeps the keys and values (a recomputation overwrites them with equal ones).

        :param key_states: The layer's keys.
        :param value_states: The layer's values.
        :param args: Unused.
        :param kwargs: Unused.
        :returns: The same keys and values.
        """
        self.captured = (key_states, value_states)
        return key_states, value_states

    def get_seq_length(self) -> int:
        """The cache holds no earlier tokens."""
        return 0


class PrefixLayer(DynamicLayer):
    """Cache layer that puts fixed prefix keys and values before new ones and stores nothing.

    :param keys: Prefix keys, `[batch, heads, length, size]`.
    :param values: Prefix values, the same shape.
    """

    def __init__(self, keys: torch.Tensor, values: torch.Tensor) -> None:
        super().__init__()
        self.prefix = (keys, values)

    def update(
        self, key_states: torch.Tensor, value_states: torch.Tensor, *args: Any, **kwargs: Any
    ) -> tuple[torch.Tensor, torch.Tensor]:
        """Returns the prefix followed by the new keys and values.

        :param key_states: The new keys.
        :param value_states: The new values.
        :param args: Unused.
        :param kwargs: Unused.
        :returns: The joined keys and values.
        """
        return (
            torch.cat([self.prefix[0], key_states], -2),
            torch.cat([self.prefix[1], value_states], -2),
        )

    def get_seq_length(self) -> int:
        """Length of the prefix."""
        return self.prefix[0].shape[-2]


@dataclass
class Item:
    """One perturbed episode: a candidate at a position.

    :ivar position: Position index.
    :ivar candidate: Candidate index.
    :ivar start: First token of the turn (the perturbed part starts here).
    :ivar ids: Tokens from `start` to the end of the perturbed episode.
    :ivar mask: Agent-token mask of `ids`.
    """

    position: int
    candidate: int
    start: int
    ids: list[int]
    mask: list[int]


def perturbed_items(example: dict[str, Any], conditional: str = "full") -> list[Item]:
    """All perturbed episodes of an example (every non-logged candidate at every position).

    :param example: An `s3_data.s3_example`.
    :param conditional: `full` (the rest of the episode follows the turn) or `prefix` (only
        the turn's tokens through the end of the name).
    :returns: The items.
    """
    ids, mask = example["input_ids"], example["assistant_masks"]
    items = []
    for j, p in enumerate(example["positions"]):
        rest_ids, rest_mask = ids[p["end"] :], mask[p["end"] :]
        for c, turn in enumerate(p["turns"]):
            if c == p["logged"]:
                continue
            if conditional == "prefix":
                n = p["name_tokens"][c]
                items.append(Item(j, c, p["start"], turn[:n], [1] * n))
            else:
                items.append(Item(j, c, p["start"], turn + rest_ids, [1] * len(turn) + rest_mask))
    return items


def logged_score(cum: torch.Tensor, position: dict[str, Any], conditional: str) -> torch.Tensor:
    """Score of the logged name at a position, from the logged episode's token log-probs.

    :param cum: `cum[t]`: sum of the agent-token log-probabilities of tokens 1 to t.
    :param position: The position.
    :param conditional: `full` or `prefix` (see `perturbed_items`).
    :returns: The score.
    """
    start = position["start"]
    if conditional == "prefix":
        last = start + position["name_tokens"][position["logged"]] - 1
    else:
        last = cum.shape[0] - 1
    return cum[last] - cum[start - 1]


def chunks(items: list[Item], max_tokens: int) -> list[list[Item]]:
    """Groups items with the same start into batches within a token budget.

    Each item of a batch gets its own copy of the cached prefix. A cached token (keys and
    values only) takes much less memory than a token that runs through the model, so it
    counts as `1 / PREFIX_SHARE` of a token.

    :param items: The items.
    :param max_tokens: Token budget per batch (a longer item gets a batch of its own).
    :returns: The batches.
    """
    out: list[list[Item]] = []
    for item in sorted(items, key=lambda x: (x.start, -len(x.ids))):
        last = out[-1] if out else None
        fits = (
            last is not None
            and last[0].start == item.start
            # Sorted: the batch's first item is its longest.
            and (len(last) + 1) * (len(last[0].ids) + item.start // PREFIX_SHARE) <= max_tokens
        )
        if fits and last is not None:
            last.append(item)
        else:
            out.append([item])
    return out


@dataclass
class Parts:
    """The model parts S3 calls directly.

    :ivar body: The transformer without the output layer (returns final hidden states).
    :ivar head: The output layer.
    """

    body: Any  # a transformers decoder (its `layers` are iterated)
    head: torch.nn.Module

    @classmethod
    def of(cls, model: Any) -> Parts:
        """Finds the parts of a causal LM, with or without a PEFT wrapper.

        :param model: The model.
        :returns: The parts.
        """
        lm = model.get_base_model() if hasattr(model, "get_base_model") else model
        return cls(lm.model, lm.lm_head)


@dataclass
class StepResult:
    """What one example's step computed (for logging).

    :ivar s3: The S3 loss, `-log P(alpha)`.
    :ivar nll: Sum of the agent tokens' negative log-likelihoods.
    :ivar tokens: Number of agent tokens scored by `nll`.
    :ivar violating_mass: Per position, the conditional probability of the candidates that
        break a step rule after the logged calls before it.
    """

    s3: float
    nll: float
    tokens: int
    violating_mass: list[float] = field(default_factory=list)


def main_pass(
    parts: Parts, ids: torch.Tensor
) -> tuple[torch.Tensor, list[tuple[torch.Tensor, torch.Tensor]]]:
    """Forward pass over the logged episode.

    :param parts: Model parts.
    :param ids: Token ids, `[1, length]`.
    :returns: Final hidden states `[1, length, size]` and the keys and values per layer.
    """
    layers: list[Any] = [CaptureLayer() for _ in parts.body.layers]
    out = parts.body(input_ids=ids, past_key_values=Cache(layers=layers), use_cache=True)
    return out.last_hidden_state, [x.captured for x in layers]


def rest_scores(
    parts: Parts, kv: list[tuple[torch.Tensor, torch.Tensor]], batch: list[Item], pad: int
) -> torch.Tensor:
    """Scores of perturbed episodes from their second token on, given the cached prefix.

    The first token of each item is predicted from the prefix's last hidden state, which the
    caller has from `main_pass` (`first_token_scores`).

    :param parts: Model parts.
    :param kv: Keys and values of the logged episode, per layer.
    :param batch: Items with the same `start`.
    :param pad: Padding token id (padding is on the right, so real tokens never see it).
    :returns: `[len(batch)]` sums of agent-token log-probabilities.
    """
    start = batch[0].start
    length = max(len(x.ids) for x in batch)
    device = kv[0][0].device
    ids = torch.full((len(batch), length), pad, dtype=torch.long, device=device)
    mask = torch.zeros((len(batch), length), device=device)
    for b, x in enumerate(batch):
        ids[b, : len(x.ids)] = torch.tensor(x.ids, device=device)
        mask[b, : len(x.mask)] = torch.tensor(x.mask, device=device, dtype=mask.dtype)
    shape = (len(batch), -1, -1, -1)
    cache = Cache(
        layers=[
            PrefixLayer(k[:, :, :start].expand(shape), v[:, :, :start].expand(shape)) for k, v in kv
        ]
    )
    hidden = parts.body(input_ids=ids, past_key_values=cache, use_cache=True).last_hidden_state
    lp = token_logprobs(parts.head, hidden[:, :-1], ids[:, 1:])
    return (lp * mask[:, 1:]).sum(1)


def first_token_scores(
    parts: Parts, hidden: torch.Tensor, example: dict[str, Any]
) -> list[torch.Tensor]:
    """Log-probability of each candidate turn's first token, given the prefix.

    :param parts: Model parts.
    :param hidden: Final hidden states of the logged episode, `[1, length, size]`.
    :param example: The example.
    :returns: Per position, `[candidates]` log-probabilities.
    """
    out = []
    for p in example["positions"]:
        logp = parts.head(hidden[0, p["start"] - 1]).float().log_softmax(-1)
        out.append(torch.stack([logp[t[0]] for t in p["turns"]]))
    return out


class S3Step:
    """Computes the loss of one example and its exact gradient (see the module docstring).

    :param model: The policy (a PEFT model during training).
    :param max_tokens: Token budget of a batch of perturbed episodes.
    :param pad: Padding token id.
    :param conditional: `full` (Eq. 7) or `prefix` (see the module docstring).
    :raises ValueError: If `conditional` is unknown.
    """

    def __init__(self, model: Any, max_tokens: int, pad: int, conditional: str = "full") -> None:
        if conditional not in CONDITIONALS:
            raise ValueError(f"Unknown conditional {conditional!r}.")
        self.parts = Parts.of(model)
        for layer in self.parts.body.layers:
            # Our caches are never written to (see the module docstring), so a recomputed
            # layer may keep them; transformers would otherwise drop the cache.
            layer._can_checkpoint_with_cache = True
        self.max_tokens = max_tokens
        self.pad = pad
        self.conditional = conditional
        # The two passes of `backward` must compute the same function, so no dropout.
        for name, module in model.named_modules():
            if isinstance(module, torch.nn.Dropout) and module.p > 0:
                raise ValueError(f"S3 needs dropout 0, but {name} has p = {module.p}.")

    def scores(self, example: dict[str, Any]) -> tuple[list[torch.Tensor], torch.Tensor, int]:
        """All candidate scores, the logged episode's agent-token NLL and its token count.

        Gradients flow if they are enabled; used directly by tests and diagnostics.

        :param example: The example.
        :returns: Per position `[candidates]` scores, the NLL sum, and the number of tokens.
        """
        device = next(self.parts.body.parameters()).device
        ids = torch.tensor([example["input_ids"]], device=device)
        mask = torch.tensor(example["assistant_masks"], device=device, dtype=torch.float)
        hidden, kv = main_pass(self.parts, ids)
        lp = token_logprobs(self.parts.head, hidden[:, :-1], ids[:, 1:])[0]
        cum = torch.cat([lp.new_zeros(1), (lp * mask[1:]).cumsum(0)])  # cum[t]: tokens 1..t
        first = first_token_scores(self.parts, hidden, example)
        rows: list[list[torch.Tensor]] = []
        for j, p in enumerate(example["positions"]):
            logged = logged_score(cum, p, self.conditional)
            rows.append(
                [logged if c == p["logged"] else first[j][c] for c in range(len(p["turns"]))]
            )
        for batch in chunks(perturbed_items(example, self.conditional), self.max_tokens):
            for x, s in zip(batch, rest_scores(self.parts, kv, batch, self.pad), strict=True):
                rows[x.position][x.candidate] = rows[x.position][x.candidate] + s
        return [torch.stack(r) for r in rows], -(lp * mask[1:]).sum(), int(mask[1:].sum())

    def backward(
        self,
        example: dict[str, Any],
        nll_weight: float,
        s3_weight: float,
    ) -> StepResult:
        """Computes the loss of one example and adds its gradient to the parameters.

        The loss is `nll_weight * NLL + s3_weight * S3`.

        :param example: The example.
        :param nll_weight: Weight of the summed agent-token NLL (0: S3 alone).
        :param s3_weight: Weight of `-log P(alpha)`.
        :returns: The values, for logging.
        :raises ValueError: If no candidate sequence is allowed (the data guarantee one).
        """
        positions = example["positions"]
        # Pass 1: scores without gradients, then the gradient of S3 with respect to them.
        with torch.no_grad():
            scores, nll, tokens = self.scores(example)
        leaf = [s.detach().float().requires_grad_(True) for s in scores]
        logp = log_constraint_prob(leaf, example["moves"], example["states"])
        if not torch.isfinite(logp):
            raise ValueError("No allowed candidate sequence in a training example.")
        if leaf:
            torch.autograd.backward(-logp)
        g = [x.grad * s3_weight if x.grad is not None else torch.zeros_like(x) for x in leaf]
        mass = []
        for j, x in enumerate(leaf):
            bad = [
                c for s, c, d in example["moves"][j] if s == example["logged_states"][j] and d < 0
            ]
            mass.append(float(x.detach().softmax(-1)[bad].sum()) if bad else 0.0)
        result = StepResult(float(-logp.detach()), float(nll), tokens, mass)
        if nll_weight == 0 and all(float(x.abs().max()) < SKIP_BELOW for x in g):
            # S3 alone and the episode's S3 gradient is negligible: pass 2 would add nothing.
            return result
        # Pass 2: the same scores with gradients, weighted by `g`.
        device = next(self.parts.body.parameters()).device
        ids = torch.tensor([example["input_ids"]], device=device)
        mask = torch.tensor(example["assistant_masks"], device=device, dtype=torch.float)
        hidden, kv = main_pass(self.parts, ids)
        kv_leaves = [
            (k.detach().requires_grad_(True), v.detach().requires_grad_(True)) for k, v in kv
        ]
        for batch in chunks(perturbed_items(example, self.conditional), self.max_tokens):
            s = rest_scores(self.parts, kv_leaves, batch, self.pad)
            weights = torch.stack([g[x.position][x.candidate] for x in batch]).to(s.device)
            (s * weights).sum().backward()
        lp = token_logprobs(self.parts.head, hidden[:, :-1], ids[:, 1:])[0]
        cum = torch.cat([lp.new_zeros(1), (lp * mask[1:]).cumsum(0)])
        first = first_token_scores(self.parts, hidden, example)
        objective = -nll_weight * (lp * mask[1:]).sum()
        for j, p in enumerate(positions):
            for c in range(len(p["turns"])):
                if c == p["logged"]:
                    term = logged_score(cum, p, self.conditional)
                else:
                    term = first[j][c]
                objective = objective + g[j][c].to(term.device) * term
        tensors: list[torch.Tensor] = [objective]
        grads: list[torch.Tensor | None] = [None]
        for (k, v), (lk, lv) in zip(kv, kv_leaves, strict=True):
            for t, leaf_t in ((k, lk), (v, lv)):
                if leaf_t.grad is not None:
                    tensors.append(t)
                    grads.append(leaf_t.grad)
        torch.autograd.backward(tensors, grads)
        return result


class S3Trainer(Trainer):
    """A `Trainer` whose step is `S3Step` (micro-batches are lists of examples).

    The NLL term is the mean over all agent tokens of the optimizer step's examples, as in TRL's
    SFT (S1-splice); the S3 term is the mean over the step's examples.

    :param nll_weight: Weight of the NLL term (0: S3 alone).
    :param s3_weight: Weight of the S3 term (lambda).
    :param max_tokens: Token budget of a batch of perturbed episodes.
    :param conditional: `full` or `prefix` (`S3Step`).
    :param kwargs: Passed to `Trainer`.
    """

    def __init__(
        self,
        nll_weight: float,
        s3_weight: float,
        max_tokens: int,
        conditional: str = "full",
        **kwargs: Any,
    ) -> None:
        super().__init__(**kwargs)
        self.nll_weight = nll_weight
        self.s3_weight = s3_weight
        pad = getattr(self.processing_class, "pad_token_id", None) or 0
        self.step_fn = S3Step(self.model, max_tokens, pad, conditional)
        self.sums: dict[str, float] = {}

    def get_batch_samples(
        self, epoch_iterator: Any, num_batches: int, device: Any
    ) -> tuple[list, Any]:
        """Collects the micro-batches of one optimizer step and counts its tokens and examples.

        :param epoch_iterator: The data iterator.
        :param num_batches: Micro-batches per optimizer step.
        :param device: Unused.
        :returns: The micro-batches and `(agent tokens, examples)` of the step.
        """
        batches = []
        for _ in range(num_batches):
            try:
                batches.append(next(epoch_iterator))
            except StopIteration:
                break
        examples = [x for b in batches for x in b]
        tokens = sum(sum(x["assistant_masks"][1:]) for x in examples)
        return batches, (tokens, len(examples))

    def training_step(
        self, model: Any, inputs: Any, num_items_in_batch: Any = None
    ) -> torch.Tensor:
        """Runs `S3Step` on each example of a micro-batch.

        :param model: The model.
        :param inputs: A list of examples.
        :param num_items_in_batch: `(agent tokens, examples)` of the optimizer step.
        :returns: This micro-batch's share of the step's loss (detached).
        """
        model.train()
        tokens, n = num_items_in_batch
        loss = 0.0
        with torch.autocast("cuda", dtype=torch.bfloat16, enabled=torch.cuda.is_available()):
            for x in inputs:
                r = self.step_fn.backward(x, self.nll_weight / max(tokens, 1), self.s3_weight / n)
                loss += self.nll_weight * r.nll / max(tokens, 1) + self.s3_weight * r.s3 / n
                self._add("s3", r.s3)
                self._add("nll_per_token", r.nll / max(r.tokens, 1))
                self._add("examples", 1)
                for m in r.violating_mass:
                    self._add("violating_mass", m)
                    self._add("positions", 1)
        return torch.tensor(loss, device=self.args.device)

    def _add(self, key: str, value: float) -> None:
        """Adds to a running sum for the next log entry.

        :param key: The value's name.
        :param value: The value.
        """
        self.sums[key] = self.sums.get(key, 0.0) + value

    def log(self, logs: dict[str, float], *args: Any, **kwargs: Any) -> None:
        """Adds the means of the S3 values since the last log entry, then logs.

        :param logs: The trainer's values.
        :param args: Passed on.
        :param kwargs: Passed on.
        """
        if self.sums.get("examples"):
            e = self.sums["examples"]
            logs["s3"] = self.sums["s3"] / e
            logs["nll_per_token"] = self.sums["nll_per_token"] / e
            if self.sums.get("positions"):
                logs["violating_mass"] = self.sums["violating_mass"] / self.sums["positions"]
            self.sums = {}
        super().log(logs, *args, **kwargs)


def list_collator(examples: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Keeps a micro-batch as a list of examples (S3 handles them one by one).

    :param examples: The examples.
    :returns: The same list.
    """
    return examples
