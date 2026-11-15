"""Compares the training episodes of two runs step by step (resume test, remote gate item 3).

A run that was killed and resumed from a checkpoint should give the same episodes as an
uninterrupted run with the same configuration, if the checkpoint restores the step counter,
the LoRA weights, the optimizer state and the RNG state. The script compares, for each step
present in both runs, the episode records (task, reward, scores, end reason) and the full
rollout texts.
Episodes of steps that the killed run did twice (after its last checkpoint) are taken from
the resumed attempt, which is the last one in the files. Usage::

    poetry run python scripts/compare_runs.py runs/b2-smoke-a0-ref runs/b2-smoke-a0-kill
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

HEADER = re.compile(r"^===== step (\d+) \| ")


def episodes_by_step(run: Path) -> dict[int, list[dict]]:
    """Episode records per step; a step logged twice keeps its last attempt.

    The `attempt` field (0 fresh, k for the k-th resume) tells the attempts apart; it is left
    out of the returned records, so that runs with different restarts compare equal.
    """
    out: dict[int, list[dict]] = {}
    attempt_of: dict[int, int] = {}
    for line in (run / "episodes_train.jsonl").read_text().splitlines():
        r = json.loads(line)
        step, attempt = r["step"], r.pop("attempt", 0)
        if attempt_of.get(step) != attempt:
            out[step] = []
            attempt_of[step] = attempt
        out[step].append(r)
    return out


def texts_by_step(run: Path) -> dict[int, str]:
    """Rollout texts per step; a step logged twice keeps its last attempt."""
    out: dict[int, list[str]] = {}
    current: int | None = None
    for line in (run / "texts_train.txt").read_text().splitlines(keepends=True):
        if line.startswith("##### resumed"):
            current = None
            continue
        m = HEADER.match(line)
        if m:
            step = int(m.group(1))
            if step != current:
                out[step] = []
                current = step
        if current is not None:
            out[current].append(line)
    return {k: "".join(v).strip() for k, v in out.items()}


def main() -> int:
    """Prints, per common step, whether records and texts are equal; exit 1 if records differ.

    Texts are only reported: two fresh runs with the same seed already differ in a few
    generated tokens (GPU nondeterminism), while their records (tasks, rewards, scores) match.
    """
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("reference", type=Path)
    p.add_argument("other", type=Path)
    a = p.parse_args()
    ea, eb = episodes_by_step(a.reference), episodes_by_step(a.other)
    ta, tb = texts_by_step(a.reference), texts_by_step(a.other)
    ok = True
    for step in sorted(set(ea) & set(eb)):
        same_records = ea[step] == eb[step]
        same_texts = ta.get(step) == tb.get(step)
        ok &= same_records
        rewards = [r["reward"] for r in eb[step]]
        print(f"step {step}: records equal {same_records}, texts equal {same_texts}, {rewards}")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
