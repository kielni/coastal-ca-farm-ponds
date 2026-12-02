// Final project: consultancy deliverable.
//
// Build: make docs/final_report.pdf

// Document details (title, client, author, date), todo() and references()
// live in details.typ, shared with proposal.typ.
#import "details.typ": *

// ---------------------------------------------------------------------------
// Style
// ---------------------------------------------------------------------------

// Accent color for rules, headings and table lines.
#let brand = rgb("#1a4f9c")

// Shaded box for key takeaways a busy decision-maker should not miss.
#let callout(title: none, body) = block(
  width: 100%,
  inset: 10pt,
  fill: brand.lighten(92%),
  stroke: (left: 3pt + brand),
  breakable: false,
)[
  #set par(leading: 0.65em, first-line-indent: 0pt, spacing: 0.8em)
  #set list(indent: 0pt)
  #set enum(indent: 0pt)
  #if title != none [#text(weight: "bold", fill: brand, title) \ ]
  #body
]

// Review image for the cover column, copied to figures/ from a confirmed
// pond's review folder; band is "rgb" (true color) or "false_color".
#let cover-image(pond-id, band) = box(
  stroke: 0.75pt + black,
  image("figures/" + pond-id + "_context_" + band + ".png", width: 2.1in),
)

#set document(title: project-title, author: "Kimberly Nicholls")
#set page(paper: "us-letter", margin: 1in)

// Double spacing: make each line box exactly 1em tall, then add 1em of
// leading so baselines sit 2em (24 pt) apart.
#set text(
  font: "Times New Roman",
  size: 12pt,
  top-edge: 0.8em,
  bottom-edge: -0.2em,
)
// The style guide separates paragraphs with space rather than indents.
#set par(leading: 1em, spacing: 1.8em, first-line-indent: 0pt, justify: true)

#set heading(numbering: "1.")
#show heading: set text(weight: "bold", fill: brand.darken(20%))
#show heading: set par(justify: false)
#show heading.where(level: 1): it => block(
  above: 2em,
  below: 1.2em,
  width: 100%,
  stroke: (bottom: 1pt + brand),
  inset: (bottom: 6pt),
)[#text(size: 16pt, it)]
#show heading.where(level: 2): set text(size: 13pt)
#show heading.where(level: 2): set block(above: 1.8em, below: 1em)
#show heading.where(level: 3): set text(size: 12pt)
#show: style-links

// Single-spaced figures, tables and captions; table captions go above
// tables, as in the style guide.
#show figure: set par(leading: 0.5em, justify: false)
#show figure: set block(above: 1.8em, below: 1.8em)
#show figure.where(kind: table): set figure.caption(position: top)
#show figure.caption: set align(left)
#show figure.caption: set text(size: 10pt)
#show figure.caption: it => [
  #text(weight: "bold")[#it.supplement #context it.counter.display(it.numbering).]
  #it.body
]
#show table.cell: set text(size: 9.5pt)
#show table.cell.where(y: 0): set text(weight: "bold")
#set table(
  stroke: (_, y) => if y == 0 { (top: 1pt + brand, bottom: 0.5pt + brand) },
  inset: (x: 5pt, y: 4pt),
  align: left,
)

#set list(indent: 0.25in)
#set enum(indent: 0.25in)

// ---------------------------------------------------------------------------
// Cover page
// ---------------------------------------------------------------------------

#page(margin: (x: 0.75in, y: 0.6in), numbering: none)[
  #set par(leading: 0.5em, spacing: 0.6em, justify: false)
  #set text(size: 12pt)
  #grid(
    columns: (2.2in, 1fr),
    column-gutter: 0.4in,
    grid(
      row-gutter: 8pt,
      cover-image("p_555120_4125860", "rgb"),
      cover-image("p_551560_4138570", "false_color"),
      cover-image("p_551060_4144520", "rgb"),
      cover-image("p_554780_4124610", "false_color"),
    ),
    align(right)[
      #v(1.6in)
      #text(size: 20pt, weight: "bold", fill: brand, project-title) \
      #text(size: 14pt, weight: "bold")[Farm Pond Catalog \ for Aquaculture Outreach]

      #v(1.2in)
      Prepared for: \
      #v(0.3em)
      #text(weight: "bold", client-name) \
      #client-title

      #v(0.8in)
      Prepared by: \
      #v(0.3em)
      #text(weight: "bold", author-name)

      #v(0.8in)
      #report-date
    ],
  )
  #place(bottom + left, dy: 0.2in)[
    #text(size: 8pt, fill: luma(90))[Cover images: NAIP 2022 aerial imagery
      of four catalog ponds (catalog numbers 85, 18, 6 and 90), each about
      300 m across, alternating true color and false color
      (near-infrared, red, green).]
  ]
]

// ---------------------------------------------------------------------------
// Footer band; the PDF bookmarks, which Typst makes from the headings,
// replace a contents page.
// ---------------------------------------------------------------------------

#set page(
  numbering: "1",
  footer: context {
    set text(size: 8.5pt, top-edge: "cap-height", bottom-edge: "baseline")
    set par(leading: 0.4em, justify: false)
    line(length: 100%, stroke: 0.75pt + brand)
    grid(
      columns: (1fr, auto, 1fr),
      align: (left, center, right),
      [#project-title \ Farm Pond Inventory Report],
      counter(page).display(),
      [#author-name \ #report-date],
    )
  },
)
#counter(page).update(1)

// ---------------------------------------------------------------------------
// 1. Executive Summary (1 page)
// ---------------------------------------------------------------------------

= Executive Summary

// Written for a non-technical decision-maker. A reader should be able to
// stop here and still act. Keep to one page.

#todo[State the problem the client faces.]

#todo[Summarize what you did, in plain language.]

#callout(title: "Key findings")[
  - #todo[Finding 1]
  - #todo[Finding 2]
  - #todo[Finding 3]
]

#callout(title: "Top recommendations")[
  + #todo[Recommendation 1]
  + #todo[Recommendation 2]
]

#pagebreak()

// ---------------------------------------------------------------------------
// 2. Client Context and Project Objectives
// ---------------------------------------------------------------------------

= Client Context and Project Objectives

// Describe the client, the decision or problem they face, and the specific
// questions the analysis answers. If the client is fictional, make the
// scenario realistic and clearly described.

#todo[Describe the client and the decision they face.]

== Key Questions

+ #todo[Question 1]
+ #todo[Question 2]

== Scope of Work

// Define the scope of work and the project's boundaries.

#todo[What is in scope, and what is explicitly out of scope.]

// ---------------------------------------------------------------------------
// 3. Data and Approach
// ---------------------------------------------------------------------------

= Data and Approach

// Plain language: why this imagery and approach suit the client's needs.

== Study Area

// The analysis must be spatially and temporally defined.

#todo[Location, extent, and time frame.]

== Data

// At least one imagery dataset must be self-acquired (not a lab dataset).
// Remote sensing imagery should remain the analytical center.

#figure(
  table(
    columns: (auto, auto, auto, auto, auto),
    align: left,
    table.header[*Dataset*][*Sensor / source*][*Resolution*][*Dates*][*Access*],
    [#todo[Imagery]], [], [], [], [],
    [#todo[Supporting data]], [], [], [], [],
  ),
  caption: [Data sources used in this analysis.],
) <tbl-data>

== Approach

// Describe cost, access, update frequency, and feasibility of repeating the
// analysis in the future where relevant. Detailed methods go in the
// Technical Appendix.

#todo[Plain-language overview of the analysis.]

#todo[Cost, access, update frequency, and repeatability.]

// ---------------------------------------------------------------------------
// 4. Findings
// ---------------------------------------------------------------------------

= Findings

// Maps, charts, and tables with captions that stand on their own. Highlight
// what matters most to the client's decision. Report accuracy and confidence
// in terms the client can interpret.

#todo[Finding 1.]

#todo[Accuracy and confidence, in terms the client can interpret.]

// ---------------------------------------------------------------------------
// 5. Recommendations
// ---------------------------------------------------------------------------

= Recommendations

// Specific, prioritized, actionable, and tied to findings. Include options,
// tradeoffs, and next steps (monitoring plans, targeted field verification,
// areas for further study) where appropriate.

+ *#todo[Highest-priority recommendation.]* #todo[Supporting evidence and
    tradeoffs.]
+ *#todo[Second recommendation.]* #todo[Supporting evidence and tradeoffs.]

== Next Steps

#todo[Monitoring plan, field verification, or further study.]

// ---------------------------------------------------------------------------
// 6. Limitations and Risks
// ---------------------------------------------------------------------------

= Limitations and Risks

// State plainly what the analysis cannot support, where uncertainty is
// highest, and how that should affect the client's use of the results.

#todo[What the analysis cannot support.]

#todo[Where uncertainty is highest, and how that affects use of the results.]

// ---------------------------------------------------------------------------
// References (not counted toward length)
// ---------------------------------------------------------------------------

#pagebreak()
#references()

// ---------------------------------------------------------------------------
// 7. Technical Appendix (not counted toward length)
// ---------------------------------------------------------------------------

#pagebreak()
#counter(heading).update(0)
#set heading(numbering: "A.1.")
// Single-spaced: the appendix is for a technical reviewer and doesn't count
// toward length.
#set par(leading: 0.65em, spacing: 1.1em)

= Technical Appendix

// For a technical reviewer: full workflow, processing parameters, accuracy
// assessment, and how R and ArcGIS Pro were used. R code is submitted as a
// separate document.

== Workflow

#todo[End-to-end workflow, from data acquisition to final products.]

== Analysis Methods

// At least three methods, applied meaningfully to the question.

#todo[Method 1, e.g. water index (NDWI / MNDWI).]

#todo[Method 2.]

#todo[Method 3.]

== Processing Parameters

#todo[Preprocessing, thresholds, classification parameters, etc.]

== Accuracy Assessment

#todo[Validation data, confusion matrix, overall accuracy, kappa, etc.]

== Use of R and ArcGIS Pro

// Explain and justify which tasks were done in each program and why. Both
// must contribute substantively; one tool used only for a final map is not
// sufficient.

=== R

#todo[Tasks done in R and why. Reference the submitted R script(s).]

=== QGIS

// Be specific about the tools used.

#todo[Workflow in ArcGIS Pro, naming each geoprocessing tool used.]
