#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Extract canonical metrics and downsampled waveforms from one ngspice run."""

from __future__ import annotations

import argparse
import csv
import json
import math
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent))
from mosbius.chips import CMOS5L, GF180, KANG, TNT  # noqa: E402

PLATFORM_CHIP = {
    "sky130_tnt": TNT,
    "sky130_kang": KANG,
    "gf180": GF180,
    "cmos5l": CMOS5L,
}

DESIGN_BY_EXAMPLE = {
    "inverter": "inverter",
    "ring": "ring",
    "diffamp": "diffamp",
    "pdiffamp": "pdiffamp",
    "srlatch": "srlatch",
    "otabuf": "otabuf",
    "currentsource": "currentsource",
}

_NUM = r"([+-]?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)"


def parse_meas(log_text: str) -> dict[str, float]:
    out: dict[str, float] = {}
    for line in log_text.splitlines():
        m = re.match(rf"^\s*([a-zA-Z_][a-zA-Z0-9_]*)\s*=\s*{_NUM}\b", line)
        if m:
            out[m.group(1)] = float(m.group(2))
    return out


def read_wrdata_2col(path: Path) -> tuple[list[float], list[float]]:
    xs: list[float] = []
    ys: list[float] = []
    if not path.exists():
        return xs, ys
    for line in path.read_text().splitlines():
        parts = line.split()
        if len(parts) < 2:
            continue
        try:
            xs.append(float(parts[0]))
            ys.append(float(parts[1]))
        except ValueError:
            continue
    return xs, ys


def read_wrdata_multi(path: Path, ncols: int) -> list[list[float]]:
    cols: list[list[float]] = [[] for _ in range(ncols)]
    if not path.exists():
        return cols
    for line in path.read_text().splitlines():
        parts = line.split()
        if len(parts) < ncols:
            continue
        try:
            vals = [float(parts[i]) for i in range(ncols)]
        except ValueError:
            continue
        for i, v in enumerate(vals):
            cols[i].append(v)
    return cols


def downsample_indices(n: int, max_pts: int = 800) -> list[int]:
    if n <= max_pts:
        return list(range(n))
    step = (n - 1) / (max_pts - 1)
    idx = [round(i * step) for i in range(max_pts)]
    idx[-1] = n - 1
    return idx


def steady_state_freq_hz(ts: list[float], vs: list[float]) -> float | None:
    """Measure steady-state oscillation frequency from the second half of a transient trace."""
    n = len(ts)
    if n < 30:
        return None
    start = n // 2
    v_seg = vs[start:]
    vmin, vmax = min(v_seg), max(v_seg)
    if vmax - vmin < 0.05:
        return None
    mid = 0.5 * (vmin + vmax)
    hyst = 0.1 * (vmax - vmin)
    crossings: list[float] = []
    armed = v_seg[0] < (mid - hyst)
    for i in range(start, n - 1):
        v0, v1 = vs[i], vs[i + 1]
        if not armed:
            if v0 < (mid - hyst):
                armed = True
        else:
            if v0 < mid <= v1 and (v1 != v0):
                frac = (mid - v0) / (v1 - v0)
                crossings.append(ts[i] + frac * (ts[i + 1] - ts[i]))
                armed = False
    if len(crossings) < 2:
        return None
    periods = sorted(crossings[i + 1] - crossings[i] for i in range(len(crossings) - 1))
    med_period = periods[len(periods) // 2]
    return (1.0 / med_period) if med_period > 0 else None


def write_wave_csv(path: Path, headers: list[str], columns: list[list[float]], max_pts: int = 800) -> None:
    if not columns or not columns[0]:
        return
    n = min(len(c) for c in columns)
    idx = downsample_indices(n, max_pts)
    with path.open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(headers)
        for i in idx:
            w.writerow([f"{columns[c][i]:.6g}" for c in range(len(headers))])


def inverter_dc_metrics(vin: list[float], vout: list[float]) -> dict[str, float]:
    if len(vin) < 5:
        return {}
    # Trip point: vout == vin crossing
    v_trip = math.nan
    peak_gain = 0.0
    for i in range(len(vin) - 1):
        d1 = vout[i] - vin[i]
        d2 = vout[i + 1] - vin[i + 1]
        if d1 * d2 <= 0 and (d1 != d2):
            frac = abs(d1) / (abs(d1) + abs(d2))
            v_trip = vin[i] + frac * (vin[i + 1] - vin[i])
        dv = vin[i + 1] - vin[i]
        if abs(dv) > 1e-12:
            slope = (vout[i + 1] - vout[i]) / dv
            if abs(slope) > abs(peak_gain):
                peak_gain = slope
    return {
        "voh": vout[0],
        "vol": vout[-1],
        "v_trip": v_trip,
        "peak_gain": peak_gain,
    }


def currentsource_rout(vs: list[float], currents: list[float], vmin: float = 0.5, vmax: float = 2.3) -> float:
    pts = [(v, i) for v, i in zip(vs, currents) if vmin <= v <= vmax]
    if len(pts) < 2:
        return math.nan
    v0, i0 = pts[0]
    v1, i1 = pts[-1]
    di = abs(i1 - i0)
    if di < 1e-12:
        return math.nan
    return abs(v1 - v0) / di


def extract(platform: str, example: str, build_dir: Path, out_dir: Path, runtime_s: float) -> dict:
    chip = PLATFORM_CHIP[platform]
    design = DESIGN_BY_EXAMPLE[example]
    log_path = build_dir / f"ngspice_tb_{design}.log"
    routed_json = build_dir / f"{design}.mosbius.json"

    log_text = log_path.read_text(errors="replace")
    raw_meas = parse_meas(log_text)
    routed_meta = json.loads(routed_json.read_text()) if routed_json.exists() else {}

    metrics: dict[str, float | str | None] = {}

    if example == "inverter":
        vin_d, vout_d = read_wrdata_2col(build_dir / "inverter_dc_drawn.txt")
        vin_r, vout_r = read_wrdata_2col(build_dir / "inverter_dc_routed.txt")
        dc_d = inverter_dc_metrics(vin_d, vout_d)
        dc_r = inverter_dc_metrics(vin_r, vout_r)
        metrics.update({
            "voh_drawn_v": raw_meas.get("voh_drawn", dc_d.get("voh")),
            "voh_routed_v": raw_meas.get("voh_routed", dc_r.get("voh")),
            "vol_drawn_v": raw_meas.get("vol_drawn", dc_d.get("vol")),
            "vol_routed_v": raw_meas.get("vol_routed", dc_r.get("vol")),
            "vtrip_drawn_v": dc_d.get("v_trip"),
            "vtrip_routed_v": dc_r.get("v_trip"),
            "peak_gain_drawn": dc_d.get("peak_gain"),
            "peak_gain_routed": dc_r.get("peak_gain"),
            "trise_drawn_ns": raw_meas["trise_drawn"] * 1e9 if "trise_drawn" in raw_meas else None,
            "trise_routed_ns": raw_meas["trise_routed"] * 1e9 if "trise_routed" in raw_meas else None,
        })
        write_wave_csv(out_dir / "inverter_dc.csv", ["vin", "vout_drawn", "vout_routed"], [vin_d, vout_d, vout_r], 500)
        t_in, vin_t = read_wrdata_2col(build_dir / "inverter_tb_in.txt")
        _, vout_td = read_wrdata_2col(build_dir / "inverter_tb_out_drawn.txt")
        _, vout_tr = read_wrdata_2col(build_dir / "inverter_tb_out_routed.txt")
        write_wave_csv(out_dir / "inverter_tran.csv", ["t", "vin", "vout_drawn", "vout_routed"], [t_in, vin_t, vout_td, vout_tr], 600)

    elif example == "ring":
        t_d, v_d = read_wrdata_2col(build_dir / "ring_tb_out_drawn.txt")
        t_r, v_r = read_wrdata_2col(build_dir / "ring_tb_out_routed.txt")
        fd = steady_state_freq_hz(t_d, v_d) or raw_meas.get("freq_drawn")
        fr = steady_state_freq_hz(t_r, v_r) or raw_meas.get("freq_routed")
        vpp_d = (max(v_d[len(v_d)//2:]) - min(v_d[len(v_d)//2:])) if len(v_d) > 20 else None
        vpp_r = (max(v_r[len(v_r)//2:]) - min(v_r[len(v_r)//2:])) if len(v_r) > 20 else None
        metrics.update({
            "freq_drawn_mhz": fd / 1e6 if fd else None,
            "freq_routed_mhz": fr / 1e6 if fr else None,
            "slowdown_ratio": (fd / fr) if (fd and fr) else None,
            "vpp_drawn_v": vpp_d,
            "vpp_routed_v": vpp_r,
        })
        write_wave_csv(out_dir / "ring_drawn.csv", ["t", "vout_drawn"], [t_d, v_d], 700)
        write_wave_csv(out_dir / "ring_routed.csv", ["t", "vout_routed"], [t_r, v_r], 700)

    elif example in ("diffamp", "pdiffamp"):
        prefix = example
        step = 0.04 if example == "diffamp" else 0.01
        gd_p = raw_meas.get("gain_drawn_pos")
        gd_n = raw_meas.get("gain_drawn_neg")
        gr_p = raw_meas.get("gain_routed_pos")
        gr_n = raw_meas.get("gain_routed_neg")
        metrics.update({
            "vout_drawn_base_v": raw_meas.get("vout_drawn_base"),
            "vout_routed_base_v": raw_meas.get("vout_routed_base"),
            "gain_drawn_pos": gd_p,
            "gain_drawn_neg": gd_n,
            "gain_drawn_avg": ((gd_p + gd_n) / 2.0) if (gd_p is not None and gd_n is not None) else None,
            "gain_routed_pos": gr_p,
            "gain_routed_neg": gr_n,
            "gain_routed_avg": ((gr_p + gr_n) / 2.0) if (gr_p is not None and gr_n is not None) else None,
            "vin_step_v": step,
        })
        t_in, v_in = read_wrdata_2col(build_dir / f"{prefix}_tb_inp.txt")
        _, v_d = read_wrdata_2col(build_dir / f"{prefix}_tb_out_drawn.txt")
        _, v_r = read_wrdata_2col(build_dir / f"{prefix}_tb_out_routed.txt")
        write_wave_csv(out_dir / f"{prefix}_tran.csv", ["t", "vinp", "vout_drawn", "vout_routed"], [t_in, v_in, v_d, v_r], 700)

    elif example == "srlatch":
        metrics.update({
            "qd_after_set_v": raw_meas.get("qd_after_set"),
            "qr_after_set_v": raw_meas.get("qr_after_set"),
            "qd_after_reset_v": raw_meas.get("qd_after_reset"),
            "qr_after_reset_v": raw_meas.get("qr_after_reset"),
            "treset_drawn_ns": raw_meas["treset_drawn"] * 1e9 if "treset_drawn" in raw_meas else None,
            "treset_routed_ns": raw_meas["treset_routed"] * 1e9 if "treset_routed" in raw_meas else None,
        })
        t_s, v_s = read_wrdata_2col(build_dir / "srlatch_tb_set.txt")
        _, v_r = read_wrdata_2col(build_dir / "srlatch_tb_reset.txt")
        _, v_qd = read_wrdata_2col(build_dir / "srlatch_tb_out_drawn.txt")
        _, v_qr = read_wrdata_2col(build_dir / "srlatch_tb_out_routed.txt")
        write_wave_csv(out_dir / "srlatch_tran.csv", ["t", "set", "reset", "out_drawn", "out_routed"], [t_s, v_s, v_r, v_qd, v_qr], 700)

    elif example == "otabuf":
        vd_lo = raw_meas.get("vout_drawn_lo")
        vd_hi = raw_meas.get("vout_drawn_hi")
        vr_lo = raw_meas.get("vout_routed_lo")
        vr_hi = raw_meas.get("vout_routed_hi")
        vi_lo = raw_meas.get("vin_lo")
        vi_hi = raw_meas.get("vin_hi")
        slope_d = ((vd_hi - vd_lo) / (vi_hi - vi_lo)) if None not in (vd_lo, vd_hi, vi_lo, vi_hi) else None
        slope_r = ((vr_hi - vr_lo) / (vi_hi - vi_lo)) if None not in (vr_lo, vr_hi, vi_lo, vi_hi) else None
        metrics.update({
            "slope_drawn": slope_d,
            "slope_routed": slope_r,
            "off_drawn_lo_mv": raw_meas["off_drawn_lo"] * 1e3 if "off_drawn_lo" in raw_meas else None,
            "off_drawn_mid_mv": raw_meas["off_drawn_mid"] * 1e3 if "off_drawn_mid" in raw_meas else None,
            "off_drawn_hi_mv": raw_meas["off_drawn_hi"] * 1e3 if "off_drawn_hi" in raw_meas else None,
            "off_routed_lo_mv": raw_meas["off_routed_lo"] * 1e3 if "off_routed_lo" in raw_meas else None,
            "off_routed_mid_mv": raw_meas["off_routed_mid"] * 1e3 if "off_routed_mid" in raw_meas else None,
            "off_routed_hi_mv": raw_meas["off_routed_hi"] * 1e3 if "off_routed_hi" in raw_meas else None,
            "slew_drawn_vus": raw_meas["slew_rate_drawn"] / 1e6 if "slew_rate_drawn" in raw_meas else None,
            "slew_routed_vus": raw_meas["slew_rate_routed"] / 1e6 if "slew_rate_routed" in raw_meas else None,
        })
        # wrdata otabuf_tb.txt v(in) v(out_drawn) v(out_routed) -> 6 columns (t1, v1, t2, v2, t3, v3)
        cols = read_wrdata_multi(build_dir / "otabuf_tb.txt", 6)
        if cols[0]:
            write_wave_csv(out_dir / "otabuf_tran.csv", ["t", "vin", "vout_drawn", "vout_routed"], [cols[0], cols[1], cols[3], cols[5]], 750)

    elif example == "currentsource":
        # wrdata currentsource_tb.txt i(vam_source_drawn) i(vam_source_routed) i(vam_sink_drawn) i(vam_sink_routed) -> 8 cols
        cols = read_wrdata_multi(build_dir / "currentsource_tb.txt", 8)
        def _interp_at(xs: list[float], ys: list[float], x_tgt: float = 1.65) -> float | None:
            for i in range(len(xs) - 1):
                if (xs[i] <= x_tgt <= xs[i + 1]) or (xs[i + 1] <= x_tgt <= xs[i]):
                    dx = xs[i + 1] - xs[i]
                    f = (x_tgt - xs[i]) / dx if abs(dx) > 1e-12 else 0.0
                    return ys[i] + f * (ys[i + 1] - ys[i])
            return None
        r_src_d = currentsource_rout(cols[0], cols[1]) if cols[0] else math.nan
        r_src_r = currentsource_rout(cols[2], cols[3]) if cols[2] else math.nan
        r_snk_d = currentsource_rout(cols[4], cols[5]) if cols[4] else math.nan
        r_snk_r = currentsource_rout(cols[6], cols[7]) if cols[6] else math.nan
        isrc_d = raw_meas["i_source_drawn"] if "i_source_drawn" in raw_meas else (_interp_at(cols[0], cols[1]) if cols[0] else None)
        isrc_r = raw_meas["i_source_routed"] if "i_source_routed" in raw_meas else (_interp_at(cols[2], cols[3]) if cols[2] else None)
        isnk_d = raw_meas["i_sink_drawn"] if "i_sink_drawn" in raw_meas else (_interp_at(cols[4], cols[5]) if cols[4] else None)
        isnk_r = raw_meas["i_sink_routed"] if "i_sink_routed" in raw_meas else (_interp_at(cols[6], cols[7]) if cols[6] else None)
        metrics.update({
            "i_source_drawn_ua": isrc_d * 1e6 if isrc_d is not None else None,
            "i_source_routed_ua": isrc_r * 1e6 if isrc_r is not None else None,
            "i_sink_drawn_ua": isnk_d * 1e6 if isnk_d is not None else None,
            "i_sink_routed_ua": isnk_r * 1e6 if isnk_r is not None else None,
            "rout_source_drawn_kohm": r_src_d / 1e3 if not math.isnan(r_src_d) else None,
            "rout_source_routed_kohm": r_src_r / 1e3 if not math.isnan(r_src_r) else None,
            "rout_sink_drawn_kohm": r_snk_d / 1e3 if not math.isnan(r_snk_d) else None,
            "rout_sink_routed_kohm": r_snk_r / 1e3 if not math.isnan(r_snk_r) else None,
        })
        if cols[0]:
            write_wave_csv(
                out_dir / "currentsource_dc.csv",
                ["v", "i_source_drawn", "i_source_routed", "i_sink_drawn", "i_sink_routed"],
                [cols[0], cols[1], cols[3], cols[5], cols[7]],
                400,
            )

    payload = {
        "platform": platform,
        "chip_key": chip.key,
        "macro": chip.macro,
        "title": chip.title,
        "pdk": chip.pdk,
        "vdpwr": chip.vdpwr,
        "vapwr": 3.3,
        "example": example,
        "bitstream": routed_meta.get("bitstream"),
        "net_rows": routed_meta.get("net_rows", {}),
        "runtime_s": runtime_s,
        "metrics": metrics,
    }
    out_dir.mkdir(parents=True, exist_ok=True)
    out_json = out_dir / f"{example}.json"
    out_json.write_text(json.dumps(payload, indent=2) + "\n")
    print(f"Wrote {out_json}")
    return payload


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--platform", required=True, choices=sorted(PLATFORM_CHIP))
    ap.add_argument("--example", required=True, choices=sorted(DESIGN_BY_EXAMPLE))
    ap.add_argument("--build-dir", type=Path, required=True)
    ap.add_argument("--out-dir", type=Path, required=True)
    ap.add_argument("--runtime", type=float, default=0.0)
    args = ap.parse_args()
    extract(args.platform, args.example, args.build_dir, args.out_dir, args.runtime)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
