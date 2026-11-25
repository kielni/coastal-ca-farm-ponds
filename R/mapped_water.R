# Download mapped water datasets for the study area:
#   - wetland and deepwater polygons from the National Wetlands Inventory (NWI)
#   - water polygons from Overture Maps (derived from OpenStreetMap)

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
  logger::log_info(
    "Loading National Wetlands Inventory polygons from ",
    "fwspublicservices.wim.usgs.gov"
  )
  # The service returns at most 500 features per request; request 100 at a time to
  # avoid server errors.
  # The study area bbox matched 7771 in November 2026. Request pages with resultOffset
  # until one comes back short. Ordering by OBJECTID keeps pages from overlapping.
  page_size <- 100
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
    logger::log_info(
      "\tloading from offset {offset}"
    )
    page <- sf::st_read(paste0(url, "&resultOffset=", offset), quiet = TRUE)
    pages[[length(pages) + 1]] <- page
    if (nrow(page) < page_size) break
  }
  features <- do.call(rbind, pages)
  stopifnot(!anyDuplicated(features$OBJECTID))
  sf::st_write(features, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(features)} wetland polygons to {out}")
  invisible(out)
}

#' OpenStreetMap URL for an Overture source record id
#'
#' Overture writes an OSM record id as a type letter (n node, w way,
#' r relation), the element id, and `@` with the element version, for
#' example "w100844190@1".
#'
#' @param record_id Character vector of OSM record ids; NA allowed.
#' @return Character vector of URLs such as
#'   https://www.openstreetmap.org/way/100844190, NA where `record_id` is NA.
osm_url <- function(record_id) {
  types <- c(n = "node", w = "way", r = "relation")
  type <- types[substr(record_id, 1, 1)]
  id <- sub("^[nwr](\\d+)@.*$", "\\1", record_id)
  ifelse(
    is.na(record_id),
    NA_character_,
    paste0("https://www.openstreetmap.org/", type, "/", id)
  )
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
#' `id` is Overture's GERS id, designed to stay stable across releases.
#' `osm_url` links the OpenStreetMap element behind each feature, from its
#' OpenStreetMap record in `sources`, so anyone can check its tags and
#' history or correct it in OSM; NA when no source is OpenStreetMap.
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns features that
#'   intersect it.
#' @return `out`, invisibly.
overture_water <- function(out, bbox) {
  logger::log_info(
    "Loading Overture Maps water features (release 2026-10-21.0) with overtureR"
  )
  # Pin the release so reruns return the same data. In November 2026 the study area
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
    sf::st_is(water, c("POLYGON", "MULTIPOLYGON"))
  features <- water[keep, ]
  features$name <- features$names$primary
  # sources holds one data frame per feature, one row per contributing
  # dataset; take the first OpenStreetMap record.
  record_ids <- vapply(
    features$sources,
    \(sources) {
      osm <- sources$record_id[sources$dataset == "OpenStreetMap"]
      if (length(osm) == 0) NA_character_ else osm[[1]]
    },
    character(1)
  )
  features$osm_url <- osm_url(record_ids)
  logger::log_info(
    "{sum(!is.na(features$osm_url))} of {nrow(features)} water polygons ",
    "have an OpenStreetMap source"
  )
  features <- features[, c(
    "id",
    "osm_url",
    "subtype",
    "class",
    "name",
    "is_intermittent",
    "is_salt"
  )]
  sf::st_write(features, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(features)} water polygons to {out}")
  invisible(out)
}
