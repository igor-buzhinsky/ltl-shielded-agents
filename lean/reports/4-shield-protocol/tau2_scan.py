"""Lists, for each tool of tau2-bench's telecom domain, whether a `raise` can come after a change.

Used for Lean report 4, Part II.9. Reads the source files given as arguments (it parses them and
runs nothing). Usage, from this directory's root (the folder with `LtlShield/`); the study
code and its `.venv` are in the root of the repository, one folder up:

    T=../.venv/src/tau2-bench/src/tau2/domains/telecom
    python3 -I reports/4-shield-protocol/tau2_scan.py $T/tools.py $T/user_tools.py

A filter, not a proof. A "change" is an assignment to a field or an element, or a call of a
list/dict/set method that changes it; a change of a local list counts too (false alarms).
Only calls of the form `self.f(...)` are followed, and only written `raise` and `assert`
statements count. So the column `mutates` is noisy, and an error without such a statement
(for example an AttributeError on a wrongly typed argument) is not seen: the script misses
`set_apn_settings` and `set_network_mode_preference` (Lean report 4, Part II.9).
"""

import ast
import sys

MUT = {"append", "extend", "remove", "pop", "clear", "update", "insert", "add", "setdefault"}


def analyse(path):
    """Prints one line for each tool of a source file.

    A tool is a method with a decorator that has `is_tool` in its text. The line gives the
    file name, the tool name, the tool type, and three flags: whether the tool can make a
    change, whether it can raise, and whether a `raise` can come after a change. Calls of the
    form `self.f(...)` are followed.

    :param path: The Python source file to parse.
    """
    tree = ast.parse(open(path).read())
    fns = {}
    for cls in [n for n in tree.body if isinstance(n, ast.ClassDef)]:
        for fn in cls.body:
            if isinstance(fn, ast.FunctionDef):
                fns[fn.name] = fn
    info = {}
    for name, fn in fns.items():
        ev = []  # (line, kind, detail)
        for n in ast.walk(fn):
            if isinstance(n, (ast.Assign, ast.AugAssign, ast.AnnAssign)):
                ts = n.targets if isinstance(n, ast.Assign) else [n.target]
                if any(isinstance(t, (ast.Attribute, ast.Subscript)) for t in ts):
                    ev.append((n.lineno, "mut", ""))
            if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute):
                if n.func.attr in MUT:
                    ev.append((n.lineno, "mut", n.func.attr))
                if isinstance(n.func.value, ast.Name) and n.func.value.id == "self":
                    ev.append((n.lineno, "call", n.func.attr))
            if isinstance(n, (ast.Raise, ast.Assert)):
                ev.append((n.lineno, "raise", ""))
        info[name] = sorted(ev)
    memo = {}

    def summary(name, stack=()):
        # returns (can_mutate, can_raise, raise_after_mut) transitively
        if name in memo:
            return memo[name]
        if name not in info or name in stack:
            return (False, False, False)
        m = r = bad = False
        for line, kind, d in info[name]:  # noqa: B007  (`line` only gives the order)
            if kind == "mut":
                m = True
            elif kind == "raise":
                r = True
                if m:
                    bad = True
            else:
                cm, cr, cb = summary(d, stack + (name,))
                if cb or (m and cr):
                    bad = True
                m = m or cm
                r = r or cr
        memo[name] = (m, r, bad)
        return memo[name]

    for name, fn in fns.items():
        deco = [ast.unparse(d) for d in fn.decorator_list]
        if any("is_tool" in d for d in deco):
            m, r, bad = summary(name)
            print(
                f"{path.split('/')[-1]:14} {name:38} {deco[0][8:-1]:16} mutates={m!s:5} "
                f"raises={r!s:5} raise_after_change={bad}"
            )


for p in sys.argv[1:]:
    analyse(p)
