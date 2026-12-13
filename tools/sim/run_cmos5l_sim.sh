#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Run as-drawn vs as-routed ngspice simulation for one example on IHP SG13CMOS5L.
#
# Usage inside IIC-OSIC-TOOLS container:
#   docker run --rm -v "$PWD:/work" -w /work hpretl/iic-osic-tools:2026.05 \
#       --skip bash -lc 'sh tools/sim/run_cmos5l_sim.sh inverter'
set -e

case "${1:-}" in
    inverter)      dir=inverter      design=inverter      ;;
    ring)          dir=ringosc       design=ring          ;;
    diffamp)       dir=diffamp       design=diffamp       ;;
    pdiffamp)      dir=pdiffamp      design=pdiffamp      ;;
    srlatch)       dir=srlatch       design=srlatch       ;;
    otabuf)        dir=otabuf        design=otabuf        ;;
    currentsource) dir=currentsource design=currentsource ;;
    *)
        echo "usage: sh tools/sim/run_cmos5l_sim.sh <inverter|ring|diffamp|pdiffamp|srlatch|otabuf|currentsource>" >&2
        exit 2
        ;;
esac

cd "$(dirname "$0")/../.."

MOSBIUS_PROJECT=tt_um_mosbius_cmos5l
export MOSBIUS_PROJECT
mkdir -p build_cmos5l

netlist_cmos5l() {
    sch=$1
    out="build_cmos5l/$(basename "$sch" .sch).spice"
    rm -f "$out"
    xschem --rcfile xschemrc.cmos5l -n -q "$sch" || true
    if [ ! -f "$out" ]; then
        echo "xschem wrote no netlist for $sch (expected $out)" >&2
        exit 1
    fi
    # Check for missing symbols excluding CORNER (replaced by adapt_cmos5l_tb.py)
    if grep 'IS MISSING' "$out" | grep -qv 'CORNER'; then
        echo "$out has unresolved symbols:" >&2
        grep 'IS MISSING' "$out" >&2
        exit 1
    fi
}

echo "== [cmos5l] netlisting examples/$dir/$design.sch"
netlist_cmos5l "examples/$dir/$design.sch"

echo "== [cmos5l] routing build_cmos5l/$design.spice"
python3 -m mosbius.cli route --project "$MOSBIUS_PROJECT" \
    "build_cmos5l/$design.spice" --out "build_cmos5l/$design.mosbius.json"

echo "== [cmos5l] building build_cmos5l/${design}_routed.spice"
python3 -m mosbius.cli simulate --project "$MOSBIUS_PROJECT" \
    "build_cmos5l/$design.mosbius.json"

echo "== [cmos5l] netlisting examples/$dir/tb_$design.sch"
netlist_cmos5l "examples/$dir/tb_$design.sch"
python3 tools/sim/adapt_cmos5l_tb.py "build_cmos5l/tb_$design.spice"

echo "== [cmos5l] running ngspice"
cp .spiceinit.cmos5l build_cmos5l/.spiceinit
log="build_cmos5l/ngspice_tb_$design.log"
if ! ( cd build_cmos5l && ngspice -b "tb_$design.spice" > "ngspice_tb_$design.log" 2>&1 ); then
    echo "ngspice exited non-zero -- tail of $log:" >&2
    tail -40 "$log" >&2
    exit 1
fi

if grep -qiE "^Fatal:|Simulation interrupted|run simulation\(s\) aborted" "$log"; then
    echo "ngspice reported fatal/aborted simulation in $log:" >&2
    grep -iE "^Fatal:|Simulation interrupted|aborted|Error" "$log" | head -30 >&2
    exit 1
fi

echo "== [cmos5l] $design simulation complete. Measurements:"
grep -E "^[a-zA-Z0-9_]+\s+=\s+" "$log" || tail -25 "$log"
