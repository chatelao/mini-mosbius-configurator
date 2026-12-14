// SPDX-License-Identifier: Apache-2.0
#import "template.typ": *

#let data = json("../../build_report/report_data.json")
#let plats = data.platforms
#let bms = data.benchmarks
#let si = data.silicon

#let bm(ex, pkey) = bms.at(ex, default: (:)).at(pkey, default: none)
#let m(ex, pkey, field) = {
  let rec = bm(ex, pkey)
  if rec == none { none } else { rec.at("metrics", default: (:)).at(field, default: none) }
}
#let sref(pkey, ex, field) = {
  si.at(pkey, default: (:)).at(ex, default: (:)).at(field, default: none)
}

#show: mosbius-report.with(
  title: "Mini-MOSbius Cross-Platform Analog Characterization Report",
  subtitle: "Automated Schematic-to-Routed SPICE Benchmarking Across SkyWater SKY130, GlobalFoundries GF180MCU, and IHP SG13CMOS5L",
  git_sha: data.git_sha,
  generated_at: data.generated_at,
  container: data.container_image,
)

#heading(numbering: none, level: 1)[Executive Summary]

This report quantifies circuit performance, switch-matrix parasitics, and architectural trade-offs across all four taped-out and tapeout-ready variants of the Tiny Tapeout *mini-MOSbius* programmable analog array spanning three open-source foundry PDKs:
- *SkyWater SKY130 (`sky130A`)*: `tt_um_tnt_mosbius` (*TNT*, 192-bit bonded-pin architecture, rail-tied bulks) and `tt_um_mosbius` (*Kang*, 196-bit switched-pin architecture, deep n-well bulk-to-source tracking).
- *GlobalFoundries GF180MCU (`gf180mcuD`)*: `tt_um_tnt_mosbius` (*GF180*, 192-bit TNT-compatible architecture with `0.6 um` / `1.2 um` 5 V-capable FETs and 5 V level-shifted `asw_5v0` matrix).
- *IHP SG13CMOS5L (`ihp-sg13cmos5l`)*: `tt_um_mosbius` (*IHP CMOS5L*, 196-bit Kang-compatible architecture compacted into 2×2 Tiny Tapeout tiles with `1.2 V` digital rail and PSP103 compact models).

All 28 `(platform, circuit)` simulations (`4 variants × 7 canonical examples`) are executed at nominal `VAPWR = 3.3 V` with foundry-native `VDPWR` (`1.8 V` SKY130, `3.3 V` GF180MCU, `1.2 V` IHP CMOS5L), including real switch-matrix resistance, Magic-extracted metal bus wire capacitances, crosspoint coupling caps, and Tiny Tapeout analog mux/pad models. Published on-silicon measurements from `ttsky25a` (`SKY130 TNT` and `SKY130 Kang`) calibrate the *As-Routed* SPICE predictions.

#styled-table(
  columns: (1.85fr, 1.0fr, 1.0fr, 1.0fr, 1.0fr),
  align: (left, right, right, right, right),
  [*Executive KPI (Routed @ 3.3~V)*],
  ..plats.map(p => [*#p.short*]),
  [Inverter Rise Time `t_rise` (ns)],
  ..plats.map(p => fmt(m("inverter", p.key, "trise_routed_ns"), digits: 2)),
  [Inverter Trip Point `V_trip` (V)],
  ..plats.map(p => fmt(m("inverter", p.key, "vtrip_routed_v"), digits: 3)),
  [Ring Osc. Routed Freq (MHz)],
  ..plats.map(p => fmt(m("ring", p.key, "freq_routed_mhz"), digits: 2)),
  [Ring Parasitic Slowdown (Drawn / Routed)],
  ..plats.map(p => fmt(m("ring", p.key, "slowdown_ratio"), digits: 1, suffix: "x")),
  [NMOS DiffAmp Gain (V/V)],
  ..plats.map(p => fmt(m("diffamp", p.key, "gain_routed_avg"), digits: 2)),
  [PMOS DiffAmp Gain (V/V)],
  ..plats.map(p => fmt(m("pdiffamp", p.key, "gain_routed_avg"), digits: 2)),
  [SR Latch Reset Delay `t_reset` (ns)],
  ..plats.map(p => fmt(m("srlatch", p.key, "treset_routed_ns"), digits: 2)),
  [OTA Buffer Slew Rate (V/µs)],
  ..plats.map(p => fmt(m("otabuf", p.key, "slew_routed_vus"), digits: 2)),
  [Current Source @ 1.65 V (µA)],
  ..plats.map(p => fmt(m("currentsource", p.key, "i_source_routed_ua"), digits: 1)),
  [Mean Bus Row Capacitance (fF)],
  ..plats.map(p => fmt(p.bus_mean_ff, digits: 1)),
)

#v(6pt)
#report-fig("../../build_report/figures/fig00_radar_scorecard.svg", [Normalized capability scorecard comparing routed speed, gain, slew rate, switch conductance, and low bus-row parasitics across all four chip variants (`VAPWR = 3.3 V`).], width: 80%)

#callout("Key Engineering Takeaways")[
  - *Switch Conductance vs. Parasitic Capacitance:* GF180MCU's wide `asw_5v0` transmission gates (`W_n=248 um`, `W_p=592 um`) achieve the lowest mid-rail switch `R_on` (`~29 Ohm` at `3.3 V`, `~12 Ohm` at `5.0 V`), yet incur 2.2–2.8 pF per bus row (5–6× higher than IHP CMOS5L). Conversely, IHP CMOS5L compacts the matrix into 2×2 tiles (`300–877 fF` per row), preserving higher ring frequency despite higher switch resistance (`~106 Ohm`).
  - *PMOS Bulk-to-Source Tracking:* Kang (`SKY130`) and Chatelao (`IHP CMOS5L`) tie PMOS wells to their local source (`pmos_prog`, `diff_p`), whereas TNT and GF180 tie all PMOS bulks to `VAPWR`, creating measurable body-effect gain differences in `pdiffamp`.
  - *Silicon Correlation:* Across `SKY130 TNT` and `Kang`, *As-Routed* SPICE tracks on-silicon measurements within ~5–15% on ring frequency, diff-amp gain, OTA follower slope, and SR latch delay, validating the switch + Magic bus-cap + `pad_model` methodology.
]

#pagebreak()

= Process, Architecture & System Characteristics

== Foundry PDK & Shuttle Specifications

#styled-table(
  columns: (1.3fr, 1fr, 1fr, 1fr, 1fr),
  align: (left, left, left, left, left),
  [*Parameter*], ..plats.map(p => [*#p.short*]),
  [Foundry & Node], ..plats.map(p => p.foundry),
  [PDK / Models], ..plats.map(p => p.model_type),
  [Macro Name], ..plats.map(p => raw(p.macro)),
  [Shuttle / Slot], ..plats.map(p => [#p.shuttle (#p.slot)]),
  [Die Area (µm²)], ..plats.map(p => p.area_um2),
  [Digital / Analog Rails], ..plats.map(p => [#p.vdpwr V / #p.vapwr V]),
  [Config Bits & Pin Attach], ..plats.map(p => [#p.bits b · #p.pin_attach]),
  [ETR Carrier Analog Pins], ..plats.map(p => [#p.etr_pins pins]),
  [Bulk Tie Policy], ..plats.map(p => p.bulk_policy),
  [Analog Switch Cell], ..plats.map(p => raw(p.switch_cell)),
  [Crosspoint Coupling], ..plats.map(p => [#p.coupling_count × #p.coupling_cap_ff fF]),
)

== Device Sizing & Analog Switch Matrix

#styled-table(
  columns: (1.25fr, 1.3fr, 1.3fr, 1.3fr),
  align: (left, left, left, left),
  [*Block / Cell*], [*SKY130 (`TNT` & `Kang`)*], [*GF180MCU (`TNT`)*], [*IHP CMOS5L (`Chatelao`)*],
  [`nmos_prog` (`w=1`)], [`W=10u, L=0.5u, nf=2`], [`W=15u, L=0.6u, nf=2`], [`W=10u, L=0.5u, nf=2`],
  [`pmos_prog` (`w=1`)], [`W=30u, L=0.5u, nf=4 / 6`], [`W=45u, L=0.6u, nf=4`], [`W=30u, L=0.5u, nf=6`],
  [`diff_n` pair / tail], [`40u/0.5u` · `20u/1.0u`], [`60u/0.6u` · `30u/1.2u`], [`40u/0.5u` · `20u/1.0u`],
  [`diff_p` pair / tail], [`120u/0.5u` · `60u/1.0u`], [`180u/0.6u` · `90u/1.2u`], [`120u/0.5u` · `60u/1.0u`],
  [`mirror_n` / `mirror_p`], [`10u/1.0u` · `30u/1.0u`], [`15u/1.2u` · `45u/1.2u`], [`10u/1.0u` · `30u/1.0u`],
  [`ota_n` loads], [`60u/1.0u` (`2` / `1` outs)], [`90u/1.2u` (`2` outs)], [`60u/1.0u` (`1` out)],
  [Matrix Switch (`N/P`)], [`60u/0.5u` · `180u/0.5u`], [`248u/0.6u` · `592u/0.5u`], [`24u/0.45u` · `60u/0.40u`],
)

== Extracted Bus-Row Capacitance & Analog Switch Resistance

Every programmable node inside mini-MOSbius routes across 12 shared metal bus tracks (`bus_A[1..6]`, `bus_B[1..6]`). Using flat Magic extraction (`tools/extract_bus_caps.py`), we compute the exact net parasitic capacitance to ground on every track across all four layouts.

#report-fig("../../build_report/figures/fig01_bus_capacitance.svg", [Magic-extracted bus-row capacitances (`bus_A[1..6]`, `bus_B[1..6]`) across all four layouts. IHP CMOS5L achieves 300–877 fF via 2×2 compaction, whereas GF180MCU spans 2.22–2.82 pF due to large 5 V pass-FET diffusions and routing area.], width: 98%)

In series with each bus track sits an analog transmission gate. @switch_ron_fig compares `R_on(V_sig)` across `0..3.3 V` (and `0..5.0 V` for GF180 `asw_5v0`). On IHP CMOS5L, `lv2hv` boosts `1.2 V` shift-register logic cleanly to `3.3 V`, avoiding sub-threshold switch choke while remaining ~3.6× higher resistance than GF180's huge `592 um` pass gates.

#styled-table(
  columns: (2.2fr, 0.8fr, 0.8fr, 0.9fr, 0.9fr, 0.9fr),
  align: (left, right, right, right, right, right),
  [*Switch Case*], [*VDPWR*], [*VAPWR*], [*Min R_on (Ω)*], [*Mid R_on (Ω)*], [*Max R_on (Ω)*],
  ..data.switch_ron_summary.map(c => (
    c.label,
    [#c.vdpwr V],
    [#c.vapwr V],
    fmt(c.ron_min_ohm, digits: 2),
    fmt(c.ron_mid_ohm, digits: 2),
    fmt(c.ron_max_ohm, digits: 2),
  )).flatten()
)

#report-fig("../../build_report/figures/fig02_switch_ron.svg", [Simulated analog switch on-resistance `R_on(V_sig)` across `0..3.3 V` for SKY130, GF180MCU (`3.3 V` & `5.0 V`), and IHP CMOS5L (`VDPWR = 1.2 V`).], width: 92%) <switch_ron_fig>

#pagebreak()

= Simulation Methodology & Modeling Fidelity

#let step_box(num, title, sub) = box(
  width: 100%,
  inset: 7pt,
  radius: 3pt,
  fill: bg_soft,
  stroke: (top: 2.2pt + accent, rest: 0.5pt + border),
  [
    #text(size: 7.5pt, weight: "bold", fill: accent)[STAGE #num] \
    #text(size: 8.5pt, weight: "bold", fill: navy)[#title] \
    #text(size: 7.4pt, fill: slate)[#sub]
  ]
)

#grid(
  columns: (1fr, 14pt, 1fr, 14pt, 1fr, 14pt, 1fr),
  align: horizon,
  step_box("1", "xschem Netlist", "PDK-specific ideal subcircuits (mosbius_lib*)"),
  align(center)[#text(size: 12pt, fill: accent)[→]],
  step_box("2", "Route & Matrix", "mosbius route + simulate (bitstream + caps + pads)"),
  align(center)[#text(size: 12pt, fill: accent)[→]],
  step_box("3", "ngspice (tt, 27 °C)", "VAPWR=3.3 V, native VDPWR, 10 MΩ || 10 pF probe"),
  align(center)[#text(size: 12pt, fill: accent)[→]],
  step_box("4", "Plot & Typst PDF", "JSON metrics, Okabe-Ito SVGs, live Typst build"),
)

#v(8pt)

Every schematic in `examples/*/*.sch` is netlisted twice inside `hpretl/iic-osic-tools:2026.05`:
1. *As-Drawn (`x1`):* Ideal PDK-specific subcircuits (`xschem/mosbius_lib*`) wired directly with zero switch resistance or bus capacitance.
2. *As-Routed (`x2`):* Compiled via `mosbius route` → `mosbius simulate` into `<design>_routed.spice`, instantiating the full switch-matrix subcircuit, all crosspoint coupling capacitors, all 12 Magic-extracted bus wire capacitors, and Tiny Tapeout analog mux + bondpad `pad_model` instances on active external pins (`10 MOhm || 10 pF` external oscilloscope probe load).

All foundry corners are `tt` at `27 °C` and `VAPWR = 3.3 V`. On GF180MCU, `ngspice` uses `SPARSE 1.3` with `Transient OP` (`gminsteps=0 srcsteps=0`) because the 180 cross-coupled `lv2hv` level shifters exhibit bistable DC-OP convergence stalls under KLU/gmin stepping; `inverter` and `currentsource` VTC/I–V curves use slow quasi-static transient ramps (`3.3 V / 1 ms` and `3.3 V / 10 ms`) matching DC sweeps to `< 0.1 mV` / `< 20 nA`. On `ring`, routed transient windows are normalized (`200 ns` CMOS5L PSP103, `250 ns` BSIM4) with the 8-FET CMOS5L `ring_drawn` simulated standalone under `SPARSE + Gear`, so steady-state oscillation frequency (`> 10` cycles across all PDKs) is extracted cleanly from the second half of the trace without startup-glitch artifacts.

#pagebreak()

= Circuit-by-Circuit Benchmark Results

== CMOS Inverter (`inverter`)

Tests full-swing digital/mixed-signal switching speed, inverter trip voltage (`V_trip`), and DC transfer gain (`w=1` NMOS/PMOS routed through `ua1`/`ua2`).

#styled-table(
  columns: (1.5fr, 0.9fr, 0.9fr, 0.9fr, 0.9fr),
  align: (left, right, right, right, right),
  [*Metric*], ..plats.map(p => [*#p.short*]),
  [`V_trip` Drawn / Routed (V)],
  ..plats.map(p => [#fmt(m("inverter", p.key, "vtrip_drawn_v"), digits: 3) / #fmt(m("inverter", p.key, "vtrip_routed_v"), digits: 3)]),
  [Peak Gain Drawn / Routed],
  ..plats.map(p => [#fmt(m("inverter", p.key, "peak_gain_drawn"), digits: 1) / #fmt(m("inverter", p.key, "peak_gain_routed"), digits: 1)]),
  [`t_rise` 10–90% Drawn (ns)],
  ..plats.map(p => fmt(m("inverter", p.key, "trise_drawn_ns"), digits: 2)),
  [`t_rise` 10–90% Routed (ns)],
  ..plats.map(p => fmt(m("inverter", p.key, "trise_routed_ns"), digits: 2)),
  [`t_rise` Delta (Routed vs. Drawn)],
  ..plats.map(p => fmt_pct(m("inverter", p.key, "trise_routed_ns"), m("inverter", p.key, "trise_drawn_ns"))),
  [`V_trip` / `t_rise` On-Silicon],
  ..plats.map(p => {
    let vt = sref(p.key, "inverter", "vtrip_v")
    let tr = sref(p.key, "inverter", "trise_ns")
    if vt == none { "Pending" } else { [#fmt(vt, digits: 3) V / #fmt(tr, digits: 2) ns] }
  }),
)

#report-fig("../../build_report/figures/fig03_inverter.svg", [CMOS inverter DC voltage transfer characteristics (left) and 10%–90% output rise time with `10 pF` probe load (right).])

== Three-Stage Ring Oscillator (`ring`)

Tests unloaded internal matrix speed: three cascaded inverters (`w=4`) oscillating across internal bus rows and buffered onto `ua4`. Because external probe loading only touches the buffer output, the core frequency directly exposes switch `R_on × C_bus` delay.

#styled-table(
  columns: (1.5fr, 0.9fr, 0.9fr, 0.9fr, 0.9fr),
  align: (left, right, right, right, right),
  [*Metric*], ..plats.map(p => [*#p.short*]),
  [Freq Drawn (MHz)], ..plats.map(p => fmt(m("ring", p.key, "freq_drawn_mhz"), digits: 1)),
  [Freq Routed (MHz)], ..plats.map(p => fmt(m("ring", p.key, "freq_routed_mhz"), digits: 2)),
  [Parasitic Slowdown (×)], ..plats.map(p => fmt(m("ring", p.key, "slowdown_ratio"), digits: 1, suffix: "x")),
  [Routed Swing `V_pp` (V)], ..plats.map(p => fmt(m("ring", p.key, "vpp_routed_v"), digits: 2)),
  [Freq / `V_pp` On-Silicon],
  ..plats.map(p => {
    let f = sref(p.key, "ring", "freq_mhz")
    let v = sref(p.key, "ring", "vpp_v")
    if f == none { "Pending" } else { [#fmt(f, digits: 2) MHz / #fmt(v, digits: 2) V] }
  }),
)

#report-fig("../../build_report/figures/fig04_ring.svg", [Routed ring oscillator steady-state waveforms (left) and oscillation frequency with parasitic slowdown factor (right).])

#pagebreak()

== NMOS Differential Amplifier (`diffamp`)

Evaluates an NMOS differential pair (`diff_n`) with PMOS current-mirror load (`mirror_p`) under symmetric ±step excitation around mid-rail common mode (`1.65 V`).

#styled-table(
  columns: (1.5fr, 0.9fr, 0.9fr, 0.9fr, 0.9fr),
  align: (left, right, right, right, right),
  [*Metric*], ..plats.map(p => [*#p.short*]),
  [Baseline `V_out` Routed (V)], ..plats.map(p => fmt(m("diffamp", p.key, "vout_routed_base_v"), digits: 3)),
  [Gain Drawn Avg (V/V)], ..plats.map(p => fmt(m("diffamp", p.key, "gain_drawn_avg"), digits: 2)),
  [Gain Routed Avg (V/V)], ..plats.map(p => fmt(m("diffamp", p.key, "gain_routed_avg"), digits: 2)),
  [Gain Pos / Neg Routed],
  ..plats.map(p => [#fmt(m("diffamp", p.key, "gain_routed_pos"), digits: 2) / #fmt(m("diffamp", p.key, "gain_routed_neg"), digits: 2)]),
  [Gain On-Silicon (V/V)], ..plats.map(p => fmt(sref(p.key, "diffamp", "gain_avg"), digits: 2)),
)

#report-fig("../../build_report/figures/fig05_diffamp.svg", [NMOS differential amplifier routed step response (left) and small-signal differential voltage gain comparison (right).])

== PMOS Differential Amplifier (`pdiffamp`)

Evaluates the complementary PMOS differential pair (`diff_p`) loaded by `mirror_n`, directly exposing the difference between source-tied n-wells (`SKY130 Kang`, `IHP CMOS5L`) and `VAPWR`-tied bulks (`SKY130 TNT`, `GF180MCU`).

#styled-table(
  columns: (1.5fr, 0.9fr, 0.9fr, 0.9fr, 0.9fr),
  align: (left, right, right, right, right),
  [*Metric*], ..plats.map(p => [*#p.short*]),
  [Baseline `V_out` Routed (V)], ..plats.map(p => fmt(m("pdiffamp", p.key, "vout_routed_base_v"), digits: 3)),
  [Gain Drawn Avg (V/V)], ..plats.map(p => fmt(m("pdiffamp", p.key, "gain_drawn_avg"), digits: 2)),
  [Gain Routed Avg (V/V)], ..plats.map(p => fmt(m("pdiffamp", p.key, "gain_routed_avg"), digits: 2)),
  [Gain Pos / Neg Routed],
  ..plats.map(p => [#fmt(m("pdiffamp", p.key, "gain_routed_pos"), digits: 2) / #fmt(m("pdiffamp", p.key, "gain_routed_neg"), digits: 2)]),
  [Gain On-Silicon (V/V)], ..plats.map(p => fmt(sref(p.key, "pdiffamp", "gain_avg"), digits: 2)),
)

#report-fig("../../build_report/figures/fig06_pdiffamp.svg", [PMOS differential amplifier routed step response (left) and differential gain comparison showing bulk-tie impact (right).])

#pagebreak()

== Cross-Coupled SR Latch (`srlatch`)

Tests regenerative bistable memory built from analog-matrix devices, measuring stored rail levels and reset propagation delay `t_reset` against external `10 pF` probe loading.

#styled-table(
  columns: (1.5fr, 0.9fr, 0.9fr, 0.9fr, 0.9fr),
  align: (left, right, right, right, right),
  [*Metric*], ..plats.map(p => [*#p.short*]),
  [Set Level `Q_routed` (V)], ..plats.map(p => fmt(m("srlatch", p.key, "qr_after_set_v"), digits: 3)),
  [Reset Level `Q_routed` (V)], ..plats.map(p => fmt(m("srlatch", p.key, "qr_after_reset_v"), digits: 4)),
  [`t_reset` Drawn (ns)], ..plats.map(p => fmt(m("srlatch", p.key, "treset_drawn_ns"), digits: 2)),
  [`t_reset` Routed (ns)], ..plats.map(p => fmt(m("srlatch", p.key, "treset_routed_ns"), digits: 2)),
  [`t_reset` Delta], ..plats.map(p => fmt_pct(m("srlatch", p.key, "treset_routed_ns"), m("srlatch", p.key, "treset_drawn_ns"))),
  [`t_reset` On-Silicon (ns)], ..plats.map(p => fmt(sref(p.key, "srlatch", "treset_ns"), digits: 2)),
)

#report-fig("../../build_report/figures/fig07_srlatch.svg", [Cross-coupled SR latch Set/Reset waveforms (left) and reset propagation delay across platforms (right).])

== OTA Unity-Gain Follower (`otabuf`)

Benchmarks closed-loop large-signal slew rate (`10 pF` load) and input-referred / systematic DC offset across low, mid, and high output levels using the dedicated `ota_n` block.

#styled-table(
  columns: (1.5fr, 0.9fr, 0.9fr, 0.9fr, 0.9fr),
  align: (left, right, right, right, right),
  [*Metric*], ..plats.map(p => [*#p.short*]),
  [Unity Slope Drawn / Routed],
  ..plats.map(p => [#fmt(m("otabuf", p.key, "slope_drawn"), digits: 4) / #fmt(m("otabuf", p.key, "slope_routed"), digits: 4)]),
  [Mid-Rail Offset Drawn (mV)], ..plats.map(p => fmt(m("otabuf", p.key, "off_drawn_mid_mv"), digits: 2)),
  [Mid-Rail Offset Routed (mV)], ..plats.map(p => fmt(m("otabuf", p.key, "off_routed_mid_mv"), digits: 2)),
  [Slew Rate Drawn (V/µs)], ..plats.map(p => fmt(m("otabuf", p.key, "slew_drawn_vus"), digits: 2)),
  [Slew Rate Routed (V/µs)], ..plats.map(p => fmt(m("otabuf", p.key, "slew_routed_vus"), digits: 2)),
  [Slope / Offset On-Silicon],
  ..plats.map(p => {
    let sl = sref(p.key, "otabuf", "slope")
    if sl == none { "Pending" } else { fmt(sl, digits: 4) }
  }),
)

#report-fig("../../build_report/figures/fig08_otabuf.svg", [OTA unity-gain buffer large-signal step response (left) and slew rate under `10 pF` probe loading (right).])

#pagebreak()

== Programmable Current Source & Sink (`currentsource`)

Tests `mirror_p` and `mirror_n` programmed to `ratio=2` (`2 × 100 µA = 200 µA` nominal) across `0..3.3 V`, measuring compliance headroom and small-signal output impedance `r_out` (`0.5–2.3 V`).

#styled-table(
  columns: (1.5fr, 0.9fr, 0.9fr, 0.9fr, 0.9fr),
  align: (left, right, right, right, right),
  [*Metric*], ..plats.map(p => [*#p.short*]),
  [`I_source` @ 1.65 V Routed (µA)], ..plats.map(p => fmt(m("currentsource", p.key, "i_source_routed_ua"), digits: 1)),
  [`I_sink` @ 1.65 V Routed (µA)], ..plats.map(p => fmt(m("currentsource", p.key, "i_sink_routed_ua"), digits: 1)),
  [`r_out` Source Drawn / Routed (kΩ)],
  ..plats.map(p => [#fmt(m("currentsource", p.key, "rout_source_drawn_kohm"), digits: 1) / #fmt(m("currentsource", p.key, "rout_source_routed_kohm"), digits: 1)]),
  [`r_out` Sink Drawn / Routed (kΩ)],
  ..plats.map(p => [#fmt(m("currentsource", p.key, "rout_sink_drawn_kohm"), digits: 1) / #fmt(m("currentsource", p.key, "rout_sink_routed_kohm"), digits: 1)]),
  [`I_source` / `r_out` On-Silicon],
  ..plats.map(p => {
    let isrc = sref(p.key, "currentsource", "i_source_ua")
    let r = sref(p.key, "currentsource", "rout_source_kohm")
    if isrc == none { "Pending" } else { [#fmt(isrc, digits: 1) µA / #fmt(r, digits: 0) kΩ] }
  }),
)

#report-fig("../../build_report/figures/fig09_currentsource.svg", [Programmable current source/sink `I–V` compliance sweep (left) and mid-rail current accuracy vs. `200 µA` nominal (right).])

#pagebreak()

= Cross-Platform Trade-Off Synthesis & Hardware Notes

1. *Speed vs. Area vs. Analog Gain:*
   - *IHP SG13CMOS5L (`ttihp27a`)* achieves the smallest footprint (`2×2` tiles, `0.127 mm²`) and lowest extracted bus capacitance (`300–877 fF`). Even with `VDPWR = 1.2 V` shift-register rails and `~106 Ohm` `mosbius_asw_3v3` pass switches, the small bus capacitance preserves competitive routed ring speed and rise time.
   - *GF180MCU (`ttboat26`)* trades larger `5 V`-capable device sizing (`L = 0.6 / 1.2 um`) and `2.2–2.8 pF` bus rows for ultra-low switch resistance (`28.9 Ohm` @ `3.3 V`, `12.1 Ohm` @ `5.0 V`), full `5.0 V` analog compliance, and *22 analog carrier pins* on the ETR devboard (`tt-minimosbius-wing`).
   - *SKY130 (`ttsky25a` TNT & Kang)* provides balanced `71.5 Ohm` switches, `~1.0–1.5 pF` bus rows, deep-nwell body isolation on `Kang`, and complete post-silicon correlation (`PARTS.md`).
2. *Board-Level `VDPWR` Protection (`tt-minimosbius-wing`):*
   Because digital configuration chains (`VDPWR`) drop from `3.3 V` (GF180) to `1.8 V` (SKY130) to `1.2 V` (IHP CMOS5L) while `VAPWR` stays at `3.3 V`–`5.0 V`, carrier boards must track `V_DD,ASIC` ratiometrically so level-shifter inputs (`lv2hv` in GF180/CMOS5L, direct `tt_asw_3v3` in SKY130) never exceed thin-oxide breakdown.
3. *Known Limitations & Future Work:*
   - All benchmark results reflect nominal `tt` @ `27 °C` with lump-sum Magic bus caps and row coupling caps (no full distributed metal R+C PEX or Monte Carlo mismatch).
   - Silicon bring-up values for `GF180` (`ttboat26`) and `IHP CMOS5L` (`ttihp27a`) remain pending die delivery.
   - Widening `cfg_bus_ext[1..5]` external-pin switches (`2×`–`3×` parallel `mosbius_asw_3v3`) is deferred to a future floorplan revision because the `2×2` array's `15 µm × 18 µm` switch pitch has no spare area.
4. *IHP SG13CMOS5L Signoff & PVT Verification (`ttihp27a`):*
   - *Tapeout Fixes Applied:* Resolved all 4 `antenna.drc` violations on `ui_in[0]` by abutting `sg13cmos5l_antennanp` next to `shift_reg_len8_0` (`0` `main` DRC, `0` `antenna` DRC, `0` max-density violations); fixed `pad_model.sch` floating bulk ties (`VGND`/`VAPWR`) and the `src/project.v` `1.2 V` supply comment.
   - *5-Corner `lv2hv` + `mosbius_asw_3v3` PVT Sweep:* Passed across `mos_tt` (27°C, `1.2V/3.3V`: `0.741 ns` prop, `0.630 ns` rise, `105.9 Ω` mid `R_on`), `mos_ss` (125°C, `1.08V/3.6V`: `1.731 ns` prop, `1.136 ns` rise, `136.5 Ω`), `mos_ff` (-40°C, `1.32V/3.6V`: `0.447 ns` prop, `0.400 ns` rise, `62.7 Ω`), `mos_sf` (`1.274 ns` prop), and `mos_fs` (`0.964 ns` prop), confirming full rail-to-rail `VOH = VAPWR` switching without `lv2hv` resizing.

#pagebreak()

#heading(numbering: none, level: 1)[Appendix: Bitstreams & Bus-Row Parasitics]

== Exact 12-Row Bus Wire Capacitances (fF)

#block[
  #set text(size: 7.4pt)
  #table(
    columns: (2.1fr, ..range(12).map(_ => 0.85fr)),
    align: (left, ..range(12).map(_ => right)),
    inset: (x: 3.5pt, y: 3.8pt),
    stroke: (_, y) => (
      top: if y == 0 { 1.1pt + navy } else if y == 1 { 0.8pt + navy } else { 0.35pt + border },
      bottom: 0.35pt + border,
    ),
    fill: (_, y) => if y == 0 { bg_soft } else if calc.odd(y) { white } else { rgb("#FBFDFE") },
    [*Chip*], [*A1*], [*A2*], [*A3*], [*A4*], [*A5*], [*A6*], [*B1*], [*B2*], [*B3*], [*B4*], [*B5*], [*B6*],
    ..plats.map(p => (
      box[*#p.short*],
      ..p.bus_a_ff.map(v => fmt(v, digits: 0)),
      ..p.bus_b_ff.map(v => fmt(v, digits: 0)),
    )).flatten()
  )
]

== Generated Configuration Bitstreams

#block[
  #set text(size: 7.2pt)
  #table(
    columns: (1.05fr, 1.2fr, 4.1fr, 0.75fr),
    align: (left, left, left, right),
    inset: (x: 4pt, y: 2.8pt),
    stroke: (_, y) => (
      top: if y == 0 { 1.1pt + navy } else if y == 1 { 0.8pt + navy } else { 0.35pt + border },
      bottom: 0.35pt + border,
    ),
    fill: (_, y) => if y == 0 { bg_soft } else if calc.odd(y) { white } else { rgb("#FBFDFE") },
    [*Example*], [*Platform*], [*Bitstream (Hex)*], [*Sim Time*],
    ..("inverter", "ring", "diffamp", "pdiffamp", "srlatch", "otabuf", "currentsource").map(ex =>
      plats.map(p => {
        let rec = bm(ex, p.key)
        let bs = if rec == none { "—" } else { raw(rec.at("bitstream", default: "—")) }
        let rt = if rec == none { "—" } else { fmt(rec.at("runtime_s", default: none), digits: 0, suffix: " s") }
        (ex, p.short, bs, rt)
      })
    ).flatten().flatten()
  )
]

== Reproducibility Commands

#block(breakable: false)[
```bash
# 1. Run all 28 platform simulations (inside hpretl/iic-osic-tools:2026.05)
for p in sky130_tnt sky130_kang gf180 cmos5l; do
  for ex in inverter ring diffamp pdiffamp srlatch otabuf currentsource; do
    sh tools/report/run_platform_sim.sh "$p" "$ex"
  done
done

# 2. Run analog switch Ron(V) sweeps
python3 tools/report/sim_switch_ron.py

# 3. Generate report_data.json, 10 SVG figures, and Typst PDF (on host or CI)
sh tools/report/build_pdf.sh
```
]
