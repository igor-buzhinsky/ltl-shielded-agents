#!/bin/sh
# Starts one training run on a GCP spot GPU through rrun (docs/PLAN.md, 3.3). The job runs
# scripts/gcp/job.sh on a `git archive` of HEAD (the working tree must be clean), keeps its
# run folder in gs://$LSA_BUCKET/runs/<run_name>/, and is restarted by rrun after a
# preemption; a restart, or a later launch with the same run name, resumes the run.
#
# Usage: scripts/gcp/launch.sh <run_name> [lsa-train options]
# Settings (environment): GPU (default L4), RAM in GB (32), MAX_PRICE in USD/h (0.6),
# DEADLINE (12h: no new machine after it), TIMEOUT (0: none; kills the command after it),
# LSA_BUCKET (lsa-runs-16212e), LSA_GCS_KEY_FILE (~/.config/lsa/lsa-bucket-writer.json).
# W&B: export WANDB_API_KEY and pass --report-to tensorboard,wandb.
set -eu
cd "$(dirname "$0")/../.."
[ $# -ge 1 ] || { echo "usage: $0 <run_name> [lsa-train options]" >&2; exit 2; }
RUN=$1
shift
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    echo "The working tree has changes: commit first (runs need a clean commit)." >&2
    exit 1
fi
KEY=${LSA_GCS_KEY_FILE:-$HOME/.config/lsa/lsa-bucket-writer.json}
# One line of JSON: the key's newlines are escaped inside its strings, so nothing is lost.
LSA_GCS_KEY=$(python3 -I -c 'import json, sys; print(json.dumps(json.load(open(sys.argv[1]))))' "$KEY")
export LSA_GCS_KEY
COMMIT=$(git rev-parse HEAD)
DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT
git archive HEAD | tar -x -C "$DIR"

SECRETS="--secret LSA_GCS_KEY"
[ -n "${WANDB_API_KEY:-}" ] && SECRETS="$SECRETS --secret WANDB_API_KEY"
# shellcheck disable=SC2086
o41-rrun run -C "$DIR" --name "$RUN" --cloud gcp --gpu "${GPU:-L4}" --spot \
    --ram "${RAM:-32}" --max-price "${MAX_PRICE:-0.6}" --deadline "${DEADLINE:-12h}" \
    --timeout "${TIMEOUT:-0}" --keep 0s \
    --env "LSA_BUCKET=${LSA_BUCKET:-lsa-runs-16212e}" --env "LSA_GIT_COMMIT=$COMMIT" \
    $SECRETS -- bash scripts/gcp/job.sh "$RUN" "$@"
