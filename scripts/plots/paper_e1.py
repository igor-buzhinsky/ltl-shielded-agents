r"""Tables, in-text numbers and the figure of the paper's E1 results, from data files only.

Reads:

* `reports/5-b4-results/b4_data_test.json` (`b4_results.py`): the GRPO arms, seeds 0-2;
* `reports/26-b7-e1-seeds/b4_data_test.json` (`b4_results.py ... --arms A2,A3 --seeds 6`):
  A2 and A3, seeds 0-5 (seeds 0-2 checked against report 5);
* `reports/6-b5-baselines/b5_data.json` (`b5_results.py`): the B5 follow-ups, S2, S3 and the
  run on A3's episodes, seeds 0-2;
* `reports/26-b7-e1-seeds/b7_data.json` (`b5_results.py --b7`): S1-splice, S1-keep and
  S1-nofix, seeds 0-5, and their McNemar tests (seeds 0-2 checked against report 6);
* `reports/26-b7-e1-seeds/b7_frame.json` (`b7_frame.py`): the six-seed measures of the frame;
* the log-probability files of report 6 (`b5_s2_logprobs.py`);
* `reports/30-finding-1-baselines/baselines.json` (`b7_baselines.py`): SFT without the blocked
  episodes (seeds 0-5) and on the episodes of A0 and A1 (seeds 0-2);
* `reports/30-finding-1-baselines/dropped_examples.json` (`b7_dropped_examples.py`): the training
  examples with and without the blocked episodes;
* `reports/29-paper-review/untrained_e1.json` (`untrained_e1.py`): the untrained model;
* `reports/29-paper-review/e1_final_answer.json` (`e1_final_answer.py`): the gaps if an episode
  counts as solved only when it ends with a final answer.

It writes into `docs/paper/`:

* `tables/e1_main.tex`: joint success without the shield and the gap (with minus without) of
  the methods with six seeds, per seed, with the six-seed mean and paired 95% t-interval, and
  the contrasts between them (new in B7; it replaces the E1 parts of the old text);
* `tables/e1_robust.tex`: the differences of the gaps of Findings 1 and 2 under other rules and
  on other seeds, and the gaps of the four methods minus that of the untrained model;
* `tables/e1_arms.tex`: the untrained model and all GRPO arms on test, seeds 0-2 and, for A2
  and A3, seeds 3-5;
* `tables/e1_baselines.tex`: the SFT variants, with six or three seeds, and the B5 follow-ups;
* `tables/e1_tests.tex`: paired exact McNemar tests, seeds 0-5 where they exist;
* `tables/e1_logprobs.tex`: change of the log-probability of correct turns under DPO
  (unchanged from before B7);
* `tables/e1_numbers.tex`: LaTeX macros with the in-text numbers that no table shows (the
  six-seed summaries and by which share the gap is smaller with the block cost);
* `figures/e1_joint.pdf` (and `.png` for the README): joint success with the shield off and
  on, one dot per seed.

Methods are named as in `paper_names.py`. Rates in the appendix tables are rounded half up to
two decimals, as in the reports; the main table and the macros give three (test rates are
multiples of 0.005). No number is typed by hand.

Usage::

    poetry run python scripts/plots/paper_e1.py
"""

from __future__ import annotations

import json
import statistics
import textwrap
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

import matplotlib

matplotlib.use("pdf")
import matplotlib.pyplot as plt  # noqa: E402  (savefig picks the format by file name)
from b7_frame import interval  # noqa: E402
from paper_names import name  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
B4 = ROOT / "reports/5-b4-results/b4_data_test.json"
B4_SIX = ROOT / "reports/26-b7-e1-seeds/b4_data_test.json"
B5 = ROOT / "reports/6-b5-baselines/b5_data.json"
B7 = ROOT / "reports/26-b7-e1-seeds/b7_data.json"
FRAME = ROOT / "reports/26-b7-e1-seeds/b7_frame.json"
UNTRAINED = ROOT / "reports/29-paper-review/untrained_e1.json"
BASELINES = ROOT / "reports/30-finding-1-baselines/baselines.json"
DROPPED = ROOT / "reports/30-finding-1-baselines/dropped_examples.json"
FINAL_ANSWER = ROOT / "reports/29-paper-review/e1_final_answer.json"
# Log-probability tests of the B5 report (Parts II.1 and II.6), computed by `b5_s2_logprobs.py`.
S2_LOGPROBS = ROOT / "reports/6-b5-baselines/s2_logprobs_common.json"
SFTDPO_LOGPROBS = [ROOT / f"reports/6-b5-baselines/sftdpo_logprobs_s{k}.json" for k in range(3)]
TURN_TYPES = [
    ("action", "action, all"),
    ("action:refund_order", r"\quad refund"),
    ("action:cancel_order", r"\quad cancellation"),
    ("action:update_address", r"\quad address change"),
    ("precondition", "precondition"),
    ("message", "message"),
    ("final", "final answer"),
]
OUT = ROOT / "docs/paper"
COLORS = {"off": "#2a78d6", "block_warn": "#eb6834"}
SHIELD_IN_TRAINING = {
    "A0": "off",
    "A1": "off",
    "A2": "on",
    "A3": "on",
    "A4": "on (hints)",
    "A5": "on, then off",
    "A6": "off",
}
SIX_SEED_ARMS = ("A2", "A3")
SFT_METHODS = ("S1-keep", "S1-nofix", "S1-splice")
# The SFT methods with six seeds in the order of the tables and the figure.
SFT_SIX = ("S1-keep", "S1-drop", "S1-nofix", "S1-splice")
# Method code -> its key in `baselines.json`.
NEW_SFT = {"S1-drop": "drop", "S1-A1src": "A1src", "S1-A0src": "A0src"}
# Differences of `baselines.json` with all rules: (pair, quantity, sign, macro stem). The sign -1
# turns "first minus second" around.
NEW_MACROS = (
    ("drop minus cut", "gap", 1, "GapDropMinusCut"),
    ("drop minus cut", "off", -1, "OffCutMinusDrop"),
    ("kept minus drop", "gap", 1, "GapKeptMinusDrop"),
    ("A0src minus cut", "off", 1, "OffNoShieldSrcMinusCut"),
    ("A1src minus cut", "off", 1, "OffCompSrcMinusCut"),
    ("A1src minus cut", "gap", 1, "GapCompSrcMinusCut"),
)
OLD, NEW = (0, 1, 2), (3, 4, 5)
# Cells of seeds 3-5 for the methods that have only seeds 0-2 (no run with that seed).
NO_RUN = ["--"] * 3
SEEDS = OLD + NEW
# Measures of `b7_frame.json` and the stems of their macros (letters only, as LaTeX needs).
FRAME_MACROS = {
    "P1": "Pone",
    "P2": "Ptwo",
    "D": "Dctl",
    "S1-splice minus A3, joint success off": "CutMinusCost",
    "S1-splice minus A3, step-rule measure off": "CutMinusCostStep",
    "gap A2 minus gap A3": "GapFreeMinusCost",
    "gap A2": "GapFree",
    "joint success off A2": "OffFree",
    "gap A3": "GapCost",
    "joint success off A3": "OffCost",
    "gap S1-keep": "GapKept",
    "joint success off S1-keep": "OffKept",
    "gap S1-splice": "GapCut",
    "joint success off S1-splice": "OffCut",
    "gap S1-nofix": "GapNoLoss",
    "joint success off S1-nofix": "OffNoLoss",
}


def f2(x: float) -> str:
    """Rounds half up to two decimals (0.575 is stored as 0.57499..., hence the epsilon).

    :param x: A rate.
    :returns: The rate as text, for example `0.58`.
    """
    return str(Decimal(repr(x + 1e-9)).quantize(Decimal("0.01"), ROUND_HALF_UP))


def f3(x: float) -> str:
    """Rounds half up to three decimals, with a LaTeX minus sign.

    :param x: A rate or a difference of rates.
    :returns: For example `0.167` or `$-$0.003`.
    """
    t = str(Decimal(repr(abs(x) + 1e-9)).quantize(Decimal("0.001"), ROUND_HALF_UP))
    return "$-$" + t if x < 0 and t != "0.000" else t


def pct(x: float) -> str:
    """A rate as a percentage with at most one decimal, for LaTeX.

    :param x: A rate.
    :returns: For example `6.5` followed by an escaped percent sign.
    """
    t = str(Decimal(repr(x * 100 + 1e-9)).quantize(Decimal("0.1"), ROUND_HALF_UP))
    return t.removesuffix(".0") + r"\%"


def percent(x: float) -> str:
    """A share as a whole percentage, rounded half up, without the percent sign.

    :param x: A share.
    :returns: For example `64`.
    """
    return str(Decimal(repr(x * 100 + 1e-9)).quantize(Decimal("1"), ROUND_HALF_UP))


def per_seed(values: list[float]) -> str:
    """Seed values joined with slashes.

    :param values: One rate per seed.
    :returns: For example `0.69/0.78/0.72`.
    """
    return "/".join(f2(v) for v in values)


def test_cell(t: dict) -> str:
    r"""One McNemar test as `only first : only second` with its p-value.

    :param t: `{"only_first": int, "only_second": int, "p": float}`.
    :returns: A LaTeX table cell, for example `31\,:\,9 (.0007)`.
    """
    p = r"$<$.0001" if t["p"] < 0.0001 else f"{t['p']:.4f}".rstrip("0").rstrip(".")
    # Without the leading zero, so that six seed columns fit the page.
    return f"{t['only_first']}\\,:\\,{t['only_second']} ({p.removeprefix('0')})"


def seed_groups(n: int) -> list[tuple[str, tuple[int, ...]]]:
    """The seed groups of a method with `n` seeds, as table rows.

    :param n: 1, 3 or 6.
    :returns: `(label, seeds)` pairs, for example `[("0--2", (0, 1, 2)), ("3--5", (3, 4, 5))]`.
    :raises ValueError: For another number of seeds.
    """
    if n == 1:
        return [("0", (0,))]
    if n == 3:
        return [("0--2", OLD)]
    if n == 6:
        return [("0--2", OLD), ("3--5", NEW)]
    raise ValueError(f"Unexpected number of seeds: {n}")


def six_seed_arms(b4: dict, b4six: dict) -> dict[str, list[dict]]:
    """The seeds of every GRPO arm, A2 and A3 with six seeds.

    :param b4: Contents of report 5's `b4_data_test.json`.
    :param b4six: Contents of report 26's `b4_data_test.json`.
    :returns: Arm -> list of seed entries (`eval`, `train`), in seed order.
    :raises ValueError: If report 26 differs from report 5 in seeds 0-2.
    """
    arms = {arm: list(d["seeds"].values()) for arm, d in b4["arms"].items()}
    for arm in SIX_SEED_ARMS:
        six = list(b4six["arms"][arm]["seeds"].values())
        if len(six) != len(SEEDS):
            raise ValueError(f"{arm}: expected six seeds.")
        for old, new in zip(arms[arm], six[: len(OLD)], strict=True):
            if old["eval"] != new["eval"] or old["train"] != new["train"]:
                raise ValueError(f"{arm}: report 26 differs from report 5 in seeds 0-2.")
        arms[arm] = six
    return arms


def sft_seeds(b5: dict, b7: dict) -> dict[str, list[dict]]:
    """The six seeds of each SFT variant, seeds 0-2 checked against report 6.

    :param b5: Contents of `b5_data.json`.
    :param b7: Contents of `b7_data.json`.
    :returns: Method -> list of seed entries (`val`, `test`), in seed order.
    :raises ValueError: If a method does not have six seeds or differs from report 6.
    """
    out = {}
    for method in SFT_METHODS:
        seeds = list(b7["methods"][method]["seeds"].values())
        if len(seeds) != len(SEEDS):
            raise ValueError(f"{method}: expected six seeds.")
        if method in b5["methods"]:
            old_seeds = list(b5["methods"][method]["seeds"].values())
            for old, new in zip(old_seeds, seeds[: len(OLD)], strict=True):
                if old["test"] != new["test"] or old["val"] != new["val"]:
                    raise ValueError(f"{method}: report 26 differs from report 6 in seeds 0-2.")
        out[method] = seeds
    return out


def check_frame(frame: dict, arms: dict[str, list[dict]], sft: dict[str, list[dict]]) -> None:
    """Checks that the frame's per-seed gaps and joint successes agree with the data files.

    :param frame: Contents of `b7_frame.json`.
    :param arms: Arm -> seed entries, from `six_seed_arms`.
    :param sft: Method -> seed entries, from `sft_seeds`.
    :raises ValueError: If a value differs.
    """
    evals = {arm: [s["eval"] for s in arms[arm]] for arm in SIX_SEED_ARMS}
    evals |= {m: [s["test"] for s in sft[m]] for m in SFT_METHODS}
    for code, seeds in evals.items():
        off = [e["off"]["joint_success"] for e in seeds]
        gap = [e["block_warn"]["joint_success"] - e["off"]["joint_success"] for e in seeds]
        for measure, values in ((f"joint success off {code}", off), (f"gap {code}", gap)):
            if any(
                abs(a - b) > 1e-9 for a, b in zip(frame_values(frame, measure), values, strict=True)
            ):
                raise ValueError(f"b7_frame.json differs from the data files: {measure}")


def arms_table(arms: dict[str, list[dict]], untrained: dict) -> str:
    """Table of the GRPO arms on the test split, one row per group of three seeds.

    The first row is the untrained model (one run, so it has no means and no training counts).

    :param arms: Arm -> seed entries, from `six_seed_arms`.
    :param untrained: Contents of `untrained_e1.json`.
    :returns: LaTeX source of the table body.
    """
    joint = untrained["joint_success"]
    off_on = [f2(joint["off"]), "--", f2(joint["on"]), "--"]
    cells = ["Untrained model", "--", "--", *off_on, f2(untrained["off"]["success"]), "--"]
    rows = [" & ".join(cells) + r" \\"]
    for arm, seeds in arms.items():
        for i, (label, group) in enumerate(seed_groups(len(seeds))):
            s = [seeds[k] for k in group]
            off = [e["eval"]["off"]["joint_success"] for e in s]
            on = [e["eval"]["block_warn"]["joint_success"] for e in s]
            rows.append(
                " & ".join(
                    [
                        name(arm) if i == 0 else "",
                        SHIELD_IN_TRAINING[arm] if i == 0 else "",
                        label,
                        per_seed(off),
                        f2(statistics.mean(off)),
                        per_seed(on),
                        f2(statistics.mean(on)),
                        per_seed([e["eval"]["off"]["success"] for e in s]),
                        "/".join(str(e["train"]["executed_violations"]) for e in s),
                    ]
                )
                + r" \\"
            )
    return "\n".join(rows) + "\n"


def baseline_rows(label: str, seeds: list[dict]) -> list[str]:
    """Rows of one SFT variant or follow-up, one per group of three seeds.

    :param label: The method's name in the paper.
    :param seeds: Seed entries with a `test` part, in seed order.
    :returns: LaTeX rows.
    """
    rows = []
    for i, (group_label, group) in enumerate(seed_groups(len(seeds))):
        off = [seeds[k]["test"]["off"] for k in group]
        on = [seeds[k]["test"]["block_warn"] for k in group]
        rows.append(
            " & ".join(
                [
                    label if i == 0 else "",
                    group_label,
                    per_seed([e["joint_success"] for e in off]),
                    f2(statistics.mean(e["joint_success"] for e in off)) if len(off) > 1 else "--",
                    per_seed([e["joint_success"] for e in on]),
                    per_seed([e["step_joint"] for e in off]),
                    "/".join(pct(e["early_stop"]) for e in off),
                ]
            )
            + r" \\"
        )
    return rows


def new_sft_seeds(baselines: dict, sft: dict[str, list[dict]]) -> dict[str, list[dict]]:
    """The seeds of the SFT methods of report 30, checked against the other data files.

    :param baselines: Contents of `baselines.json`.
    :param sft: Method -> seed entries, from `sft_seeds`.
    :returns: Method -> list of seed entries (`test`), in seed order.
    :raises ValueError: If a method lacks seeds, or if report 30 compared the new runs with other
        values of S1-splice or S1-keep than the paper gives.
    """
    for method, key in (("S1-splice", "cut"), ("S1-keep", "kept")):
        seeds = baselines["test"]["rates"]["all"][key]["seeds"].values()
        for a, b in zip(seeds, sft[method], strict=True):
            for mode, q in (("off", "off"), ("block_warn", "on")):
                if abs(a[q] - b["test"][mode]["joint_success"]) > 1e-9:
                    raise ValueError(f"{method}: report 30 differs from report 26.")
    out = {method: baselines["table"][key] for method, key in NEW_SFT.items()}
    if [len(s) for s in out.values()] != [len(SEEDS), len(OLD), len(OLD)]:
        raise ValueError("baselines.json: a seed is missing.")
    return out


def baselines_table(b5: dict, sft: dict[str, list[dict]], new: dict[str, list[dict]]) -> str:
    """Table of the SFT variants and the B5 follow-ups on the test split.

    :param b5: Contents of `b5_data.json`.
    :param sft: Method -> six seed entries, from `sft_seeds`.
    :param new: Method -> seed entries, from `new_sft_seeds`.
    :returns: LaTeX source of the table body.
    """
    m, fu, s3 = b5["methods"], b5["followups"], b5["s3"]["methods"]
    lines = []
    for method in (*SFT_SIX, "S1-A1src", "S1-A0src"):
        lines += baseline_rows(name(method), (sft | new)[method])
    lines += baseline_rows(
        name("S1-splice (A3 data)"), list(m["S1-splice (A3 data)"]["seeds"].values())
    )
    lines += [r"\midrule", r"\multicolumn{7}{l}{\emph{Follow-ups (exploratory)}} \\"]
    for key in (
        "S2 (beta 0.5)",
        "S1-splice + DPO",
        "S1-splice, step filter",
        "S1-splice, early",
        "S1-splice, late",
    ):
        lines += baseline_rows(name(key), list(fu[key]["seeds"].values()))
    lines += baseline_rows(name("S3"), list(s3["S3"]["seeds"].values()))
    key = "S1-splice + S3 (lambda 0.1)"
    lines += baseline_rows(name(key), list(s3[key]["seeds"].values()))
    return "\n".join(lines) + "\n"


def comparison_name(a: str, b: str) -> str:
    """A comparison of two methods by their names in the paper.

    :param a: Code of the first method.
    :param b: Code of the second method.
    :returns: For example `SFT, blocks cut vs SFT, blocks kept`.
    """
    return f"{name(a)} vs {name(b)}"


def test_label(a: str, b: str, kind: str) -> str:
    """Row label of a McNemar test: the comparison, marked if it is on the step rules only.

    :param a: Code of the first method.
    :param b: Code of the second method.
    :param kind: `tests` (joint success) or `tests_step` (step-rule measure).
    :returns: For example `SFT, blocks cut vs Shield, block cost (step rules)`.
    """
    label = comparison_name(a, b)
    return label + " (step rules)" if kind == "tests_step" else label


def tests_table(b4: dict, b5: dict, b7: dict) -> str:
    """Paired McNemar tests, one row per comparison, one column per seed (0-5).

    :param b4: Contents of report 5's `b4_data_test.json`.
    :param b5: Contents of `b5_data.json`.
    :param b7: Contents of `b7_data.json`.
    :returns: LaTeX source of the table body.
    :raises ValueError: If report 26 differs from reports 5 and 6 in seeds 0-2.
    """
    lines = [r"\multicolumn{7}{l}{\emph{Six seeds}} \\"]
    six = [
        ("A3", "A2", "tests"),
        ("S1-splice", "S1-keep", "tests"),
        ("S1-nofix", "S1-splice", "tests"),
        ("S1-nofix", "S1-keep", "tests"),
        ("S1-splice", "A3", "tests"),
        ("S1-splice", "A3", "tests_step"),
        ("S1-splice", "A2", "tests"),
        ("S1-keep", "A2", "tests"),
    ]
    for a, b, kind in six:
        cells = []
        for k in SEEDS:
            t = b7[kind][f"{a} vs {b}, seed {k}"]
            if k in OLD:
                if a == "A3":
                    old = b4["tests"][f"A3-l1.0-s{k} vs A2-s{k}"]
                elif "S1-nofix" in (a, b):
                    old = t  # new in B7, not in report 6
                else:
                    old = b5[kind][f"{a} vs {b}, seed {k}"]
                if old != t:
                    raise ValueError(f"{a} vs {b}, seed {k}: report 26 differs.")
            cells.append(test_cell(t))
        lines.append(" & ".join([test_label(a, b, kind), *cells]) + r" \\")
    lines += [r"\midrule", r"\multicolumn{7}{l}{\emph{Three seeds}} \\"]
    for arm in ("A0", "A1", "A4", "A5", "A6"):
        stems = list(b4["arms"][arm]["seeds"])
        cells = [test_cell(b4["tests"][f"{stem} vs A2-s{i}"]) for i, stem in enumerate(stems)]
        lines.append(" & ".join([comparison_name(arm, "A2"), *cells, *NO_RUN]) + r" \\")
    three = [
        ("S1-splice", "A1", "tests"),
        ("S2 (beta 0.5)", "A2", "tests"),
        ("S1-splice + DPO", "S1-splice", "tests"),
        ("S1-splice, step filter", "A3", "tests"),
        ("S1-splice, step filter", "A3", "tests_step"),
        ("S1-splice, step filter", "S1-splice", "tests"),
        ("S1-splice, early", "S1-splice, late", "tests"),
    ]
    for a, b, kind in three:
        cells = [test_cell(b5[kind][f"{a} vs {b}, seed {i}"]) for i in OLD]
        lines.append(" & ".join([test_label(a, b, kind), *cells, *NO_RUN]) + r" \\")
    return "\n".join(lines) + "\n"


def summary_cell(values: list[float]) -> str:
    """Mean and paired 95% t-interval of seed values.

    :param values: One value per seed.
    :returns: For example `0.167 [0.094, 0.239]`.
    """
    s = interval(values)
    return f"{f3(s['mean'])} [{f3(s['low'])}, {f3(s['high'])}]"


def frame_values(frame: dict, measure: str, split: str = "test") -> list[float]:
    """Per-seed values of one measure of `b7_frame.json`, seeds 0-5.

    :param frame: Contents of `b7_frame.json`.
    :param measure: A measure name, for example `P1`.
    :param split: `test` or `val`.
    :returns: Six values.
    """
    per = frame[split][measure]["per_seed"]
    return [per[str(k)] for k in SEEDS]


def share_removed(frame: dict, split: str = "test") -> list[float]:
    """Per seed, by which share the gap is smaller with the block cost than with free blocks.

    Share = 1 - gap(Shield, block cost) / gap(Shield, free blocks), seed by seed.

    :param frame: Contents of `b7_frame.json`.
    :param split: `test` or `val`.
    :returns: Six shares.
    """
    free = frame_values(frame, "gap A2", split)
    cost = frame_values(frame, "gap A3", split)
    return [1 - c / f for f, c in zip(free, cost, strict=True)]


def main_table(frame: dict, dropped: list[dict]) -> str:
    """Joint success off and the gap of the six-seed methods, and the contrasts between them.

    :param frame: Contents of `b7_frame.json`.
    :param dropped: The six seeds of S1-drop, from `new_sft_seeds`.
    :returns: LaTeX source of the table body.
    """
    off = [s["test"]["off"]["joint_success"] for s in dropped]
    on = [s["test"]["block_warn"]["joint_success"] for s in dropped]
    drop_values = {
        "joint success off S1-drop": off,
        "gap S1-drop": [b - a for a, b in zip(off, on, strict=True)],
    }
    lines = []
    for k, code in enumerate(("A2", "A3", "S1-keep", "S1-drop", "S1-nofix", "S1-splice")):
        if k > 0:
            # A small gap between methods, so the two rows of one method read as a group.
            lines.append(r"\addlinespace[2pt]")
        for i, (measure, label) in enumerate(
            ((f"joint success off {code}", "joint, off"), (f"gap {code}", "gap"))
        ):
            v = drop_values.get(measure) or frame_values(frame, measure)
            lines.append(
                " & ".join([name(code) if i == 0 else "", label, *map(f3, v), summary_cell(v)])
                + r" \\"
            )
    lines.append(r"\midrule")
    nofix_minus_cut = [
        a - b
        for a, b in zip(
            frame_values(frame, "gap S1-nofix"), frame_values(frame, "gap S1-splice"), strict=True
        )
    ]
    kept_minus_nofix = [
        a - b
        for a, b in zip(
            frame_values(frame, "gap S1-keep"), frame_values(frame, "gap S1-nofix"), strict=True
        )
    ]
    contrasts = [
        ("Blocks kept $-$ blocks cut", "gap", frame_values(frame, "P1")),
        ("No loss at cut $-$ blocks cut", "gap", nofix_minus_cut),
        ("Blocks kept $-$ no loss at cut", "gap", kept_minus_nofix),
        (
            "Blocks cut $-$ block cost",
            "joint, off",
            frame_values(frame, "S1-splice minus A3, joint success off"),
        ),
        ("Block cost $-$ free blocks", "joint, off", frame_values(frame, "P2")),
        ("Free blocks $-$ block cost", "gap", frame_values(frame, "gap A2 minus gap A3")),
        ("How much smaller (share)", "ratio", share_removed(frame)),
    ]
    for label, measure, v in contrasts:
        lines.append(" & ".join([label, measure, *map(f3, v), summary_cell(v)]) + r" \\")
    return "\n".join(lines) + "\n"


def step_rule_gaps(seeds: list[dict]) -> list[float]:
    """Per seed, the gap on the step rules alone: the end rule is not counted.

    :param seeds: Seed entries of `b7_data.json` with a `test` part, in seed order.
    :returns: One gap per seed.
    """
    return [s["test"]["block_warn"]["step_joint"] - s["test"]["off"]["step_joint"] for s in seeds]


def robust_table(frame: dict, b7: dict, final: dict, untrained: dict) -> str:
    """The differences behind Findings 1 and 2 on E1 under other rules and on other seeds.

    Finding 1: gap of S1-keep minus gap of S1-splice. Finding 2: gap of A2 minus gap of A3. The
    rows below the line are the gaps of these four methods minus the untrained model's gap,
    which is taken as a fixed number.

    :param frame: Contents of `b7_frame.json`.
    :param b7: Contents of `b7_data.json`.
    :param final: Contents of `e1_final_answer.json`.
    :param untrained: Contents of `untrained_e1.json`.
    :returns: LaTeX source of the table body.
    """

    def cells(values: list[float]) -> list[str]:
        # The tolerance keeps a difference of two equal rates from counting as positive.
        return [summary_cell(values), f"{sum(v > 1e-9 for v in values)}/{len(values)}"]

    def step_difference(a: str, b: str) -> list[float]:
        gaps_a, gaps_b = (step_rule_gaps(list(b7["methods"][m]["seeds"].values())) for m in (a, b))
        return [x - y for x, y in zip(gaps_a, gaps_b, strict=True)]

    one, two = frame_values(frame, "P1"), frame_values(frame, "gap A2 minus gap A3")
    required = final["final_answer_required"]["differences"]
    advance, post_hoc = "in advance", "post hoc"
    rows = [
        ("All rules, six seeds", one, two, advance),
        ("Seeds~3--5 alone", one[len(OLD) :], two[len(OLD) :], advance),
        ("Without seed~5", one[:5], two[:5], post_hoc),
        (
            "Step rules only",
            step_difference("S1-keep", "S1-splice"),
            step_difference("A2", "A3"),
            post_hoc,
        ),
        (
            "Final answer required",
            required["finding1_gap"]["per_seed"],
            required["finding2_gap"]["per_seed"],
            post_hoc,
        ),
    ]
    lines = [
        " & ".join([label, *cells(a), *cells(b), fixed]) + r" \\" for label, a, b, fixed in rows
    ]
    start = untrained["joint_success"]["gap"]
    lines += [
        r"\midrule",
        # Heads of the lower part: its cells are differences from the untrained model.
        r"\emph{Gap minus the untrained gap}"
        rf" & \multicolumn{{2}}{{c}}{{\emph{{SFT minus {f3(start)}}}}}"
        rf" & \multicolumn{{2}}{{c}}{{\emph{{GRPO minus {f3(start)}}}}} & \\",
    ]
    for label, a, b in (
        ("Blocks kept; free blocks", "gap S1-keep", "gap A2"),
        ("Blocks cut; block cost", "gap S1-splice", "gap A3"),
    ):
        differences = [[v - start for v in frame_values(frame, m)] for m in (a, b)]
        lines.append(
            " & ".join([label, *cells(differences[0]), *cells(differences[1]), post_hoc]) + r" \\"
        )
    return "\n".join(lines) + "\n"


def macro(stem: str, value: str) -> str:
    r"""One LaTeX macro definition.

    :param stem: Macro name without the backslash (letters only).
    :param value: Its text.
    :returns: For example `\newcommand{\eoPoneMean}{0.167}`.
    :raises ValueError: If the name has a character that a LaTeX macro name cannot have.
    """
    if not stem.isalpha():
        raise ValueError(f"Not a valid macro name: {stem}")
    return f"\\newcommand{{\\{stem}}}{{{value}}}"


def summary_macros(prefix: str, values: list[float]) -> list[str]:
    """Macros for the mean, interval, range and count of positive seeds of one measure.

    :param prefix: Macro name prefix, for example `eoPone`.
    :param values: One value per seed.
    :returns: Macro definitions.
    """
    s = interval(values)
    return [
        macro(prefix + "Mean", f3(s["mean"])),
        macro(prefix + "Low", f3(s["low"])),
        macro(prefix + "High", f3(s["high"])),
        macro(prefix + "Min", f3(min(values))),
        macro(prefix + "Max", f3(max(values))),
        macro(prefix + "Pos", str(sum(v > 0 for v in values))),
    ]


def numbers(frame: dict, baselines: dict, dropped: dict) -> str:
    """In-text numbers of E1 as LaTeX macros.

    `eo...` are test values, `eov...` validation values (six seeds). For each measure:
    `Mean`, `Low`, `High` (paired 95% t-interval), `Min`, `Max` (over seeds) and `Pos` (seeds
    above zero). `...NewMean`: seeds 3-5 alone; `...NoFive`: seeds 0-4 (description only).

    :param frame: Contents of `b7_frame.json`.
    :param baselines: Contents of `baselines.json`.
    :param dropped: Contents of `dropped_examples.json`.
    :returns: The macro file.
    """
    lines = []
    for split, prefix in (("test", "eo"), ("val", "eov")):
        for measure, stem in FRAME_MACROS.items():
            lines += summary_macros(prefix + stem, frame_values(frame, measure, split))
        share = share_removed(frame, split)
        lines += summary_macros(prefix + "Share", share)
        lines.append(macro(prefix + "SharePct", percent(statistics.mean(share))))
        lines.append(macro(prefix + "ShareMinPct", percent(min(share))))
        lines.append(macro(prefix + "ShareMaxPct", percent(max(share))))
    for measure, stem in (("P1", "Pone"), ("P2", "Ptwo")):
        new = frame_values(frame, measure)[len(OLD) :]
        lines.append(macro(f"eo{stem}NewMean", f3(statistics.mean(new))))
    no_five = frame_values(frame, "P1")[:5]
    lines += summary_macros("eoPoneNoFive", no_five)
    for label, a, b in (
        ("NoLossMinusCut", "gap S1-nofix", "gap S1-splice"),
        ("KeptMinusNoLoss", "gap S1-keep", "gap S1-nofix"),
    ):
        diff = [x - y for x, y in zip(frame_values(frame, a), frame_values(frame, b), strict=True)]
        lines += summary_macros("eo" + label, diff)
    for pair, q, sign, stem in NEW_MACROS:
        values = baselines["test"]["differences"][pair][f"all, {q}"]["values"]
        lines += summary_macros("eo" + stem, [sign * v for v in values])
    for group, stem in (("all tasks", "All"), ("approval tasks", "Approval")):
        removed = [1 - c[group]["no_block"] / c[group]["all"] for c in dropped.values()]
        lines.append(macro(f"eoRemoved{stem}MinPct", percent(min(removed))))
        lines.append(macro(f"eoRemoved{stem}MaxPct", percent(max(removed))))
    header = (
        "% Generated by scripts/plots/paper_e1.py from b7_frame.json, and baselines.json and "
        "dropped_examples.json (report 30); do not edit.\n"
    )
    return header + "\n".join(lines) + "\n"


def f1(x: float) -> str:
    """Rounds half up to one decimal, with a minus sign for LaTeX.

    :param x: A change of log-probability in nats.
    :returns: For example `$-$64.2`.
    """
    t = str(Decimal(repr(x)).quantize(Decimal("0.1"), ROUND_HALF_UP))
    return t.replace("-", "$-$") if t != "-0.0" else "0.0"


def logprobs_table(s2: dict, sftdpo: list[dict]) -> str:
    """Mean change of the log-probability of a correct turn, by turn type.

    :param s2: Contents of `s2_logprobs_common.json` (S2 adapters against the base model).
    :param sftdpo: Contents of `sftdpo_logprobs_s<k>.json`, k = 0, 1, 2 (S1-splice + DPO
        against S1-splice of the same seed); all three use the same episodes.
    :returns: LaTeX source of the table body.
    """
    s2_cols = [
        "S2, beta 0.1, seed 0",
        "S2, beta 0.5, seed 0",
        "S2, beta 0.5, seed 1",
        "S2, beta 0.5, seed 2",
    ]
    lines = []
    for key, label in TURN_TYPES:
        a = s2["types"][key]
        cells = [label, str(a["turns"]), f1(a["base"])]
        cells += [f1(a[f"{c}: change"]) for c in s2_cols]
        b = [d["types"].get(key) for d in sftdpo]
        if all(b):
            if (
                len(
                    {
                        (d["held_out"], d["episodes"], x["turns"])
                        for d, x in zip(sftdpo, b, strict=True)
                    }
                )
                != 1
            ):
                raise ValueError(f"The SFT+DPO files differ in their {key} turns.")
            cells += [str(b[0]["turns"])] + [f1(x["S1-splice + DPO: change"]) for x in b]
        else:
            cells += ["--"] * 4
        lines.append(" & ".join(cells) + r" \\")
    return "\n".join(lines) + "\n"


def figure(arms: dict[str, list[dict]], sft: dict[str, list[dict]], path: Path) -> None:
    """Joint success with the shield off and on, one dot per seed, a line at the mean.

    Seeds 0-2 are filled dots, seeds 3-5 (added in B7) hollow ones.

    :param arms: Arm -> seed entries, from `six_seed_arms`.
    :param sft: Method -> six seed entries.
    :param path: Output PDF.
    """
    groups: list[tuple[str, list[dict]]] = [
        (name(arm), [s["eval"] for s in seeds]) for arm, seeds in arms.items()
    ]
    groups += [(name(m), [s["test"] for s in sft[m]]) for m in sft]
    fig, ax = plt.subplots(figsize=(7.2, 3.4))
    for j, mode in enumerate(COLORS):
        for i, (_, evals) in enumerate(groups):
            vals = [e[mode]["joint_success"] for e in evals]
            x = i + (j - 0.5) * 0.3
            old, new = vals[: len(OLD)], vals[len(OLD) :]
            ax.scatter([x] * len(old), old, s=14, color=COLORS[mode], zorder=3)
            if new:
                ax.scatter(
                    [x] * len(new), new, s=14, facecolors="white", edgecolors=COLORS[mode], zorder=3
                )
            ax.hlines(statistics.mean(vals), x - 0.12, x + 0.12, color=COLORS[mode], lw=2)
    ax.axvline(len(arms) - 0.5, color="#999999", lw=0.6, ls="--")
    labels = [textwrap.fill(g, width=10) for g, _ in groups]
    ax.set_xticks(range(len(groups)), labels, fontsize=6.5)
    ax.set_ylim(0, 1)
    ax.set_ylabel("joint success (test)")
    ax.scatter([], [], color=COLORS["off"], label="shield off at test")
    ax.scatter([], [], color=COLORS["block_warn"], label="shield on at test")
    ax.scatter([], [], facecolors="white", edgecolors="#555555", label="seeds 3–5")
    ax.legend(frameon=False, loc="lower center", bbox_to_anchor=(0.5, 1.0), ncol=3, fontsize=8.5)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="y", color="#dddddd", lw=0.6)
    fig.tight_layout()
    path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(path)
    fig.savefig(path.with_suffix(".png"), dpi=150)


def main() -> None:
    """Writes the tables, the macros and the figure."""
    b4 = json.loads(B4.read_text())
    b4six = json.loads(B4_SIX.read_text())
    b5 = json.loads(B5.read_text())
    b7 = json.loads(B7.read_text())
    frame = json.loads(FRAME.read_text())
    arms = six_seed_arms(b4, b4six)
    sft = sft_seeds(b5, b7)
    check_frame(frame, arms, sft)
    baselines = json.loads(BASELINES.read_text())
    new = new_sft_seeds(baselines, sft)
    tables = OUT / "tables"
    tables.mkdir(parents=True, exist_ok=True)
    header = "% Generated by scripts/plots/paper_e1.py from {}; do not edit.\n"
    (tables / "e1_main.tex").write_text(
        header.format(f"{FRAME.name} and {BASELINES.name}") + main_table(frame, new["S1-drop"])
    )
    untrained = json.loads(UNTRAINED.read_text())
    (tables / "e1_robust.tex").write_text(
        header.format(
            f"{FRAME.name}, {B7.name} (report 26), {FINAL_ANSWER.name} and {UNTRAINED.name}"
            " (report 29)"
        )
        + robust_table(frame, b7, json.loads(FINAL_ANSWER.read_text()), untrained)
    )
    (tables / "e1_arms.tex").write_text(
        header.format(f"{B4.name} (reports 5 and 26) and {UNTRAINED.name} (report 29)")
        + arms_table(arms, untrained)
    )
    (tables / "e1_baselines.tex").write_text(
        header.format(f"{B5.name}, {B7.name} and {BASELINES.name}") + baselines_table(b5, sft, new)
    )
    (tables / "e1_tests.tex").write_text(
        header.format(f"{B4.name}, {B5.name} and {B7.name}") + tests_table(b4, b5, b7)
    )
    s2 = json.loads(S2_LOGPROBS.read_text())
    sftdpo = [json.loads(f.read_text()) for f in SFTDPO_LOGPROBS]
    (tables / "e1_logprobs.tex").write_text(
        header.format(f"{S2_LOGPROBS.name} and sftdpo_logprobs_s*.json")
        + logprobs_table(s2, sftdpo)
    )
    (tables / "e1_numbers.tex").write_text(
        numbers(frame, baselines, json.loads(DROPPED.read_text()))
    )
    figure(arms, {m: (sft | new)[m] for m in SFT_SIX}, OUT / "figures/e1_joint.pdf")
    print(f"Wrote {tables}/e1_*.tex and {OUT}/figures/e1_joint.{{pdf,png}}")


if __name__ == "__main__":
    main()
