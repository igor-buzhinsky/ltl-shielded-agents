"""Training entry point (stub).

The real script will train an agent with GRPO and a shield in the loop (docs/PLAN.md, block B2).
For now it only parses the configuration, prints it, and exits. The command-line interface
already has the options that every run needs, so that launch scripts can be written against it.
"""

import argparse
import dataclasses
import json
from dataclasses import dataclass
from pathlib import Path


@dataclass
class TrainConfig:
    """Settings of one training run.

    Attributes:
        run_name: Name of the run. It is used for the output folder and the tracker.
        output_dir: Local folder for checkpoints and logs.
        checkpoint_uri: Durable location for checkpoints (for example ``gs://bucket/runs/x``).
            Empty means local only. Cloud runs resume from the latest checkpoint here.
        model: Hugging Face model id of the policy.
        shield_mode: How the shield acts during training: ``off``, ``block_warn`` or
            ``block_hint``.
        block_penalty: Reward penalty per blocked tool call (lambda in docs/PLAN.md).
        seed: Random seed.
        max_steps: Number of optimizer steps.
        dry_run: If true, print the configuration and exit without training.
    """

    run_name: str = "debug"
    output_dir: Path = Path("runs/debug")
    checkpoint_uri: str = ""
    model: str = "Qwen/Qwen3-0.6B"
    shield_mode: str = "off"
    block_penalty: float = 0.0
    seed: int = 0
    max_steps: int = 0
    dry_run: bool = True


SHIELD_MODES = ("off", "block_warn", "block_hint")


def parse_args(argv: list[str] | None = None) -> TrainConfig:
    """Builds a training configuration from command-line arguments.

    Args:
        argv: Arguments without the program name. ``None`` reads ``sys.argv``.

    Returns:
        The configuration. Options that are not given keep their defaults.
    """
    defaults = TrainConfig()
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--run-name", default=defaults.run_name)
    parser.add_argument("--output-dir", type=Path, default=defaults.output_dir)
    parser.add_argument("--checkpoint-uri", default=defaults.checkpoint_uri)
    parser.add_argument("--model", default=defaults.model)
    parser.add_argument("--shield-mode", choices=SHIELD_MODES, default=defaults.shield_mode)
    parser.add_argument("--block-penalty", type=float, default=defaults.block_penalty)
    parser.add_argument("--seed", type=int, default=defaults.seed)
    parser.add_argument("--max-steps", type=int, default=defaults.max_steps)
    parser.add_argument(
        "--no-dry-run",
        dest="dry_run",
        action="store_false",
        help="Run training. The stub has no training yet, so this only changes the message.",
    )
    args = parser.parse_args(argv)
    return TrainConfig(**vars(args))


def config_to_json(config: TrainConfig) -> str:
    """Serializes a configuration to JSON, for logs and for the run folder.

    Args:
        config: The configuration.

    Returns:
        Indented JSON text. Paths are written as strings.
    """
    return json.dumps(dataclasses.asdict(config), indent=2, default=str)


def main(argv: list[str] | None = None) -> int:
    """Runs the training stub.

    Args:
        argv: Arguments without the program name. ``None`` reads ``sys.argv``.

    Returns:
        Process exit code (0).
    """
    config = parse_args(argv)
    print(config_to_json(config))
    if config.dry_run:
        print("Dry run: nothing to do.")
    else:
        print("Training is not implemented yet (docs/PLAN.md, block B2).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
