#!/bin/sh
# Differential tests (step M6): the Python code of the study repository against the Lean models.
#   1. Builds the executable `difftest` (tests/lean/Difftest.lean), which calls `LtlShield/`.
#   2. Searches the executable's source for the constructs that AGENTS.md, P2, forbids.
#   3. Runs the Hypothesis tests of tests/difftest/ with the Python environment of the study.
#   4. Checks that the run changed no file outside this directory.
# Options (environment): DIFFTEST_EXAMPLES (cases per test, default 2000), DIFFTEST_SEED
# (default 20261221). Further arguments go to pytest, for example `-k shield`.
# Nothing is written outside this directory: no bytecode, no pytest cache, Hypothesis database here.
set -e
cd "$(dirname "$0")/.."
export PATH="$HOME/.elan/bin:$PATH"
# The study code is in the root of the repository, one folder up. DIFFTEST_STUDY names
# another place.
study="$(cd "${DIFFTEST_STUDY:-..}" && pwd -P)"
export DIFFTEST_STUDY="$study"
top="$(git -C "$study" rev-parse --show-toplevel 2>/dev/null)" || {
  echo "FAIL: $study is not in a git repository (set DIFFTEST_STUDY to the root of the study code)"; exit 1; }
here="$(pwd -P)"
case "$here/" in
  "$top"/*) outside=":(exclude)${here#"$top"/}" ;;
  *) outside="." ;;
esac
# The state of the files outside this folder: the list of changed and new files, a checksum of
# the changes of tracked files, and checksums of the new files. Other work in the repository
# may be uncommitted, so the state is compared before and after the run.
study_state() {
  git -C "$top" status --porcelain -- . "$outside"
  git -C "$top" diff HEAD -- . "$outside" | cksum
  (cd "$top" && git ls-files -o --exclude-standard -z -- . "$outside" | xargs -0 -r cksum)
}
state_before="$(study_state)"

lake build difftest >/dev/null 2>&1 || { lake build difftest; echo "FAIL: lake build difftest"; exit 1; }

if grep -HnE '(^|[^A-Za-z_.`])(axiom|unsafe|opaque|partial|sorry)([[:space:]]|$)|native_decide|decide[[:space:]]*\+native|sorryAx|@\[[^]]*(extern|implemented_by)|skipKernelTC' \
    tests/lean/*.lean | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(--|/-)'; then
  echo "FAIL: forbidden construct in the test executable (see AGENTS.md, P2)"
  exit 1
fi

echo "Study code: commit $(git -C "$study" rev-parse --short HEAD)"
status=0
PYTHONDONTWRITEBYTECODE=1 "$study/.venv/bin/python" -m pytest tests/difftest \
    -p no:cacheprovider -q "$@" || status=$?

state_after="$(study_state)"
if [ "$state_before" != "$state_after" ]; then
  echo "Before the run:"; echo "$state_before"
  echo "After the run:"; echo "$state_after"
  echo "FAIL: the run changed files outside this directory"
  exit 1
fi
echo "The run changed nothing outside this directory."
[ "$status" -eq 0 ] && echo "OK"
exit $status
