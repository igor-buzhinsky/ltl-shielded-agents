#!/bin/sh
# Copies run folders from the RTX 5090 container (/work/repo/runs) to runs/ on the laptop
# (docs/PLAN.md, 3.2), only new and changed files. Nothing is deleted on the machine. On the
# laptop, the checkpoints of a copied run follow the machine's checkpoint rotation: a
# `checkpoint-<step>` that the machine no longer has is deleted here too. Laptop-only runs are
# not touched. Started every 30 minutes by the systemd user timer in scripts/systemd/.
set -eu
cd "$(dirname "$0")/.."
HOST=${LSA_GPU_HOST:-lsa-gpu}
SRC=${LSA_GPU_RUNS:-/work/repo/runs}
mkdir -p runs
# Exit code 24 (files vanished during the copy) is normal: checkpoint rotation on the machine.
rsync -a --partial --exclude 'incomplete-checkpoint-*' "$HOST:$SRC/" runs/ || [ $? -eq 24 ]

REMOTE=$(mktemp)
trap 'rm -f "$REMOTE"' EXIT
ssh "$HOST" "cd '$SRC' && find . -mindepth 1 -maxdepth 2 -type d" > "$REMOTE"
for CKPT in runs/*/checkpoint-*; do
    [ -d "$CKPT" ] || continue
    RUN=$(basename "$(dirname "$CKPT")")
    if grep -qxF "./$RUN" "$REMOTE" && ! grep -qxF "./$RUN/$(basename "$CKPT")" "$REMOTE"; then
        rm -rf "$CKPT"
    fi
done
echo "$(date '+%F %T') pulled from $HOST:$SRC"
