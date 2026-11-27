# Sentinel-2 on two dates, in the rainy season and at the end of the dry
# season:
#   - scene list from the Planetary Computer STAC API
#   - blue, green, red, NIR and scene classification bands, clipped to the
#     ponds in each tile, then a VRT mosaic per date and band and a 4-band
#     GeoTIFF per scene
#   - NDWI at each filtered pond's representative point, charts, and a
#     seasonal or perennial class
#   - OmniWaterMask water areas that hold water in both seasons

# Bands to download, 10 m: blue (B02), green (B03), red (B04) and NIR (B08);
# green and NIR for NDWI, all four for OmniWaterMask. The scene
# classification (SCL, 20 m) masks clouds.
sentinel_bands <- c("B02", "B03", "B04", "B08", "SCL")

# Pond size bands for the Sentinel tables, in square meters (m²): 10 m
# pixels miss most ponds under 1,000 m² and resolve ponds over 3,000 m².
pond_size_breaks <- c(0, 1000, 3000, 10000, Inf)
pond_size_labels <- c(
  "under 1,000 m²",
  "1,000–3,000 m²",
  "3,000–10,000 m²",
  "over 10,000 m²"
)

#' List the Sentinel-2 scenes on given dates that cover the ponds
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
#'   (its name in `dates`), `tile`, `scene_id`, `epsg`,
#'   `processing_baseline` and one unsigned image URL per band in
#'   `sentinel_bands`.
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
    # Footprints from the GeoJSON; properties and image links from the JSON,
    # where nested names like `s2:mgrs_tile` keep their spelling.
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
      processing_baseline = as.numeric(
        features$properties$`s2:processing_baseline`
      ),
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

  on_ponds <- lengths(sf::st_intersects(
    sf::st_transform(scenes, 26910),
    ponds
  )) >
    0
  scenes <- dplyr::filter(scenes, on_ponds)
  stopifnot(
    "more than one scene per tile and date" = !any(duplicated(
      paste(scenes$date, scenes$tile)
    )),
    # Baseline 04.00 and later store reflectance with an offset that
    # write_sentinel_ndwi() removes.
    "a scene predates processing baseline 04.00" = all(
      scenes$processing_baseline >= 4
    )
  )
  logger::log_info(
    "{nrow(scenes)} Sentinel-2 scenes cover the ponds: ",
    "{paste(scenes$date, scenes$tile, collapse = ', ')}"
  )
  write_gpkg(scenes, out)
}

#' Download the ponds' extent of each Sentinel-2 scene, if not already present
#'
#' Read only the extent of the ponds in each scene's footprint, plus 20 m
#' (one SCL pixel) so edge pixels stay whole, from the remote
#' cloud-optimized GeoTIFFs. Keep each scene's grid and CRS. Reading is free
#' with a SAS token from the Planetary Computer token API; no account is
#' needed.
#'
#' Skip files already downloaded, so a rerun continues after a failure.
#' Then build a VRT mosaic per date and band over the scenes, and one 4-band
#' GeoTIFF per scene for OmniWaterMask.
#'
#' @param scenes_file Path to the GeoPackage from [find_sentinel_scenes()].
#' @param ponds_file Path to the filtered ponds GeoPackage (EPSG:26910).
#' @param dir Directory for the GeoTIFFs, named `<scene_id>_<band>.tif`;
#'   the VRTs, named `<date>_<band>.vrt` with the date's name from
#'   `find_sentinel_scenes()` (for example `rainy_B03.vrt`); and the 4-band
#'   GeoTIFFs, named `<date>_<tile>_rgbn.tif` (for example
#'   `rainy_10SEG_rgbn.tif`).
#' @return Paths of the GeoTIFFs, the VRTs and the 4-band GeoTIFFs.
download_sentinel_scenes <- function(scenes_file, ponds_file, dir) {
  scenes <- sf::st_read(scenes_file, quiet = TRUE)
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  # One row per scene and band.
  files <- expand.grid(
    band = sentinel_bands,
    scene_id = scenes$scene_id,
    stringsAsFactors = FALSE
  )
  paths <- file.path(dir, sprintf("%s_%s.tif", files$scene_id, files$band))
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
  logger::log_info("{length(paths)} Sentinel-2 files in {dir}")

  # One row per date and band.
  mosaics <- expand.grid(
    band = sentinel_bands,
    date = unique(scenes$date),
    stringsAsFactors = FALSE
  )
  vrts <- purrr::pmap_chr(mosaics, \(band, date) {
    ids <- scenes$scene_id[scenes$date == date]
    sources <- paths[basename(paths) %in% sprintf("%s_%s.tif", ids, band)]
    out <- file.path(dir, sprintf("%s_%s.vrt", date, band))
    sf::gdal_utils(
      "buildvrt",
      source = sources,
      destination = out,
      options = "-overwrite"
    )
    logger::log_info("Built {out} over {length(sources)} scenes")
    out
  })

  # One 4-band GeoTIFF per scene for OmniWaterMask, in the band order
  # tools/owm.py passes: red, green, blue, NIR.
  stacks <- purrr::pmap_chr(
    sf::st_drop_geometry(scenes)[c("scene_id", "date", "tile")],
    \(scene_id, date, tile) {
      bands <- file.path(
        dir,
        sprintf("%s_%s.tif", scene_id, c("B04", "B03", "B02", "B08"))
      )
      stack <- tempfile(fileext = ".vrt")
      sf::gdal_utils(
        "buildvrt",
        source = bands,
        destination = stack,
        options = "-separate"
      )
      out <- file.path(dir, sprintf("%s_%s_rgbn.tif", date, tile))
      sf::gdal_utils(
        "translate",
        source = stack,
        destination = out,
        options = c("-co", "COMPRESS=DEFLATE")
      )
      logger::log_info("Wrote {out}")
      out
    }
  )
  c(paths, vrts, stacks)
}

#' Write each pond's Sentinel-2 NDWI on each date, and its seasonality
#'
#' Compute NDWI (green - NIR) / (green + NIR) per 10 m pixel, after removing
#' the reflectance offset of processing baseline 04.00 and later (Level-2A
#' values are reflectance × 10000 + 1000). Set pixels the scene
#' classification marks as cloud shadow (3), cloud (8, 9) or thin cirrus
#' (10) to NA.
#' https://sentinels.copernicus.eu/web/sentinel/-/copernicus-sentinel-2-major-products-upgrade-upcoming
#'
#' Take each pond's value from the one pixel under its representative
#' point (`sf::st_point_on_surface()`, the point `pond_id` comes from),
#' which always lies inside the pond, so pixels along the pond's edge, which
#' mix water and land, don't count.
#'
#' A pond has water on a date when its NDWI is `min_water_ndwi` or more:
#' "perennial" with water in the rainy and dry seasons, "seasonal" in the
#' rainy season only, "dry season only", "no water" on neither date, and
#' "unknown" when clouds cover its point on either date.
#'
#' @param out Path for the output CSV.
#' @param ponds_file Path to the filtered ponds GeoPackage, with `pond_id`
#'   and `area_m2`.
#' @param files Paths from [download_sentinel_scenes()]; uses the VRTs.
#' @param dates Named character vector of dates, named `rainy` and
#'   `dry` (season); the names match the VRTs.
#' @param min_water_ndwi Smallest NDWI that counts as water.
#' @return `out`. Writes one row per pond: `pond_id`, `area_m2`,
#'   `ndwi_rainy` and `ndwi_dry` (NA when clouds cover the pond's point),
#'   and `seasonality`.
write_sentinel_ndwi <- function(out, ponds_file, files, dates, min_water_ndwi) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  points <- sf::st_point_on_surface(sf::st_geometry(ponds))
  values <- purrr::map(names(dates), \(date) {
    vrts <- stats::setNames(
      files[match(
        sprintf("%s_%s.vrt", date, sentinel_bands),
        basename(files)
      )],
      sentinel_bands
    )
    green <- terra::rast(vrts[["B03"]]) - 1000
    nir <- terra::rast(vrts[["B08"]]) - 1000
    # Cloud shadow (3), cloud (8, 9) and thin cirrus (10) become NA, then
    # mask() sets NDWI to NA wherever the scene classification is NA.
    clear <- terra::rast(vrts[["SCL"]]) |>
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

#' Write a scatter of pond area against Sentinel-2 NDWI on each date
#'
#' One dot per pond and date, colored by date, with a pond's dots joined by
#' a line, so a pond whose NDWI drops from one date to the next stands out.
#' The chart holds a title but no caption, so the writeup supplies the
#' caption.
#'
#' Text for the writeup:
#'   - Caption: Sentinel-2 NDWI at a point inside each filtered pond in the
#'     rainy season (2026-03-24) and at the end of the dry season
#'     (2026-10-15).
#'
#' @param out Path for the PNG.
#' @param ndwi_file Path to the CSV from [write_sentinel_ndwi()].
#' @param dates Named character vector of dates, in the order to show them.
#' @param min_water_ndwi Smallest NDWI that counts as water, drawn as a
#'   dashed line.
#' @return `out`.
write_sentinel_chart <- function(out, ndwi_file, dates, min_water_ndwi) {
  ndwi <- read.csv(ndwi_file)
  points <- purrr::map(names(dates), \(date) {
    data.frame(
      pond_id = ndwi$pond_id,
      area_m2 = ndwi$area_m2,
      date = dates[[date]],
      ndwi = ndwi[[paste0("ndwi_", date)]]
    )
  }) |>
    dplyr::bind_rows() |>
    dplyr::filter(!is.na(ndwi)) |>
    dplyr::mutate(date = factor(date, dates))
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
      y = "NDWI at pond point (−1 to 1)"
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

#' Write a scatter of area against Sentinel-2 NDWI for each season's
#' OmniWaterMask water areas, on that season's date
#'
#' One dot per area, colored by season: rainy-season areas at their
#' rainy-season NDWI, dry-season areas at their dry-season NDWI. The two
#' seasons' areas are separate features, so no line joins them. The chart
#' holds a title but no caption, so the writeup supplies the caption.
#'
#' Text for the writeup:
#'   - Caption: Sentinel-2 NDWI at a point inside each OmniWaterMask water
#'     area of 300 m² or more on farm and grazing land, found in the rainy
#'     season (2026-03-24) and at the end of the dry season (2026-10-15).
#'
#' @param out Path for the PNG.
#' @param rainy_ndwi_file,dry_ndwi_file Paths to the CSVs from
#'   [write_sentinel_ndwi()] for each season's areas.
#' @param dates Named character vector of dates, named `rainy` and `dry`.
#' @param min_water_ndwi Smallest NDWI that counts as water, drawn as a
#'   dashed line.
#' @return `out`.
write_sentinel_owm_chart <- function(
  out,
  rainy_ndwi_file,
  dry_ndwi_file,
  dates,
  min_water_ndwi
) {
  rainy <- read.csv(rainy_ndwi_file)
  dry <- read.csv(dry_ndwi_file)
  areas <- dplyr::bind_rows(
    data.frame(
      area_m2 = rainy$area_m2,
      ndwi = rainy$ndwi_rainy,
      date = dates[["rainy"]]
    ),
    data.frame(
      area_m2 = dry$area_m2,
      ndwi = dry$ndwi_dry,
      date = dates[["dry"]]
    )
  ) |>
    dplyr::filter(!is.na(ndwi)) |>
    dplyr::mutate(date = factor(date, dates))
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
      y = "NDWI at area point (−1 to 1)"
    ) +
    chart_theme() +
    ggplot2::theme(legend.position = "top")
  save_plot(plot, out, width = 7, height = 4.5)
}

#' Count the filtered ponds that overlap Sentinel-2 OmniWaterMask water, by
#' pond size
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
      pond_area = cut(area_m2, pond_size_breaks, labels = pond_size_labels),
      overlapped_rainy = lengths(sf::st_intersects(ponds, rainy)) > 0,
      overlapped_dry = lengths(sf::st_intersects(ponds, dry)) > 0
    ) |>
    sf::st_drop_geometry()
  by_size <- ponds |>
    dplyr::summarise(
      ponds = dplyr::n(),
      overlapped_rainy = sum(overlapped_rainy),
      overlapped_dry = sum(overlapped_dry),
      .by = pond_area
    ) |>
    dplyr::arrange(pond_area) |>
    dplyr::mutate(pond_area = as.character(pond_area))
  overlap <- dplyr::bind_rows(
    by_size,
    data.frame(
      pond_area = "all",
      ponds = nrow(ponds),
      overlapped_rainy = sum(ponds$overlapped_rainy),
      overlapped_dry = sum(ponds$overlapped_dry)
    )
  )
  logger::log_info(
    "{sum(ponds$overlapped_rainy)} of {nrow(ponds)} ponds overlap rainy-season ",
    "Sentinel water, {sum(ponds$overlapped_dry)} dry-season"
  )
  write_csv(overlap, out)
}

#' Write the median Sentinel-2 NDWI of the filtered ponds by pond size
#'
#' @param out Path for the output CSV.
#' @param ndwi_file Path to the CSV from [write_sentinel_ndwi()] for the
#'   filtered ponds, with `area_m2`, `ndwi_rainy` and `ndwi_dry`.
#' @return `out`. Writes one row per size band, then "all": `pond_area`,
#'   `ponds`, `median_ndwi_rainy` and `median_ndwi_dry`.
write_sentinel_ndwi_by_size <- function(out, ndwi_file) {
  ndwi <- read.csv(ndwi_file) |>
    dplyr::mutate(
      pond_area = cut(area_m2, pond_size_breaks, labels = pond_size_labels)
    )
  by_size <- ndwi |>
    dplyr::summarise(
      ponds = dplyr::n(),
      median_ndwi_rainy = median(ndwi_rainy, na.rm = TRUE),
      median_ndwi_dry = median(ndwi_dry, na.rm = TRUE),
      .by = pond_area
    ) |>
    dplyr::arrange(pond_area) |>
    dplyr::mutate(pond_area = as.character(pond_area))
  medians <- dplyr::bind_rows(
    by_size,
    data.frame(
      pond_area = "all",
      ponds = nrow(ndwi),
      median_ndwi_rainy = median(ndwi$ndwi_rainy, na.rm = TRUE),
      median_ndwi_dry = median(ndwi$ndwi_dry, na.rm = TRUE)
    )
  ) |>
    dplyr::mutate(dplyr::across(dplyr::starts_with("median"), \(x) round(x, 2)))
  write_csv(medians, out)
}

#' Write a summary of each season's Sentinel-2 OmniWaterMask water areas
#'
#' @param out Path for the output CSV.
#' @param rainy_ndwi_file,dry_ndwi_file Paths to the CSVs from
#'   [write_sentinel_ndwi()] for each season's water areas.
#' @return `out`. Writes one row per season the areas were found in:
#'   `season`, `areas`, `median_ndwi_rainy`, `median_ndwi_dry`, and the
#'   number of areas in each class from [write_sentinel_ndwi()].
write_sentinel_owm_seasons <- function(out, rainy_ndwi_file, dry_ndwi_file) {
  areas <- dplyr::bind_rows(
    dplyr::mutate(read.csv(rainy_ndwi_file), season = "rainy"),
    dplyr::mutate(read.csv(dry_ndwi_file), season = "dry")
  )
  seasons <- areas |>
    dplyr::summarise(
      areas = dplyr::n(),
      median_ndwi_rainy = round(median(ndwi_rainy, na.rm = TRUE), 2),
      median_ndwi_dry = round(median(ndwi_dry, na.rm = TRUE), 2),
      perennial = sum(seasonality == "perennial"),
      seasonal = sum(seasonality == "seasonal"),
      dry_season_only = sum(seasonality == "dry season only"),
      no_water = sum(seasonality == "no water"),
      unknown = sum(seasonality == "unknown"),
      .by = season
    )
  write_csv(seasons, out)
}

#' Write a bar chart of the share of filtered ponds that hold Sentinel-2
#' OmniWaterMask water, by pond size and season
#'
#' Each bar is labeled with its count (for example "26 of 83"). The chart
#' holds a title but no caption, so the writeup supplies the caption.
#'
#' Text for the writeup:
#'   - Caption: share of the filtered ponds that overlap a Sentinel-2
#'     OmniWaterMask water area of 300 m² or more, in the rainy season
#'     (2026-03-24) and at the end of the dry season (2026-10-15).
#'
#' @param out Path for the PNG.
#' @param overlap_file Path to the CSV from [write_sentinel_overlap()].
#' @param dates Named character vector of dates, named `rainy` and `dry`.
#' @return `out`.
write_sentinel_detection_chart <- function(out, overlap_file, dates) {
  overlap <- read.csv(overlap_file) |>
    dplyr::filter(pond_area != "all")
  bars <- dplyr::bind_rows(
    data.frame(
      pond_area = overlap$pond_area,
      ponds = overlap$ponds,
      overlapped = overlap$overlapped_rainy,
      date = dates[["rainy"]]
    ),
    data.frame(
      pond_area = overlap$pond_area,
      ponds = overlap$ponds,
      overlapped = overlap$overlapped_dry,
      date = dates[["dry"]]
    )
  ) |>
    dplyr::mutate(
      pond_area = factor(pond_area, pond_size_labels),
      date = factor(date, dates),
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
