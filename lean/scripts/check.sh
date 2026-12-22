#!/bin/sh
# Checks the Lean project. Run before every commit (AGENTS.md).
#   1. Builds everything (`lake build`); a proof error fails the build.
#   2. Text search for constructs that can hide an unproved claim (a net, not a proof).
#   3. Axiom audit: `#print axioms` on every theorem of the library. Lists the theorems that
#      depend on `sorry`; fails on any axiom other than the three standard ones.
#   4. Fails if a file that git would track contains a home-directory path or an e-mail address.
set -e
cd "$(dirname "$0")/.."
export PATH="$HOME/.elan/bin:$PATH"

lake build 2>&1 | grep -v "declaration uses .sorry." || true
lake build >/dev/null 2>&1 || { echo "FAIL: lake build"; exit 1; }

# Lines that are only a comment are skipped, so that a comment may name these words.
if grep -rnE '(^|[^A-Za-z_.`])(axiom|unsafe|opaque|partial)[[:space:]]|native_decide|decide[[:space:]]*\+native|sorryAx|@\[[^]]*(extern|implemented_by)|skipKernelTC' \
    --include='*.lean' LtlShield LtlShield.lean | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(--|/-)'; then
  echo "FAIL: forbidden construct (see AGENTS.md, P2)"
  exit 1
fi

# Axiom audit. Theorem names are read from the source files (all are in namespace LtlShield).
audit="$(mktemp -d)"
trap 'rm -rf "$audit"' EXIT
{
  echo "import LtlShield"
  echo "open LtlShield"
  grep -rhoE '^(private |protected )?(theorem|lemma)[[:space:]]+[A-Za-z_][A-Za-z0-9_.]*' \
      --include='*.lean' LtlShield | awk '{print "#print axioms " $NF}'
} > "$audit/Audit.lean"
lake env lean "$audit/Audit.lean" > "$audit/out.txt" 2>&1 || { cat "$audit/out.txt"; echo "FAIL: axiom audit did not run"; exit 1; }
# Join each answer into one line: "'name' depends on axioms: [a, b]".
tr '\n' ' ' < "$audit/out.txt" | sed "s/'LtlShield\./\n'/g" | grep "depends on axioms" > "$audit/deps.txt" || true
total=$(grep -c '#print axioms' "$audit/Audit.lean")
echo "Axiom audit: $total theorems."
echo "Depend on sorry (not proved):"
if grep -q "sorryAx" "$audit/deps.txt"; then
  grep "sorryAx" "$audit/deps.txt" | sed -E "s/^'([^']*)'.*/  \1/"
else
  echo "  none"
fi
if sed -E 's/propext|Classical\.choice|Quot\.sound|sorryAx//g' "$audit/deps.txt" | grep -E '\[[^]]*[A-Za-z]'; then
  echo "FAIL: unexpected axiom"
  exit 1
fi

if git rev-parse --git-dir >/dev/null 2>&1; then
  if git ls-files -co --exclude-standard | grep -vE '\.pdf$' | \
      xargs -d '\n' grep -nE '/home/[a-z]+|/Users/[A-Za-z]+|[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]{2,}' 2>/dev/null; then
    echo "FAIL: home-directory path or e-mail address in a file that git would track"
    exit 1
  fi
fi
echo "OK"
