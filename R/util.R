#' Request every feature of an ArcGIS map service layer within a bbox
#'
#' Builds a `query` request for all fields of the features that intersect
#' `bbox`, returned as GeoJSON in EPSG:4326.
#' https://developers.arcgis.com/rest/services-reference/enterprise/query-map-service-layer/
#'
#' @param layer_url URL of the layer, ending in its layer number (for
#'   example ".../MapServer/6").
#' @param bbox `sf` bbox in EPSG:4326.
#' @return An httr2 request.
arcgis_request <- function(layer_url, bbox) {
  httr2::request(layer_url) |>
    httr2::req_url_path_append("query") |>
    httr2::req_url_query(
      # xmin,ymin,xmax,ymax (west,south,east,north)
      geometry = paste(bbox, collapse = ","),
      geometryType = "esriGeometryEnvelope",
      inSR = 4326,
      spatialRel = "esriSpatialRelIntersects",
      outFields = "*",
      outSR = 4326,
      f = "geojson"
    )
}

#' Download every feature of an ArcGIS map service layer within a bbox.
#'
#' Counts the features first, then pages through the layer with
#' `resultOffset`, `page_size` features at a time.
#'
#' @param layer_url URL of the layer, ending in its layer number.
#' @param bbox `sf` bbox in EPSG:4326.
#' @param page_size Features per request; at most the layer's
#'   `maxRecordCount`.
#' @param name Name of the data, for the log and the progress bar.
#' @return `sf` features in EPSG:4326, with all fields.
arcgis_features <- function(layer_url, bbox, page_size, name) {
  request <- arcgis_request(layer_url, bbox)
  count <- request |>
    httr2::req_url_query(returnCountOnly = "true", f = "json") |>
    httr2::req_perform() |>
    httr2::resp_body_json() |>
    purrr::pluck("count")
  pages <- ceiling(count / page_size)
  logger::log_info(
    "Downloading {count} {name} features in {pages} pages of {page_size}"
  )
  responses <- request |>
    # keeps pages from overlapping
    httr2::req_url_query(
      orderByFields = "OBJECTID",
      resultRecordCount = page_size
    ) |>
    httr2::req_perform_iterative(
      next_req = httr2::iterate_with_offset(
        "resultOffset",
        start = 0,
        offset = page_size
      ),
      max_reqs = pages,
      progress = name
    )
  features <- httr2::resps_data(
    responses,
    \(resp) sf::st_read(httr2::resp_body_string(resp), quiet = TRUE)
  )
  stopifnot(
    "Pages overlap: duplicate OBJECTID" = !any(duplicated(features$OBJECTID)),
    "Feature count differs from the layer's count" = nrow(features) == count
  )
  features
}

# Save target values to files. Each function returns the path, so a
# `format = "file"` target can track the file.

#' Write an `sf` object to a GeoPackage
#'
#' @param x `sf` object.
#' @param path Path for the GeoPackage.
#' @return `path`.
write_gpkg <- function(x, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  sf::st_write(x, path, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {path}")
  path
}

#' Write an `sf` object to a GeoJSON file in EPSG:4326
#'
#' GeoJSON uses longitude and latitude (RFC 7946), so transform first.
#'
#' @param x `sf` object.
#' @param path Path for the GeoJSON file.
#' @return `path`.
write_geojson <- function(x, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  sf::st_write(
    sf::st_transform(x, 4326),
    path,
    delete_dsn = TRUE,
    quiet = TRUE
  )
  logger::log_info("Wrote {path}")
  path
}

#' Compile a Typst document to PDF.
#'
#' Compiles from the repo root (`--root .`), so the document can read files
#' anywhere in the repo with paths that start with "/".
#'
#' @param out Path for the PDF.
#' @param template Paths of the Typst file and anything it reads directly,
#'   such as a bibliography; compiles the one `.typ` file.
#' @param inputs Paths of the data and images the document reads. Unused
#'   here; passing them makes targets rebuild the PDF when they change.
#' @return `out`.
compile_typst <- function(out, template, inputs) {
  processx::run(
    "typst",
    c("compile", "--root", ".", stringr::str_subset(template, "\\.typ$"), out),
    echo_cmd = TRUE
  )
  logger::log_info("Wrote {out}")
  out
}

#' Write a data frame to a CSV file
#'
#' @param x Data frame.
#' @param path Path for the CSV file.
#' @return `path`.
write_csv <- function(x, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  readr::write_csv(x, path)
  logger::log_info("Wrote {path}")
  path
}

#' Save a ggplot as a PNG at 200 dpi
#'
#' @param plot A ggplot.
#' @param path Path for the PNG.
#' @param width,height Size in inches.
#' @return `path`.
save_plot <- function(plot, path, width, height) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  ggplot2::ggsave(path, plot, width = width, height = height, dpi = 200)
  logger::log_info("Wrote {path}")
  path
}

#' Clip polygons to a mask, keeping only polygon parts
#'
#' Drops line and point slivers left along the mask edges.
#'
#' @param x `sf` polygons.
#' @param mask `sf` polygons in the same CRS; clips to their union.
#' @return `x` clipped to `mask`, with its attributes.
clip_polygons <- function(x, mask) {
  # Attributes describe the whole feature, so they carry over to its parts.
  sf::st_agr(x) <- "constant"
  sf::st_intersection(x, sf::st_union(mask)) |>
    sf::st_collection_extract("POLYGON")
}

#' Make pond ids from representative points
#'
#' Round each point's UTM coordinates (EPSG:26910) to 10 m, for example
#' "p_563210_4131850".
#'
#' @param points `sfc` points in EPSG:26910.
#' @return Character vector of ids, one per point.
make_pond_id <- function(points) {
  xy <- sf::st_coordinates(points)
  sprintf(
    "p_%d_%d",
    as.integer(round(xy[, "X"], -1)),
    as.integer(round(xy[, "Y"], -1))
  )
}
