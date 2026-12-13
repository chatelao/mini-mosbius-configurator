#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Adapt an xschem-netlisted Sky130 testbench deck for GlobalFoundries GF180MCU.

Replaces:
  1. Sky130 .lib / missing corner.sym with GF180MCU typical models.
  2. VDPWR 1.8V -> 3.3V (GF180 03v3/05v0 digital supply).
  3. Any build/<name>_routed.spice include -> build_gf180/<name>_routed.spice.
  4. Replaces `save all` (or injects `save`) with targeted .control probe vectors.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

GF180_LIBS = (
    ".include /foss/pdks/gf180mcuD/libs.tech/ngspice/design.ngspice\n"
    ".lib /foss/pdks/gf180mcuD/libs.tech/ngspice/sm141064.ngspice typical"
)


def adapt(path: Path, build_dir: Path) -> None:
    text = path.read_text()
    lines = text.splitlines()
    out: list[str] = []
    injected_libs = False

    for line in lines:
        if "sky130.lib.spice" in line or (
            "corner.sym" in line and "IS MISSING" in line
        ):
            if not injected_libs:
                out.append(GF180_LIBS)
                injected_libs = True
            continue

        if re.match(r"^\s*VDPWR\s+VDPWR\s+VGND\s+1\.8\b", line, re.IGNORECASE):
            line = re.sub(r"1\.8\b", "3.3", line, count=1)

        m = re.match(r"^(\s*\.include\s+).*/build/([^/\s]+_routed\.spice)\s*$", line)
        if m:
            line = f"{m.group(1)}{(build_dir / m.group(2)).resolve()}"

        out.append(line)

    if not injected_libs:
        final: list[str] = []
        for line in out:
            if not injected_libs and line.strip().lower().startswith((".control", ".end")):
                final.append(GF180_LIBS)
                injected_libs = True
            final.append(line)
        out = final

    # Targeted save of vectors referenced in .control to avoid excessive memory allocation.
    in_ctrl = False
    probes: list[str] = []
    seen_probes: set[str] = set()
    for line in out:
        s = line.strip().lower()
        if s.startswith(".control"):
            in_ctrl = True
            continue
        if s.startswith(".endc"):
            in_ctrl = False
            continue
        if in_ctrl:
            for m in re.finditer(r"\b([vi])\(([^)]+)\)", line, re.IGNORECASE):
                kind = m.group(1).lower()
                node = m.group(2).strip()
                vec = f"v({node})" if kind == "v" else f"{node}#branch"
                if vec.lower() not in seen_probes:
                    seen_probes.add(vec.lower())
                    probes.append(vec)

    if probes:
        save_line = "  save " + " ".join(probes)
        replaced_save = False
        new_out: list[str] = []
        in_ctrl = False
        for line in out:
            s = line.strip().lower()
            if s.startswith(".control"):
                in_ctrl = True
                new_out.append(line)
                continue
            if in_ctrl and re.match(r"^\s*save\s+all\b", line, re.IGNORECASE):
                new_out.append(save_line)
                replaced_save = True
                continue
            if s.startswith(".endc"):
                in_ctrl = False
            new_out.append(line)
        if not replaced_save:
            out2: list[str] = []
            for line in new_out:
                out2.append(line)
                if line.strip().lower().startswith(".control"):
                    out2.append(save_line)
            new_out = out2
        out = new_out

    path.write_text("\n".join(out) + "\n")


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: adapt_gf180_tb.py <tb.spice>", file=sys.stderr)
        return 2
    tb = Path(sys.argv[1])
    adapt(tb, tb.parent)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
