#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Build build_report/report_data.json, vector SVG figures, and the Typst PDF.
set -e

cd "$(dirname "$0")/../.."

export PATH="$HOME/.local/bin:$PATH"

python3 tools/report/generate_plots.py

TYPST_BIN=$(command -v typst || true)
if [ -z "$TYPST_BIN" ]; then
    echo "error: typst not found on PATH ($PATH)" >&2
    exit 1
fi

"$TYPST_BIN" compile --root . docs/report/main.typ build_report/mini_mosbius_platform_comparison.pdf

python3 - << 'PY'
from pathlib import Path
pdf = Path("build_report/mini_mosbius_platform_comparison.pdf")
assert pdf.exists() and pdf.stat().st_size > 10_000, f"PDF missing or too small: {pdf}"
print(f"OK - built {pdf} ({pdf.stat().st_size // 1024} KiB)")
PY
