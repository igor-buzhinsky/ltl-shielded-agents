#!/bin/sh
# Builds shield-protocol.pdf next to this script and overwrites an existing one.
# The root is the reports/ folder, because the document imports ../template.typ.
# The first run downloads the CeTZ package from the Typst package registry (needs network).
set -e
cd "$(dirname "$0")"
typst compile --root .. shield-protocol.typ shield-protocol.pdf
echo "Built $(pwd)/shield-protocol.pdf"
