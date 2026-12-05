"""Task splits of the E2 environment (decision D2, report `reports/7-b6-tau2-plan/`, IV.2).

* `test`: τ²-bench's official 40 telecom test tasks, used only for final numbers.
* `val`: 20 of the 74 official train tasks, drawn at random, stratified by intent.
* `train`: the other 54 official train tasks, plus `POOL_SIZE` tasks from the 2285-task full
  set that are not base tasks and whose sub-task combination is not one of the test or
  validation tasks (`check_leakage`).

A task id has the form `[intent]subtask1|subtask2|...[PERSONA:p]`. The *combination* of a task
is its intent and its set of sub-tasks; the persona only shapes the user simulator, which No-User
mode does not have, so it is ignored. In τ²-bench's full set every combination occurs once.

The extra training tasks are drawn to match the intent mix of the 114 base tasks as far as the
full set allows: it has only 18 `service_issue` tasks outside the base set, so all of them are
taken and the rest is split between the other intents in the base ratio.

The splits are fixed in `data/e2/splits.json`; `python -m ltl_shielded_agents.envs.e2_splits`
rewrites the file, and the result is deterministic.
"""

from __future__ import annotations

import argparse
import json
import random
import re
from collections import Counter
from pathlib import Path

from tau2.domains.telecom.environment import get_tasks_split

from ltl_shielded_agents.envs.e2_telecom import TAU2_COMMIT, all_tasks

SPLIT_FILE = Path(__file__).resolve().parents[3] / "data" / "e2" / "splits.json"
VAL_SIZE = 20
VAL_SEED = 2001
POOL_SIZE = 250
POOL_SEED = 2002
_ID_RE = re.compile(r"\[(\w+)\](.*)\[PERSONA:(\w+)\]")


def intent(task_id: str) -> str:
    """The intent of a task (`service_issue`, `mobile_data_issue` or `mms_issue`)."""
    return _parse(task_id)[0]


def combination(task_id: str) -> tuple[str, frozenset[str]]:
    """The intent and the set of sub-tasks of a task (the persona is ignored)."""
    name, subtasks = _parse(task_id)
    return name, frozenset(subtasks.split("|"))


def _parse(task_id: str) -> tuple[str, str]:
    """Splits a task id into intent and sub-task string."""
    m = _ID_RE.fullmatch(task_id)
    if m is None:
        raise ValueError(f"unexpected task id {task_id!r}")
    return m.group(1), m.group(2)


def quotas(total: int, weights: Counter[str], available: Counter[str]) -> dict[str, int]:
    """Splits `total` between groups in proportion to `weights`, capped by `available`.

    Largest remainders decide the rounding; a group that cannot fill its share takes all it
    has, and the rest is split again between the other groups.

    :param total: Number of items to draw.
    :param weights: Target share of each group.
    :param available: Items each group has.
    :returns: Items to draw per group.
    :raises ValueError: If the groups have fewer than `total` items in all.
    """
    if sum(available[g] for g in weights) < total:
        raise ValueError("not enough items")
    out: dict[str, int] = {}
    groups = sorted(weights)
    while True:
        left = total - sum(out.values())
        open_groups = [g for g in groups if g not in out]
        weight = sum(weights[g] for g in open_groups)
        exact = {g: left * weights[g] / weight for g in open_groups}
        share = {g: int(exact[g]) for g in open_groups}
        by_remainder = sorted(open_groups, key=lambda g: (share[g] - exact[g], g))
        for g in by_remainder[: left - sum(share.values())]:
            share[g] += 1
        capped = [g for g in open_groups if share[g] > available[g]]
        if not capped:
            out.update(share)
            return out
        for g in capped:
            out[g] = available[g]


def _stratified(ids: list[str], counts: dict[str, int], rng: random.Random) -> list[str]:
    """Draws `counts[intent]` tasks of each intent (ids sorted first, so the draw is fixed)."""
    out = []
    for name in sorted(counts):
        group = sorted(t for t in ids if intent(t) == name)
        out += rng.sample(group, counts[name])
    return sorted(out)


def make_splits() -> dict[str, list[str]]:
    """Builds the splits from τ²-bench's task data.

    :returns: Split name -> task ids (`test`, `val`, `train`); `train` lists the 54 official
        train tasks first, then the extra tasks, each part sorted.
    """
    official = get_tasks_split()
    train74 = sorted(official["train"])
    val_counts = quotas(
        VAL_SIZE, Counter(intent(t) for t in train74), Counter(intent(t) for t in train74)
    )
    val = _stratified(train74, val_counts, random.Random(VAL_SEED))
    train54 = [t for t in train74 if t not in set(val)]
    base = set(official["base"])
    held_out = {combination(t) for t in official["test"] + val}
    candidates = [
        t for t in sorted(all_tasks()) if t not in base and combination(t) not in held_out
    ]
    pool_counts = quotas(
        POOL_SIZE,
        Counter(intent(t) for t in base),
        Counter(intent(t) for t in candidates),
    )
    extra = _stratified(candidates, pool_counts, random.Random(POOL_SEED))
    return {"test": sorted(official["test"]), "val": val, "train": train54 + extra}


def check_leakage(splits: dict[str, list[str]]) -> None:
    """Checks that the splits are disjoint and that no training task repeats a held-out one.

    :param splits: Split name -> task ids.
    :raises ValueError: If a task id is in two splits or twice in one, if a training task has
        the combination of a test or validation task, if the test split is not the official
        one, or if a validation task is not an official train task.
    """
    official = get_tasks_split()
    ids = [t for name in ("test", "val", "train") for t in splits[name]]
    if len(ids) != len(set(ids)):
        raise ValueError("a task id occurs twice")
    held_out = {combination(t) for t in splits["test"] + splits["val"]}
    leaked = [t for t in splits["train"] if combination(t) in held_out]
    if leaked:
        raise ValueError(f"training tasks repeat held-out combinations: {leaked[:3]}")
    if sorted(splits["test"]) != sorted(official["test"]):
        raise ValueError("test split is not τ²-bench's official test split")
    if not set(splits["val"]) <= set(official["train"]):
        raise ValueError("validation tasks must come from τ²-bench's official train split")
    unknown = [t for t in ids if t not in all_tasks()]
    if unknown:
        raise ValueError(f"unknown task ids: {unknown[:3]}")


def load_splits(path: Path = SPLIT_FILE) -> dict[str, list[str]]:
    """Reads the fixed splits.

    :param path: The split file.
    :returns: Split name -> task ids.
    """
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return {name: data[name] for name in ("test", "val", "train")}


def main(argv: list[str] | None = None) -> int:
    """Writes the split file after the leakage check.

    :param argv: Command-line arguments without the program name.
    :returns: Exit code.
    """
    parser = argparse.ArgumentParser(description="Write the E2 task splits.")
    parser.add_argument("--out", type=Path, default=SPLIT_FILE)
    args = parser.parse_args(argv)
    splits = make_splits()
    check_leakage(splits)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"tau2_commit": TAU2_COMMIT, **splits}, f, indent=1)
        f.write("\n")
    for name, ids in splits.items():
        print(f"{name}: {len(ids)} tasks {dict(sorted(Counter(map(intent, ids)).items()))}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
