#!/bin/sh
# Follow-up 2a of Lean report 5: replays the logged E2 episodes of the study repository through
# the Python shield and the Lean model, and compares both with each other and with the log.
#   scripts/replay_e2.sh [-j N] [text logs...]     (default: all E2 runs, one process)
# REPLAY_LIMIT=n replays only the first n episodes of each log. Needs the folder runs/ of the
# study repository (local logs, not in git). Nothing is written outside this directory: no
# bytecode, and the state of the files outside it must be the same before and after the run.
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
echo "Study code: commit $(git -C "$study" rev-parse --short HEAD)"
status=0
PYTHONDONTWRITEBYTECODE=1 "$study/.venv/bin/python" tests/difftest/replay_e2.py "$@" || status=$?
state_after="$(study_state)"
if [ "$state_before" != "$state_after" ]; then
  echo "Before the run:"; echo "$state_before"
  echo "After the run:"; echo "$state_after"
  echo "FAIL: the run changed files outside this directory"
  exit 1
fi
echo "The run changed nothing outside this directory."
exit $status
