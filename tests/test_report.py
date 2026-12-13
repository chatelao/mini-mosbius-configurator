# SPDX-License-Identifier: Apache-2.0
"""Unit tests for the multi-platform comparison report tools."""

from __future__ import annotations

import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools" / "report"))

import extract_metrics  # noqa: E402
import generate_plots  # noqa: E402
import build_pages  # noqa: E402


def test_steady_state_freq_hz_ignores_startup_glitch():
    # First half has high-freq glitch, second half is a clean 20 MHz sine wave (T = 50 ns).
    import math

    ts = [i * 1e-9 for i in range(400)]
    vs = []
    for t in ts:
        if t < 50e-9:
            vs.append(1.65 + 1.5 * math.sin(2 * math.pi * 1.5e9 * t))
        else:
            vs.append(1.65 + 1.5 * math.sin(2 * math.pi * 20e6 * t))
    freq = extract_metrics.steady_state_freq_hz(ts, vs)
    assert freq is not None
    assert 19.5e6 < freq < 20.5e6


def test_inverter_dc_metrics():
    vin = [0.0, 1.0, 1.5, 1.65, 1.8, 2.5, 3.3]
    vout = [3.3, 3.29, 2.8, 1.65, 0.4, 0.01, 0.0]
    res = extract_metrics.inverter_dc_metrics(vin, vout)
    assert res["voh"] == 3.3
    assert res["vol"] == 0.0
    assert abs(res["v_trip"] - 1.65) < 1e-6
    assert res["peak_gain"] < -5.0


def test_currentsource_rout():
    vs = [0.0, 0.5, 1.4, 2.3, 3.3]
    isrc = [210e-6, 200e-6, 205e-6, 210e-6, 215e-6]
    rout = extract_metrics.currentsource_rout(vs, isrc)
    assert abs(rout - 180e3) < 1.0


def test_parse_meas_scientific():
    log = """
    voh_drawn           =  3.29992e+00
    trise_routed        =  3.95563e-08 targ=  5.68661e-08 trig=  1.73098e-08
    freq_drawn = 1.566632e+09
    """
    m = extract_metrics.parse_meas(log)
    assert abs(m["voh_drawn"] - 3.29992) < 1e-6
    assert abs(m["trise_routed"] - 3.95563e-8) < 1e-13
    assert abs(m["freq_drawn"] - 1.566632e9) < 1.0


def test_silicon_reference_valid():
    si = json.loads((REPO_ROOT / "docs" / "report" / "silicon_reference.json").read_text())
    assert si["sky130_tnt"]["ring"]["freq_mhz"] == 39.60
    assert si["sky130_kang"]["ring"]["freq_mhz"] == 44.61
    assert "gf180" in si and "cmos5l" in si


def test_generate_plots_data_structure_and_summary():
    data = generate_plots.load_all_data()
    assert len(data["platforms"]) == 4
    keys = [p["key"] for p in data["platforms"]]
    assert keys == ["sky130_tnt", "sky130_kang", "gf180", "cmos5l"]
    md = build_pages.build_summary_markdown(data)
    assert "Mini-MOSbius Cross-Platform Comparison Report" in md
    assert "GF180MCU" in md
