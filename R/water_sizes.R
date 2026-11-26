# Compare water body size distributions from NWI, Overture and OmniWaterMask,
# to choose the minimum area to keep from OmniWaterMask results.
#
# All three sources are on FMMP farm and grazing land with the same
# representative-point rule. OmniWaterMask keeps every area,
# down to single pixels (0.36 m²), so the plots don't assume a minimum.

# Sources in the order every table and chart shows them
water_sources <- c("NWI", "Overture", "OmniWaterMask")

# Log-scale area axis shared by all charts
area_breaks <- 10^(0:5)
area_labels <- scales::comma(area_breaks)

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
  dplyr::bind_rows(
    read_polygon_areas(nwi_file, "NWI"),
    read_polygon_areas(overture_file, "Overture"),
    read_point_areas(owm_file, "OmniWaterMask")
  )
}

#' Read the water polygons of all three sources, with an id and area each
#'
#' Limits OmniWaterMask to areas of `min_area` or more (OWM-300 at 300 m²).
#' Each `id` finds the feature in its whole source file: NWI `OBJECTID`,
#' Overture `id`, and the GeoPackage feature id (`fid`) for OmniWaterMask,
#' which has no id column.
#'
#' @param nwi_file,overture_file Paths to the farm_wetlands and
#'   farm_overture_water GeoPackages.
#' @param owm_polygons_file Path to farm_owm_water_polygons.gpkg.
#' @param min_area Minimum pond area, in square meters (m²).
#' @return Named list of `sf` polygons, one per source, in EPSG:26910, with
#'   `id` (character) and `area_m2`.
read_source_layers <- function(
  nwi_file,
  overture_file,
  owm_polygons_file,
  min_area
) {
  nwi <- sf::st_transform(sf::st_read(nwi_file, quiet = TRUE), 26910)
  overture <- sf::st_transform(sf::st_read(overture_file, quiet = TRUE), 26910)
  owm <- sf::st_read(
    owm_polygons_file,
    fid_column_name = "fid",
    quiet = TRUE
  ) |>
    dplyr::filter(area_m2 >= min_area) |>
    sf::st_transform(26910)
  layers <- list(
    NWI = sf::st_sf(
      id = as.character(nwi$OBJECTID),
      area_m2 = as.numeric(sf::st_area(nwi)),
      geometry = sf::st_geometry(nwi)
    ),
    Overture = sf::st_sf(
      id = overture$id,
      area_m2 = as.numeric(sf::st_area(overture)),
      geometry = sf::st_geometry(overture)
    ),
    OmniWaterMask = sf::st_sf(
      id = as.character(owm$fid),
      area_m2 = owm$area_m2,
      geometry = sf::st_geometry(owm)
    )
  )
  logger::log_info(
    "Read {names(layers)}: {purrr::map_int(layers, nrow)} features"
  )
  layers
}

#' Which features of one source overlap each other source
#'
#' Two features overlap when they intersect.
#'
#' @param layers Named list of `sf` polygons from `read_source_layers()`.
#' @param source Name of the source whose features to test.
#' @return Data frame of logicals, one row per feature of `source` and one
#'   column per source: TRUE where the feature overlaps that source, NA in
#'   the column for `source` itself.
overlap_hits <- function(layers, source) {
  layers |>
    purrr::imap(\(other_layer, other) {
      if (other == source) {
        return(rep(NA, nrow(layers[[source]])))
      }
      lengths(sf::st_intersects(layers[[source]], other_layer)) > 0
    }) |>
    dplyr::as_tibble()
}

#' Count each source's features that overlap no feature of the others
#'
#' @param layers Named list of `sf` polygons from `read_source_layers()`.
#' @return Data frame with one row per source: `source`, `features`, one
#'   `not_in_<source>` column per source (NA for the source itself), and
#'   `unique`, the features that overlap no other source.
overlap_table <- function(layers) {
  sources <- names(layers)
  sources |>
    purrr::map(\(a) {
      hits <- overlap_hits(layers, a)
      not_in <- as.list(colSums(!hits))
      names(not_in) <- paste0("not_in_", sources)
      data.frame(
        source = a,
        features = nrow(layers[[a]]),
        not_in,
        unique = sum(rowSums(hits, na.rm = TRUE) == 0)
      )
    }) |>
    purrr::list_rbind()
}

#' Which sources map features the others miss
#'
#' @param layers Named list of `sf` polygons from `read_source_layers()`.
#' @return Data frame from `overlap_table()`.
source_overlap <- function(layers) {
  overlap <- overlap_table(layers)
  logger::log_info(
    "{overlap$source}: {overlap$features} features, {overlap$unique} ",
    "overlap no other source"
  )
  overlap
}

#' Pick features for visual review that only one source maps
#'
#' For each source, takes a random sample of the features that overlap no
#' feature of the other sources and whose area lies in a size range.
#' targets seeds each target from its name, so reruns pick the same sample.
#'
#' @param layers Named list of `sf` polygons from `read_source_layers()`.
#' @param min_area,max_area Size range, in square meters (m²), inclusive.
#' @param n Features to pick per source; fewer when fewer qualify.
#' @return `sf` polygons in EPSG:26910 with `source`, `id` and `area_m2`.
pick_unique_features <- function(layers, min_area, max_area, n) {
  layers |>
    purrr::imap(\(layer, source) {
      unique <- rowSums(overlap_hits(layers, source), na.rm = TRUE) == 0
      candidates <- layer |>
        dplyr::filter(unique, dplyr::between(area_m2, min_area, max_area))
      # slice_sample() takes all rows when fewer than n qualify.
      picked <- dplyr::slice_sample(candidates, n = n)
      logger::log_info(
        "{source}: picked {nrow(picked)} of {nrow(candidates)} features that ",
        "only {source} maps, {min_area}-{max_area} m²"
      )
      dplyr::mutate(picked, source = source, .before = 1)
    }) |>
    purrr::list_rbind()
}

#' Write one review image of a NAIP crop
#'
#' Draws the crop to fill a square PNG with no margins. Nearest-neighbor
#' drawing (`smooth = FALSE`) keeps pixel edges sharp when upscaling.
#'
#' @param naip `SpatRaster` crop with NAIP bands red, green, blue, NIR.
#' @param bands Band numbers drawn as red, green and blue.
#' @param path Path for the PNG.
#' @param size Width and height of the PNG, in pixels.
#' @param outline Optional `sf` bbox drawn as a thin box.
#' @return `path`.
write_view_png <- function(naip, bands, path, size, outline = NULL) {
  grDevices::png(path, width = size, height = size)
  terra::plotRGB(
    naip,
    r = bands[[1]],
    g = bands[[2]],
    b = bands[[3]],
    maxcell = Inf,
    smooth = FALSE,
    mar = 0,
    axes = FALSE
  )
  if (!is.null(outline)) {
    graphics::rect(
      outline[["xmin"]],
      outline[["ymin"]],
      outline[["xmax"]],
      outline[["ymax"]],
      border = "yellow",
      lwd = 1
    )
  }
  grDevices::dev.off()
  path
}

#' Write the review images, numbers and page for one feature
#'
#' Writes to `<dir>/<source>_<id>/`:
#'   - detail_rgb.png, detail_false_color.png: a square centered on the
#'     feature, sized so the feature fills about a third of it (25–40% is
#'     the aim) but never smaller than its bounding box, upscaled to
#'     1024 px, to show edge shape, texture and any rim of vegetation
#'   - context_rgb.png, context_false_color.png: 512 × 512 NAIP pixels
#'     (307 m) centered on the feature, with its bounding box outlined, to
#'     show tree shadows, field boundaries, tracks and drainage lines
#'   - numbers.csv: area, mean NDWI and mean NIR over the feature's pixels
#'   - index.html: the numbers, then the four images at full size
#'
#' False color draws NIR, red and green as red, green and blue, so
#' vegetation shows red and water dark. NDWI is McFeeters' (green - NIR) /
#' (green + NIR); water is usually above 0.
#'
#' @param feature One row of `pick_unique_features()`.
#' @param naip `SpatRaster` of the NAIP mosaic (EPSG:26910, 0.6 m).
#' @param dir Parent directory for the feature's folder.
#' @return Paths of the six files written.
write_feature_review <- function(feature, naip, dir) {
  out <- file.path(dir, paste0(tolower(feature$source), "_", feature$id))
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  bbox <- sf::st_bbox(feature)
  x <- (bbox[["xmin"]] + bbox[["xmax"]]) / 2
  y <- (bbox[["ymin"]] + bbox[["ymax"]]) / 2
  detail_side <- max(
    sqrt(3 * feature$area_m2),
    bbox[["xmax"]] - bbox[["xmin"]],
    bbox[["ymax"]] - bbox[["ymin"]]
  )
  # 512 NAIP pixels of 0.6 m.
  context_side <- 512 * 0.6
  detail <- terra::crop(
    naip,
    terra::ext(
      x - detail_side / 2,
      x + detail_side / 2,
      y - detail_side / 2,
      y + detail_side / 2
    )
  )
  context <- terra::crop(
    naip,
    terra::ext(
      x - context_side / 2,
      x + context_side / 2,
      y - context_side / 2,
      y + context_side / 2
    )
  )
  # NAIP band order: red, green, blue, NIR.
  images <- c(
    write_view_png(detail, 1:3, file.path(out, "detail_rgb.png"), 1024),
    write_view_png(
      detail,
      c(4, 1, 2),
      file.path(out, "detail_false_color.png"),
      1024
    ),
    write_view_png(
      context,
      1:3,
      file.path(out, "context_rgb.png"),
      512,
      outline = bbox
    ),
    write_view_png(
      context,
      c(4, 1, 2),
      file.path(out, "context_false_color.png"),
      512,
      outline = bbox
    )
  )

  means <- feature_means(feature, detail)
  numbers <- data.frame(
    source = feature$source,
    id = feature$id,
    area_m2 = round(feature$area_m2, 1),
    mean_ndwi = round(means$mean_ndwi, 3),
    mean_nir = round(means$mean_nir, 1)
  )
  csv <- file.path(out, "numbers.csv")
  write.csv(numbers, csv, row.names = FALSE)

  title <- paste(feature$source, feature$id)
  html <- file.path(out, "index.html")
  writeLines(
    c(
      "<!doctype html>",
      "<meta charset=\"utf-8\">",
      sprintf("<title>%s</title>", title),
      "<style>body{font-family:sans-serif;margin:16px}",
      "img{display:block;margin:12px 0;max-width:none}</style>",
      sprintf("<h1>%s</h1>", title),
      sprintf(
        "<p>Area %s m² · mean NDWI %s · mean NIR %s</p>",
        numbers$area_m2,
        numbers$mean_ndwi,
        numbers$mean_nir
      ),
      sprintf(
        "<h2>%s</h2><img src=\"%s\" alt=\"%s\">",
        c(
          "Detail, RGB",
          "Detail, false color (NIR, red, green)",
          "Context, RGB",
          "Context, false color (NIR, red, green)"
        ),
        basename(images),
        basename(images)
      )
    ),
    html
  )
  logger::log_info("Wrote review files for {title} to {out}")
  c(images, csv, html)
}

#' Write review files for every picked feature
#'
#' @param features `sf` polygons from `pick_unique_features()`.
#' @param naip_vrt Path to the NAIP VRT mosaic.
#' @param dir Parent directory for the feature folders.
#' @return Paths of all files written.
write_feature_reviews <- function(features, naip_vrt, dir) {
  naip <- terra::rast(naip_vrt)
  seq_len(nrow(features)) |>
    purrr::map(\(i) write_feature_review(features[i, ], naip, dir)) |>
    purrr::list_c()
}

#' Summarize each source's sizes
#'
#' @param areas Data frame from `water_areas()`, all sources.
#' @param min_area Minimum pond area, in square meters (m²).
#' @return Data frame with one row per source, in `water_sources` order: n,
#'   median, range, and shares under `min_area` and 0.25 acre.
size_summary <- function(areas, min_area) {
  summary <- areas |>
    dplyr::group_by(source) |>
    dplyr::summarise(
      n = dplyr::n(),
      median_m2 = median(area_m2),
      min_m2 = min(area_m2),
      max_m2 = max(area_m2),
      pct_under_reference = 100 * mean(area_m2 < min_area),
      # 0.25 acre is 1011.7 m².
      pct_under_quarter_acre = 100 * mean(area_m2 < 1011.7)
    ) |>
    dplyr::arrange(match(source, water_sources))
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
    scales::comma(summary$n)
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
  areas |>
    dplyr::mutate(bin = cut(area_m2, breaks, right = FALSE)) |>
    # .drop = FALSE keeps empty bins, as zero counts.
    dplyr::count(source, bin, name = "count", .drop = FALSE) |>
    dplyr::mutate(
      xmin = head(breaks, -1)[bin],
      xmax = tail(breaks, -1)[bin]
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
  areas <- dplyr::mutate(areas, source = titles[source])
  # Reference size line at min_area, drawn in neutral gray, since it's a
  # reference, not a data series; `short` is its label.
  reference <- data.frame(
    area_m2 = min_area,
    short = sprintf("%s m²", min_area)
  )

  # 5 bins per factor of ten from 0.25 m², just below one pixel (0.36 m²).
  # Areas are whole pixels, so one bin near 0.5 m² stays empty.
  kept <- dplyr::filter(
    areas,
    source == titles[["OmniWaterMask"]],
    area_m2 >= min_area
  )
  filtered_title <- sprintf(
    "OmniWaterMask ≥ %s m² (n = %s)",
    min_area,
    scales::comma(nrow(kept))
  )
  hist_titles <- c(titles, filtered_title)
  hist_areas <- dplyr::bind_rows(
    areas,
    dplyr::mutate(kept, source = filtered_title)
  )
  bins <- binned_counts(hist_areas, 10^seq(-0.6, 5, by = 0.2)) |>
    dplyr::mutate(source = factor(source, hist_titles))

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
      data = dplyr::mutate(
        reference,
        source = factor(titles[[1]], hist_titles)
      ),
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
    ggplot2::scale_y_continuous(labels = scales::label_comma()) +
    # Panel titles name each source, so no legend.
    ggplot2::scale_fill_brewer(palette = brewer_palette, guide = "none") +
    ggplot2::scale_x_log10(breaks = area_breaks, labels = area_labels) +
    ggplot2::labs(
      x = "Water body area (m², log scale)",
      y = "Number of features",
      caption = paste(
        sprintf(
          "Dashed line: %s m², a typical small-scale aquaculture pond.",
          min_area
        ),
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

#' Dot strip of pond area: both sources, OWM only and NWI only
#'
#' Every pond of `min_area` or more is a dot on a log area axis, jittered
#' vertically within its row (with a fixed seed, so reruns draw the same
#' picture). "Both" and "OWM only" use the OWM area, so those two rows
#' compare like with like; "NWI only" uses the NWI area, and drops NWI
#' ponds under `min_area` so every row starts at the same size. Hollow dots
#' are OWM areas the shape rule drops, so the size argument stays apart from
#' the shape argument. The chart holds a title but no caption, so the writeup
#' supplies the caption.
#'
#' Text for the writeup:
#'   - Caption: OmniWaterMask (OWM) water areas and NWI ponds and lakes of
#'     300 m² or more on farm and grazing land. Both: an OWM area that
#'     intersects an NWI pond, at its OWM area. Hollow dots: OWM areas the
#'     shape rule (open_frac ≥ 0.1 and elongation ≤ 4) drops.
#'
#' @param layers Named list of `sf` polygons from `read_source_layers()`.
#' @param metrics `sf` polygons from `owm_metrics()`.
#' @param thresholds Data frame described in `threshold_tests()`.
#' @param min_area Smallest pond area shown, in square meters (m²).
#' @return A ggplot.
plot_area_agreement <- function(layers, metrics, thresholds, min_area) {
  values <- sf::st_drop_geometry(metrics)
  tests <- threshold_tests(values, thresholds)
  rows <- names(source_colors)
  owm <- dplyr::transmute(
    values,
    row = dplyr::if_else(in_nwi, rows[[1]], rows[[2]]),
    area_m2,
    shape = dplyr::if_else(tests$rule, "kept", "dropped")
  )
  nwi_only <- layers$NWI |>
    dplyr::filter(
      lengths(sf::st_intersects(layers$NWI, layers$OmniWaterMask)) == 0,
      area_m2 >= min_area
    ) |>
    sf::st_drop_geometry() |>
    dplyr::transmute(row = rows[[3]], area_m2, shape = "untested")
  ponds <- dplyr::bind_rows(owm, nwi_only) |>
    dplyr::mutate(row = factor(row, rows))
  row_labels <- stats::setNames(
    sprintf("%s\n(n = %d)", rows, as.integer(table(ponds$row))),
    rows
  )
  ggplot2::ggplot(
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
    ggplot2::scale_color_manual(values = source_colors, guide = "none") +
    ggplot2::scale_shape_manual(
      values = c(kept = 16, dropped = 1, untested = 16),
      breaks = "dropped",
      labels = "Dropped by the shape rule",
      name = NULL
    ) +
    ggplot2::labs(
      title = "Pond area by source",
      x = "Area (m², log scale)",
      y = NULL
    ) +
    chart_theme() +
    ggplot2::theme(legend.position = "top")
}
