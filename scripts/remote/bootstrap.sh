#!/bin/sh
# Sets up the RTX 5090 container, or repairs it after a rebuild (docs/PLAN.md, 3.3). Run as
# root inside the container; safe to run again at any time.
#
# A rebuild keeps /work and /root but loses apt packages and the system crontab, so everything
# that must survive lives under /work: the code (/work/repo, updated by scripts/push_code.sh
# from the laptop), its Poetry environment (/work/repo/.venv), Poetry itself, caches, the
# model cache, run folders (/work/repo/runs), logs and the crontab (/work/crontab, which the
# container loads on every start). The environment links to /usr/bin/python3.12, which this
# script installs again after a rebuild.
#
# First time: run it once (creates /work/repo), push the code from the laptop, run it again.
set -eu
W=/work
POETRY_VERSION=2.4.1  # same as on the laptop

export DEBIAN_FRONTEND=noninteractive
apt-get update -q
# python3-dev: headers for Triton's JIT; mona: the reference DFA tool of the shield tests.
apt-get install -y -q --no-install-recommends \
    python3.12 python3.12-venv python3.12-dev python3-dev build-essential \
    git rsync curl ca-certificates tmux cron tzdata mona

mkdir -p "$W/logs" "$W/cache" "$W/hf" "$W/tools"
if [ ! -f "$W/env.sh" ]; then
    cat > "$W/env.sh" <<'ENV'
# Environment for our jobs; sourced by ~/.bashrc and by the cron job. Not in git: keys go here.
export TZ=Europe/Helsinki
export HF_HOME=/work/hf
export XDG_CACHE_HOME=/work/cache
export POETRY_HOME=/work/tools/poetry
export POETRY_CACHE_DIR=/work/cache/pypoetry
export POETRY_VIRTUALENVS_IN_PROJECT=true
export PATH=/work/tools/poetry/bin:$PATH
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True
export TRL_EXPERIMENTAL_SILENCE=1
# export WANDB_API_KEY=...
ENV
    chmod 600 "$W/env.sh"
    echo "Created $W/env.sh: add WANDB_API_KEY there."
fi
grep -q '/work/env.sh' /root/.bashrc 2>/dev/null || echo '. /work/env.sh' >> /root/.bashrc
. "$W/env.sh"

if [ ! -x "$POETRY_HOME/bin/poetry" ]; then
    curl -sSL https://install.python-poetry.org | python3.12 - --version "$POETRY_VERSION"
fi

if [ ! -d "$W/repo/.git" ]; then
    git init -q -b main "$W/repo"
    # A push from the laptop updates the checked-out files (refused if they were changed here).
    git -C "$W/repo" config receive.denyCurrentBranch updateInstead
    echo "Created $W/repo: run scripts/push_code.sh on the laptop, then this script again."
    exit 0
fi
if [ ! -f "$W/repo/pyproject.toml" ]; then
    echo "$W/repo has no code yet: run scripts/push_code.sh on the laptop first."
    exit 0
fi
cd "$W/repo"
poetry env use python3.12
poetry install --with tau2
cp scripts/remote/crontab "$W/crontab"
crontab "$W/crontab"
echo "Done. Checks: nvidia-smi; date; poetry run pytest -q"
