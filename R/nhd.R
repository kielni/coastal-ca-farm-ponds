#' Download NHD flowlines for the study area.
#'
#' Source: USGS National Hydrography Dataset (NHD) map service, layer 6
#' (Flowline - Large Scale, high resolution, 1:24,000), queried by bounding
#' box. Flowlines are streams and rivers, canals and ditches, pipelines,
#' coastline, and artificial paths that carry the network through lakes and
#' ponds.
#' https://hydro.nationalmap.gov/arcgis/rest/services/nhd/MapServer/6
#'
#' `stream_type` describes the FCode, from the NHD data dictionary:
#' https://www.usgs.gov/ngp-standards-and-specifications/national-hydrography-dataset-nhd-data-dictionary-feature-domains
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns flowlines that
#'   intersect it.
#' @return `out`. Writes `permanent_identifier`, `ftype`, `fcode` and
#'   `stream_type`.
download_nhd_flowlines <- function(out, bbox) {
  logger::log_info("Loading NHD flowlines from hydro.nationalmap.gov")
  flowlines <- arcgis_features(
    "https://hydro.nationalmap.gov/arcgis/rest/services/nhd/MapServer/6",
    bbox,
    # the layer's maxRecordCount
    page_size = 2000,
    name = "NHD flowline"
  ) |>
    dplyr::mutate(
      stream_type = dplyr::case_when(
        fcode == 46006 ~ "Stream, perennial",
        fcode == 46003 ~ "Stream, intermittent",
        fcode == 46007 ~ "Stream, ephemeral",
        ftype == 336 ~ "Canal or ditch",
        ftype == 558 ~ "Artificial path",
        ftype == 334 ~ "Connector",
        ftype == 428 ~ "Pipeline",
        ftype == 566 ~ "Coastline"
      )
    ) |>
    dplyr::select(permanent_identifier, ftype, fcode, stream_type)
  stopifnot(
    "NHD flowline with an FCode missing from stream_type" = !anyNA(
      flowlines$stream_type
    )
  )
  logger::log_info(
    "{nrow(flowlines)} flowlines: ",
    "{toString(names(table(flowlines$stream_type)))}"
  )
  write_gpkg(flowlines, out)
}

#' Write each pond's distance to the nearest NHD flowline, from the pond edge.
#'
#' A pond is on-stream when the nearest flowline lies within
#' `max_stream_distance` of its edge. Artificial paths count, since NHD draws
#' them only through water the network flows through.
#'
#' @param out Path for the output CSV file.
#' @param ponds_file Path to the filtered ponds GeoPackage, with `pond_id`
#'   and `sources`, in EPSG:26910.
#' @param flowlines_file Path to the GeoPackage from
#'   [download_nhd_flowlines()].
#' @param max_stream_distance Largest distance, in meters, for `on_stream`.
#' @return `out`. Writes one row per pond: `pond_id`, `stream_distance_m`,
#'   `stream_id` (NHD `permanent_identifier`), `stream_type` and `on_stream`.
write_stream_distance <- function(
  out,
  ponds_file,
  flowlines_file,
  max_stream_distance
) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  flowlines <- sf::st_read(flowlines_file, quiet = TRUE) |>
    sf::st_transform(sf::st_crs(ponds))
  nearest <- flowlines[sf::st_nearest_feature(ponds, flowlines), ]
  distance <- dplyr::tibble(
    pond_id = ponds$pond_id,
    stream_distance_m = as.numeric(
      sf::st_distance(ponds, nearest, by_element = TRUE)
    ),
    stream_id = nearest$permanent_identifier,
    stream_type = nearest$stream_type,
    on_stream = stream_distance_m <= max_stream_distance
  )
  logger::log_info(
    "{sum(distance$on_stream)} of {nrow(distance)} ponds on-stream ",
    "(within {max_stream_distance} m of a flowline)"
  )
  by_source <- distance |>
    dplyr::mutate(sources = ponds$sources) |>
    dplyr::summarize(
      on_stream = sum(on_stream),
      ponds = dplyr::n(),
      .by = sources
    ) |>
    stringr::str_glue_data("{sources} {on_stream} of {ponds}")
  logger::log_info("On-stream by source: {toString(by_source)}")
  by_type <- distance |>
    dplyr::filter(on_stream) |>
    dplyr::count(stream_type) |>
    stringr::str_glue_data("{stream_type} {n}")
  logger::log_info("On-stream by stream type: {toString(by_type)}")
  write_csv(distance, out)
}
