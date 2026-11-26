# Download National Agriculture Imagery Program (NAIP) imagery for the study
# area:
#   - tile footprints and image links from the Planetary Computer STAC API
#   - GeoTIFFs for tiles that intersect farm or grazing land, from requester-pays AWS bucket
#  Then create a VRT mosaic over the tiles.

#' List the NAIP 2022 tiles that cover farmland in the study area
#'
#' Source: USDA Farm Service Agency NAIP, California 2022 (flown May 2022),
#' 0.6 m, 4 bands (red, green, blue, NIR). Cloud-optimized GeoTIFFs from
#' the Microsoft Planetary Computer STAC API, collection `naip`. Limit by
#' bounding box. Match the year to the latest FMMP Important Farmland.
#' https://planetarycomputer.microsoft.com/dataset/naip
#'
#' Keep the tiles where footprint intersects farmland or grazing land
#' (`land_use`) in the coastal zone.
#'
#' @param out Path for the output GeoPackage.
#' @param bbox `sf` bbox in EPSG:4326; the search returns tiles that
#'   intersect it.
#' @param farmland Path to the derived FMMP GeoPackage
#'   (`data/derived/coastal_farmland.gpkg`, EPSG:26910) with a `land_use` column.
#' @return `out`, invisibly. Writes one footprint polygon per tile in
#'   EPSG:4326 with `id`, `datetime`, `gsd`, `epsg` (the image's CRS),
#'   `href` (image URL).
download_naip_tile_list <- function(out, bbox, farmland) {
  logger::log_info(
    "Loading NAIP 2022 tile list from planetarycomputer.microsoft.com (STAC)"
  )
  response <- httr2::request(
    "https://planetarycomputer.microsoft.com/api/stac/v1/search"
  ) |>
    httr2::req_url_query(
      collections = "naip",
      bbox = paste(bbox, collapse = ","),
      datetime = "2022-01-01/2022-12-31",
      limit = 200
    ) |>
    httr2::req_perform()
  # nolint start: commented_code_linter.
  #   {
  #     "type": "FeatureCollection",
  #     "links": [
  #       {"rel": "root", "href": "https://planetarycomputer.microsoft.com/api/stac/v1/"},
  #       {"rel": "self", "href": "https://planetarycomputer.microsoft.com/api/stac/v1/search?collections=naip"}
  #     ],
  #     "features": [
  #       {
  #         "id": "ca_m_3712246_ne_10_060_20220519",
  #         "properties": {"datetime": "2022-05-19T16:00:00Z", "gsd": 0.6, "proj:epsg": 26910},
  #         "assets": {"image": {"href": "https://naipeuwest.blob.core.windows.net/naip/v002/ca/2022/ca_060cm_2022/37122/m_3712246_ne_10_060_20220519.tif"}}
  #       }
  #     ]
  #   }
  # nolint end
  # A "next" link appears when more pages follow.

  # Load features from `properties`. Does not include image link or top-level links.
  tiles <- sf::st_read(httr2::resp_body_string(response), quiet = TRUE)

  # Load as JSON to access the image and pagination links.
  items <- httr2::resp_body_json(response, simplifyVector = TRUE)
  if ("next" %in% items$links$rel) {
    stop("NAIP search has more pages; add paging")
  }
  features <- items$features
  # join by id and add href (image link) from `assets`
  tiles <- tiles |>
    dplyr::mutate(
      epsg = proj.epsg,
      href = features$assets$image$href[match(id, features$id)]
    ) |>
    dplyr::select(id, datetime, gsd, epsg, href)

  # Bounding box matches 77 tiles flown 2022-05-18 and 2022-05-19;
  # 45 intersect farmland or grazing land .
  land <- sf::st_read(farmland, quiet = TRUE) |>
    dplyr::filter(land_use %in% c("farmland", "grazing"))
  # reproject to match farmland dataset
  footprints <- sf::st_transform(tiles, 26910)
  on_farmland <- lengths(sf::st_intersects(footprints, land)) > 0
  logger::log_info(
    "{sum(on_farmland)} of {nrow(tiles)} NAIP tiles cover farm or grazing land"
  )
  tiles <- dplyr::filter(tiles, on_farmland)
  sf::st_write(tiles, out, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {nrow(tiles)} NAIP tile footprints to {out}")
  invisible(out)
}

#' Download the NAIP tiles from AWS, if not already present
#'
#' Source: the same NAIP 2022 cloud-optimized GeoTIFFs as the Planetary
#' Computer from the AWS Open Data bucket `naip-analytic` in us-west-2.
#' The bucket is Requester Pays, about $1.80 for the 45 tiles (19.9 GB).
#' Before running, set up AWS credentials in any form the paws package supports.
#' https://registry.opendata.aws/naip/
#'
#' Skip tiles already downloaded, so a rerun continues after a failure.
#'
#' @param tiles Path to the tile GeoPackage written by
#'   `download_naip_tile_list()`.
#' @param dir Directory for the GeoTIFFs, named `<id>.tif`.
#' @return Paths of the tiles' GeoTIFFs, invisibly.
download_naip_tiles <- function(tiles, dir) {
  footprints <- sf::st_read(tiles, quiet = TRUE)
  # Keys look like ca/2022/60cm/rgbir_cog/37122/m_3712264_sw_10_060_20220519.tif:
  # the tile id without its "ca_" prefix, in a folder named for the first
  # five digits of the quadrangle.
  names <- sub("^ca_", "", footprints$id)
  quads <- substr(sub("^m_", "", names), 1, 5)
  keys <- paste0("ca/2022/60cm/rgbir_cog/", quads, "/", names, ".tif")

  s3 <- paws::s3(config = list(region = "us-west-2"))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  paths <- file.path(dir, paste0(footprints$id, ".tif"))
  # Each download costs money, so say how many will run before starting.
  logger::log_info(
    "{sum(!file.exists(paths))} of {length(paths)} NAIP tiles needed ",
    "from s3://naip-analytic (requester pays)"
  )
  for (i in seq_along(paths)) {
    if (file.exists(paths[[i]])) {
      next
    }
    logger::log_info("Downloading {footprints$id[[i]]} ({i}/{length(paths)})")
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
#' The VRT references the GeoTIFFs without copying them, so tools can open
#' the study area as one image.
#'
#' @param out Path for the VRT.
#' @param images Paths of the tile GeoTIFFs, from `download_naip_tiles()`.
#' @return `out`, invisibly.
build_naip_vrt <- function(out, images) {
  missing <- images[!file.exists(images)]
  if (length(missing) > 0) {
    stop(paste("missing NAIP tiles:", paste(missing, collapse = ", ")))
  }
  sf::gdal_utils(
    "buildvrt",
    source = images,
    destination = out,
    options = "-overwrite"
  )
  logger::log_info("Built {out} over {length(images)} tiles")
  invisible(out)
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
calculate_ndwi_nir <- function(polygons, naip) {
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
