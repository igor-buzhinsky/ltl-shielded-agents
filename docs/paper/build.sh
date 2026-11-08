#!/bin/sh
# Builds main.pdf next to this script and overwrites an existing one.
# pdflatex runs three times after bibtex, so that citations and references are resolved.
set -e
cd "$(dirname "$0")"
run() { pdflatex -interaction=nonstopmode -halt-on-error main.tex > /dev/null \
  || { echo "pdflatex failed; see main.log" >&2; exit 1; }; }
run
bibtex main > /dev/null || { echo "bibtex failed; see main.blg" >&2; exit 1; }
run
run
echo "Built $(pwd)/main.pdf"
