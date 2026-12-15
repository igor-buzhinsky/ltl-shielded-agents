#!/bin/bash
# Installs the environment on a GCP spot VM and runs its check (scripts/gcp/env_check.py, run by
# setup.sh), nothing else: a short job to test a change of the lock file or of setup.sh.
# Started by `JOB=env_check_job scripts/gcp/launch.sh <name>`.
set -euo pipefail
: "${LSA_GIT_COMMIT:?}"
JOB_NAME="environment check $1"
# shellcheck source=scripts/gcp/setup.sh
. scripts/gcp/setup.sh
# One folder per GPU library package means one installed version (the job log should also show
# no "Installing … over existing file" lines for these libraries).
ls .venv/lib/python3.12/site-packages | grep -E "^nvidia_(cublas|cuda_nvrtc)-" || true
stamp "done after $(( $(date +%s) - T0 )) s"
