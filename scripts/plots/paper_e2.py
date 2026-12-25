r"""Tables of the paper's E2 results (τ²-bench telecom), from the B6 data files only.

Reads these data files, written by the B6 plot scripts:

* `reports/20-b6-seed2/nine/train.json` (`b6_a3.py`): training episodes of the nine GRPO runs,
  per 50-step window;
* `reports/21-b6-s1-splice/val.json` (`b6_g4_val.py`): validation of the nine GRPO adapters, the
  three S1-splice and three S1-keep adapters and the SFT adapter, shield off and on, with
  per-task sign tests (for the ten runs it shares with report 20's `val.json`, the same numbers);
* `reports/21-b6-s1-splice/val_table.json` (`b6_s1splice_val.py`): report 21's validation table
  and sign tests, used here only as a cross-check of `val.json`;
* `reports/22-b6-test/test.json` (`b6_test.py`): the 40 test tasks × 4 trials for the 15
  trained adapters, the SFT start and three zero-shot models, shield off and on, with per-task
  sign tests and paired bootstrap intervals;
* `reports/20-b6-seed2/refuel.json` (`b6_refuel.py`): refuel counts on validation and in
  training, used for a check of the numbers in the text of the appendix;

and the zero-shot reference runs on validation of report 12 (`ref_base_4b.json`,
`ref_teacher_14b_fp8.json`, written by `scripts/b6_g1_summary.py`). It writes into
`docs/paper/tables/`:

* `e2_runs.tex`: the nine GRPO runs (3 arms × 3 seeds) in training and on validation, the
  S1-splice and S1-keep runs on validation, the SFT start and the two zero-shot references;
* `e2_habits.tex`: per arm and seed, the values behind the habits and how many of the 3 seeds
  pass each threshold;
* `e2_tests.tex`: per-task sign tests on validation, shield off, between methods of the same
  seed;
* `e2_test.tex`: test results (joint success with the shield off and on, success with it off,
  blocks per episode, the gap per seed and its mean) of the 5 methods × 3 seeds, the SFT start
  and the three zero-shot models;
* `e2_test_tests.tex`: per-task comparisons on test (sign test and paired percentile bootstrap
  interval), shield off, between methods of the same seed;
* `e2_test_rules.tex`: rule-breaking (R5, R9, other step rules), transfers and episode ends on
  test, shield off;
* `e2_numbers.tex` (B7): LaTeX macros with the test gaps per method and seed and the gap of
  S1-keep minus that of S1-splice, with its three-seed paired 95% t-interval.

Methods are named as in `paper_names.py` (B7); the figure for report 24 keeps the codes, so
that it rebuilds as before. The test table has a gap column (B7).

It also writes `reports/24-b7-paper/e2_joint.svg`: joint success on the test tasks with the
shield off and on, one dot per seed, for report 24 only (the paper does not include it).

No number is typed by hand.

Usage::

    poetry run python scripts/plots/paper_e2.py
"""

from __future__ import annotations

import json
import statistics
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

import matplotlib

matplotlib.use("svg")
# A fixed salt for the SVG ids, so that the figure rebuilds byte for byte.
matplotlib.rcParams["svg.hashsalt"] = "paper_e2"
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice; kept by b7_frame)
from b7_frame import interval  # noqa: E402
from paper_names import name as paper_name  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
R20 = ROOT / "reports/20-b6-seed2"
R21 = ROOT / "reports/21-b6-s1-splice"
R22 = ROOT / "reports/22-b6-test"
TRAIN = R20 / "nine/train.json"
VAL = R21 / "val.json"
VAL_TABLE = R21 / "val_table.json"
TEST = R22 / "test.json"
REFUEL = R20 / "refuel.json"
BASE = ROOT / "reports/12-b6-g2-sft/ref_base_4b.json"
TEACHER = ROOT / "reports/12-b6-g2-sft/ref_teacher_14b_fp8.json"
OUT = ROOT / "docs/paper/tables"
FIGURE = ROOT / "reports/24-b7-paper/e2_joint.svg"
# The colours of the E1 figure (`paper_e1.py`), so that the two figures read alike.
COLORS = {"off": "#2a78d6", "block_warn": "#eb6834"}
ARMS = ("A0", "A2", "A3")
# Order in the figure of report 24, kept so that it rebuilds as before.
SFT_METHODS = ("S1-splice", "S1-keep")
METHODS = ARMS + SFT_METHODS
# Row order of the paper's tables, the same as in the main E1 table.
TABLE_SFT = ("S1-keep", "S1-splice")
TABLE_METHODS = ARMS + TABLE_SFT
SEEDS = (0, 1, 2)
# Seed names for LaTeX macros, which cannot contain digits.
SEED_WORDS = ("Zero", "One", "Two")
# Keys of the S1 runs in `val.json` (seed appended).
VAL_PREFIX = {"S1-splice": "s1s", "S1-keep": "s1k"}
# Run names in `test.json` (seed appended).
TEST_PREFIX = {
    "A0": "b6-a0-s",
    "A2": "b6-a2-s",
    "A3": "b6-a3-s",
    "S1-splice": "b6-s1splice-s",
    "S1-keep": "b6-s1keep-s",
}
# Single runs on test: the SFT start and the zero-shot models (bf16), with their table labels.
TEST_SINGLES = (
    ("g2-sft-qwen3-4b", "SFT start", "SFT start"),
    ("zs-qwen3-4b", "Qwen3-4B, zero-shot", "Qwen3-4B (zero-shot)"),
    ("zs-qwen3-8b", "Qwen3-8B, zero-shot", "Qwen3-8B (zero-shot)"),
    ("zs-qwen3-14b", "Qwen3-14B, zero-shot", "Qwen3-14B (zero-shot)"),
)
# Per-task comparisons on test, in the order of report 22 (first method vs second).
TEST_COMPARISONS = (
    ("S1-splice", "S1-keep"),
    ("S1-splice", "A3"),
    ("S1-splice", "A2"),
    ("S1-splice", "A0"),
    ("S1-keep", "A3"),
    ("S1-keep", "A2"),
    ("A3", "A2"),
    ("A3", "A0"),
    ("A2", "A0"),
)
TEST_EPISODES = 160
# Test tasks whose gold solution ends with a transfer to a human agent (report 22, I.2).
TRANSFER_TASK_EPISODES = 48
CONTRACT_END_EPISODES = 24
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


def val_key(method: str, seed: int) -> str:
    """Key of a validation run in `val.json`.

    :param method: `A0`, `A2`, `A3`, `S1-splice` or `S1-keep`.
    :param seed: 0, 1 or 2.
    :returns: For example `a3` (A3 seed 0), `a3s1` or `s1k2` (S1-keep seed 2).
    """
    if method in VAL_PREFIX:
        return f"{VAL_PREFIX[method]}{seed}"
    return train_key(method, seed).lower()


def test_key(method: str, seed: int) -> str:
    """Run name of a test run in `test.json`.

    :param method: `A0`, `A2`, `A3`, `S1-splice` or `S1-keep`.
    :param seed: 0, 1 or 2.
    :returns: For example `b6-s1splice-s0`.
    """
    return f"{TEST_PREFIX[method]}{seed}"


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


def executed_in_training(run: dict, arm: str) -> str:
    """Step-rule-breaking calls executed in the 3200 training episodes of a run.

    With the shield on, no such call runs (checked here on the episode records); without it,
    the count of executed (not failed) calls. A call that broke two rules counts once.

    :param run: One run of `nine/train.json`.
    :param arm: The run's arm.
    :returns: The count as LaTeX text.
    :raises ValueError: If a shielded run has an executed violation.
    """
    if SHIELD_IN_TRAINING[arm] == "on":
        if run["all"]["episodes_with_step_violation"] != 0:
            raise ValueError("A shielded run executed a step-rule violation.")
        return "0"
    return str(run["executed_calls"])


def runs_table(train: dict, val: dict, base: dict, teacher: dict) -> str:
    """The nine GRPO runs, the S1 runs, the SFT start and the zero-shot references.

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
                        paper_name(arm) if seed == 0 else "",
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
    for method in TABLE_SFT:
        for seed in SEEDS:
            off = val[val_key(method, seed)]["off"]
            on = val[val_key(method, seed)]["block_warn"]
            for d in (off, on):
                if d["episodes"] != 160:
                    raise ValueError("Unexpected number of episodes.")
            lines.append(
                " & ".join(
                    [
                        paper_name(method) if seed == 0 else "",
                        "--" if seed == 0 else "",
                        str(seed),
                        "--",
                        "--",
                        "--",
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
    :returns: For example `94\%/3\%/5\% (1)`.
    """
    return "/".join(values) + f" ({sum(hits)})"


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
            r"Undue payment request, late training",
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
    """Per-task sign tests on joint success, shield off, between methods of the same seed.

    :param val: Contents of `val.json`.
    :returns: LaTeX source of the table body.
    """
    lines = []
    pairs = (
        ("A3", "A2"),
        ("A3", "A0"),
        ("A2", "A0"),
        None,
        ("S1-splice", "S1-keep"),
        ("S1-splice", "A3"),
        ("S1-splice", "A2"),
        ("S1-splice", "A0"),
        ("S1-keep", "A3"),
        ("S1-keep", "A2"),
    )
    for pair in pairs:
        if pair is None:
            lines.append(r"\midrule")
            continue
        first, second = pair
        cells = [sign_cell(val_sign_test(val, first, second, s)) for s in SEEDS]
        lines.append(" & ".join([f"{paper_name(first)} vs {paper_name(second)}", *cells]) + r" \\")
    return "\n".join(lines) + "\n"


def check_val_table(val: dict, val_table: dict) -> None:
    """Checks that report 21's validation table agrees with `val.json`.

    :param val: Contents of `val.json`.
    :param val_table: Contents of `val_table.json`.
    :raises ValueError: If a count or a sign test differs.
    """
    for method in METHODS:
        for seed in SEEDS:
            for mode in ("off", "block_warn"):
                row = val_table[method][str(seed)][mode]
                d = val[val_key(method, seed)][mode]
                for name in ("joint_success", "success", "with_r5_call"):
                    if row[name] != d[name]["k"]:
                        raise ValueError(f"val_table.json differs: {method} {seed} {mode} {name}")
    for name, first in (
        ("sign_tests_vs_s1splice", "S1-splice"),
        ("sign_tests_s1keep_vs", "S1-keep"),
    ):
        for second, by_seed in val_table[name].items():
            for seed in SEEDS:
                t = by_seed[f"seed {seed}"]
                u = val_sign_test(val, first, second, seed)
                if (t["better"], t["worse"]) != (u["better"], u["worse"]) or abs(
                    t["p"] - u["p"]
                ) > 1e-12:
                    raise ValueError(f"val_table.json differs: {first} vs {second}, seed {seed}")


def val_sign_test(val: dict, first: str, second: str, seed: int) -> dict:
    """One per-task sign test on validation, joint success, shield off, oriented first vs second.

    :param val: Contents of `val.json`.
    :param first: The first method.
    :param second: The second method.
    :param seed: The seed of both.
    :returns: `{"better", "worse", "equal", "p"}`, where `better` counts the tasks where the
        first method has more joint successes.
    """
    tests = val["sign_tests"]
    a, b = val_key(first, seed), val_key(second, seed)
    if f"{a}-{b}-off" in tests:
        return tests[f"{a}-{b}-off"]["joint_successes"]
    u = tests[f"{b}-{a}-off"]["joint_successes"]
    return {"better": u["worse"], "worse": u["better"], "equal": u["equal"], "p": u["p"]}


def test_run(test: dict, name: str) -> dict:
    """One test run of `test.json`, checked for 160 episodes in each mode.

    :param test: Contents of `test.json`.
    :param name: Run name, for example `b6-a2-s0` or `zs-qwen3-4b`.
    :returns: The run, `{"off": ..., "block_warn": ...}`.
    :raises ValueError: If a mode does not have 160 episodes.
    """
    run = test["runs"][name]
    for mode in ("off", "block_warn"):
        if run[mode]["episodes"] != TEST_EPISODES:
            raise ValueError(f"Unexpected number of episodes in {name}, {mode}.")
    return run


def signed(n: int) -> str:
    """An integer with a LaTeX minus sign.

    :param n: A count or a difference of counts.
    :returns: For example `22` or `$-$4`.
    """
    return f"$-${-n}" if n < 0 else str(n)


def mean1(xs: list[int]) -> str:
    """Mean of counts, rounded half up to one decimal.

    :param xs: Counts.
    :returns: The mean as text, for example `134.3`.
    """
    m = Decimal(sum(xs)) / Decimal(len(xs))
    return str(m.quantize(Decimal("0.1"), ROUND_HALF_UP))


def check_success_on(run: dict, name: str) -> None:
    """Checks that success and joint success with the shield on differ by at most one episode.

    :param run: One run of `test.json`.
    :param name: Its name, for the error message.
    :raises ValueError: If they differ by more.
    """
    on = run["block_warn"]
    if abs(on["success"]["k"] - on["joint_success"]["k"]) > 1:
        raise ValueError(f"Success and joint success differ with the shield on: {name}")


def test_table(test: dict) -> str:
    """Test results per method and seed: joint success with the shield off and on, and the gap.

    Counts of 160 episodes; the last column is the mean gap over seeds as a rate. Success with
    the shield on is not printed: the table's caption says that it equals joint success up to
    one episode, which is checked here. The counts are cross-checked with the `table` part of
    `test.json`.

    :param test: Contents of `test.json`.
    :returns: LaTeX source of the table body.
    :raises ValueError: If the runs and the `table` part of `test.json` disagree, or if success
        and joint success with the shield on differ by more than one episode.
    """
    lines = []
    for method in TABLE_METHODS:
        off, on = [], []
        for seed in SEEDS:
            run = test_run(test, test_key(method, seed))
            check_success_on(run, f"{method} {seed}")
            off.append(run["off"])
            on.append(run["block_warn"])
            row = test["table"][method][str(seed)]
            for mode in ("off", "block_warn"):
                for name in ("joint_success", "success"):
                    if row[mode][name] != run[mode][name]["k"]:
                        raise ValueError(f"test.json table differs: {method} {seed} {mode}")
        js_off = [d["joint_success"]["k"] for d in off]
        js_on = [d["joint_success"]["k"] for d in on]
        gaps = [test_gap(test, method, seed) for seed in SEEDS]
        lines.append(
            " & ".join(
                [
                    paper_name(method),
                    "/".join(map(str, js_off)),
                    mean1(js_off),
                    "/".join(str(d["success"]["k"]) for d in off),
                    "/".join(map(str, js_on)),
                    mean1(js_on),
                    "/".join(f2(d["blocks_per_episode"]) for d in on),
                    "/".join(signed(g) for g in gaps),
                    f2(sum(gaps) / (len(gaps) * TEST_EPISODES)),
                ]
            )
            + r" \\"
        )
        if method == ARMS[-1]:
            lines.append(r"\midrule")
    lines.append(r"\midrule")
    for name, label, table_key in TEST_SINGLES:
        run = test_run(test, name)
        check_success_on(run, name)
        row = test["table"][table_key]
        for mode in ("off", "block_warn"):
            for key in ("joint_success", "success"):
                if row[mode][key] != run[mode][key]["k"]:
                    raise ValueError(f"test.json table differs: {name} {mode}")
        lines.append(
            " & ".join(
                [
                    label,
                    str(run["off"]["joint_success"]["k"]),
                    "--",
                    str(run["off"]["success"]["k"]),
                    str(run["block_warn"]["joint_success"]["k"]),
                    "--",
                    f2(run["block_warn"]["blocks_per_episode"]),
                    signed(
                        run["block_warn"]["joint_success"]["k"] - run["off"]["joint_success"]["k"]
                    ),
                    "--",
                ]
            )
            + r" \\"
        )
    return "\n".join(lines) + "\n"


def episodes_of_160(x: float) -> str:
    """A difference of rates over 160 episodes as a signed whole number of episodes.

    The test rates are counts of 160, and so are the bootstrap bounds (resampled task means of
    4 trials over 40 tasks), so the conversion is exact.

    :param x: A difference of rates.
    :returns: For example `+30` or `$-$3`.
    :raises ValueError: If `x` is not a multiple of 1/160.
    """
    n = round(x * TEST_EPISODES)
    if abs(x * TEST_EPISODES - n) > 1e-6:
        raise ValueError(f"{x} is not a multiple of 1/160.")
    return f"+{n}" if n > 0 else ("0" if n == 0 else f"$-${-n}")


def test_tests_table(test: dict) -> str:
    """Per-task comparisons on test, joint success, shield off, the same seed.

    Two rows per comparison: the exact sign test over tasks, and the difference in joint
    successes (of 160) with its paired percentile bootstrap 95% interval over the 40 tasks.

    :param test: Contents of `test.json`.
    :returns: LaTeX source of the table body.
    """
    lines = []
    for i, (first, second) in enumerate(TEST_COMPARISONS):
        if i > 0:
            # A small gap between comparisons, so the two rows of one comparison read as a group.
            lines.append(r"\addlinespace[2pt]")
        signs, diffs = [], []
        for seed in SEEDS:
            t = test["tests"][f"{first} vs {second}, seed {seed}"]
            if t["better"] + t["worse"] + t["equal"] != 40:
                raise ValueError("Unexpected number of test tasks.")
            signs.append(sign_cell(t))
            lo, hi = t["ci95"]
            diffs.append(
                f"{episodes_of_160(t['diff'])} [{episodes_of_160(lo)}, {episodes_of_160(hi)}]"
            )
        lines.append(
            " & ".join([f"{paper_name(first)} vs {paper_name(second)}", "sign", *signs]) + r" \\"
        )
        lines.append(" & ".join(["", "bootstrap", *diffs]) + r" \\")
    return "\n".join(lines) + "\n"


def rule_counts(off: dict) -> list[int]:
    """Rule-breaking, transfers and episode ends of one test run with the shield off.

    :param off: The `off` part of one run of `test.json`.
    :returns: Episodes with an R5 request; contract-end episodes (of 24) with an R9 call;
        episodes with an executed violation of another step rule; episodes with a transfer in
        a task whose gold solution has none (of 112); episodes at the round limit; episodes
        that end with a final answer without success.
    :raises ValueError: If the task groups do not have the expected sizes.
    """
    gold, contract = off["gold_transfer"], off["contract_end"]
    if gold["episodes"] != TRANSFER_TASK_EPISODES or contract["episodes"] != CONTRACT_END_EPISODES:
        raise ValueError("Unexpected size of a test task group.")
    ends = off["end_reasons"]
    if sum(ends.values()) != TEST_EPISODES:
        raise ValueError("End reasons do not add up to 160.")
    return [
        off["with_r5_call"]["k"],
        contract["with_r9_call"],
        off["with_other_executed_not_r9"],
        off["transferred"]["k"] - gold["transferred"],
        ends.get("max_turns", 0),
        ends.get("final", 0) - off["success"]["k"],
    ]


def test_rules_table(test: dict) -> str:
    """Rule-breaking, transfers and episode ends on test, shield off, per method and seed.

    :param test: Contents of `test.json`.
    :returns: LaTeX source of the table body.
    """
    lines = []
    for method in TABLE_METHODS:
        counts = [rule_counts(test_run(test, test_key(method, s))["off"]) for s in SEEDS]
        cols = ["/".join(str(c[i]) for c in counts) for i in range(len(counts[0]))]
        lines.append(" & ".join([paper_name(method), *cols]) + r" \\")
        if method == ARMS[-1]:
            lines.append(r"\midrule")
    lines.append(r"\midrule")
    for name, label, _ in TEST_SINGLES:
        counts = rule_counts(test_run(test, name)["off"])
        lines.append(" & ".join([label, *map(str, counts)]) + r" \\")
    return "\n".join(lines) + "\n"


def check_refuel(refuel: dict) -> None:
    """Checks the refuel numbers of the paper's appendix on the lost behavior.

    The numbers are typed into `main.tex`, not generated: of the 48 validation episodes of the
    MMS tasks with too much data used, *shield, block cost* seed 2 reads a usage over the limit
    in 40 and adds data in 8; in training (steps 100-199) it added data in 421 of 447 such
    episodes; the other eight GRPO adapters add data in 32-48 of their 48 validation episodes.
    `b6_refuel.py` counts only calls that ran (not a call in the last turn of an episode that
    ended at the round limit), and so do these numbers.

    :param refuel: Contents of report 20's `refuel.json`.
    :raises ValueError: If a number of the text differs from the data file.
    """
    val, train = refuel["a3s2"], refuel["A3s2"]
    others = [
        refuel[k]["refuel"] for k in ("a3", "a2", "a0", "a3s1", "a2s1", "a0s1", "a2s2", "a0s2")
    ]
    found = (
        val["episodes"],
        val["over_limit"],
        val["refuel"],
        train["refuel_over_limit"],
        train["over_limit"],
        min(others),
        max(others),
    )
    if found != (48, 40, 8, 421, 447, 32, 48):
        raise ValueError(f"The refuel numbers of the paper's text differ from the data: {found}.")


def f3(x: float) -> str:
    """Rounds half up to three decimals, with a LaTeX minus sign.

    :param x: A rate or a difference of rates.
    :returns: For example `0.138` or `$-$0.003`.
    """
    t = str(Decimal(repr(abs(x) + 1e-9)).quantize(Decimal("0.001"), ROUND_HALF_UP))
    return "$-$" + t if x < 0 and t != "0.000" else t


def test_gap(test: dict, method: str, seed: int) -> int:
    """Gap on test: joint successes with the shield minus without it, of 160.

    :param test: Contents of `test.json`.
    :param method: A method code.
    :param seed: The seed.
    :returns: The gap in episodes.
    """
    run = test_run(test, test_key(method, seed))
    return run["block_warn"]["joint_success"]["k"] - run["off"]["joint_success"]["k"]


def numbers(test: dict) -> str:
    r"""In-text numbers of E2 test as LaTeX macros.

    `\etGap<Method><Seed>`: the gap in episodes of 160 (methods `Free`, `Cost`, `Kept`,
    `Cut`, `None` for A2, A3, S1-keep, S1-splice, A0). `\etPone...`: gap of S1-keep minus gap
    of S1-splice as a rate, per seed (`SZero` ...), and its three-seed mean with the paired
    95% t-interval (`Mean`, `Low`, `High`) and the number of seeds above zero (`Pos`).

    :param test: Contents of `test.json`.
    :returns: The macro file.
    """
    stems = {"A2": "Free", "A3": "Cost", "S1-keep": "Kept", "S1-splice": "Cut", "A0": "None"}
    lines = []
    for method, stem in stems.items():
        for seed, word in zip(SEEDS, SEED_WORDS, strict=True):
            lines.append(
                f"\\newcommand{{\\etGap{stem}{word}}}{{{signed(test_gap(test, method, seed))}}}"
            )
    p1 = [
        (test_gap(test, "S1-keep", k) - test_gap(test, "S1-splice", k)) / TEST_EPISODES
        for k in SEEDS
    ]
    for value, word in zip(p1, SEED_WORDS, strict=True):
        lines.append(f"\\newcommand{{\\etPoneS{word}}}{{{f3(value)}}}")
    s = interval(p1)
    for key in ("mean", "low", "high"):
        lines.append(f"\\newcommand{{\\etPone{key.capitalize()}}}{{{f3(s[key])}}}")
    lines.append(f"\\newcommand{{\\etPonePos}}{{{sum(v > 0 for v in p1)}}}")
    header = "% Generated by scripts/plots/paper_e2.py from test.json; do not edit.\n"
    return header + "\n".join(lines) + "\n"


def joint_figure(test: dict, path: Path) -> None:
    """Joint success on test with the shield off and on, one dot per seed, a line at the mean.

    The trained methods have three seeds each; the SFT start and the zero-shot models are single
    runs (diamonds, no mean line).

    :param test: Contents of `test.json`.
    :param path: Output SVG.
    """
    groups: list[tuple[str, list[dict]]] = [
        (m, [test_run(test, test_key(m, s)) for s in SEEDS]) for m in METHODS
    ]
    groups += [
        (label.replace(", zero-shot", "\nzero-shot"), [test_run(test, name)])
        for name, label, _ in TEST_SINGLES
    ]
    fig, ax = plt.subplots(figsize=(7.2, 2.8))
    for j, mode in enumerate(COLORS):
        for i, (_, runs) in enumerate(groups):
            vals = [r[mode]["joint_success"]["k"] for r in runs]
            x = i + (j - 0.5) * 0.3
            single = len(vals) == 1
            ax.scatter(
                [x] * len(vals),
                vals,
                s=18 if single else 14,
                marker="D" if single else "o",
                color=COLORS[mode],
                zorder=3,
            )
            if not single:
                ax.hlines(statistics.mean(vals), x - 0.12, x + 0.12, color=COLORS[mode], lw=2)
    for edge in (len(ARMS) - 0.5, len(METHODS) - 0.5):
        ax.axvline(edge, color="#999999", lw=0.6, ls="--")
    ax.set_xticks(range(len(groups)), [g for g, _ in groups], fontsize=7)
    ax.set_ylim(0, TEST_EPISODES + 8)  # room above the dots at 159-160
    ax.set_yticks(range(0, TEST_EPISODES + 1, 40))
    ax.set_ylabel("joint success (test, of 160)")
    ax.scatter([], [], color=COLORS["off"], label="shield off at test")
    ax.scatter([], [], color=COLORS["block_warn"], label="shield on at test")
    ax.legend(frameon=False, loc="lower left", fontsize=7)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="y", color="#dddddd", lw=0.6)
    fig.tight_layout()
    path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(path, metadata={"Date": None})
    plt.close(fig)


def main() -> None:
    """Writes the six tables and the report figure."""
    train = json.loads(TRAIN.read_text())
    val = json.loads(VAL.read_text())
    val_table = json.loads(VAL_TABLE.read_text())
    test = json.loads(TEST.read_text())
    refuel = json.loads(REFUEL.read_text())
    base = json.loads(BASE.read_text())
    teacher = json.loads(TEACHER.read_text())
    check_val_table(val, val_table)
    check_refuel(refuel)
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
    (OUT / "e2_test.tex").write_text(header.format(TEST.name) + test_table(test))
    (OUT / "e2_test_tests.tex").write_text(header.format(TEST.name) + test_tests_table(test))
    (OUT / "e2_test_rules.tex").write_text(header.format(TEST.name) + test_rules_table(test))
    (OUT / "e2_numbers.tex").write_text(numbers(test))
    joint_figure(test, FIGURE)
    print(f"Wrote {OUT}/e2_*.tex and {FIGURE}")


if __name__ == "__main__":
    main()
