#!/bin/sh
# Builds reading-and-decisions.pdf next to this script and overwrites an existing one.
# The root is the reports/ folder, because the document imports ../template.typ.
# The first run downloads the CeTZ package from the Typst package registry (needs network).
set -e
cd "$(dirname "$0")"
typst compile --root .. reading-and-decisions.typ reading-and-decisions.pdf
echo "Built $(pwd)/reading-and-decisions.pdf"
