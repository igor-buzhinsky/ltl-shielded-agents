# Sourced by job.sh and eval_job.sh on an rrun VM (rrun's fixed image: Ubuntu 22.04, no
# Python 3.12): installs uv, Python 3.12 and the locked environment with vLLM, and sets the
# environment. Needs JOB_NAME, LSA_GIT_COMMIT; defines `stamp`, PY and T0.
UV_VERSION=0.12.21      # same as on the laptop
POETRY_VERSION=2.4.1    # same as on the laptop

stamp() { echo "[job $(date -u +%H:%M:%S)] $*"; }
stamp "$JOB_NAME, attempt ${RRUN_ATTEMPT:-?}, zone ${RRUN_ZONE:-?}, spot ${RRUN_SPOT:-?}, commit $LSA_GIT_COMMIT"
nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader
T0=$(date +%s)

# LSA_LOCAL_TEST=1 (laptop tests only): use the existing .venv instead of installing.
if [ -z "${LSA_LOCAL_TEST:-}" ]; then
    curl -LsSf "https://astral.sh/uv/$UV_VERSION/install.sh" | sh >/dev/null
    export PATH=$HOME/.local/bin:$PATH
    uv python install 3.12 >/dev/null
    uv tool install "poetry==$POETRY_VERSION" >/dev/null
    export POETRY_VIRTUALENVS_IN_PROJECT=true
    poetry env use "$(uv python find 3.12)" >/dev/null
    poetry install --without dev --with vllm --no-interaction >/dev/null
fi
stamp "environment ready after $(( $(date +%s) - T0 )) s"

[ -n "${LSA_LOCAL_TEST:-}" ] || export HF_HOME=$PWD/hf  # a laptop test keeps its model cache
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True TRL_EXPERIMENTAL_SILENCE=1
PY=.venv/bin/python
