"""List the numbers that differ between two builds of the paper.

A fix of the paper's wording must not change a number by accident. This script compares the
text of two PDFs (old and new build) as bags of numbers and prints every number whose count
changed, with the lines around it. Moving a sentence changes no count, so only real changes
(and a few layout effects, such as a new table number or a renumbered citation) are listed.

Limits: the check sees digits only. It does not see number words ("nine", "two-thirds"), two
values that changed places, or a changed unit next to an unchanged number. The diff of the
source must be read for these.

Usage::

    git show <commit>:docs/paper/main.pdf > /tmp/old.pdf
    poetry run python scripts/paper_number_diff.py /tmp/old.pdf docs/paper/main.pdf

The exit code is 0 when no number changed and 1 otherwise.
"""

import argparse
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

# A number: digits with an optional decimal part and an optional percent sign. A minus sign
# (the PDF's minus or a hyphen) belongs to it only at the start of a line or after a space,
# "/", "[" or "(": so "10/21/-4" has a negative number, and "Qwen3-4B" and "5-7" have none.
NUMBER = re.compile(r"(?:(?<![^\s/\[(])[\u2212-])?\d+(?:\.\d+)?%?")
# A line that holds only digits. It is a page number when it is the last line of its page;
# elsewhere it is a table cell, which `pdftotext` puts on a line of its own.
LONE_INTEGER = re.compile(r"^\s*\d+\s*$")


def pdf_text(path: Path) -> str:
    """Return the text of a PDF as `pdftotext` gives it.

    :param path: The PDF file.
    :returns: Its text, pages joined.
    :raises subprocess.CalledProcessError: If `pdftotext` fails.
    """
    result = subprocess.run(
        ["pdftotext", str(path), "-"], check=True, capture_output=True, text=True
    )
    return result.stdout


def content_lines(text: str) -> list[str]:
    """Return the lines of the text without the page numbers.

    :param text: The text of a PDF, pages separated by form feeds.
    :returns: The non-empty lines, without a lone integer at the end of a page.
    """
    lines = []
    for page in text.split("\f"):
        page_lines = [line for line in page.splitlines() if line.strip()]
        if page_lines and LONE_INTEGER.match(page_lines[-1]):
            page_lines.pop()
        lines.extend(page_lines)
    return lines


def numbers_in(line: str) -> list[str]:
    """Return the numbers of a line, each with one form of the minus sign.

    :param line: One line of text.
    :returns: The number tokens in order.
    """
    return [token.replace("\u2212", "-") for token in NUMBER.findall(line)]


def count_numbers(lines: list[str]) -> Counter[str]:
    """Count how often each number occurs.

    :param lines: Lines from `content_lines`.
    :returns: The count of each number token.
    """
    counts: Counter[str] = Counter()
    for line in lines:
        counts.update(numbers_in(line))
    return counts


def changed_numbers(old: Counter[str], new: Counter[str]) -> dict[str, tuple[int, int]]:
    """Return the numbers whose count differs between the two builds.

    :param old: Counts of the old build.
    :param new: Counts of the new build.
    :returns: For each changed number, its count in the old and in the new build.
    """
    return {
        token: (old[token], new[token])
        for token in sorted(set(old) | set(new))
        if old[token] != new[token]
    }


def lines_with(
    lines: list[str], token: str, limit: int, other: list[str] | None = None
) -> list[str]:
    """Return lines that hold the number as a whole token.

    Lines that the other build does not have come first, because they are the likely place of
    the change.

    :param lines: Lines from `content_lines`.
    :param token: The number to look for.
    :param limit: The largest number of lines to return.
    :param other: The lines of the other build, if the order should prefer lines it lacks.
    :returns: The stripped lines, at most `limit`.
    """
    found = [line.strip() for line in lines if token in numbers_in(line)]
    if other is not None:
        known = {line.strip() for line in other}
        found = [line for line in found if line not in known] + [
            line for line in found if line in known
        ]
    return found[:limit]


def main() -> int:
    """Compare two PDFs and print the changed numbers.

    :returns: 0 when no number changed, 1 otherwise.
    """
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("old", type=Path, help="PDF of the old build")
    parser.add_argument("new", type=Path, help="PDF of the new build")
    parser.add_argument("--context", type=int, default=3, help="lines shown per number and build")
    args = parser.parse_args()

    old_lines = content_lines(pdf_text(args.old))
    new_lines = content_lines(pdf_text(args.new))
    changed = changed_numbers(count_numbers(old_lines), count_numbers(new_lines))
    if not changed:
        print("No number changed.")
        return 0
    print(f"{len(changed)} numbers changed (count in the old build -> count in the new build):")
    for token, (before, after) in changed.items():
        print(f"\n{token}: {before} -> {after}")
        for line in lines_with(old_lines, token, args.context, new_lines):
            print(f"  old: {line}")
        for line in lines_with(new_lines, token, args.context, old_lines):
            print(f"  new: {line}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
