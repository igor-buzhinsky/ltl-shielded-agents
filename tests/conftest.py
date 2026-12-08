"""Fixtures shared by several test modules."""

import asyncio

import pytest
from transformers import AutoTokenizer

from ltl_shielded_agents.rollout import ChatFormat


@pytest.fixture(scope="module")
def fmt() -> ChatFormat:
    """The chat format of Qwen3 (skips the test if the tokenizer is not cached)."""
    try:
        tokenizer = AutoTokenizer.from_pretrained("Qwen/Qwen3-0.6B", local_files_only=True)
    except OSError:
        pytest.skip("Qwen3 tokenizer not in the local cache")
    return ChatFormat(tokenizer)


def pytest_sessionfinish(session: pytest.Session, exitstatus: int) -> None:
    """Puts back asyncio's own `BaseEventLoop.__del__` at the end of the tests.

    τ²-bench replaces it with `_patched_del`, which calls its module global `_original_del`; an
    event loop freed during interpreter shutdown, when that global is already `None`, prints an
    ignored `TypeError` after the test summary. The original is read from the patch's globals,
    so this file does not import τ²-bench.
    """
    patched = asyncio.base_events.BaseEventLoop.__del__
    original = getattr(patched, "__globals__", {}).get("_original_del")
    if original is not None:
        asyncio.base_events.BaseEventLoop.__del__ = original
