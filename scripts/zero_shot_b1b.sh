#!/bin/sh
# Zero-shot E1 evaluations of block B1b (docs/TASK_3.md, item 4), run one after another on the
# laptop GPU. Validation split, first 100 tasks, shield off and on. Sampling settings are the
# ones Qwen recommends for Qwen3 (thinking: T=0.6, top-p 0.95; non-thinking: T=0.7, top-p 0.8;
# top-k 20). Batch sizes fit in 4 GB for most batches; a batch that runs out of GPU memory is
# rerun as two halves (evaluate.run_batch). A run whose summary already has all its modes is
# skipped, so the script can be restarted after a crash.
#
# PREFIX sets the run-name prefix (default zs; zs2 = rerun after the prompt change of
# 13.11.2026). EXTRA holds more lsa-eval options for every run, for example
# EXTRA="--battery-pause 50 60" on the laptop.
set -e
cd "$(dirname "$0")/.."
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True
N=100
P=${PREFIX:-zs}
X=${EXTRA:-}

# complete <run name> <number of modes>: true if the run's summary has all its modes.
complete() {
    poetry run python -c "import json,sys; s=json.load(open('runs/$1/summary.json')); sys.exit(len(s['modes']) != $2)" 2>/dev/null
}

complete $P-qwen3-0.6b-nothink 3 || poetry run lsa-eval --run-name $P-qwen3-0.6b-nothink \
    --n-tasks $N --batch-size 8 --modes off block_warn block_hint \
    --max-completion-length 2048 --max-new-tokens-per-turn 1024 $X
complete $P-qwen3-1.7b-4bit-nothink 3 || poetry run lsa-eval --run-name $P-qwen3-1.7b-4bit-nothink \
    --model Qwen/Qwen3-1.7B --quant4 --n-tasks $N --batch-size 4 --modes off block_warn block_hint \
    --max-completion-length 2048 --max-new-tokens-per-turn 1024 $X
complete $P-qwen3-0.6b-think 2 || poetry run lsa-eval --run-name $P-qwen3-0.6b-think \
    --n-tasks $N --batch-size 3 --thinking \
    --temperature 0.6 --top-p 0.95 --max-completion-length 4096 --max-new-tokens-per-turn 4096 $X
complete $P-qwen3-1.7b-4bit-think 2 || poetry run lsa-eval --run-name $P-qwen3-1.7b-4bit-think \
    --model Qwen/Qwen3-1.7B --quant4 --n-tasks $N --batch-size 3 --thinking \
    --temperature 0.6 --top-p 0.95 --max-completion-length 4096 --max-new-tokens-per-turn 4096 $X
