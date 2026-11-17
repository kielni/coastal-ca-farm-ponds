# Study area bounding box, and downloads used to create study area polygons:
#   - county borders from US Census (via tigris)
#   - watersheds from Watershed Boundary Dataset
#   - farm and grazing land use areas from Farmland Mapping and Monitoring

#' Read the study area bounding box from the config file
#'
#' @param path Path to config/study_area.yml, which holds the values and
#'   their sources; edit them there.
#' @return `sf` bbox in the CRS the file names (EPSG:4326).
read_study_bbox <- function(path) {
  logger::log_info("Reading study bounding box from {path}")
  study_area <- yaml::read_yaml(path)
  with(
    study_area$study_bbox,
    sf::st_bbox(
      c(xmin = xmin, ymin = ymin, xmax = xmax, ymax = ymax),
      crs = crs
    )
  )
}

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
  county_names <- c("San Mateo", "Santa Cruz")
  logger::log_info(
    "Loading {paste(county_names, collapse = ' and ')} county borders from US ",
    "Census (tigris)"
  )
  ca <- tigris::counties(state = "CA", cb = TRUE, year = 2023)
  ca <- ca[ca$NAME %in% county_names, ]
  sf::st_write(ca, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(ca)} county borders to {out}")
  invisible(out)
}

#' Download Watershed Boundary Dataset HU12 polygons for the study area
#'
#' Source: USGS WBD map service, layer 6 (12-digit HU), queried by bounding
#' box. The service serves the current Watershed Boundary Dataset.
#' https://hydro.nationalmap.gov/arcgis/rest/services/wbd/MapServer
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns HU12 polygons that
#'   intersect it.
#' @return `out`, invisibly.
watersheds <- function(out, bbox) {
  logger::log_info(
    "Loading Watershed Boundary Dataset HU12 polygons from ",
    "hydro.nationalmap.gov"
  )
  # The service expects geometry as xmin,ymin,xmax,ymax (west,south,east,north).
  url <- paste0(
    "https://hydro.nationalmap.gov/arcgis/rest/services/wbd/MapServer/6/query",
    "?geometry=",
    paste(bbox, collapse = ","),
    "&geometryType=esriGeometryEnvelope&inSR=4326",
    "&spatialRel=esriSpatialRelIntersects",
    "&outFields=*&outSR=4326&f=geojson"
  )
  watersheds <- sf::st_read(url, quiet = TRUE)
  sf::st_write(watersheds, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(watersheds)} watersheds to {out}")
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
  logger::log_info(
    "Loading FMMP 2022 Important Farmland polygons from ",
    "gis.conservation.ca.gov"
  )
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
  farmland <- sf::st_read(url, quiet = TRUE)
  sf::st_write(farmland, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(farmland)} farmland polygons to {out}")
  invisible(out)
}
