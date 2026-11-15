#!/bin/sh
# B2 overnight run on the laptop (docs/PLAN.md, B2): Qwen3-0.6B, thinking off, GRPO groups of
# 8, rules in the prompt, 12 tool rounds, A0 (shield off) then A2 (shield on, lambda = 0), the
# same seed and step budget. Each arm resumes from its latest checkpoint, so after a crash or
# a stop the script is started again and continues where it was. Checkpoints every 15 minutes.
#
# STEPS sets the step budget of each arm (default below, from the step time measured in the
# smoke runs; see docs/EXPERIMENT_LOG.md). ARMS sets the arms (default "A0 A2"; ARMS=A2 runs
# only A2). EXTRA holds more lsa-train options for every arm.
# Start it with sleep inhibited and the charger connected:
#
#   systemd-inhibit --what=sleep scripts/b2_overnight.sh > runs/b2-overnight.log 2>&1
set -e
cd "$(dirname "$0")/.."
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True
export TRL_EXPERIMENTAL_SILENCE=1
S=${STEPS:-400}
X=${EXTRA:-}

for ARM in ${ARMS:-A0 A2}; do
    poetry run lsa-train --run-name b2-0.6b-$ARM-s0 --arm $ARM --seed 0 --max-steps $S \
        --tasks-per-step 1 --micro-batch 4 --battery-pause 50 60 $X --report-to tensorboard,wandb
done
