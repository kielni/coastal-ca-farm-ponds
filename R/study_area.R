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
download_county_borders <- function(out) {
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
download_watershed_boundaries <- function(out, bbox) {
  logger::log_info(
    "Loading Watershed Boundary Dataset HU12 polygons from ",
    "hydro.nationalmap.gov"
  )
  watersheds <- arcgis_request(
    "https://hydro.nationalmap.gov/arcgis/rest/services/wbd/MapServer/6",
    bbox
  ) |>
    httr2::req_perform() |>
    httr2::resp_body_string() |>
    sf::st_read(quiet = TRUE)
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
download_fmmp_farmland <- function(out, bbox) {
  logger::log_info(
    "Loading FMMP 2022 Important Farmland polygons from ",
    "gis.conservation.ca.gov"
  )
  # The service returns at most 2000 features per request; the study area
  # bbox returned 1484 in November 2026.
  farmland <- arcgis_request(
    paste0(
      "https://gis.conservation.ca.gov/server/rest/services/DLRP/",
      "CaliforniaImportantFarmland_2022/MapServer/0"
    ),
    bbox
  ) |>
    httr2::req_perform() |>
    httr2::resp_body_string() |>
    sf::st_read(quiet = TRUE)
  sf::st_write(farmland, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(farmland)} farmland polygons to {out}")
  invisible(out)
}

#' Build the study area box: Half Moon Bay to Santa Cruz, across the counties
#'
#' - north: Half Moon Bay city point + 1000 m
#' - south: Santa Cruz city point - 3000 m, so the box includes the coast
#'   southwest of the city (Westside, Lighthouse Point), which curves south
#'   of the city point
#' - west and east: San Mateo and Santa Cruz county extent + 1000 m
#'
#' Builds the box in EPSG:26910 (meters), so the north and south edges
#' follow UTM grid lines rather than lines of latitude.
#'
#' @param out Path for the output GeoPackage.
#' @param config Path to config/study_area.yml, which holds the city
#'   internal points (NAD83, EPSG:4269).
#' @param counties_file Path to the county borders GeoPackage.
#' @return `out`. Writes one polygon in EPSG:26910.
build_study_area_boundary <- function(out, config, counties_file) {
  study_area <- yaml::read_yaml(config)
  # Census Gazetteer city points are NAD83 (EPSG:4269).
  cities <- sf::st_sfc(
    sf::st_point(c(study_area$half_moon_bay$lng, study_area$half_moon_bay$lat)),
    sf::st_point(c(study_area$santa_cruz$lng, study_area$santa_cruz$lat)),
    crs = 4269
  ) |>
    sf::st_transform(26910) |>
    sf::st_coordinates()
  counties <- sf::st_read(counties_file, quiet = TRUE) |>
    sf::st_transform(26910) |>
    sf::st_bbox()
  box <- sf::st_bbox(
    c(
      xmin = counties[["xmin"]] - 1000,
      ymin = cities[2, "Y"] - 3000,
      xmax = counties[["xmax"]] + 1000,
      ymax = cities[1, "Y"] + 1000
    ),
    crs = 26910
  )
  sf::st_sf(name = "study area boundary", geometry = sf::st_as_sfc(box)) |>
    write_gpkg(out)
}

#' Build the coastal zone: between the Pacific coast and the Coast Range
#'
#' Select HU12 watersheds in HU8 subbasins that drain to the Pacific,
#' dissolve into one polygon. Clip to the shoreline-clipped county polygons,
#' then to the study area.
#'
#' Every HU12 in these two HU8s drains to OCEAN through its `tohuc` chain;
#' HU8s 18050003 and 18050004 drain to San Francisco Bay.
#'
#' @param out Path for the output GeoPackage.
#' @param watersheds_file Path to the WBD HU12 GeoPackage.
#' @param counties_file Path to the county borders GeoPackage.
#' @param box_file Path to the study area box GeoPackage from
#'   [build_study_area_boundary()].
#' @return `out`. Writes the coastal zone polygon in EPSG:26910.
build_coastal_zone <- function(out, watersheds_file, counties_file, box_file) {
  hu12 <- sf::st_read(watersheds_file, quiet = TRUE)
  coastal <- hu12 |>
    # HU8 subbasins that drain to the Pacific: San Francisco Coastal South
    # (18050006) and San Lorenzo-Soquel (18060015).
    dplyr::filter(stringr::str_starts(huc12, "18050006|18060015")) |>
    sf::st_transform(26910)
  counties <- sf::st_read(counties_file, quiet = TRUE) |>
    sf::st_transform(26910)
  zone <- sf::st_sf(
    name = "study area boundary",
    geometry = sf::st_union(coastal)
  ) |>
    clip_polygons(counties) |>
    clip_polygons(sf::st_read(box_file, quiet = TRUE))
  logger::log_info(
    "Dissolved {nrow(coastal)} of {nrow(hu12)} HU12s into the coastal zone"
  )
  write_gpkg(zone, out)
}

#' Select farm, grazing, and water in the study area, from FMMP 2022
#'
#' Keep the  FMMP Important Farmland polygons and attributes.
#' Add a `land_use` column to groups the categories into:
#'
#' - farmland: Prime (P), Statewide Importance (S), Unique (U), and Local
#'   Importance (L)
#' - grazing: Grazing Land (G)
#' - water: Water (W)
#'
#' Drop Urban and Built-up Land (D) and Other Land (X), then clips to the
#' coastal zone.
#'
#' @param out Path for the output GeoPackage.
#' @param fmmp_file Path to the raw FMMP GeoPackage from
#'   [download_fmmp_farmland()].
#' @param coastal_file Path to the coastal zone GeoPackage from
#'   [build_coastal_zone()].
#' @return `out`. Writes `sf` polygons in EPSG:26910.
build_coastal_farmland <- function(out, fmmp_file, coastal_file) {
  fmmp <- sf::st_read(fmmp_file, quiet = TRUE)
  kept <- fmmp |>
    dplyr::mutate(
      land_use = dplyr::case_when(
        polygon_ty %in% c("P", "S", "U", "L") ~ "farmland",
        polygon_ty == "G" ~ "grazing",
        polygon_ty == "W" ~ "water"
      )
    ) |>
    dplyr::filter(!is.na(land_use)) |>
    sf::st_transform(26910)
  clipped <- clip_polygons(kept, sf::st_read(coastal_file, quiet = TRUE)) |>
    sf::st_cast("MULTIPOLYGON")
  logger::log_info(
    "Kept {nrow(kept)} of {nrow(fmmp)} FMMP polygons in listed categories; ",
    "{nrow(clipped)} after clipping to the coastal zone"
  )
  write_gpkg(clipped, out)
}
