# RTX 5090 container: setup and nightly runs

Terms and facts: `docs/PLAN.md`, section 3.3. In short: an isolated Docker container with
the GPU, root over ssh via Tailscale, everything kept under `/work`, clock on UTC+3. **GPU use only 02:00–08:00 UTC+3**, plus one agreed daytime session of up to 30 minutes.

## Laptop: ssh alias

Add to `~/.ssh/config` (the name and fingerprint come from the owner; compare the
fingerprint on the first connection):

```
Host lsa-gpu
    HostName <container-name>.<tailnet>.ts.net
    User root
    IdentityFile ~/.ssh/gpu5090
    IdentitiesOnly yes
```

All laptop scripts use this alias (or the one in `LSA_GPU_HOST`).

## First setup (no GPU needed, any time of day)

```sh
scp scripts/remote/bootstrap.sh lsa-gpu:/work/      # once
ssh lsa-gpu sh /work/bootstrap.sh                   # apt packages, Poetry, empty /work/repo
scripts/push_code.sh                                # laptop: send the current commit
ssh lsa-gpu sh /work/repo/scripts/remote/bootstrap.sh   # Poetry environment, crontab
```

Then on the machine: put `WANDB_API_KEY` in `/work/env.sh`, and check:

* `date` shows UTC+3, and the cron daemon uses it too (`cat /etc/timezone`, `ls -l /etc/localtime`);
* `poetry run pytest -q` passes (CPU only, no GPU needed);
* vLLM: not in `pyproject.toml` yet (it pins its own torch); choose a version that fits torch
  2.15 + CUDA 13.2 and install it into `/work/repo/.venv` (block B3).

After a container rebuild, run `bootstrap.sh` again: it installs the lost apt packages; the
environment and runs in `/work` stay.

## Every day

* New code: commit on the laptop, `scripts/push_code.sh`.
* Queue: `/work/queue.txt`, one run per line with its `lsa-train` options, for example
  `--run-name b4-1.7b-A2-s0 --model Qwen/Qwen3-1.7B --arm A2 --seed 0 --max-steps 300 --report-to tensorboard,wandb`.
  Every night the queue is read from the top; finished runs (`done.json`) are skipped,
  stopped runs resume from their last checkpoint.
* Cron starts `lsa-night /work/queue.txt` at 02:00 UTC+3. Each run saves and stops before
  07:45 UTC+3; a run still going gets SIGTERM at 07:47 and SIGKILL at 07:57. Logs:
  `/work/logs/night-<date>.log` (queue) and `/work/repo/runs/<run>.log` (each run).
* Copy back: `scripts/pull_runs.sh` (by hand, or every 30 minutes with the timer in
  `scripts/systemd/`).

## Daytime test session (owner present)

A short window with a small run, to see the start, the stop by `--stop-at`, the SIGTERM
path and the resume, for example for 22:00–22:30 UTC+3:

```sh
.venv/bin/lsa-night /work/queue-test.txt --start 22:00 --stop 22:20 --min-minutes 5
```

Stop everything that uses the GPU at the agreed end of the session (`nvidia-smi` cannot list
processes in this setup; use `ps`).
