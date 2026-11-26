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
build_water_masks <- function(runner, dir, tiles) {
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
#' @param masks Paths of the masks, from `build_water_masks()`.
#' @return `out`, invisibly.
build_water_mask_vrt <- function(out, masks) {
  sf::gdal_utils(
    "buildvrt",
    source = masks,
    destination = out,
    options = "-overwrite"
  )
  logger::log_info("Built {out} over {length(masks)} water masks")
  invisible(out)
}

#' Find OmniWaterMask water areas on farm and grazing land.
#'
#' Turn each water mask into contiguous water areas: water pixels that touch
#' form one polygon. Keep every area, down to single pixels (0.36 m²), with
#' its area (`area_m2`).
#'
#' Adjacent NAIP tiles overlap, so the same pond can appear in two masks;
#' merge overlapping polygons to count it once. Keep an area when its
#' representative point lies inside an FMMP farmland or grazing polygon, the
#' same rule as [build_farm_wetlands()].
#'
#' @param out Path for the output GeoPackage.
#' @param masks Paths of the masks, from [build_water_masks()].
#' @param farmland_file Path to the coastal farmland GeoPackage from
#'   [build_coastal_farmland()].
#' @return `out`. Writes water polygons with `area_m2`, in EPSG:26910.
build_farm_owm <- function(out, masks, farmland_file) {
  farm <- sf::st_read(farmland_file, quiet = TRUE) |>
    dplyr::filter(land_use != "water")
  logger::log_info("creating polygons from masks")
  initial <- purrr::map(masks, \(mask) {
    water <- terra::rast(mask)
    water[water != 1] <- NA
    terra::as.polygons(water) |>
      terra::disagg() |>
      sf::st_as_sf() |>
      sf::st_transform(26910) |>
      dplyr::select(geometry)
  }) |>
    dplyr::bind_rows()
  logger::log_info("{nrow(initial)} water areas in {length(masks)} masks")

  # Filter to areas that touch farm or grazing land before merging
  touching <- sf::st_filter(initial, farm)
  logger::log_info("{nrow(touching)} touch farm or grazing land")

  merged <- sf::st_union(touching) |>
    sf::st_cast("POLYGON") |>
    sf::st_sf(geometry = _) |>
    dplyr::mutate(area_m2 = round(as.numeric(sf::st_area(geometry)), 2))
  logger::log_info("{nrow(merged)} after merging tile overlaps")

  points <- sf::st_point_on_surface(sf::st_geometry(merged))
  on_farm <- lengths(sf::st_within(points, farm)) > 0
  farm_water <- merged[on_farm, ] |>
    dplyr::mutate(pond_id = make_pond_id(points[on_farm]), .before = 1)
  logger::log_info("{nrow(farm_water)} on farm and grazing land")
  write_gpkg(farm_water, out)
}
