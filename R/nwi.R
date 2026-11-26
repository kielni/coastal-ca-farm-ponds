#' Download National Wetlands Inventory polygons for the study area
#'
#' Source: US Fish and Wildlife Service National Wetlands Inventory (NWI)
#' Wetlands map service, layer 0, queried by bounding box. Keep all wetland
#' types (`ATTRIBUTE`, `WETLAND_TYPE`).
#' https://fwspublicservices.wim.usgs.gov/wetlandsmapservice/rest/services/Wetlands/MapServer/0
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns polygons that
#'   intersect it.
#' @return `out`, invisibly.
wetlands <- function(out, bbox) {
  logger::log_info(
    "Loading National Wetlands Inventory polygons from ",
    "fwspublicservices.wim.usgs.gov"
  )
  # 7,771 features; request 100 features at time to avoid server errors.
  page_size <- 100
  request <- arcgis_request(
    paste0(
      "https://fwspublicservices.wim.usgs.gov/wetlandsmapservice/rest/",
      "services/Wetlands/MapServer/0"
    ),
    bbox
  ) |>
    # keeps pages from overlapping
    httr2::req_url_query(
      orderByFields = "OBJECTID",
      resultRecordCount = page_size
    )
  # Page with resultOffset until short or empty.
  responses <- httr2::req_perform_iterative(
    request,
    next_req = httr2::iterate_with_offset(
      "resultOffset",
      start = 0,
      offset = page_size,
      resp_complete = \(resp) {
        length(httr2::resp_body_json(resp)$features) < page_size
      }
    ),
    max_reqs = Inf
  )
  logger::log_info("Loaded {length(responses)} pages of {page_size}")
  features <- httr2::resps_data(
    responses,
    \(resp) sf::st_read(httr2::resp_body_string(resp), quiet = TRUE)
  )
  stopifnot(
    "NWI pages overlap: duplicate OBJECTID" = !any(duplicated(
      features$OBJECTID
    ))
  )
  sf::st_write(features, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(features)} wetland polygons to {out}")
  invisible(out)
}
