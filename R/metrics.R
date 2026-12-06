# Metrics for NWI and OmniWaterMask (OWM) ponds: shape measures and mean
# NDWI per source, the pond candidates both sources merge into, and charts
# of both.

# Sources, in the order every chart and table shows them
metric_sources <- c("NWI", "OWM")

#' Elongation: length over width of each minimum rotated rectangle
#'
#' A round or square area scores near 1, a creek reach far above 1. The
#' bounding rectangle smooths over the stair-step outline of 0.6 m pixels.
#'
#' @param polygons `sf` or `sfc` polygons in a projected CRS.
#' @return Numeric vector, one value per polygon, 1 or more.
elongation <- function(polygons) {
  rectangles <- sf::st_minimum_rotated_rectangle(sf::st_geometry(polygons))
  purrr::map_dbl(rectangles, \(rectangle) {
    # The first three corners of the outer ring span the two side lengths.
    sides <- sqrt(rowSums(diff(rectangle[[1]][1:3, ])^2))
    max(sides) / min(sides)
  })
}

#' Share of each area left after a morphological opening
#'
#' Shrink each polygon by `r`, then grow it by `r` (`sf::st_buffer()`),
#' which removes every part narrower than `2 * r`.
#' A pond keeps nearly all of its area, a creek or ditch nearly none.
#'
#' Fill holes first and measures the outer outline only. Single non-water
#' pixels inside an area are holes, and shrinking erodes `r` around each
#' one, so a few scattered holes would remove a wide pond body.
#'
#' @param polygons `sf` or `sfc` POLYGON geometries in a projected CRS.
#' @param r Opening radius, in the CRS units (meters).
#' @return Numeric vector, one value per polygon, from 0 to about 1: area
#'   after opening over the area inside the outer outline.
share_after_opening <- function(polygons, r) {
  geometry <- sf::st_geometry(polygons)
  # The first ring of a POLYGON is its outer outline.
  filled <- sf::st_sfc(
    purrr::map(geometry, \(polygon) sf::st_polygon(polygon[1])),
    crs = sf::st_crs(geometry)
  )
  opened <- sf::st_buffer(sf::st_buffer(filled, -r), r)
  as.numeric(sf::st_area(opened) / sf::st_area(filled))
}

#' Calculate mean NDWI and mean NIR over the NAIP cells inside each polygon
#'
#' Use cells whose centers lie inside the polygon. Compute NDWI
#' (green - NIR) / (green + NIR) per cell, then average.
#'
#' @param polygons `sf` polygons in the raster's CRS (EPSG:26910).
#' @param naip `SpatRaster` with NAIP bands red, green, blue, NIR.
#' @return Data frame with `mean_ndwi` and `mean_nir`, one row per polygon,
#'   in the order of `polygons`.
mean_ndwi_nir <- function(polygons, naip) {
  # Columns: ID (the polygon's row number), then red, green, blue, NIR.
  values <- terra::extract(naip, terra::vect(polygons))
  green <- values[[3]]
  nir <- values[[5]]
  ndwi <- (green - nir) / (green + nir)
  data.frame(
    mean_ndwi = as.numeric(tapply(ndwi, values$ID, mean, na.rm = TRUE)),
    mean_nir = as.numeric(tapply(nir, values$ID, mean, na.rm = TRUE))
  )
}

#' Write elongation, share after opening, mean NDWI, and mean NIR for ponds.
#'
#' Measure `elongation` and `share_after_opening` on each pond's largest
#' part: NWI polygons are MULTIPOLYGON, and `share_after_opening()` reads
#' one outer ring. Average NDWI and NIR over the whole pond.
#'
#' @param out Path for the output CSV.
#' @param ponds_file Path to a farm pond GeoPackage of `min_area` or more,
#'   with `pond_id` and `area_m2`, in EPSG:26910.
#' @param naip_vrt Path to the NAIP VRT mosaic.
#' @param opening_radius Radius for `share_after_opening()`, in meters.
#' @return `out`. Writes one row per pond: `pond_id`, `area_m2`,
#'   `elongation`, `share_after_opening`, `mean_ndwi` and `mean_nir`.
write_metrics <- function(out, ponds_file, naip_vrt, opening_radius) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  stopifnot(
    "two ponds share a pond_id (points within 10 m)" = !any(duplicated(
      ponds$pond_id
    ))
  )
  parts <- ponds |>
    dplyr::select(pond_id) |>
    sf::st_cast("POLYGON", warn = FALSE)
  largest <- parts |>
    dplyr::mutate(part_area = as.numeric(sf::st_area(parts))) |>
    dplyr::slice_max(part_area, by = pond_id, n = 1, with_ties = FALSE)
  largest <- largest[match(ponds$pond_id, largest$pond_id), ]
  means <- mean_ndwi_nir(ponds, terra::rast(naip_vrt))
  metrics <- data.frame(
    pond_id = ponds$pond_id,
    area_m2 = ponds$area_m2,
    elongation = elongation(largest),
    share_after_opening = share_after_opening(largest, opening_radius),
    mean_ndwi = means$mean_ndwi,
    mean_nir = means$mean_nir
  )
  logger::log_info(
    "{nrow(metrics)} ponds in {ponds_file}; median elongation ",
    "{round(median(metrics$elongation), 2)}, share_after_opening ",
    "{round(median(metrics$share_after_opening), 2)}, mean NDWI ",
    "{round(median(metrics$mean_ndwi), 3)}"
  )
  write_csv(metrics, out)
}


#' Merge NWI and OWM ponds into pond candidates, with source and metrics
#'
#' Merge intersecting outlines into one pond. Keep the OWM outline since it
#' is from newer imagery.
#'
#' @param out Path for the output GeoPackage.
#' @param nwi_file,owm_file Paths to the NWI and OWM farm pond GeoPackages
#'   of `min_area` or more, with `pond_id` and `area_m2`.
#' @param nwi_metrics_file,owm_metrics_file Paths to their CSVs from
#'   [write_metrics()].
#' @return `out`. Writes polygons in EPSG:26910 with `pond_id`, `sources`,
#'   `geometry_source` ("NWI" or "OWM"), `area_m2` (of the kept outline),
#'   `elongation`, `share_after_opening`, `mean_ndwi` and `mean_nir`.
build_pond_candidates <- function(
  out,
  nwi_file,
  owm_file,
  nwi_metrics_file,
  owm_metrics_file
) {
  polygons <- dplyr::bind_rows(
    sf::st_read(nwi_file, quiet = TRUE) |>
      dplyr::select(pond_id, area_m2) |>
      dplyr::mutate(source = "NWI"),
    sf::st_read(owm_file, quiet = TRUE) |>
      dplyr::select(pond_id, area_m2) |>
      dplyr::mutate(source = "OWM")
  )
  # Dissolve every outline, then split into separate polygons: each one is a
  # pond, and the outlines inside it are the ones that merged.
  merged <- sf::st_union(polygons) |> sf::st_cast("POLYGON")
  kept <- polygons |>
    dplyr::mutate(
      pond = purrr::map_int(sf::st_intersects(polygons, merged), \(i) i[[1]])
    ) |>
    dplyr::group_by(pond) |>
    dplyr::mutate(
      sources = dplyr::case_when(
        all(c("NWI", "OWM") %in% source) ~ "both",
        "NWI" %in% source ~ "NWI only",
        .default = "OWM only"
      ),
      geometry_source = if ("OWM" %in% source) "OWM" else "NWI"
    ) |>
    dplyr::ungroup() |>
    # Keep only the outlines of the chosen source.
    dplyr::filter(source == geometry_source)

  largest <- kept |>
    sf::st_drop_geometry() |>
    dplyr::mutate(outlines = dplyr::n(), .by = pond) |>
    dplyr::slice_max(area_m2, by = pond, n = 1, with_ties = FALSE) |>
    dplyr::select(pond, pond_id, source, sources, geometry_source, outlines)
  metrics <- dplyr::bind_rows(
    dplyr::mutate(
      readr::read_csv(nwi_metrics_file, show_col_types = FALSE),
      source = "NWI"
    ),
    dplyr::mutate(
      readr::read_csv(owm_metrics_file, show_col_types = FALSE),
      source = "OWM"
    )
  ) |>
    dplyr::select(-area_m2)
  candidates <- kept |>
    dplyr::group_by(pond) |>
    # summarise() unions the kept outlines of each pond.
    dplyr::summarise(.groups = "drop") |>
    dplyr::left_join(largest, by = "pond") |>
    dplyr::left_join(metrics, by = c("pond_id", "source"))
  candidates <- candidates |>
    dplyr::mutate(area_m2 = round(as.numeric(sf::st_area(candidates)), 2)) |>
    dplyr::select(
      pond_id,
      sources,
      geometry_source,
      area_m2,
      elongation,
      share_after_opening,
      mean_ndwi,
      mean_nir
    )
  stopifnot(
    "two ponds share a pond_id (points within 10 m)" = !any(duplicated(
      candidates$pond_id
    ))
  )
  counts <- table(candidates$sources)
  logger::log_info(
    "{nrow(candidates)} pond candidates: {counts[['both']]} both, ",
    "{counts[['NWI only']]} NWI only, {counts[['OWM only']]} OWM only; ",
    "{sum(largest$outlines > 1)} keep more than one outline and take the ",
    "largest one's metrics"
  )
  write_gpkg(candidates, out)
}

#' Keep the pond candidates based on metric thesholds
#'
#' @param out Path for the output GeoPackage.
#' @param candidates_file Path to the GeoPackage from
#'   [build_pond_candidates()].
#' @param max_elongation Largest `elongation` to keep.
#' @param min_ndwi Smallest `mean_ndwi` to keep.
#' @param min_share_after_opening Smallest `share_after_opening` to keep.
#' @return `out`. Writes the candidates with `elongation` of
#'   `max_elongation` or less, `mean_ndwi` of `min_ndwi` or more and
#'   `share_after_opening` of `min_share_after_opening` or more.
filter_pond_candidates <- function(
  out,
  candidates_file,
  max_elongation,
  min_ndwi,
  min_share_after_opening
) {
  candidates <- sf::st_read(candidates_file, quiet = TRUE)
  kept <- dplyr::filter(
    candidates,
    elongation <= max_elongation,
    mean_ndwi >= min_ndwi,
    share_after_opening >= min_share_after_opening
  )
  counts <- table(kept$sources)
  logger::log_info(
    "elongation <= {max_elongation}, mean NDWI >= {min_ndwi} and ",
    "share_after_opening >= {min_share_after_opening} keep ",
    "{nrow(kept)} of {nrow(candidates)} pond candidates: ",
    "{counts[['both']]} both, {counts[['NWI only']]} NWI only, ",
    "{counts[['OWM only']]} OWM only"
  )
  write_gpkg(kept, out)
}

#' Write a dot strip chart for each metric, the area agreement chart, and
#' the threshold counts
#'
#' A strip compares ponds from NWI and OWM; a pond in both sources appears
#' in both rows. Mean NIR gets no chart: it doesn't separate ponds from
#' other water.
#'
#' @param nwi_metrics_file,owm_metrics_file Paths to the CSVs from
#'   [write_metrics()].
#' @param candidates_file Path to the GeoPackage from
#'   [build_pond_candidates()], for the area agreement chart.
#' @param max_elongation,min_ndwi,min_share_after_opening The pond rule
#'   thresholds, drawn on the elongation and share after opening strips.
#' @param opening_radius Radius [write_metrics()] used for
#'   `share_after_opening`, in meters, for the chart title.
#' @return Paths of the charts (`metric_strip_<metric>.png` and
#'   `area_agreement.png`) and the counts (`threshold_counts.csv`).
write_charts <- function(
  nwi_metrics_file,
  owm_metrics_file,
  candidates_file,
  max_elongation,
  min_ndwi,
  min_share_after_opening,
  opening_radius
) {
  values <- dplyr::bind_rows(
    dplyr::mutate(
      readr::read_csv(nwi_metrics_file, show_col_types = FALSE),
      source = "NWI"
    ),
    dplyr::mutate(
      readr::read_csv(owm_metrics_file, show_col_types = FALSE),
      source = "OWM"
    )
  ) |>
    dplyr::mutate(source = factor(source, metric_sources))

  elongation_chart <- write_metric_strip(
    "data/figures/metric_strip_elongation.png",
    values,
    "elongation",
    title = "Elongation",
    axis = "Elongation (length ÷ width, log scale)",
    # Breaks at round values (1, 3, 10, ...), so the axis shows actual
    # values rather than log10 numbers.
    x_scale = ggplot2::scale_x_continuous(
      transform = "log10",
      breaks = scales::breaks_log(),
      labels = scales::label_comma()
    ),
    threshold = max_elongation
  )
  share_chart <- write_metric_strip(
    "data/figures/metric_strip_share_after_opening.png",
    values,
    "share_after_opening",
    title = sprintf("Share left after %s m opening", opening_radius),
    axis = sprintf("Area left after a %s m opening (%%)", opening_radius),
    x_scale = ggplot2::scale_x_continuous(labels = scales::label_percent()),
    threshold = min_share_after_opening,
    threshold_label = scales::percent(min_share_after_opening)
  )
  ndwi_chart <- write_metric_strip(
    "data/figures/metric_strip_mean_ndwi.png",
    values,
    "mean_ndwi",
    title = "Mean NDWI",
    axis = "Mean NDWI",
    x_scale = ggplot2::scale_x_continuous(),
    # 0, the usual water/land boundary, not min_ndwi, which drops nothing.
    threshold = 0,
    side_labels = c("← land", "water →")
  )
  area_chart <- write_metric_strip(
    "data/figures/metric_strip_area_m2.png",
    values,
    "area_m2",
    title = "Pond area",
    axis = "Pond area (m², log scale)",
    x_scale = ggplot2::scale_x_continuous(
      transform = "log10",
      breaks = scales::breaks_log(),
      labels = scales::label_comma()
    )
  )

  counts <- values |>
    dplyr::mutate(
      elongation_passes = elongation <= max_elongation,
      ndwi_passes = mean_ndwi >= min_ndwi,
      share_passes = share_after_opening >= min_share_after_opening
    ) |>
    dplyr::summarise(
      ponds = dplyr::n(),
      elongation_kept = sum(elongation_passes),
      mean_ndwi_kept = sum(ndwi_passes),
      share_after_opening_kept = sum(share_passes),
      rule_kept = sum(elongation_passes & ndwi_passes & share_passes),
      .by = source
    )
  logger::log_info(
    "{counts$source}: elongation <= {max_elongation} keeps ",
    "{counts$elongation_kept} of {counts$ponds}, mean NDWI >= {min_ndwi} ",
    "keeps {counts$mean_ndwi_kept}, share_after_opening >= ",
    "{min_share_after_opening} keeps {counts$share_after_opening_kept}, ",
    "all three keep {counts$rule_kept}"
  )
  counts_file <- write_csv(counts, "data/derived/threshold_counts.csv")

  agreement_chart <- write_area_agreement(
    "data/figures/area_agreement.png",
    candidates_file,
    max_elongation,
    min_ndwi,
    min_share_after_opening
  )

  c(
    elongation_chart,
    share_chart,
    ndwi_chart,
    area_chart,
    agreement_chart,
    counts_file
  )
}

#' Write a dot strip of one metric: NWI ponds against OWM ponds
#'
#' Every pond is a dot, jittered vertically within its source's row (with
#' a fixed seed, so reruns draw the same picture), and the threshold, when
#' the metric has one, is a dashed line. The chart holds a title but no
#' caption, so the writeup supplies the caption.
#'
#' Text for the writeup:
#'   - Caption: NWI ponds and lakes and OmniWaterMask (OWM) water areas of
#'     300 m² or more on farm and grazing land.
#'
#' @param out Path for the PNG.
#' @param values Data frame of both sources' metrics, with `source`.
#' @param metric Column of `values` to draw.
#' @param title Chart title.
#' @param axis Axis title, with units.
#' @param x_scale ggplot2 x scale for the metric.
#' @param threshold The metric's threshold, or NULL for none.
#' @param threshold_label The threshold as the line's label shows it, in the
#'   axis's units (for example "10%").
#' @param side_labels Two labels for the left and right of the threshold
#'   line, in place of the threshold label, or NULL for none.
#' @return `out`.
write_metric_strip <- function(
  out,
  values,
  metric,
  title,
  axis,
  x_scale,
  threshold = NULL,
  threshold_label = threshold,
  side_labels = NULL
) {
  counts <- table(values$source)
  row_labels <- stats::setNames(
    sprintf("%s\n(n = %d)", names(counts), as.integer(counts)),
    metric_sources
  )
  threshold_layers <- if (!is.null(threshold)) {
    list(
      ggplot2::geom_vline(
        xintercept = threshold,
        color = colors$muted,
        linetype = "dashed",
        linewidth = 0.5
      ),
      if (is.null(side_labels)) {
        line_label(threshold, sprintf("Threshold %s", threshold_label))
      } else {
        ggplot2::annotate(
          "text",
          x = threshold,
          y = Inf,
          label = side_labels,
          hjust = c(1.1, -0.1),
          vjust = 1.5,
          size = 3,
          color = colors$muted
        )
      }
    )
  }
  plot <- ggplot2::ggplot(
    values,
    ggplot2::aes(x = .data[[metric]], y = .data$source, color = .data$source)
  ) +
    threshold_layers +
    ggplot2::geom_point(
      position = ggplot2::position_jitter(width = 0, height = 0.25, seed = 1),
      alpha = 0.7,
      size = 1.6
    ) +
    x_scale +
    # NWI on the top row; extra space above it for the threshold label.
    ggplot2::scale_y_discrete(
      limits = rev(metric_sources),
      labels = row_labels,
      expand = ggplot2::expansion(add = c(0.6, 1))
    ) +
    # The row labels name the sources, so no legend.
    ggplot2::scale_color_manual(values = source_colors, guide = "none") +
    ggplot2::labs(title = title, x = axis, y = NULL) +
    chart_theme()
  save_plot(plot, out, width = 7, height = 3.2)
}

#' Write a dot strip of pond area: both sources, OWM only and NWI only
#'
#' Every pond candidate is a dot on a log area axis, jittered vertically
#' within its row (with a fixed seed, so reruns draw the same picture), at
#' the area of the outline it keeps: OWM for "both" and "OWM only", NWI for
#' "NWI only". Hollow dots are ponds the pond rule drops. The chart holds a
#' title but no caption, so the writeup supplies the caption.
#'
#' Text for the writeup:
#'   - Caption: pond candidates of 300 m² or more on farm and grazing land,
#'     from OmniWaterMask (OWM) water areas and NWI ponds and lakes. Both:
#'     an OWM area that intersects an NWI pond, at its OWM area. Hollow
#'     dots: ponds the pond rule (elongation, mean NDWI and share after
#'     opening thresholds) drops.
#'
#' @param out Path for the PNG.
#' @param candidates_file Path to the GeoPackage from
#'   [build_pond_candidates()].
#' @param max_elongation,min_ndwi,min_share_after_opening The pond rule
#'   thresholds.
#' @return `out`.
write_area_agreement <- function(
  out,
  candidates_file,
  max_elongation,
  min_ndwi,
  min_share_after_opening
) {
  rows <- names(candidate_colors)
  ponds <- sf::st_read(candidates_file, quiet = TRUE) |>
    sf::st_drop_geometry() |>
    dplyr::mutate(
      row = factor(sources, rows),
      shape = dplyr::if_else(
        elongation <= max_elongation &
          mean_ndwi >= min_ndwi &
          share_after_opening >= min_share_after_opening,
        "kept",
        "dropped"
      )
    )
  row_labels <- stats::setNames(
    sprintf("%s\n(n = %d)", rows, as.integer(table(ponds$row))),
    rows
  )
  plot <- ggplot2::ggplot(
    ponds,
    ggplot2::aes(
      x = .data$area_m2,
      y = .data$row,
      color = .data$row,
      shape = .data$shape
    )
  ) +
    ggplot2::geom_point(
      position = ggplot2::position_jitter(width = 0, height = 0.25, seed = 1),
      alpha = 0.7,
      size = 1.6
    ) +
    ggplot2::scale_x_continuous(
      transform = "log10",
      breaks = c(300, 1000, 3000, 10000, 30000, 100000),
      labels = scales::label_comma()
    ) +
    # Both on the top row.
    ggplot2::scale_y_discrete(limits = rev(rows), labels = row_labels) +
    # The row labels name the sources, so no color legend.
    ggplot2::scale_color_manual(values = candidate_colors, guide = "none") +
    ggplot2::scale_shape_manual(
      values = c(kept = 16, dropped = 1),
      breaks = "dropped",
      labels = "Dropped by the pond rule",
      name = NULL
    ) +
    ggplot2::labs(
      title = "Pond area by source",
      x = "Area (m², log scale)",
      y = NULL
    ) +
    chart_theme() +
    ggplot2::theme(legend.position = "top")
  save_plot(plot, out, width = 7, height = 3.8)
}
