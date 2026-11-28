// Farm pond catalog: per page, a map of the page's ponds and 8 pond cards.
//
// write_catalog_pdf_files() in R/catalog.R writes the card data and images;
// compile_typst() in R/util.R compiles this file with `typst compile --root .`,
// so paths that start with "/" are relative to the repo root.

#import "details.typ": author-name

#set page(
  paper: "us-letter",
  margin: 0.5in,
  footer: context align(right, counter(page).display()),
)
#set text(font: "Times New Roman", size: 8pt)
#show link: set text(fill: blue)

#let cards = csv(
  "/data/derived/catalog_pdf/catalog_cards.csv",
  row-type: dictionary,
)

// Card headers: a fixed height with the text centered, then a small gap, so
// the map and the card images line up across the top row.
#let header-height = 16pt
#let header-gap = 3pt
#let header(body) = block(
  height: header-height,
  width: 100%,
  below: header-gap,
  align(horizon, body),
)

// Side padding of the overview cell.
#let overview-inset = 0.05in

// The page map, set off from the cards by a bordered, tinted frame. The map
// takes the full column width, the same size as the card images; the frame
// reaches past it into the gutter (outset). The top padding equals the card
// header's height plus its gap, so the map lines up with the card images.
// The tint matches the page map's own background (write_catalog_page_map()),
// so the strip with the scale bar blends in.
#let overview(map) = block(
  width: 100%,
  fill: rgb("#dcdcdc"),
  stroke: 0.5pt + rgb("#888888"),
  inset: (top: header-height + header-gap),
  outset: (x: overview-inset, bottom: overview-inset),
  image(map, width: 100%),
)

// One pond: a header line, the context image and the facts that apply.
#let card(pond) = block(width: 100%)[
  #header[
    #strong(pond.catalog_number)
    #h(0.3em) #link(pond.maps_url)[#pond.lat, #pond.lon]
    #h(0.3em) #pond.source_label
    #h(0.3em) #pond.rating_label
  ]
  #image(pond.image, width: 100%)
  #{
    (pond.area_text, pond.nwi_text, pond.road_text)
      .filter(fact => fact != "")
      .join(linebreak())
  }
]

// ---------------------------------------------------------------------------
// Front matter
// ---------------------------------------------------------------------------

// A page map legend swatch: the symbol on a mid-tone ground like the imagery,
// light enough for the blue stream and dark enough for the light gray roads.
#let swatch(symbol) = box(
  fill: rgb("#8a9470"),
  width: 0.45in,
  height: 12pt,
  align(center + horizon, symbol),
)

// A road or stream line in its page map style (write_catalog_page_map()).
#let map-line(color, thickness, dash: "solid") = line(
  length: 0.35in,
  stroke: (paint: rgb(color), thickness: thickness, dash: dash),
)

#[
  #set text(size: 10pt)
  #set par(spacing: 0.9em)

  #text(size: 18pt, weight: "bold")[Coastal California Farm Pond Catalog]

  #author-name #h(1em)
  #datetime.today().display("[month padding:none]/[day padding:none]/[year]")

  This document catalogs #cards.len() water on farm and grazing land
  ("farm ponds") in coastal San Mateo and Santa Cruz counties. It includes
  ponds from the National Wetlands Inventory (NWI) and ponds detected by OmniWaterMask (OWM) from National Agriculture Imagery Program (NAIP), confirmed by  visual review. 

  == Pond card contents

  #table(
    columns: (auto, 1fr),
    stroke: none,
    inset: (x: 0pt, y: 3pt),
    column-gutter: 1em,
    [*Number*], [Catalog number, north to south.],
    [*Coordinates*],
    [Latitude and longitude of a point in the pond, linked to Google Maps.],

    [*Source*],
    [NWI: mapped by the National Wetlands Inventory. OWM: found by
      OmniWaterMask in 2022 NAIP imagery],

    [*Image*],
    [NAIP 2022 true color, 307 m across. Ayellow box marks the pond
      extent.],

    [*Area*],
    [Area of the pond outline; from OmniWaterMask if available, else
      NWI. "On stream" indicates pond is within 12.2 m of a mapped
      NHD flowline.],

    [*NWI*],
    [NWI classification for most years, and year of the imagery used (1985-1993). Permanently flooded: water all year.
      Semipermanently flooded: water through the growing season. Seasonally flooded: water early in the growing season only.],

    [*Road*],
    [Distance from the pond's edge to the nearest vehicle road:
      highway, major road, local road or farm track.],
  )

  == Legend

  #grid(
    columns: (auto, auto, 2em, auto, auto),
    row-gutter: 4pt,
    column-gutter: 6pt,
    align: horizon,
    swatch(map-line("#ebebeb", 1.5pt)), [Highway],
    [],
    swatch(map-line("#0000ff", 0.65pt)), [Perennial stream],

    swatch(map-line("#d1d1d1", 1pt)), [Major road],
    [],
    swatch(box(
      fill: rgb("#ffd54f"),
      stroke: 0.4pt,
      radius: 1.5pt,
      inset: (x: 2pt, y: 1pt),
      text(size: 6pt, weight: "bold")[12],
    )),
    [Pond],

    swatch(map-line("#b3b3b3", 0.55pt)), [Local road],
    [],
    swatch(box(fill: white, width: 0.3in, height: 9pt, align(
      center + horizon,
      rect(width: 5pt, height: 5pt, stroke: 1pt + red),
    ))),
    [Inset map: page bounds],

    swatch(map-line("#b3b3b3", 0.55pt, dash: "dashed")), [Farm track],
  )

  == Data sources

  - Imagery: National Agriculture Imagery Program (NAIP),
    #cite(<usda2022naip>, form: "prose")
  - Mapped ponds: National Wetlands Inventory (NWI),
    #cite(<usfws2026nwi>, form: "prose")
  - Ponds found in imagery: OmniWaterMask #cite(<wright2025>)
  - Farm and grazing land: #cite(<cadoc2022fmmp>, form: "prose")
  - Streams: #cite(<usgs2026nhd>, form: "prose")
  - Roads: #cite(<overture2026>, form: "prose"), from OpenStreetMap
    (© OpenStreetMap contributors, ODbL)

  #set par(hanging-indent: 0.5in)
  #bibliography("final.bib", title: none, style: "apa")
]

// Pages 2 and 3: where each catalog page's ponds lie, one county per page
// (write_catalog_index_maps()), shown at the size R saves them
// (at most 7.5 by 8.5 in).
#let overview-page(county, map) = {
  pagebreak()
  set text(size: 10pt)
  text(size: 14pt, weight: "bold")[#county farm ponds]
  parbreak()
  [Dots are farm ponds; numbered markers are page numbers.]
  parbreak()
  // Height matches write_catalog_index_maps(): both maps are 8.5 in tall.
  align(center, image(map, height: 8.5in))
}

#overview-page(
  [San Mateo County],
  "/data/derived/catalog_pdf/maps/index_san_mateo.jpg",
)
#overview-page(
  [Santa Cruz County],
  "/data/derived/catalog_pdf/maps/index_santa_cruz.jpg",
)

// ---------------------------------------------------------------------------
// Catalog pages
// ---------------------------------------------------------------------------

#for page-number in cards.map(pond => pond.page).dedup() {
  pagebreak()
  let ponds = cards.filter(pond => pond.page == page-number)
  grid(
    columns: (1fr, 1fr, 1fr),
    gutter: 0.1in,
    overview(ponds.first().map), ..ponds.map(card),
  )
}
