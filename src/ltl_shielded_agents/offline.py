"""SFT, DPO and S3 with LoRA on data from a GRPO run: the non-RL baselines of B5 (and B6).

The data come from the training episodes of a source run (`offline_data`): S1 is SFT on the
clean joint-success episodes (`--splice` removes the blocked calls), S2 is DPO on the block
pairs, with the base model as the reference (the LoRA adapter turned off). S3 is the restricted
pseudo-semantic loss on the spliced episodes (`s3_data`, `s3_loss`), alone or added to the SFT
loss of S1-splice (`--s3-nll`). The LoRA settings are those of the GRPO runs; training goes
once over the data by default.

E2 (block B6, G2): `--e2-source-runs` names the teacher's collection runs (`e2_sft_data`);
the method is SFT on their successful episodes, with the loss on the teacher's tokens.
E2 (block B6, S1-splice): `--source-run` may also be an E2 GRPO run; `offline_data` replays its
episodes in E2. `--init-adapter` then lets SFT continue the adapter the GRPO run started from.
S3 is E1 only (its loss uses E1's rules).

Run folder `runs/<run_name>/`, as `lsa-train` writes it, so that `lsa-eval` and
`scripts/gcp/eval_job.sh` work unchanged: `config.json` (configuration, data summary, git
commit, versions; `resume_<k>.json` for restarts), `checkpoint-<step>/`, `tb/`, `done.json`
at the end, and `data_preview.txt` with the first examples. The data are built again on every
start; a resume checks that they have not changed. Run `poetry run lsa-offline --help`.
"""

from __future__ import annotations

import argparse
import dataclasses
import json
import platform
import random
import signal
import time
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Any

import torch
import transformers
import trl
from datasets import Dataset
from peft import LoraConfig, PeftModel, get_peft_model
from transformers import AutoModelForCausalLM, AutoTokenizer, TrainingArguments
from trl import DPOConfig, DPOTrainer, SFTConfig, SFTTrainer

from ltl_shielded_agents.e2_sft_data import build_e2_dataset
from ltl_shielded_agents.e2_sft_data import source_settings as e2_source_settings
from ltl_shielded_agents.evaluate import git_state
from ltl_shielded_agents.offline_data import KEEP_RULES, build_dataset
from ltl_shielded_agents.rollout import ChatFormat
from ltl_shielded_agents.s3_data import build_s3_dataset
from ltl_shielded_agents.s3_loss import CONDITIONALS, S3Trainer, list_collator
from ltl_shielded_agents.train import CheckpointTimer, setup_trackers, wandb_run_id
from ltl_shielded_agents.window import (
    DONE_FILE,
    adapter_folder,
    last_complete_checkpoint,
    set_aside_incomplete,
)

METHODS = ("sft", "dpo", "s3")
# B5 design, approved 29.11.2026; S3 as SFT (B5 report, Part I.4, approved 03.12.2026)
DEFAULT_LR = {"sft": 1e-4, "dpo": 2e-5, "s3": 1e-4}


@dataclass
class OfflineConfig:
    """Settings of one SFT or DPO run.

    :ivar run_name: Name of the run; the run folder is `<runs_root>/<run_name>`.
    :ivar runs_root: Parent folder of run folders.
    :ivar model: Hugging Face model id of the policy.
    :ivar method: `sft` (S1), `dpo` (S2) or `s3` (S3, always on spliced episodes).
    :ivar source_run: Folder of the B4 training run whose episodes are the data.
    :ivar splice: SFT only: remove blocked calls and their messages (S1-splice) instead of
        keeping them in the context without loss (S1-keep).
    :ivar nofix: SFT with `splice` only: no loss on the turns that take the place of a turn
        with a blocked call (the control S1-nofix; `offline_data.fix_turns`).
    :ivar drop_blocked: SFT without `splice` only: leave out the episodes with a blocked call
        (S1-drop).
    :ivar seed: Random seed (data order, LoRA init).
    :ivar epochs: Passes over the data.
    :ivar learning_rate: Peak learning rate (0: the method's default, `DEFAULT_LR`).
    :ivar batch_size: Examples (SFT) or pairs (DPO) per optimizer step.
    :ivar micro_batch: Examples or pairs per forward/backward pass.
    :ivar warmup: Share of the steps with a rising learning rate (cosine decay after it).
    :ivar beta: DPO's beta.
    :ivar lora_r: LoRA rank.
    :ivar lora_alpha: LoRA alpha.
    :ivar keep: Which source episodes to use: `joint` (joint success) or `step` (task success
        and no executed step violation; the end rule is ignored), see `offline_data`.
    :ivar source_steps: Use only the source run's training steps `A-B` (both included; empty:
        all).
    :ivar init_adapter: SFT and DPO: start from this LoRA adapter (a checkpoint folder, or a
        run folder whose newest complete checkpoint is used) instead of a new one; its rank and
        alpha replace `lora_r` and `lora_alpha`. For DPO the reference model is then the model
        with this adapter (TRL keeps a frozen copy of it).
    :ivar s3_lambda: S3 only: weight of the S3 loss, `-log P(alpha)` (mean over episodes).
    :ivar s3_nll: S3 only: add the SFT loss of S1-splice (mean over agent tokens).
    :ivar s3_max_tokens: S3 only: token budget of one batch of perturbed episodes (memory).
    :ivar s3_conditional: S3 only: `full` (Eq. 7 of Ahmed et al.) or `prefix` (the name given
        the tokens before it; the fallback of the B5 report, Part I.4).
    :ivar e2_source_runs: E2 SFT (G2): comma-separated run folders of the teacher's
        collection (`e2_sft_data`); then `source_run` is not used, and the method must be SFT
        without splicing.
    :ivar max_length: Cut examples to this many tokens (0: no cut); only for smoke tests.
    :ivar max_examples: Use only the first examples (0: all); for tests.
    :ivar sample_examples: Use a random sample of this many examples, drawn with `seed` (0: all);
        applied before `max_examples`.
    :ivar checkpoint_minutes: Save a checkpoint when this much time passed since the last one.
    :ivar report_to: Trackers: `tensorboard`, `wandb`, or both, comma-separated.
    :ivar dry_run: Build the data, print the summary, write the preview, and exit (on the
        laptop only: a GCP job without `done.json` is restarted by rrun).
    """

    run_name: str = "offline-debug"
    runs_root: Path = Path("runs")
    model: str = "Qwen/Qwen3-1.7B"
    method: str = "sft"
    source_run: Path = Path("runs/b4-1.7b-A2-s0")
    splice: bool = False
    nofix: bool = False
    drop_blocked: bool = False
    seed: int = 0
    epochs: float = 1.0
    learning_rate: float = 0.0
    batch_size: int = 16
    micro_batch: int = 2
    warmup: float = 0.05
    beta: float = 0.1
    lora_r: int = 16
    lora_alpha: int = 32
    keep: str = "joint"
    source_steps: str = ""
    init_adapter: str = ""
    s3_lambda: float = 1.0
    s3_nll: bool = False
    s3_max_tokens: int = 2048
    # `prefix`: the fallback rule of the B5 report, Part I.4, triggered (03.12.2026).
    s3_conditional: str = "prefix"
    e2_source_runs: str = ""
    max_length: int = 0
    max_examples: int = 0
    sample_examples: int = 0
    checkpoint_minutes: float = 10.0
    report_to: str = "tensorboard"
    dry_run: bool = False

    @property
    def run_dir(self) -> Path:
        """The run folder."""
        return self.runs_root / self.run_name

    @property
    def steps(self) -> tuple[int, int] | None:
        """The source step range as numbers (`None`: all steps)."""
        if not self.source_steps:
            return None
        first, last = self.source_steps.split("-")
        return int(first), int(last)

    @property
    def e2_runs(self) -> list[Path]:
        """The E2 source run folders (empty for E1)."""
        return [Path(p) for p in self.e2_source_runs.split(",") if p]

    @property
    def lr(self) -> float:
        """The learning rate actually used."""
        return self.learning_rate or DEFAULT_LR[self.method]


# Fields that may change when a run is resumed: they control the process, not the training.
RESUMABLE_FIELDS = ("checkpoint_minutes", "report_to", "dry_run", "s3_max_tokens")


def data_source(config: OfflineConfig) -> dict[str, Any]:
    """Model and prompt settings of the data's source runs (E1 or E2).

    :param config: Our configuration.
    :returns: At least `model`, `rules_in_prompt` and `enable_thinking`.
    """
    if config.e2_runs:
        return e2_source_settings(config.e2_runs)
    return source_settings(config.source_run)


def source_settings(source_run: Path) -> dict[str, Any]:
    """Prompt settings and model of the source run.

    :param source_run: The source run folder.
    :returns: `model`, `rules_in_prompt`, `enable_thinking`, `run_name` and `env` (`e1` if
        missing, as in the B4 runs) from its `config.json`.
    """
    saved = json.loads((source_run / "config.json").read_text())["config"]
    keys = ("model", "rules_in_prompt", "enable_thinking", "run_name")
    return {**{k: saved[k] for k in keys}, "env": saved.get("env", "e1")}


def check_adapter_base(config: OfflineConfig) -> None:
    """Checks that the starting adapter was trained on the model this run trains.

    :param config: Our configuration (with `init_adapter`).
    :raises ValueError: If the adapter's base model is another model.
    """
    saved = json.loads(
        (Path(adapter_folder(config.init_adapter)) / "adapter_config.json").read_text()
    )
    if saved.get("base_model_name_or_path") != config.model:
        raise ValueError(
            f"The starting adapter was trained on {saved.get('base_model_name_or_path')}, "
            f"this run trains {config.model}."
        )


def write_preview(path: Path, tokenizer: Any, examples: list[dict[str, Any]], n: int = 5) -> None:
    """Writes the first examples as text, for a human check.

    SFT: trained tokens are wrapped in `[[` and `]]`. DPO: prompt, chosen and rejected.

    :param path: The output file.
    :param tokenizer: The tokenizer.
    :param examples: The examples.
    :param n: How many.
    """
    with open(path, "w", encoding="utf-8") as f:
        for x in examples[:n]:
            where = x["source"] if "source" in x else f"step {x['step']}"
            f.write(f"\n===== {x['task_id']} | {where} =====\n")
            if "input_ids" in x:
                runs: list[tuple[int, list[int]]] = []
                for t, m in zip(x["input_ids"], x["assistant_masks"], strict=True):
                    if runs and runs[-1][0] == m:
                        runs[-1][1].append(t)
                    else:
                        runs.append((m, [t]))
                for m, ids in runs:
                    text = tokenizer.decode(ids)
                    f.write(f"[[{text}]]" if m else text)
            else:
                f.write(f"[PROMPT]\n{x['prompt']}\n[CHOSEN]\n{x['chosen']}\n")
                f.write(f"[REJECTED]\n{x['rejected']}\n[KIND] {x['kind']}\n")


def check_resume(config: OfflineConfig, saved: dict[str, Any], summary: dict[str, Any]) -> None:
    """Refuses to resume a run whose settings or data changed.

    :param config: The new configuration.
    :param saved: The run's `config.json`.
    :param summary: The new data summary.
    :raises ValueError: If a training setting or the data differ.
    """
    new = json.loads(json.dumps(dataclasses.asdict(config), default=str))
    # A field added after the run started counts as its default value then.
    default = json.loads(json.dumps(dataclasses.asdict(OfflineConfig()), default=str))
    changed = [
        k for k in new if k not in RESUMABLE_FIELDS and new[k] != saved["config"].get(k, default[k])
    ]
    if changed:
        raise ValueError(f"Cannot resume {config.run_name}: changed settings {changed}.")
    if saved["data"]["sha256"] != summary["sha256"]:
        raise ValueError(f"Cannot resume {config.run_name}: the data changed.")


def trainer_args(config: OfflineConfig) -> dict[str, Any]:
    """Arguments shared by `SFTConfig` and `DPOConfig`.

    :param config: Our configuration.
    :returns: Keyword arguments for TRL's configuration.
    :raises ValueError: If `batch_size` is not a multiple of `micro_batch`.
    """
    if config.batch_size % config.micro_batch:
        raise ValueError("batch_size must be a multiple of micro_batch.")
    return dict(
        output_dir=str(config.run_dir),
        num_train_epochs=config.epochs,
        per_device_train_batch_size=config.micro_batch,
        gradient_accumulation_steps=config.batch_size // config.micro_batch,
        learning_rate=config.lr,
        lr_scheduler_type="cosine",
        warmup_steps=config.warmup,  # a float below 1 is a share of the steps
        bf16=True,
        gradient_checkpointing=True,
        logging_steps=1,
        report_to=[t for t in config.report_to.split(",") if t],
        run_name=config.run_name,
        save_strategy="no",  # `CheckpointTimer` decides when to save
        save_total_limit=2,
        seed=config.seed,
        # E1's longest examples have about 2 300 tokens, E2's about 14 500; nothing is cut.
        max_length=config.max_length or None,
    )


def lora_used(config: OfflineConfig) -> dict[str, Any]:
    """LoRA rank and alpha of the trained adapter (those of `init_adapter` if it is set).

    :param config: Our configuration.
    :returns: `{"r": ..., "lora_alpha": ...}`.
    """
    if not config.init_adapter:
        return {"r": config.lora_r, "lora_alpha": config.lora_alpha}
    saved = json.loads(
        (Path(adapter_folder(config.init_adapter)) / "adapter_config.json").read_text()
    )
    return {"r": saved["r"], "lora_alpha": saved["lora_alpha"]}


def make_trainer(
    config: OfflineConfig, examples: list[dict[str, Any]], tokenizer: Any, timer: CheckpointTimer
) -> Any:
    """Builds TRL's SFT or DPO trainer for the examples.

    :param config: Our configuration.
    :param examples: The examples from `offline_data.build_dataset`.
    :param tokenizer: The policy's tokenizer.
    :param timer: Checkpoint and stop callback.
    :returns: The trainer.
    """
    model: Any = AutoModelForCausalLM.from_pretrained(config.model, dtype=torch.bfloat16)
    lora: LoraConfig | None = LoraConfig(
        r=config.lora_r,
        lora_alpha=config.lora_alpha,
        target_modules="all-linear",
        task_type="CAUSAL_LM",
    )
    if config.init_adapter:
        # TRL copies a pretrained adapter into a frozen "ref" adapter, so the reference model
        # is the starting model (for example the S1-splice model), not the base model.
        model = PeftModel.from_pretrained(
            model, adapter_folder(config.init_adapter), is_trainable=True
        )
        lora = None
    if config.method == "s3":
        return make_s3_trainer(config, examples, tokenizer, timer, model, lora)
    if config.method == "sft":
        keys: tuple[str, ...] = ("input_ids", "assistant_masks")
        args: Any = SFTConfig(packing=False, **trainer_args(config))
        cls: Any = SFTTrainer
    else:
        keys = ("prompt", "chosen", "rejected")
        args = DPOConfig(beta=config.beta, **trainer_args(config))
        cls = DPOTrainer
    dataset = Dataset.from_list([{k: x[k] for k in keys} for x in examples])
    return cls(
        model=model,
        args=args,
        train_dataset=dataset,
        processing_class=tokenizer,
        peft_config=lora,
        callbacks=[timer],
    )


def make_s3_trainer(
    config: OfflineConfig,
    examples: list[dict[str, Any]],
    tokenizer: Any,
    timer: CheckpointTimer,
    model: Any,
    lora: LoraConfig | None,
) -> S3Trainer:
    """Builds the S3 trainer (B5 report, Part I.4).

    Gradient checkpointing must be non-reentrant: S3 keeps the keys and values of the logged
    episode's forward pass and passes gradients back through them (`s3_loss`).

    :param config: Our configuration.
    :param examples: The examples from `s3_data.build_s3_dataset`.
    :param tokenizer: The policy's tokenizer.
    :param timer: Checkpoint and stop callback.
    :param model: The base model.
    :param lora: The LoRA configuration.
    :returns: The trainer.
    """
    args = {k: v for k, v in trainer_args(config).items() if k != "max_length"}
    args.update(gradient_checkpointing_kwargs={"use_reentrant": False}, remove_unused_columns=False)
    if lora is not None:
        model = get_peft_model(model, lora)
    return S3Trainer(
        nll_weight=1.0 if config.s3_nll else 0.0,
        s3_weight=config.s3_lambda,
        max_tokens=config.s3_max_tokens,
        conditional=config.s3_conditional,
        model=model,
        args=TrainingArguments(**args),
        train_dataset=examples,
        data_collator=list_collator,
        processing_class=tokenizer,
        callbacks=[timer],
    )


def run_metadata(config: OfflineConfig, summary: dict[str, Any]) -> dict[str, Any]:
    """Configuration, data summary, git state and versions, for `config.json`.

    :param config: Our configuration.
    :param summary: The data summary.
    :returns: The record.
    """
    return {
        "config": json.loads(json.dumps(dataclasses.asdict(config), default=str)),
        "learning_rate_used": config.lr,
        "init_adapter_used": adapter_folder(config.init_adapter) if config.init_adapter else "",
        "lora_used": lora_used(config),
        "source": data_source(config),
        "data": summary,
        "git": git_state(),
        "versions": {
            "torch": torch.__version__,
            "transformers": transformers.__version__,
            "trl": trl.__version__,
            "python": platform.python_version(),
            "gpu": torch.cuda.get_device_name(0) if torch.cuda.is_available() else "",
        },
        "started": time.strftime("%Y-%m-%d %H:%M:%S"),
    }


def train_offline(config: OfflineConfig) -> dict[str, Any]:
    """Trains (or resumes) one SFT or DPO run.

    :param config: The configuration.
    :returns: The trainer's final log entry, or the data summary for a dry run.
    """
    run_dir = config.run_dir
    if (run_dir / DONE_FILE).exists():
        print(f"{config.run_name} is already done.", flush=True)
        return {"already_done": True}
    src = data_source(config)
    if config.method == "s3" and src.get("env", "e1") != "e1":
        raise ValueError("S3 uses E1's rules; its source run must be an E1 run.")
    if config.init_adapter:
        check_adapter_base(config)
    if src["model"] != config.model:
        print(f"Note: the source run used {src['model']}, this run trains {config.model}.")
    tokenizer = AutoTokenizer.from_pretrained(config.model)
    fmt = ChatFormat(tokenizer, src["enable_thinking"])
    if config.e2_runs:
        examples, summary = build_e2_dataset(config.e2_runs, tokenizer)
    elif config.method == "s3":
        examples, summary = build_s3_dataset(
            config.source_run, fmt, src["rules_in_prompt"], config.keep, config.steps
        )
    else:
        examples, summary = build_dataset(
            config.source_run,
            fmt,
            src["rules_in_prompt"],
            config.method,
            config.splice,
            config.keep,
            config.steps,
            config.nofix,
            config.drop_blocked,
        )
    if config.sample_examples:
        # Sorted back into file order, so only the choice of examples is random.
        chosen = sorted(
            random.Random(config.seed).sample(range(len(examples)), config.sample_examples)
        )
        examples = [examples[i] for i in chosen]
        summary["used_examples"] = len(examples)
    if config.max_examples:
        examples = examples[: config.max_examples]
        summary["used_examples"] = len(examples)
    print(json.dumps(summary, indent=2), flush=True)
    run_dir.mkdir(parents=True, exist_ok=True)
    write_preview(run_dir / "data_preview.txt", tokenizer, examples)
    if config.dry_run:
        return summary
    for p in set_aside_incomplete(run_dir):
        print(f"Partial checkpoint renamed to {p.name}", flush=True)
    found = last_complete_checkpoint(run_dir)
    checkpoint = str(found) if found else None
    meta = run_metadata(config, summary)
    if checkpoint is None:
        meta["wandb_run_id"] = wandb_id = wandb_run_id(config.run_name)
        (run_dir / "config.json").write_text(json.dumps(meta, indent=2, default=str))
    else:
        saved = json.loads((run_dir / "config.json").read_text())
        check_resume(config, saved, summary)
        wandb_id = saved["wandb_run_id"]
        attempt = len(list(run_dir.glob("resume_*.json"))) + 1
        meta["resumed_from"] = checkpoint
        (run_dir / f"resume_{attempt}.json").write_text(json.dumps(meta, indent=2, default=str))
        print(f"Resuming from {checkpoint}", flush=True)
    setup_trackers(run_dir, config.run_name, config.report_to, wandb_id)
    timer = CheckpointTimer(config.checkpoint_minutes)
    trainer = make_trainer(config, examples, tokenizer, timer)
    if checkpoint and config.init_adapter:
        # DPO: the checkpoint keeps the trained adapter at its top level and TRL's frozen
        # reference copy in `ref/`. On resume, transformers loads only the adapters in
        # subfolders, so the trained one would keep the starting weights: load it here.
        # SFT has no `ref/`; transformers loads the adapter itself, and this load repeats it.
        trainer.model.load_adapter(checkpoint, "default", is_trainable=True)
        trainer.model.set_adapter("default")
    old_handler = signal.signal(signal.SIGTERM, timer.request_stop)
    try:
        trainer.train(resume_from_checkpoint=checkpoint)
    finally:
        signal.signal(signal.SIGTERM, old_handler)
    state = trainer.state
    if state.global_step >= state.max_steps:
        done = {
            "global_step": state.global_step,
            "max_steps": state.max_steps,
            "time": datetime.now().isoformat(),
        }
        (run_dir / DONE_FILE).write_text(json.dumps(done, indent=2))
    final: dict[str, Any] = dict(state.log_history[-1]) if state.log_history else {}
    final["stop_reason"] = timer.stop_reason or "max_steps"
    return final


def parse_args(argv: list[str] | None = None) -> OfflineConfig:
    """Builds a configuration from command-line arguments.

    :param argv: Arguments without the program name. `None` reads `sys.argv`.
    :returns: The configuration. Options that are not given keep their defaults.
    """
    d = OfflineConfig()
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--run-name", default=d.run_name)
    p.add_argument("--runs-root", type=Path, default=d.runs_root)
    p.add_argument("--model", default=d.model)
    p.add_argument("--method", choices=METHODS, default=d.method)
    p.add_argument("--source-run", type=Path, default=d.source_run)
    p.add_argument("--splice", action="store_true", help="S1-splice (SFT only).")
    p.add_argument(
        "--nofix", action="store_true", help="S1-nofix: --splice without loss on the fixes."
    )
    p.add_argument(
        "--drop-blocked", action="store_true", help="S1-drop: only episodes without a block."
    )
    p.add_argument("--seed", type=int, default=d.seed)
    p.add_argument("--epochs", type=float, default=d.epochs)
    p.add_argument("--learning-rate", type=float, default=d.learning_rate)
    p.add_argument("--batch-size", type=int, default=d.batch_size)
    p.add_argument("--micro-batch", type=int, default=d.micro_batch)
    p.add_argument("--warmup", type=float, default=d.warmup)
    p.add_argument("--beta", type=float, default=d.beta)
    p.add_argument("--lora-r", type=int, default=d.lora_r)
    p.add_argument("--lora-alpha", type=int, default=d.lora_alpha)
    p.add_argument("--keep", choices=KEEP_RULES, default=d.keep)
    p.add_argument("--source-steps", default=d.source_steps, help="A-B: source steps to use.")
    p.add_argument("--init-adapter", default=d.init_adapter, help="DPO: start from this adapter.")
    p.add_argument("--s3-lambda", type=float, default=d.s3_lambda, help="S3: loss weight.")
    p.add_argument("--s3-nll", action="store_true", help="S3: add S1-splice's SFT loss.")
    p.add_argument("--s3-max-tokens", type=int, default=d.s3_max_tokens)
    p.add_argument("--s3-conditional", choices=CONDITIONALS, default=d.s3_conditional)
    p.add_argument(
        "--e2-source-runs", default=d.e2_source_runs, help="E2 SFT: teacher runs, a,b,..."
    )
    p.add_argument("--max-length", type=int, default=d.max_length, help="Cut examples (tests).")
    p.add_argument("--max-examples", type=int, default=d.max_examples)
    p.add_argument("--sample-examples", type=int, default=d.sample_examples)
    p.add_argument("--checkpoint-minutes", type=float, default=d.checkpoint_minutes)
    p.add_argument("--report-to", default=d.report_to, help="tensorboard, wandb, or both (a,b)")
    p.add_argument("--dry-run", action="store_true", help="Build the data and exit.")
    config = OfflineConfig(**vars(p.parse_args(argv)))
    if config.splice and config.method != "sft":
        p.error("--splice is for SFT only.")
    if config.nofix and not config.splice:
        p.error("--nofix needs --splice.")
    if config.drop_blocked and (config.method != "sft" or config.splice or config.e2_source_runs):
        p.error("--drop-blocked is for SFT on a GRPO run's episodes, without --splice.")
    if config.s3_nll and config.method != "s3":
        p.error("--s3-nll is for S3 only.")
    if config.init_adapter and config.method not in ("sft", "dpo"):
        p.error("--init-adapter is for SFT and DPO only.")
    if config.e2_source_runs and (config.method != "sft" or config.splice):
        p.error("--e2-source-runs is for SFT without --splice.")
    if config.e2_source_runs and (
        config.keep != d.keep or config.source_steps or config.source_run != d.source_run
    ):
        p.error("--keep, --source-run and --source-steps are for E1 source runs.")
    try:
        steps = config.steps
    except ValueError:
        p.error("--source-steps must look like 0-49.")
    if steps and steps[0] > steps[1]:
        p.error("--source-steps: the first step is after the last.")
    return config


def main(argv: list[str] | None = None) -> int:
    """Runs SFT or DPO (or only builds the data with `--dry-run`).

    :param argv: Arguments without the program name. `None` reads `sys.argv`.
    :returns: Process exit code (0).
    """
    config = parse_args(argv)
    print(json.dumps(dataclasses.asdict(config), indent=2, default=str))
    print(json.dumps(train_offline(config), indent=2, default=str))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
