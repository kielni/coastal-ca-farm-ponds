# Compare OmniWaterMask ponds with existing maps: Overture Maps water and NWI.

#' Download Overture Maps water polygons on farm and grazing land.
#'
#' Source: Overture Maps Foundation, base theme, `water` type, read by
#' bounding box with the overtureR package. Overture water comes from
#' OpenStreetMap; OmniWaterMask reads the same type to guide its water
#' detection. Data is (c) OpenStreetMap contributors, ODbL.
#' https://docs.overturemaps.org/schema/reference/base/water/
#'
#' Keep polygons of subtype `pond`, `reservoir`, `lake` and `water` (the
#' catch-all); drop streams (lines) and swimming pools (`human_made`). Then
#' apply the rules for NWI farm ponds:
#'   - clip to the coastal zone
#'   - keep a polygon when its representative point falls inside an FMMP
#'     farmland or grazing polygon
#'   - keep polygons of `min_area` or more
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns features that
#'   intersect it.
#' @param coastal_file Path to the coastal zone GeoPackage from
#'   [build_coastal_zone()].
#' @param farmland_file Path to the coastal farmland GeoPackage from
#'   [build_coastal_farmland()].
#' @param min_area Smallest area to keep, in square meters (m²).
#' @return `out`. Writes polygons in EPSG:26910 with `pond_id`, `area_m2`,
#'   `id` (Overture GERS id), `subtype`, `class`, `name`, `is_intermittent`
#'   and `is_salt`.
download_farm_overture_water <- function(
  out,
  bbox,
  coastal_file,
  farmland_file,
  min_area
) {
  logger::log_info("Loading Overture water features")
  # Pin the release so reruns return the same data
  water <- overtureR::open_curtain(
    "water",
    spatial_filter = bbox,
    release = "2026-10-21.0",
    as_sf = TRUE
  )
  polygons <- water |>
    dplyr::filter(
      subtype %in% c("pond", "reservoir", "lake", "water"),
      sf::st_is(geometry, c("POLYGON", "MULTIPOLYGON"))
    ) |>
    dplyr::mutate(name = names$primary) |>
    dplyr::select(id, subtype, class, name, is_intermittent, is_salt) |>
    sf::st_transform(26910) |>
    sf::st_make_valid() |>
    clip_polygons(sf::st_read(coastal_file, quiet = TRUE))
  farm <- sf::st_read(farmland_file, quiet = TRUE) |>
    dplyr::filter(land_use != "water")
  points <- sf::st_point_on_surface(sf::st_geometry(polygons))
  on_farm <- lengths(sf::st_within(points, farm)) > 0
  farm_water <- polygons[on_farm, ] |>
    dplyr::mutate(
      pond_id = make_pond_id(points[on_farm]),
      area_m2 = round(as.numeric(sf::st_area(geometry)), 2),
      .before = 1
    ) |>
    dplyr::filter(area_m2 >= min_area) |>
    sf::st_cast("MULTIPOLYGON")
  logger::log_info(
    "Kept {nrow(farm_water)} of {nrow(water)} Overture water features: ",
    "{nrow(polygons)} pond and lake polygons in the coastal zone, ",
    "{sum(on_farm)} on farm and grazing land, {nrow(farm_water)} of ",
    "{min_area} m² or more"
  )
  write_gpkg(farm_water, out)
}

#' Count OmniWaterMask ponds that Overture and NWI already map.
#'
#' Keep the filtered ponds that OmniWaterMask detected (`sources` "both" or
#' "OWM only") and drop ponds whose latest rating is "not_pond". A pond
#' matches Overture when it intersects an Overture polygon; it matches NWI
#' when its `sources` is "both".
#'
#' @param out Path for the output CSV file.
#' @param ponds_file Path to the filtered ponds GeoPackage, with `pond_id`
#'   and `sources`, in EPSG:26910.
#' @param overture_file Path to the GeoPackage from
#'   [download_farm_overture_water()].
#' @param ratings_file Path to the ratings CSV the review app writes.
#' @return `out`. Writes `group` and `ponds`, one row per group:
#'   - "OWM, Overture and NWI", "OWM and Overture", "OWM and NWI" and
#'     "OWM only" count OmniWaterMask ponds
#'   - "Overture only" counts Overture polygons that touch no
#'     OmniWaterMask pond
write_owm_vs_mapped <- function(out, ponds_file, overture_file, ratings_file) {
  not_ponds <- read_latest_ratings(ratings_file) |>
    dplyr::filter(rating == "not_pond")
  ponds <- sf::st_read(ponds_file, quiet = TRUE) |>
    dplyr::filter(
      sources %in% c("both", "OWM only"),
      !pond_id %in% not_ponds$pond_id
    )
  overture <- sf::st_read(overture_file, quiet = TRUE)
  overture_per_pond <- lengths(sf::st_intersects(ponds, overture))
  ponds_per_overture <- lengths(sf::st_intersects(overture, ponds))
  logger::log_info(
    "{sum(overture_per_pond > 1)} OWM ponds touch more than one Overture ",
    "polygon; {sum(ponds_per_overture > 1)} Overture polygons touch more ",
    "than one OWM pond"
  )
  in_overture <- overture_per_pond > 0
  in_nwi <- ponds$sources == "both"
  counts <- dplyr::tibble(
    group = c(
      "OWM, Overture and NWI",
      "OWM and Overture",
      "OWM and NWI",
      "OWM only",
      "Overture only"
    ),
    ponds = c(
      sum(in_overture & in_nwi),
      sum(in_overture & !in_nwi),
      sum(!in_overture & in_nwi),
      sum(!in_overture & !in_nwi),
      sum(ponds_per_overture == 0)
    )
  )
  logger::log_info(
    "{nrow(ponds)} OWM ponds, {nrow(overture)} Overture polygons"
  )
  write_csv(counts, out)
}
