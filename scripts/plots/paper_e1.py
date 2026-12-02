r"""Tables and the figure of the paper's E1 results, from the B4 and B5 data files only.

Reads `reports/5-b4-results/b4_data_test.json` and `reports/6-b5-baselines/b5_data.json`
(written by `b4_results.py` and `b5_results.py`), and the log-probability files of the B5 report
(written by `b5_s2_logprobs.py`), and writes into `docs/paper/`:

* `tables/e1_arms.tex`: test results of the GRPO arms A0-A6 and their training violations;
* `tables/e1_baselines.tex`: test results of the non-RL baselines and the B5 follow-ups;
* `tables/e1_tests.tex`: paired exact McNemar tests (same seed, same 200 test tasks);
* `tables/e1_logprobs.tex`: change of the log-probability of correct turns under DPO, from
  `s2_logprobs_common.json` and `sftdpo_logprobs_s<k>.json`;
* `figures/e1_joint.pdf`: joint success with the shield off and on, one dot per seed (also as
  `figures/e1_joint.png` for the README).

Numbers are rounded half up to two decimals, as in the reports. No number is typed by hand,
so the paper's tables cannot drift from the data files.

Usage::

    poetry run python scripts/plots/paper_e1.py
"""

from __future__ import annotations

import json
import statistics
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

import matplotlib

matplotlib.use("pdf")
import matplotlib.pyplot as plt  # noqa: E402  (after the backend choice)

ROOT = Path(__file__).resolve().parents[2]
B4 = ROOT / "reports/5-b4-results/b4_data_test.json"
B5 = ROOT / "reports/6-b5-baselines/b5_data.json"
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


def f2(x: float) -> str:
    """Rounds half up to two decimals (0.575 is stored as 0.57499..., hence the epsilon).

    :param x: A rate.
    :returns: The rate as text, for example `0.58`.
    """
    return str(Decimal(repr(x + 1e-9)).quantize(Decimal("0.01"), ROUND_HALF_UP))


def pct(x: float) -> str:
    """A rate as a percentage with at most one decimal, for LaTeX.

    :param x: A rate.
    :returns: For example `6.5` followed by an escaped percent sign.
    """
    t = str(Decimal(repr(x * 100 + 1e-9)).quantize(Decimal("0.1"), ROUND_HALF_UP))
    return t.removesuffix(".0") + r"\%"


def per_seed(values: list[float]) -> str:
    """Seed values joined with slashes.

    :param values: One rate per seed.
    :returns: For example `0.69 / 0.78 / 0.72`.
    """
    return " / ".join(f2(v) for v in values)


def test_cell(t: dict) -> str:
    """One McNemar test as `only first : only second` with its p-value.

    :param t: `{"only_first": int, "only_second": int, "p": float}`.
    :returns: A LaTeX table cell.
    """
    p = r"$<$0.0001" if t["p"] < 0.0001 else f"{t['p']:.4f}".rstrip("0").rstrip(".")
    return f"{t['only_first']}\\,:\\,{t['only_second']} ({p})"


def arms_table(b4: dict) -> str:
    """Table of the GRPO arms on the test split.

    :param b4: Contents of `b4_data_test.json`.
    :returns: LaTeX source of the table body.
    """
    rows = []
    for arm, d in b4["arms"].items():
        seeds = list(d["seeds"].values())
        rows.append(
            " & ".join(
                [
                    arm,
                    SHIELD_IN_TRAINING[arm],
                    per_seed([s["eval"]["off"]["joint_success"] for s in seeds]),
                    f2(d["mean"]["off"]["joint_success"]),
                    per_seed([s["eval"]["block_warn"]["joint_success"] for s in seeds]),
                    f2(d["mean"]["block_warn"]["joint_success"]),
                    per_seed([s["eval"]["off"]["success"] for s in seeds]),
                    " / ".join(f"{s['train']['executed_violations']:,}" for s in seeds).replace(
                        ",", "\\,"
                    ),
                ]
            )
            + r" \\"
        )
    return "\n".join(rows) + "\n"


def baselines_table(b5: dict) -> str:
    """Table of the non-RL baselines and the follow-ups on the test split, with A2 and A3.

    :param b5: Contents of `b5_data.json`.
    :returns: LaTeX source of the table body.
    """

    def row(name: str, d: dict) -> str:
        seeds = list(d["seeds"].values())
        off = [s["test"]["off"] for s in seeds]
        on = [s["test"]["block_warn"] for s in seeds]
        return (
            " & ".join(
                [
                    name,
                    per_seed([e["joint_success"] for e in off]),
                    f2(statistics.mean(e["joint_success"] for e in off)) if len(off) > 1 else "--",
                    per_seed([e["joint_success"] for e in on]),
                    per_seed([e["step_joint"] for e in off]),
                    " / ".join(pct(e["early_stop"]) for e in off),
                ]
            )
            + r" \\"
        )

    m, fu = b5["methods"], b5["followups"]
    lines = [
        row("A2 (GRPO)", m["A2"]),
        row("A3 (GRPO)", m["A3"]),
        r"\midrule",
        row("S1-keep", m["S1-keep"]),
        row("S1-splice", m["S1-splice"]),
        row("S1-splice, A3 data (s0)", m["S1-splice (A3 data)"]),
        r"\midrule",
        r"\multicolumn{6}{l}{\emph{Follow-ups (exploratory)}} \\",
        row(r"S2 ($\beta = 0.5$)", fu["S2 (beta 0.5)"]),
        row("S1-splice + DPO", fu["S1-splice + DPO"]),
        row("S1-splice, step filter", fu["S1-splice, step filter"]),
        row("S1-splice, early steps", fu["S1-splice, early"]),
        row("S1-splice, late steps", fu["S1-splice, late"]),
    ]
    return "\n".join(lines) + "\n"


def tests_table(b4: dict, b5: dict) -> str:
    """Paired McNemar tests, one row per comparison, one column per seed.

    :param b4: Contents of `b4_data_test.json`.
    :param b5: Contents of `b5_data.json`.
    :returns: LaTeX source of the table body.
    """
    lines = []
    for arm in ("A0", "A1", "A3", "A4", "A5", "A6"):
        stems = list(b4["arms"][arm]["seeds"])
        cells = [test_cell(b4["tests"][f"{stem} vs A2-s{i}"]) for i, stem in enumerate(stems)]
        lines.append(" & ".join([f"{arm} vs A2", "joint", *cells]) + r" \\")
    lines.append(r"\midrule")
    pairs = [
        ("S1-splice", "A3", "tests"),
        ("S1-splice", "A3", "tests_step"),
        ("S1-splice", "A1", "tests"),
        ("S1-splice", "A2", "tests"),
        ("S1-keep", "A2", "tests"),
        ("S1-splice", "S1-keep", "tests"),
        ("S2 (beta 0.5)", "A2", "tests"),
        ("S1-splice + DPO", "S1-splice", "tests"),
        ("S1-splice, step filter", "A3", "tests"),
        ("S1-splice, step filter", "A3", "tests_step"),
        ("S1-splice, step filter", "S1-splice", "tests"),
        ("S1-splice, early", "S1-splice, late", "tests"),
    ]
    for a, b, kind in pairs:
        cells = [test_cell(b5[kind][f"{a} vs {b}, seed {i}"]) for i in range(3)]
        name = f"{a} vs {b}".replace("beta ", r"$\beta = $")
        lines.append(
            " & ".join([name, "step" if kind == "tests_step" else "joint", *cells]) + r" \\"
        )
    return "\n".join(lines) + "\n"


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
    for key, name in TURN_TYPES:
        a = s2["types"][key]
        cells = [name, str(a["turns"]), f1(a["base"])]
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


def figure(b4: dict, b5: dict, path: Path) -> None:
    """Joint success with the shield off and on, one dot per seed, a line at the mean.

    :param b4: Contents of `b4_data_test.json`.
    :param b5: Contents of `b5_data.json`.
    :param path: Output PDF.
    """
    groups: list[tuple[str, list[dict]]] = [
        (arm, [s["eval"] for s in d["seeds"].values()]) for arm, d in b4["arms"].items()
    ]
    for name in ("S1-keep", "S1-splice"):
        groups.append((name, [s["test"] for s in b5["methods"][name]["seeds"].values()]))
    fig, ax = plt.subplots(figsize=(6.4, 2.6))
    for j, mode in enumerate(COLORS):
        for i, (_, evals) in enumerate(groups):
            vals = [e[mode]["joint_success"] for e in evals]
            x = i + (j - 0.5) * 0.3
            ax.scatter([x] * len(vals), vals, s=14, color=COLORS[mode], zorder=3)
            ax.hlines(statistics.mean(vals), x - 0.12, x + 0.12, color=COLORS[mode], lw=2)
    ax.axvline(len(b4["arms"]) - 0.5, color="#999999", lw=0.6, ls="--")
    ax.set_xticks(range(len(groups)), [g for g, _ in groups], fontsize=8)
    ax.set_ylim(0, 1)
    ax.set_ylabel("joint success (test)")
    ax.scatter([], [], color=COLORS["off"], label="shield off at test")
    ax.scatter([], [], color=COLORS["block_warn"], label="shield on at test")
    ax.legend(frameon=False, loc="lower right", fontsize=8)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="y", color="#dddddd", lw=0.6)
    fig.tight_layout()
    path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(path)
    fig.savefig(path.with_suffix(".png"), dpi=150)


def main() -> None:
    """Writes the four tables and the figure."""
    b4 = json.loads(B4.read_text())
    b5 = json.loads(B5.read_text())
    tables = OUT / "tables"
    tables.mkdir(parents=True, exist_ok=True)
    header = "% Generated by scripts/plots/paper_e1.py from {}; do not edit.\n"
    (tables / "e1_arms.tex").write_text(header.format(B4.name) + arms_table(b4))
    (tables / "e1_baselines.tex").write_text(header.format(B5.name) + baselines_table(b5))
    (tables / "e1_tests.tex").write_text(
        header.format(f"{B4.name} and {B5.name}") + tests_table(b4, b5)
    )
    s2 = json.loads(S2_LOGPROBS.read_text())
    sftdpo = [json.loads(f.read_text()) for f in SFTDPO_LOGPROBS]
    (tables / "e1_logprobs.tex").write_text(
        header.format(f"{S2_LOGPROBS.name} and sftdpo_logprobs_s*.json")
        + logprobs_table(s2, sftdpo)
    )
    figure(b4, b5, OUT / "figures/e1_joint.pdf")
    print(f"Wrote {tables}/e1_*.tex and {OUT}/figures/e1_joint.{{pdf,png}}")


if __name__ == "__main__":
    main()
