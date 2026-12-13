#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Sweep analog switch on-resistance Ron(V_sig) across SKY130, GF180MCU, and IHP CMOS5L.

Generates build_report/data/switch_ron.json containing curves for:
  - sky130: tt_asw_3v3 (VDPWR=1.8V, VAPWR=3.3V)
  - gf180_3v3: asw_5v0 (VDPWR=3.3V, VAPWR=3.3V)
  - gf180_5v0: asw_5v0 (VDPWR=3.3V, VAPWR=5.0V)
  - cmos5l: mosbius_asw_3v3 (VDPWR=1.2V, VAPWR=3.3V)
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
DATA_DIR = REPO_ROOT / "mosbius" / "data"
WORK_DIR = REPO_ROOT / "build_report" / "switch_ron"
OUT_JSON = REPO_ROOT / "build_report" / "data" / "switch_ron.json"


def _extract_subckt(lib_path: Path, names: list[str]) -> str:
    lines = lib_path.read_text().splitlines()
    blocks: list[str] = []
    i = 0
    while i < len(lines):
        if lines[i].startswith(".subckt "):
            name = lines[i].split()[1]
            j = i + 1
            while j < len(lines) and not lines[j].startswith(".ends"):
                j += 1
            if name in names:
                blocks.append("\n".join(lines[i : j + 1]))
            i = j + 1
        else:
            i += 1
    return "\n\n".join(blocks)


def _run_case(
    key: str,
    label: str,
    pdk_libs: str,
    subckts: str,
    subckt_call: str,
    vdpwr: float,
    vapwr: float,
    vmax: float,
    spiceinit_src: Path,
) -> dict:
    case_dir = WORK_DIR / key
    case_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(spiceinit_src, case_dir / ".spiceinit")

    deck = f"""* Analog switch Ron(Vsig) sweep for {label}
{pdk_libs}
{subckts}

Vgnd VGND 0 0
Vvapwr VAPWR VGND {vapwr}
Vvdpwr VDPWR VGND {vdpwr}
Vctrl ctrl VGND {vdpwr}
Vsig n_in VGND 0
Vtest n_in n_out 0.01

{subckt_call}

.control
  dc Vsig 0 {vmax} 0.05
  wrdata ron_{key}.txt i(Vtest)
.endc
.end
"""
    (case_dir / "tb_ron.spice").write_text(deck)
    res = subprocess.run(
        ["ngspice", "-b", "tb_ron.spice"],
        cwd=case_dir,
        capture_output=True,
        text=True,
        check=False,
    )
    txt_path = case_dir / f"ron_{key}.txt"
    if res.returncode != 0 or not txt_path.exists():
        raise RuntimeError(f"Ron sweep failed for {key}:\n{res.stdout}\n{res.stderr}")

    vsig: list[float] = []
    ron: list[float] = []
    for line in txt_path.read_text().splitlines():
        parts = line.split()
        if len(parts) < 2:
            continue
        try:
            v = float(parts[0])
            i_curr = abs(float(parts[1]))
        except ValueError:
            continue
        # Vtest is +0.01V -> I = 0.01 / Ron (avoid div-by-zero)
        r_val = 0.01 / max(i_curr, 1e-12)
        vsig.append(round(v, 4))
        ron.append(round(min(r_val, 1e6), 3))

    return {
        "key": key,
        "label": label,
        "vdpwr": vdpwr,
        "vapwr": vapwr,
        "vsig": vsig,
        "ron_ohm": ron,
        "ron_min_ohm": round(min(ron), 2) if ron else None,
        "ron_max_ohm": round(max(ron), 2) if ron else None,
        "ron_mid_ohm": round(ron[len(ron) // 2], 2) if ron else None,
    }


def main() -> int:
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    cases = [
        _run_case(
            key="sky130",
            label="SKY130 (tt_asw_3v3, 3.3V)",
            pdk_libs=".lib /foss/pdks/sky130A/libs.tech/combined/sky130.lib.spice tt",
            subckts=_extract_subckt(DATA_DIR / "mosbius_device_library.spice", ["tt_asw_3v3"]),
            subckt_call="Xsw VGND VDPWR VAPWR ctrl n_in n_out tt_asw_3v3",
            vdpwr=1.8,
            vapwr=3.3,
            vmax=3.3,
            spiceinit_src=REPO_ROOT / ".spiceinit",
        ),
        _run_case(
            key="gf180_3v3",
            label="GF180MCU (asw_5v0, 3.3V)",
            pdk_libs=(
                ".include /foss/pdks/gf180mcuD/libs.tech/ngspice/design.ngspice\n"
                ".lib /foss/pdks/gf180mcuD/libs.tech/ngspice/sm141064.ngspice typical"
            ),
            subckts=_extract_subckt(DATA_DIR / "gf180_device_library.spice", ["asw_5v0", "lv2hv"]),
            subckt_call="Xsw VGND VDPWR VAPWR ctrl n_in n_out asw_5v0",
            vdpwr=3.3,
            vapwr=3.3,
            vmax=3.3,
            spiceinit_src=REPO_ROOT / ".spiceinit.gf180",
        ),
        _run_case(
            key="gf180_5v0",
            label="GF180MCU (asw_5v0, 5.0V)",
            pdk_libs=(
                ".include /foss/pdks/gf180mcuD/libs.tech/ngspice/design.ngspice\n"
                ".lib /foss/pdks/gf180mcuD/libs.tech/ngspice/sm141064.ngspice typical"
            ),
            subckts=_extract_subckt(DATA_DIR / "gf180_device_library.spice", ["asw_5v0", "lv2hv"]),
            subckt_call="Xsw VGND VDPWR VAPWR ctrl n_in n_out asw_5v0",
            vdpwr=3.3,
            vapwr=5.0,
            vmax=5.0,
            spiceinit_src=REPO_ROOT / ".spiceinit.gf180",
        ),
        _run_case(
            key="cmos5l",
            label="IHP CMOS5L (mosbius_asw_3v3, 3.3V)",
            pdk_libs=(
                ".lib /foss/pdks/ihp-sg13cmos5l/libs.tech/ngspice/models/cornerMOSlv.lib mos_tt\n"
                ".lib /foss/pdks/ihp-sg13cmos5l/libs.tech/ngspice/models/cornerMOShv.lib mos_tt"
            ),
            subckts=_extract_subckt(DATA_DIR / "cmos5l_device_library.spice", ["mosbius_asw_3v3", "lv2hv"]),
            subckt_call="Xsw VGND VDPWR VAPWR ctrl n_in n_out mosbius_asw_3v3",
            vdpwr=1.2,
            vapwr=3.3,
            vmax=3.3,
            spiceinit_src=REPO_ROOT / ".spiceinit.cmos5l",
        ),
    ]
    OUT_JSON.write_text(json.dumps({"cases": cases}, indent=2) + "\n")
    for c in cases:
        print(f"{c['key']:10s}  Ron min={c['ron_min_ohm']} Ohm  mid={c['ron_mid_ohm']} Ohm  max={c['ron_max_ohm']} Ohm")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
