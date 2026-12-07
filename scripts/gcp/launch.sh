#!/bin/sh
# Starts one training run on a GCP spot GPU through rrun (docs/PLAN.md, 3.3). The job runs
# scripts/gcp/job.sh on a `git archive` of HEAD (the working tree must be clean), keeps its
# run folder in gs://$LSA_BUCKET/runs/<run_name>/, and is restarted by rrun after a
# preemption; a restart, or a later launch with the same run name, resumes the run.
#
# Usage: scripts/gcp/launch.sh <run_name> [lsa-train options]
#        LSA_MODULE=ltl_shielded_agents.offline LSA_SOURCE_RUN=<b4_run> \
#            scripts/gcp/launch.sh <run_name> [lsa-offline options]   (B5 baselines;
#            LSA_INIT_RUN=<b5_run> also: DPO starts from that run's final adapter)
#        LSA_INIT_RUN=<run>[/checkpoint-<step>] scripts/gcp/launch.sh <run_name> --env e2 ...
#            (lsa-train from a starting adapter, for example B6's G2 SFT adapter)
#        LSA_MODULE=ltl_shielded_agents.offline LSA_E2_SOURCE_RUNS=<run>,<run>,... \
#            scripts/gcp/launch.sh <run_name> [lsa-offline options]   (B6 G2: E2 SFT)
#        JOB=eval_job scripts/gcp/launch.sh <eval_run> <train_run>|none [lsa-eval options]
#            (none: the base model of --model, zero-shot)
# Settings (environment): GPU (default L4), VRAM in GB per GPU (0: any), RAM in GB (32),
# DISK in GB (0: rrun's default of 50; a 14B model needs more),
# MAX_PRICE in USD/h (0.6; B6 on an A100 80 GB: GPU=A100-80GB MAX_PRICE=3.5; rrun's "A100" is
# the 40 GB model),
# JOB (job: training; eval_job: evaluation of a training run's final adapter),
# DEADLINE (12h: no new machine after it), TIMEOUT (0: none; kills the command after it),
# LSA_BUCKET (lsa-runs-16212e), LSA_GCS_KEY_FILE (~/.config/lsa/lsa-bucket-writer.json).
# W&B: export WANDB_API_KEY and pass --report-to tensorboard,wandb.
set -eu
cd "$(dirname "$0")/../.."
JOB=${JOB:-job}
[ -f "scripts/gcp/$JOB.sh" ] || { echo "no scripts/gcp/$JOB.sh" >&2; exit 2; }
if [ "$JOB" = eval_job ]; then
    [ $# -ge 2 ] || { echo "usage: JOB=eval_job $0 <eval_run> <train_run>|none [lsa-eval options]" >&2; exit 2; }
else
    [ $# -ge 1 ] || { echo "usage: $0 <run_name> [lsa-train options]" >&2; exit 2; }
fi
RUN=$1
shift
# Untracked files count too: they would be missing from the `git archive` on the VM.
if [ -n "$(git status --porcelain --untracked-files=normal -- src scripts tests pyproject.toml poetry.lock)" ]; then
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

EXTRA_ENV=""
[ -n "${LSA_MODULE:-}" ] && EXTRA_ENV="$EXTRA_ENV --env LSA_MODULE=$LSA_MODULE"
[ -n "${LSA_SOURCE_RUN:-}" ] && EXTRA_ENV="$EXTRA_ENV --env LSA_SOURCE_RUN=$LSA_SOURCE_RUN"
[ -n "${LSA_INIT_RUN:-}" ] && EXTRA_ENV="$EXTRA_ENV --env LSA_INIT_RUN=$LSA_INIT_RUN"
[ -n "${LSA_E2_SOURCE_RUNS:-}" ] && EXTRA_ENV="$EXTRA_ENV --env LSA_E2_SOURCE_RUNS=$LSA_E2_SOURCE_RUNS"
[ "${VRAM:-0}" != 0 ] && EXTRA_ENV="$EXTRA_ENV --vram $VRAM"
[ "${DISK:-0}" != 0 ] && EXTRA_ENV="$EXTRA_ENV --disk $DISK"
SECRETS="--secret LSA_GCS_KEY"
[ -n "${WANDB_API_KEY:-}" ] && SECRETS="$SECRETS --secret WANDB_API_KEY"
# shellcheck disable=SC2086
o41-rrun run -C "$DIR" --name "$RUN" --cloud gcp --gpu "${GPU:-L4}" --spot \
    --ram "${RAM:-32}" --max-price "${MAX_PRICE:-0.6}" --deadline "${DEADLINE:-12h}" \
    --timeout "${TIMEOUT:-0}" --keep 0s \
    --env "LSA_BUCKET=${LSA_BUCKET:-lsa-runs-16212e}" --env "LSA_GIT_COMMIT=$COMMIT" \
    $EXTRA_ENV $SECRETS -- bash "scripts/gcp/$JOB.sh" "$RUN" "$@"
