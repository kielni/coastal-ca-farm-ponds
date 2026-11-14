# Mosaic the OmniWaterMask water masks into one raster for the study area.
#
# tools/water_mask.py writes one mask per NAIP tile (0 = non-water,
# 1 = water, EPSG:26910, 0.6 m); this script builds a VRT over them, so
# later steps open the whole study area as one raster without copying data.
# The VRT sits next to the masks, so GDAL stores relative paths and the
# folder can move as a unit. Adjacent NAIP tiles overlap (each carries a
# 300 m buffer); in overlaps the VRT shows the mask listed last.
#
# Usage: Rscript analysis/derive/water_mask.R <out.vrt>
#
# Running OmniWaterMask: it's a Python library, so `make derive` runs it
# before this script, with the project's Python environment (.venv, from
# pyproject.toml):
#   uv run python tools/water_mask.py data/derived/water_mask data/raw/naip/*.tif
# `water_masks_reticulate()` below shows the same call from R.

library(logger)

#' Run OmniWaterMask from R through reticulate (not used by the pipeline)
#'
#' Makes the same `make_water_mask()` call as tools/water_mask.py, for R
#' readers. `main()` doesn't call it, because it adds complexity, not value:
#' it reads naturally in R, but still needs the Python environment (.venv),
#' adds the reticulate dependency, and only passes file paths to Python, so
#' the Makefile runs the Python script directly.
#'
#' @param tiles Paths of the NAIP GeoTIFFs.
#' @param dir Directory for the masks.
#' @return Paths of the masks OmniWaterMask wrote.
water_masks_reticulate <- function(tiles, dir) {
  reticulate::use_virtualenv(".venv")
  owm <- reticulate::import("omniwatermask")
  masks <- owm$make_water_mask(
    scene_paths = as.list(tiles),
    # NAIP bands are red, green, blue, NIR.
    band_order = c(1L, 2L, 3L, 4L),
    output_dir = dir,
    overwrite = FALSE,
    cache_dir = "data/cache/omniwatermask"
  )
  vapply(masks, \(path) reticulate::py_str(path), character(1))
}

main <- function(args) {
  out <- args[[1]]
  masks <- list.files(
    dirname(out),
    pattern = "_OmniWaterMask_.*\\.tif$",
    full.names = TRUE
  )
  if (length(masks) == 0) {
    stop(paste("no water masks in", dirname(out)))
  }
  sf::gdal_utils(
    "buildvrt",
    source = masks,
    destination = out,
    options = "-overwrite"
  )
  log_info("Built {out} over {length(masks)} water masks")
}

if (sys.nframe() == 0) {
  main(commandArgs(trailingOnly = TRUE))
}
