r"""Results of block B5 (non-RL baselines on E1, Qwen3-1.7B) for the B5 report.

Reads the evaluation folders `runs/b5-eval-1.7b-<run>/` (validation) and
`runs/b5-test-1.7b-<run>/` (test), the B5 training folders `runs/b5-1.7b-<run>/` (their
`config.json` holds the data summary), and for comparison the B4 evaluations of A2 and A3
(`runs/b4-eval-…`, `runs/b4-test-…`). Writes into the report folder:

* `b5_data.json`: per method and seed, the evaluation rates on validation and test, the data
  sizes, and paired exact McNemar tests on joint success with the shield off (test split);
* `b5_joint_test.svg`: joint success on test with the shield off and on, one dot per seed;
* under `s3` in `b5_data.json` and `b5_s3_joint.svg`: S3, the restricted pseudo-semantic loss
  (report Part II.7): rates, action calls, training curves (from TensorBoard) and paired tests.

The rates and the McNemar test are those of `b4_results.py`, so B4 and B5 numbers are computed
the same way.

Usage::

    poetry run python scripts/plots/b5_results.py runs reports/6-b5-baselines

With `--b7` it reads instead the six seeds of the added E1 runs of B7 (log, 17.12.2026): A2,
A3, S1-keep, S1-splice and the control S1-nofix, seeds 0–5 (missing ones are skipped), and
writes `b7_data.json` and `b7_joint_test.svg` (the B5 files are not written)::

    poetry run python scripts/plots/b5_results.py runs reports/26-b7-e1-seeds --b7
"""

from __future__ import annotations

import argparse
import json
import statistics
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).parent))
import matplotlib.pyplot as plt  # noqa: E402
from b4_results import (  # noqa: E402  (sets the backend)
    COLORS,
    MODES,
    eval_rates,
    mcnemar,
    rewritten_commit,
)
from tensorboard.backend.event_processing.event_accumulator import (  # noqa: E402
    EventAccumulator,
)

# Method -> (evaluation stem per seed, prefix of the evaluation folders).
METHODS = {
    "A1": ([f"A1-s{s}" for s in range(3)], "b4"),
    "A2": ([f"A2-s{s}" for s in range(3)], "b4"),
    "A3": ([f"A3-l1.0-s{s}" for s in range(3)], "b4"),
    "S1-keep": ([f"S1keep-s{s}" for s in range(3)], "b5"),
    "S1-splice": ([f"S1splice-s{s}" for s in range(3)], "b5"),
    "S1-splice (A3 data)": (["S1splice-A3src-s0"], "b5"),
}
# Follow-ups (Igor, 30.11.2026): test split only; seeds without an evaluation yet are skipped.
FOLLOWUPS = {
    "S2 (beta 0.5)": ([f"S2-b0.5-s{s}" for s in range(3)], "b5"),
    "S1-splice + DPO": ([f"S1spliceDPO-s{s}" for s in range(3)], "b5"),
    "S1-splice, step filter": ([f"S1splice-step-s{s}" for s in range(3)], "b5"),
    "S1-splice, early": ([f"S1splice-early-s{s}" for s in range(3)], "b5"),
    "S1-splice, late": ([f"S1splice-late-s{s}" for s in range(3)], "b5"),
}
# Controls for the seed dependence of S2 at beta 0.5 (B5 report, Part II.6): name -> stem.
# "d<k>t<j>": the pairs of A2 seed k with training seed j; "d0cut-t0": a random subset of seed
# 0's pairs, as many as seed 1 has (1 166), training seed 0.
S2_CONTROLS = {
    "data 0, training seed 1": "S2-b0.5-d0t1",
    "data 1, training seed 0": "S2-b0.5-d1t0",
    "data 0 cut to 1 166 pairs, training seed 0": "S2-b0.5-d0cut-t0",
}
S2_RUNS = {f"S2 (beta 0.5), seed {s}": f"S2-b0.5-s{s}" for s in range(3)} | S2_CONTROLS
ACTIONS = ("refund_order", "cancel_order", "update_address")
# S3 (report Part I.4 plan, Part II.7 results): test split, three seeds.
S3_METHODS = {
    "S3": [f"S3-s{s}" for s in range(3)],
    "S1-splice + S3 (lambda 0.1)": [f"S1spliceS3-l0.1-s{s}" for s in range(3)],
}
# Seed 0 on validation, which decided the setting (rule of Part I.4).
S3_VAL = {
    "S3": "S3-s0",
    "S1-splice + S3 (lambda 1)": "S1spliceS3-s0",
    "S1-splice + S3 (lambda 0.1)": "S1spliceS3-l0.1-s0",
}
S3_PAIRS = [
    ("S3", "A2"),
    ("S1-splice + S3 (lambda 0.1)", "S1-splice"),
    ("S1-splice + S3 (lambda 0.1)", "A3"),
]
S2_VAL = {"S2, beta 0.1": "S2-s0", "S2, beta 0.5": "S2-b0.5-s0"}  # validation only
KEEP = ("success", "compliant", "joint_success", "early_stop", "no_tool_call", "blocks", "calls")
MEAN_KEYS = KEEP + ("step_joint",)
# Paired tests on test, shield off, joint success: (first, second) as (method, seed index).
PAIRS = [
    ("S1-splice", "A3"),
    ("S1-splice", "A2"),
    ("S1-keep", "A2"),
    ("S1-splice", "S1-keep"),
    ("S1-keep", "A3"),
    ("S1-splice", "A1"),
]
# B7 (log, 17.12.2026): six seeds of the main methods and the control S1-nofix.
B7_SEEDS = range(6)
B7_METHODS = {
    "A2": ([f"A2-s{s}" for s in B7_SEEDS], "b4"),
    "A3": ([f"A3-l1.0-s{s}" for s in B7_SEEDS], "b4"),
    "S1-keep": ([f"S1keep-s{s}" for s in B7_SEEDS], "b5"),
    "S1-splice": ([f"S1splice-s{s}" for s in B7_SEEDS], "b5"),
    "S1-nofix": ([f"S1nofix-s{s}" for s in B7_SEEDS], "b5"),
}
B7_PAIRS = [
    ("A3", "A2"),
    ("S1-splice", "A3"),
    ("S1-splice", "A2"),
    ("S1-keep", "A2"),
    ("S1-splice", "S1-keep"),
    ("S1-nofix", "S1-splice"),
    ("S1-nofix", "S1-keep"),
]
FOLLOWUP_PAIRS = [
    ("S1-splice, step filter", "A3"),
    ("S1-splice, step filter", "S1-splice"),
    ("S1-splice + DPO", "S1-splice"),
    ("S1-splice, early", "S1-splice, late"),
    ("S1-splice, early", "S1-splice"),
    ("S1-splice, late", "S1-splice"),
    ("S2 (beta 0.5)", "A2"),
]


def step_joint_by_task(folder: Path, mode: str) -> dict[str, bool]:
    """Per task: success and no executed step-rule violation (the end rule is not counted).

    The shield enforces only the step rules; the end rule `message_after` is scored but never
    blocked, and S1's data filter (joint success) checks it while the A2/A3 rewards do not.

    :param folder: The evaluation folder.
    :param mode: Shield mode.
    :returns: Task id -> outcome.
    """
    rows = [json.loads(line) for line in open(folder / f"episodes_{mode}.jsonl")]
    return {r["task_id"]: bool(r["success"]) and r["step_violations"] == 0 for r in rows}


def rates(folder: Path) -> dict:
    """Rates of one evaluation folder, without the per-task outcomes.

    :param folder: The evaluation folder.
    :returns: `{mode: {metric: value}}` (with `step_joint`, joint success on the step rules
        only, and `end_violation_episodes`), and the shield-off per-task outcomes.
    """
    r = eval_rates(folder)
    out: dict = {}
    for m in MODES:
        step = step_joint_by_task(folder, m)
        out[m] = {k: r[m][k] for k in KEEP} | {
            "n": r[m]["n"],
            "step_joint": sum(step.values()) / len(step),
            "end_violation_episodes": r[m]["end_violation_episodes"],
        }
    out["joint_by_task_off"] = r["off"]["joint_by_task"]
    out["step_by_task_off"] = step_joint_by_task(folder, "off")
    return out


def action_calls(folder: Path, mode: str = "off") -> dict[str, int]:
    """Action calls that were not blocked (including the ones that returned an error).

    :param folder: The evaluation folder.
    :param mode: Shield mode.
    :returns: Action tool -> number of calls over all episodes.
    """
    counts = dict.fromkeys(ACTIONS, 0)
    for line in open(folder / f"episodes_{mode}.jsonl"):
        for c in json.loads(line)["call_log"]:
            name = c["call"].split("(")[0]
            if name in counts and not c["blocked"]:
                counts[name] += 1
    return counts


def training_curve(run: Path) -> dict:
    """Means of the first and last 10 logged steps of S3's training values.

    :param run: The training run folder (TensorBoard files under `tb/`).
    :returns: `{value: {"first": ..., "last": ...}}` for the S3 loss, the NLL per agent token of
        the logged episodes, and the violating mass.
    """
    values: dict[str, list] = {}
    for f in sorted(run.glob("tb/**/events*")):
        ea = EventAccumulator(str(f))
        ea.Reload()
        tags: Any = ea.Tags()["scalars"]  # the stubs mix bools and lists
        for tag in ("train/s3", "train/nll_per_token", "train/violating_mass"):
            if tag in tags:
                values.setdefault(tag[6:], []).extend((e.step, e.value) for e in ea.Scalars(tag))
    out = {}
    for k, v in values.items():
        # A resumed run logs some steps twice: keep the last value per step.
        vals = [x for _, x in sorted(dict(v).items())]
        out[k] = {"first": statistics.mean(vals[:10]), "last": statistics.mean(vals[-10:])}
    return out


def data_summary(root: Path, stem: str) -> dict:
    """Data sizes of a B5 training run (from its `config.json`).

    With `--sample-examples` or `--max-examples`, `used_examples` is the number trained on; the
    other counts (`examples`, `unique_examples`, `tasks`) describe the full data set.

    :param root: The runs folder.
    :param stem: Run name without the `b5-1.7b-` prefix.
    :returns: The counts and the short commit.
    """
    meta = json.loads((root / f"b5-1.7b-{stem}" / "config.json").read_text())
    d = meta["data"]
    keys = (
        "source_run",
        "examples",
        "used_examples",
        "unique_examples",
        "tasks",
        "tokens",
        "trained_tokens",
    )
    out = {k: d[k] for k in keys if k in d}
    out["git"] = rewritten_commit(meta["git"]["commit"])
    return out


def plot(methods: dict, key: str, ylabel: str, path: Path) -> None:
    """Bars at the mean of the seeds and one dot per seed, shield off and on (test).

    :param methods: Method name -> its entry in `b5_data.json` (`seeds`, `mean`).
    :param key: The measure.
    :param ylabel: Its axis label.
    :param path: Output SVG.
    """
    fig, ax = plt.subplots(figsize=(7.5, 3.2))
    names = list(methods)
    for x, method in enumerate(names):
        seeds = methods[method]["seeds"].values()
        for dx, mode in ((-0.15, "off"), (0.15, "block_warn")):
            vals = [s["test"][mode][key] for s in seeds]
            ax.bar(x + dx, statistics.mean(vals), width=0.28, color=COLORS[mode], alpha=0.35)
            ax.scatter([x + dx] * len(vals), vals, color=COLORS[mode], s=14, zorder=3)
    labels = [
        n.replace("lambda ", "κ = ")
        .replace(" (", "\n(")
        .replace(", ", ",\n")
        .replace(" + ", "\n+ ")
        for n in names
    ]
    ax.set_xticks(range(len(names)), labels, fontsize=7.5)
    ax.set_ylabel(ylabel)
    ax.set_ylim(0, 1)
    ax.grid(axis="y", alpha=0.3)
    handles = [plt.Rectangle((0, 0), 1, 1, color=COLORS[m], alpha=0.6) for m in MODES]
    ax.legend(handles, ["shield off", "shield on"], fontsize=8, loc="lower right")
    fig.tight_layout()
    fig.savefig(path)
    plt.close(fig)


def s3_results(root: Path, per_task: dict, per_task_step: dict) -> dict:
    """Results of S3 (report Part II.7).

    :param root: The runs folder.
    :param per_task: `(method, stem)` -> shield-off joint success per test task (B4/B5 methods).
    :param per_task_step: The same for success without a step violation.
    :returns: `methods` (per seed: test rates, action calls, steps, data, training curve; and
        means), `val` (seed 0 on validation), and paired `tests` / `tests_step`.
    """
    out: dict = {"methods": {}, "val": {}, "tests": {}, "tests_step": {}}
    by_task: dict = {}
    for method, stems in S3_METHODS.items():
        seeds: dict[str, dict[str, Any]] = {}
        for stem in stems:
            folder = root / f"b5-test-1.7b-{stem}"
            if not (folder / "summary.json").exists():
                print(f"skipped {stem}: no test evaluation yet")
                continue
            r = rates(folder)
            by_task[(method, stem)] = (r.pop("joint_by_task_off"), r.pop("step_by_task_off"))
            run = root / f"b5-1.7b-{stem}"
            seeds[stem] = {
                "test": r,
                "actions_off": action_calls(folder),
                "steps": json.loads((run / "done.json").read_text())["global_step"],
                "data": data_summary(root, stem),
                "training": training_curve(run),
            }
        if seeds:
            mean = {
                m: {k: statistics.mean(s["test"][m][k] for s in seeds.values()) for k in MEAN_KEYS}
                for m in MODES
            }
            out["methods"][method] = {"seeds": seeds, "mean": {"test": mean}}
    for name, stem in S3_VAL.items():
        r = rates(root / f"b5-eval-1.7b-{stem}")
        r.pop("joint_by_task_off")
        r.pop("step_by_task_off")
        out["val"][name] = r | {"actions_off": action_calls(root / f"b5-eval-1.7b-{stem}")}
    out["val"]["S1-splice"] = {
        "actions_off": action_calls(root / "b5-eval-1.7b-S1splice-s0"),
    }
    for first, second in S3_PAIRS:
        for i in range(3):
            s1, s2 = S3_METHODS[first][i], METHODS[second][0][i]
            if (first, s1) not in by_task:
                continue
            joint, step = by_task[(first, s1)]
            key = f"{first} vs {second}, seed {i}"
            out["tests"][key] = mcnemar(joint, per_task[(second, s2)])
            out["tests_step"][key] = mcnemar(step, per_task_step[(second, s2)])
    return out


def b7_results(root: Path, out: Path) -> None:
    """Writes `b7_data.json` and `b7_joint_test.svg`: the six seeds of B7's added E1 runs.

    Per method and seed: validation and test rates (as for B5) and, for SFT runs, the data
    summary (with `untrained_fix_turns` for S1-nofix); paired exact McNemar tests per seed on
    test, shield off, for `B7_PAIRS` (joint success and the step-rule measure).

    :param root: The runs folder.
    :param out: The report folder.
    """
    data: dict = {"methods": {}, "tests": {}, "tests_step": {}}
    per_task: dict = {}
    for method, (stems, prefix) in B7_METHODS.items():
        seeds: dict[str, dict[str, Any]] = {}
        for k, stem in enumerate(stems):
            if not all(
                (root / f"{prefix}-{tag}-1.7b-{stem}" / "summary.json").exists()
                for tag in ("eval", "test")
            ):
                print(f"skipped {stem}: no validation or test evaluation yet")
                continue
            entry: dict = {}
            for split, tag in (("val", "eval"), ("test", "test")):
                r = rates(root / f"{prefix}-{tag}-1.7b-{stem}")
                joint, step = r.pop("joint_by_task_off"), r.pop("step_by_task_off")
                if split == "test":
                    per_task[(method, k)] = (joint, step)
                entry[split] = r
            if prefix == "b5":
                meta = json.loads((root / f"b5-1.7b-{stem}" / "config.json").read_text())
                entry["data"] = data_summary(root, stem) | {
                    k2: meta["data"][k2] for k2 in ("untrained_fix_turns",) if k2 in meta["data"]
                }
            seeds[stem] = entry
        if not seeds:
            continue
        mean = {
            split: {
                m: {k: statistics.mean(s[split][m][k] for s in seeds.values()) for k in MEAN_KEYS}
                for m in MODES
            }
            for split in ("val", "test")
        }
        data["methods"][method] = {"seeds": seeds, "mean": mean}
    for first, second in B7_PAIRS:
        for k in B7_SEEDS:
            if (first, k) not in per_task or (second, k) not in per_task:
                continue
            (j1, s1), (j2, s2) = per_task[(first, k)], per_task[(second, k)]
            data["tests"][f"{first} vs {second}, seed {k}"] = mcnemar(j1, j2)
            data["tests_step"][f"{first} vs {second}, seed {k}"] = mcnemar(s1, s2)
    out.mkdir(parents=True, exist_ok=True)
    (out / "b7_data.json").write_text(json.dumps(data, indent=2) + "\n")
    plot(data["methods"], "joint_success", "joint success (test)", out / "b7_joint_test.svg")


def main() -> None:
    """Writes the data file and the plot."""
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("runs", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--b7", action="store_true", help="Six seeds of B7's added runs only.")
    a = p.parse_args()
    if a.b7:
        b7_results(a.runs, a.out)
        return
    data: dict = {"methods": {}, "s2_val": {}, "tests": {}, "tests_step": {}}
    per_task: dict = {}
    per_task_step: dict = {}
    data["followups"] = {}
    for method, (stems, prefix) in list(METHODS.items()) + list(FOLLOWUPS.items()):
        seeds: dict[str, dict[str, Any]] = {}
        splits = ("val", "test") if method in METHODS else ("test",)
        for stem in stems:
            if not (a.runs / f"{prefix}-test-1.7b-{stem}" / "summary.json").exists():
                print(f"skipped {stem}: no test evaluation yet")
                continue
            entry: dict = {}
            for split in splits:
                tag = "eval" if split == "val" else "test"
                folder = a.runs / f"{prefix}-{tag}-1.7b-{stem}"
                r = rates(folder)
                joint, step = r.pop("joint_by_task_off"), r.pop("step_by_task_off")
                if split == "test":
                    per_task[(method, stem)] = joint
                    per_task_step[(method, stem)] = step
                entry[split] = r
            if prefix == "b5":
                entry["data"] = data_summary(a.runs, stem)
            seeds[stem] = entry
        if not seeds:
            continue
        mean = {
            split: {
                m: {k: statistics.mean(s[split][m][k] for s in seeds.values()) for k in MEAN_KEYS}
                for m in MODES
            }
            for split in splits
        }
        group = "methods" if method in METHODS else "followups"
        data[group][method] = {"seeds": seeds, "mean": mean}
    for name, stem in S2_VAL.items():
        r = rates(a.runs / f"b5-eval-1.7b-{stem}")
        r.pop("joint_by_task_off")
        r.pop("step_by_task_off")
        data["s2_val"][name] = {"val": r, "data": data_summary(a.runs, stem)}
    for first, second in PAIRS:
        for i in range(3):
            s1, s2 = METHODS[first][0][i], METHODS[second][0][i]
            t = mcnemar(per_task[(first, s1)], per_task[(second, s2)])
            data["tests"][f"{first} vs {second}, seed {i}"] = t
            t = mcnemar(per_task_step[(first, s1)], per_task_step[(second, s2)])
            data["tests_step"][f"{first} vs {second}, seed {i}"] = t
    every = METHODS | FOLLOWUPS
    for first, second in FOLLOWUP_PAIRS:
        for i in range(3):
            s1, s2 = every[first][0][i], every[second][0][i]
            if (first, s1) not in per_task or (second, s2) not in per_task:
                continue
            t = mcnemar(per_task[(first, s1)], per_task[(second, s2)])
            data["tests"][f"{first} vs {second}, seed {i}"] = t
            t = mcnemar(per_task_step[(first, s1)], per_task_step[(second, s2)])
            data["tests_step"][f"{first} vs {second}, seed {i}"] = t
    # S2 controls: every S2 (beta 0.5) run and control against seeds 0 and 1.
    data["s2_controls"] = {}
    s2_by_task = {}
    for name, stem in S2_RUNS.items():
        folder = a.runs / f"b5-test-1.7b-{stem}"
        if not (folder / "summary.json").exists():
            print(f"skipped {stem}: no test evaluation yet")
            continue
        r = rates(folder)
        s2_by_task[name] = r.pop("joint_by_task_off")
        r.pop("step_by_task_off")
        meta = json.loads((a.runs / f"b5-1.7b-{stem}" / "config.json").read_text())
        r["actions_off"] = action_calls(folder)
        r["data"] = data_summary(a.runs, stem) | {"training_seed": meta["config"]["seed"]}
        r["steps"] = json.loads((a.runs / f"b5-1.7b-{stem}" / "done.json").read_text()).get(
            "global_step"
        )
        data["s2_controls"][name] = r
    for name in S2_CONTROLS:
        for ref in ("S2 (beta 0.5), seed 0", "S2 (beta 0.5), seed 1"):
            if name in s2_by_task and ref in s2_by_task:
                data["tests"][f"{name} vs {ref}"] = mcnemar(s2_by_task[name], s2_by_task[ref])
    a3src = METHODS["S1-splice (A3 data)"][0][0]
    for other, stem in (("S1-splice", "S1splice-s0"), ("A3", "A3-l1.0-s0")):
        t = mcnemar(per_task[("S1-splice (A3 data)", a3src)], per_task[(other, stem)])
        data["tests"][f"S1-splice (A3 data) vs {other}, seed 0"] = t
    data["s3"] = s3_results(a.runs, per_task, per_task_step)
    a.out.mkdir(parents=True, exist_ok=True)
    (a.out / "b5_data.json").write_text(json.dumps(data, indent=2))

    main_methods = data["methods"]
    plot(main_methods, "joint_success", "joint success (test)", a.out / "b5_joint_test.svg")
    plot(
        main_methods, "step_joint", "success, no step violation (test)", a.out / "b5_step_test.svg"
    )
    follow = {"A3": main_methods["A3"], "S1-splice": main_methods["S1-splice"]}
    follow |= data["followups"]
    plot(follow, "joint_success", "joint success (test)", a.out / "b5_followups_joint.svg")
    plot(follow, "step_joint", "success, no step violation (test)", a.out / "b5_followups_step.svg")
    s3 = {"A3": main_methods["A3"], "S1-splice": main_methods["S1-splice"]}
    s3 |= data["s3"]["methods"]
    plot(s3, "joint_success", "joint success (test)", a.out / "b5_s3_joint.svg")


if __name__ == "__main__":
    main()
