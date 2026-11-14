# Download mapped water datasets for the study area:
#   - wetland and deepwater polygons from the National Wetlands Inventory
#   - water polygons from Overture Maps (derived from OpenStreetMap)

library(logger)
library(sf)

source("analysis/constants.R")

#' Download National Wetlands Inventory polygons for the study area
#'
#' Source: US Fish and Wildlife Service National Wetlands Inventory (NWI)
#' Wetlands map service, layer 0, queried by bounding box. Keeps all wetland
#' types (`ATTRIBUTE`, `WETLAND_TYPE`); a later step selects pond candidates.
#' https://fwspublicservices.wim.usgs.gov/wetlandsmapservice/rest/services/Wetlands/MapServer/0
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns polygons that
#'   intersect it.
#' @return `out`, invisibly.
wetlands <- function(out, bbox) {
  # The service returns at most 500 features per request; the study area
  # bbox matched 7771 in November 2026. Request pages with resultOffset until
  # one comes back short. Ordering by OBJECTID keeps pages from overlapping.
  # Pages hold 250, not 500: the last features are large polygons, and in
  # November 2026 a 500-feature GeoJSON page over them returned HTTP 500,
  # while 250-feature pages succeeded (largest 24 MB). (GDAL's ESRIJSON
  # driver can page on its own, but it stopped at 7500 features after a
  # failed page without raising an error.)
  page_size <- 250
  url <- paste0(
    "https://fwspublicservices.wim.usgs.gov/wetlandsmapservice/rest/",
    "services/Wetlands/MapServer/0/query",
    "?geometry=",
    paste(bbox, collapse = ","),
    "&geometryType=esriGeometryEnvelope&inSR=4326",
    "&spatialRel=esriSpatialRelIntersects",
    "&outFields=*&outSR=4326&orderByFields=OBJECTID",
    "&resultRecordCount=",
    page_size,
    "&f=geojson"
  )
  pages <- list()
  repeat {
    offset <- length(pages) * page_size
    page <- st_read(paste0(url, "&resultOffset=", offset), quiet = TRUE)
    pages[[length(pages) + 1]] <- page
    if (nrow(page) < page_size) break
  }
  features <- do.call(rbind, pages)
  stopifnot(!anyDuplicated(features$OBJECTID))
  st_write(features, out, delete_dsn = TRUE, quiet = TRUE)
  invisible(out)
}

#' Download Overture Maps water polygons for the study area
#'
#' Source: Overture Maps Foundation, base theme, `water` type, release
#' 2026-10-21.0, read by bounding box from Overture's GeoParquet files with
#' the overtureR package. Overture's water data comes from OpenStreetMap
#' (`natural=water`, `water=*`, `waterway=*`). Use the same service as OmniWaterMask;
#' they rejected Overpass API as unreliable. Data is
#' (c) OpenStreetMap contributors, ODbL.
#' https://docs.overturemaps.org/schema/reference/base/water/
#'
#' Keeps polygons with subtype `pond`, `reservoir`, `lake` or `water` (the
#' catch-all for `natural=water` without a `water=*` type). A later step
#' selects pond candidates.
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns features that
#'   intersect it.
#' @return `out`, invisibly.
overture_water <- function(out, bbox) {
  # Pin the release so reruns return the same data; find newer releases with
  # overtureR::latest_overture_release(). In November 2026 the study area
  # bbox held 19461 water features, mostly streams (9712, lines) and
  # swimming pools (7704, subtype human_made).
  water <- overtureR::open_curtain(
    "water",
    spatial_filter = bbox,
    release = "2026-10-21.0",
    as_sf = TRUE
  )
  # 1091 polygons in November 2026: 303 pond, 168 reservoir (including 19
  # class basin), 12 lake, 608 water.
  keep <- water$subtype %in%
    c("pond", "reservoir", "lake", "water") &
    st_is(water, c("POLYGON", "MULTIPOLYGON"))
  features <- water[keep, ]
  features$name <- features$names$primary
  features <- features[, c(
    "id",
    "subtype",
    "class",
    "name",
    "is_intermittent",
    "is_salt"
  )]
  st_write(features, out, delete_dsn = TRUE, quiet = TRUE)
  invisible(out)
}

main <- function(args, bbox) {
  dataset <- args[[1]]
  out <- args[[2]]
  log_info("Downloading {dataset} to {out}")
  switch(
    dataset,
    wetlands = wetlands(out, bbox),
    overture_water = overture_water(out, bbox),
    stop(paste("unknown dataset:", dataset))
  )
}

if (sys.nframe() == 0) {
  main(commandArgs(trailingOnly = TRUE), study_bbox)
}
