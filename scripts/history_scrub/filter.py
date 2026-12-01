"""Rewrite the git history with `rules.Scrubber` (used once on 01.12.2026; see `rules.py`).

Text files: every version that is not in HEAD is masked. PDFs: a version whose text still
matches a sensitive pattern is replaced by `placeholder.pdf` (built from `placeholder.typ`).
HEAD stays byte for byte as it is. Run it on a fresh clone first and check with `check.py`:

    uv run --no-project --with git-filter-repo python scripts/history_scrub/filter.py \
        <private rules file> placeholder.pdf

git-filter-repo removes the `origin` remote; add it again afterwards.
"""

import subprocess
import sys

import git_filter_repo as fr  # only in the `uv run --with` environment, not in the project
from rules import Scrubber


def main() -> None:
    """Run the rewrite in the current repository."""
    scrubber = Scrubber(sys.argv[1])
    placeholder = open(sys.argv[2], "rb").read()
    tree = subprocess.run(
        ["git", "ls-tree", "-r", "HEAD"], capture_output=True, text=True, check=True
    ).stdout
    head_blobs = {line.split()[2].encode() for line in tree.splitlines()}
    stats = {"text": 0, "pdf": 0}

    def blob_callback(blob, metadata) -> None:
        """Mask one blob."""
        if blob.original_id in head_blobs:
            return
        data = blob.data
        if data.startswith(b"%PDF"):
            pdf = subprocess.run(["pdftotext", "-", "-"], input=data, capture_output=True).stdout
            if scrubber.leaks(pdf.decode("utf-8", "replace")):
                blob.data = placeholder
                stats["pdf"] += 1
            return
        if b"\0" in data:
            return
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError:
            return
        new = scrubber.scrub(text)
        if new != text:
            blob.data = new.encode("utf-8")
            stats["text"] += 1

    def message_callback(message: bytes) -> bytes:
        """Clean one commit message."""
        for old, new in scrubber.messages:
            message = message.replace(old, new)
        return message

    args = fr.FilteringOptions.parse_args(["--force"])
    fr.RepoFilter(args, blob_callback=blob_callback, message_callback=message_callback).run()
    print("replaced:", stats)


if __name__ == "__main__":
    main()
