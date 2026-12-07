#!/bin/sh
# Builds b6-g2-collection.pdf next to this script and overwrites an existing one.
# The root is the reports/ folder, because the document imports ../template.typ.
# The first run downloads the CeTZ package from the Typst package registry (needs network).
set -e
cd "$(dirname "$0")"
typst compile --root .. b6-g2-collection.typ b6-g2-collection.pdf
echo "Built $(pwd)/b6-g2-collection.pdf"
