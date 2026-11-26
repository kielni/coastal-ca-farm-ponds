# Pipeline for the coastal California farm ponds analysis.
# Run from the repo root: `make analysis` (targets::tar_make()).

library(targets)

# Load sf before each target runs, so sf objects read back from the store
# keep their sf methods (subsetting `x[i, ]` drops the geometry otherwise).
tar_option_set(packages = "sf")
tar_source()

# Minimum pond area, in square meters (m²)
min_area <- 300

list(
  # Study area
  tar_target(study_area_file, "config/study_area.yml", format = "file"),
  tar_target(study_bbox, read_study_bbox(study_area_file)),
  tar_target(
    counties_file,
    counties("data/raw/counties.gpkg"),
    format = "file"
  ),

  # Watershed Boundary Dataset, for coastal area
  tar_target(
    watersheds_file,
    watersheds("data/raw/watersheds.gpkg", study_bbox),
    format = "file"
  ),

  # Farmland Mapping and Monitoring Program, Important Farmland,
  # for farm & grazing areas
  tar_target(
    fmmp_file,
    farmland("data/raw/farmland.gpkg", study_bbox),
    format = "file"
  ),

  # Filter farm and grazing land to the coastal area.
  # TODO: port pond_maps layers/farmland.py (and the study_area_box and
  # coastal_watersheds layers it needs) to R; until then, pond_maps builds
  # this file from fmmp_file (make build), and R reruns when it changes.
  tar_target(
    farmland_file,
    "data/derived/farmland.gpkg",
    format = "file"
  ),

  # NAIP 2022 imagery for farm and grazing land areas.
  # This download costs money: it downloads from a requester-pays AWS bucket.
  # It requires AWS credentials that the paws package can use.
  # It downloads 45 tiles, about 19.9 GB and $1.80; it takes about 35
  # minutes.
  # It reruns only when the tile list changes, and skips tiles already downloaded.
  tar_target(
    naip_tiles_file,
    naip_tiles("data/raw/naip_tiles.gpkg", study_bbox, farmland_file),
    format = "file"
  ),
  tar_target(
    naip_image_files,
    naip_images(naip_tiles_file, "data/raw/naip"),
    format = "file"
  ),
  tar_target(
    naip_vrt_file,
    naip_vrt("data/raw/naip/naip_2022.vrt", naip_image_files),
    format = "file"
  ),

  # Mapped ponds: National Wetlands Inventory
  tar_target(
    wetlands_file,
    wetlands("data/raw/wetlands.gpkg", study_bbox),
    format = "file"
  ),
  # Mapped ponds: Overture / OpenStreetMap
  tar_target(
    overture_water_file,
    overture_water("data/raw/overture_water.gpkg", study_bbox),
    format = "file"
  ),

  # OmniWaterMask water masks, from the Python runner, and their mosaic.
  # Requires uv (https://docs.astral.sh/uv/); `uv run` builds the Python
  # environment from pyproject.toml and uv.lock on first use.
  # Runtime was about 40 minutes on an Apple M4 MacBook Air with 24GB of memory,
  # using the GPU (MPS).
  # Tiles with a mask are skipped.
  tar_target(water_mask_runner, "tools/water_mask.py", format = "file"),
  tar_target(
    water_mask_files,
    water_masks(water_mask_runner, "data/derived/water_mask", naip_image_files),
    format = "file"
  ),
  tar_target(
    water_mask_vrt_file,
    water_mask_vrt(
      "data/derived/water_mask/water_mask_2022.vrt",
      water_mask_files
    ),
    format = "file"
  ),

  # Water on farm and grazing land from NWI, Overture and OmniWaterMask.
  # TODO: port pond_maps layers farm_wetlands.py, farm_overture_water.py and
  # farm_owm_water.py to R; until then, pond_maps builds these files (make
  # build), and R reruns when they change.
  tar_target(
    farm_wetlands_file,
    "data/derived/farm_wetlands.gpkg",
    format = "file"
  ),
  tar_target(
    farm_overture_water_file,
    "data/derived/farm_overture_water.gpkg",
    format = "file"
  ),
  tar_target(
    farm_owm_water_file,
    "data/derived/farm_owm_water.gpkg",
    format = "file"
  ),
  tar_target(
    farm_owm_water_polygons_file,
    "data/derived/farm_owm_water_polygons.gpkg",
    format = "file"
  ),

  # Shape measures (elongation, open_frac) for OmniWaterMask areas of
  # min_area or more, for telling ponds from creeks and ditches.
  # TODO: port maps from Python (layer owm_300_shapes).
  tar_target(
    owm_small,
    owm_small_shapes(farm_owm_water_polygons_file, min_area)
  ),
  tar_target(
    owm_small_file,
    write_gpkg(owm_small, "data/derived/owm_300_shapes.gpkg"),
    format = "file"
  ),

  # Water body sizes per source, and features each source has that the
  # others don't.
  tar_target(
    areas,
    water_areas(
      farm_wetlands_file,
      farm_overture_water_file,
      farm_owm_water_file
    )
  ),
  tar_target(sizes, size_summary(areas, min_area)),
  tar_target(
    source_layers,
    read_source_layers(
      farm_wetlands_file,
      farm_overture_water_file,
      farm_owm_water_polygons_file,
      min_area
    )
  ),
  tar_target(overlap, source_overlap(source_layers)),

  # Visual review of features only one source maps: 10 per source, from
  # min_area to 1000 m², each with NAIP detail and context images (RGB and
  # false color), mean NDWI and NIR, and a page, in
  # data/derived/review/<source>_<id>/.
  tar_target(
    review_features,
    pick_unique_features(source_layers, min_area, max_area = 1000, n = 10)
  ),
  tar_target(
    review_files,
    write_feature_reviews(
      review_features,
      naip_vrt_file,
      "data/derived/review"
    ),
    format = "file"
  ),

  # Metric-based classification of OWM-300 areas, with NWI ponds as an
  # independent reference (TODO.md "classification plan").
  tar_target(
    owm_metric_table,
    owm_metrics(owm_small, source_layers, naip_vrt_file, min_area)
  ),
  # Candidate thresholds, from docs/metric_ecdf.png and
  # docs/threshold_sweep.png (TODO.md "classification results"):
  #   - open_frac >= 0.1: sits in the flat stretch from 0.05 to 0.25 and
  #     keeps 95 of 96 NWI-confirmed areas; near 0, no part of the area is
  #     wider than 10 m, which a 300 m² pond can't be.
  #   - elongation <= 4: NWI-confirmed share flat from 4 to 6 (95 of 96).
  #   - mean_ndwi >= 0: the published water threshold (McFeeters 1996), in
  #     the table for comparison but not in the rule: it drops 11
  #     NWI-confirmed areas.
  tar_target(
    thresholds,
    data.frame(
      metric = c("open_frac", "elongation", "mean_ndwi"),
      threshold = c(0.1, 4, 0),
      in_rule = c(TRUE, TRUE, FALSE),
      # Shown after the threshold's counts on its chart.
      note = c("", "", "published limit, not in rule")
    )
  ),
  # One dot strip per metric (TODO.md "Visualizations", item 1).
  tar_target(
    metric_strip_files,
    vapply(
      metric_rules$metric,
      \(metric) {
        save_plot(
          plot_metric_strip(owm_metric_table, thresholds, metric),
          sprintf("docs/metric_strip_%s.png", metric),
          width = 7,
          height = 3.2
        )
      },
      character(1),
      USE.NAMES = FALSE
    ),
    format = "file"
  ),
  # Pond area by source (TODO.md "Visualizations", item 3).
  tar_target(
    area_agreement_file,
    save_plot(
      plot_area_agreement(
        source_layers,
        owm_metric_table,
        thresholds,
        min_area
      ),
      "docs/area_agreement.png",
      width = 7,
      height = 3.8
    ),
    format = "file"
  ),
  tar_target(
    threshold_table_file,
    write_csv(
      threshold_counts(owm_metric_table, thresholds),
      "docs/threshold_counts.csv"
    ),
    format = "file"
  ),
  tar_target(
    metric_scatter_file,
    save_plot(
      plot_metric_scatter(
        owm_metric_table,
        thresholds,
        "open_frac",
        "elongation"
      ),
      "docs/metric_scatter.png",
      width = 6,
      height = 4.5
    ),
    format = "file"
  ),

  tar_target(
    owm_small_scatter_file,
    save_plot(
      plot_shapes_scatter(owm_small, min_area),
      "docs/owm_300_shapes_scatter.png",
      width = 6,
      height = 4.5
    ),
    format = "file"
  ),
  tar_target(
    size_histograms_file,
    save_plot(
      plot_size_histograms(areas, sizes, min_area),
      "docs/water_size_histograms.png",
      width = 7,
      height = 8
    ),
    format = "file"
  ),
  tar_target(
    overlap_file,
    write_csv(overlap, "docs/water_source_overlap.csv"),
    format = "file"
  )
)
