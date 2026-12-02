# RTX 5090 container: setup and nightly runs

Terms and facts: `docs/PLAN.md`, section 3.3. In short: an isolated Docker container with
the GPU, root over ssh via Tailscale, everything kept under `/work`; our jobs run on Helsinki
time. **GPU use only 01:00–07:00 Helsinki time** (winter time, UTC+2, until 28.03.2027), plus
one agreed daytime session of up to 30 minutes.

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

* `. /work/env.sh && date` shows Helsinki time (UTC+2); the cron daemon may run on another
  zone, which the double start time in `scripts/remote/crontab` covers;
* `poetry run pytest -q` passes (CPU only, no GPU needed);
* vLLM: not in `pyproject.toml` yet (it pins its own torch); choose a version that fits torch
  2.15 + CUDA 13.2 and install it into `/work/repo/.venv` (block B3).

After a container rebuild, run `bootstrap.sh` again: it installs the lost apt packages
(`tzdata` among them; check `ls /usr/share/zoneinfo/Europe/Helsinki`), then restart cron
(`service cron restart`), so that the daemon does not run on UTC. The environment and runs in
`/work` stay.

## Every day

* New code: commit on the laptop, `scripts/push_code.sh`.
* Queue: `/work/queue.txt`, one run per line with its `lsa-train` options, for example
  `--run-name b4-1.7b-A2-s0 --model Qwen/Qwen3-1.7B --arm A2 --seed 0 --max-steps 300 --report-to tensorboard,wandb`.
  Every night the queue is read from the top; finished runs (`done.json`) are skipped,
  stopped runs resume from their last checkpoint.
* Cron starts `lsa-night /work/queue.txt` at 01:00 Helsinki time. Each run saves and stops
  before 06:45; a run still going gets SIGTERM at 06:47 and SIGKILL at 06:57. If the first
  start's queue ends before the second start, the second one retries failed runs. Logs:
  `/work/logs/night-<date>.log` (queue) and `/work/repo/runs/<run>.log` (each run).
* Copy back: `scripts/pull_runs.sh` (by hand, or every 30 minutes with the timer in
  `scripts/systemd/`).

## Daytime test session (owner present)

A short window with a small run, to see the start, the stop by `--stop-at`, the SIGTERM
path and the resume, for example for 21:00–21:30 Helsinki time:

```sh
.venv/bin/lsa-night /work/queue-test.txt --start 21:00 --stop 21:20 --min-minutes 5
```

Stop everything that uses the GPU at the agreed end of the session (`nvidia-smi` cannot list
processes in this setup; use `ps`).
