# Sentinel-2 imagery, rainy and dry season views
#   - scene list from the Planetary Computer STAC API
#   - blue, green, red, NIR and scene classification bands, clipped to the
#     ponds in each tile
#   - VRT mosaic and GeoTIFF
#   - NDWI for pond representative point, charts, and seasonal/perennial class
#   - OmniWaterMask water areas that hold water in both seasons

# Download blue (B02), green (B03), red (B04) and NIR (B08);
# scene classification (SCL, 20 m) masks clouds.
sentinel_bands <- c("B02", "B03", "B04", "B08", "SCL")

sentinel_dir <- "data/raw/sentinel"

# Smallest Sentinel-2 NDWI that counts as water (McFeeters 1996).
min_water_ndwi <- 0

# Pond area bands for the Sentinel tables, in square meters (m²)
pond_size_breaks <- c(0, 1000, 3000, 10000, Inf)
pond_size_labels <- c(
  "under 1,000 m²",
  "1,000-3,000 m²",
  "3,000-10,000 m²",
  "over 10,000 m²"
)

#' List the Sentinel-2 scenes on given dates that cover the ponds.
#'
#' Source: Copernicus Sentinel-2 Level-2A (surface reflectance),
#' cloud-optimized GeoTIFFs from the Microsoft Planetary Computer STAC API,
#' collection `sentinel-2-l2a`.
#' https://planetarycomputer.microsoft.com/dataset/sentinel-2-l2a
#'
#' Keep the scenes whose footprint intersects a pond.
#'
#' @param out Path for the output GeoPackage.
#' @param ponds_file Path to the filtered ponds GeoPackage (EPSG:26910).
#' @param dates Named character vector of dates, "YYYY-MM-DD".
#' @return `out`. Writes one footprint per scene in EPSG:4326 with `date`
#'   (its name in `dates`), `tile`, `scene_id`, `epsg` and one unsigned image
#'   URL per band in `sentinel_bands`.
find_sentinel_scenes <- function(out, ponds_file, dates) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  bbox <- sf::st_bbox(sf::st_transform(ponds, 4326))
  scenes <- purrr::imap(dates, \(date, name) {
    logger::log_info(
      "Searching Sentinel-2 scenes on {date} at planetarycomputer.microsoft.com"
    )
    response <- httr2::request(
      "https://planetarycomputer.microsoft.com/api/stac/v1/search"
    ) |>
      httr2::req_url_query(
        collections = "sentinel-2-l2a",
        bbox = paste(bbox, collapse = ","),
        datetime = sprintf("%sT00:00:00Z/%sT23:59:59Z", date, date),
        limit = 100
      ) |>
      httr2::req_perform()
    # Footprints from the GeoJSON; properties and image links from the JSON
    footprints <- sf::st_read(httr2::resp_body_string(response), quiet = TRUE)
    items <- httr2::resp_body_json(response, simplifyVector = TRUE)
    if ("next" %in% items$links$rel) {
      stop("Sentinel-2 search has more pages; add paging")
    }
    features <- items$features
    properties <- data.frame(
      scene_id = features$id,
      date = name,
      tile = features$properties$`s2:mgrs_tile`,
      epsg = features$properties$`proj:epsg`,
      B02 = features$assets$B02$href,
      B03 = features$assets$B03$href,
      B04 = features$assets$B04$href,
      B08 = features$assets$B08$href,
      SCL = features$assets$SCL$href
    )
    footprints |>
      dplyr::select(scene_id = id) |>
      dplyr::left_join(properties, by = "scene_id")
  }) |>
    dplyr::bind_rows()

  scenes <- sf::st_filter(scenes, sf::st_transform(ponds, sf::st_crs(scenes)))
  stopifnot(
    "more than one scene per tile and date" = !any(duplicated(
      paste(scenes$date, scenes$tile)
    ))
  )
  logger::log_info(
    "{nrow(scenes)} Sentinel-2 scenes cover the ponds: ",
    "{paste(scenes$date, scenes$tile, collapse = ', ')}"
  )
  write_gpkg(scenes, out)
}

#' Find and download Sentinel-2 scenes that overlap ponds.
#' Build a VRT mosaic per date and band and a 4-band GeoTIFF per scene for
#' OmniWaterMask.
#'
#' @param ponds_file Path to the filtered ponds GeoPackage (EPSG:26910).
#' @param dates Named character vector of dates, "YYYY-MM-DD".
#' @return Paths of the scene list (`scenes.gpkg`), the band GeoTIFFs, the
#'   VRTs and the 4-band GeoTIFFs, all in `sentinel_dir`.
download_sentinel_scenes <- function(ponds_file, dates) {
  dir.create(sentinel_dir, recursive = TRUE, showWarnings = FALSE)
  scenes_file <- find_sentinel_scenes(
    file.path(sentinel_dir, "scenes.gpkg"),
    ponds_file,
    dates
  )
  scenes <- sf::st_read(scenes_file, quiet = TRUE)
  bands <- download_sentinel_bands(scenes, ponds_file)
  vrts <- build_sentinel_vrts(scenes, bands)
  stacks <- build_sentinel_stacks(scenes)
  c(scenes_file, bands, vrts, stacks)
}

#' Download the band data matching pond extents.
#'
#' Read only the extent of the ponds in each scene's footprint, plus 20 m
#' (one SCL pixel) so edge pixels stay whole.
#' Skip files already downloaded, so a rerun continues after a failure.
#'
#' @param scenes `sf` scene list from [find_sentinel_scenes()].
#' @param ponds_file Path to the filtered ponds GeoPackage (EPSG:26910).
#' @return Paths of the GeoTIFFs in `sentinel_dir`, one per scene and band in
#'   `sentinel_bands`, named `<scene_id>_<band>.tif`.
download_sentinel_bands <- function(scenes, ponds_file) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  # One row per scene and band.
  files <- expand.grid(
    band = sentinel_bands,
    scene_id = scenes$scene_id,
    stringsAsFactors = FALSE
  )
  paths <- file.path(
    sentinel_dir,
    sprintf("%s_%s.tif", files$scene_id, files$band)
  )
  needed <- !file.exists(paths)
  logger::log_info(
    "{sum(needed)} of {length(paths)} Sentinel-2 files needed ",
    "from planetarycomputer.microsoft.com"
  )
  if (any(needed)) {
    token <- httr2::request(
      "https://planetarycomputer.microsoft.com/api/sas/v1/token/sentinel-2-l2a"
    ) |>
      httr2::req_perform() |>
      httr2::resp_body_json()
  }

  for (i in which(needed)) {
    scene <- scenes[scenes$scene_id == files$scene_id[[i]], ]
    in_scene <- sf::st_filter(ponds, sf::st_transform(scene, 26910))
    extent <- sf::st_bbox(sf::st_transform(in_scene, scene$epsg))
    logger::log_info("Downloading {basename(paths[[i]])} ({i}/{length(paths)})")
    # Write to .part and rename on success, so a failed download never
    # leaves a file that looks complete.
    part <- paste0(paths[[i]], ".part")
    sf::gdal_utils(
      "translate",
      source = paste0("/vsicurl/", scene[[files$band[[i]]]], "?", token$token),
      destination = part,
      options = c(
        "-of",
        "GTiff",
        # Upper left, then lower right corner.
        "-projwin",
        extent[["xmin"]] - 20,
        extent[["ymax"]] + 20,
        extent[["xmax"]] + 20,
        extent[["ymin"]] - 20,
        "-co",
        "COMPRESS=DEFLATE"
      )
    )
    file.rename(part, paths[[i]])
  }
  logger::log_info("{length(paths)} Sentinel-2 files in {sentinel_dir}")
  paths
}

#' Build a VRT mosaic per date and band over the Sentinel-2 scenes
#'
#' @param scenes `sf` scene list from [find_sentinel_scenes()].
#' @param bands Paths of the GeoTIFFs from [download_sentinel_bands()].
#' @return Paths of the VRTs in `sentinel_dir`, named `<date>_<band>.vrt`
#'   with the date's name (for example `rainy_B03.vrt`).
build_sentinel_vrts <- function(scenes, bands) {
  # One row per date and band.
  mosaics <- expand.grid(
    band = sentinel_bands,
    date = unique(scenes$date),
    stringsAsFactors = FALSE
  )
  purrr::map2_chr(mosaics$band, mosaics$date, \(band, date) {
    ids <- scenes$scene_id[scenes$date == date]
    sources <- bands[basename(bands) %in% sprintf("%s_%s.tif", ids, band)]
    out <- file.path(sentinel_dir, sprintf("%s_%s.vrt", date, band))
    sf::gdal_utils(
      "buildvrt",
      source = sources,
      destination = out,
      options = "-overwrite"
    )
    logger::log_info("Built {out} over {length(sources)} scenes")
    out
  })
}

#' Write one 4-band GeoTIFF per Sentinel-2 scene for use with OmniWaterMask.
#'
#' Stack the scene's band GeoTIFFs in the band order tools/owm.py passes:
#' red (B04), green (B03), blue (B02), NIR (B08).
#'
#' @param scenes `sf` scene list from [find_sentinel_scenes()].
#' @return Paths of the 4-band GeoTIFFs in `sentinel_dir`, named
#'   `<date>_<tile>_rgbn.tif` (for example `rainy_10SEG_rgbn.tif`).
build_sentinel_stacks <- function(scenes) {
  stacks <- file.path(
    sentinel_dir,
    sprintf("%s_%s_rgbn.tif", scenes$date, scenes$tile)
  )
  for (i in seq_len(nrow(scenes))) {
    bands <- file.path(
      sentinel_dir,
      sprintf("%s_%s.tif", scenes$scene_id[[i]], c("B04", "B03", "B02", "B08"))
    )
    stack <- tempfile(fileext = ".vrt")
    sf::gdal_utils(
      "buildvrt",
      source = bands,
      destination = stack,
      options = "-separate"
    )
    sf::gdal_utils(
      "translate",
      source = stack,
      destination = stacks[[i]],
      options = c("-co", "COMPRESS=DEFLATE")
    )
    logger::log_info("Wrote {stacks[[i]]}")
  }
  stacks
}

#' Calculate NDWI on each date and classify seasonality.
#'
#' Compute NDWI (green - NIR) / (green + NIR) per 10 m pixel. Remove
#' the reflectance offset of processing baseline 04.00 and later. Set pixels to NA
#' if marked by scene classification as cloud shadow (3), cloud (8, 9) or thin
#' cirrus (10).
#' https://sentinels.copernicus.eu/web/sentinel/-/copernicus-sentinel-2-major-products-upgrade-upcoming
#'
#' Calculate NDWI from the pixel under a pond's representative point.
#' Pixels along the pond's edge are likely to mix water and land.
#'
#' A pond has water if its NDWI is at least `min_water_ndwi`. Classify ponds as:
#'   - perennial: water in the rainy and dry seasons
#'   - seasonal: water in the rainy season only
#'   - dry season only: water in the dry season only (likely noise)
#'   - no water: no water in either season
#'   - unknown: when clouds cover its point on either date
#'
#' @param out Path for the output CSV.
#' @param ponds_file Path to the filtered ponds GeoPackage, with `pond_id`
#'   and `area_m2`.
#' @param files Paths from [download_sentinel_scenes()]; uses the VRTs.
#' @param dates Named character vector of dates, named `rainy` and
#'   `dry` (season); the names match the VRTs.
#' @return `out`. Writes one row per pond: `pond_id`, `area_m2`,
#'   `ndwi_rainy` and `ndwi_dry` (NA when clouds cover the pond's point),
#'   and `seasonality`.
write_sentinel_ndwi <- function(out, ponds_file, files, dates) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  points <- sf::st_point_on_surface(sf::st_geometry(ponds))
  values <- purrr::map(names(dates), \(date) {
    # Level-2A stores reflectance x 10000 + 1000 (processing baseline 04.00
    # and later); subtract the 1000 offset.
    green <- terra::rast(
      stringr::str_subset(files, sprintf("/%s_B03\\.vrt$", date))
    ) -
      1000
    nir <- terra::rast(
      stringr::str_subset(files, sprintf("/%s_B08\\.vrt$", date))
    ) -
      1000
    # Cloud shadow (3), cloud (8, 9) and thin cirrus (10) become NA, then
    # mask() sets NDWI to NA wherever the scene classification is NA.
    clear <- terra::rast(
      stringr::str_subset(files, sprintf("/%s_SCL\\.vrt$", date))
    ) |>
      terra::subst(c(3, 8, 9, 10), NA) |>
      terra::resample(green, method = "near")
    ndwi <- terra::mask((green - nir) / (green + nir), clear)
    pixels <- terra::extract(
      ndwi,
      terra::vect(sf::st_transform(points, terra::crs(ndwi)))
    )
    round(pixels[[2]], 3)
  })
  names(values) <- paste0("ndwi_", names(dates))
  ndwi <- data.frame(pond_id = ponds$pond_id, area_m2 = ponds$area_m2, values)
  logger::log_info(
    "{names(values)}: median {purrr::map_dbl(values, median, na.rm = TRUE)}, ",
    "{purrr::map_int(values, \\(x) sum(is.na(x)))} of {nrow(ndwi)} ponds ",
    "without a value"
  )

  rainy_water <- ndwi$ndwi_rainy >= min_water_ndwi
  dry_water <- ndwi$ndwi_dry >= min_water_ndwi
  ndwi$seasonality <- dplyr::case_when(
    is.na(rainy_water) | is.na(dry_water) ~ "unknown",
    rainy_water & dry_water ~ "perennial",
    rainy_water ~ "seasonal",
    dry_water ~ "dry season only",
    .default = "no water"
  )
  counts <- table(ndwi$seasonality)
  logger::log_info(
    "NDWI >= {min_water_ndwi} as water: {names(counts)} {as.integer(counts)}"
  )
  write_csv(ndwi, out)
}

#' Write a scatter plot of pond area against Sentinel-2 NDWI on each date.
#'
#' One dot per pond and date, colored by date, with a pond's dots joined by
#' a line. A pond whose NDWI drops from one date to the next stands out.
#'
#' Caption: Sentinel-2 NDWI at a point inside each filtered pond in the
#' rainy season (3/24/2026) and dry season (10/15/2026).
#'
#' @param out Path for the PNG.
#' @param ndwi_file Path to the CSV from [write_sentinel_ndwi()].
#' @param dates Named character vector of dates, in the order to show them.
#' @return `out`. Draws `min_water_ndwi` as a dashed line.
write_sentinel_chart <- function(out, ndwi_file, dates) {
  # One row per pond and date.
  points <- readr::read_csv(ndwi_file, show_col_types = FALSE) |>
    tidyr::pivot_longer(
      tidyr::starts_with("ndwi_"),
      names_to = "season",
      names_prefix = "ndwi_",
      values_to = "ndwi",
      values_drop_na = TRUE
    ) |>
    dplyr::mutate(
      date = factor(
        dates[season],
        dates,
        labels = format_display_date(dates)
      )
    )
  plot <- ggplot2::ggplot(
    points,
    ggplot2::aes(x = .data$area_m2, y = .data$ndwi)
  ) +
    ggplot2::geom_hline(
      yintercept = min_water_ndwi,
      color = colors$muted,
      linetype = "dashed",
      linewidth = 0.5
    ) +
    line_label(
      min_water_ndwi,
      sprintf("Open water NDWI ≥ %s", min_water_ndwi),
      "y"
    ) +
    ggplot2::geom_line(
      ggplot2::aes(group = .data$pond_id),
      color = colors$muted,
      alpha = 0.3,
      linewidth = 0.3
    ) +
    ggplot2::geom_point(
      ggplot2::aes(color = .data$date),
      alpha = 0.8,
      size = 1.4
    ) +
    ggplot2::scale_x_continuous(
      transform = "log10",
      breaks = scales::breaks_log(),
      labels = scales::label_comma()
    ) +
    ggplot2::scale_color_brewer(palette = brewer_palette, name = NULL) +
    ggplot2::labs(
      title = "Sentinel-2 NDWI by pond area",
      x = "Pond area (m², log scale)",
      y = "NDWI at pond point (-1 to 1)"
    ) +
    chart_theme() +
    ggplot2::theme(legend.position = "top")
  save_plot(plot, out, width = 7, height = 4.5)
}

#' Keep the OmniWaterMask water areas that hold water in both seasons
#'
#' Keep each rainy-season area that intersects a dry-season area, and each
#' dry-season area that intersects a rainy-season area, so both outlines of
#' water present in both seasons can be drawn, one color per `season`.
#'
#' @param out Path for the output GeoPackage.
#' @param rainy_file,dry_file Paths to the farm water GeoPackages of each
#'   season from [filter_farm_owm()], with `pond_id` and `area_m2`.
#' @return `out`. Writes polygons in EPSG:26910 with `season` ("rainy" or
#'   "dry"), `pond_id` and `area_m2`.
build_sentinel_owm_both <- function(out, rainy_file, dry_file) {
  rainy <- sf::st_read(rainy_file, quiet = TRUE)
  dry <- sf::st_read(dry_file, quiet = TRUE)
  both <- dplyr::bind_rows(
    sf::st_filter(rainy, dry) |> dplyr::mutate(season = "rainy"),
    sf::st_filter(dry, rainy) |> dplyr::mutate(season = "dry")
  ) |>
    dplyr::select(season, pond_id, area_m2)
  counts <- table(both$season)
  logger::log_info(
    "Water in both seasons: {counts[['rainy']]} of {nrow(rainy)} rainy-season ",
    "areas and {counts[['dry']]} of {nrow(dry)} dry-season areas overlap"
  )
  write_gpkg(both, out)
}

#' Write a scatter plot of area against Sentinel-2 NDWI for each season's
#' OmniWaterMask water areas.
#'
#' One dot per area, colored by season: rainy-season areas at their
#' rainy-season NDWI, dry-season areas at their dry-season NDWI.
#'
#' Caption: Sentinel-2 NDWI at a point inside each OmniWaterMask water
#' area of 300 m² or more on farm and grazing land, found in the rainy
#' season (3/24/2026) and the dry season (10/15/2026).
#'
#' @param out Path for the PNG.
#' @param rainy_ndwi_file,dry_ndwi_file Paths to the CSVs from
#'   [write_sentinel_ndwi()] for each season's areas.
#' @param dates Named character vector of dates, named `rainy` and `dry`.
#' @return `out`. Draws `min_water_ndwi` as a dashed line.
write_sentinel_owm_chart <- function(
  out,
  rainy_ndwi_file,
  dry_ndwi_file,
  dates
) {
  # One row per area, at the NDWI of the season it was found in.
  areas <- dplyr::bind_rows(
    dplyr::mutate(
      readr::read_csv(rainy_ndwi_file, show_col_types = FALSE),
      found = "rainy"
    ),
    dplyr::mutate(
      readr::read_csv(dry_ndwi_file, show_col_types = FALSE),
      found = "dry"
    )
  ) |>
    tidyr::pivot_longer(
      tidyr::starts_with("ndwi_"),
      names_to = "season",
      names_prefix = "ndwi_",
      values_to = "ndwi",
      values_drop_na = TRUE
    ) |>
    dplyr::filter(season == found) |>
    dplyr::mutate(
      date = factor(
        dates[season],
        dates,
        labels = format_display_date(dates)
      )
    )
  plot <- ggplot2::ggplot(
    areas,
    ggplot2::aes(x = .data$area_m2, y = .data$ndwi, color = .data$date)
  ) +
    ggplot2::geom_hline(
      yintercept = min_water_ndwi,
      color = colors$muted,
      linetype = "dashed",
      linewidth = 0.5
    ) +
    line_label(
      min_water_ndwi,
      sprintf("Open water NDWI ≥ %s", min_water_ndwi),
      "y"
    ) +
    ggplot2::geom_point(alpha = 0.8, size = 1.4) +
    ggplot2::scale_x_continuous(
      transform = "log10",
      breaks = scales::breaks_log(),
      labels = scales::label_comma()
    ) +
    ggplot2::scale_color_brewer(palette = brewer_palette, name = NULL) +
    ggplot2::labs(
      title = "Sentinel-2 NDWI of OmniWaterMask water areas",
      x = "Water area (m², log scale)",
      y = "NDWI at area point (-1 to 1)"
    ) +
    chart_theme() +
    ggplot2::theme(legend.position = "top")
  save_plot(plot, out, width = 7, height = 4.5)
}

#' Count the filtered ponds that overlap Sentinel-2 OmniWaterMask water, by
#' pond size.
#'
#' A pond overlaps when it intersects a water area of that season. Sentinel-2
#' pixels are 10 m, so small ponds rarely hold a water area of their own.
#'
#' @param out Path for the output CSV.
#' @param ponds_file Path to the filtered ponds GeoPackage, with `area_m2`.
#' @param rainy_file,dry_file Paths to the farm water GeoPackages of each
#'   season from [filter_farm_owm()].
#' @return `out`. Writes one row per size band, then "all": `pond_area`,
#'   `ponds`, `overlapped_rainy` and `overlapped_dry`.
write_sentinel_overlap <- function(out, ponds_file, rainy_file, dry_file) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  rainy <- sf::st_read(rainy_file, quiet = TRUE)
  dry <- sf::st_read(dry_file, quiet = TRUE)
  ponds <- ponds |>
    dplyr::mutate(
      pond_area = as.character(
        cut(area_m2, pond_size_breaks, labels = pond_size_labels)
      ),
      overlapped_rainy = lengths(sf::st_intersects(ponds, rainy)) > 0,
      overlapped_dry = lengths(sf::st_intersects(ponds, dry)) > 0
    ) |>
    sf::st_drop_geometry()
  # Each pond once in its size band and once in "all".
  overlap <- dplyr::bind_rows(ponds, dplyr::mutate(ponds, pond_area = "all")) |>
    dplyr::summarise(
      ponds = dplyr::n(),
      overlapped_rainy = sum(overlapped_rainy),
      overlapped_dry = sum(overlapped_dry),
      .by = pond_area
    ) |>
    dplyr::arrange(factor(pond_area, c(pond_size_labels, "all")))
  logger::log_info(
    "{sum(ponds$overlapped_rainy)} of {nrow(ponds)} ponds overlap rainy-season ",
    "Sentinel water, {sum(ponds$overlapped_dry)} dry-season"
  )
  write_csv(overlap, out)
}

#' Write the median Sentinel-2 NDWI of the filtered ponds by pond size.
#'
#' @param out Path for the output CSV.
#' @param ndwi_file Path to the CSV from [write_sentinel_ndwi()] for the
#'   filtered ponds, with `area_m2`, `ndwi_rainy` and `ndwi_dry`.
#' @return `out`. Writes one row per size band, then "all": `pond_area`,
#'   `ponds`, `median_ndwi_rainy` and `median_ndwi_dry`.
write_sentinel_ndwi_by_size <- function(out, ndwi_file) {
  ndwi <- readr::read_csv(ndwi_file, show_col_types = FALSE) |>
    dplyr::mutate(
      pond_area = as.character(
        cut(area_m2, pond_size_breaks, labels = pond_size_labels)
      )
    )
  # Each pond once in its size band and once in "all".
  medians <- dplyr::bind_rows(ndwi, dplyr::mutate(ndwi, pond_area = "all")) |>
    dplyr::summarise(
      ponds = dplyr::n(),
      median_ndwi_rainy = round(median(ndwi_rainy, na.rm = TRUE), 2),
      median_ndwi_dry = round(median(ndwi_dry, na.rm = TRUE), 2),
      .by = pond_area
    ) |>
    dplyr::arrange(factor(pond_area, c(pond_size_labels, "all")))
  write_csv(medians, out)
}

#' Write a summary of each season's Sentinel-2 OmniWaterMask water areas.
#'
#' @param out Path for the output CSV.
#' @param rainy_ndwi_file,dry_ndwi_file Paths to the CSVs from
#'   [write_sentinel_ndwi()] for each season's water areas.
#' @return `out`. Writes one row per season the areas were found in:
#'   `season`, `areas`, `median_ndwi_rainy`, `median_ndwi_dry`, and the
#'   number of areas in each class from [write_sentinel_ndwi()].
write_sentinel_owm_seasons <- function(out, rainy_ndwi_file, dry_ndwi_file) {
  areas <- dplyr::bind_rows(
    dplyr::mutate(
      readr::read_csv(rainy_ndwi_file, show_col_types = FALSE),
      season = "rainy"
    ),
    dplyr::mutate(
      readr::read_csv(dry_ndwi_file, show_col_types = FALSE),
      season = "dry"
    )
  )
  medians <- areas |>
    dplyr::summarise(
      areas = dplyr::n(),
      median_ndwi_rainy = round(median(ndwi_rainy, na.rm = TRUE), 2),
      median_ndwi_dry = round(median(ndwi_dry, na.rm = TRUE), 2),
      .by = season
    )
  # One column per class, in this order, including classes with no areas.
  classes <- areas |>
    dplyr::mutate(
      seasonality = factor(
        seasonality,
        c("perennial", "seasonal", "dry season only", "no water", "unknown")
      )
    ) |>
    dplyr::count(season, seasonality, .drop = FALSE) |>
    tidyr::pivot_wider(names_from = seasonality, values_from = n) |>
    dplyr::rename_with(\(name) stringr::str_replace_all(name, " ", "_"))
  write_csv(dplyr::left_join(medians, classes, by = "season"), out)
}

#' Write a bar chart of the share of filtered ponds that hold Sentinel-2
#' OmniWaterMask water, by pond size and season.
#'
#' Caption: share of the filtered ponds that overlap a Sentinel-2
#' OmniWaterMask water area of 300 m² or more, in the rainy season
#' (3/24/2026) and the dry season (10/15/2026).
#'
#' @param out Path for the PNG.
#' @param overlap_file Path to the CSV from [write_sentinel_overlap()].
#' @param dates Named character vector of dates, named `rainy` and `dry`.
#' @return `out`.
write_sentinel_detection_chart <- function(out, overlap_file, dates) {
  # One row per size band and season.
  bars <- readr::read_csv(overlap_file, show_col_types = FALSE) |>
    dplyr::filter(pond_area != "all") |>
    tidyr::pivot_longer(
      tidyr::starts_with("overlapped_"),
      names_to = "season",
      names_prefix = "overlapped_",
      values_to = "overlapped"
    ) |>
    dplyr::mutate(
      pond_area = factor(pond_area, pond_size_labels),
      date = factor(
        dates[season],
        dates,
        labels = format_display_date(dates)
      ),
      share = overlapped / ponds,
      label = sprintf("%d of %d", overlapped, ponds)
    )
  dodge <- ggplot2::position_dodge(width = 0.8)
  plot <- ggplot2::ggplot(
    bars,
    ggplot2::aes(x = .data$pond_area, y = .data$share, fill = .data$date)
  ) +
    ggplot2::geom_col(position = dodge, width = 0.75) +
    ggplot2::geom_text(
      ggplot2::aes(label = .data$label),
      position = dodge,
      vjust = -0.4,
      size = 2.8,
      color = colors$muted
    ) +
    ggplot2::scale_y_continuous(
      labels = scales::label_percent(),
      limits = c(0, 1)
    ) +
    ggplot2::scale_fill_brewer(palette = brewer_palette, name = NULL) +
    ggplot2::labs(
      title = "Ponds with Sentinel-2 water, by pond size",
      x = "Pond area",
      y = "Ponds with Sentinel-2 water (%)"
    ) +
    chart_theme() +
    ggplot2::theme(legend.position = "top")
  save_plot(plot, out, width = 7, height = 4.5)
}

#' Build each season's Sentinel-2 water areas.
#'
#' For each season, create polygons from OmniWaterMask masks on farm
#' and grazing land. Keep those of `min_area` or more. Find areas that
#' exist in both rainy and dry seasons.
#'
#' @param masks Paths of the masks from [build_water_masks()], named
#'   `rainy_...` and `dry_...`.
#' @param farmland_file Path to the coastal farmland GeoPackage.
#' @param min_area Smallest area to keep, in square meters (m²).
#' @return Paths of `sentinel_owm_rainy.gpkg`, `sentinel_owm_dry.gpkg` and
#'   `sentinel_owm_both.gpkg` in data/derived.
build_sentinel_water <- function(masks, farmland_file, min_area) {
  rainy <- filter_farm_owm(
    "data/derived/sentinel_owm_rainy.gpkg",
    build_farm_owm(
      tempfile(fileext = ".gpkg"),
      stringr::str_subset(masks, "/rainy_"),
      farmland_file
    ),
    min_area
  )
  dry <- filter_farm_owm(
    "data/derived/sentinel_owm_dry.gpkg",
    build_farm_owm(
      tempfile(fileext = ".gpkg"),
      stringr::str_subset(masks, "/dry_"),
      farmland_file
    ),
    min_area
  )
  both <- build_sentinel_owm_both(
    "data/derived/sentinel_owm_both.gpkg",
    rainy,
    dry
  )
  c(rainy, dry, both)
}

#' Calculate NDWI on the filtered ponds and OWM water areas.
#'
#' @param ponds_file Path to the filtered ponds GeoPackage.
#' @param water_files Paths from [build_sentinel_water()].
#' @param files Paths from [download_sentinel_scenes()]; uses the VRTs.
#' @param dates Named character vector of dates, named `rainy` and `dry`.
#' @return Paths of `sentinel_ndwi.csv` (filtered ponds),
#'   `sentinel_owm_rainy_ndwi.csv` and `sentinel_owm_dry_ndwi.csv` in
#'   data/derived, from [write_sentinel_ndwi()].
write_sentinel_ndwi_files <- function(ponds_file, water_files, files, dates) {
  c(
    write_sentinel_ndwi(
      "data/derived/sentinel_ndwi.csv",
      ponds_file,
      files,
      dates
    ),
    write_sentinel_ndwi(
      "data/derived/sentinel_owm_rainy_ndwi.csv",
      stringr::str_subset(water_files, "/sentinel_owm_rainy\\.gpkg$"),
      files,
      dates
    ),
    write_sentinel_ndwi(
      "data/derived/sentinel_owm_dry_ndwi.csv",
      stringr::str_subset(water_files, "/sentinel_owm_dry\\.gpkg$"),
      files,
      dates
    )
  )
}

#' Write the Sentinel-2 tables and charts.
#'
#' @param ndwi_files Paths from [write_sentinel_ndwi_files()].
#' @param ponds_file Path to the filtered ponds GeoPackage.
#' @param water_files Paths from [build_sentinel_water()].
#' @param dates Named character vector of dates, named `rainy` and `dry`.
#' @return Paths of the tables (data/derived) and charts (data/figures).
write_sentinel_report <- function(ndwi_files, ponds_file, water_files, dates) {
  ponds_ndwi <- stringr::str_subset(ndwi_files, "/sentinel_ndwi\\.csv$")
  rainy_ndwi <- stringr::str_subset(
    ndwi_files,
    "/sentinel_owm_rainy_ndwi\\.csv$"
  )
  dry_ndwi <- stringr::str_subset(ndwi_files, "/sentinel_owm_dry_ndwi\\.csv$")
  overlap <- write_sentinel_overlap(
    "data/derived/sentinel_owm_overlap.csv",
    ponds_file,
    stringr::str_subset(water_files, "/sentinel_owm_rainy\\.gpkg$"),
    stringr::str_subset(water_files, "/sentinel_owm_dry\\.gpkg$")
  )
  c(
    write_sentinel_chart(
      "data/figures/sentinel_ndwi_area.png",
      ponds_ndwi,
      dates
    ),
    write_sentinel_ndwi_by_size(
      "data/derived/sentinel_ndwi_by_size.csv",
      ponds_ndwi
    ),
    write_sentinel_owm_chart(
      "data/figures/sentinel_owm_ndwi_area.png",
      rainy_ndwi,
      dry_ndwi,
      dates
    ),
    write_sentinel_owm_seasons(
      "data/derived/sentinel_owm_seasons.csv",
      rainy_ndwi,
      dry_ndwi
    ),
    overlap,
    write_sentinel_detection_chart(
      "data/figures/sentinel_detection_by_size.png",
      overlap,
      dates
    )
  )
}
