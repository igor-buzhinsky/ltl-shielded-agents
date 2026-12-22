// Shared style for reports to Igor. Usage (from reports/<name>/<name>.typ):
//
//   #import "../template.typ": *
//   #show: report.with(title: [...], subtitle: [...], date: "08.11.2026")
//
// Build with `typst compile --root .. <name>.typ` (the root must contain this file).
// The rules for writing reports are in docs/REPORTS.md. Copied from the study repository.

#import "@preview/cetz:0.4.2"

// ---------- Colors ----------
#let kiframe = rgb(52, 101, 164)
#let kiback = rgb(235, 241, 250)
#let fmframe = rgb(180, 90, 20)
#let fmback = rgb(252, 243, 233)
#let okframe = rgb(40, 130, 70)
#let okback = rgb(232, 245, 236)
#let badframe = rgb(190, 50, 50)
#let badback = rgb(250, 233, 233)
#let greyframe = rgb(120, 120, 120)
#let greyback = rgb(240, 240, 240)

// ---------- Page, text, headings ----------
// Level-1 headings are "Parts" (Part I, Part II, ...) and start on a new page.
// Level-2 headings are numbered I.1, I.2, ...
#let report(title: [], subtitle: none, date: "", author: "Prepared with Claude Code", body) = {
  set document(title: title, author: author)
  set page(paper: "a4", margin: 2.3cm, numbering: "1")
  set text(size: 10.5pt, lang: "en")
  set par(justify: true, leading: 0.6em, spacing: 0.9em)
  set heading(numbering: (..n) => {
    let n = n.pos()
    if n.len() == 1 { "Part " + numbering("I", n.at(0)) + "." } else { numbering("I.1", ..n) }
  })
  show heading.where(level: 1): it => {
    pagebreak(weak: true)
    set text(size: 17pt)
    block(above: 0.5em, below: 1.2em, it)
  }
  show heading.where(level: 2): set text(size: 13pt)
  show heading.where(level: 2): set block(above: 1.6em, below: 0.9em)
  show link: set text(fill: kiframe.darken(20%))
  show raw.where(block: false): set text(size: 0.95em)
  show table: set par(justify: false)
  show table: set text(size: 9.5pt)

  align(center)[
    #text(size: 20pt, weight: "bold", title)
    #if subtitle != none {
      v(0.2em)
      text(size: 14pt, subtitle)
    }
    #v(0.4em)
    #date
  ]
  v(1em)
  body
}

// ---------- Boxes ----------
#let colorbox(frame, back, title, body) = block(
  width: 100%, fill: back, stroke: 0.8pt + frame, inset: 7pt, radius: 2pt,
  above: 0.9em, below: 0.9em,
  [#text(fill: frame, weight: "bold")[#title] #body],
)
#let keyidea(body) = colorbox(kiframe, kiback, "Key idea.", body)
#let failmodes(body) = colorbox(fmframe, fmback, "Limitations and failure modes.", body)
#let project(body) = colorbox(okframe, okback, "For our project.", body)
#let summary(body) = colorbox(greyframe, greyback, "Summary.", body)
#let warning(body) = colorbox(badframe, badback, "Warning.", body)
#let motivation = [*Motivation.* ]
#let refs = [*References.* ]
#let fig(body, caption) = figure(body, caption: caption, kind: image, supplement: "Figure")
// Unnumbered "How to read this document" heading for the first page.
#let howtoread = heading(level: 2, numbering: none, outlined: false)[How to read this document]

// ---------- Diagram helpers (CeTZ) ----------
#let arr = (end: ">", fill: black, scale: 0.8)
// A rounded box centered at `pos`, `w` x `h` canvas units, with an anchor `name`.
#let node(pos, w, h, name, body, frame: kiframe, back: kiback) = {
  import cetz.draw: *
  let (x, y) = pos
  rect(
    (x - w / 2, y - h / 2), (x + w / 2, y + h / 2),
    name: name, fill: back, stroke: 0.8pt + frame, radius: 0.08,
  )
  content(name, align(center, body))
}
