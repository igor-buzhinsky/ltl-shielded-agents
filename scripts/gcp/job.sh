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
# Usage: bash scripts/gcp/job.sh <run_name> [lsa-train options]
set -euo pipefail
RUN_NAME=$1
shift
: "${LSA_BUCKET:?}" "${LSA_GCS_KEY:?}" "${LSA_GIT_COMMIT:?}"
UV_VERSION=0.12.21      # same as on the laptop
POETRY_VERSION=2.4.1    # same as on the laptop

stamp() { echo "[job $(date -u +%H:%M:%S)] $*"; }
stamp "run $RUN_NAME, attempt ${RRUN_ATTEMPT:-?}, zone ${RRUN_ZONE:-?}, spot ${RRUN_SPOT:-?}, commit $LSA_GIT_COMMIT"
nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader
T0=$(date +%s)

curl -LsSf "https://astral.sh/uv/$UV_VERSION/install.sh" | sh >/dev/null
export PATH=$HOME/.local/bin:$PATH
uv python install 3.12 >/dev/null
uv tool install "poetry==$POETRY_VERSION" >/dev/null
export POETRY_VIRTUALENVS_IN_PROJECT=true
poetry env use "$(uv python find 3.12)" >/dev/null
poetry install --without dev --with vllm --no-interaction >/dev/null
stamp "environment ready after $(( $(date +%s) - T0 )) s"

export HF_HOME=$PWD/hf PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True TRL_EXPERIMENTAL_SILENCE=1
PY=.venv/bin/python
GCS=(-m ltl_shielded_agents.gcs_sync --bucket "$LSA_BUCKET" --run-dir "runs/$RUN_NAME")
$PY "${GCS[@]}" pull
# Started directly, not through a function: `$!` must be the Python process itself, or the
# kill below misses it and it keeps deleting checkpoints in the bucket (found in a test).
$PY "${GCS[@]}" watch --every 120 &
WATCH=$!

# On SIGTERM (spot preemption, rrun's --timeout) the training saves after its current step;
# this script waits for it and then copies the folder back.
set +e
# Checkpoints every 10 minutes: a preemption comes without a usable notice (smoke run,
# 23.11.2026). An option given to launch.sh comes later and wins.
$PY -m ltl_shielded_agents.train --run-name "$RUN_NAME" --checkpoint-minutes 10 "$@" &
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
wait "$WATCH"
$PY "${GCS[@]}" push || stamp "final push failed"
set -e
stamp "training exited with $CODE after $(( $(date +%s) - T0 )) s in total"
# A training stopped by a signal exits 0 without finishing. rrun must not take that for
# success: exit code 75 tells it to run the job again on another machine, which resumes.
if [ "$CODE" = 0 ] && [ ! -f "runs/$RUN_NAME/done.json" ]; then
    stamp "run not finished: exit 75 so that rrun restarts it elsewhere"
    exit 75
fi
exit "$CODE"
