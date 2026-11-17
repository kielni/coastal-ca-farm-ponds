# Pipeline for the coastal California farm ponds analysis.
#
# Run from the repo root: `make analysis` (targets::tar_make()).
# targets::tar_outdated() lists the steps the next run would rerun, and
# targets::tar_visnetwork() draws the dependency graph.
#
# Targets that end in `_file` or `_files` are paths to files on disk
# (format = "file"): targets reruns downstream steps when the file changes.
# Functions are in R/.

library(targets)

tar_source()

# Minimum pond area, in square meters (m²): 300 m², a typical small-scale
# aquaculture pond (Machena & Moehl 2001; Munthali et al. 2022; TODO.md
# "size table"). The shape measures, size summary, source overlap and charts
# all use it; targets reruns them when it changes.
min_area <- 300

list(
  # Study area
  # The bbox queries rerun when the study area bbox in config/study_area.yml changes.
  tar_target(study_area_file, "config/study_area.yml", format = "file"),
  tar_target(study_bbox, read_study_bbox(study_area_file)),
  tar_target(
    counties_file,
    counties("data/raw/counties.gpkg"),
    format = "file"
  ),
  tar_target(
    watersheds_file,
    watersheds("data/raw/watersheds.gpkg", study_bbox),
    format = "file"
  ),
  # Farmland and grazing land
  tar_target(
    fmmp_file,
    farmland("data/raw/farmland.gpkg", study_bbox),
    format = "file"
  ),

  # Farm and grazing land in the coastal zone.
  # TODO: port pond_maps layers/farmland.py (and the study_area_box and
  # coastal_watersheds layers it needs) to R; until then, pond_maps builds
  # this file from fmmp_file (make build), and R reruns when it changes.
  tar_target(
    farmland_file,
    "data/derived/farmland.gpkg",
    format = "file"
  ),

  # NAIP 2022 imagery for tiles on farm or grazing land.
  # This download costs money: it downloads from s3://naip-analytic in us-west-2,
  # a requester-pays AWS bucket. It needs AWS credentials that paws (the
  # community-maintained AWS SDK for R) can find.
  # The data consists of 45 tiles (19.9 GB). Cost is about $1.80, and takes about 35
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
    overlap,
    source_overlap(
      farm_wetlands_file,
      farm_overture_water_file,
      farm_owm_water_polygons_file,
      min_area
    )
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
