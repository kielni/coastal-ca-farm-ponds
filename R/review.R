# Write the pond candidates and images for visual review, and count ratings.

#' Write one review image of a NAIP crop.
#'
#' Draws the crop to fill a square PNG with no margins. Nearest-neighbor
#' drawing (`smooth = FALSE`) keeps pixel edges sharp when upscaling.
#'
#' @param naip `SpatRaster` crop with NAIP bands red, green, blue, NIR.
#' @param bands Band numbers drawn as red, green and blue.
#' @param path Path for the PNG.
#' @param size Width and height of the PNG, in pixels.
#' @param outline Optional `sf` bbox drawn as a thin box.
#' @return `path`.
write_view_png <- function(naip, bands, path, size, outline = NULL) {
  grDevices::png(path, width = size, height = size)
  terra::plotRGB(
    naip,
    r = bands[[1]],
    g = bands[[2]],
    b = bands[[3]],
    maxcell = Inf,
    smooth = FALSE,
    mar = 0,
    axes = FALSE
  )
  if (!is.null(outline)) {
    graphics::rect(
      outline[["xmin"]],
      outline[["ymin"]],
      outline[["xmax"]],
      outline[["ymax"]],
      border = "yellow",
      lwd = 1
    )
  }
  grDevices::dev.off()
  path
}

#' Write the four review images for one pond.
#'
#' Writes to `<dir>/<pond_id>/`:
#'   - detail_rgb.png, detail_false_color.png: a square centered on the
#'     pond, sized so the pond fills about a third of it but never smaller
#'     than its bounding box, upscaled to 1024 px, to show edge shape,
#'     texture and any rim of vegetation
#'   - context_rgb.png, context_false_color.png: 512 × 512 NAIP pixels
#'     (307 m) centered on the pond, with its bounding box outlined, to show
#'     tree shadows, field boundaries, tracks and drainage lines
#'
#' False color draws NIR, red and green as red, green and blue, so
#' vegetation shows red and water dark.
#'
#' @param pond One review candidate, in EPSG:26910.
#' @param naip `SpatRaster` of the NAIP mosaic (EPSG:26910, 0.6 m).
#' @param dir Parent directory for the pond's folder.
#' @return Paths of the four images.
write_review_images <- function(pond, naip, dir) {
  out <- file.path(dir, pond$pond_id)
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  bbox <- sf::st_bbox(pond)
  x <- (bbox[["xmin"]] + bbox[["xmax"]]) / 2
  y <- (bbox[["ymin"]] + bbox[["ymax"]]) / 2
  detail_side <- max(
    sqrt(3 * pond$area_m2),
    bbox[["xmax"]] - bbox[["xmin"]],
    bbox[["ymax"]] - bbox[["ymin"]]
  )
  # 512 NAIP pixels of 0.6 m.
  context_side <- 512 * 0.6
  detail <- terra::crop(
    naip,
    terra::ext(
      x - detail_side / 2,
      x + detail_side / 2,
      y - detail_side / 2,
      y + detail_side / 2
    )
  )
  context <- terra::crop(
    naip,
    terra::ext(
      x - context_side / 2,
      x + context_side / 2,
      y - context_side / 2,
      y + context_side / 2
    )
  )
  # NAIP band order: red, green, blue, NIR.
  c(
    write_view_png(detail, 1:3, file.path(out, "detail_rgb.png"), 1024),
    write_view_png(
      detail,
      c(4, 1, 2),
      file.path(out, "detail_false_color.png"),
      1024
    ),
    write_view_png(
      context,
      1:3,
      file.path(out, "context_rgb.png"),
      512,
      outline = bbox
    ),
    write_view_png(
      context,
      c(4, 1, 2),
      file.path(out, "context_false_color.png"),
      512,
      outline = bbox
    )
  )
}

#' Write files for use by review app.
#'
#' Write images and metrics for every pond candidate with `share_after_opening` of
#' `review_share_after_opening` or more.
#'
#' @param dir Directory for the candidates file and the pond folders.
#' @param candidates_file Path to the pond candidates GeoPackage
#'   ([build_pond_candidates()]), in EPSG:26910.
#' @param ponds_file Path to the filtered ponds GeoPackage
#'   ([filter_pond_candidates()]), for `kept`.
#' @param naip_vrt_file Path to the NAIP VRT mosaic.
#' @param review_share_after_opening Smallest `share_after_opening` to
#'   review.
#' @return Paths of `<dir>/review_ponds.gpkg` (one point per candidate, with
#'   `pond_id`, `sources`, `kept`, `area_m2`, `mean_ndwi`,
#'   `share_after_opening` and `elongation`) and the images.
write_review_files <- function(
  dir,
  candidates_file,
  ponds_file,
  naip_vrt_file,
  review_share_after_opening
) {
  kept_ids <- sf::st_read(ponds_file, quiet = TRUE)$pond_id
  candidates <- sf::st_read(candidates_file, quiet = TRUE)
  ponds <- candidates |>
    dplyr::filter(share_after_opening >= review_share_after_opening) |>
    dplyr::mutate(kept = pond_id %in% kept_ids) |>
    dplyr::select(
      pond_id,
      sources,
      kept,
      area_m2,
      mean_ndwi,
      share_after_opening,
      elongation
    )
  logger::log_info(
    "{nrow(ponds)} review candidates: {sum(ponds$kept)} kept, ",
    "{sum(!ponds$kept)} rejected by the thresholds; ",
    "{nrow(candidates) - nrow(ponds)} with share after opening under ",
    "{review_share_after_opening} left out"
  )
  naip <- terra::rast(naip_vrt_file)
  images <- seq_len(nrow(ponds)) |>
    purrr::map(
      \(i) write_review_images(ponds[i, ], naip, dir),
      .progress = "Writing review images"
    ) |>
    purrr::list_c()
  logger::log_info("Wrote {length(images)} review images to {dir}")
  points <- sf::st_set_geometry(
    ponds,
    sf::st_point_on_surface(sf::st_geometry(ponds))
  )
  c(write_gpkg(points, file.path(dir, "review_ponds.gpkg")), images)
}

#' Count review ratings by source and threshold result.
#'
#' Keep latest rating if more than one.
#'
#' @param out Path for the output CSV file.
#' @param review_ponds_file Path to review_ponds.gpkg
#'   ([write_review_files()]).
#' @param ratings_file Path to the ratings CSV the review app writes, with
#'   `pond_id`, `rating` and `time`.
#' @return `out`. Writes `sources`, `kept`, `rating` and `n`.
write_review_summary <- function(out, review_ponds_file, ratings_file) {
  ponds <- sf::st_read(review_ponds_file, quiet = TRUE) |>
    sf::st_drop_geometry()
  rated <- dplyr::inner_join(
    ponds,
    read_latest_ratings(ratings_file),
    by = "pond_id"
  )
  logger::log_info("{nrow(rated)} of {nrow(ponds)} review candidates rated")
  write_csv(dplyr::count(rated, sources, kept, rating), out)
}

#' Write review candidates rated "pond" that the thresholds rejected.
#'
#' @param out Path for the output CSV file.
#' @param review_ponds_file Path to review_ponds.gpkg
#'   ([write_review_files()]).
#' @param ratings_file Path to the ratings CSV the review app writes, with
#'   `pond_id`, `rating` and `time`.
#' @param max_elongation,min_ndwi,min_share_after_opening The thresholds
#'   [filter_pond_candidates()] applies.
#' @return `out`. Writes `pond_id`, `sources`, `area_m2`, `elongation`,
#'   `share_after_opening`, `mean_ndwi` and `failed` (the thresholds the pond
#'   misses, separated by "; "), sorted by `pond_id`.
write_visual_ponds <- function(
  out,
  review_ponds_file,
  ratings_file,
  max_elongation,
  min_ndwi,
  min_share_after_opening
) {
  ponds <- sf::st_read(review_ponds_file, quiet = TRUE) |>
    sf::st_drop_geometry() |>
    dplyr::inner_join(read_latest_ratings(ratings_file), by = "pond_id") |>
    dplyr::filter(!kept, rating == "pond") |>
    dplyr::mutate(
      failed_elongation = dplyr::if_else(
        elongation > max_elongation,
        sprintf("elongation > %s", max_elongation),
        NA
      ),
      failed_share = dplyr::if_else(
        share_after_opening < min_share_after_opening,
        sprintf("share after opening < %s", min_share_after_opening),
        NA
      ),
      failed_ndwi = dplyr::if_else(
        mean_ndwi < min_ndwi,
        sprintf("mean NDWI < %s", min_ndwi),
        NA
      )
    ) |>
    tidyr::unite(
      "failed",
      failed_elongation,
      failed_share,
      failed_ndwi,
      sep = "; ",
      na.rm = TRUE
    ) |>
    dplyr::select(
      pond_id,
      sources,
      area_m2,
      elongation,
      share_after_opening,
      mean_ndwi,
      failed
    ) |>
    dplyr::arrange(pond_id)
  logger::log_info(
    "{nrow(ponds)} review candidates rated pond that the thresholds rejected"
  )
  write_csv(ponds, out)
}

#' Read each pond's latest rating.
#'
#' @param ratings_file Path to the ratings CSV the review app writes, with
#'   `pond_id`, `rating` and `time`.
#' @return Data frame with one row per rated pond: `pond_id`, `rating` and
#'   `time`.
read_latest_ratings <- function(ratings_file) {
  readr::read_csv(
    ratings_file,
    col_types = readr::cols(
      time = readr::col_datetime(),
      .default = readr::col_character()
    )
  ) |>
    dplyr::slice_max(time, by = pond_id, with_ties = FALSE)
}

#' Write classified and reference rasters for an accuracy check.
#'
#' Rasterize one point per review candidate on one 5 m grid in EPSG:26910,
#' NA elsewhere, for GRASS `r.kappa`:
#'   - classified.tif: 1 when the thresholds kept the candidate, 2 when they
#'     rejected it
#'   - reference.tif: 1 for "pond", 2 for "not_pond", NA for "unclear" and
#'     unrated
#'
#' @param dir Directory for the rasters.
#' @param review_ponds_file Path to review_ponds.gpkg
#'   ([write_review_files()]).
#' @param ratings_file Path to the ratings CSV the review app writes, with
#'   `pond_id`, `rating` and `time`.
#' @return Paths of the two rasters.
write_accuracy_rasters <- function(dir, review_ponds_file, ratings_file) {
  ponds <- sf::st_read(review_ponds_file, quiet = TRUE) |>
    dplyr::left_join(read_latest_ratings(ratings_file), by = "pond_id") |>
    dplyr::mutate(
      classified = dplyr::if_else(kept, 1, 2),
      reference = dplyr::case_when(
        rating == "pond" ~ 1,
        rating == "not_pond" ~ 2
      )
    )
  points <- terra::vect(ponds)
  # Pad by one cell, so points on the edge of the extent fall inside the grid.
  grid <- terra::rast(
    terra::ext(points) + 5,
    resolution = 5,
    crs = "EPSG:26910"
  )
  classified <- terra::rasterize(points, grid, field = "classified")
  reference <- terra::rasterize(points, grid, field = "reference")
  stopifnot(
    "Two candidates share a cell" = sum(!is.na(terra::values(classified))) ==
      nrow(ponds)
  )
  logger::log_info(
    "{nrow(ponds)} candidates: {sum(!is.na(ponds$reference))} rated pond ",
    "or not pond, {sum(ponds$rating == 'unclear', na.rm = TRUE)} unclear, ",
    "{sum(is.na(ponds$rating))} unrated"
  )
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  paths <- file.path(dir, c("classified.tif", "reference.tif"))
  terra::writeRaster(
    classified,
    paths[[1]],
    datatype = "INT1U",
    overwrite = TRUE
  )
  terra::writeRaster(
    reference,
    paths[[2]],
    datatype = "INT1U",
    overwrite = TRUE
  )
  logger::log_info("Wrote {paths[[1]]} and {paths[[2]]}")
  paths
}
