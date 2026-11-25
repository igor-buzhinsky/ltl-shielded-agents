#!/bin/bash
# Evaluates the final adapter of a training run as an rrun job on a GCP spot VM
# (docs/PLAN.md, 3.3). Started by `JOB=eval_job scripts/gcp/launch.sh <eval_run> <train_run>
# [lsa-eval options]`, not by hand. Copies the training run folder from the bucket, runs
# `lsa-eval` on its newest complete checkpoint, and copies the evaluation folder
# (`runs/<eval_run>/`) back. After a preemption rrun starts it again and the evaluation runs
# again from the start (it takes well under an hour).
#
# Usage: bash scripts/gcp/eval_job.sh <eval_run> <train_run> [lsa-eval options]
set -euo pipefail
EVAL_RUN=$1
TRAIN_RUN=$2
shift 2
: "${LSA_BUCKET:?}" "${LSA_GCS_KEY:?}" "${LSA_GIT_COMMIT:?}"
JOB_NAME="eval $EVAL_RUN of $TRAIN_RUN"
# shellcheck source=scripts/gcp/setup.sh
. scripts/gcp/setup.sh

SYNC=(-m ltl_shielded_agents.gcs_sync --bucket "$LSA_BUCKET")
$PY "${SYNC[@]}" pull --run-dir "runs/$TRAIN_RUN"
[ -f "runs/$TRAIN_RUN/done.json" ] || { stamp "runs/$TRAIN_RUN has not finished training"; exit 1; }
ADAPTER=$($PY -c 'import sys; from pathlib import Path
from ltl_shielded_agents.window import last_complete_checkpoint
c = last_complete_checkpoint(Path(sys.argv[1])); print(c or "")' "runs/$TRAIN_RUN")
[ -n "$ADAPTER" ] || { stamp "no complete checkpoint in runs/$TRAIN_RUN"; exit 1; }
MODEL=$($PY -c 'import json, sys; print(json.load(open(sys.argv[1]))["config"]["model"])' \
    "runs/$TRAIN_RUN/config.json")
stamp "evaluating $ADAPTER (base model $MODEL)"
$PY -m ltl_shielded_agents.evaluate --run-name "$EVAL_RUN" --model "$MODEL" \
    --adapter "$ADAPTER" "$@"
$PY "${SYNC[@]}" push --no-checkpoints --run-dir "runs/$EVAL_RUN"
stamp "done after $(( $(date +%s) - T0 )) s in total"
