#!/bin/sh
# Builds lean-study-follow-ups.pdf next to this script and overwrites an existing one.
# The root is the reports/ folder, because the document imports ../template.typ.
# The first run downloads the CeTZ package from the Typst package registry (needs network).
set -e
cd "$(dirname "$0")"
typst compile --root .. lean-study-follow-ups.typ lean-study-follow-ups.pdf
echo "Built $(pwd)/lean-study-follow-ups.pdf"
