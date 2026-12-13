#!/bin/bash
# One training run as an rrun job on a GCP spot VM (docs/PLAN.md, 3.3). Started by
# scripts/gcp/launch.sh, not by hand: it runs in a `git archive` of a clean commit and needs
# LSA_BUCKET, LSA_GCS_KEY (secret) and LSA_GIT_COMMIT; WANDB_API_KEY if W&B is used.
#
# Every attempt (RRUN_ATTEMPT 1, 2, ... after a preemption) starts on a fresh machine with
# rrun's fixed image (Ubuntu 22.04, no Python 3.12): install uv, Python 3.12 and the locked
# environment with vLLM; copy the run folder from the bucket; train, resuming from the last
# complete checkpoint; copy the folder back every 2 minutes and at the end.
#
# LSA_MODULE (default ltl_shielded_agents.train) selects the trainer; for the B5 baselines it is
# ltl_shielded_agents.offline, and LSA_SOURCE_RUN names the B4 run whose folder is copied from
# the bucket first (its episodes are the data). For E2's SFT (B6, G2), LSA_E2_SOURCE_RUNS names
# the teacher's collection runs, comma-separated; each is copied and passed as --e2-source-runs.
#
# Usage: bash scripts/gcp/job.sh <run_name> [lsa-train or lsa-offline options]
set -euo pipefail
RUN_NAME=$1
shift
: "${LSA_BUCKET:?}" "${LSA_GCS_KEY:?}" "${LSA_GIT_COMMIT:?}"
JOB_NAME="run $RUN_NAME"
# shellcheck source=scripts/gcp/setup.sh
. scripts/gcp/setup.sh

GCS=(-m ltl_shielded_agents.gcs_sync --bucket "$LSA_BUCKET" --run-dir "runs/$RUN_NAME")
$PY "${GCS[@]}" pull
if [ -n "${LSA_SOURCE_RUN:-}" ]; then
    $PY -m ltl_shielded_agents.gcs_sync --bucket "$LSA_BUCKET" --run-dir "runs/$LSA_SOURCE_RUN" pull
fi
E2_RUNS=()
IFS=, read -r -a E2_NAMES <<< "${LSA_E2_SOURCE_RUNS:-}"
for name in "${E2_NAMES[@]}"; do
    [ -n "$name" ] || continue  # "a,,b": no empty run name, which would pull all of runs/
    $PY -m ltl_shielded_agents.gcs_sync --bucket "$LSA_BUCKET" --run-dir "runs/$name" pull
    E2_RUNS+=("runs/$name")
done
# LSA_INIT_RUN: the starting adapter (--init-adapter of lsa-offline's DPO and of lsa-train):
# a finished run (its last checkpoint) or one checkpoint of it, `<run>/checkpoint-<step>`.
# The whole run folder is pulled; the bucket keeps checkpoints only as parts of run folders.
if [ -n "${LSA_INIT_RUN:-}" ]; then
    $PY -m ltl_shielded_agents.gcs_sync --bucket "$LSA_BUCKET" --run-dir "runs/${LSA_INIT_RUN%%/*}" pull
fi
# Started directly, not through a function: `$!` must be the Python process itself, or the
# kill below misses it and it keeps deleting checkpoints in the bucket (found in a test).
# Disk use after the pulls and every 10 minutes: a checkpoint save failed with a write error
# on rrun's default 50 GB disk (b6-s1splice-s0, 13.12.2026).
stamp "disk used/free: $(df -h --output=used,avail / | tail -1)"
( while sleep 600; do stamp "disk used/free: $(df -h --output=used,avail / | tail -1)"; done ) &
DISKLOG=$!
$PY "${GCS[@]}" watch --every 120 &
WATCH=$!

# On SIGTERM (spot preemption, rrun's --timeout) the training saves after its current step;
# this script waits for it and then copies the folder back.
set +e
# Checkpoints every 10 minutes: a preemption comes without a usable notice (smoke run,
# 23.11.2026). An option given to launch.sh comes later and wins.
# The source run is read from the folder that was pulled, so the two cannot differ.
SOURCE=()
[ -n "${LSA_SOURCE_RUN:-}" ] && SOURCE=(--source-run "runs/$LSA_SOURCE_RUN")
[ -n "${LSA_INIT_RUN:-}" ] && SOURCE+=(--init-adapter "runs/$LSA_INIT_RUN")
if [ "${#E2_RUNS[@]}" -gt 0 ]; then
    SOURCE+=(--e2-source-runs "$(IFS=,; echo "${E2_RUNS[*]}")")
fi
$PY -m "${LSA_MODULE:-ltl_shielded_agents.train}" --run-name "$RUN_NAME" --checkpoint-minutes 10 \
    "${SOURCE[@]}" "$@" &
TRAIN=$!
TRAPPED=0
trap 'TRAPPED=1; stamp "SIGTERM: asking the training to save and stop"; kill -TERM "$TRAIN" 2>/dev/null' TERM
while :; do
    wait "$TRAIN"
    CODE=$?
    # `wait` returns early (code > 128) when the trap runs; wait again for the real code.
    if [ "$CODE" -gt 128 ] && [ "$TRAPPED" = 1 ]; then TRAPPED=0; continue; fi
    break
done
kill -TERM "$WATCH" 2>/dev/null
kill "$DISKLOG" 2>/dev/null
wait "$WATCH"
$PY "${GCS[@]}" push || stamp "final push failed"
set -e
stamp "disk used/free: $(df -h --output=used,avail / | tail -1)"
stamp "training exited with $CODE after $(( $(date +%s) - T0 )) s in total"
# A training stopped by a signal exits 0 without finishing. rrun must not take that for
# success: exit code 75 tells it to run the job again on another machine, which resumes.
if [ "$CODE" = 0 ] && [ ! -f "runs/$RUN_NAME/done.json" ]; then
    stamp "run not finished: exit 75 so that rrun restarts it elsewhere"
    exit 75
fi
exit "$CODE"
