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
      #text(size: 14pt, weight: "bold")[Farm Pond Inventory \ for Aquaculture Outreach]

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
      of four catalog ponds (catalog numbers 85, 18, 6, and 90), each about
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

Professor Anne Kapuscinski recently worked with Cascade Ranch on a project that raised rainbow trout in a recirculating system in a barn. As a follow-on project, she would like to identify farm ponds in coastal San Mateo and Santa Cruz counties that might be suitable for rainbow trout aquaculture. However, information on farm ponds is scattered across multiple datasets, often in specialized formats. Professor Kapuscinski needs information on farm ponds in a format she can use to plan outreach to potential partners.

This study combined data from several sources to produce a pond catalog accessible to researchers, restoration partners, and landowners. Automated water detection on high-resolution aerial imagery found candidate farm ponds across the study area. After filtering to remove noise, a visual review confirmed pond candidates. The analysis added supporting details about each pond, including its type from the federal wetland map, its distance to the nearest road, and its connection to mapped streams. A PDF catalog, an interactive web map, and GIS (Geographic Information System) files make the results usable by a wide audience.

#callout(title: "Key findings")[
  - *141 ponds* sit on farm or grazing land in the study area. 
  - Existing maps are incomplete and difficult to access without GIS expertise. *20 confirmed ponds* do not appear on existing maps.
  - Many ponds are accessible by road: *79 ponds are within 50 m of a road.* About half of the ponds sit on a mapped stream.
]

#callout(title: "Top recommendations")[
  + Start outreach with the 54 priority ponds of at least 0.25 acres (1,012 m²) located within 50 m of a road. 
  + Visit to collect data on depth and water quality information not available from imagery.
  + Share the catalog with partners, agencies, and land managers, in the format each needs.
]

#pagebreak()

// ---------------------------------------------------------------------------
// 2. Client Context and Project Objectives
// ---------------------------------------------------------------------------

= Client Context and Study Objectives

// Describe the client, the decision or problem they face, and the specific
// questions the analysis answers.

Professor Anne Kapuscinski directs the Coastal Science and Policy Program and is a professor of Environmental Studies at the University of California, Santa Cruz. She integrates ecological, social, and economic domains to address sustainability challenges. Her current research looks for ways to close resource loops to support climate change mitigation and adaptation, including integrated agriculture-aquaculture and food-energy systems on dairy farms.  @kapuscinski_linkedin

As a follow-on to her work integrating aquaculture with native-plant restoration at Cascade Ranch, Professor Kapuscinski is considering whether local farm ponds could support sustainable aquaculture with rainbow trout. She wants to plan landowner outreach and field measurements, but does not know of existing maps that describe farm ponds. 

She requested an inventory that locates ponds and estimates their surface area. She proposed a study area on the west side of the Santa Cruz Mountains, roughly from south of Half Moon Bay to Santa Cruz. Professor Kapuscinski is not a GIS specialist, so she needs pond data in a format she can open and use without GIS software.

This analysis answers three questions:

+ Where are farm ponds that may be suitable for small-scale aquaculture?
+ Which ponds are reachable by road, and which sit on mapped streams?
+ Which ponds are the best first candidates for outreach?

== Scope of work

// Define the scope of work and the project's boundaries.

The study scope includes farm and grazing land in coastal San Mateo and Santa Cruz counties, between the cities of Half Moon Bay and Santa Cruz. Professor Kapuscinski confirmed that grazing land is in scope, since ranchers often keep stock ponds for cattle. The analysis includes ponds of at least 300 m², and uses aerial and satellite imagery from May 2022, March 2026, and October 2026.

The deliverables include this report and:

#callout(title: "Deliverables")[
  - a #link("https://github.com/kielni/coastal-ca-farm-ponds/blob/main/docs/pond_catalog.pdf")[PDF pond catalog] with photos and metrics for 159 ponds, 141 confirmed by visual review: https://github.com/kielni/coastal-ca-farm-ponds/blob/main/docs/pond_catalog.pdf
  - a #link("https://github.com/kielni/coastal-ca-farm-ponds/blob/main/docs/farm_pond_catalog.gpkg")[GeoPackage (.gpkg) dataset] for use with GIS software: https://github.com/kielni/coastal-ca-farm-ponds/blob/main/docs/farm_pond_catalog.gpkg
  - an #link("https://coastal-ca-farm-ponds.s3.us-east-1.amazonaws.com/index.html")[interactive web map]: https://coastal-ca-farm-ponds.s3.us-east-1.amazonaws.com/index.html
  - #link("https://github.com/kielni/coastal-ca-farm-ponds")[R and Python source code]: https://github.com/kielni/coastal-ca-farm-ponds
]



// ---------------------------------------------------------------------------
// 3. Data and Approach
// ---------------------------------------------------------------------------

= Data and Approach

// Describe the study area and the data you selected,
== Study area

The study area (@fig-study-area) includes farm and grazing land in the Pacific-draining watersheds in coastal San Mateo and Santa Cruz counties. The coast runs northwest to southeast; the study area is approximately 80 km long and 15 to 20 km wide.

The study uses California Farmland Mapping and Monitoring Program (FMMP)  @cadoc2022fmmp categories to define farm and grazing land, and includes areas with these identifiers:

  - Prime Farmland
  - Farmland of Statewide Importance
  - Unique Farmland
  - Farmland of Local Importance
  - Grazing Land

All categories of farmland cover approximately 19 km² of the study area, and grazing land covers approximately 227 km². Professor Kapuscinski requested inclusion of both farm and grazing land, and confirmed that the FMMP dataset was a good fit.

The Pacific Ocean forms the western boundary of the study area. The eastern edge follows the crest of the Santa Cruz Mountains, defined by the Pacific-draining watersheds from the USGS Watershed Boundary Dataset @usgs2026wbd. This dataset provides precise boundary for the informally defined coastal area.

#figure(
  image("figures/map_study_area.png", width: 100%),
  caption: [Study area: farm and grazing land within the Pacific-draining watersheds of San Mateo and Santa Cruz counties, between Half Moon Bay and Santa Cruz. Sources: California Department of Conservation; U.S. Geological Survey Watershed Boundary Dataset.],
) <fig-study-area>

== Farm ponds

For the purposes of this study, a farm pond is a water body on farm or grazing land. In a wider context, farm ponds are often small and human-made, either dug out or formed by a dam across a drainage. Ranchers and farmers build them to water livestock, store irrigation water, or raise fish.

In the literature, small aquaculture ponds commonly cover 200 to 500 m² (@tbl-pond-sizes). This study includes water bodies of 300 m²; this aligns with existing studies, and greatly reduces noise from automated water detection techniques. In California, UC Davis guidance defines a small pond as 0.25 to under 5 surface acres (1,012 to 20,234 m²) @conte2000. The larger threshold and local context help prioritize ponds best suited for initial outreach.

#figure(
  table(
    columns: (auto, auto, auto),
    align: left,
    table.header[*Size range (m²)*][*Country and description*][*Reference*],
    [852-62,500], [Australia: farm dams in the OmniWaterMask study], [#cite(<wright2025>, form: "prose")],
    [200-325], [Bangladesh (coastal): medium homestead ponds], [#cite(<hossain2023>, form: "prose")],
    [30-500], [Developing countries, general: typical farm ponds], [#cite(<miller2009>, form: "prose")],
    [20-500], [Ethiopia (Amhara Region): fish ponds integrated with traditional farming], [#cite(<adugna2010>, form: "prose")],
    [353-482], [Indonesia: giant gourami ponds], [#cite(<pouil2019>, form: "prose")],
    [300], [Malawi: mean pond size], [#cite(<munthali2022>, form: "prose")],
    [300], [Sub-Saharan Africa: typical pond], [#cite(<machena2001>, form: "prose")],
    [1,012 to \<20,234], [United States (California): small ponds, 0.25 to \<5 surface acres], [#cite(<conte2000>, form: "prose")],
    [540-990], [Vietnam (northern): study ponds], [#cite(<pucher2015>, form: "prose")],
  ),
  caption: [Farm pond sizes reported in the literature.],
) <tbl-pond-sizes>


== Data

// At least one imagery dataset must be self-acquired (not a lab dataset).
// Remote sensing imagery should remain the analytical center.

// why this imagery and approach are appropriate for the client's needs. 
// Describe cost, access, update frequency
*National Agriculture Imagery Program (NAIP)* @usda2022naip is the primary imagery source used for automated water detection and visual review of pond candidates. The 0.6 m resolution makes it possible to resolve small water features. The Microsoft Planetary Computer offers free downloads, but multiple download attempts ended with connection errors. This study acquired NAIP tiles from the `naip-analytic` AWS (Amazon Web Services) Open Data bucket. This source requires AWS account, and charges \$0.09 per GB for downloads, about \$1.80 for data in this study. The NAIP program gathers data once every two years, during the growing season. This study uses NAIP data from May 2022, the latest available at the time of publication.

*Sentinel-2 Level-2A* @esa2026sentinel2 satellite imagery is available during both the rainy and dry seasons. In California's Mediterranean climate, almost no precipitation falls between May and September. Perennial ponds hold water throughout the year, including the dry season. Seasonal ponds hold water only during the rainy season. Ponds suitable for aquaculture must be perennial. Comparing views of the same ponds captured in March (end of the rainy season) and October (end of the dry season) could help classify ponds as perennial or seasonal. However, the 10 m resolution of Sentinel-2 imagery limits its use to larger ponds, of at least 3,000 m². The data is freely available from Microsoft Planetary Computer via the STAC API. Sentinel-2 images the study location every 2 to 3 days. The study uses Sentinel-2 data from March and October 2026.

The *National Wetlands Inventory (NWI)* @usfws2026nwi is a map of wetlands and ponds produced by the U.S. Fish and Wildlife Service. For this study, NWI data provides a reference dataset for existing mapped ponds. NWI data is freely available from the U.S. Fish and Wildlife Service through a public map service, with no account required. The program relies on other federal agencies, Tribes, and state and local governments to fund mapping updates, so there is no fixed update frequency @usfws2024nwi. NWI mapped the study area from aerial photographs taken in 1985 and 1993; its pond records are now more than 30 years old. 

The *California Farmland Mapping and Monitoring Program (FMMP)* @cadoc2022fmmp  is a categorized map of agricultural land use from the California Department of Conservation. This study uses the FMMP categories to limit the study area to farm and grazing land areas. FMMP data is freely available from the California Department of Conservation through a public map service, with no account required. The Department updates the map every two years, in even-numbered years. This study uses FMMP data from 2022, the latest available at the time of publication.

The *Watershed Boundary Dataset (WBD)* @usgs2026wbd is a national hydrologic unit dataset produced by the U.S. Geological Survey (USGS). A hydrologic unit is the area of the landscape that drains to a portion of the stream network. The WBD defines the eastern edge of the study area. The coastal zone extends from the coastline to the crest of the Santa Cruz Mountains, including all watersheds that drain to the Pacifc Ocean.  WBD data is freely available from USGS through a public map service, with no account required. USGS stopped updating this dataset in 2024; the 3D Hydrography Program supersedes it. This study uses the final WBD, published in 2024.

The *National Hydrography Dataset (NHD)* @usgs2026nhd dataset, also from USGS, is a companion dataset to the WBD. Its flowlines trace streams, rivers, and drainage challens as connected lines. For this study, NHD flowlines show which ponds sit on a mapped stream. NHD data is freely available from USGS through a public map service, with no account required.  The final version of the NHD was released in 2024; the 3D Hydrography Program supersedes it.  This study uses the final NHD, published in 2024.

*Overture Maps* @overture2026 is an open world map from the Overture Maps Foundation, whose mission includes creating reliable, easy-to-use, and interoperable open map data. This study uses Overture road data to calculate a pond's distance to the nearest road, and water features as a second reference for existing mapped ponds. Overture data is freely available as GeoParquet files in public cloud storage on Amazon Web Services and Microsoft Azure, with no account required. Overture publishes updates monthly.  This study uses Overture release 2026-10-21.0.

// ---------------------------------------------------------------------------
// 4. Findings
// ---------------------------------------------------------------------------


= Findings

// Present results through well-designed maps, charts, and tables, with captions that stand on their own. Highlight what matters most to the client's decision. Report accuracy and confidence in terms the client can interpret.

== Identified 141 farm ponds on farm or grazing land

This study identified ponds with OmniWaterMask,a Python library for water segmentation, run on aerial imagery from 2022 created by the NAIP. Filtering for plausible pond size and shape identified 242 pond candidates on farm or grazing land. A visual review confirmed 141 as ponds (@tbl-review). All pond candidates present in both the OmniWaterMask results and the NWI dataset passed the visual review.

#figure(
  table(
    columns: (1.6fr, 1fr, 1fr, 1fr, 1fr),
    align: (left, right, right, right, right),
    table.header[Source][Candidates][Pond][Unclear][Not pond],
    [Both NWI and OmniWaterMask], [91], [90], [1], [0],
    [NWI only], [89], [19], [16], [54],
    [OmniWaterMask only], [62], [32], [1], [29],
    [*Total*], [*242*], [*141*], [*18*], [*83*],
    table.hline(stroke: 1pt + brand),
  ),
  caption: [Visual review of the 242 candidates that passed the size and shape thresholds, by source, rated on NAIP imagery from May 2022. The catalog excludes candidates rated "not pond."],
) <tbl-review>

The study deliverables document ponds in formats accessible to a wide audience: a PDF pond catalog, an interactive web map, and GIS files. @fig-san-mateo-county, @fig-santa-cruz-county, and @fig-catalog-cards are excerpts from the pond catalog.

#block(breakable: false)[
  *San Mateo County farm ponds*
#figure(
  image("figures/index_san_mateo.jpg", width: 60%),
  caption: [San Mateo County farm ponds. Numbers are pond catalog page numbers; colors group ponds by page.],
) <fig-san-mateo-county>
]

#block(breakable: false)[
  *Santa Cruz County farm ponds*
#figure(
  image("figures/index_santa_cruz.jpg", width: 70%),
  caption: [Santa Cruz County farm ponds. Numbers are pond catalog page numbers; colors group ponds by page.],
) <fig-santa-cruz-county>
]

#figure(
  image("figures/catalog_cards.png", width: 100%),
  caption: [Excerpt from the PDF pond catalog, with overview map and pond cards.],
) <fig-catalog-cards>

== Existing maps are outdated, incomplete, and hard to search

The NWI dataset maps ponds from aerial imagery flown in 1985 and 1993. A visual review of 2022 aerial imagery rated 54 of the 89 NWI-only candidates as not ponds.

OmniWaterMask @wright2025 labeled water pixels in the same 2022 NAIP imagery.  Filtering kept only results of plausible pond size and shape, and a visual review confirmed which pond candidates held water. Of the ponds identified through remote sensing data and confirmed by visual review, 20 were not included in NWI or in Overture Maps, the open map dataset that OmniWaterMask uses as a reference. @fig-sources shows pond candidates by source.

Even where the existing maps show a pond, neither NWI nor Overture Maps make it easy to select ponds by size, road access, or stream connection.

#figure(
  image("figures/map_pond_sources.png", width: 100%),
  caption: [Pond candidates by source, before visual review: found by both NWI and OmniWaterMask (blue), NWI only (pink), and OmniWaterMask only (orange, 300 m² or more).],
) <fig-sources>


== Automated water detection is noisy

The OmniWaterMask paper reports accuracy above 90 percent @wright2025, and includes test data using California NAIP imagery. However, the OmniWaterMask results for this study area were extremely noisy: it detected more than 25,000 water areas. A visual check showed that most small areas were likely tree shadows (@fig-specks). Filtering to a minimum area of 300 m², as supported by the farm pond literature review, reduced the pond candidates to a tractable number for further review.

#figure(
  image("figures/map_specks_detail.png", width: 100%),
  caption: [Many small patches labeled as water by OmniWaterMask are more likely tree shadows. Source: NAIP 2022 imagery.],
) <fig-specks>


== Metrics are useful, but not definitive

OmniWaterMask detects all kinds of water, including streams, ditches, and flooded fields. To find pond-shaped water areas, this study calculated two measures of pond-like shape, and kept only those with compact shapes. Even conservative shape thresholds were not perfect: a visual review rated five candidates as ponds that were excluded by metric review.

*Share left after opening* (measures how much of a water area remains after the analysis shrinks and then regrows it. The analysis shrinks each outline 5 m inward, which erases any part narrower than 10 m. Then it grows the remaining geometry back out 5 m. A compact pond keeps most of its area, but a stream or irrigation ditch narrower than 10 m disappears entirely. A threshold of 60 percent kept all NWI mapped ponds, and dropped narrow or linear OmniWaterMask candidates @fig-share.

*Elongation* measures how stretched out a water area is. The analysis fits the smallest rectangle that encloses each pond candidate outline, and divides the rectangle's length by its width. A round or square pond scores close to 1, while a stretch of creek scores much higher. The rectangle also smooths over the stair-step edges of the 0.6 m imagery pixels. A threshold of 4 kept 184 of 187 NWI-mapped ponds and 208 of 232 OmniWaterMask candidates @fig-elongation.

#grid(
  columns: 2,
  gutter: 1em,
  [#figure(
    image("figures/metric_strip_share_after_opening.png", width: 100%),
    caption: [Share of each candidate's area left after a 5 m opening, for NWI ponds and OmniWaterMask areas of 300 m² or more. The dashed line marks the 60% threshold.],
  ) <fig-share>],
  [#figure(
    image("figures/metric_strip_elongation.png", width: 100%),
    caption: [Elongation (length over width of the smallest enclosing rectangle) for each pond candidate, log scale. The dashed line marks the threshold of 4.],
  ) <fig-elongation>],
)

The Normalized Difference Water Index (NDWI) is delineates open water features in remotely sensed digital imagery. According to #cite(<mcfeeters1996>, form: "prose"), water features have positive values, while soil and vegetation features have zero or negative values. In this study, the NDWI values calculated from NAIP imagery were too noisy to be useful as a threshold: 64 percent of NWI ponds and 19 percent of OmniWaterMask areas had NDWI values below 0 (@tbl-ndwi, @fig-ndwi). 

#grid(
  columns: 2,
  gutter: 1em,
  [#figure(
    image("figures/metric_strip_mean_ndwi.png", width: 100%),
    caption: [Mean NDWI @mcfeeters1996, for NWI ponds and OmniWaterMask areas (≥ 300 m²). The dashed line at 0 marks the usual boundary between water and land.],
  ) <fig-ndwi>],
  [#figure(
    table(
      columns: 4,
      align: (left, right, right, right),
      table.header[Source][Water \ (≥ 0)][Land \ (< 0)][Total],
      [NWI], [68 \ 36%], [119 \ 64%], [187],
      [OmniWaterMask], [187 \ 81%], [45 \ 19%], [232],
      [*Total*], [*255*], [*164*], [*419*],
      table.hline(stroke: 1pt + brand),
    ),
    caption: [Mean NDWI of NWI ponds and OmniWaterMask areas of 300 m² or more, before the shape thresholds and visual review. A pond found by both sources counts once in each row.],
  ) <tbl-ndwi>],
)

== Satellite imagery is useful only for larger ponds

Comparing images from the rainy season to the dry season could help classify ponds as seasonal (water only in the rainy season) or perennial (water throughout the year). However, Sentinel-2's 10 m pixels are too coarse to resolve small farm ponds (@fig-pixels). Even in rainy season imagery, Sentinel-2 found no water in many ponds. It detected water in only 1 of 118 candidates under 1,000 m² (@fig-sentinel-area). Detection was more reliable for ponds over 3,000 m², with water detected in 30 of 41 candidates. To avoid misleading readers with a "no water detected" determination, the pond catalog does not include a seasonal/perennial classification based on Sentinel-2 imagery.

#grid(
  columns: (3fr, 2fr),
  gutter: 1em,
  [#figure(
    image("figures/sentinel_detection_by_size.png", width: 100%),
    caption: [Sentinel-2 water detection by pond candidate area, using rainy season (3/24/2026) and dry season (10/15/2026) imagery. Sentinel-2's 10 m pixels cannot reliably resolve ponds under 1,000 m².],
  ) <fig-sentinel-area>],
  [#figure(
    image("figures/map_sentinel_pixels_2000.png", width: 100%),
    caption: [Sentinel-2 detail view of a 2,045 m² pond (yellow outline). Rainy-season water (cyan) covers only a few 10 m pixels inside the pond; most pixels mix water and land.],
  ) <fig-pixels>],
)

== Many ponds are accessible by road

Developing an aquaculture operation requires easy access to ponds, to bring in equipment, monitor the growing conditions, and harvest the fish. Of the confirmed farm ponds, 79 are within 50 m of a road (@tbl-roads). Road access is a useful prioritization metric when deciding which ponds to evaluate for aquaculture.
 
#figure(
  table(
    columns: (1.6fr, 1fr, 1fr),
    align: (left, right, right),
    table.header[Nearest road type][Ponds][Within 50 m],
    [Farm track], [65], [41],
    [Local road], [62], [31],
    [Major road], [6], [3],
    [Highway], [8], [4],
    [*All ponds*], [*141*], [*79*],
    table.hline(stroke: 1pt + brand),
  ),
  caption: [Road access for the 141 ponds confirmed by visual review: the type of each pond's nearest mapped road, and the number of ponds within 50 m of it. Source: Overture Maps transportation theme, release 2026-10-21.0.],
) <tbl-roads>
 
== About half of ponds connect to a mapped stream

Imagery cannot reliably determine whether a well, spring, stream, or runoff feeds a pond. The NWI dataset codes information about each pond's water regime, including whether it is permanently or seasonally flooded, and impounded or excavated. NHD flowlines trace the paths that water follows, which indicates whether a pond is fed by a stream. The pond catalog labels a pond "on stream" if it is within 12.2 m of an NHD flowline, matching the positional accuracy of NHD at 1:24,000 scale. About half of the ponds (71 of 141) sit on a mapped stream, and likely collect runoff or stream flow. NWI codes 55 of these 71 ponds as impounded. A site visit or conversation with the landowner can confirm specific water sources for each pond.

// ---------------------------------------------------------------------------
// 5. Recommendations
// ---------------------------------------------------------------------------

= Recommendations

// Specific, prioritized, actionable, and tied to findings. Include options,
// tradeoffs, and next steps (monitoring plans, targeted field verification,
// areas for further study) where appropriate.
// 
== Review larger ponds to plan outreach

UC Davis guidance @conte2000 defines a size range of 0.25 to under 5 surface acres (1,012 to 20,234 m²) for small ponds. This study uses a minimum size of 1,000 m² to prioritize ponds for outreach. Nearby road access is important for visits, stocking, monitoring, and harvests. In the pond catalog, 54 confirmed ponds cover at least a quarter acre and are within 50 m of a road; @tbl-priority lists them by catalog page. Review pond photos and details in the #link("https://github.com/kielni/coastal-ca-farm-ponds/blob/main/docs/pond_catalog.pdf")[pond catalog] to plan outreach with partners and landowners.

#figure(
  kind: table,
  {
    // Gray for ponds outside the criteria; priority ponds in bold black.
    set text(fill: luma(150))
    show strong: set text(fill: black)
    show table.cell.where(y: 0): set text(fill: black, weight: "bold")
    show table.cell.where(x: 0): set text(fill: black)
    // Rows (pages) where half or more of the ponds are priority ponds.
    let dense-rows = (2, 6, 12, 13, 15, 18)
    table(
      columns: (auto,) + (1fr,) * 8,
      align: (left,) + (center,) * 8,
      // Thin rules between rows, to follow a row across the page.
      stroke: (x, y) => if y > 0 { (bottom: 0.5pt + luma(210)) },
      fill: (x, y) => if dense-rows.contains(y) { brand.lighten(80%) },
      table.header([Page], table.cell(colspan: 8)[Pond catalog number]),
      table.hline(stroke: 0.5pt + brand),
      [4], [1], [2], [3], [4], [5], [6], [7], [12],
      [5], [*8*], [*9*], [10], [*11*], [*13*], [15], [*18*], [19],
      [6], [14], [16], [17], [20], [*25*], [27], [28], [31],
      [7], [21], [*22*], [*23*], [*24*], [26], [29], [33], [37],
      [8], [30], [35], [38], [41], [*43*], [44], [*47*], [*48*],
      [9], [32], [*34*], [36], [49], [*53*], [55], [*57*], [*60*],
      [10], [*39*], [42], [46], [*50*], [51], [52], [54], [*58*],
      [11], [40], [45], [56], [*61*], [67], [*68*], [69], [*71*],
      [12], [*59*], [62], [63], [64], [65], [66], [*70*], [73],
      [13], [72], [80], [*81*], [82], [*83*], [84], [*85*], [86],
      [14], [74], [*75*], [76], [77], [*78*], [89], [91], [92],
      [15], [*79*], [99], [100], [*102*], [*103*], [107], [*108*], [110],
      [16], [*87*], [88], [*90*], [93], [*94*], [*95*], [*97*], [98],
      [17], [96], [101], [104], [105], [106], [109], [112], [*118*],
      [18], [111], [113], [*114*], [*115*], [*116*], [117], [*122*], [125],
      [19], [119], [120], [121], [124], [*126*], [127], [128], [129],
      [20], [123], [*136*], [*137*], [138], [139], [140], [142], [*146*],
      [21], [*130*], [*131*], [132], [133], [*134*], [135], [141], [*145*],
      [22], [143], [144], [147], [148], [149], [*150*], [151], [*152*],
      [23], [153], [154], [155], [156], [157], [158], [*159*], [],
      table.hline(stroke: 1pt + brand),
    )
  },
  caption: [Priority ponds by pond catalog page; each page shows eight nearby ponds. Bold numbers mark priority ponds: at least 0.25 acres (1,012 m²), within 50 m of a road, and visually confirmed with 2022 imagery. Blue rows highlight pages where half or more of the ponds meet these criteria.],
) <tbl-priority>

== Share pond catalog and web map

Share the pond catalog PDF, web map, or GIS files with partners, local agencies, and land managers. These people may be familiar with some or all of the ponds, and can suggest additional criteria for prioritizing ponds for aquaculture projects.

== Next steps

Water quality is key to successfully raising rainbow trout @personleruyet2008, but is not measurable with imagery. Schedule site visits with interested landowners to record depth, summer water temperature, and dissolved oxygen. During a visit, gather information about the pond's water source and current uses. Where summer temperatures are too warm for trout, warm-water species on the state's approved list may be good candidates for aquaculture @cdfg2011. 

// ---------------------------------------------------------------------------
// 6. Limitations and Risks
// ---------------------------------------------------------------------------


= Limitations and Risks

// State plainly what the analysis cannot support, where uncertainty is
// highest, and how that should affect the client's use of the results.
*Imagery is from two days in 2022.* Both the automated water detection and visual review use imagery flown May 18 and May 19, 2022. Some ponds that hold water in May may be dry by October, but Sentinel-2 imagery resolution is too coarse to reliably classify small ponds as seasonal or perennial.

*Catalog may miss ponds.* The analysis includes only ponds in the NWI dataset or detected by OmniWaterMask from May 2022 imagery. It also limits results to farm or grazing land as defined by the 2022 FMMP categories. The catalog is a starting point for outreach, not a complete list.

*Sources may not be fully independent.* OmniWaterMask uses existing map data from OpenStreetMap as one of its inputs @wright2025. OpenStreetMap contributors may have used existing datasets, including NWI.

*Aquaculture suitability was not measured.* The presence of a pond in the catalog does not mean it is suitable for aquaculture. The catalog does cover who owns the land, if they are interested in aquaculture, or whether they have  the permits.

// ---------------------------------------------------------------------------
// References 
// ---------------------------------------------------------------------------

#pagebreak()
#references()

// ---------------------------------------------------------------------------
// 7. Technical Appendix (not counted toward length)
// ---------------------------------------------------------------------------

#pagebreak()
// Single-spaced: the appendix is for a technical reviewer and doesn't count
// toward length.
#set par(leading: 0.65em, spacing: 1.1em)

= Technical Appendix

// For a technical reviewer: full workflow, processing parameters, accuracy
// assessment, and how R and ArcGIS Pro were used. R code is submitted as a
// separate document.

== Workflow

The pipeline consists of R version 4.6 @rcore2026 functions, documented and run via the `targets` package @landau2021. A `_targets.R` file describes each step. The `targets` package keeps track of dependencies and re-runs only steps whose code or inputs changed. Run `make analysis` to execute the full pipeline, including downloading files, filtering data, and building artifacts. Each section below outlines workflow steps, followed by a list of targets and descriptions.

=== Study area definition

The study area starts as a bounding box from Half Moon Bay in the north to Santa Cruz in the south. The pipeline downloads county boundaries and watershed boundaries to define the coastal zone, then limits the analysis to farm and grazing land. 

  - `study_area_file` loads the study area bounding box
  - `study_bbox` reads the bounding box from the study area file
  - `counties_file` downloads borders for San Mateo and Santa Cruz counties from the U.S. Census Bureau @census2023counties and @walker2026tigris
  - `watersheds_file` downloads Watershed Boundary Dataset watersheds in the study area from the USGS WBD map service
  - `fmmp_file` downloads Important Farmland polygons in the study area from the California Department of Conservation, Farmland Mapping and Monitoring Program (FMMP) service
  - `coastal_file` builds the coastal zone: Pacific-draining watersheds within the study counties, from Half Moon Bay to Santa Cruz
  - `farmland_file` filters FMMP farm and grazing land to the coastal zone
  - `farmland_geojson_file` writes FMMP farm and grazing land as GeoJSON for the web map

=== Aerial and satellite imagery

High resolution imagery comes from two sources. The NAIP dataset provides high-resolution (0.6 m) imagery, flown every two years. The most recent data is from May 2022. After several failed attempts to download large imagery files from the Amsterdam-based Microsoft Planetary Computer, the pipeline downloads from a Requester Pays AWS Open Data bucket. The download costs about \$1.80. Sentinel-2 satellite imagery is much lower resolution (10 m), but available during both the rainy season (March 2026) and dry season (October 2026).

  - `naip_tiles_file` queries the Planetary Computer STAC API for NAIP 2022 tiles that cover farm and grazing land
  - `naip_image_files` downloads the NAIP tiles from the Requester Pays AWS Open Data bucket `naip-analytic` in us-west-2.
  - `naip_vrt_file` builds a mosaic (VRT) over the NAIP tiles
  - `sentinel_files` downloads Sentinel-2 scenes for rainy and dry seasons

=== Mapped ponds

Two existing datasets, NWI and Overture Maps, serve as references for mapped ponds. 

  - `wetlands_file` downloads NWI wetlands in the study area from the U.S. Fish and Wildlife Service National Wetlands Inventory Wetlands map service
  - `nwi_projects_file` downloads NWI mapping project areas, including the imagery year, from the NWI Data_Source map service
  - `farm_wetlands_file` filters NWI ponds and lakes to only those on farm and grazing land
  - `farm_overture_water_file` downloads Overture Maps water polygons on farm and grazing land, of 300 m² or more

=== Analysis: OmniWaterMask on NAIP imagery

OmniWaterMask 0.7.0b1 @wright2025,  a Python package for high accuracy water segmentation, finds water in both NAIP and Sentinel-2 imagery. R runs it via `processx::run`, as recommended by the `targets` documentation.

  - `owm_runner` tracks the Python script that runs OmniWaterMask
  - `owm_files` runs OmniWaterMask on the NAIP tiles and writes one water mask per tile
  - `owm_vrt_file` builds a mosaic over the water masks
  - `farm_owm_file` builds polygons from the water masks, filtered to farm and grazing land
  - `sentinel_owm_files` runs OmniWaterMask on the Sentinel-2 scenes
  - `sentinel_water_files` builds polygons from the water masks, filtered to farm and grazing land

=== Analysis: farm pond candidates

Based on review of farm pond literature, a size filter limits OmniWaterMask outputs to a minimum area of 300 m². R functions calculate Normalized Difference Water Index (NDWI), elongation, and share after morphological opening.

  - `farm_wetlands_min_area_file` filters NWI ponds to minimum area of 300 m²
  - `nwi_metrics_file` measures elongation, share left after opening, mean NDWI, and mean NIR for each NWI pond
  - `farm_owm_min_area_file` filters OmniWaterMask water areas to minimum area of 300 m²
  - `owm_metrics_file` measures elongation, share left after opening, mean NDWI and mean NIR for each OmniWaterMask water area
  - `merged_pond_candidates` merges NWI and OmniWaterMask ponds into pond candidates, with sources and metrics
  - `metric_chart_files` charts the metrics by source and pond candidate area by source
  - `filtered_ponds_file` keeps pond candidates that pass the elongation and share left after opening thresholds

=== Analysis: OmniWaterMask on Sentinel-2 imagery

Sentinel-2 imagery is available for both rainy and dry season timeframes. The pipeline runs OmniWaterMask on the tiles for different seasons, and attempts to characterize the ponds as seasonal (water only during the rainy season) or perennial (water during both seasons).

  - `sentinel_ndwi_files` measures NDWI for each pond, and classifies it as perennial or seasonal
  - `sentinel_report_files` writes the Sentinel-2 tables and charts

=== Visual review and accuracy assessment

A custom Shiny app showed each pond candidate's NAIP images and metrics for a visual rating of pond, not pond, or unclear (@tbl-review-app). GRASS `r.kappa` in QGIS then compared the ratings with the automated screen to inform the accuracy assessment.

#figure(
  image("figures/review_app.png", width: 100%),
  caption: [Shiny review app: NAIP detail and context images, metrics, and rating buttons for one pond candidate.],
) <tbl-review-app>

  - `review_files` writes NAIP images and metrics of pond candidates for visual review
  - `ratings_file` tracks the visual review ratings
  - `review_summary_file` counts review ratings by source and threshold result
  - `visual_ponds_file` lists pond candidates that visual review rated pond but the shape thresholds rejected
  - `accuracy_raster_files` writes classified (shape thresholds) and reference (ratings) rasters for use by GRASS `r.kappa` in QGIS
  - `owm_vs_mapped_file` counts OmniWaterMask ponds that Overture Maps and NWI already map
  - In QGIS (not a target), run GRASS `r.kappa` to compare candidate ponds with results of visual review (pond/not pond). Report error matrix, overall accuracy, commission and omission, and Cohen's kappa.

=== Farm pond catalog

Finally, the pipeline builds a catalog of farm ponds that meet shape thresholds and rated "pond" or "unclear" via visual review. A PDF includes overview maps and pond cards with metadata and annotated aerial imagery. A GeoJSON file drives an interactive web map, and a GeoPackage file is available for desktop GIS applications.

  - `nwi_metadata` adds the NWI classification and image year to each filtered pond
  - `roads_file` downloads Overture Maps road segments from Overture Maps Foundation
  - `road_distance_file` measures the distance from each pond to the nearest road
  - `nhd_flowlines_file` downloads National Hydrography Dataset (NHD) flowlines from the USGS National Hydrography Dataset map service
  - `stream_distance_file` measures the distance from each filtered pond to the nearest flowline
  - `pond_catalog_files` writes the farm pond catalog: filtered ponds with NWI, road, and stream metadata, excluding ponds rated "not pond"
  - `catalog_template` tracks the catalog's Typst layout and bibliography
  - `catalog_pdf_files` writes the card data, card images, page maps, and overview maps
  - `catalog_pdf_file` compiles the catalog PDF


== Processing parameters

#figure(
  table(
    columns: (1.4fr, 0.9fr, 2.4fr),
    table.header[Parameter][Value][Basis],
    [Minimum pond area], [300 m²], [Typical small-scale aquaculture pond],
    [Opening radius], [5 m], [Removes features narrower than 10 m; exclude ditches, creeks, and similar water],
    [Minimum share after opening], [0.6], [Keeps 187 of 187 NWI areas],
    [Maximum elongation], [4], [Keeps 184 of 187 NWI areas],
    [Minimum share reviewed], [0.01], [Excludes candidates narrower than 10 m],
    [On-stream distance], [12.2 m], [NHD positional accuracy at 1:24,000],
    [Sentinel-2 water], [NDWI ≥ 0], [Published threshold @mcfeeters1996],
    [Coordinate system], [EPSG:26910], [NAD83 / UTM zone 10N, the NAIP tiles' native system],
    table.hline(stroke: 1pt + brand),
  ),
  caption: [Processing parameters, as set at the top of `_targets.R`.],
) <tbl-params>


== Accuracy assessment

The visual review rated 287 of 321 pond candidates as pond, not pond, or unclear. It excluded pond candidates with a share after opening metric of less than 1 percent (i.e. narrower 10 m at every point). This section scores the shape threshold screens against the visual review results.

GRASS `r.kappa` @grass2026 in QGIS 3.44.15 @qgis2026 calculates an error matrix and kappa coefficient for accuracy assessment of classification results. It takes two inputs, a  classified map layer and a reference map layer. For this assessment, an R function created the two rasters with one cell per pond candidate, ignoring pond area.  The classified layer indicates whether the shape thresholds kept or rejected a pond candidate. The reference layer indicates how the visual review classified each pond candidate.

#figure(
  table(
    columns: (1.6fr, 1fr, 1fr, 0.8fr),
    align: (left, right, right, right),
    table.header[][Rated pond][Rated not pond][Total],
    [Kept by shape thresholds], [141], [83], [224],
    [Rejected by shape thresholds], [5], [39], [44],
    [Total], [146], [122], [268],
    table.hline(stroke: 1pt + brand),
  ),
  caption: [Error matrix of the automated shape thresholds (rows) against the visual review (columns), from GRASS `r.kappa`. The matrix excludes 19 pond candidates rated "unclear.""],
) <tbl-matrix>

The shape threshold screens agreed with the visual review for 180 of 268 candidates (67%). The screen rarely dropped a real pond: it kept 141 of the 146 candidates that the review rated as ponds (omission error 3%).

The shape threshold screens allowed many non-ponds through: 83 of 224 candidates that passed the screens were visually not ponds (commission error 37%). The shape thresholds removed only 39 of the 122 non-ponds.

Cohen's kappa, which discounts the agreement expected by chance, is 0.30, a "fair" agreement @landis1977. The screen keeps most candidates, and more than half of candidates are ponds. Much of this agreement could occur by chance.

The false ponds came from single-source candidates: NWI-only candidates are 54 of the 83 and OmniWaterMask-only candidates are the remaining 29. No false ponds were present in both sources and passed the threshold screens.

The matrix scores the shape thresholds, not the pond catalog. The catalog excludes candidates rated as "not pond." The remaining uncertainty is in ponds not included in NWI or detected by OmniWaterMask.

== Use of R and QGIS

// Explain and justify which tasks were done in each program and why. Both
// must contribute substantively; one tool used only for a final map is not
// sufficient.

=== R

The R pipeline downloads and filters data, measures and merges pond candidate polygons, builds charts, and assembles the pond catalog. As part of the pipeline, R runs the Python package OmniWaterMask. The visual review to confirm ponds is a locally-run Shiny app. The `_targets.R` pipeline definition file @landau2021 documents each step along with its parameters.

R is the primary tool for this analysis because it offers several advantages over desktop software.

The R scripts are reproducible and verifiable. The code documents every pipeline step and parameter. A reviewer can inspect the code and re-run the same steps with the same parameters. 

The `targets` package tracks dependencies between steps, so that re-running the pipeline is efficient and reliable. It re-runs only affected steps after a change, saving time during development. For example, iterating on the chart layouts does not require re-downloading imagery or rerunning water detection. It also ensures every step runs when needed; manual tracking of a large pipeline could easily overlook steps. 

The pipeline is reusable, and will require only small changes and minimal rework to run with different parameters. The client asked about extending the study to other areas, including southern Santa Cruz county or other land use types. It will also be straightforward to update the pond catalog when new imagery becomes available. 

=== Desktop GIS (QGIS)

This study used QGIS to visually compare imagery, and run an accuracy assessment separate from the R code.

*Accuracy assessment* The GRASS `r.kappa` plugin provides an established calculation independent of the R code. 

  - Installed the GRASS plugin version 8.6.0dev. 
  - Ran `r.kappa` via Processing Toolbox → GRASS → `r.kappa`, with classification and reference .tif files created by R.
  - Collected error matrix, kappa with its variance, and per-class commission and omission from a text file.

*Visual inspection* QGIS makes it easy to pan, zoom, and switch between layers.  The initial OmniWaterMask results included more than 25,000 features. On initial inspection, it was difficult to definitively classify some areas as tree shadows or pond candidates. The analysis created a QGIS project with a single NAIP tile from 2016, 2018, 2020, and 2022 datasets, along with pond candidate outlines. Switching between years helped distinguish ponds from tree shadows, which vary with the angle of the sun. 

=== Python

OmniWaterMask @wright2025 is a Python package published on PyPi. The R pipeline ran the package via a wrapper script that provided the input files and band orders to the package entry point.

The analysis used the alidade package @nicholls2026alidade for exploratory mapping, final cartography, and to prepare  QGIS project files for visual inspection.