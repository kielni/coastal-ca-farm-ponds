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
download_nwi_dataset <- function(out, bbox) {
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

#' Download NWI mapping project areas for the study area
#'
#' Source: NWI Data_Source map service, layer 3 ("Image Year"): one polygon
#' per mapping project, with the year (`IMAGE_YR`), date, scale and film
#' type of the imagery NWI mapped it from.
#' https://fwspublicservices.wim.usgs.gov/wetlandsmapservice/rest/services/Data_Source/MapServer/3
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns projects that
#'   intersect it.
#' @return `out`, invisibly.
download_nwi_projects <- function(out, bbox) {
  logger::log_info("Loading NWI mapping project areas (Image Year)")
  projects <- arcgis_request(
    paste0(
      "https://fwspublicservices.wim.usgs.gov/wetlandsmapservice/rest/",
      "services/Data_Source/MapServer/3"
    ),
    bbox
  ) |>
    httr2::req_perform() |>
    httr2::resp_body_string() |>
    sf::st_read(quiet = TRUE)
  sf::st_write(projects, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(projects)} NWI project areas to {out}")
  invisible(out)
}

#' Write NWI metadata
#'
#' Match each pond to the NWI ponds and lakes that intersect its outline;
#' keeps the largest.
#' Decode the NWI `ATTRIBUTE` code (Cowardin classification) into plain English.
#'
#' Get image year from the NWI project area  containing the pond's representative point.
#' Keeps the most recent year.
#'
#' @param out Path for the output CSV.
#' @param ponds_file Path to pond_candidates_filtered.gpkg
#'   ([filter_pond_candidates()]).
#' @param wetlands_file Path to farm_wetlands.gpkg: NWI ponds and lakes on
#'   farm and grazing land.
#' @param projects_file Path to the NWI project areas (`download_nwi_projects()`).
#' @return `out`. Writes one row per pond with an NWI match: `pond_id`,
#'   `nwi_id`, `nwi_code`, `nwi_type` and `nwi_image_year`.
write_nwi_metadata <- function(out, ponds_file, wetlands_file, projects_file) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  wetlands <- sf::st_read(wetlands_file, quiet = TRUE) |>
    sf::st_transform(sf::st_crs(ponds))
  wetlands <- dplyr::mutate(
    wetlands,
    nwi_area_m2 = as.numeric(sf::st_area(wetlands))
  )
  projects <- sf::st_read(projects_file, quiet = TRUE) |>
    sf::st_transform(sf::st_crs(ponds))

  # from https://www.fws.gov/program/national-wetlands-inventory/classification-codes
  regimes <- c(
    A = "temporarily flooded",
    B = "seasonally saturated",
    C = "seasonally flooded",
    E = "seasonally flooded/saturated",
    F = "semipermanently flooded",
    G = "intermittently exposed",
    H = "permanently flooded",
    J = "intermittently flooded",
    K = "artificially flooded"
  )
  modifiers <- c(
    b = "beaver",
    d = "partly drained",
    f = "farmed",
    h = "impounded",
    r = "artificial substrate",
    s = "spoil",
    x = "excavated"
  )
  # A code reads system, class, water regime, then modifier: PUBHh is
  #   - palustrine (P)
  #   - unconsolidated bottom (UB)
  #   - permanently flooded (H),
  #  -  impounded (h)
  # The pattern captures the regime and modifier letters.
  code_pattern <- "^[A-Z][0-9]?[A-Z]{2}[0-9]?([A-Z]?)([a-z]*)"

  classification <- ponds |>
    sf::st_join(
      dplyr::select(wetlands, OBJECTID, ATTRIBUTE, nwi_area_m2),
      join = sf::st_intersects,
      left = FALSE
    ) |>
    sf::st_drop_geometry() |>
    dplyr::slice_max(nwi_area_m2, by = pond_id, n = 1, with_ties = FALSE) |>
    dplyr::mutate(
      regime_letter = sub(code_pattern, "\\1", ATTRIBUTE),
      modifier_letter = sub(code_pattern, "\\2", ATTRIBUTE),
      regime = regimes[regime_letter],
      modifier = modifiers[modifier_letter],
      nwi_type = dplyr::if_else(
        is.na(modifier),
        regime,
        paste(regime, modifier, sep = ", ")
      )
    )
  # Codes can stack modifiers (for example "hx"), but the farm ponds' codes
  # (PABH, PUBHh, PUSCx, ...) have at most one, so the lookup takes one
  # letter; stop if that changes.
  stopifnot(
    "an NWI code has more than one modifier letter" = all(
      nchar(classification$modifier_letter) <= 1
    )
  )
  classification <- classification |>
    dplyr::select(
      pond_id,
      nwi_id = OBJECTID,
      nwi_code = ATTRIBUTE,
      nwi_type
    )

  image_years <- ponds |>
    sf::st_point_on_surface() |>
    sf::st_join(dplyr::select(projects, IMAGE_YR), left = FALSE) |>
    sf::st_drop_geometry() |>
    dplyr::summarise(
      projects = dplyr::n(),
      nwi_image_year = max(IMAGE_YR),
      .by = pond_id
    )
  logger::log_info(
    "{sum(image_years$projects > 1)} ponds lie in more than one NWI project ",
    "area; kept the most recent image year"
  )

  classification <- classification |>
    dplyr::left_join(
      dplyr::select(image_years, pond_id, nwi_image_year),
      by = "pond_id"
    )
  logger::log_info(
    "{nrow(classification)} of {nrow(ponds)} ponds match an NWI pond or lake"
  )
  write_csv(classification, out)
}

#' Select NWI ponds and lakes on farm and grazing land
#'
#' Repair invalid NWI polygons and clip them to the coastal zone. The raw
#' download has 32 self-intersecting polygons.
#'
#' Keep ponds and lakes (`WETLAND_TYPE` "Freshwater Pond" or "Lake") of all
#' sizes.
#'
#' Keep a pond when its representative point falls inside an FMMP farmland
#' or grazing polygon.
#'
#' @param out Path for the output GeoPackage.
#' @param wetlands_file Path to the raw NWI GeoPackage from
#'   [download_nwi_dataset()].
#' @param coastal_file Path to the coastal zone GeoPackage from
#'   [build_coastal_zone()].
#' @param farmland_file Path to the coastal farmland GeoPackage from
#'   [build_coastal_farmland()].
#' @return `out`. Writes NWI polygons with their attributes, `pond_id` and
#'   `area_m2`, in EPSG:26910.
build_farm_wetlands <- function(
  out,
  wetlands_file,
  coastal_file,
  farmland_file
) {
  ponds <- sf::st_read(wetlands_file, quiet = TRUE) |>
    dplyr::filter(WETLAND_TYPE %in% c("Freshwater Pond", "Lake")) |>
    sf::st_transform(26910) |>
    sf::st_make_valid() |>
    clip_polygons(sf::st_read(coastal_file, quiet = TRUE))
  farm <- sf::st_read(farmland_file, quiet = TRUE) |>
    dplyr::filter(land_use != "water")
  points <- sf::st_point_on_surface(sf::st_geometry(ponds))
  on_farm <- lengths(sf::st_within(points, farm)) > 0
  farm_ponds <- ponds[on_farm, ]
  farm_ponds <- farm_ponds |>
    dplyr::mutate(
      pond_id = make_pond_id(points[on_farm]),
      # NWI ACRES and Shape_Area describe the unclipped polygon, and
      # Shape_Area is in the map service's units; measure the clipped one.
      area_m2 = round(as.numeric(sf::st_area(farm_ponds)), 2),
      .before = 1
    ) |>
    sf::st_cast("MULTIPOLYGON")
  logger::log_info(
    "Kept {nrow(farm_ponds)} of {nrow(ponds)} NWI ponds and lakes on farm ",
    "and grazing land"
  )
  write_gpkg(farm_ponds, out)
}

#' Keep NWI farm ponds and lakes of a minimum size
#'
#' @param out Path for the output GeoPackage.
#' @param farm_wetlands_file Path to the farm wetlands GeoPackage from
#'   [build_farm_wetlands()], with `area_m2`.
#' @param min_area Smallest area to keep, in square meters (m²).
#' @return `out`. Writes the kept polygons in EPSG:26910.
filter_farm_wetlands <- function(out, farm_wetlands_file, min_area) {
  ponds <- sf::st_read(farm_wetlands_file, quiet = TRUE)
  kept <- dplyr::filter(ponds, area_m2 >= min_area)
  logger::log_info(
    "Kept {nrow(kept)} of {nrow(ponds)} NWI farm ponds and lakes of ",
    "{min_area} m² or more"
  )
  write_gpkg(kept, out)
}
