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
