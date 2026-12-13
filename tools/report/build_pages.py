#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Generate GitHub Actions summary markdown and static GitHub Pages site from report_data.json."""

from __future__ import annotations

import json
import os
import shutil
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
REPORT_JSON = REPO_ROOT / "build_report" / "report_data.json"
REPORT_PDF = REPO_ROOT / "build_report" / "mini_mosbius_platform_comparison.pdf"
PAGES_DIR = REPO_ROOT / "build_report" / "pages"


def _fmt(v: object, digits: int = 2, suffix: str = "") -> str:
    if v is None:
        return "—"
    return f"{float(v):.{digits}f}{suffix}"


def build_summary_markdown(data: dict) -> str:
    plats = data["platforms"]
    bms = data["benchmarks"]

    def m(ex: str, pkey: str, field: str):
        return bms.get(ex, {}).get(pkey, {}).get("metrics", {}).get(field)

    lines = [
        "# Mini-MOSbius Cross-Platform Comparison Report",
        "",
        f"- **Commit:** `{data.get('git_sha', 'unknown')}` · **Container:** `{data.get('container_image', '')}` · **Generated:** {data.get('generated_at', '')}",
        "- **Live PDF:** [mini_mosbius_platform_comparison.pdf](https://chatelao.github.io/mini-mosbius-configurator/mini_mosbius_platform_comparison.pdf)",
        "",
        "| KPI (Routed @ VAPWR = 3.3 V) | " + " | ".join(p["short"] for p in plats) + " |",
        "|---|" + "|".join("---:" for _ in plats) + "|",
        "| Inverter `t_rise` (ns) | " + " | ".join(_fmt(m("inverter", p["key"], "trise_routed_ns"), 2) for p in plats) + " |",
        "| Ring Osc Freq (MHz) | " + " | ".join(_fmt(m("ring", p["key"], "freq_routed_mhz"), 2) for p in plats) + " |",
        "| Ring Slowdown (Drawn/Routed) | " + " | ".join(_fmt(m("ring", p["key"], "slowdown_ratio"), 1, "x") for p in plats) + " |",
        "| NMOS DiffAmp Gain (V/V) | " + " | ".join(_fmt(m("diffamp", p["key"], "gain_routed_avg"), 2) for p in plats) + " |",
        "| PMOS DiffAmp Gain (V/V) | " + " | ".join(_fmt(m("pdiffamp", p["key"], "gain_routed_avg"), 2) for p in plats) + " |",
        "| SR Latch `t_reset` (ns) | " + " | ".join(_fmt(m("srlatch", p["key"], "treset_routed_ns"), 2) for p in plats) + " |",
        "| OTA Slew Rate (V/us) | " + " | ".join(_fmt(m("otabuf", p["key"], "slew_routed_vus"), 2) for p in plats) + " |",
        "| Current Source @ 1.65 V (uA) | " + " | ".join(_fmt(m("currentsource", p["key"], "i_source_routed_ua"), 1) for p in plats) + " |",
        "| Mean Bus Cap (fF) | " + " | ".join(_fmt(p["bus_mean_ff"], 1) for p in plats) + " |",
    ]
    return "\n".join(lines) + "\n"


def build_pages_site(data: dict) -> None:
    PAGES_DIR.mkdir(parents=True, exist_ok=True)
    if REPORT_PDF.exists():
        shutil.copy2(REPORT_PDF, PAGES_DIR / "mini_mosbius_platform_comparison.pdf")
    shutil.copy2(REPORT_JSON, PAGES_DIR / "report_data.json")

    plats = data["platforms"]
    bms = data["benchmarks"]

    def m(ex: str, pkey: str, field: str):
        return bms.get(ex, {}).get(pkey, {}).get("metrics", {}).get(field)

    rows_html = ""
    specs = [
        ("Inverter Rise Time (ns)", "inverter", "trise_routed_ns", 2, ""),
        ("Ring Frequency (MHz)", "ring", "freq_routed_mhz", 2, ""),
        ("Ring Slowdown", "ring", "slowdown_ratio", 1, "x"),
        ("NMOS DiffAmp Gain (V/V)", "diffamp", "gain_routed_avg", 2, ""),
        ("PMOS DiffAmp Gain (V/V)", "pdiffamp", "gain_routed_avg", 2, ""),
        ("SR Latch Reset Delay (ns)", "srlatch", "treset_routed_ns", 2, ""),
        ("OTA Slew Rate (V/us)", "otabuf", "slew_routed_vus", 2, ""),
        ("Current Source (uA)", "currentsource", "i_source_routed_ua", 1, ""),
    ]
    for label, ex, field, dig, suf in specs:
        cells = "".join(f"<td>{_fmt(m(ex, p['key'], field), dig, suf)}</td>" for p in plats)
        rows_html += f"<tr><td>{label}</td>{cells}</tr>\n"

    headers_html = "".join(f"<th>{p['short']}</th>" for p in plats)
    html = f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Mini-MOSbius Cross-Platform Comparison Report</title>
  <style>
    body {{ font-family: system-ui, -apple-system, sans-serif; max-width: 980px; margin: 2rem auto; padding: 0 1.2rem; color: #1e293b; line-height: 1.5; }}
    header {{ background: #0f2c59; color: #fff; padding: 1.5rem 2rem; border-radius: 8px; margin-bottom: 1.5rem; }}
    h1 {{ margin: 0 0 .4rem 0; font-size: 1.5rem; }}
    .meta {{ font-size: .88rem; color: #cbd5e1; }}
    .cta {{ display: inline-block; background: #0072b2; color: #fff; padding: .65rem 1.2rem; border-radius: 6px; text-decoration: none; font-weight: 600; margin-right: .8rem; }}
    .cta.sec {{ background: #334155; }}
    table {{ width: 100%; border-collapse: collapse; margin: 1.5rem 0; font-size: .92rem; }}
    th, td {{ border-bottom: 1px solid #cbd5e1; padding: .5rem .6rem; text-align: right; }}
    th:first-child, td:first-child {{ text-align: left; font-weight: 500; }}
    th {{ background: #f8fafc; border-top: 2px solid #0f2c59; border-bottom: 2px solid #0f2c59; }}
  </style>
</head>
<body>
  <header>
    <h1>Mini-MOSbius Cross-Platform Analog Characterization Report</h1>
    <div class="meta">SKY130 · GF180MCU · IHP SG13CMOS5L &nbsp;|&nbsp; Commit <code>{data.get('git_sha', 'unknown')}</code> &nbsp;|&nbsp; {data.get('generated_at', '')}</div>
  </header>
  <p>
    <a class="cta" href="mini_mosbius_platform_comparison.pdf">Download Full PDF Report</a>
    <a class="cta sec" href="report_data.json">Raw Metrics JSON</a>
  </p>
  <table>
    <thead><tr><th>Benchmark KPI (Routed @ VAPWR = 3.3 V)</th>{headers_html}</tr></thead>
    <tbody>{rows_html}</tbody>
  </table>
</body>
</html>
"""
    (PAGES_DIR / "index.html").write_text(html)


def main() -> int:
    data = json.loads(REPORT_JSON.read_text())
    summary = build_summary_markdown(data)
    build_pages_site(data)
    summary_env = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_env:
        with open(summary_env, "a") as f:
            f.write(summary)
    print(f"Wrote {PAGES_DIR / 'index.html'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
