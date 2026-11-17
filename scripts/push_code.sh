#!/bin/sh
# Sends the laptop's current commit to the code folder in the RTX 5090 container (/work/repo)
# with `git push`. Only commits travel: runs on the machine need a clean commit (docs/PLAN.md,
# 3.3), and lsa-night refuses to start if files were changed there. The host is the ssh alias
# in LSA_GPU_HOST (default `lsa-gpu`, see scripts/remote/README.md).
set -eu
cd "$(dirname "$0")/.."
HOST=${LSA_GPU_HOST:-lsa-gpu}
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    echo "Note: uncommitted changes stay on the laptop; only $(git rev-parse --short HEAD) is sent."
fi
git push "ssh://$HOST/work/repo" HEAD:main
