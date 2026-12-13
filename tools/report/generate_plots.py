#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Aggregate simulation + silicon metrics into build_report/report_data.json and generate
10 publication-grade Okabe-Ito vector SVG figures into build_report/figures/.
"""

from __future__ import annotations

import csv
import datetime as dt
import json
import math
import subprocess
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(REPO_ROOT))
from mosbius.chips import CMOS5L, GF180, KANG, TNT  # noqa: E402

DATA_DIR = REPO_ROOT / "build_report" / "data"
FIG_DIR = REPO_ROOT / "build_report" / "figures"
OUT_JSON = REPO_ROOT / "build_report" / "report_data.json"
SILICON_JSON = REPO_ROOT / "docs" / "report" / "silicon_reference.json"

PLATFORMS = [
    {
        "key": "sky130_tnt",
        "chip": TNT,
        "label": "SKY130 (TNT)",
        "short": "SKY130 TNT",
        "foundry": "SkyWater 130 nm",
        "slot": "3x2 TT tiles",
        "area_um2": "~150,000",
        "bits": 192,
        "pin_attach": "Bonded (direct)",
        "etr_pins": 12,
        "bulk_policy": "Rail-tied (GND / VAPWR)",
        "model_type": "BSIM4 (sky130A)",
        "switch_cell": "tt_asw_3v3",
        "shuttle": "ttsky25a / 26a / 26b",
        "color": "#0072B2",
    },
    {
        "key": "sky130_kang",
        "chip": KANG,
        "label": "SKY130 (Kang)",
        "short": "SKY130 Kang",
        "foundry": "SkyWater 130 nm",
        "slot": "3x2 TT tiles",
        "area_um2": "~150,000",
        "bits": 196,
        "pin_attach": "Switched (cfg_bus_ext)",
        "etr_pins": 12,
        "bulk_policy": "Bulk-to-source (deep n-well)",
        "model_type": "BSIM4 (sky130A)",
        "switch_cell": "tt_asw_3v3",
        "shuttle": "ttsky25a",
        "color": "#009E73",
    },
    {
        "key": "gf180",
        "chip": GF180,
        "label": "GF180MCU (TNT)",
        "short": "GF180MCU",
        "foundry": "GlobalFoundries 180 nm",
        "slot": "3x2 TT tiles",
        "area_um2": "~215,000",
        "bits": 192,
        "pin_attach": "Bonded (direct)",
        "etr_pins": 22,
        "bulk_policy": "Rail-tied (GND / VAPWR)",
        "model_type": "BSIM4 (gf180mcuD)",
        "switch_cell": "asw_5v0 + lv2hv",
        "shuttle": "ttboat26",
        "color": "#D55E00",
    },
    {
        "key": "cmos5l",
        "chip": CMOS5L,
        "label": "IHP CMOS5L (Chatelao)",
        "short": "IHP CMOS5L",
        "foundry": "IHP 130 nm (5-metal)",
        "slot": "2x2 TT tiles",
        "area_um2": "126,856 (404x314)",
        "bits": 196,
        "pin_attach": "Switched (cfg_bus_ext)",
        "etr_pins": 16,
        "bulk_policy": "PMOS bulk-to-src; NMOS GND",
        "model_type": "PSP103 OSDI",
        "switch_cell": "mosbius_asw_3v3 + lv2hv",
        "shuttle": "ttihp27a",
        "color": "#6A3D9A",
    },
]

EXAMPLES = ["inverter", "ring", "diffamp", "pdiffamp", "srlatch", "otabuf", "currentsource"]


def _mpl():
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    import numpy as np
    return plt, np


def configure_mpl() -> None:
    plt, _ = _mpl()
    plt.rcParams.update({
        "font.family": "sans-serif",
        "font.sans-serif": ["DejaVu Sans", "Liberation Sans", "Helvetica"],
        "font.size": 9.0,
        "axes.titlesize": 10.0,
        "axes.titleweight": "bold",
        "axes.labelsize": 9.0,
        "xtick.labelsize": 8.2,
        "ytick.labelsize": 8.2,
        "legend.fontsize": 7.8,
        "axes.spines.top": False,
        "axes.spines.right": False,
        "axes.grid": True,
        "grid.alpha": 0.28,
        "grid.linewidth": 0.6,
        "lines.linewidth": 1.6,
        "svg.fonttype": "none",
    })


def git_sha() -> str:
    try:
        return subprocess.check_output(
            ["git", "rev-parse", "--short", "HEAD"], cwd=REPO_ROOT, text=True
        ).strip()
    except Exception:
        return "unknown"


def read_csv_cols(path: Path) -> dict[str, Any]:
    _, np = _mpl()
    if not path.exists():
        return {}
    with path.open() as f:
        reader = csv.reader(f)
        headers = next(reader, None)
        if not headers:
            return {}
        cols: list[list[float]] = [[] for _ in headers]
        for row in reader:
            if len(row) < len(headers):
                continue
            for i, val in enumerate(row[: len(headers)]):
                cols[i].append(float(val))
    return {h: np.asarray(c, dtype=float) for h, c in zip(headers, cols)}


def load_all_data() -> dict:
    benchmarks: dict[str, dict[str, dict]] = {ex: {} for ex in EXAMPLES}
    for p in PLATFORMS:
        pkey = p["key"]
        for ex in EXAMPLES:
            jp = DATA_DIR / pkey / f"{ex}.json"
            if jp.exists():
                benchmarks[ex][pkey] = json.loads(jp.read_text())

    ron_path = DATA_DIR / "switch_ron.json"
    switch_ron = json.loads(ron_path.read_text()) if ron_path.exists() else {"cases": []}
    silicon = json.loads(SILICON_JSON.read_text()) if SILICON_JSON.exists() else {}

    plat_records = []
    for p in PLATFORMS:
        chip = p["chip"]
        bus_a = [round(chip.bus_wire_cap[f"bus_A[{r}]"] * 1e15, 2) for r in range(1, 7)]
        bus_b = [round(chip.bus_wire_cap[f"bus_B[{r}]"] * 1e15, 2) for r in range(1, 7)]
        all_caps = bus_a + bus_b
        # Count Ccpl_ lines in device_library to get exact coupling cap value & count
        ccpl_vals = []
        for line in chip.device_library.read_text().splitlines():
            if line.startswith("Ccpl_"):
                tok = line.split()[-1]
                if tok.endswith("f"):
                    ccpl_vals.append(float(tok[:-1]))
        plat_records.append({
            "key": p["key"],
            "chip_key": chip.key,
            "macro": chip.macro,
            "title": chip.title,
            "label": p["label"],
            "short": p["short"],
            "foundry": p["foundry"],
            "pdk": chip.pdk,
            "vdpwr": chip.vdpwr,
            "vapwr": 3.3,
            "slot": p["slot"],
            "area_um2": p["area_um2"],
            "bits": p["bits"],
            "pin_attach": p["pin_attach"],
            "etr_pins": p["etr_pins"],
            "bulk_policy": p["bulk_policy"],
            "model_type": p["model_type"],
            "switch_cell": p["switch_cell"],
            "shuttle": p["shuttle"],
            "color": p["color"],
            "bus_a_ff": bus_a,
            "bus_b_ff": bus_b,
            "bus_mean_ff": round(sum(all_caps) / len(all_caps), 1),
            "bus_min_ff": min(all_caps),
            "bus_max_ff": max(all_caps),
            "coupling_cap_ff": round(ccpl_vals[0], 2) if ccpl_vals else 0.0,
            "coupling_count": len(ccpl_vals),
        })

    # Normalized radar scores [0..1] across 6 system/circuit axes (higher = better)
    def _m(ex: str, pkey: str, field: str) -> float | None:
        d = benchmarks.get(ex, {}).get(pkey, {}).get("metrics", {})
        v = d.get(field)
        return float(v) if isinstance(v, (int, float)) and not math.isnan(v) else None

    ron_mid_by_plat = {}
    for c in switch_ron.get("cases", []):
        k = c["key"]
        if k == "sky130":
            ron_mid_by_plat["sky130_tnt"] = c["ron_mid_ohm"]
            ron_mid_by_plat["sky130_kang"] = c["ron_mid_ohm"]
        elif k == "gf180_3v3":
            ron_mid_by_plat["gf180"] = c["ron_mid_ohm"]
        elif k == "cmos5l":
            ron_mid_by_plat["cmos5l"] = c["ron_mid_ohm"]

    def _norm_pos(vals: dict[str, float | None]) -> dict[str, float]:
        valid = [v for v in vals.values() if v is not None and v > 0]
        vmax = max(valid) if valid else 1.0
        return {k: round((v / vmax) if v is not None else 0.0, 3) for k, v in vals.items()}

    def _norm_inv(vals: dict[str, float | None]) -> dict[str, float]:
        valid = [v for v in vals.values() if v is not None and v > 0]
        vmin = min(valid) if valid else 1.0
        return {k: round((vmin / v) if (v is not None and v > 0) else 0.0, 3) for k, v in vals.items()}

    raw_axes = {
        "Routed Ring Speed": {p["key"]: _m("ring", p["key"], "freq_routed_mhz") for p in PLATFORMS},
        "Inverter Speed (1/trise)": {p["key"]: _m("inverter", p["key"], "trise_routed_ns") for p in PLATFORMS},
        "DiffAmp Gain": {p["key"]: _m("diffamp", p["key"], "gain_routed_avg") for p in PLATFORMS},
        "OTA Slew Rate": {p["key"]: _m("otabuf", p["key"], "slew_routed_vus") for p in PLATFORMS},
        "Switch Conductance (1/Ron)": {p["key"]: ron_mid_by_plat.get(p["key"]) for p in PLATFORMS},
        "Low Bus Parasitics (1/Cbus)": {pr["key"]: pr["bus_mean_ff"] for pr in plat_records},
    }
    inv_axes = {"Inverter Speed (1/trise)", "Switch Conductance (1/Ron)", "Low Bus Parasitics (1/Cbus)"}
    radar_scores = {
        ax: (_norm_inv(vals) if ax in inv_axes else _norm_pos(vals))
        for ax, vals in raw_axes.items()
    }

    ron_summary = [
        {
            "key": c["key"],
            "label": c["label"],
            "vdpwr": c["vdpwr"],
            "vapwr": c["vapwr"],
            "ron_min_ohm": round(c["ron_min_ohm"], 2),
            "ron_mid_ohm": round(c["ron_mid_ohm"], 2),
            "ron_max_ohm": round(c["ron_max_ohm"], 2),
        }
        for c in switch_ron.get("cases", [])
    ]

    return {
        "generated_at": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        "git_sha": git_sha(),
        "container_image": "hpretl/iic-osic-tools:2026.05",
        "platforms": plat_records,
        "switch_ron_summary": ron_summary,
        "switch_ron_raw": switch_ron,
        "silicon": silicon,
        "benchmarks": benchmarks,
        "radar_axes": list(raw_axes.keys()),
        "radar_scores": radar_scores,
    }


def save_svg(fig: Any, name: str) -> Path:
    plt, _ = _mpl()
    FIG_DIR.mkdir(parents=True, exist_ok=True)
    out = FIG_DIR / name
    fig.savefig(out, format="svg", bbox_inches="tight", pad_inches=0.08)
    plt.close(fig)
    return out


def plot_radar(data: dict) -> None:
    plt, np = _mpl()
    axes_names = data["radar_axes"]
    short_labels = {
        "Routed Ring Speed": "Routed Ring\nSpeed",
        "Inverter Speed (1/trise)": "Inverter Speed\n(1 / trise)",
        "DiffAmp Gain": "DiffAmp\nGain",
        "OTA Slew Rate": "OTA Slew\nRate",
        "Switch Conductance (1/Ron)": "Switch Cond.\n(1 / Ron)",
        "Low Bus Parasitics (1/Cbus)": "Low Bus Cap.\n(1 / Cbus)",
    }
    n = len(axes_names)
    angles = np.linspace(0, 2 * np.pi, n, endpoint=False).tolist()
    angles += angles[:1]

    fig = plt.figure(figsize=(6.4, 4.6))
    ax = fig.add_subplot(111, polar=True)
    ax.set_theta_offset(np.pi / 2)
    ax.set_theta_direction(-1)
    ax.set_ylim(0, 1.08)
    ax.set_yticks([0.25, 0.5, 0.75, 1.0])
    ax.set_yticklabels(["0.25", "0.50", "0.75", "1.0"], fontsize=7, color="#555555")
    ax.set_xticks(angles[:-1])
    ax.set_xticklabels([short_labels.get(a, a) for a in axes_names], fontsize=8.2)
    ax.tick_params(axis="x", pad=16)

    scores = data["radar_scores"]
    for p in data["platforms"]:
        vals = [scores[name].get(p["key"], 0.0) for name in axes_names]
        vals += vals[:1]
        ax.plot(angles, vals, color=p["color"], linewidth=2.0, label=p["label"])
        ax.fill(angles, vals, color=p["color"], alpha=0.10)

    ax.set_title("Normalized Cross-Platform Capability Scorecard (VAPWR = 3.3 V)", pad=22)
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.12), ncol=2, frameon=False)
    save_svg(fig, "fig00_radar_scorecard.svg")


def plot_bus_caps(data: dict) -> None:
    plt, np = _mpl()
    rows = [f"A[{i}]" for i in range(1, 7)] + [f"B[{i}]" for i in range(1, 7)]
    x = np.arange(len(rows))
    w = 0.20

    fig, ax = plt.subplots(figsize=(8.2, 3.5))
    offsets = [-1.5 * w, -0.5 * w, 0.5 * w, 1.5 * w]
    for idx, p in enumerate(data["platforms"]):
        vals = p["bus_a_ff"] + p["bus_b_ff"]
        ax.bar(x + offsets[idx], vals, width=w, color=p["color"], label=f"{p['label']} (mean {p['bus_mean_ff']:.0f} fF)")

    ax.axvline(5.5, color="#888888", linestyle=":", linewidth=1.0)
    ax.set_xticks(x)
    ax.set_xticklabels(rows)
    ax.set_ylabel("Extracted Bus Capacitance (fF)")
    ax.set_title("Magic-Extracted Analog Bus Row Capacitance (12 Matrix Rows)")
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.16), ncol=2, frameon=False)
    save_svg(fig, "fig01_bus_capacitance.svg")


def plot_switch_ron(data: dict) -> None:
    plt, _ = _mpl()
    cases = data["switch_ron_raw"].get("cases", [])
    style_map = {
        "sky130": ("#0072B2", "-", "SKY130 tt_asw_3v3 (VDPWR=1.8V, VAPWR=3.3V)"),
        "gf180_3v3": ("#D55E00", "-", "GF180 asw_5v0 (VDPWR=3.3V, VAPWR=3.3V)"),
        "gf180_5v0": ("#E69F00", "--", "GF180 asw_5v0 (VDPWR=3.3V, VAPWR=5.0V)"),
        "cmos5l": ("#6A3D9A", "-", "IHP CMOS5L mosbius_asw_3v3 (VDPWR=1.2V, VAPWR=3.3V)"),
    }
    fig, ax = plt.subplots(figsize=(7.6, 3.6))
    for c in cases:
        color, ls, lbl = style_map.get(c["key"], ("#333333", "-", c["label"]))
        ax.plot(c["vsig"], c["ron_ohm"], color=color, linestyle=ls, linewidth=2.0, label=f"{lbl} [mid={c['ron_mid_ohm']:.1f} Ω]")

    ax.set_xlabel("Signal Voltage V_sig (V)")
    ax.set_ylabel("Switch On-Resistance R_on (Ω)")
    ax.set_title("Analog Matrix Switch On-Resistance R_on(V_sig) Across Foundries")
    ax.set_xlim(0, 5.05)
    ax.set_ylim(0, None)
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.17), ncol=1, frameon=False)
    save_svg(fig, "fig02_switch_ron.svg")


def _val(data: dict, ex: str, pkey: str, field: str) -> float:
    v = data["benchmarks"].get(ex, {}).get(pkey, {}).get("metrics", {}).get(field)
    return float(v) if isinstance(v, (int, float)) and not math.isnan(v) else float("nan")


def _bar_legend_handles(include_silicon: bool = True):
    from matplotlib.patches import Patch
    handles = [
        Patch(facecolor="#6B7280", label="As-Drawn"),
        Patch(facecolor="#0072B2", label="As-Routed (platform color)"),
    ]
    if include_silicon:
        handles.append(Patch(facecolor="#111827", hatch="//", edgecolor="white", label="On-Silicon"))
    return handles


def plot_inverter(data: dict) -> None:
    plt, np = _mpl()
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(9.2, 3.7))
    for p in data["platforms"]:
        c = read_csv_cols(DATA_DIR / p["key"] / "inverter_dc.csv")
        if c:
            ax1.plot(c["vin"], c["vout_routed"], color=p["color"], label=f"{p['short']} routed")
            ax1.plot(c["vin"], c["vout_drawn"], color=p["color"], linestyle="--", alpha=0.55)
    ax1.plot([0, 3.3], [0, 3.3], color="#999999", linestyle=":", linewidth=0.9, label="Vout = Vin")
    ax1.set_xlabel("Input Voltage V_in (V)")
    ax1.set_ylabel("Output Voltage V_out (V)")
    ax1.set_title("CMOS Inverter VTC (Solid=Routed, Dashed=Drawn)")
    ax1.set_xlim(0, 3.3)
    ax1.set_ylim(-0.05, 3.45)
    ax1.legend(loc="lower left", frameon=True, framealpha=0.92)

    labels = [p["short"] for p in data["platforms"]]
    x = np.arange(len(labels))
    w = 0.25
    drawn = [_val(data, "inverter", p["key"], "trise_drawn_ns") for p in data["platforms"]]
    routed = [_val(data, "inverter", p["key"], "trise_routed_ns") for p in data["platforms"]]
    silicon = [
        data["silicon"].get(p["key"], {}).get("inverter", {}).get("trise_ns", np.nan)
        for p in data["platforms"]
    ]
    ax2.bar(x - w, drawn, width=w, color="#6B7280")
    ax2.bar(x, routed, width=w, color=[p["color"] for p in data["platforms"]])
    for xi, sv in zip(x + w, silicon):
        if not np.isnan(sv):
            ax2.bar(xi, sv, width=w, color="#111827", hatch="//", edgecolor="white")
    for xi, rv in zip(x, routed):
        if not np.isnan(rv):
            ax2.text(xi, rv + 0.6, f"{rv:.1f}", ha="center", va="bottom", fontsize=7.5)
    ymax = max([v for v in drawn + routed + silicon if not np.isnan(v)] or [40])
    ax2.set_ylim(0, ymax * 1.24)
    ax2.set_xticks(x)
    ax2.set_xticklabels(labels, rotation=12)
    ax2.set_ylabel("10%–90% Rise Time (ns)")
    ax2.set_title("Inverter Rise Time (10 MΩ || 10 pF Probe)")
    ax2.legend(handles=_bar_legend_handles(True), loc="upper center", ncol=3, frameon=False, fontsize=7.3)
    fig.tight_layout()
    save_svg(fig, "fig03_inverter.svg")


def plot_ring(data: dict) -> None:
    plt, np = _mpl()
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(9.2, 3.7))
    for p in data["platforms"]:
        c = read_csv_cols(DATA_DIR / p["key"] / "ring_routed.csv")
        if c:
            t_ns = c["t"] * 1e9
            mask = t_ns >= (t_ns[-1] - 80.0)
            ax1.plot(t_ns[mask] - t_ns[mask][0], c["vout_routed"][mask], color=p["color"], label=p["short"])
    ax1.set_xlabel("Relative Steady-State Time (ns)")
    ax1.set_ylabel("Output Voltage (V)")
    ax1.set_ylim(-0.05, 3.85)
    ax1.set_title("Routed 3-Stage Ring Oscillator (80 ns Window)")
    ax1.legend(loc="upper center", ncol=2, frameon=True, framealpha=0.92)

    labels = [p["short"] for p in data["platforms"]]
    x = np.arange(len(labels))
    w = 0.28
    routed = [_val(data, "ring", p["key"], "freq_routed_mhz") for p in data["platforms"]]
    silicon = [
        data["silicon"].get(p["key"], {}).get("ring", {}).get("freq_mhz", np.nan)
        for p in data["platforms"]
    ]
    bars = ax2.bar(x - w / 2, routed, width=w, color=[p["color"] for p in data["platforms"]])
    for xi, sv in zip(x + w / 2, silicon):
        if not np.isnan(sv):
            ax2.bar(xi, sv, width=w, color="#111827", hatch="//", edgecolor="white")
    for rect, p in zip(bars, data["platforms"]):
        val = rect.get_height()
        sd = _val(data, "ring", p["key"], "slowdown_ratio")
        if not np.isnan(val):
            lbl = f"{val:.1f} MHz\n({sd:.0f}x)" if not np.isnan(sd) else f"{val:.1f}"
            ax2.text(rect.get_x() + rect.get_width() / 2, val + 1.0, lbl, ha="center", va="bottom", fontsize=7.2)
    from matplotlib.patches import Patch
    handles = [
        Patch(facecolor="#0072B2", label="As-Routed (platform color)"),
        Patch(facecolor="#111827", hatch="//", edgecolor="white", label="On-Silicon"),
    ]
    ax2.set_xticks(x)
    ax2.set_xticklabels(labels, rotation=12)
    ax2.set_ylabel("Routed Oscillation Frequency (MHz)")
    ax2.set_title("Routed Ring Frequency & Parasitic Slowdown")
    ax2.set_ylim(0, max([v for v in routed + silicon if not np.isnan(v)] or [60]) * 1.30)
    ax2.legend(handles=handles, loc="upper center", ncol=2, frameon=False, fontsize=7.5)
    fig.tight_layout()
    save_svg(fig, "fig04_ring.svg")


def _plot_diffamp_common(data: dict, example: str, title_prefix: str, figname: str) -> None:
    plt, np = _mpl()
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(9.2, 3.7))
    for p in data["platforms"]:
        c = read_csv_cols(DATA_DIR / p["key"] / f"{example}_tran.csv")
        if c:
            ax1.plot(c["t"] * 1e6, c["vout_routed"], color=p["color"], label=f"{p['short']} routed")
    ax1.set_xlabel("Time (µs)")
    ax1.set_ylabel("Output Voltage V_out (V)")
    ax1.set_title(f"{title_prefix} Routed Step Response")
    if ax1.get_legend_handles_labels()[0]:
        ax1.legend(loc="best", ncol=2, frameon=True, framealpha=0.92)

    labels = [p["short"] for p in data["platforms"]]
    x = np.arange(len(labels))
    w = 0.25
    drawn = [_val(data, example, p["key"], "gain_drawn_avg") for p in data["platforms"]]
    routed = [_val(data, example, p["key"], "gain_routed_avg") for p in data["platforms"]]
    silicon = [
        data["silicon"].get(p["key"], {}).get(example, {}).get("gain_avg", np.nan)
        for p in data["platforms"]
    ]
    ax2.bar(x - w, drawn, width=w, color="#6B7280")
    ax2.bar(x, routed, width=w, color=[p["color"] for p in data["platforms"]])
    for xi, sv in zip(x + w, silicon):
        if not np.isnan(sv):
            ax2.bar(xi, sv, width=w, color="#111827", hatch="//", edgecolor="white")
    for xi, rv in zip(x, routed):
        if not np.isnan(rv):
            ax2.text(xi, rv + 0.5, f"{rv:.1f}", ha="center", va="bottom", fontsize=7.5)
    ax2.set_xticks(x)
    ax2.set_xticklabels(labels, rotation=12)
    ax2.set_ylabel("Small-Signal Voltage Gain (V/V)")
    ax2.set_title(f"{title_prefix} Differential Gain")
    ax2.set_ylim(0, max([v for v in drawn + routed + silicon if not np.isnan(v)] or [25]) * 1.26)
    ax2.legend(handles=_bar_legend_handles(True), loc="upper center", ncol=3, frameon=False, fontsize=7.3)
    fig.tight_layout()
    save_svg(fig, figname)


def plot_srlatch(data: dict) -> None:
    plt, np = _mpl()
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(9.2, 3.7))
    for p in data["platforms"]:
        c = read_csv_cols(DATA_DIR / p["key"] / "srlatch_tran.csv")
        if c:
            ax1.plot(c["t"] * 1e6, c["out_routed"], color=p["color"], label=f"{p['short']} Q_routed")
    ax1.set_xlabel("Time (µs)")
    ax1.set_ylabel("Latch Output Q (V)")
    ax1.set_title("Cross-Coupled SR Latch Set/Reset Waveforms")
    if ax1.get_legend_handles_labels()[0]:
        ax1.legend(loc="best", frameon=True, framealpha=0.92)

    labels = [p["short"] for p in data["platforms"]]
    x = np.arange(len(labels))
    w = 0.25
    drawn = [_val(data, "srlatch", p["key"], "treset_drawn_ns") for p in data["platforms"]]
    routed = [_val(data, "srlatch", p["key"], "treset_routed_ns") for p in data["platforms"]]
    silicon = [
        data["silicon"].get(p["key"], {}).get("srlatch", {}).get("treset_ns", np.nan)
        for p in data["platforms"]
    ]
    ax2.bar(x - w, drawn, width=w, color="#6B7280")
    ax2.bar(x, routed, width=w, color=[p["color"] for p in data["platforms"]])
    for xi, sv in zip(x + w, silicon):
        if not np.isnan(sv):
            ax2.bar(xi, sv, width=w, color="#111827", hatch="//", edgecolor="white")
    for xi, rv in zip(x, routed):
        if not np.isnan(rv):
            ax2.text(xi, rv + 0.5, f"{rv:.1f}", ha="center", va="bottom", fontsize=7.5)
    ax2.set_xticks(x)
    ax2.set_xticklabels(labels, rotation=12)
    ax2.set_ylabel("Reset Propagation Delay (ns)")
    ax2.set_title("SR Latch Reset Delay (t_reset)")
    ax2.set_ylim(0, max([v for v in drawn + routed + silicon if not np.isnan(v)] or [40]) * 1.26)
    ax2.legend(handles=_bar_legend_handles(True), loc="upper center", ncol=3, frameon=False, fontsize=7.3)
    fig.tight_layout()
    save_svg(fig, "fig07_srlatch.svg")


def plot_otabuf(data: dict) -> None:
    plt, np = _mpl()
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(9.2, 3.7))
    ref_plotted = False
    for p in data["platforms"]:
        c = read_csv_cols(DATA_DIR / p["key"] / "otabuf_tran.csv")
        if c:
            if not ref_plotted:
                ax1.plot(c["t"] * 1e6, c["vin"], color="#333333", linestyle=":", linewidth=1.2, label="V_in")
                ref_plotted = True
            ax1.plot(c["t"] * 1e6, c["vout_routed"], color=p["color"], label=p["short"])
    ax1.set_xlabel("Time (µs)")
    ax1.set_ylabel("Voltage (V)")
    ax1.set_title("OTA Unity-Gain Follower Large-Signal Response")
    if ax1.get_legend_handles_labels()[0]:
        ax1.legend(loc="lower right", ncol=2, frameon=True, framealpha=0.92)

    labels = [p["short"] for p in data["platforms"]]
    x = np.arange(len(labels))
    w = 0.30
    drawn = [_val(data, "otabuf", p["key"], "slew_drawn_vus") for p in data["platforms"]]
    routed = [_val(data, "otabuf", p["key"], "slew_routed_vus") for p in data["platforms"]]
    ax2.bar(x - w / 2, drawn, width=w, color="#6B7280")
    ax2.bar(x + w / 2, routed, width=w, color=[p["color"] for p in data["platforms"]])
    for xi, rv in zip(x + w / 2, routed):
        if not np.isnan(rv):
            ax2.text(xi, rv + 0.25, f"{rv:.2f}", ha="center", va="bottom", fontsize=7.5)
    ax2.set_xticks(x)
    ax2.set_xticklabels(labels, rotation=12)
    ax2.set_ylabel("Slew Rate (V/µs)")
    ax2.set_title("OTA Follower Slew Rate (10 pF Load)")
    ax2.set_ylim(0, max([v for v in drawn + routed if not np.isnan(v)] or [45]) * 1.24)
    ax2.legend(handles=_bar_legend_handles(False), loc="upper center", ncol=2, frameon=False, fontsize=7.5)
    fig.tight_layout()
    save_svg(fig, "fig08_otabuf.svg")


def plot_currentsource(data: dict) -> None:
    plt, np = _mpl()
    from matplotlib.patches import Patch
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(9.2, 3.7))
    for p in data["platforms"]:
        c = read_csv_cols(DATA_DIR / p["key"] / "currentsource_dc.csv")
        if c:
            ax1.plot(c["v"], c["i_source_routed"] * 1e6, color=p["color"], label=f"{p['short']} src")
            ax1.plot(c["v"], np.abs(c["i_sink_routed"]) * 1e6, color=p["color"], linestyle="--", alpha=0.7)
    ax1.axhline(200.0, color="#999999", linestyle=":", linewidth=0.9, label="Nominal 200 µA")
    ax1.set_xlabel("Compliance Voltage V_sweep (V)")
    ax1.set_ylabel("Output Current Magnitude (µA)")
    ax1.set_title("Current Source/Sink I–V Curves (Solid=Src, Dashed=|Sink|)")
    ax1.set_xlim(0, 3.3)
    ax1.legend(loc="lower center", ncol=2, frameon=True, framealpha=0.92)

    labels = [p["short"] for p in data["platforms"]]
    x = np.arange(len(labels))
    w = 0.25
    src_r = [_val(data, "currentsource", p["key"], "i_source_routed_ua") for p in data["platforms"]]
    snk_r = [abs(_val(data, "currentsource", p["key"], "i_sink_routed_ua")) for p in data["platforms"]]
    si_src = [
        data["silicon"].get(p["key"], {}).get("currentsource", {}).get("i_source_ua", np.nan)
        for p in data["platforms"]
    ]
    ax2.bar(x - w, src_r, width=w, color=[p["color"] for p in data["platforms"]])
    ax2.bar(x, snk_r, width=w, color=[p["color"] for p in data["platforms"]], alpha=0.50, edgecolor="#222222")
    for xi, sv in zip(x + w, si_src):
        if not np.isnan(sv):
            ax2.bar(xi, sv, width=w, color="#111827", hatch="//", edgecolor="white")
    handles = [
        Patch(facecolor="#0072B2", label="Source (Routed)"),
        Patch(facecolor="#0072B2", alpha=0.50, edgecolor="#222222", label="|Sink| (Routed)"),
        Patch(facecolor="#111827", hatch="//", edgecolor="white", label="Source (Silicon)"),
    ]
    ax2.axhline(200.0, color="#666666", linestyle=":", linewidth=0.9)
    ax2.set_xticks(x)
    ax2.set_xticklabels(labels, rotation=12)
    ax2.set_ylabel("Mid-Rail Current @ 1.65 V (µA)")
    ax2.set_title("Programmable Current Mirror Accuracy (Ratio=2)")
    ax2.set_ylim(0, max([v for v in src_r + snk_r + si_src if not np.isnan(v)] or [240]) * 1.24)
    ax2.legend(handles=handles, loc="upper center", ncol=3, frameon=False, fontsize=7.0)
    fig.tight_layout()
    save_svg(fig, "fig09_currentsource.svg")


def main() -> int:
    configure_mpl()
    data = load_all_data()
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps(data, indent=2) + "\n")
    print(f"Wrote {OUT_JSON}")

    plot_radar(data)
    plot_bus_caps(data)
    plot_switch_ron(data)
    plot_inverter(data)
    plot_ring(data)
    _plot_diffamp_common(data, "diffamp", "NMOS DiffAmp", "fig05_diffamp.svg")
    _plot_diffamp_common(data, "pdiffamp", "PMOS DiffAmp", "fig06_pdiffamp.svg")
    plot_srlatch(data)
    plot_otabuf(data)
    plot_currentsource(data)
    print(f"Wrote 10 SVG figures in {FIG_DIR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
