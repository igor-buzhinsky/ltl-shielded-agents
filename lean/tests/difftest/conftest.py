"""Configuration of the differential tests: where the Python code comes from, and the summary."""

from __future__ import annotations

import os
import sys
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
# The study code is in the root of the repository, one folder up (or in `DIFFTEST_STUDY`).
STUDY = Path(os.environ.get("DIFFTEST_STUDY", REPO.parent))
STUDY_SRC = Path(os.environ.get("DIFFTEST_STUDY_SRC", STUDY / "src"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(STUDY_SRC.resolve()))

import harness  # noqa: E402

import ltl_shielded_agents.envs.e2_rules as _e2_rules  # noqa: E402
import ltl_shielded_agents.shield.formulas as _formulas  # noqa: E402
import ltl_shielded_agents.shield.monitor as _monitor  # noqa: E402
import ltl_shielded_agents.shield.shield as _shield  # noqa: E402
import ltl_shielded_agents.shield.wrapper as _wrapper  # noqa: E402

_START = time.monotonic()


def _under_study_src(module) -> bool:
    return Path(module.__file__).resolve().is_relative_to(STUDY_SRC.resolve())


def pytest_configure(config) -> None:
    """Stops the run if the Python code is not the expected one or the executable is missing.

    This hook runs in every mode of pytest, also with `-q`.
    """
    for module in (_formulas, _monitor, _shield, _wrapper, _e2_rules):
        assert _under_study_src(module), f"{module.__name__} is not loaded from {STUDY_SRC}"
    assert harness.EXE.exists(), f"{harness.EXE} is missing: run scripts/difftest.sh"


def pytest_terminal_summary(terminalreporter) -> None:
    """Prints what was used and the counters: how much was compared."""
    terminalreporter.section("difftest counters")
    terminalreporter.write_line(f"Python code from {os.path.relpath(STUDY_SRC.resolve(), REPO)}")
    terminalreporter.write_line(f"Lean executable {os.path.relpath(harness.EXE, REPO)}")
    terminalreporter.write_line(f"Hypothesis seed {harness.SEED}, max_examples {harness.EXAMPLES}")
    for key in sorted(harness.STATS):
        terminalreporter.write_line(f"{key}: {harness.STATS[key]}")
    terminalreporter.write_line(f"run time (s): {time.monotonic() - _START:.1f}")
