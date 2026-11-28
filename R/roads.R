#' Download Overture Maps road segments for the study area.
#'
#' Source: Overture Maps Foundation, transportation theme, `segment` type,
#' read by bounding box with the overtureR package. Overture roads come from
#' OpenStreetMap, including public streets and
#'   - `track` (farm and fire roads)
#'   - `service`:
#'   - `unclassified`
#'   - `path`
#' Data is (c) OpenStreetMap contributors, ODbL.
#' https://docs.overturemaps.org/schema/reference/transportation/segment/
#'
#' Keep segments with subtype `road`; drop rail and water segments.
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the query returns segments that
#'   intersect it.
#' @return `out`. Writes `id` (Overture GERS id), `class` and `name`.
download_overture_roads <- function(out, bbox) {
  logger::log_info("Loading Overture road segments")
  # Pin the release so reruns return the same data
  segments <- overtureR::open_curtain(
    "segment",
    spatial_filter = bbox,
    release = "2026-10-21.0",
    as_sf = TRUE
  )
  roads <- segments |>
    dplyr::filter(subtype == "road") |>
    dplyr::mutate(name = names$primary) |>
    dplyr::select(id, class, name)
  logger::log_info(
    "Kept {nrow(roads)} road segments of {nrow(segments)} segments"
  )
  write_gpkg(roads, out)
}

# Overture road classes (OpenStreetMap highway tags) that vehicles use, in
# groups for the catalog. Trails (path, footway, bridleway, cycleway,
# pedestrian, steps) and "unknown" are left out.
road_groups <- dplyr::tribble(
  ~class          , ~road_group  ,
  "motorway"      , "highway"    ,
  "trunk"         , "highway"    ,
  "primary"       , "major road" ,
  "secondary"     , "major road" ,
  "tertiary"      , "major road" ,
  "unclassified"  , "local road" ,
  "residential"   , "local road" ,
  "living_street" , "local road" ,
  "service"       , "local road" ,
  "track"         , "farm track"
)

#' Write each pond's distance to the nearest road, from the pond edge.
#'
#' Measures to roads in `road_groups` only, so trails don't count as road
#' access.
#'
#' @param out Path for the output CSV file.
#' @param ponds_file Path to the filtered ponds GeoPackage, with `pond_id`,
#'   in EPSG:26910.
#' @param roads_file Path to the GeoPackage from [download_overture_roads()].
#' @return `out`. Writes one row per pond: `pond_id`, `road_distance_m`,
#'   `road_id` (Overture GERS id), `road_class` and `road_group`.
write_road_distance <- function(out, ponds_file, roads_file) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  roads <- sf::st_read(roads_file, quiet = TRUE) |>
    dplyr::inner_join(road_groups, by = "class") |>
    sf::st_transform(sf::st_crs(ponds))
  nearest <- roads[sf::st_nearest_feature(ponds, roads), ]
  distance <- dplyr::tibble(
    pond_id = ponds$pond_id,
    road_distance_m = as.numeric(
      sf::st_distance(ponds, nearest, by_element = TRUE)
    ),
    road_id = nearest$id,
    road_class = nearest$class,
    road_group = nearest$road_group
  )
  logger::log_info(
    "Median distance to a road: {round(median(distance$road_distance_m))} m ",
    "for {nrow(distance)} ponds"
  )
  write_csv(distance, out)
}
