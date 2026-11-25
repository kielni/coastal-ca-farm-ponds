# Download National Agriculture Imagery Program (NAIP) imagery for the study
# area:
#   - tile footprints and image links from the Planetary Computer STAC API
#   - GeoTIFFs for tiles that intersect farm or grazing land, from AWS
#   - a VRT mosaic over the tiles

#' List NAIP 2022 tiles for the study area and mark the ones on farmland
#'
#' Source: USDA Farm Service Agency NAIP, California 2022 (flown May 2022),
#' 0.6 m, 4 bands (red, green, blue, NIR), as cloud-optimized GeoTIFFs from
#' the Microsoft Planetary Computer STAC API, collection `naip`, searched by
#' bounding box. The year matches FMMP 2022 Important Farmland, the latest
#' FMMP release.
#' https://planetarycomputer.microsoft.com/dataset/naip
#'
#' A tile is `needed` when its footprint intersects farmland or grazing land
#' (`land_use`) in the coastal zone.
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the search returns tiles that
#'   intersect it.
#' @param farmland Path to the derived FMMP GeoPackage
#'   (`data/derived/farmland.gpkg`, EPSG:26910) with a `land_use` column.
#' @return `out`, invisibly. Writes one footprint polygon per tile in
#'   EPSG:4326 with `id`, `datetime`, `gsd`, `epsg` (the image's CRS),
#'   `href` (image URL) and `needed`.
naip_tiles <- function(out, bbox, farmland) {
  logger::log_info(
    "Loading NAIP 2022 tile list from planetarycomputer.microsoft.com (STAC)"
  )
  # The STAC API returns items as a GeoJSON FeatureCollection. Save it once
  # and read it twice: sf::st_read() for footprints and properties, jsonlite for
  # the image links, which sf's GDAL (3.8.5) drops from nested `assets`.
  url <- paste0(
    "https://planetarycomputer.microsoft.com/api/stac/v1/search",
    "?collections=naip&bbox=",
    paste(bbox, collapse = ","),
    "&datetime=2022-01-01/2022-12-31&limit=200"
  )
  response <- tempfile(fileext = ".geojson")
  download.file(url, response, quiet = TRUE)
  items <- jsonlite::read_json(response)
  rels <- vapply(items$links, \(link) link$rel, character(1))
  if ("next" %in% rels) {
    stop("NAIP search has more pages; add paging")
  }

  tiles <- sf::st_read(response, quiet = TRUE)
  ids <- vapply(items$features, \(item) item$id, character(1))
  hrefs <- vapply(
    items$features,
    \(item) item$assets$image$href,
    character(1)
  )
  epsgs <- vapply(
    items$features,
    \(item) item$properties[["proj:epsg"]],
    numeric(1)
  )
  match_ids <- match(tiles$id, ids)
  tiles$epsg <- epsgs[match_ids]
  tiles$href <- hrefs[match_ids]
  tiles <- tiles[, c("id", "datetime", "gsd", "epsg", "href")]

  # In November 2026 the study area bbox matched 77 tiles (all EPSG:26910,
  # flown 2022-05-18 and 2022-05-19, 33.3 GB); 45 intersect farmland or
  # grazing land (19.9 GB).
  land <- sf::st_read(farmland, quiet = TRUE)
  land <- land[land$land_use %in% c("farmland", "grazing"), ]
  footprints <- sf::st_transform(tiles, 26910)
  tiles$needed <- lengths(sf::st_intersects(footprints, land)) > 0

  logger::log_info("{sum(tiles$needed)} of {nrow(tiles)} NAIP tiles needed")
  sf::st_write(tiles, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(tiles)} NAIP tile footprints to {out}")
  invisible(out)
}

#' Download the needed NAIP tiles from AWS
#'
#' Source: the same NAIP 2022 cloud-optimized GeoTIFFs as the Planetary
#' Computer (identical file sizes, November 2026), from the AWS Open Data
#' bucket `naip-analytic` in us-west-2, which is closer to California than
#' the Planetary Computer's Amsterdam storage. The bucket is Requester Pays:
#' the downloader pays transfer, about $1.80 for the 45 tiles (19.9 GB).
#' Before running, set up AWS credentials in any form paws supports.
#' https://registry.opendata.aws/naip/
#'
#' Saves each needed tile unchanged (4 Byte bands red, green, blue, NIR,
#' EPSG:26910), so OmniWaterMask can read it with
#' `band_order = c(1, 2, 3, 4)`. Skips tiles already downloaded, so a rerun
#' continues after a failure.
#'
#' @param tiles Path to the tile GeoPackage written by `naip_tiles()`.
#' @param dir Directory for the GeoTIFFs, named `<id>.tif`.
#' @return Paths of the needed tiles' GeoTIFFs, invisibly.
naip_images <- function(tiles, dir) {
  needed <- sf::st_read(tiles, quiet = TRUE)
  needed <- needed[needed$needed, ]
  # Keys look like ca/2022/60cm/rgbir_cog/37122/m_3712264_sw_10_060_20220519.tif:
  # the tile id without its "ca_" prefix, in a folder named for the first
  # five digits of the quadrangle.
  names <- sub("^ca_", "", needed$id)
  quads <- substr(sub("^m_", "", names), 1, 5)
  keys <- paste0("ca/2022/60cm/rgbir_cog/", quads, "/", names, ".tif")

  s3 <- paws::s3(config = list(region = "us-west-2"))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  paths <- file.path(dir, paste0(needed$id, ".tif"))
  # Each download costs money, so say how many will run before starting.
  logger::log_info(
    "Downloading {sum(!file.exists(paths))} of {length(paths)} needed NAIP ",
    "tiles from s3://naip-analytic (requester pays); the rest are in {dir}"
  )
  for (i in seq_along(paths)) {
    if (file.exists(paths[[i]])) {
      next
    }
    logger::log_info("Downloading {needed$id[[i]]} ({i}/{length(paths)})")
    # Write to .part and rename on success, so a failed download never
    # leaves a file that looks complete.
    part <- paste0(paths[[i]], ".part")
    s3$download_file(
      Bucket = "naip-analytic",
      Key = keys[[i]],
      Filename = part,
      RequestPayer = "requester"
    )
    file.rename(part, paths[[i]])
  }
  logger::log_info("{length(paths)} NAIP tiles in {dir}")
  invisible(paths)
}

#' Build a VRT mosaic over the downloaded NAIP tiles
#'
#' The VRT references the GeoTIFFs without copying them, so ArcGIS Pro, QGIS,
#' `terra::vrt()` and `make preview` open the study area as one image. All
#' tiles share EPSG:26910, 0.6 m pixels and 4 bands, so the VRT needs no
#' resampling.
#'
#' @param out Path for the VRT.
#' @param images Paths of the tile GeoTIFFs, from `naip_images()`.
#' @return `out`, invisibly.
naip_vrt <- function(out, images) {
  missing <- images[!file.exists(images)]
  if (length(missing) > 0) {
    stop(paste("missing NAIP tiles:", paste(missing, collapse = ", ")))
  }
  # GDAL stores source paths relative to the VRT when they share a parent
  # directory, so the data/raw/naip folder can move as a unit.
  sf::gdal_utils(
    "buildvrt",
    source = images,
    destination = out,
    options = "-overwrite"
  )
  logger::log_info("Built {out} over {length(images)} tiles")
  invisible(out)
}

#' Mean NDWI and mean NIR over the NAIP cells inside each polygon
#'
#' Uses the cells whose centers lie inside the polygon. NDWI is McFeeters'
#' (green - NIR) / (green + NIR), computed per cell, then averaged; water is
#' usually above 0.
#'
#' @param polygons `sf` polygons in the raster's CRS (EPSG:26910).
#' @param naip `SpatRaster` with NAIP bands red, green, blue, NIR.
#' @return Data frame with `mean_ndwi` and `mean_nir`, one row per polygon,
#'   in the order of `polygons`.
feature_means <- function(polygons, naip) {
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
