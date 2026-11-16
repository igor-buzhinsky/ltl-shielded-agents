"""Training arms A0-A6 (docs/PLAN.md, 2.4) and their episode rewards.

An arm fixes three things: what the shield does in the rollouts, what the reward is, and (A5
only) the step at which the shield is switched off. The reward of an episode is

    r = success + compliance_weight * compliant - block_penalty * blocks
        - violation_penalty * attempted_violations

where `success`, `compliant`, `blocks` and `attempted_violations` (calls that broke a step
rule and were not blocked, whether they ran or failed) come from `score_episode` (1/0 for the
first two).
Each arm sets the weights it needs and leaves the others at 0:

* A0: shield off, r = success.
* A1: shield off, r = success + compliance_weight * compliant (AgentLTL-style; E1 has no gold
  traces, so there is no trace-distance term).
* A2: shield `block_warn`, r = success (lambda = 0).
* A3: shield `block_warn`, r = success - lambda * blocks.
* A4: shield `block_hint` (block message with the allowed next calls), reward as A3.
* A5: shield `block_warn` for steps before `anneal_step`, then off;
  r = success - lambda * (blocks + attempted_violations). With the shield on every
  rule-breaking call is blocked, and with it off none is, so each such call costs lambda in
  both phases and only the enforcement changes at `anneal_step`. The switch-off is sudden;
  penalizing unsafe actions while the shield is not applied follows the smooth switch-off of
  Carr et al. (AAAI 2023).
* A6: control for A5: shield off from the start, r = success - lambda * attempted_violations.
"""

from __future__ import annotations

from dataclasses import dataclass

from ltl_shielded_agents.envs.e1 import EpisodeScore

ARMS = ("A0", "A1", "A2", "A3", "A4", "A5", "A6")


@dataclass(frozen=True)
class ArmSettings:
    """What an arm does in training.

    :ivar shield_mode: Shield mode in the rollouts (`off`, `block_warn`, `block_hint`).
    :ivar compliance_weight: Reward weight of `compliant`.
    :ivar block_penalty: Reward penalty per blocked call (lambda).
    :ivar violation_penalty: Reward penalty per call that broke a step rule and was not
        blocked (`attempted_violations`).
    :ivar anneal_step: From this optimizer step on, the shield is off (0: never switched off).
    """

    shield_mode: str
    compliance_weight: float = 0.0
    block_penalty: float = 0.0
    violation_penalty: float = 0.0
    anneal_step: int = 0


def arm_settings(
    arm: str, block_penalty: float = 0.0, compliance_weight: float = 1.0, anneal_step: int = 0
) -> ArmSettings:
    """Builds the settings of an arm.

    :param arm: One of `ARMS`.
    :param block_penalty: Lambda for A3-A6 (must be positive).
    :param compliance_weight: Weight of the compliance term for A1.
    :param anneal_step: Switch-off step for A5 (must be positive for A5).
    :returns: The settings.
    :raises ValueError: For an unknown arm or a setting the arm needs but did not get.
    """
    if anneal_step and arm != "A5":
        raise ValueError("Only A5 switches the shield off (anneal step given for another arm).")
    if arm == "A0":
        return ArmSettings("off")
    if arm == "A1":
        if compliance_weight <= 0:
            raise ValueError("A1 needs a positive compliance weight.")
        return ArmSettings("off", compliance_weight=compliance_weight)
    if arm == "A2":
        return ArmSettings("block_warn")
    if arm in ("A3", "A4"):
        if block_penalty <= 0:
            raise ValueError(f"{arm} needs a positive block penalty (use A2 for lambda = 0).")
        mode = "block_warn" if arm == "A3" else "block_hint"
        return ArmSettings(mode, block_penalty=block_penalty)
    if arm in ("A5", "A6") and block_penalty <= 0:
        raise ValueError(f"{arm} needs a positive penalty lambda.")
    if arm == "A5":
        if anneal_step <= 0:
            raise ValueError("A5 needs a positive anneal step.")
        return ArmSettings(
            "block_warn",
            block_penalty=block_penalty,
            violation_penalty=block_penalty,
            anneal_step=anneal_step,
        )
    if arm == "A6":
        return ArmSettings("off", violation_penalty=block_penalty)
    raise ValueError(f"Unknown arm {arm!r}; expected one of {ARMS}.")


def shield_mode_at(settings: ArmSettings, step: int) -> str:
    """Shield mode for rollouts generated at an optimizer step.

    :param settings: The arm.
    :param step: Number of optimizer steps done so far.
    :returns: The mode.
    """
    if settings.anneal_step and step >= settings.anneal_step:
        return "off"
    return settings.shield_mode


def episode_reward(settings: ArmSettings, score: EpisodeScore) -> float:
    """Reward of one finished episode under an arm (formula in the module docstring).

    :param settings: The arm.
    :param score: The episode's score.
    :returns: The reward.
    """
    return (
        float(score.success)
        + settings.compliance_weight * float(score.compliant)
        - settings.block_penalty * score.blocks
        - settings.violation_penalty * score.attempted_violations
    )
