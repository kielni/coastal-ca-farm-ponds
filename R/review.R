# Create seeded random sample for visual review of filtered ponds.

#' Draw the review sample from the filtered ponds.
#'
#' Draws 20 NWI-only, 20 OWM-only and 10 "both" ponds with `sample()`, so
#' the target's seed fixes the sample.
#'
#' @param ponds `sf` filtered ponds, with `sources`.
#' @return The sampled rows of `ponds`.
pick_review_sample <- function(ponds) {
  sizes <- c("NWI only" = 20, "OWM only" = 20, both = 10)
  available <- table(ponds$sources)[names(sizes)]
  logger::log_info(
    "Review sample: {toString(paste(sizes, 'of', available, names(sizes)))}"
  )
  ponds |>
    dplyr::filter(
      dplyr::row_number() %in% sample(dplyr::n(), sizes[[sources[[1]]]]),
      .by = sources
    )
}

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
#' @param pond One row of the review sample, in EPSG:26910.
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

#' Write the review sample and its images.
#'
#' @param dir Directory for the sample file and the pond folders.
#' @param ponds_file Path to the filtered ponds GeoPackage
#'   ([filter_pond_candidates()]), in EPSG:26910.
#' @param naip_vrt_file Path to the NAIP VRT mosaic.
#' @return Paths of `<dir>/review_sample.gpkg` (one point per sampled pond,
#'   with `pond_id`, `sources`, `area_m2`, `mean_ndwi`,
#'   `share_after_opening` and `elongation`) and the images.
write_review_files <- function(dir, ponds_file, naip_vrt_file) {
  sample <- sf::st_read(ponds_file, quiet = TRUE) |>
    pick_review_sample() |>
    dplyr::select(
      pond_id,
      sources,
      area_m2,
      mean_ndwi,
      share_after_opening,
      elongation
    )
  naip <- terra::rast(naip_vrt_file)
  images <- seq_len(nrow(sample)) |>
    purrr::map(\(i) write_review_images(sample[i, ], naip, dir)) |>
    purrr::list_c()
  logger::log_info("Wrote {length(images)} review images to {dir}")
  points <- sf::st_set_geometry(
    sample,
    sf::st_point_on_surface(sf::st_geometry(sample))
  )
  c(write_gpkg(points, file.path(dir, "review_sample.gpkg")), images)
}

#' Count review ratings by source.
#'
#' Keep latest rating if more than one.
#'
#' @param out Path for the output CSV file.
#' @param sample_file Path to review_sample.gpkg ([write_review_files()]).
#' @param ratings_file Path to the ratings CSV the review app writes, with
#'   `pond_id`, `rating` and `time`.
#' @return `out`. Writes `sources`, `rating` and `n`.
write_review_summary <- function(out, sample_file, ratings_file) {
  sample <- sf::st_read(sample_file, quiet = TRUE) |>
    sf::st_drop_geometry()
  ratings <- readr::read_csv(
    ratings_file,
    col_types = readr::cols(
      time = readr::col_datetime(),
      .default = readr::col_character()
    )
  ) |>
    dplyr::slice_max(time, by = pond_id, with_ties = FALSE)
  summary <- sample |>
    dplyr::inner_join(ratings, by = "pond_id") |>
    dplyr::count(sources, rating)
  logger::log_info("{nrow(ratings)} of {nrow(sample)} review ponds rated")
  write_csv(summary, out)
}
