#!/bin/sh
# Builds diagram.pdf and diagram.png (shown in the README) next to this script and overwrites them.
# The fixed creation time keeps the PDF the same on every build. The font is Noto Sans; without
# it, typst uses another font.
# The first run downloads the CeTZ package from the Typst package registry (needs network).
set -e
cd "$(dirname "$0")"
typst compile --creation-timestamp 1765756800 diagram.typ diagram.pdf
typst compile --ppi 300 diagram.typ diagram.png
echo "Built $(pwd)/diagram.pdf and diagram.png"
