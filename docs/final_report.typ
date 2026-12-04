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

Professor Anne Kapuscinski recently worked with Cascade Ranch on a project that raised rainbow trout in a recirculating system in a barn. As a follow-on project, she would like to identify farm ponds in coastal San Mateo and Santa Cruz counties that might be suitable for rainbow trout aquaculture. However, information and maps on farm ponds is scattered across multiple datasets, often in specialized formats. Professor Kapuscinski needs information on farm ponds in a format she can use to plan outreach to potential partners.

This project combines data from several sources to produce a pond catalog accessible accessible to researchers, restoration partners, and landowners. Automated water detection on high-resolution aerial imagery finds candidate farm ponds across the study area. After filtering to remove noise, a visual review confirms pond candidates. The project adds supporting details about each pond, including its type from the federal wetland map, its distance to the nearest road, and its connection to mapped streams. A PDF catalog, an interactive web map, and GIS files make the results broadly usable by a wide audience.

#callout(title: "Key findings")[
  - Identified *141 ponds* on farm or grazing land in the study area. 
  - Existing maps are split and incomplete, and require GIS software to use; *21 ponds* do not appear on existing maps (National Wetlands Inventory, OpenStreetMap).
  - Road access is good: *100 ponds are within 100m of a road.*
  - About half of the ponds sit on a mapped stream, mostly dams across seasonal drainages.
]

#callout(title: "Top recommendations")[
  + Start outreach for areas with ponds of at least 0.25 acres (1,012 m²) @conte2000; visit to collect data on depth and suitable not available from imagery.
  + Share the catalog with partners, agencies and land managers, in the format each needs: PDF, web map or GIS files
]

#pagebreak()

// ---------------------------------------------------------------------------
// 2. Client Context and Project Objectives
// ---------------------------------------------------------------------------

= Client Context and Project Objectives

// Describe the client, the decision or problem they face, and the specific
// questions the analysis answers.

Professor Anne Kapuscinski directs the Coastal Science and Policy Program and is a professor of Environmental Studies at University of California, Santa Cruz. She integrates ecological, social and economic domains to address sustainability challenges. Her current research looks for ways to close resource loops that help with climate change mitigation and adaptation, including integrated agriculture-aquaculture and food-energy systems on dairy farms.  @kapuscinski_linkedin

As a follow-on to her work integrating aquaculture with native-plant restoration at Cascade Ranch, Professor Kapuscinski is considering whether local farm ponds could support rainbow trout. She wants to plan outreach to lanowners and field measurements, but is unaware of existing maps that  describe farm ponds. 

She requested an inventory that locates ponds and estimates their surface area. She proposed a study area is the west side of the Santa Cruz Mountains, roughly from south of Half Moon Bay to Santa Cruz. Professor Kapuscinski isn't a GIS specialist, so she needs pond data in a format she can open and use without GIS software.

This analysis answers three questions:

+ Where are farm ponds that may be suitable for small-scale aquaculture?
+ Which ponds take surface water from streams, and which can people reach by road?
+ Which ponds are the best first candidates for outreach?

== Scope of Work

// Define the scope of work and the project's boundaries.

The study area covers farm and grazing land in the Pacific-draining watersheds from Half Moon Bay south to Santa Cruz. Land use designation comes from the California Farmland Mapping and Monitoring Program (FMMP) dataset. Professor Kapuscinski confirmed that grazing land is in scope, since ranchers often keep stock ponds for cattle. The analysis includes ponds of at least 300 m², and uses aerial and satellite imagery from May 2022, March 2026, and October 2026.

The project deliverables include this report, as well as
  - a #link("https://github.com/kielni/coastal-ca-farm-ponds/blob/main/docs/pond_catalog.pdf")[PDF pond catalog] with photos and metrics
  - a #link("https://github.com/kielni/coastal-ca-farm-ponds/blob/main/docs/farm_pond_catalog.gpkg")[GeoPackage (.gpkg) dataset] for use with GIS software
  - an #link("TODO:web map URL")[interactive web map]
  
The R and Python source code is available from https://github.com/kielni/coastal-ca-farm-ponds

// ---------------------------------------------------------------------------
// 3. Data and Approach
// ---------------------------------------------------------------------------

= Data and Approach

// Plain language: why this imagery and approach suit the client's needs.

== Study Area

// The analysis must be spatially and temporally defined.

#todo[Location, extent, and time frame.]

== Farm Ponds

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

The pipeline consists of R (version 4.6, @rcore2026) functions, documented and run via {targets} @landau2021. A #link("https://github.com/kielni/coastal-ca-farm-ponds/blob/main/_targets.R")[`_targets.R`] file describes each step. The {targets} package keeps track of dependencies and re-runs only steps whose code or inputs changed. Run `make analysis` to execute the full pipeline, including downloading files, filtering data, and building artifacts.

==== Study area definition

The study area starts as a bounding box from Half Moon Bay in the north to Santa Cruz i n the south. The pipeline downloads county boundaries and watershed boundaries to define the coastal zone, then limits the analysis to farm and grazing land. 

  - `study_area_file` loads the study area bounding box
  - `study_bbox` reads the bounding box from the study area file
  - `counties_file` downloads borders for San Mateo and Santa Cruz counties from the US Census Bureau
  - `watersheds_file` downloads Watershed Boundary Dataset watersheds in the study area from the USGS WBD map service
  - `fmmp_file` downloads Important Farmland polygons in the study area from the California Department of Conservation, Farmland Mapping and Monitoring Program (FMMP) service
  - `coastal_file` builds the coastal zone: Pacific-draining watersheds within the study counties, from Half Moon Bay to Santa Cruz
  - `farmland_file` filters FMMP farm and grazing land to the coastal zone

==== Satellite imagery

High resolution satellite imagery comes from two sources. The National Agriculture Imagery Program (NAIP) provides high-resolution (0.6m) imagery, flown every two years. The most recent data is from May 2022. After several failed attempts to download the large imagery files from the Amsterdam-based Microsoft Planetary Computer, the pipeline now downloads this data from a Requester Pays AWS Open Data bucket. The download costs about \$1.80. Sentinel-2 is much lower resolution (10m), but available during both the rainy season (March 2026) and dry season (October 2026).

  - `naip_tiles_file` queries the Planetary Computer STAC API for National Agriculture Imagery Program (NAIP) 2022 tiles that cover farm and grazing land
  - `naip_image_files` downloads the NAIP tiles from the AWS Open Data bucket `naip-analytic` in us-west-2. This bucket is Requester Pays; the download costs about \$1.80.
  - `naip_vrt_file` builds a mosaic (VRT) over the NAIP tiles
  - `sentinel_files` downloads Sentinel-2 scenes for rainy and dry seasons

=== Mapped ponds

Two existing datasets, the National Wetlands Inventory (NWI) and Overture Maps, serve as references for mapped ponds. 

  - `wetlands_file` downloads National Wetlands Inventory (NWI) wetlands in the study area from the US Fish and Wildlife Service National Wetlands Inventory (NWI) Wetlands map service
  - `nwi_projects_file` downloads NWI mapping project areas, including the imagery year, from the NWI Data_Source map service
  - `farm_wetlands_file` filters NWI ponds and lakes to only those on on farm and grazing land
  - `farm_overture_water_file` downloads Overture Maps water polygons on farm and grazing land, of 300 m² or more

=== Analysis: OmniWaterMask on NAIP imagery

OmniWaterMask 0.7.0b1 (OWM) @wright2025,  a Python package for high accuracy water segmentation, finds water in both NAIP and Sentinel-2 imagery. R runs it via `processx::run`, as recommended by the {targets} documentation. The Sentinel 

  - `owm_runner` tracks the Python script that runs OmniWaterMask
  - `owm_files` runs OmniWaterMask on the NAIP tiles and writes one water mask per tile
  - `owm_vrt_file` builds a mosaic over the water masks
  - `farm_owm_file` builds polygons from the water masks, filtered to farm and grazing land
  - `sentinel_owm_files` runs OmniWaterMask on the Sentinel-2 scenes
  - `sentinel_water_files` builds polygons from the water masks, filtered to farm and grazing land

=== Analysis: farm pond candidates

Based on review of farm pond literature, a size filter limits OpenWaterMask outputs to a minimum area of 300 m². R functions calculate Normalized Difference Water Index (NDWI), elongation, and share after morphlogical opening.

  - `farm_wetlands_min_area_file` filters NWI ponds to minimum area of 300 m²
  - `nwi_metrics_file` measures elongation, share after opening, mean NDWI and mean NIR for each NWI pond
  - `farm_owm_min_area_file` filters OmniWaterMask water areas to minimum area of 300 m²
  - `owm_metrics_file` measures elongation, share after opening, mean NDWI and mean NIR for each OmniWaterMask water area
  - `merged_pond_candidates` merges NWI and OmniWaterMask ponds into pond candidates, with sources and metrics
  - `metric_chart_files` charts the metrics by source and pond candidate area by source
  - `filtered_ponds_file` keeps pond candidates that pass the elongation, NDWI and share after opening thresholds

=== Analysis: OmniWaterMask on Sentinel-2 imagery

Sentinel-2 imagery is available for both rainy and dry season timeframes. The pipeline runs OmniWaterMask on the tiles for different seasons, and attempts to characterize the ponds as seasonal (water only during the rainy season) or perennial (water during both seasons).

  - `sentinel_ndwi_files` measures NDWI for each pond, and classifies it as perennial or seasonal
  - `sentinel_report_files` writes the Sentinel-2 tables and charts

=== Visual review and accuracy assessment

A custom Shiny app showed each pond candidate's NAIP images and metrics for a visual rating of pond, not pond, or unclear. GRASS `r.kappa` in QGIS then compared the ratings with the automated screen to inform the accuracy assesment.

#figure(
  image("figures/review_app.png", width: 100%),
  caption: [Shiny review app: NAIP detail and context images, metrics and rating buttons for one pond candidate.],
) <fig-review-app>

  - `review_files` writes NAIP images and metrics of pond candidates for visual review
  - `ratings_file` tracks the visual review ratings
  - `review_summary_file` counts review ratings by source and threshold result
  - `visual_ponds_file` lists pond candidates that visual review rated pond but the thresholds rejected
  - `accuracy_raster_files` writes classified (thresholds) and reference (ratings) rasters for use by GRASS `r.kappa` in QGIS
  - `owm_vs_mapped_file` counts OmniWaterMask ponds that Overture Maps and NWI already map
  - In QGIS (not a target), run GRASS `r.kappa` to compare candidate ponds with results of visual review (pond/not pond). Report error matrix, overall accuracy, commission and omission, and Cohen's kappa.

=== Farm pond catalog

Finally, the pipeline builds a catalog of farm ponds meeting metric thresholds and confirmed by visual review. A PDF includes overview maps and pond cards with metadata and annotated satellite imagery. A GeoJSON file drives an interactive web map, and a GeoPackage file is available for desktop GIS applications.

  - `nwi_metadata` adds the NWI classification and image year to each filtered pond
  - `roads_file` downloads Overture Maps road segments from Overture Maps Foundation
  - `road_distance_file` measures the distance from each pond to the nearest road
  - `nhd_flowlines_file` downloads National Hydrography Dataset (NHD) flowlines from the USGS National Hydrography Dataset map service
  - `stream_distance_file` measures the distance from each filtered pond to the nearest flowline
  - `pond_catalog_files` writes the farm pond catalog: filtered ponds with NWI, road and stream metadata, without ponds rated "not pond"
  - `catalog_template` tracks the catalog's Typst layout and bibliography
  - `catalog_pdf_files` writes the card data, card images, page maps, and overview maps
  - `catalog_pdf_file` compiles the catalog PDF


== Processing Parameters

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


== Accuracy Assessment

#todo[Validation data, confusion matrix, overall accuracy, kappa, etc.]

== Use of R and QGIS

// Explain and justify which tasks were done in each program and why. Both
// must contribute substantively; one tool used only for a final map is not
// sufficient.

=== R

#todo[Tasks done in R and why. Reference the submitted R script(s).]

=== QGIS

// Be specific about the tools used.

#todo[Workflow in ArcGIS Pro, naming each geoprocessing tool used.]
