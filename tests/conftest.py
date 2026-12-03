"""Fixtures shared by several test modules."""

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
