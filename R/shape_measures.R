# Shape measures that help tell ponds from creeks and ditches in
# OmniWaterMask water areas

#' Elongation: length over width of each minimum rotated rectangle
#'
#' A round or square area scores near 1, a creek reach far above 1. The
#' bounding rectangle smooths over the stair-step outline of 0.6 m pixels.
#'
#' @param polygons `sf` or `sfc` polygons in a projected CRS.
#' @return Numeric vector, one value per polygon, 1 or more.
elongation <- function(polygons) {
  rectangles <- sf::st_minimum_rotated_rectangle(sf::st_geometry(polygons))
  vapply(
    rectangles,
    \(rectangle) {
      # The first three corners of the outer ring span the two side lengths.
      sides <- sqrt(rowSums(diff(rectangle[[1]][1:3, ])^2))
      max(sides) / min(sides)
    },
    numeric(1)
  )
}

#' Share of each area left after a morphological opening
#'
#' Shrinks each polygon by `r`, then grows it by `r` (`sf::st_buffer()`),
#' which removes every part narrower than `2 * r`: a pond keeps nearly all
#' of its area, a creek or ditch nearly none, and a pond with a creek
#' attached keeps the pond.
#'
#' Fills holes first and measures the outer outline only. Single non-water
#' pixels inside an area are holes, and shrinking erodes `r` around each
#' one, so a few scattered holes would remove a wide pond body.
#'
#' @param polygons `sf` or `sfc` POLYGON geometries in a projected CRS.
#' @param r Opening radius, in the CRS units (meters).
#' @return Numeric vector, one value per polygon, from 0 to about 1: area
#'   after opening over the area inside the outer outline.
open_frac <- function(polygons, r) {
  geometry <- sf::st_geometry(polygons)
  # The first ring of a POLYGON is its outer outline.
  filled <- sf::st_sfc(
    lapply(geometry, \(polygon) sf::st_polygon(polygon[1])),
    crs = sf::st_crs(geometry)
  )
  opened <- sf::st_buffer(sf::st_buffer(filled, -r), r)
  as.numeric(sf::st_area(opened) / sf::st_area(filled))
}

#' Format the min, quartiles and max of `x`, rounded, for the log
#'
#' @param x Numeric vector.
#' @return One string, values separated by commas.
quartiles <- function(x) {
  paste(round(quantile(x), 2), collapse = ", ")
}

#' Measure the shape of each OmniWaterMask water area of a minimum size
#'
#' Keeps the areas of `min_area` or more on farm and grazing land, so
#' visual review can tell ponds from creeks, ditches and other water.
#' Measures only; drops nothing else.
#'
#' @param polygons_file Path to farm_owm_water_polygons.gpkg (pond_maps
#'   layer farm_owm_water): water areas with `area_m2`, EPSG:26910.
#' @param min_area Smallest area to keep, in square meters (m²).
#' @return `sf` polygons of the kept areas with `elongation` and
#'   `open_frac` added.
owm_small_shapes <- function(polygons_file, min_area) {
  water <- sf::st_read(polygons_file, quiet = TRUE)
  ponds <- water[water$area_m2 >= min_area, ]
  ponds$elongation <- elongation(ponds)
  # 5 m drops strips under 10 m wide and keeps any compact shape > min_area
  ponds$open_frac <- open_frac(ponds, 5)
  logger::log_info(
    "{nrow(ponds)} areas of {min_area} m² or more; quartiles (min, 25%, median, 75%, max): ",
    "elongation {quartiles(ponds$elongation)}; ",
    "open_frac {quartiles(ponds$open_frac)}"
  )
  ponds
}

#' Scatter of elongation against open_frac, one dot per water area
#'
#' @param ponds `sf` polygons from `owm_small_shapes()`.
#' @param min_area The minimum area `owm_small_shapes()` kept, in square
#'   meters (m²), for the caption.
#' @return A ggplot.
plot_shapes_scatter <- function(ponds, min_area) {
  ggplot2::ggplot(
    ponds,
    ggplot2::aes(x = .data$open_frac, y = .data$elongation)
  ) +
    ggplot2::geom_point(alpha = 0.6, size = 1.2, color = "#1b9e77") +
    ggplot2::scale_y_log10() +
    ggplot2::labs(
      x = "Share of area left after opening (5 m)",
      y = "Elongation (length / width, log scale)",
      caption = sprintf(
        "OmniWaterMask water areas of %s m² or more on farm and grazing land (n = %d).",
        min_area,
        nrow(ponds)
      )
    ) +
    ggplot2::theme_minimal(base_size = 10) +
    ggplot2::theme(plot.caption = ggplot2::element_text(hjust = 0))
}
