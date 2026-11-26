# Create water masks by running OmniWaterMask on the NAIP tiles, one mask per tile.
# Create a VRT mosaic over the masks.

#' Run OmniWaterMask on the NAIP tiles
#'
#' Use `uv run` to build the Python environment, then run OmniWaterMask via the
#' tools/owm.py wrapper.
#' Skip tiles that already have a mask, so a rerun continues after a failure.
#' https://github.com/DPIRD-DMA/OmniWaterMask
#'
#' Each mask is a single-band Byte GeoTIFF on its tile's grid (0 = non-water,
#' 1 = water, EPSG:26910, 0.6 m), named
#' `<tile stem>_OmniWaterMask_<version>.tif`.
#'
#' @param runner Path to tools/owm.py.
#' @param dir Directory for the masks.
#' @param tiles Paths of the NAIP GeoTIFFs.
#' @return Paths of the masks for `tiles`.
water_masks <- function(runner, dir, tiles) {
  logger::log_info(
    "Running OmniWaterMask on {length(tiles)} NAIP tiles with {runner} ",
    "(uv run); masks go to {dir}"
  )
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
  tile_names <- tools::file_path_sans_ext(basename(tiles))
  masks <- masks[mask_tiles %in% tile_names]
  logger::log_info("{length(masks)} water masks in {dir}")
  masks
}

#' Build a VRT mosaic over the water masks for use by tools.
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
