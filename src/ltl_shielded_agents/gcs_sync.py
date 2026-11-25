"""Copy a run folder to and from a GCS bucket, for GCP spot runs (docs/PLAN.md, 3.3).

An rrun job starts every attempt in a fresh folder on a fresh machine, so the run folder lives
in the bucket under `runs/<run_name>/`: `pull` copies it to the machine at the start, `push`
(also every few minutes with `watch`) copies new and changed files back.

A spot machine can disappear in the middle of an upload, so the bucket must never hold a
checkpoint that looks complete but is not. A checkpoint counts as complete when its
`trainer_state.json` is valid (`window.is_complete`), so `push` uploads only complete local
checkpoints, and that file last. Checkpoints deleted locally by the trainer's rotation are
deleted in the bucket only after the newest local checkpoint is up (`trainer_state.json`
first).
`incomplete-checkpoint-*` folders and `wandb/` (W&B keeps its own copy) are not copied.
Nothing is copied before the run has its first complete checkpoint: an attempt that dies
earlier starts again from step 0, and its episode logs must not come back with the next pull.

Credentials: the JSON key of the bucket's service account in the environment variable
`LSA_GCS_KEY` (rrun's `--secret`); without it, the default Google credentials.
"""

from __future__ import annotations

import argparse
import json
import os
import signal
import sys
import time
from collections.abc import Iterator
from pathlib import Path
from typing import Any, Protocol

from google.cloud import storage

from ltl_shielded_agents.window import CHECKPOINT_RE, is_complete, last_complete_checkpoint

STATE_FILE = "trainer_state.json"
SKIPPED_TOP = ("wandb",)


class Store(Protocol):
    """The few bucket operations we need (a local folder stands in for tests)."""

    def sizes(self, prefix: str) -> dict[str, int]:
        """Names and sizes of the objects under `prefix`."""
        ...

    def upload(self, name: str, path: Path) -> None:
        """Uploads a file as object `name`."""
        ...

    def download(self, name: str, path: Path) -> None:
        """Downloads object `name` into a file."""
        ...

    def delete(self, name: str) -> None:
        """Deletes object `name` (no error if it is gone)."""
        ...


class GcsStore:
    """A GCS bucket.

    :param bucket: Bucket name without `gs://`.
    :param client: A storage client; by default one from `LSA_GCS_KEY` or the default
        credentials.
    """

    def __init__(self, bucket: str, client: Any = None) -> None:
        if client is None:
            key = os.environ.get("LSA_GCS_KEY")
            if key:
                client = storage.Client.from_service_account_info(json.loads(key))
            else:
                client = storage.Client()
        self.bucket = client.bucket(bucket)
        self.client = client

    def sizes(self, prefix: str) -> dict[str, int]:
        """Names and sizes of the objects under `prefix`."""
        return {b.name: b.size for b in self.client.list_blobs(self.bucket, prefix=prefix)}

    def upload(self, name: str, path: Path) -> None:
        """Uploads a file as object `name`."""
        self.bucket.blob(name).upload_from_filename(str(path))

    def download(self, name: str, path: Path) -> None:
        """Downloads object `name` into a file."""
        path.parent.mkdir(parents=True, exist_ok=True)
        self.bucket.blob(name).download_to_filename(str(path))

    def delete(self, name: str) -> None:
        """Deletes object `name` (no error if it is gone)."""
        blob = self.bucket.blob(name)
        try:
            blob.delete()
        except Exception as e:  # google.api_core.exceptions.NotFound
            if type(e).__name__ != "NotFound":
                raise


class DirStore:
    """A local folder used as a bucket (for tests).

    :param root: The folder.
    """

    def __init__(self, root: Path) -> None:
        self.root = root

    def sizes(self, prefix: str) -> dict[str, int]:
        """Names and sizes of the objects under `prefix`."""
        files = (p for p in self.root.rglob("*") if p.is_file())
        found = {p.relative_to(self.root).as_posix(): p.stat().st_size for p in files}
        return {n: size for n, size in sorted(found.items()) if n.startswith(prefix)}

    def upload(self, name: str, path: Path) -> None:
        """Uploads a file as object `name`."""
        target = self.root / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(path.read_bytes())

    def download(self, name: str, path: Path) -> None:
        """Downloads object `name` into a file."""
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes((self.root / name).read_bytes())

    def delete(self, name: str) -> None:
        """Deletes object `name` (no error if it is gone)."""
        (self.root / name).unlink(missing_ok=True)


class RunSync:
    """Keeps one run folder and its copy in the bucket in step (see the module docstring).

    :param store: The bucket.
    :param run_dir: The local run folder; its copy is `runs/<run_dir.name>/`.
    :param needs_checkpoint: Push nothing before the first complete checkpoint (training
        runs); `False` for folders without checkpoints, such as evaluations.
    """

    def __init__(self, store: Store, run_dir: Path, needs_checkpoint: bool = True) -> None:
        self.store = store
        self.run_dir = run_dir
        self.needs_checkpoint = needs_checkpoint
        self.prefix = f"runs/{run_dir.name}/"
        self.sent: dict[str, tuple[int, int]] = {}  # relative path -> (size, mtime) sent

    def _stamp(self, path: Path) -> tuple[int, int]:
        """Size and modification time of a file."""
        st = path.stat()
        return (st.st_size, st.st_mtime_ns)

    def pull(self) -> int:
        """Copies the bucket's copy of the run into the (empty or missing) run folder.

        :returns: Number of files copied.
        """
        n = 0
        for name in self.store.sizes(self.prefix):
            rel = name[len(self.prefix) :]
            path = self.run_dir / rel
            self.store.download(name, path)
            self.sent[rel] = self._stamp(path)
            n += 1
        return n

    def _local_files(self) -> Iterator[tuple[str, Path]]:
        """Files to copy, in upload order.

        Plain files first, then each complete checkpoint with its `trainer_state.json` last.
        """
        if not self.run_dir.is_dir():
            return
        if self.needs_checkpoint and last_complete_checkpoint(self.run_dir) is None:
            return
        for p in sorted(self.run_dir.iterdir()):
            if p.name in SKIPPED_TOP or p.name.startswith("incomplete-"):
                continue
            if CHECKPOINT_RE.match(p.name) and p.is_dir():
                continue
            if p.is_file():
                yield p.name, p
            elif p.is_dir():
                for f in sorted(p.rglob("*")):
                    if f.is_file():
                        yield f.relative_to(self.run_dir).as_posix(), f
        checkpoints = [
            p
            for p in self.run_dir.iterdir()
            if CHECKPOINT_RE.match(p.name) and p.is_dir() and is_complete(p)
        ]
        for ckpt in sorted(checkpoints, key=lambda p: int(p.name.split("-")[1])):
            files = sorted(f for f in ckpt.rglob("*") if f.is_file())
            for f in sorted(files, key=lambda f: f.name == STATE_FILE):
                yield f.relative_to(self.run_dir).as_posix(), f

    def push(self) -> int:
        """Uploads new and changed files, then deletes checkpoints that are gone locally.

        A file this object has not sent yet is skipped if the bucket has it with the same size
        (a `watch` process starts after `pull` ran in another process). Inside a checkpoint
        this shortcut holds only if the bucket's copy of that checkpoint is complete: a partial
        copy left by a lost attempt may have files of the same size but other content. A file
        that disappears during the upload (checkpoint rotation) is skipped; the next push
        deals with the new state.

        :returns: Number of files uploaded.
        """
        n = 0
        remote = self.store.sizes(self.prefix)
        for rel, path in self._local_files():
            try:
                stamp = self._stamp(path)
                if self.sent.get(rel) == stamp:
                    continue
                top = rel.split("/", 1)[0]
                # A folder without checkpoints (an evaluation run again under the same name)
                # may have new files of the old size: send everything.
                trusted = self.needs_checkpoint and (
                    not CHECKPOINT_RE.match(top) or f"{self.prefix}{top}/{STATE_FILE}" in remote
                )
                if rel not in self.sent and trusted and remote.get(self.prefix + rel) == stamp[0]:
                    self.sent[rel] = stamp
                    continue
                self.store.upload(self.prefix + rel, path)
            except FileNotFoundError:
                continue
            self.sent[rel] = stamp
            n += 1
        self._delete_rotated(remote)
        return n

    def _delete_rotated(self, remote: dict[str, int]) -> None:
        """Deletes the bucket's checkpoints that no longer exist locally.

        :param remote: The bucket's objects before this push (newer uploads are never old
            checkpoints).
        """
        # Only when the newest local checkpoint is safely in the bucket: a missing or empty
        # local folder must never empty the bucket.
        latest = last_complete_checkpoint(self.run_dir)
        if latest is None or f"{latest.name}/{STATE_FILE}" not in self.sent:
            return
        by_ckpt: dict[str, list[str]] = {}
        for name in remote:
            top = name[len(self.prefix) :].split("/", 1)[0]
            if CHECKPOINT_RE.match(top):
                by_ckpt.setdefault(top, []).append(name)
        for ckpt, names in by_ckpt.items():
            if (self.run_dir / ckpt).is_dir():
                continue
            for name in sorted(names, key=lambda n: not n.endswith("/" + STATE_FILE)):
                self.store.delete(name)
                self.sent.pop(name[len(self.prefix) :], None)


def watch(sync: RunSync, every: float) -> None:
    """Pushes every `every` seconds until SIGTERM or SIGINT.

    :param sync: The run.
    :param every: Seconds between pushes.
    """
    stop = {"now": False}

    def handler(*_: Any) -> None:
        stop["now"] = True

    signal.signal(signal.SIGTERM, handler)
    signal.signal(signal.SIGINT, handler)
    while not stop["now"]:
        try:
            n = sync.push()
            if n:
                print(f"gcs_sync: pushed {n} files", flush=True)
        except Exception as e:  # a failed push is retried at the next one
            print(f"gcs_sync: push failed: {e}", file=sys.stderr, flush=True)
        end = time.monotonic() + every
        while not stop["now"] and time.monotonic() < end:
            time.sleep(1)


def main(argv: list[str] | None = None) -> int:
    """Command line: `python -m ltl_shielded_agents.gcs_sync pull|push|watch`.

    :param argv: Arguments without the program name. `None` reads `sys.argv`.
    :returns: Process exit code (0).
    """
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("action", choices=["pull", "push", "watch"])
    p.add_argument("--bucket", required=True, help="Bucket name without gs://")
    p.add_argument("--run-dir", type=Path, required=True)
    p.add_argument("--every", type=float, default=120.0, help="Seconds between pushes (watch).")
    p.add_argument(
        "--no-checkpoints", action="store_true", help="The folder has no checkpoints (evaluation)."
    )
    a = p.parse_args(argv)
    sync = RunSync(GcsStore(a.bucket), a.run_dir, needs_checkpoint=not a.no_checkpoints)
    if a.action in ("pull", "push"):
        n = 0
        for tries in range(1, 4):  # GCS errors are often transient
            try:
                n = sync.pull() if a.action == "pull" else sync.push()
                break
            except Exception as e:
                if tries == 3:
                    raise
                print(f"gcs_sync: {a.action} failed ({e}); trying again", flush=True)
                time.sleep(10 * tries)
        print(f"gcs_sync: {a.action}: {n} files, {a.run_dir}", flush=True)
    else:
        watch(sync, a.every)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
