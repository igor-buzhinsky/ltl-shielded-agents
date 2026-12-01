"""Masking rules for GCP technical information in old versions of the repository.

From 01.01.2027 the GCP terms (General Service Terms, section 17, "Google Cloud Platform
Access Tools") allow keeping "Google Technical Information" (costs, IAM, topology, failure
patterns of calls) obtained through GCP tools or third-party services for 30 days at most
(`docs/PLAN.md`, 3.3, "Prices"). On 01.12.2026 the history was rewritten with these rules
before the repository was made public.

This module holds only the code and the cost masking. The masking patterns live in a private
file outside git (its `RULES`, `CHECK`, `GENERIC_RULES`, `GENERIC_CHECK` and `MESSAGES`):
the patterns name what they mask, so committing them would put that back into the history.
"""

import re
import runpy

# Costs computed from rrun prices: dollar amounts on lines about GCP cost are masked.
COST_LINE = re.compile(
    r"GPU-h|VM time|job time|per step|spot|quoted|rrun|on GCP|Cost:|"
    r"cloud spend|Cloud spend|days on one"
)
NUM = r"[0-9]+(?:\.[0-9]+)?"
DOLLAR = re.compile(rf"(\\?\$){NUM}(–(\\?\$)?{NUM})?")
APPROX = re.compile(rf"≈ (\\?\$){NUM}(–{NUM})?")
# In Typst a bare `$` starts math, so there only the escaped `\$` is money.
DOLLAR_T = re.compile(rf"(\\\$){NUM}(–(\\\$)?{NUM})?")
APPROX_T = re.compile(rf"≈ (\\\$){NUM}(–{NUM})?")


class Scrubber:
    """Applies the private and the generic rules to file contents.

    :param private_path: path of the private rules file (defines `RULES`, `CHECK`,
        `GENERIC_RULES`, `GENERIC_CHECK`, `MESSAGES`)
    """

    def __init__(self, private_path: str) -> None:
        private = runpy.run_path(private_path)
        rules = list(private["RULES"]) + list(private["GENERIC_RULES"])
        self.compiled = [(re.compile(p, re.S), r) for p, r in rules]
        self.check = re.compile(private["CHECK"] + "|" + private["GENERIC_CHECK"])
        self.messages: list[tuple[bytes, bytes]] = list(private["MESSAGES"])

    def scrub(self, text: str) -> str:
        """Mask one text.

        :param text: file content
        :returns: masked content
        """
        for pattern, repl in self.compiled:
            text = pattern.sub(repl, text)
        if text.startswith("#!") or re.search(r"^(import |from \S+ import |def )", text, re.M):
            return text  # code: no cost masking (shell `$1` and the like)
        typst = bool(re.search(r"^#(import|set|let) ", text, re.M))
        dollar, approx = (DOLLAR_T, APPROX_T) if typst else (DOLLAR, APPROX)
        text = approx.sub(r"≈ \1<cost>", text)
        lines = text.split("\n")
        for i, line in enumerate(lines):
            if COST_LINE.search(line) and dollar.search(line):
                lines[i] = dollar.sub(r"\1<cost>", line)
        return "\n".join(lines)

    def leaks(self, text: str) -> list[str]:
        """Find sensitive patterns left in a text.

        :param text: file content (or PDF text)
        :returns: short excerpts around each match
        """
        flat = text.replace("\n", " ")
        return [flat[max(0, m.start() - 60) : m.end() + 40] for m in self.check.finditer(flat)]
