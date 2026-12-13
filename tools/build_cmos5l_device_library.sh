#!/usr/bin/env bash
# Rebuild mosbius/data/cmos5l_device_library.spice for the IHP SG13CMOS5L port.
set -euo pipefail

cd "$(dirname "$0")/.."
python3 tools/build_cmos5l_device_library.py "$@"
