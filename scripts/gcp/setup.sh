# Sourced by job.sh and eval_job.sh on an rrun VM (rrun's fixed image: Ubuntu 22.04, no
# Python 3.12): installs uv, Python 3.12 and the locked environment with vLLM and τ²-bench, and sets the
# environment. Needs JOB_NAME, LSA_GIT_COMMIT; defines `stamp`, PY and T0.
UV_VERSION=0.12.21      # laptop had this version at B3
POETRY_VERSION=2.4.1    # reads the lock of Poetry 2.5.2 (lock-version 2.1), checked 06.12.2026

stamp() { echo "[job $(date -u +%H:%M:%S)] $*"; }
stamp "$JOB_NAME, attempt ${RRUN_ATTEMPT:-?}, spot ${RRUN_SPOT:-?}, commit $LSA_GIT_COMMIT"
nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader
T0=$(date +%s)

# LSA_LOCAL_TEST=1 (laptop tests only): use the existing .venv instead of installing.
if [ -z "${LSA_LOCAL_TEST:-}" ]; then
    curl -LsSf "https://astral.sh/uv/$UV_VERSION/install.sh" | sh >/dev/null
    export PATH=$HOME/.local/bin:$PATH
    uv python install 3.12 >/dev/null
    uv tool install "poetry==$POETRY_VERSION" >/dev/null
    export POETRY_VIRTUALENVS_IN_PROJECT=true
    # The install's output goes to a file, printed only if the install fails, and a failed
    # install is tried once more: 3 of 18 job attempts of 17.-18.12.2026 stopped here with
    # exit 1 and no message (the output was discarded).
    install_env() {
        poetry env use "$(uv python find 3.12)" && \
            poetry install --without dev --with vllm,tau2 --no-interaction
    }
    if ! install_env >install.log 2>&1; then
        stamp "install failed; its last lines:"
        tail -n 50 install.log
        stamp "trying the install once more"
        if ! install_env >install.log 2>&1; then
            stamp "install failed again; its last lines:"
            tail -n 50 install.log
            exit 1
        fi
    fi
fi
PY=.venv/bin/python
# Versions and a GPU matrix product (bf16 through cuBLASLt): a broken install fails here.
$PY -X faulthandler scripts/gcp/env_check.py || { stamp "environment check failed"; exit 1; }
stamp "environment ready after $(( $(date +%s) - T0 )) s"

[ -n "${LSA_LOCAL_TEST:-}" ] || export HF_HOME=$PWD/hf  # a laptop test keeps its model cache
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True TRL_EXPERIMENTAL_SILENCE=1
# vLLM's default FlashInfer top-k/top-p sampler compiles a kernel at first use, which needs
# ninja and the CUDA compiler (not on the VM; job j-ac5sdhcdju failed on it, 06.12.2026).
# vLLM's own top-k/top-p code (Triton on CUDA) draws from the same distribution and needs no
# separate build.
export VLLM_USE_FLASHINFER_SAMPLER=0
# vLLM's engine runs in a child process whose output goes to a pipe; without this its log lines
# (kernel choice, KV cache size) can be lost from the job log when the process is stopped.
export PYTHONUNBUFFERED=1
# A segmentation fault prints the Python stack (job j-ew9qde6ens died with exit 139 and no trace).
export PYTHONFAULTHANDLER=1
