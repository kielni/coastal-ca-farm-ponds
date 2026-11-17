# Water masks from OmniWaterMask on the NAIP tiles:
#   - one mask per tile, written by the Python runner tools/water_mask.py
#   - a VRT mosaic over the masks

#' Run OmniWaterMask on the NAIP tiles
#'
#' OmniWaterMask is a Python library, so this calls the thin runner
#' tools/water_mask.py in the project's Python environment. `uv run` builds
#' the environment from pyproject.toml and uv.lock on first use;
#' `--no-default-groups` leaves out the dev tools and the alidade map
#' library, which the runner doesn't use. The runner skips tiles that already
#' have a mask, so a rerun continues after a failure.
#' https://github.com/DPIRD-DMA/OmniWaterMask
#'
#' Each mask is a single-band Byte GeoTIFF on its tile's grid (0 = non-water,
#' 1 = water, EPSG:26910, 0.6 m), named
#' `<tile stem>_OmniWaterMask_<version>.tif`.
#'
#' @param runner Path to tools/water_mask.py.
#' @param dir Directory for the masks.
#' @param tiles Paths of the NAIP GeoTIFFs.
#' @return Paths of the masks for `tiles`.
water_masks <- function(runner, dir, tiles) {
  logger::log_info(
    "Running OmniWaterMask on {length(tiles)} NAIP tiles with {runner} ",
    "(uv run); masks go to {dir}"
  )
  # processx::run() stops when the runner exits with an error. The runner
  # logs to stderr, so merge it into the output shown here.
  processx::run(
    "uv",
    c("run", "--no-default-groups", "python", runner, dir, tiles),
    echo = TRUE,
    stderr_to_stdout = TRUE
  )
  masks <- list.files(
    dir,
    pattern = "_OmniWaterMask_.*\\.tif$",
    full.names = TRUE
  )
  mask_tiles <- sub("_OmniWaterMask_.*$", "", basename(masks))
  # The runner skips a tile whose Overture vector download fails and still
  # exits normally, so check that every tile has a mask.
  tile_names <- tools::file_path_sans_ext(basename(tiles))
  missing <- setdiff(tile_names, mask_tiles)
  if (length(missing) > 0) {
    stop(paste("no water mask for tiles:", paste(missing, collapse = ", ")))
  }
  masks <- masks[mask_tiles %in% tile_names]
  logger::log_info("{length(masks)} water masks in {dir}")
  masks
}

#' Build a VRT mosaic over the water masks
#'
#' Later steps open the whole study area as one raster without copying data.
#' Put the VRT next to the masks, so GDAL stores relative paths and the
#' folder can move as a unit. Adjacent NAIP tiles overlap (each carries a
#' 300 m buffer); in overlaps the VRT shows the mask listed last.
#'
#' @param out Path for the VRT.
#' @param masks Paths of the masks, from `water_masks()`.
#' @return `out`, invisibly.
water_mask_vrt <- function(out, masks) {
  sf::gdal_utils(
    "buildvrt",
    source = masks,
    destination = out,
    options = "-overwrite"
  )
  logger::log_info("Built {out} over {length(masks)} water masks")
  invisible(out)
}
