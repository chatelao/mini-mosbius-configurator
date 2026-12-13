#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Run one (platform, example) simulation and extract canonical JSON + CSV waves
# into build_report/data/<platform>/.
#
# Platforms: sky130_tnt | sky130_kang | gf180 | cmos5l
# Examples:  inverter | ring | diffamp | pdiffamp | srlatch | otabuf | currentsource
set -e

platform=${1:-}
example=${2:-}

if [ -z "$platform" ] || [ -z "$example" ]; then
    echo "usage: sh tools/report/run_platform_sim.sh <platform> <example>" >&2
    exit 2
fi

case "$example" in
    inverter)      dir=inverter      design=inverter      ;;
    ring)          dir=ringosc       design=ring          ;;
    diffamp)       dir=diffamp       design=diffamp       ;;
    pdiffamp)      dir=pdiffamp      design=pdiffamp      ;;
    srlatch)       dir=srlatch       design=srlatch       ;;
    otabuf)        dir=otabuf        design=otabuf        ;;
    currentsource) dir=currentsource design=currentsource ;;
    *)
        echo "unknown example: $example" >&2
        exit 2
        ;;
esac

cd "$(dirname "$0")/../.."

t_start=$(date +%s)

case "$platform" in
    sky130_tnt)
        project=tt_um_tnt_mosbius
        rcfile=xschemrc
        spiceinit=.spiceinit
        ;;
    sky130_kang)
        project=tt_um_mosbius
        rcfile=xschemrc
        spiceinit=.spiceinit
        ;;
    gf180)
        project=tt_um_tnt_mosbius_gf180
        rcfile=xschemrc.gf180
        spiceinit=.spiceinit.gf180
        ;;
    cmos5l)
        project=tt_um_mosbius_cmos5l
        rcfile=xschemrc.cmos5l
        spiceinit=.spiceinit.cmos5l
        ;;
    *)
        echo "unknown platform: $platform" >&2
        exit 2
        ;;
esac

build_dir="build_report/sim/$platform/$example"
export MOSBIUS_PROJECT="$project"
mkdir -p "$build_dir" "build_report/data/$platform"

# Always use a clean per-platform build_dir so parallel jobs never collide on build/.
netlist_design() {
    sch=$1
    out="$build_dir/$(basename "$sch" .sch).spice"
    rm -f "$out"
    xschem --rcfile "$rcfile" --tcl "set netlist_dir [file normalize $build_dir]" -n -q "$sch" || true
    if [ ! -f "$out" ]; then
        echo "xschem wrote no netlist for $sch (expected $out)" >&2
        exit 1
    fi
}

echo "== [$platform/$example] netlisting $design.sch"
netlist_design "examples/$dir/$design.sch"
if grep -q 'IS MISSING' "$build_dir/$design.spice"; then
    echo "$build_dir/$design.spice has unresolved symbols" >&2
    exit 1
fi

echo "== [$platform/$example] routing"
python3 -m mosbius.cli route --project "$project" \
    "$build_dir/$design.spice" --out "$build_dir/$design.mosbius.json"

echo "== [$platform/$example] building routed subcircuit"
python3 -m mosbius.cli simulate --project "$project" \
    "$build_dir/$design.mosbius.json"

echo "== [$platform/$example] netlisting tb_$design.sch"
netlist_design "examples/$dir/tb_$design.sch"

# Point routed include to this platform's build_dir and adapt PDK/supplies/save.
python3 - "$platform" "$build_dir/tb_$design.spice" "$build_dir" << 'PYEOF'
import re
import sys
from pathlib import Path

platform, tb_path, bdir = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
text = tb_path.read_text()
# Redirect any build/<name>_routed.spice or build_*/<name>_routed.spice to bdir
text = re.sub(
    r"^(\s*\.include\s+).*/build[^/]*/([^/\s]+_routed\.spice)\s*$",
    lambda m: f"{m.group(1)}{(bdir / m.group(2)).resolve()}",
    text,
    flags=re.MULTILINE,
)
tb_path.write_text(text)
PYEOF

if [ "$platform" = "cmos5l" ]; then
    python3 tools/sim/adapt_cmos5l_tb.py "$build_dir/tb_$design.spice"
elif [ "$platform" = "gf180" ]; then
    python3 tools/sim/adapt_gf180_tb.py "$build_dir/tb_$design.spice"
else
    # Sky130: replace `save all` with targeted probes to prevent OOM when running in parallel
    python3 - "$build_dir/tb_$design.spice" << 'PYEOF'
import re
import sys
from pathlib import Path

tb = Path(sys.argv[1])
lines = tb.read_text().splitlines()
in_ctrl = False
probes = []
seen = set()
for line in lines:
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
            if vec.lower() not in seen:
                seen.add(vec.lower())
                probes.append(vec)
if probes:
    save_line = "  save " + " ".join(probes)
    out = []
    in_ctrl = False
    for line in lines:
        s = line.strip().lower()
        if s.startswith(".control"):
            in_ctrl = True
        elif s.startswith(".endc"):
            in_ctrl = False
        elif in_ctrl and re.match(r"^\s*save\s+all\b", line, re.IGNORECASE):
            out.append(save_line)
            continue
        out.append(line)
    tb.write_text("\n".join(out) + "\n")
PYEOF
fi

# On ring, 200p step over 200n (cmos5l PSP103) / 250n (BSIM4) captures 10+ full cycles
# while keeping every leg well under CI/local timeouts.
if [ "$example" = "ring" ]; then
    python3 - "$platform" "$build_dir/tb_ring.spice" << 'PYEOF'
import re, sys
from pathlib import Path
plat, p = sys.argv[1], Path(sys.argv[2])
txt = p.read_text()
tend = "200n" if plat == "cmos5l" else "250n"
txt = re.sub(r"\btran\s+100p\s+600n\b", f"tran 200p {tend}", txt)
p.write_text(txt)
PYEOF
fi

# On gf180, ngspice falls back to Transient OP on every step of a DC sweep
# (~6s per point across the 180-switch lv2hv matrix). Convert inverter and
# currentsource DC sweeps to slow quasi-static transient ramps (without UIC,
# so t=0 uses one clean Transient OP) and reformat outputs to match wrdata.
if [ "$platform" = "gf180" ] && { [ "$example" = "inverter" ] || [ "$example" = "currentsource" ]; }; then
    python3 - "$example" "$build_dir/tb_$design.spice" << 'PYEOF'
import re, sys
from pathlib import Path

ex, tb_path = sys.argv[1], Path(sys.argv[2])
txt = tb_path.read_text()
if ex == "inverter":
    ctrl = """.control
  save v(out_drawn) v(out_routed) v(in)
  alter @Vin[dc] = 0
  alter Vin pwl [ 0 0 10u 0 1010u 3.3 ]
  tran 2u 1010u
  wrdata inverter_qdc.txt v(in) v(out_drawn) v(out_routed)
  reset
  tran 1n 500n
  meas tran trise_drawn TRIG v(out_drawn) VAL=0.33 RISE=1 TARG v(out_drawn) VAL=2.97 RISE=1
  meas tran trise_routed TRIG v(out_routed) VAL=0.33 RISE=1 TARG v(out_routed) VAL=2.97 RISE=1
  wrdata inverter_tb_in.txt v(in)
  wrdata inverter_tb_out_drawn.txt v(out_drawn)
  wrdata inverter_tb_out_routed.txt v(out_routed)
.endc"""
    txt = re.sub(r"\.control.*?\.endc", ctrl, txt, flags=re.S)
elif ex == "currentsource":
    ctrl = """.control
  save v(vsweep) vam_source_drawn#branch vam_source_routed#branch vam_sink_drawn#branch vam_sink_routed#branch
  alter Vsweep pwl [ 0 0 10u 0 10010u 3.3 ]
  tran 50u 10010u
  wrdata currentsource_qdc.txt v(vsweep) i(vam_source_drawn) i(vam_source_routed) i(vam_sink_drawn) i(vam_sink_routed)
.endc"""
    txt = re.sub(r"\.control.*?\.endc", ctrl, txt, flags=re.S)
tb_path.write_text(txt)
PYEOF
fi

if [ "$platform" = "cmos5l" ] && [ "$example" = "ring" ]; then
    # PSP103 OSDI hits timestep-too-small at t=0.4ps under KLU+5p UIC; running the
    # 8-FET as-drawn ring standalone under SPARSE+Gear takes ~2s cleanly.
    python3 - "$build_dir" << 'PYEOF'
import re
import sys
from pathlib import Path

bdir = Path(sys.argv[1])
params = "\n".join((bdir / "ring_routed.spice").read_text().splitlines()[:16])
(bdir / "ring_params.spice").write_text(params + "\n")
txt = (bdir / "tb_ring.spice").read_text()
lines = [
    l for l in txt.splitlines()
    if not l.startswith("x2 ")
    and "Cprobe_routed" not in l
    and "Rprobe_routed" not in l
    and "Ikickr" not in l
    and "Ibias_routed" not in l
]
drawn_txt = "\n".join(lines)
drawn_txt = re.sub(r".*ring_routed\.spice.*", ".include ring_params.spice", drawn_txt)
drawn_txt = drawn_txt.replace(".option reltol=0.01", ".option reltol=0.001 method=gear")
ctrl = """.control
  save v(out_drawn) v(loop_drawn)
  tran 5p 40n UIC
  meas tran period_drawn TRIG v(loop_drawn) VAL=1.5 RISE=5 TARG v(loop_drawn) VAL=1.5 RISE=6
  let freq_drawn = 1/period_drawn
  print freq_drawn
  wrdata ring_tb_out_drawn.txt v(out_drawn)
.endc"""
drawn_txt = re.sub(r"\.control.*?\.endc", ctrl, drawn_txt, flags=re.S)
(bdir / "tb_ring_drawn.spice").write_text(drawn_txt + "\n")

# Strip drawn tran1 from tb_ring.spice so tran2 routed runs cleanly with KLU.
routed_txt = re.sub(
    r"tran\s+5p\s+40n\s+UIC.*?print\s+freq_drawn",
    "",
    txt,
    flags=re.S,
)
routed_txt = routed_txt.replace("setplot tran1\n  wrdata ring_tb_out_drawn.txt v(out_drawn)\n  setplot tran2", "")
routed_txt = routed_txt.replace("write tb_ring.raw tran1.all tran2.all", "write tb_ring.raw")
(bdir / "tb_ring.spice").write_text(routed_txt)
PYEOF
    grep -v "option klu" "$spiceinit" > "$build_dir/.spiceinit"
    if ! ( cd "$build_dir" && ngspice -b tb_ring_drawn.spice > ngspice_tb_ring_drawn.log 2>&1 ); then
        echo "cmos5l drawn ring failed" >&2
        tail -30 "$build_dir/ngspice_tb_ring_drawn.log" >&2
        exit 1
    fi
fi

echo "== [$platform/$example] running ngspice"
cp "$spiceinit" "$build_dir/.spiceinit"
log="$build_dir/ngspice_tb_$design.log"
if ! ( cd "$build_dir" && ngspice -b "tb_$design.spice" > "ngspice_tb_$design.log" 2>&1 ); then
    echo "ngspice exited non-zero -- tail of $log:" >&2
    tail -40 "$log" >&2
    exit 1
fi

if grep -qiE "^Fatal:|Simulation interrupted|run simulation\(s\) aborted" "$log"; then
    echo "ngspice reported fatal/aborted simulation in $log:" >&2
    grep -iE "^Fatal:|Simulation interrupted|aborted" "$log" | head -20 >&2
    exit 1
fi

if [ -f "$build_dir/ngspice_tb_ring_drawn.log" ]; then
    cat "$build_dir/ngspice_tb_ring_drawn.log" >> "$log"
fi

if [ "$platform" = "gf180" ] && { [ "$example" = "inverter" ] || [ "$example" = "currentsource" ]; }; then
    python3 - "$example" "$build_dir" << 'PYEOF'
import sys
from pathlib import Path

ex, bdir = sys.argv[1], Path(sys.argv[2])
if ex == "inverter":
    qdc = bdir / "inverter_qdc.txt"
    rows = []
    for line in qdc.read_text().splitlines():
        p = line.split()
        if len(p) >= 6:
            t, vin, vd, vr = float(p[0]), float(p[1]), float(p[3]), float(p[5])
            if t >= 10e-6 - 1e-12:
                rows.append((vin, vd, vr))
    (bdir / "inverter_dc_drawn.txt").write_text("\n".join(f"{vin:.8g} {vd:.8g}" for vin, vd, _ in rows) + "\n")
    (bdir / "inverter_dc_routed.txt").write_text("\n".join(f"{vin:.8g} {vr:.8g}" for vin, _, vr in rows) + "\n")
elif ex == "currentsource":
    qdc = bdir / "currentsource_qdc.txt"
    out_lines = []
    for line in qdc.read_text().splitlines():
        p = line.split()
        if len(p) >= 10:
            t = float(p[0])
            if t >= 10e-6 - 1e-12:
                v, i1, i2, i3, i4 = p[1], p[3], p[5], p[7], p[9]
                out_lines.append(f"{v} {i1} {v} {i2} {v} {i3} {v} {i4}")
    (bdir / "currentsource_tb.txt").write_text("\n".join(out_lines) + "\n")
PYEOF
fi

t_end=$(date +%s)
runtime=$((t_end - t_start))

echo "== [$platform/$example] extracting metrics (runtime=${runtime}s)"
python3 tools/report/extract_metrics.py \
    --platform "$platform" \
    --example "$example" \
    --build-dir "$build_dir" \
    --out-dir "build_report/data/$platform" \
    --runtime "$runtime"
