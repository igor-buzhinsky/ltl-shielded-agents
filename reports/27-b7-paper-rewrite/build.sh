#!/bin/sh
# Builds b7-paper-rewrite.pdf next to this script and overwrites an existing one.
# The root is the reports/ folder, because the document imports ../template.typ.
# The first run downloads the CeTZ package from the Typst package registry (needs network).
set -e
cd "$(dirname "$0")"
typst compile --root .. b7-paper-rewrite.typ b7-paper-rewrite.pdf
echo "Built $(pwd)/b7-paper-rewrite.pdf"
