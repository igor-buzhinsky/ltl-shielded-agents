import json
from pathlib import Path

from ltl_shielded_agents.gcs_sync import DirStore, RunSync


def checkpoint(run: Path, step: int, complete: bool = True) -> None:
    d = run / f"checkpoint-{step}"
    d.mkdir(parents=True)
    (d / "adapter_model.safetensors").write_bytes(b"w" * step)
    if complete:
        (d / "trainer_state.json").write_text(json.dumps({"global_step": step}))


class OrderStore(DirStore):
    def __init__(self, root: Path) -> None:
        super().__init__(root)
        self.uploads: list[str] = []
        self.deletes: list[str] = []

    def upload(self, name: str, path: Path) -> None:
        self.uploads.append(name)
        super().upload(name, path)

    def delete(self, name: str) -> None:
        self.deletes.append(name)
        super().delete(name)


def test_push_copies_complete_checkpoints_with_state_last(tmp_path) -> None:
    run = tmp_path / "local" / "r"
    (run / "tb").mkdir(parents=True)
    (run / "config.json").write_text("{}")
    (run / "tb" / "events").write_text("e")
    (run / "wandb").mkdir()
    (run / "wandb" / "x").write_text("x")
    checkpoint(run, 10)
    checkpoint(run, 20, complete=False)
    (run / "incomplete-checkpoint-5-1").mkdir()
    store = OrderStore(tmp_path / "bucket")
    assert RunSync(store, run).push() == 4
    assert store.uploads == [
        "runs/r/config.json",
        "runs/r/tb/events",
        "runs/r/checkpoint-10/adapter_model.safetensors",
        "runs/r/checkpoint-10/trainer_state.json",
    ]


def test_push_sends_only_changes_and_mirrors_rotation(tmp_path) -> None:
    run = tmp_path / "local" / "r"
    checkpoint(run, 10)
    (run / "episodes.jsonl").write_text("a\n")
    store = OrderStore(tmp_path / "bucket")
    sync = RunSync(store, run)
    sync.push()
    assert sync.push() == 0
    with open(run / "episodes.jsonl", "a") as f:
        f.write("b\n")
    checkpoint(run, 20)
    for f in (run / "checkpoint-10").iterdir():
        f.unlink()
    (run / "checkpoint-10").rmdir()
    store.uploads.clear()
    assert sync.push() == 3
    assert store.deletes == [
        "runs/r/checkpoint-10/trainer_state.json",
        "runs/r/checkpoint-10/adapter_model.safetensors",
    ]
    assert sorted(store.sizes("runs/r/")) == [
        "runs/r/checkpoint-20/adapter_model.safetensors",
        "runs/r/checkpoint-20/trainer_state.json",
        "runs/r/episodes.jsonl",
    ]


def test_pull_then_new_process_does_not_resend(tmp_path) -> None:
    run = tmp_path / "a" / "r"
    checkpoint(run, 10)
    store = OrderStore(tmp_path / "bucket")
    RunSync(store, run).push()
    fresh = tmp_path / "b" / "r"
    assert RunSync(store, fresh).pull() == 2
    assert json.loads((fresh / "checkpoint-10" / "trainer_state.json").read_text())
    store.uploads.clear()
    assert RunSync(store, fresh).push() == 0  # a watch process started after the pull


def test_missing_local_folder_never_empties_the_bucket(tmp_path) -> None:
    run = tmp_path / "a" / "r"
    checkpoint(run, 10)
    store = OrderStore(tmp_path / "bucket")
    RunSync(store, run).push()
    RunSync(store, tmp_path / "missing" / "r").push()
    assert store.deletes == []
    assert len(store.sizes("runs/r/")) == 2


def test_nothing_is_pushed_before_the_first_checkpoint(tmp_path) -> None:
    run = tmp_path / "local" / "r"
    run.mkdir(parents=True)
    (run / "episodes_train.jsonl").write_text("{}\n")
    checkpoint(run, 10, complete=False)
    store = OrderStore(tmp_path / "bucket")
    assert RunSync(store, run).push() == 0
    assert store.uploads == []


def test_partial_remote_checkpoint_is_overwritten_not_trusted(tmp_path) -> None:
    store = OrderStore(tmp_path / "bucket")
    stale = tmp_path / "bucket" / "runs" / "r" / "checkpoint-10"
    stale.mkdir(parents=True)
    (stale / "adapter_model.safetensors").write_bytes(b"o" * 10)  # same size, old content
    run = tmp_path / "local" / "r"
    checkpoint(run, 10)
    RunSync(store, run).push()
    assert (stale / "adapter_model.safetensors").read_bytes() == b"w" * 10


def test_folder_without_checkpoints_is_pushed_when_allowed(tmp_path) -> None:
    run = tmp_path / "local" / "eval"
    run.mkdir(parents=True)
    (run / "summary.json").write_text("{}")
    store = OrderStore(tmp_path / "bucket")
    assert RunSync(store, run).push() == 0
    assert RunSync(store, run, needs_checkpoint=False).push() == 1


def test_folder_without_checkpoints_resends_files_of_equal_size(tmp_path) -> None:
    store = OrderStore(tmp_path / "bucket")
    old = tmp_path / "bucket" / "runs" / "eval"
    old.mkdir(parents=True)
    (old / "summary.json").write_text("old")
    run = tmp_path / "local" / "eval"
    run.mkdir(parents=True)
    (run / "summary.json").write_text("new")
    RunSync(store, run, needs_checkpoint=False).push()
    assert (old / "summary.json").read_text() == "new"
