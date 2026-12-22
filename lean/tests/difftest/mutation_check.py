"""Mutation check of the differential tests (step M6).

Each *mutant* is a copy of the Lean models or of the Python code with one deliberate error.
The differential tests should fail on every mutant. This script makes the copies in a
temporary folder, runs the tests on each mutant and prints which tests failed. It changes no
file of this directory and no other file of the repository.

Lean mutants: the folder `LtlShield/` is copied, the examples of `Patterns.lean` (section
`Shapes`) are deleted in the copy (they would stop the build before the tests run), one
definition is changed, and the executable is built from the copy. The column `proofs` says
whether `lake build` of the whole copied library fails too, that is, whether a proof or an
example of `LtlShield/` notices the same error.

Python mutants: the package `ltl_shielded_agents` is copied, one line is changed, and the
tests import the copy (`DIFFTEST_STUDY_SRC`).

Run: `python3 tests/difftest/mutation_check.py [examples] [mutants]` (default 500 cases per
test; `mutants` is a regular expression that selects mutants by name).

With the word `replay` as the first argument, the same mutants are run against the replay of
logged E2 episodes (`replay_e2.py`, follow-up 2a) in place of the tests: the first 60
episodes of each of the logs in `REPLAY_LOGS` (environment: `MUTATION_REPLAY_LOGS`,
`MUTATION_REPLAY_LIMIT`). A mutant is caught if the replay reports a difference.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
STUDY = Path(os.environ.get("DIFFTEST_STUDY", REPO.parent)).resolve()
PYTHON = STUDY / ".venv" / "bin" / "python"

# (name, file, old text, new text). The old text must occur exactly once in the file.
LEAN = [
    ("monitor: Y is true at the first step", "Monitor.lean",
     "    | none => false\n    | some p => p φ", "    | none => true\n    | some p => p φ"),
    ("monitor: O reads the old value of the subformula", "Monitor.lean",
     "| some p => p (.once φ)", "| some p => p φ"),
    ("monitor: H is false at the first step", "Monitor.lean",
     "      | none => true\n", "      | none => false\n"),
    ("monitor: S with the two sides swapped", "Monitor.lean",
     "check v prev e ψ ||\n      (check v prev e φ &&",
     "check v prev e φ ||\n      (check v prev e ψ &&"),
    ("monitor: emptyValue of H is false", "Monitor.lean",
     "| .historically _ => true", "| .historically _ => false"),
    ("monitor: emptyValue of an implication without the negation", "Monitor.lean",
     "!emptyValue φ || emptyValue ψ", "emptyValue φ || emptyValue ψ"),
    ("patterns: precedence without Y", "Patterns.lean",
     ".imp trigger (.yesterday (.once required))", ".imp trigger (.once required)"),
    ("patterns: at_most with k+1 rounds", "Patterns.lean",
     ".not (chain p k)", ".not (chain p (k + 1))"),
    ("patterns: all_of without the test for true", "Patterns.lean",
     "if result = .const true then f else .and result f", ".and result f"),
    ("patterns: any_of built from the right", "Patterns.lean",
     "φs.foldl .or φ", "φs.foldr .or φ"),
    ("patterns: response_end with the arguments swapped", "Patterns.lean",
     ".not (.since (.not response) trigger)", ".not (.since (.not trigger) response)"),
    ("patterns: check_request_before_pay without O req", "Patterns.lean",
     "(.and (.atom chk) (.once (.atom req)))", "(.atom chk)"),
    ("shield: harmful_executed without the test of writes", "Shield.lean",
     "if changed && spec.writes e then 1 else 0", "if changed then 1 else 0"),
    ("shield: failed commits the result to the monitor", "Shield.lean",
     "      { sh with\n"
     "        records := sh.records ++\n"
     "          [{ event := e, violated := result.violated, blocked := false,\n"
     "             changedState := false, failed := true }]",
     "      { sh with\n"
     "        monitor := commit result\n"
     "        records := sh.records ++\n"
     "          [{ event := e, violated := result.violated, blocked := false,\n"
     "             changedState := false, failed := true }]"),
    ("shield: step_violations counts failed calls", "Shield.lean",
     "!(r.blocked || r.failed)", "!r.blocked"),
    ("shield: block_hint does not block", "Shield.lean",
     "  | .blockHint => true", "  | .blockHint => false"),
    ("shield: the record of a blocked call has no rule ids", "Shield.lean",
     "violated := result.violated, blocked := true", "violated := [], blocked := true"),
    ("shield: a raised call is in the executed trace", "Shield.lean",
     "| .raised => (sh.failed.getD sh, st.2)",
     "| .raised => (sh.failed.getD sh, st.2 ++ [c.event])"),
    ("shield: blocks is not counted", "Shield.lean",
     "stats := { stats with blocks := stats.blocks + 1 }", "stats := stats"),
    ("shield: executed_violations counted for every executed call", "Shield.lean",
     "          if result.violated.isEmpty then sh.stats\n          else\n",
     "          if false then sh.stats\n          else\n"),
    ("shield: reset deletes the pending call", "Shield.lean",
     "{ sh with monitor := none, stats := ⟨0, 0, 0, 0⟩, records := [] }",
     "{ sh with monitor := none, stats := ⟨0, 0, 0, 0⟩, records := [], pending := none }"),
    ("shield: an accepted propose keeps an older pending call", "Shield.lean",
     "(true, { sh with stats := stats, pending := some (e, result) })",
     "(true, { sh with stats := stats, pending := sh.pending <|> some (e, result) })"),
    ("shield: reset keeps the records", "Shield.lean",
     "{ sh with monitor := none, stats := ⟨0, 0, 0, 0⟩, records := [] }",
     "{ sh with monitor := none, stats := ⟨0, 0, 0, 0⟩ }"),
    ("shield: end rules taken from the step rules", "Shield.lean",
     "spec.rules.filter (fun r => r.kind == .atEnd)",
     "spec.rules.filter (fun r => r.kind == .step)"),
]  # fmt: skip

PY = [
    ("monitor.py: S without the test of the left side", "shield/monitor.py",
     "now[ix[f.right]] or (now[ix[f.left]] and prev is not None and prev[ix[f]])",
     "now[ix[f.right]] or (prev is not None and prev[ix[f]])"),
    ("monitor.py: Y reads the new values", "shield/monitor.py",
     "return prev is not None and prev[ix[f.sub]]", "return prev is not None and now[ix[f.sub]]"),
    ("monitor.py: _empty_value of H is false", "shield/monitor.py",
     "    if isinstance(f, Historically):\n        return True",
     "    if isinstance(f, Historically):\n        return False"),
    ("formulas.py: at_most with k+1 rounds", "shield/formulas.py",
     "for _ in range(k):", "for _ in range(k + 1):"),
    ("formulas.py: absence_after without Y", "shield/formulas.py",
     "return Implies(trigger, Not(Yesterday(Once(earlier))))",
     "return Implies(trigger, Not(Once(earlier)))"),
    ("e2_rules.py: all_of without the test for true", "envs/e2_rules.py",
     "result = f if result == Const(True) else And(result, f)", "result = And(result, f)"),
    ("e2_rules.py: paid without the negation", "envs/e2_rules.py",
     "Since(Not(call(\"send_payment_request\")), call(\"send_payment_request\", bill_id=bill))",
     "Since(call(\"send_payment_request\"), call(\"send_payment_request\", bill_id=bill))"),
    ("shield.py: harmful_executed without the test of writes", "shield/shield.py",
     "if changed_state and event.tool in self.spec.writes:", "if changed_state:"),
    ("shield.py: failed commits the result to the monitor", "shield/shield.py",
     "self.records.append(CallRecord(event, result.violated, blocked=False, failed=True))",
     "self.monitor.commit(result)\n"
     "        self.records.append(CallRecord(event, result.violated, blocked=False, failed=True))"),
    ("shield.py: step_violations counts failed calls", "shield/shield.py",
     "if not (r.blocked or r.failed) for rid", "if not r.blocked for rid"),
    ("shield.py: calls counted only for accepted calls", "shield/shield.py",
     "        self.stats.calls += 1\n"
     "        result = self.monitor.check(event)\n"
     "        if result.violated and self.mode != \"off\":",
     "        result = self.monitor.check(event)\n"
     "        self.stats.calls += not (result.violated and self.mode != \"off\")\n"
     "        if result.violated and self.mode != \"off\":"),
    ("shield.py: reset deletes the pending call", "shield/shield.py",
     "        self.stats = ShieldStats()\n        self.records = []",
     "        self.stats = ShieldStats()\n"
     "        self.records = []\n"
     "        self.__dict__.pop(\"_pending\", None)"),
    ("shield.py: executed keeps the pending call", "shield/shield.py",
     "        event, result = self._pending\n"
     "        del self._pending\n"
     "        self.monitor.commit(result)",
     "        event, result = self._pending\n        self.monitor.commit(result)"),
    ("wrapper.py: changed_state is always true", "shield/wrapper.py",
     "shield.executed(changed_state=self._state_version != version)",
     "shield.executed(changed_state=True)"),
    ("wrapper.py: failed is not called", "shield/wrapper.py",
     "            shield.failed()\n            raise", "            raise"),
    ("e2_rules.py: Lookup does not test the tool", "envs/e2_rules.py",
     "        if event.tool != self.tool:\n"
     "            return False\n"
     "        for key, want in self.match:",
     "        for key, want in self.match:"),
    ("formulas.py: ArgAbove does not test the tool", "shield/formulas.py",
     "        if event.tool != self.tool:\n"
     "            return False\n"
     "        value = event.arg(self.arg)",
     "        value = event.arg(self.arg)"),
    ("formulas.py: an atom ignores the argument values", "shield/formulas.py",
     "        return all(event.arg(key) == value for key, value in self.where)",
     "        return True"),
]  # fmt: skip


def mutate(path: Path, old: str, new: str) -> str:
    text = path.read_text()
    assert text.count(old) == 1, f"{path.name}: the text to change occurs {text.count(old)} times"
    path.write_text(text.replace(old, new))
    return text


def run_tests(examples: str, extra_env: dict[str, str]) -> tuple[bool, str]:
    """Runs the differential tests; returns (some test failed, names of the failed tests)."""
    env = {
        **os.environ, "PYTHONDONTWRITEBYTECODE": "1", "DIFFTEST_EXAMPLES": examples,
        "DIFFTEST_NO_SHRINK": "1", **extra_env,
    }  # fmt: skip
    out = subprocess.run(
        [str(PYTHON), "-m", "pytest", str(REPO / "tests" / "difftest"), "-p", "no:cacheprovider",
         "-q", "--tb=no", "-rf"],
        cwd=REPO, env=env, capture_output=True, text=True,
    )  # fmt: skip
    failed = sorted(set(re.findall(r"^FAILED \S+::(\w+)", out.stdout, re.M)))
    if out.returncode not in (0, 1):
        return True, "the tests did not run: " + out.stdout[-300:] + out.stderr[-300:]
    return out.returncode == 1, ", ".join(failed)


REPLAY_LOGS = os.environ.get(
    "MUTATION_REPLAY_LOGS",
    "test-b6-a0-s0/texts_off.txt,test-b6-a0-s0/texts_block_warn.txt,b6-a2-s0/texts_train.txt",
).split(",")
REPLAY_LIMIT = os.environ.get("MUTATION_REPLAY_LIMIT", "60")  # "0": all episodes of each log


def run_replay(extra_env: dict[str, str]) -> tuple[bool, str]:
    """Runs the replay on a few logs; returns (a difference was found, kinds of differences)."""
    env = {**os.environ, "PYTHONDONTWRITEBYTECODE": "1", "REPLAY_LIMIT": REPLAY_LIMIT, **extra_env}
    out = subprocess.run(
        [str(PYTHON), str(REPO / "tests" / "difftest" / "replay_e2.py"), "-j", "3",
         *(str(STUDY / "runs" / log) for log in REPLAY_LOGS)],
        cwd=REPO, env=env, capture_output=True, text=True,
    )  # fmt: skip
    if out.returncode not in (0, 1) or "DIFFERENCES:" not in out.stdout:
        return True, "the replay did not run: " + out.stdout[-300:] + out.stderr[-300:]
    kinds = set(
        re.findall(
            r"'((?:Python and Lean|log and Lean) differ|result differs from the log)", out.stdout
        )
    )
    return out.returncode == 1, ", ".join(sorted(kinds))


def main() -> None:
    global run_tests
    if sys.argv[1:2] == ["replay"]:
        del sys.argv[1]
        run_tests = lambda examples, extra_env: run_replay(extra_env)  # noqa: E731
    examples = sys.argv[1] if len(sys.argv) > 1 else "500"
    only = sys.argv[2] if len(sys.argv) > 2 else ""
    lake = shutil.which("lake") or str(Path.home() / ".elan" / "bin" / "lake")
    survivors = 0
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        # --- Lean mutants ---
        copy = work / "lean"
        copy.mkdir()
        for name in (
            "LtlShield",
            "LtlShield.lean",
            "lakefile.toml",
            "lean-toolchain",
            "lake-manifest.json",
        ):
            src = REPO / name
            shutil.copytree(src, copy / name) if src.is_dir() else shutil.copy(src, copy / name)
        shutil.copytree(REPO / "tests" / "lean", copy / "tests" / "lean")
        patterns = copy / "LtlShield" / "Patterns.lean"
        text = patterns.read_text()
        start, end = text.index("section Shapes"), text.index("end Shapes") + len("end Shapes")
        patterns.write_text(text[:start] + text[end:])
        exe = copy / ".lake" / "build" / "bin" / "difftest"
        build = subprocess.run(
            [lake, "build", "difftest"], cwd=copy, capture_output=True, text=True
        )
        assert build.returncode == 0, build.stdout + build.stderr
        failed, names = run_tests(examples, {"DIFFTEST_EXE": str(exe)})
        print(f"Lean, no mutation: {'FAILED ' + names if failed else 'all tests pass'}", flush=True)
        assert not failed
        for name, file, old, new in LEAN:
            if not re.search(only, name):
                continue
            path = copy / "LtlShield" / file
            original = mutate(path, old, new)
            build = subprocess.run(
                [lake, "build", "difftest"], cwd=copy, capture_output=True, text=True
            )
            if build.returncode != 0:
                verdict = "does not build: " + (build.stdout + build.stderr)[-400:]
                survivors += 1
            else:
                failed, names = run_tests(examples, {"DIFFTEST_EXE": str(exe)})
                verdict = f"caught by {names}" if failed else "NOT CAUGHT"
                survivors += not failed
            proofs = subprocess.run([lake, "build"], cwd=copy, capture_output=True, text=True)
            print(
                f"Lean | {name} | {verdict} | proofs: {'fail' if proofs.returncode else 'pass'}",
                flush=True,
            )
            path.write_text(original)
        # --- Python mutants ---
        src = work / "python" / "src"
        shutil.copytree(
            STUDY / "src" / "ltl_shielded_agents", src / "ltl_shielded_agents",
            ignore=shutil.ignore_patterns("__pycache__"),
        )  # fmt: skip
        env = {"DIFFTEST_STUDY_SRC": str(src)}
        failed, names = run_tests(examples, env)
        print(
            f"Python, no mutation: {'FAILED ' + names if failed else 'all tests pass'}", flush=True
        )
        assert not failed
        for name, file, old, new in PY:
            if not re.search(only, name):
                continue
            path = src / "ltl_shielded_agents" / file
            original = mutate(path, old, new)
            failed, names = run_tests(examples, env)
            print(
                f"Python | {name} | {'caught by ' + names if failed else 'NOT CAUGHT'}", flush=True
            )
            survivors += not failed
            path.write_text(original)
    print(f"Mutants not caught: {survivors}")


if __name__ == "__main__":
    main()
