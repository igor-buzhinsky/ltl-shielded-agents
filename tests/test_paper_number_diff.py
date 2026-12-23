"""Tests of `scripts/paper_number_diff.py`: which numbers count as changed."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))

from paper_number_diff import (  # noqa: E402  (after the path of the scripts)
    changed_numbers,
    content_lines,
    count_numbers,
    lines_with,
)


def counts(text: str):
    return count_numbers(content_lines(text))


def test_moved_sentence_changes_nothing():
    old = "The gap was 0.378 in six seeds.\nThe cost removed 64% of it."
    new = "The cost removed 64% of it.\nThe gap was 0.378 in six seeds."
    assert changed_numbers(counts(old), counts(new)) == {}


def test_changed_number_is_listed_with_both_counts():
    old = "The gap was 0.378 [0.274, 0.481]."
    new = "The gap was 0.38 [0.274, 0.481]."
    assert changed_numbers(counts(old), counts(new)) == {"0.378": (1, 0), "0.38": (0, 1)}


def test_dropped_repeat_is_listed():
    old = "158 examples here.\n158 examples there."
    new = "158 examples here."
    assert changed_numbers(counts(old), counts(new)) == {"158": (2, 1)}


def test_percent_is_part_of_the_number():
    assert changed_numbers(counts("64 of them"), counts("64% of them")) == {
        "64": (1, 0),
        "64%": (0, 1),
    }


def test_page_number_at_the_end_of_a_page_is_ignored():
    old = "The gap was 0.378.\n12\n\x0cNext page.\n13\n\x0c"
    new = "The gap was 0.378.\n13\n\x0cNext page.\n14\n\x0c"
    assert changed_numbers(counts(old), counts(new)) == {}


def test_lone_table_cell_is_kept():
    old = "Joint\n50\nSuccess\n"
    new = "Joint\n51\nSuccess\n"
    assert changed_numbers(counts(old), counts(new)) == {"50": (1, 0), "51": (0, 1)}


def test_sign_change_is_listed():
    old = "10/21/\u22124 and [\u221236, \u22128]"
    new = "10/21/4 and [\u221236, \u22128]"
    assert changed_numbers(counts(old), counts(new)) == {"-4": (1, 0), "4": (0, 1)}


def test_hyphen_inside_a_name_or_range_is_no_sign():
    assert counts("Qwen3-4B took 5-7 hours") == {"3": 1, "4": 1, "5": 1, "7": 1}


def test_integer_interval_and_citation_numbers_are_counted():
    old = "between [12, 15] as shown [3]"
    new = "between [13, 19] as shown [3]"
    assert set(changed_numbers(counts(old), counts(new))) == {"12", "15", "13", "19"}


def test_interval_in_brackets_is_kept():
    assert counts("0.167 [0.094, 0.239]")["0.094"] == 1


def test_lines_with_matches_whole_numbers_only():
    lines = content_lines("a gap of 0.16\na gap of 0.165\n16 tasks")
    assert lines_with(lines, "0.16", 5) == ["a gap of 0.16"]


def test_lines_missing_in_the_other_build_come_first():
    old = content_lines("gap 0.16 kept\ngap 0.16 changed here")
    new = content_lines("gap 0.16 kept\ngap 0.17 changed here")
    assert lines_with(old, "0.16", 1, new) == ["gap 0.16 changed here"]
