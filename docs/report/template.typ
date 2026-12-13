// SPDX-License-Identifier: Apache-2.0
// Typst publication theme for the Mini-MOSbius Cross-Platform Comparison Report.

#let navy = rgb("#0F2C59")
#let accent = rgb("#0072B2")
#let teal = rgb("#009E73")
#let vermilion = rgb("#D55E00")
#let purple = rgb("#6A3D9A")
#let slate = rgb("#475569")
#let ink = rgb("#1E293B")
#let border = rgb("#CBD5E1")
#let bg_soft = rgb("#F8FAFC")
#let bg_tint = rgb("#EFF6FF")

#let fmt(val, digits: 2, suffix: "") = {
  if val == none {
    "—"
  } else {
    let f = float(val)
    let p = calc.pow(10.0, digits)
    let rounded = calc.round(f * p) / p
    let s = str(rounded)
    if digits > 0 {
      if not s.contains(".") {
        s = s + "." + ("0" * digits)
      } else {
        let dec = s.split(".").at(1).len()
        if dec < digits {
          s = s + ("0" * (digits - dec))
        }
      }
    }
    s + suffix
  }
}

#let fmt_pct(routed, drawn) = {
  if routed == none or drawn == none or float(drawn) == 0.0 {
    "—"
  } else {
    let pct = (float(routed) - float(drawn)) / calc.abs(float(drawn)) * 100.0
    let r = calc.round(pct * 10.0) / 10.0
    let sign = if r > 0 { "+" } else { "" }
    sign + str(r) + "%"
  }
}

#let callout(title, body, color: accent, fill: bg_tint) = block(
  width: 100%,
  inset: (left: 10pt, right: 10pt, top: 8pt, bottom: 8pt),
  radius: 3pt,
  fill: fill,
  stroke: (left: 3pt + color, rest: 0.5pt + border),
  breakable: false,
)[
  #text(weight: "bold", fill: navy, size: 9pt)[#title]
  #v(2pt)
  #set text(size: 8.5pt, fill: ink)
  #body
]

#let report-fig(path, caption, width: 100%) = figure(
  box(
    width: 100%,
    inset: 6pt,
    radius: 3pt,
    stroke: 0.5pt + border,
    fill: white,
    image(path, width: width),
  ),
  caption: text(size: 8.3pt, fill: slate)[#caption],
)

#let styled-table(columns: auto, align: left, ..args) = {
  set text(size: 7.9pt)
  table(
    columns: columns,
    align: align,
    inset: (x: 5pt, y: 4.2pt),
    stroke: (_, y) => (
      top: if y == 0 { 1.1pt + navy } else if y == 1 { 0.8pt + navy } else { 0.35pt + border },
      bottom: 0.35pt + border,
    ),
    fill: (_, y) => if y == 0 { bg_soft } else if calc.odd(y) { white } else { rgb("#FBFDFE") },
    ..args
  )
}

#let mosbius-report(
  title: "",
  subtitle: "",
  git_sha: "unknown",
  generated_at: "",
  container: "",
  body,
) = {
  set document(title: title, author: "mini-mosbius-configurator CI")
  set page(
    paper: "a4",
    margin: (top: 18mm, bottom: 17mm, left: 15mm, right: 15mm),
    header: context {
      if counter(page).get().first() > 1 [
        #set text(size: 7.5pt, fill: slate)
        #grid(
          columns: (1fr, auto),
          [Mini-MOSbius Cross-Platform Characterization Report],
          [SKY130 · GF180MCU · IHP SG13CMOS5L],
        )
        #v(-4pt)
        #line(length: 100%, stroke: 0.4pt + border)
      ]
    },
    footer: context {
      if counter(page).get().first() > 1 [
        #line(length: 100%, stroke: 0.4pt + border)
        #v(-4pt)
        #set text(size: 7.5pt, fill: slate)
        #grid(
          columns: (1fr, auto),
          [Commit #raw(git_sha) · #raw(container) · Generated #generated_at],
          [Page #counter(page).display("1 of 1", both: true)],
        )
      ]
    },
  )

  set text(font: ("DejaVu Sans", "Liberation Sans"), size: 9.2pt, fill: ink)
  set par(leading: 0.62em, justify: true)
  set heading(numbering: "1.1.")
  show heading.where(level: 1): it => {
    v(8pt)
    text(size: 13.5pt, weight: "bold", fill: navy)[#it]
    v(2pt)
    line(length: 100%, stroke: 1.0pt + accent)
    v(4pt)
  }
  show heading.where(level: 2): it => {
    v(7pt)
    text(size: 10.8pt, weight: "bold", fill: navy)[#it]
    v(2pt)
  }

  // Cover page
  box(width: 100%, fill: navy, inset: (x: 18pt, y: 20pt), radius: 4pt)[
    #set par(justify: false)
    #text(size: 8.5pt, weight: "bold", fill: rgb("#93C5FD"))[TINY TAPEOUT ANALOG CHARACTERIZATION REPORT]
    #v(6pt)
    #text(size: 20pt, weight: "bold", fill: white)[#title]
    #v(6pt)
    #text(size: 10.5pt, fill: rgb("#E2E8F0"))[#subtitle]
  ]

  v(10pt)
  styled-table(
    columns: (auto, 1fr, auto, 1fr),
    [*Foundry Platforms*], [SkyWater 130 nm · GF 180 nm · IHP 130 nm],
    [*Nominal `VAPWR`*], [3.3 V (plus 5.0 V GF180 switch sweep)],
    [*Toolchain Container*], [#raw(container)],
    [*Git Commit SHA*], [#raw(git_sha)],
    [*Generated Timestamp*], [#generated_at],
    [*Benchmarks*], [7 circuits × 4 chip variants = 28 runs],
  )

  v(8pt)
  outline(title: [Contents], indent: 1.2em, depth: 2)
  pagebreak()

  body
}
