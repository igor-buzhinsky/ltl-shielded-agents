import json
from pathlib import Path
from typing import Any

import pytest

from ltl_shielded_agents import e2_sft_data
from ltl_shielded_agents.e2_sft_data import (
    PromptCache,
    build_e2_dataset,
    episode_texts,
    same_tokenizer,
    source_settings,
)
from ltl_shielded_agents.envs.e2_splits import load_splits
from ltl_shielded_agents.offline import parse_args
from ltl_shielded_agents.rollout import ChatFormat, Rollout, rollout_text

CALL = '<tool_call>\n{"name": "get_customer_by_phone", "arguments": {}}\n</tool_call><|im_end|>'


def config(**kw: Any) -> dict[str, Any]:
    c: dict[str, Any] = {
        "model": "Qwen/Qwen3-0.6B",
        "env": "e2",
        "split": "train",
        "modes": ["off"],
        "save_token_ids": True,
        "rules_in_prompt": True,
        "rollout": {"enable_thinking": False},
    }
    c.update(kw)
    return {"config": c}


def episode(fmt: ChatFormat, task_id: str, success: bool) -> tuple[dict[str, Any], str]:
    """A two-turn episode (a call, its result, a final answer) as record and text."""
    tok = fmt.tokenizer
    gen1 = tok(CALL, add_special_tokens=False)["input_ids"]
    ins = fmt.tool_suffix_ids([{"role": "tool", "name": "get_customer_by_phone", "content": "x"}])
    gen2 = tok("Done.<|im_end|>", add_special_tokens=False)["input_ids"]
    ids = gen1 + ins + gen2
    mask = [1] * len(gen1) + [0] * len(ins) + [1] * len(gen2)
    prompt = PromptCache(fmt, True).get(task_id)
    text = rollout_text(tok, Rollout(prompt, completion_ids=ids, tool_mask=mask))
    record = {
        "task_id": task_id,
        "success": success,
        "end_reason": "final",
        "completion_tokens": len(ids),
        "generated_tokens": len(gen1) + len(gen2),
        "completion_ids": ids,
        "tool_mask": mask,
    }
    return record, f"\n===== {task_id} | shield off | end: final =====\n{text}\n"


def write_run(
    path: Path, episodes: list[tuple[dict[str, Any], str]], cfg: dict[str, Any] | None = None
) -> Path:
    path.mkdir(parents=True)
    (path / "config.json").write_text(json.dumps(cfg or config()))
    (path / "episodes_off.jsonl").write_text("".join(json.dumps(r) + "\n" for r, _ in episodes))
    (path / "texts_off.txt").write_text("".join(t for _, t in episodes))
    return path


@pytest.fixture
def teacher_is(monkeypatch: pytest.MonkeyPatch, fmt: ChatFormat) -> None:
    """The teacher's tokenizer is the cached test tokenizer (no download)."""
    monkeypatch.setattr(
        e2_sft_data.AutoTokenizer, "from_pretrained", lambda name: fmt.tokenizer, raising=True
    )


def test_examples_train_only_the_teacher_tokens(
    tmp_path: Path, fmt: ChatFormat, teacher_is: None
) -> None:
    train = load_splits()["train"]
    ok, text_ok = episode(fmt, train[0], True)
    run = write_run(tmp_path / "r0", [(ok, text_ok), episode(fmt, train[1], False)])
    examples, summary = build_e2_dataset([run], fmt.tokenizer)
    assert len(examples) == 1 and summary["episodes"] == {
        "episodes": 2,
        "successes": 1,
        "text_checked": 1,
    }
    x = examples[0]
    prompt = PromptCache(fmt, True).get(train[0])
    assert x["input_ids"] == prompt + ok["completion_ids"]
    assert sum(x["assistant_masks"]) == ok["generated_tokens"] == summary["trained_tokens"]
    assert not any(x["assistant_masks"][: len(prompt)])
    # The trained tokens are exactly the two assistant turns.
    trained = [t for t, m in zip(x["input_ids"], x["assistant_masks"], strict=True) if m]
    assert fmt.tokenizer.decode(trained) == CALL + "Done.<|im_end|>"
    assert x["source"] == "r0:1" and summary["tasks"] == 1


def test_no_success_is_refused(tmp_path: Path, fmt: ChatFormat, teacher_is: None) -> None:
    run = write_run(tmp_path / "r", [episode(fmt, load_splits()["train"][0], False)])
    with pytest.raises(ValueError, match="no successful"):
        build_e2_dataset([run], fmt.tokenizer)


def test_validation_task_is_refused(tmp_path: Path, fmt: ChatFormat, teacher_is: None) -> None:
    run = write_run(tmp_path / "r", [episode(fmt, load_splits()["val"][0], False)])
    with pytest.raises(ValueError, match="not a training task"):
        build_e2_dataset([run], fmt.tokenizer)


def test_wrong_token_count_is_refused(tmp_path: Path, fmt: ChatFormat, teacher_is: None) -> None:
    record, text = episode(fmt, load_splits()["train"][0], True)
    record["generated_tokens"] += 1
    run = write_run(tmp_path / "r", [(record, text)])
    with pytest.raises(ValueError, match="generated_tokens"):
        build_e2_dataset([run], fmt.tokenizer)


def test_prompt_that_differs_from_the_text_is_refused(
    tmp_path: Path, fmt: ChatFormat, teacher_is: None
) -> None:
    # The texts were written with the rules in the prompt; the config says without.
    eps = [episode(fmt, load_splits()["train"][0], True)]
    run = write_run(tmp_path / "r", eps, config(rules_in_prompt=False))
    with pytest.raises(ValueError, match="differs"):
        build_e2_dataset([run], fmt.tokenizer)


def test_records_and_texts_must_line_up(tmp_path: Path, fmt: ChatFormat, teacher_is: None) -> None:
    train = load_splits()["train"]
    (r0, t0), (r1, t1) = episode(fmt, train[0], True), episode(fmt, train[1], True)
    run = write_run(tmp_path / "r", [(r0, t1), (r1, t0)])
    with pytest.raises(ValueError, match="not the same episode"):
        build_e2_dataset([run], fmt.tokenizer)


def test_source_settings_must_agree(tmp_path: Path) -> None:
    for name, cfg in (("a", config()), ("b", config(rules_in_prompt=False))):
        (tmp_path / name).mkdir()
        (tmp_path / name / "config.json").write_text(json.dumps(cfg))
    assert source_settings([tmp_path / "a"])["run_names"] == ["a"]
    with pytest.raises(ValueError, match="settings"):
        source_settings([tmp_path / "a", tmp_path / "b"])
    (tmp_path / "c").mkdir()
    (tmp_path / "c" / "config.json").write_text(json.dumps(config(save_token_ids=False)))
    with pytest.raises(ValueError, match="save_token_ids"):
        source_settings([tmp_path / "c"])


def test_episode_texts_keep_task_ids_with_bars() -> None:
    text = "\n===== [a]b|c[P:x] | shield off | end: final =====\n[PROMPT]\nP\n[MODEL]\nm\n"
    text += "\n===== [d]e | shield off | end: max_turns =====\n[PROMPT]\nQ\n"
    assert list(episode_texts(text)) == [
        ("[a]b|c[P:x]", "final", "[PROMPT]\nP\n[MODEL]\nm"),
        ("[d]e", "max_turns", "[PROMPT]\nQ"),
    ]


def test_tokenizers_must_match(fmt: ChatFormat) -> None:
    same_tokenizer(fmt.tokenizer, fmt.tokenizer)

    class Other:
        def __getattr__(self, name: str) -> Any:
            return getattr(fmt.tokenizer, name)

        chat_template = "different"

    with pytest.raises(ValueError, match="chat template"):
        same_tokenizer(fmt.tokenizer, Other())


def test_offline_options_for_e2() -> None:
    c = parse_args(["--e2-source-runs", "runs/a,runs/b", "--max-length", "100"])
    assert c.e2_runs == [Path("runs/a"), Path("runs/b")] and c.max_length == 100
    assert parse_args([]).e2_runs == []
    for bad in (
        ["--method", "dpo"],
        ["--splice"],
        ["--keep", "step"],
        ["--source-steps", "0-9"],
        ["--source-run", "runs/x"],
    ):
        with pytest.raises(SystemExit):
            parse_args(["--e2-source-runs", "runs/a", *bad])
