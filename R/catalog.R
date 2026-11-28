# Write pond catalog from analysis results.

#' Write the farm pond catalog.
#'
#' Add NWI, road, stream, and review rating to the filtered ponds.
#' Drop ponds rated "not_pond". Generate catalog id by enumerating pond
#' representative points north to south, then west to east.
#'
#' @param dir Directory for the catalog files.
#' @param ponds_file Path to the filtered ponds GeoPackage
#'   ([filter_pond_candidates()]), in EPSG:26910.
#' @param nwi_metadata_file Path to the CSV from [write_nwi_metadata()].
#' @param road_distance_file Path to the CSV from [write_road_distance()].
#' @param stream_distance_file Path to the CSV from
#'   [write_stream_distance()].
#' @param ratings_file Path to the ratings CSV the review app writes.
#' @return Paths of `<dir>/farm_pond_catalog.gpkg` (EPSG:26910) and
#'   `<dir>/farm_pond_catalog.geojson` (EPSG:4326, for the web map), with
#'   `catalog_number`, `pond_id`, `review_rating` and the joined columns.
write_pond_catalog <- function(
  dir,
  ponds_file,
  nwi_metadata_file,
  road_distance_file,
  stream_distance_file,
  ratings_file
) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  xy <- sf::st_coordinates(sf::st_point_on_surface(sf::st_geometry(ponds)))
  catalog <- ponds |>
    dplyr::mutate(easting = xy[, "X"], northing = xy[, "Y"]) |>
    dplyr::inner_join(read_latest_ratings(ratings_file), by = "pond_id") |>
    dplyr::filter(rating != "not_pond") |>
    dplyr::left_join(
      readr::read_csv(
        nwi_metadata_file,
        col_types = readr::cols(nwi_id = "c", nwi_image_year = "i"),
        show_col_types = FALSE
      ),
      by = "pond_id"
    ) |>
    dplyr::left_join(
      readr::read_csv(road_distance_file, show_col_types = FALSE),
      by = "pond_id"
    ) |>
    dplyr::left_join(
      readr::read_csv(stream_distance_file, show_col_types = FALSE),
      by = "pond_id"
    ) |>
    dplyr::arrange(dplyr::desc(northing), easting) |>
    dplyr::mutate(catalog_number = dplyr::row_number()) |>
    dplyr::select(
      catalog_number,
      pond_id,
      review_rating = rating,
      dplyr::everything(),
      -time,
      -easting,
      -northing
    )
  counts <- table(catalog$review_rating)
  logger::log_info(
    "Catalog: {nrow(catalog)} of {nrow(ponds)} filtered ponds, ",
    "{toString(paste(counts, names(counts)))}"
  )
  gpkg <- write_gpkg(catalog, file.path(dir, "farm_pond_catalog.gpkg"))
  geojson <- file.path(dir, "farm_pond_catalog.geojson")
  sf::st_write(
    sf::st_transform(catalog, 4326),
    geojson,
    delete_dsn = TRUE,
    quiet = TRUE
  )
  logger::log_info("Wrote {geojson}")
  c(gpkg, geojson)
}
