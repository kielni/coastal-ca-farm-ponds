# Compare water body size distributions from NWI, Overture and OmniWaterMask,
# to choose the minimum area to keep from OmniWaterMask results.
#
# All three sources are on FMMP farm and grazing land with the same
# representative-point rule. OmniWaterMask keeps every area,
# down to single pixels (0.36 m²), so the plots don't assume a minimum.

#' Sources in the order every table and chart shows them
water_sources <- c("NWI", "Overture", "OmniWaterMask")

#' Reference size line for the histograms
#'
#' Drawn in neutral gray, since it's a reference, not a data series.
#'
#' @param min_area Minimum pond area, in square meters (m²); set in _targets.R.
#' @return Data frame with `area_m2` and `short`, the line's label.
reference_line <- function(min_area) {
  data.frame(area_m2 = min_area, short = sprintf("%s m²", min_area))
}

#' Caption that explains the reference line
#'
#' @param min_area Minimum pond area, in square meters (m²).
#' @return One string.
reference_caption <- function(min_area) {
  sprintf(
    "Dashed line: %s m², a typical small-scale aquaculture pond.",
    min_area
  )
}

# Data colors come from the ColorBrewer Dark2 palette (scale_*_brewer), one
# color per source in the same order in every chart:
# https://colorbrewer2.org
brewer_palette <- "Dark2"

# Non-data colors.
colors <- list(
  muted = "#52514e", # frames, captions, labels and the reference line
  surface = "#fcfcfb"
)

#' Log-scale area axis shared by all charts
area_breaks <- 10^(0:5)
area_labels <- format(
  area_breaks,
  big.mark = ",",
  scientific = FALSE,
  trim = TRUE
)

#' Read the water areas of a polygon source, in m²
#'
#' Measures each polygon in EPSG:26910 (meters).
#'
#' @param path GeoPackage of water polygons.
#' @param source Source name for the plots.
#' @return Data frame with `source` and `area_m2`.
read_polygon_areas <- function(path, source) {
  water <- sf::st_read(path, quiet = TRUE)
  area <- as.numeric(sf::st_area(sf::st_transform(water, 26910)))
  data.frame(source = source, area_m2 = area)
}

#' Read the water areas of a point source that stores each polygon's area
#'
#' @param path GeoPackage of water points with an `area_m2` column (the
#'   area of the polygon each point stands for).
#' @param source Source name for the plots.
#' @return Data frame with `source` and `area_m2`.
read_point_areas <- function(path, source) {
  water <- sf::st_read(path, quiet = TRUE)
  data.frame(source = source, area_m2 = water$area_m2)
}

#' Read the water areas of all three sources
#'
#' @param nwi_file,overture_file Paths to the farm_wetlands and
#'   farm_overture_water GeoPackages (polygons).
#' @param owm_file Path to the farm_owm_water GeoPackage (points with
#'   `area_m2`).
#' @return Data frame with `source` and `area_m2`, all sources.
water_areas <- function(nwi_file, overture_file, owm_file) {
  rbind(
    read_polygon_areas(nwi_file, "NWI"),
    read_polygon_areas(overture_file, "Overture"),
    read_point_areas(owm_file, "OmniWaterMask")
  )
}

#' Count each source's features that overlap no feature of the others
#'
#' Two features overlap when they intersect.
#'
#' @param layers Named list of geometries (`sfc`), one per source, in one
#'   CRS.
#' @return Data frame with one row per source: `source`, `features`, one
#'   `not_in_<source>` column per source (NA for the source itself), and
#'   `unique`, the features that overlap no other source.
overlap_table <- function(layers) {
  sources <- names(layers)
  rows <- lapply(sources, \(a) {
    # One column per source: TRUE where the feature overlaps that source.
    hits <- do.call(
      cbind,
      lapply(sources, \(b) {
        if (a == b) {
          return(rep(NA, length(layers[[a]])))
        }
        lengths(sf::st_intersects(layers[[a]], layers[[b]])) > 0
      })
    )
    not_in <- as.list(colSums(!hits))
    names(not_in) <- paste0("not_in_", sources)
    data.frame(
      source = a,
      features = length(layers[[a]]),
      not_in,
      unique = sum(rowSums(hits, na.rm = TRUE) == 0)
    )
  })
  do.call(rbind, rows)
}

#' Which sources map features the others miss
#'
#' Limits OmniWaterMask to areas of `min_area` or more, as polygons.
#'
#' @param nwi_file,overture_file Paths to the farm_wetlands and
#'   farm_overture_water GeoPackages.
#' @param owm_polygons_file Path to farm_owm_water_polygons.gpkg.
#' @param min_area Minimum pond area, in square meters (m²).
#' @return Data frame from `overlap_table()`.
source_overlap <- function(
  nwi_file,
  overture_file,
  owm_polygons_file,
  min_area
) {
  owm <- sf::st_read(owm_polygons_file, quiet = TRUE)
  layers <- lapply(
    list(
      NWI = sf::st_read(nwi_file, quiet = TRUE),
      Overture = sf::st_read(overture_file, quiet = TRUE),
      OmniWaterMask = owm[owm$area_m2 >= min_area, ]
    ),
    \(layer) sf::st_transform(sf::st_geometry(layer), 26910)
  )
  overlap <- overlap_table(layers)
  logger::log_info(
    "{overlap$source}: {overlap$features} features, {overlap$unique} ",
    "overlap no other source"
  )
  overlap
}

#' Summarize each source's sizes
#'
#' @param areas Data frame from `water_areas()`, all sources.
#' @param min_area Minimum pond area, in square meters (m²).
#' @return Data frame with one row per source, in `water_sources` order: n,
#'   median, range, and shares under `min_area` and 0.25 acre.
size_summary <- function(areas, min_area) {
  summary <- do.call(
    rbind,
    lapply(split(areas, areas$source), \(s) {
      data.frame(
        source = s$source[[1]],
        n = nrow(s),
        median_m2 = median(s$area_m2),
        min_m2 = min(s$area_m2),
        max_m2 = max(s$area_m2),
        pct_under_reference = 100 * mean(s$area_m2 < min_area),
        pct_under_quarter_acre = 100 * mean(s$area_m2 < 1011.7)
      )
    })
  )
  summary <- summary[match(water_sources, summary$source), ]
  # One log line per source (the template is vectorized over rows).
  logger::log_info(
    "{summary$source}: n = {summary$n}, median {round(summary$median_m2, 1)} m², ",
    "range {round(summary$min_m2, 2)}-{round(summary$max_m2)} m², ",
    "{round(summary$pct_under_reference, 1)}% under {min_area} m², ",
    "{round(summary$pct_under_quarter_acre, 1)}% under 0.25 acre"
  )
  summary
}

#' Chart titles: each source with its feature count
#'
#' Titles and legend entries carry n, since the y axes show percents.
#'
#' @param summary Data frame from `size_summary()`.
#' @return Named character vector, one title per source.
source_titles <- function(summary) {
  titles <- sprintf(
    "%s (n = %s)",
    water_sources,
    format(summary$n, big.mark = ",", trim = TRUE)
  )
  names(titles) <- water_sources
  titles
}

#' Number of features in shared log bins, per source
#'
#' @param areas Data frame from `water_areas()`, all sources.
#' @param breaks Bin edges in m², shared by all sources.
#' @return Data frame with one row per source and bin.
binned_counts <- function(areas, breaks) {
  areas$bin <- cut(areas$area_m2, breaks, right = FALSE)
  rows <- lapply(split(areas, areas$source), \(s) {
    data.frame(
      source = s$source[[1]],
      xmin = head(breaks, -1),
      xmax = tail(breaks, -1),
      count = as.numeric(table(s$bin))
    )
  })
  do.call(rbind, rows)
}

#' Theme shared by all charts
chart_theme <- function() {
  ggplot2::theme_minimal(base_size = 10) +
    ggplot2::theme(
      plot.background = ggplot2::element_rect(
        fill = colors$surface,
        color = NA
      ),
      panel.grid.minor = ggplot2::element_blank(),
      plot.caption = ggplot2::element_text(hjust = 0, color = colors$muted)
    )
}

#' Histograms of water body area, one panel per source
#'
#' Number of features by area on a shared log area axis, plus a fourth
#' panel: OmniWaterMask with areas under `min_area` dropped.
#'
#' @param areas Data frame from `water_areas()`.
#' @param summary Data frame from `size_summary()`.
#' @param min_area Minimum pond area, in square meters (m²).
#' @return A ggplot.
plot_size_histograms <- function(areas, summary, min_area) {
  titles <- source_titles(summary)
  areas$source <- factor(areas$source, water_sources, titles)
  reference <- reference_line(min_area)

  # 5 bins per factor of ten from 0.25 m², just below one pixel (0.36 m²).
  # Areas are whole pixels, so one bin near 0.5 m² stays empty.
  owm <- areas$area_m2[areas$source == titles[["OmniWaterMask"]]]
  kept <- owm[owm >= min_area]
  filtered_title <- sprintf(
    "OmniWaterMask ≥ %s m² (n = %s)",
    min_area,
    format(length(kept), big.mark = ",", trim = TRUE)
  )
  hist_titles <- c(titles, filtered_title)
  hist_areas <- rbind(
    data.frame(source = as.character(areas$source), area_m2 = areas$area_m2),
    data.frame(source = filtered_title, area_m2 = kept)
  )
  bins <- binned_counts(hist_areas, 10^seq(-0.6, 5, by = 0.2))
  bins$source <- factor(bins$source, hist_titles)

  ggplot2::ggplot(bins) +
    ggplot2::geom_rect(
      ggplot2::aes(
        xmin = .data$xmin,
        xmax = .data$xmax,
        ymin = 0,
        ymax = .data$count,
        fill = .data$source
      ),
      color = colors$surface,
      linewidth = 0.3
    ) +
    ggplot2::geom_vline(
      data = reference,
      ggplot2::aes(xintercept = .data$area_m2),
      color = colors$muted,
      linetype = "dashed",
      linewidth = 0.6
    ) +
    # Direct label on the top panel only.
    ggplot2::geom_text(
      data = transform(reference, source = factor(titles[[1]], hist_titles)),
      ggplot2::aes(x = .data$area_m2, y = Inf, label = .data$short),
      angle = 90,
      hjust = 1.1,
      vjust = -0.4,
      size = 2.8,
      color = colors$muted
    ) +
    # Sources stacked, so each size range lines up vertically across them.
    # Each panel has its own y scale: OmniWaterMask bins hold thousands of
    # features, NWI and Overture bins at most a few dozen.
    ggplot2::facet_wrap(~source, ncol = 1, scales = "free_y") +
    ggplot2::scale_y_continuous(
      labels = \(x) format(x, big.mark = ",", scientific = FALSE, trim = TRUE)
    ) +
    # Panel titles name each source, so no legend.
    ggplot2::scale_fill_brewer(palette = brewer_palette, guide = "none") +
    ggplot2::scale_x_log10(breaks = area_breaks, labels = area_labels) +
    ggplot2::labs(
      x = "Water body area (m², log scale)",
      y = "Number of features",
      caption = paste(
        reference_caption(min_area),
        sprintf(
          "Bottom panel: OmniWaterMask after dropping areas under %s m².",
          min_area
        )
      )
    ) +
    chart_theme() +
    ggplot2::theme(
      # A thin frame and a gap around each panel, so neighbors don't run
      # into each other.
      panel.border = ggplot2::element_rect(
        fill = NA,
        color = colors$muted,
        linewidth = 0.4
      ),
      panel.spacing = ggplot2::unit(0.8, "lines")
    )
}
