# Pipeline for the coastal California farm ponds analysis.
# Run from the repo root: `make analysis` (targets::tar_make()).

library(targets)

# Load sf before each target runs, so sf objects read back from the store
# keep their sf methods (subsetting `x[i, ]` drops the geometry otherwise).
tar_option_set(packages = "sf")
tar_source()

# Minimum pond area, in square meters (m²)
min_area <- 300

# Opening radius for share_after_opening, in meters: an opening removes
# every part narrower than twice the radius, so 5 m drops strips under 10 m
# wide and keeps any compact shape of min_area or more.
opening_radius <- 5

# Pond rule thresholds
max_elongation <- 4
# Not used for filtering, since it eliminates many NWI-mapped ponds
min_ndwi <- -1
# Compactness measure
min_share_after_opening <- 0.6
# Smallest share after opening to review
review_share_after_opening <- 0.01

# NHD positional accuracy at 1:24,000, in meters: 90% of well-defined
# features lie within 40 feet (National Map Accuracy Standards).
# https://www.usgs.gov/faqs/what-positional-accuracy-national-hydrography-dataset-nhd
max_stream_distance <- 12.2

# Sentinel-2 dates with 0% cloud for rainy (March) and dry (October) seasons
sentinel_dates <- c(rainy = "2026-03-24", dry = "2026-10-15")

list(
  # Study area
  tar_target(study_area_file, "config/study_area.yml", format = "file"),
  tar_target(study_bbox, read_study_bbox(study_area_file)),
  tar_target(
    counties_file,
    download_county_borders("data/raw/counties.gpkg"),
    format = "file"
  ),

  # Watershed Boundary Dataset, for coastal area
  tar_target(
    watersheds_file,
    download_watershed_boundaries("data/raw/watersheds.gpkg", study_bbox),
    format = "file"
  ),

  # Farmland Mapping and Monitoring Program, Important Farmland dataset,
  # for farm & grazing areas
  tar_target(
    fmmp_file,
    download_fmmp_farmland("data/raw/farmland.gpkg", study_bbox),
    format = "file"
  ),

  # Coastal zone: Pacific-draining watersheds within the counties, from
  # Half Moon Bay to Santa Cruz.
  tar_target(
    coastal_file,
    build_coastal_zone(
      "data/derived/coastal_zone.gpkg",
      study_area_file,
      watersheds_file,
      counties_file
    ),
    format = "file"
  ),

  # Filter farm and grazing land to the coastal area.
  tar_target(
    farmland_file,
    build_coastal_farmland(
      "data/derived/coastal_farmland.gpkg",
      fmmp_file,
      coastal_file
    ),
    format = "file"
  ),

  # Farm and grazing land for the web map (web_map/).
  tar_target(
    farmland_geojson_file,
    write_farmland_geojson(
      "data/derived/coastal_farmland.geojson",
      farmland_file
    ),
    format = "file"
  ),

  # NAIP 2022 imagery dataset, for farm and grazing land areas.
  # This download costs money: it downloads from a requester-pays AWS bucket.
  # It requires AWS credentials that the paws package can use.
  # It downloads 45 tiles, about 19.9 GB and $1.80; it takes about 35
  # minutes.
  # It reruns only when the tile list changes, and skips tiles already downloaded.
  tar_target(
    naip_tiles_file,
    download_naip_tile_list(
      "data/raw/naip_tiles.gpkg",
      study_bbox,
      farmland_file
    ),
    format = "file"
  ),
  tar_target(
    naip_image_files,
    download_naip_tiles(naip_tiles_file, "data/raw/naip"),
    format = "file"
  ),
  tar_target(
    naip_vrt_file,
    build_naip_vrt("data/raw/naip/naip_2022.vrt", naip_image_files),
    format = "file"
  ),

  # Overture Maps roads, including farm and fire roads, for road access
  tar_target(
    roads_file,
    download_overture_roads("data/raw/roads.gpkg", study_bbox),
    format = "file"
  ),
  # Overture Maps water (from OpenStreetMap) on farm and grazing land, of
  # min_area or more
  tar_target(
    farm_overture_water_file,
    download_farm_overture_water(
      "data/derived/farm_overture_water_300.gpkg",
      study_bbox,
      coastal_file,
      farmland_file,
      min_area
    ),
    format = "file"
  ),

  # National Wetlands Inventory dataset, for mapped ponds
  tar_target(
    wetlands_file,
    download_nwi_dataset("data/raw/wetlands.gpkg", study_bbox),
    format = "file"
  ),
  # NWI mapping project areas, with the year of imagery
  tar_target(
    nwi_projects_file,
    download_nwi_projects("data/raw/nwi_projects.gpkg", study_bbox),
    format = "file"
  ),
  tar_target(
    farm_wetlands_file,
    build_farm_wetlands(
      "data/derived/farm_wetlands.gpkg",
      wetlands_file,
      coastal_file,
      farmland_file
    ),
    format = "file"
  ),

  # Run OmniWaterMask with Python to create masks; skip if already exists.
  # Requires uv (https://docs.astral.sh/uv/), to create Python environment.
  # Runtime about 40 minutes on an Apple M4 MacBook Air with 24GB of memory,
  # using the GPU (MPS).
  tar_target(owm_runner, "tools/owm.py", format = "file"),
  tar_target(
    owm_files,
    build_water_masks(owm_runner, "data/derived/water_mask", naip_image_files),
    format = "file"
  ),
  tar_target(
    owm_vrt_file,
    build_water_mask_vrt(
      "data/derived/water_mask/water_mask_2022.vrt",
      owm_files
    ),
    format = "file"
  ),
  tar_target(
    farm_owm_file,
    build_farm_owm("data/derived/farm_owm.gpkg", owm_files, farmland_file),
    format = "file"
  ),

  # Reduce noise
  # Filter to plausible size for aquaculture, based on literature review
  tar_target(
    farm_wetlands_min_area_file,
    filter_farm_wetlands(
      "data/derived/farm_wetlands_300.gpkg",
      farm_wetlands_file,
      min_area
    ),
    format = "file"
  ),
  tar_target(
    farm_owm_min_area_file,
    filter_farm_owm("data/derived/farm_owm_300.gpkg", farm_owm_file, min_area),
    format = "file"
  ),

  # Metrics per source: elongation, share after opening, mean NDWI, and mean NIR.
  tar_target(
    nwi_metrics_file,
    write_metrics(
      "data/derived/nwi_metrics.csv",
      farm_wetlands_min_area_file,
      naip_vrt_file,
      opening_radius
    ),
    format = "file"
  ),
  tar_target(
    owm_metrics_file,
    write_metrics(
      "data/derived/owm_metrics.csv",
      farm_owm_min_area_file,
      naip_vrt_file,
      opening_radius
    ),
    format = "file"
  ),

  # NWI and OWM ponds merged into pond candidates, with source and metrics
  tar_target(
    merged_pond_candidates,
    build_pond_candidates(
      "data/derived/pond_candidates_all.gpkg",
      farm_wetlands_min_area_file,
      farm_owm_min_area_file,
      nwi_metrics_file,
      owm_metrics_file
    ),
    format = "file"
  ),

  # Chart metrics by source, and pond candidate area by source
  tar_target(
    metric_chart_files,
    write_charts(
      nwi_metrics_file,
      owm_metrics_file,
      merged_pond_candidates,
      max_elongation,
      min_ndwi,
      min_share_after_opening,
      opening_radius
    ),
    format = "file"
  ),

  tar_target(
    filtered_ponds_file,
    filter_pond_candidates(
      "data/derived/pond_metrics.gpkg",
      merged_pond_candidates,
      max_elongation = max_elongation,
      min_ndwi = min_ndwi,
      min_share_after_opening = min_share_after_opening
    ),
    format = "file"
  ),

  # Sentinel-2 dataset, rainy and dry season views
  tar_target(
    sentinel_files,
    download_sentinel_scenes(filtered_ponds_file, sentinel_dates),
    format = "file"
  ),
  # OmniWaterMask on the Sentinel-2 scenes
  tar_target(
    sentinel_owm_files,
    build_water_masks(
      owm_runner,
      "data/derived/sentinel_water_mask",
      stringr::str_subset(sentinel_files, "_rgbn\\.tif$")
    ),
    format = "file"
  ),
  # Each season's water areas on farm and grazing land
  tar_target(
    sentinel_water_files,
    build_sentinel_water(sentinel_owm_files, farmland_file, min_area),
    format = "file"
  ),
  # NDWI, and classification (perennial or seasonal)
  tar_target(
    sentinel_ndwi_files,
    write_sentinel_ndwi_files(
      filtered_ponds_file,
      sentinel_water_files,
      sentinel_files,
      sentinel_dates
    ),
    format = "file"
  ),
  # Sentinel-2 tables and charts
  tar_target(
    sentinel_report_files,
    write_sentinel_report(
      sentinel_ndwi_files,
      filtered_ponds_file,
      sentinel_water_files,
      sentinel_dates
    ),
    format = "file"
  ),

  # NWI classification and image year
  tar_target(
    nwi_metadata,
    write_nwi_metadata(
      "data/derived/nwi_metadata.csv",
      filtered_ponds_file,
      farm_wetlands_file,
      nwi_projects_file
    ),
    format = "file"
  ),

  # Distance from each filtered pond to the nearest mapped road
  tar_target(
    road_distance_file,
    write_road_distance(
      "data/derived/pond_road_distance.csv",
      filtered_ponds_file,
      roads_file
    ),
    format = "file"
  ),

  # National Hydrography Dataset flowlines, for ponds on or next to a stream
  tar_target(
    nhd_flowlines_file,
    download_nhd_flowlines("data/raw/nhd_flowlines.gpkg", study_bbox),
    format = "file"
  ),
  # Distance from each filtered pond to the nearest flowline
  tar_target(
    stream_distance_file,
    write_stream_distance(
      "data/derived/pond_stream_distance.csv",
      filtered_ponds_file,
      nhd_flowlines_file,
      max_stream_distance
    ),
    format = "file"
  ),

  # Visual review: pond candidates, kept and rejected by the thresholds, with
  # NAIP imagery
  tar_target(
    review_files,
    write_review_files(
      "data/derived/review",
      merged_pond_candidates,
      filtered_ponds_file,
      naip_vrt_file,
      review_share_after_opening
    ),
    format = "file"
  ),
  # Ratings created by review
  tar_target(ratings_file, "data/pond_ratings.csv", format = "file"),
  tar_target(
    review_summary_file,
    write_review_summary(
      "data/derived/review_summary.csv",
      stringr::str_subset(review_files, "\\.gpkg$"),
      ratings_file
    ),
    format = "file"
  ),
  # Review candidates rated pond that the thresholds rejected
  tar_target(
    visual_ponds_file,
    write_visual_ponds(
      "data/derived/visual_ponds.csv",
      stringr::str_subset(review_files, "\\.gpkg$"),
      ratings_file,
      max_elongation = max_elongation,
      min_ndwi = min_ndwi,
      min_share_after_opening = min_share_after_opening
    ),
    format = "file"
  ),
  # Classified (thresholds) and reference (ratings) rasters, for r.kappa
  tar_target(
    accuracy_raster_files,
    write_accuracy_rasters(
      "data/derived/accuracy",
      stringr::str_subset(review_files, "\\.gpkg$"),
      ratings_file
    ),
    format = "file"
  ),

  # OmniWaterMask ponds that Overture and NWI already map
  tar_target(
    owm_vs_mapped_file,
    write_owm_vs_mapped(
      "data/derived/owm_vs_mapped_ponds.csv",
      filtered_ponds_file,
      farm_overture_water_file,
      ratings_file
    ),
    format = "file"
  ),

  # Farm pond catalog: filtered ponds with NWI, road, and stream metadata.
  # Exclude entries rated "not pond" by visual review.
  tar_target(
    pond_catalog_files,
    write_pond_catalog(
      "data/derived",
      filtered_ponds_file,
      nwi_metadata,
      road_distance_file,
      stream_distance_file,
      ratings_file
    ),
    format = "file"
  ),

  # Catalog PDF: per page, a map and 8 pond cards
  # The layout and the bibliography it cites for the data sources
  tar_target(
    catalog_template,
    c("docs/pond_catalog.typ", "docs/final.bib"),
    format = "file"
  ),
  # Card data and images, page maps and overview maps
  tar_target(
    catalog_pdf_files,
    write_catalog_pdf_files(
      pond_catalog_files,
      review_files,
      naip_vrt_file,
      nhd_flowlines_file,
      roads_file,
      coastal_file,
      counties_file,
      study_area_file
    ),
    format = "file"
  ),
  # Typst layout only, so template edits don't redraw the maps
  tar_target(
    catalog_pdf_file,
    compile_typst(
      "docs/pond_catalog.pdf",
      catalog_template,
      catalog_pdf_files
    ),
    format = "file"
  )
)
