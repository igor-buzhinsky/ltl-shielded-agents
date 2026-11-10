#!/bin/sh
# Zero-shot E1 evaluations of block B1b (docs/TASK_3.md, item 4), run one after another on the
# laptop GPU. Validation split, first 100 tasks, shield off and on. Sampling settings are the
# ones Qwen recommends for Qwen3 (thinking: T=0.6, top-p 0.95; non-thinking: T=0.7, top-p 0.8;
# top-k 20). Batch sizes are the largest that fit in 4 GB.
set -e
cd "$(dirname "$0")/.."
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True
N=100
poetry run lsa-eval --run-name zs-qwen3-0.6b-nothink --n-tasks $N --batch-size 8 \
    --modes off block_warn block_hint --max-completion-length 2048 --max-new-tokens-per-turn 1024
poetry run lsa-eval --run-name zs-qwen3-1.7b-4bit-nothink --model Qwen/Qwen3-1.7B --quant4 \
    --n-tasks $N --batch-size 6 --modes off block_warn block_hint \
    --max-completion-length 2048 --max-new-tokens-per-turn 1024
poetry run lsa-eval --run-name zs-qwen3-0.6b-think --n-tasks $N --batch-size 3 --thinking \
    --temperature 0.6 --top-p 0.95 --max-completion-length 4096 --max-new-tokens-per-turn 4096
poetry run lsa-eval --run-name zs-qwen3-1.7b-4bit-think --model Qwen/Qwen3-1.7B --quant4 \
    --n-tasks $N --batch-size 3 --thinking \
    --temperature 0.6 --top-p 0.95 --max-completion-length 4096 --max-new-tokens-per-turn 4096
