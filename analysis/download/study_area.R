# Download datasets used to create study area polygons:
#   - county borders from US Census (via tigris)
#   - watersheds from Watershed Boundary Dataset
#   - farm and grazing land use areas from Farmland Mapping and Monitoring

library(logger)
library(sf)

source("analysis/constants.R")

#' Download San Mateo and Santa Cruz county boundaries
#'
#' Source: US Census cartographic boundary file cb_2023_us_county_500k,
#' clipped to the shoreline.
#' https://www.census.gov/geographies/mapping-files/time-series/geo/cartographic-boundary.html
#'
#' @param out Path for the output GeoPackage.
#' @return `out`, invisibly. Writes sf polygons for San Mateo and Santa Cruz
#'   counties in NAD83 (EPSG:4269).
counties <- function(out) {
  ca <- tigris::counties(state = "CA", cb = TRUE, year = 2023)
  ca <- ca[ca$NAME %in% c("San Mateo", "Santa Cruz"), ]
  st_write(ca, out, delete_dsn = TRUE, quiet = TRUE)
  invisible(out)
}

#' Download Watershed Boundary Dataset HU12 polygons for the study area
#'
#' Source: USGS WBD map service, layer 6 (12-digit HU), queried by bounding
#' box. The service serves the current WBD.
#' https://hydro.nationalmap.gov/arcgis/rest/services/wbd/MapServer
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns HU12 polygons that
#'   intersect it.
#' @return `out`, invisibly.
watersheds <- function(out, bbox) {
  # The service expects geometry as xmin,ymin,xmax,ymax (west,south,east,north).
  url <- paste0(
    "https://hydro.nationalmap.gov/arcgis/rest/services/wbd/MapServer/6/query",
    "?geometry=",
    paste(bbox, collapse = ","),
    "&geometryType=esriGeometryEnvelope&inSR=4326",
    "&spatialRel=esriSpatialRelIntersects",
    "&outFields=*&outSR=4326&f=geojson"
  )
  st_write(st_read(url, quiet = TRUE), out, delete_dsn = TRUE, quiet = TRUE)
  invisible(out)
}

#' Download FMMP 2022 Important Farmland polygons for the study area
#'
#' Source: California Department of Conservation, Farmland Mapping and
#' Monitoring Program (FMMP), 2022 Important Farmland map service, queried
#' by bounding box. Keeps all land use categories (`polygon_ty`); the study
#' area step selects farm and grazing land.
#' https://gis.conservation.ca.gov/server/rest/services/DLRP/CaliforniaImportantFarmland_2022/MapServer
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns polygons that
#'   intersect it.
#' @return `out`, invisibly.
farmland <- function(out, bbox) {
  # The service returns at most 2000 features per request; the study area
  # bbox returned 1484 in November 2026.
  url <- paste0(
    "https://gis.conservation.ca.gov/server/rest/services/DLRP/",
    "CaliforniaImportantFarmland_2022/MapServer/0/query",
    "?geometry=",
    paste(bbox, collapse = ","),
    "&geometryType=esriGeometryEnvelope&inSR=4326",
    "&spatialRel=esriSpatialRelIntersects",
    "&outFields=*&outSR=4326&f=geojson"
  )
  st_write(st_read(url, quiet = TRUE), out, delete_dsn = TRUE, quiet = TRUE)
  invisible(out)
}

main <- function(args, bbox) {
  dataset <- args[[1]]
  out <- args[[2]]
  log_info("Downloading {dataset} to {out}")
  switch(
    dataset,
    counties = counties(out),
    watersheds = watersheds(out, bbox),
    farmland = farmland(out, bbox),
    stop(paste("unknown dataset:", dataset))
  )
}

if (sys.nframe() == 0) {
  main(commandArgs(trailingOnly = TRUE), study_bbox)
}
