"""Check a repository's history for sensitive patterns left (see `rules.py`).

Usage, inside the repository: python3 scripts/history_scrub/check.py <private rules file>
Prints every match in any blob reachable from any ref (PDFs through pdftotext) and in the
commit messages; prints "clean" when there is none.
"""

import subprocess
import sys

from rules import Scrubber


def git(*args: str) -> bytes:
    """Run git and return its output.

    :param args: git arguments
    :returns: standard output
    """
    return subprocess.run(["git", *args], capture_output=True, check=True).stdout


def main() -> None:
    """Check all blobs and commit messages."""
    scrubber = Scrubber(sys.argv[1])
    found: list[str] = []
    seen: set[str] = set()
    for line in git("rev-list", "--all", "--objects").decode().splitlines():
        sha, _, path = line.partition(" ")
        if not path or path.startswith("scripts/history_scrub/"):
            continue  # the rules themselves contain the patterns
        if sha in seen or git("cat-file", "-t", sha).strip() != b"blob":
            continue
        seen.add(sha)
        data = git("cat-file", "blob", sha)
        if data.startswith(b"%PDF"):
            text = subprocess.run(
                ["pdftotext", "-", "-"], input=data, capture_output=True
            ).stdout.decode("utf-8", "replace")
        elif b"\0" in data:
            continue
        else:
            text = data.decode("utf-8", "replace")
        found += [f"{path} ({sha[:8]}): {excerpt!r}" for excerpt in scrubber.leaks(text)]
    found += [
        f"commit messages: {e!r}"
        for e in scrubber.leaks(git("log", "--all", "--format=%B").decode())
    ]
    print("\n".join(found) if found else "clean")


if __name__ == "__main__":
    main()
