#!/bin/sh
# Builds b6-tau2-plan.pdf next to this script and overwrites an existing one.
# The root is the reports/ folder, because the document imports ../template.typ.
# The first run downloads the CeTZ package from the Typst package registry (needs network).
set -e
cd "$(dirname "$0")"
typst compile --root .. b6-tau2-plan.typ b6-tau2-plan.pdf
echo "Built $(pwd)/b6-tau2-plan.pdf"
