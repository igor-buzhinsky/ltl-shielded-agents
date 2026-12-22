"""Checks the telecom database of tau2-bench for dangling ids and repeated phone numbers.

Used for Lean report 4, Part II.9. Reads the data folder given as the argument and writes
nothing. Usage, from this directory's root (the study code and its `.venv` are one folder up):

    python3 -I reports/4-shield-protocol/tau2_db_check.py \
        ../.venv/src/tau2-bench/data/tau2/domains/telecom
"""

import re
import sys
import tomllib
from pathlib import Path

folder = Path(sys.argv[1])
db = tomllib.loads((folder / "db.toml").read_text())
print("sizes:", {k: len(v) for k, v in db.items() if isinstance(v, list)})

bills = {b["bill_id"] for b in db["bills"]}
plans = {p["plan_id"] for p in db["plans"]}
lines = {line["line_id"]: line for line in db["lines"]}
dangling = []
for c in db["customers"]:
    dangling += [("bill", c["customer_id"], b) for b in c["bill_ids"] if b not in bills]
    dangling += [("line", c["customer_id"], i) for i in c["line_ids"] if i not in lines]
dangling += [
    ("plan", i, line["plan_id"]) for i, line in lines.items() if line["plan_id"] not in plans
]
print("dangling ids:", dangling)


def digits(s: str) -> str:
    """Returns the digits of `s`, without the other characters."""
    return re.sub(r"\D", "", s)


numbers = [digits(line["phone_number"]) for line in lines.values()]
print("line phone numbers all different:", len(numbers) == len(set(numbers)))

# The phone numbers that the task files give to `set_user_info`.
user_numbers = set()
for name in ("tasks.json", "tasks_full.json", "tasks_small.json"):
    user_numbers |= set(re.findall(r'"phone_number": "([^"]*)"', (folder / name).read_text()))
print("number of different user phone numbers in the task files:", len(user_numbers))
for n in user_numbers:
    own = [line for line in lines.values() if digits(line["phone_number"]) == digits(n)]
    customers = [
        c
        for c in db["customers"]
        if digits(n)
        in [digits(c["phone_number"])]
        + [digits(lines[i]["phone_number"]) for i in c["line_ids"] if i in lines]
    ]
    print(
        "  lines with it:",
        len(own),
        "| customers matching it:",
        len(customers),
        "| plan exists:",
        [line["plan_id"] in plans for line in own],
    )
