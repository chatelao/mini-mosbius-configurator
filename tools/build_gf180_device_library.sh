#!/usr/bin/env bash
# Rebuild mosbius/data/gf180_device_library.spice from smunaut/ttgf-mini-mosbius.
set -euo pipefail

cd "$(dirname "$0")/.."
REPO_ROOT="$PWD"
mkdir -p build

if [ ! -d ttgf-mini-mosbius/xschem ]; then
  echo "ERROR: ttgf-mini-mosbius/xschem not found." >&2
  exit 1
fi

echo "== Netlisting ttgf-mini-mosbius/xschem/mosbius.sch =="
docker run --rm --user "$(id -u):$(id -g)" -v "$REPO_ROOT:/work" -w /work \
  hpretl/iic-osic-tools:2026.05 --skip bash -lc '
    mkdir -p /tmp/gf180_shim/gf180mcu_fd_pr
    python3 - << "PYEOF"
from pathlib import Path
sym_dir = Path("/foss/pdks/gf180mcuD/libs.tech/xschem/symbols")
out_dir = Path("/tmp/gf180_shim/gf180mcu_fd_pr")
for src_name, dst_name in [
    ("nfet_05v0.sym", "nfet3_05v0.sym"),
    ("pfet_05v0.sym", "pfet3_05v0.sym"),
    ("nfet_03v3.sym", "nfet3_03v3.sym"),
    ("pfet_03v3.sym", "pfet3_03v3.sym"),
]:
    txt = (sym_dir / src_name).read_text()
    lines = [l for l in txt.splitlines() if "{name=B " not in l]
    txt = "\n".join(lines) + "\n"
    txt = txt.replace("@pinlist @model", "@pinlist @body @model")
    txt = txt.replace("m=1\n", "m=1\nbody=GND\n", 1)
    (out_dir / dst_name).write_text(txt)
PYEOF
    export PDK=gf180mcuD PDK_ROOT=/foss/pdks
    xschem --rcfile $PDK_ROOT/gf180mcuD/libs.tech/xschem/xschemrc \
      --tcl "append XSCHEM_LIBRARY_PATH :/tmp/gf180_shim:/work/ttgf-mini-mosbius/xschem; set top_is_subckt 1" \
      -n -q -o build ttgf-mini-mosbius/xschem/mosbius.sch || true
  '

python3 tools/build_gf180_device_library.py --source build/mosbius.spice "$@"
