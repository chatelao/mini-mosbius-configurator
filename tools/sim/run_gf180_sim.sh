#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Run as-drawn vs as-routed ngspice simulation for one example on GlobalFoundries GF180MCU.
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
        echo "usage: sh tools/sim/run_gf180_sim.sh <inverter|ring|diffamp|pdiffamp|srlatch|otabuf|currentsource>" >&2
        exit 2
        ;;
esac

cd "$(dirname "$0")/../.."

MOSBIUS_PROJECT=tt_um_tnt_mosbius_gf180
export MOSBIUS_PROJECT
mkdir -p build_gf180

netlist_gf180() {
    sch=$1
    out="build_gf180/$(basename "$sch" .sch).spice"
    rm -f "$out"
    xschem --rcfile xschemrc.gf180 -n -q "$sch" || true
    if [ ! -f "$out" ]; then
        echo "xschem wrote no netlist for $sch (expected $out)" >&2
        exit 1
    fi
    if grep 'IS MISSING' "$out" | grep -qv 'CORNER'; then
        echo "$out has unresolved symbols:" >&2
        grep 'IS MISSING' "$out" >&2
        exit 1
    fi
}

echo "== [gf180] netlisting examples/$dir/$design.sch"
netlist_gf180 "examples/$dir/$design.sch"

echo "== [gf180] routing build_gf180/$design.spice"
python3 -m mosbius.cli route --project "$MOSBIUS_PROJECT" \
    "build_gf180/$design.spice" --out "build_gf180/$design.mosbius.json"

echo "== [gf180] building build_gf180/${design}_routed.spice"
python3 -m mosbius.cli simulate --project "$MOSBIUS_PROJECT" \
    "build_gf180/$design.mosbius.json"

echo "== [gf180] netlisting examples/$dir/tb_$design.sch"
netlist_gf180 "examples/$dir/tb_$design.sch"
python3 tools/sim/adapt_gf180_tb.py "build_gf180/tb_$design.spice"

echo "== [gf180] running ngspice"
cp .spiceinit.gf180 build_gf180/.spiceinit
log="build_gf180/ngspice_tb_$design.log"
if ! ( cd build_gf180 && ngspice -b "tb_$design.spice" > "ngspice_tb_$design.log" 2>&1 ); then
    echo "ngspice exited non-zero -- tail of $log:" >&2
    tail -40 "$log" >&2
    exit 1
fi

if grep -qiE "^Fatal:|Simulation interrupted|run simulation\(s\) aborted" "$log"; then
    echo "ngspice reported fatal/aborted simulation in $log:" >&2
    grep -iE "^Fatal:|Simulation interrupted|aborted|Error" "$log" | head -30 >&2
    exit 1
fi

echo "== [gf180] $design simulation complete. Measurements:"
grep -E "^[a-zA-Z0-9_]+\s+=\s+" "$log" || tail -25 "$log"
