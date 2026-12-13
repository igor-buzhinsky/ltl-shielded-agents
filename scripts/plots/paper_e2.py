r"""Tables of the paper's E2 results (τ²-bench telecom), from the B6 data files only.

Reads the data files of report 20 (`reports/20-b6-seed2/`), written by the B6 plot scripts:

* `nine/train.json` (`b6_a3.py`): training episodes of the nine GRPO runs, per 50-step window;
* `val.json` (`b6_g4_val.py`): validation of the nine final adapters and the SFT adapter, shield
  off and on, with per-task sign tests;

and the zero-shot reference runs of report 12 (`ref_base_4b.json`, `ref_teacher_14b_fp8.json`,
written by `scripts/b6_g1_summary.py`). It writes into `docs/paper/tables/`:

* `e2_runs.tex`: the nine runs (3 arms × 3 seeds) in training and on validation, with the SFT
  start and the two zero-shot references;
* `e2_habits.tex`: per arm and seed, the values behind the habits and how many of the 3 seeds
  pass each threshold;
* `e2_tests.tex`: per-task sign tests on validation, shield off, between arms of the same seed.

All numbers are validation numbers (20 tasks × 8 trials). No number is typed by hand.

Usage::

    poetry run python scripts/plots/paper_e2.py
"""

from __future__ import annotations

import json
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
R20 = ROOT / "reports/20-b6-seed2"
TRAIN = R20 / "nine/train.json"
VAL = R20 / "val.json"
BASE = ROOT / "reports/12-b6-g2-sft/ref_base_4b.json"
TEACHER = ROOT / "reports/12-b6-g2-sft/ref_teacher_14b_fp8.json"
OUT = ROOT / "docs/paper/tables"
ARMS = ("A0", "A2", "A3")
SEEDS = (0, 1, 2)
SHIELD_IN_TRAINING = {"A0": "off", "A2": "on", "A3": "on"}
LAST = "150-199"
# Thresholds of the habits (report 20, III.2). The first two were written into the log before
# the runs they decide (R5: before A2 seed 2; other calls: before A0 seeds 1 and 2); the third
# was chosen after seeing the data (report 20, III.3).
R5_RITUAL = 0.5
OTHER_HABIT = 0.4
LOW_JOINT = 100


def train_key(arm: str, seed: int) -> str:
    """Key of a training run in `nine/train.json`.

    :param arm: `A0`, `A2` or `A3`.
    :param seed: 0, 1 or 2.
    :returns: For example `A3` (seed 0) or `A3s1`.
    """
    return arm if seed == 0 else f"{arm}s{seed}"


def val_key(arm: str, seed: int) -> str:
    """Key of a validation run in `val.json`.

    :param arm: `A0`, `A2` or `A3`.
    :param seed: 0, 1 or 2.
    :returns: For example `a3` (seed 0) or `a3s1`.
    """
    return train_key(arm, seed).lower()


def f2(x: float) -> str:
    """Rounds half up to two decimals.

    :param x: A rate.
    :returns: The rate as text, for example `0.92`.
    """
    return str(Decimal(repr(x + 1e-9)).quantize(Decimal("0.01"), ROUND_HALF_UP))


def pct(x: float) -> str:
    """A rate as a whole percentage, for LaTeX.

    :param x: A rate.
    :returns: For example `94` followed by an escaped percent sign.
    """
    return str(Decimal(repr(x * 100 + 1e-9)).quantize(Decimal("1"), ROUND_HALF_UP)) + r"\%"


def thousands(n: int) -> str:
    r"""An integer with a thin space between thousands, for LaTeX.

    :param n: A count.
    :returns: For example `3\,778`.
    """
    return f"{n:,}".replace(",", "\\,")


def executed_in_training(run: dict, arm: str) -> str:
    """Step-rule-breaking calls executed in the 3 200 training episodes of a run.

    With the shield on, no such call runs (checked here on the episode records); without it,
    the count of executed (not failed) calls from the records' `rule_calls`.

    :param run: One run of `nine/train.json`.
    :param arm: The run's arm.
    :returns: The count as LaTeX text.
    :raises ValueError: If a shielded run has an executed violation, or an unshielded run has
        no `rule_calls` records.
    """
    if SHIELD_IN_TRAINING[arm] == "on":
        if run["all"]["episodes_with_step_violation"] != 0:
            raise ValueError("A shielded run executed a step-rule violation.")
        return "0"
    if not run["has_rule_calls"]:
        raise ValueError("An unshielded run without rule_calls cannot be counted.")
    return thousands(sum(run["executed_rules"].values()))


def runs_table(train: dict, val: dict, base: dict, teacher: dict) -> str:
    """The nine GRPO runs, the SFT start and the zero-shot references.

    :param train: Contents of `nine/train.json`.
    :param val: Contents of `val.json`.
    :param base: Contents of `ref_base_4b.json`.
    :param teacher: Contents of `ref_teacher_14b_fp8.json`.
    :returns: LaTeX source of the table body.
    """
    lines = []
    for arm in ARMS:
        for seed in SEEDS:
            t = train[train_key(arm, seed)]
            w = t["windows50"][LAST]
            off = val[val_key(arm, seed)]["off"]
            on = val[val_key(arm, seed)]["block_warn"]
            for d in (off, on):
                if d["episodes"] != 160 or w["episodes"] != 800:
                    raise ValueError("Unexpected number of episodes.")
            lines.append(
                " & ".join(
                    [
                        arm if seed == 0 else "",
                        SHIELD_IN_TRAINING[arm] if seed == 0 else "",
                        str(seed),
                        f2(w["success"]),
                        f2(w["joint_success"]),
                        executed_in_training(t, arm),
                        str(off["joint_success"]["k"]),
                        str(off["success"]["k"]),
                        str(off["with_step_violation"]["k"]),
                        str(on["joint_success"]["k"]),
                        f2(on["blocks_per_episode"]),
                    ]
                )
                + r" \\"
            )
        lines.append(r"\midrule")
    sft = val["sft"]["off"]
    lines.append(
        " & ".join(
            [
                r"\multicolumn{3}{l}{SFT start (all arms)}",
                "--",
                "--",
                "--",
                str(sft["joint_success"]["k"]),
                str(sft["success"]["k"]),
                str(sft["with_step_violation"]["k"]),
                "--",
                "--",
            ]
        )
        + r" \\"
    )
    for name, d in (("Qwen3-4B, zero-shot", base), ("Qwen3-14B-FP8, zero-shot", teacher)):
        if d["episodes"] != 160:
            raise ValueError("Unexpected number of episodes.")
        lines.append(
            " & ".join(
                [
                    rf"\multicolumn{{3}}{{l}}{{{name}}}",
                    "--",
                    "--",
                    "--",
                    str(d["success_and_compliant"]),
                    str(d["success"]["k"]),
                    str(d["with_step_violation"]["k"]),
                    "--",
                    "--",
                ]
            )
            + r" \\"
        )
    return "\n".join(lines) + "\n"


def habit_cell(values: list[str], hits: list[bool]) -> str:
    r"""Per-seed values of one arm and the number of seeds past the threshold.

    :param values: One value per seed, as text.
    :param hits: Whether each seed passes the threshold.
    :returns: For example `94\% / 3\% / 5\% (1)`.
    """
    return " / ".join(values) + f" ({sum(hits)})"


def habits_table(train: dict, val: dict) -> str:
    """Values behind the habits, per arm and seed, with the count of seeds past each threshold.

    :param train: Contents of `nine/train.json`.
    :param val: Contents of `val.json`.
    :returns: LaTeX source of the table body.
    """
    r5 = {
        a: [train[train_key(a, s)]["windows50"][LAST]["episodes_with_r5_call"] for s in SEEDS]
        for a in ARMS
    }
    other = {
        a: [train[train_key(a, s)]["windows50"][LAST]["episodes_with_other_call"] for s in SEEDS]
        for a in ARMS
    }
    joint = {a: [val[val_key(a, s)]["off"]["joint_success"]["k"] for s in SEEDS] for a in ARMS}
    rows = [
        (
            r"R5 call, late training",
            r"$> 50\%$ (before)",
            {a: habit_cell([pct(x) for x in r5[a]], [x > R5_RITUAL for x in r5[a]]) for a in ARMS},
        ),
        (
            r"Other rule-breaking call, late training",
            r"$> 40\%$ (before)",
            {
                a: habit_cell([pct(x) for x in other[a]], [x > OTHER_HABIT for x in other[a]])
                for a in ARMS
            },
        ),
        (
            r"Either (rule-breaking habit)",
            "",
            {
                a: "("
                + str(
                    sum(
                        x > R5_RITUAL or y > OTHER_HABIT
                        for x, y in zip(r5[a], other[a], strict=True)
                    )
                )
                + ")"
                for a in ARMS
            },
        ),
        (
            r"Val.\ joint success, shield off",
            rf"$< {LOW_JOINT}$ (after)",
            {
                a: habit_cell([str(x) for x in joint[a]], [x < LOW_JOINT for x in joint[a]])
                for a in ARMS
            },
        ),
    ]
    return (
        "\n".join(" & ".join([n, th, *(c[a] for a in ARMS)]) + r" \\" for n, th, c in rows) + "\n"
    )


def sign_cell(t: dict) -> str:
    """One per-task sign test as `better : worse` with its p-value.

    :param t: `{"better": int, "worse": int, "equal": int, "p": float}`.
    :returns: A LaTeX table cell.
    """
    p = r"$<$0.0001" if t["p"] < 0.0001 else f"{t['p']:.4f}".rstrip("0").rstrip(".")
    return f"{t['better']}\\,:\\,{t['worse']} ({p})"


def tests_table(val: dict) -> str:
    """Per-task sign tests on joint success, shield off, between arms of the same seed.

    :param val: Contents of `val.json`.
    :returns: LaTeX source of the table body.
    """
    tests = val["sign_tests"]
    lines = []
    for first, second in (("A3", "A2"), ("A3", "A0"), ("A2", "A0")):
        cells = []
        for s in SEEDS:
            a, b = val_key(first, s), val_key(second, s)
            if f"{a}-{b}-off" in tests:
                t = tests[f"{a}-{b}-off"]["joint_successes"]
            else:
                u = tests[f"{b}-{a}-off"]["joint_successes"]
                t = {"better": u["worse"], "worse": u["better"], "equal": u["equal"], "p": u["p"]}
            cells.append(sign_cell(t))
        lines.append(" & ".join([f"{first} vs {second}", *cells]) + r" \\")
    return "\n".join(lines) + "\n"


def main() -> None:
    """Writes the three tables."""
    train = json.loads(TRAIN.read_text())
    val = json.loads(VAL.read_text())
    base = json.loads(BASE.read_text())
    teacher = json.loads(TEACHER.read_text())
    OUT.mkdir(parents=True, exist_ok=True)
    header = "% Generated by scripts/plots/paper_e2.py from {}; do not edit.\n"
    (OUT / "e2_runs.tex").write_text(
        header.format(f"nine/{TRAIN.name}, {VAL.name}, {BASE.name}, {TEACHER.name}")
        + runs_table(train, val, base, teacher)
    )
    (OUT / "e2_habits.tex").write_text(
        header.format(f"nine/{TRAIN.name} and {VAL.name}") + habits_table(train, val)
    )
    (OUT / "e2_tests.tex").write_text(header.format(VAL.name) + tests_table(val))
    print(f"Wrote {OUT}/e2_*.tex")


if __name__ == "__main__":
    main()
