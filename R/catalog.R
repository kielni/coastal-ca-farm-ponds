# Write pond catalog from analysis results.

#' Write the farm pond catalog.
#'
#' Add NWI, road, stream, and review rating to the filtered ponds.
#' Drop ponds rated "not_pond". Generate catalog id by enumerating pond
#' representative points north to south, then west to east.
#'
#' @param dir Directory for the catalog files.
#' @param ponds_file Path to the filtered ponds GeoPackage
#'   ([filter_pond_candidates()]), in EPSG:26910.
#' @param nwi_metadata_file Path to the CSV from [write_nwi_metadata()].
#' @param road_distance_file Path to the CSV from [write_road_distance()].
#' @param stream_distance_file Path to the CSV from
#'   [write_stream_distance()].
#' @param ratings_file Path to the ratings CSV the review app writes.
#' @return Paths of the catalog files, each with `catalog_number`,
#'   `pond_id`, `review_rating` and the joined columns:
#'   - `<dir>/farm_pond_catalog.gpkg` (EPSG:26910): layer
#'     `farm_pond_catalog` with the pond outlines, and layer
#'     `farm_pond_catalog_points` with each pond's representative point
#'   - `<dir>/farm_pond_catalog.geojson` and
#'     `<dir>/farm_pond_catalog_points.geojson` (EPSG:4326, for the web
#'     map): the outlines and the points
write_pond_catalog <- function(
  dir,
  ponds_file,
  nwi_metadata_file,
  road_distance_file,
  stream_distance_file,
  ratings_file
) {
  ponds <- sf::st_read(ponds_file, quiet = TRUE)
  xy <- sf::st_coordinates(sf::st_point_on_surface(sf::st_geometry(ponds)))
  catalog <- ponds |>
    dplyr::mutate(easting = xy[, "X"], northing = xy[, "Y"]) |>
    dplyr::inner_join(read_latest_ratings(ratings_file), by = "pond_id") |>
    dplyr::filter(rating != "not_pond") |>
    dplyr::left_join(
      readr::read_csv(
        nwi_metadata_file,
        col_types = readr::cols(nwi_id = "c", nwi_image_year = "i"),
        show_col_types = FALSE
      ),
      by = "pond_id"
    ) |>
    dplyr::left_join(
      readr::read_csv(road_distance_file, show_col_types = FALSE),
      by = "pond_id"
    ) |>
    dplyr::left_join(
      readr::read_csv(stream_distance_file, show_col_types = FALSE),
      by = "pond_id"
    ) |>
    dplyr::arrange(dplyr::desc(northing), easting) |>
    dplyr::mutate(catalog_number = dplyr::row_number()) |>
    dplyr::select(
      catalog_number,
      pond_id,
      review_rating = rating,
      dplyr::everything(),
      -time,
      -easting,
      -northing
    )
  counts <- table(catalog$review_rating)
  logger::log_info(
    "Catalog: {nrow(catalog)} of {nrow(ponds)} filtered ponds, ",
    "{toString(paste(counts, names(counts)))}"
  )
  points <- sf::st_set_geometry(
    catalog,
    sf::st_point_on_surface(sf::st_geometry(catalog))
  )
  gpkg <- write_gpkg(catalog, file.path(dir, "farm_pond_catalog.gpkg"))
  # Add the points to the same GeoPackage as a second layer.
  sf::st_write(points, gpkg, layer = "farm_pond_catalog_points", quiet = TRUE)
  logger::log_info("Wrote layer farm_pond_catalog_points to {gpkg}")
  c(
    gpkg,
    write_geojson(catalog, file.path(dir, "farm_pond_catalog.geojson")),
    write_geojson(points, file.path(dir, "farm_pond_catalog_points.geojson"))
  )
}

#' Group ponds onto pages of nearby ponds.
#'
#' The lowest-numbered pond without a page starts the next page, with its
#' nearest ponds that have no page yet.
#'
#' @param points `sf` points in a projected CRS, in `catalog_number` order.
#' @param size Ponds per page.
#' @return Integer page number for each point.
assign_pages <- function(points, size) {
  distances <- sf::st_distance(points)
  page <- rep(NA_integer_, nrow(points))
  next_page <- 1L
  while (anyNA(page)) {
    free <- which(is.na(page))
    # The first free pond is at distance 0 from itself, so it comes first.
    nearest <- free[order(distances[free[[1]], free])]
    page[utils::head(nearest, size)] <- next_page
    next_page <- next_page + 1L
  }
  page
}

#' Write the pond card data and images for the catalog PDF.
#'
#' @param dir Directory for the card CSV and images.
#' @param catalog_file Path to farm_pond_catalog.gpkg
#'   ([write_pond_catalog()]); reads its points layer.
#' @param review_files Paths from [write_review_files()]; uses each pond's
#'   context_rgb.png.
#' @return Paths of `<dir>/catalog_cards.csv` and the images. The CSV has
#'   one row per pond in page order, with `page`, `catalog_number`, `lat`,
#'   `lon`, `maps_url`, `sources`, `review_rating`, one display text column
#'   per fact (empty when the fact doesn't apply), and the image and page
#'   map paths from the repo root, as `typst compile --root .` reads them.
write_catalog_cards <- function(dir, catalog_file, review_files) {
  points <- sf::st_read(
    catalog_file,
    layer = "farm_pond_catalog_points",
    quiet = TRUE
  ) |>
    dplyr::arrange(catalog_number)
  lon_lat <- sf::st_coordinates(sf::st_transform(points, 4326))
  cards <- points |>
    dplyr::mutate(
      page = assign_pages(points, size = 8),
      lat = sprintf("%.6f", lon_lat[, "Y"]),
      lon = sprintf("%.6f", lon_lat[, "X"])
    ) |>
    sf::st_drop_geometry() |>
    dplyr::arrange(page, catalog_number) |>
    dplyr::mutate(
      maps_url = paste0(
        "https://www.google.com/maps/dir/?api=1&destination=",
        lat,
        ",",
        lon
      ),
      source_label = dplyr::recode_values(
        sources,
        "both" ~ "NWI & OWM",
        "NWI only" ~ "NWI",
        "OWM only" ~ "OWM"
      ),
      rating_label = dplyr::if_else(review_rating == "unclear", "unclear", ""),
      area_text = paste0(
        scales::number(area_m2, accuracy = 1, big.mark = ","),
        " m²",
        dplyr::if_else(on_stream, ", on stream", "")
      ),
      nwi_text = dplyr::if_else(
        is.na(nwi_type),
        "",
        paste0("NWI: ", nwi_type, " (", nwi_image_year, ")")
      ),
      road_text = paste0(
        scales::number(road_distance_m, accuracy = 1, big.mark = ","),
        " m to ",
        road_group
      ),
      review_image = file.path(
        dirname(stringr::str_subset(review_files, "\\.gpkg$")),
        pond_id,
        "context_rgb.png"
      ),
      image = file.path(dir, "images", paste0(pond_id, ".jpg")),
      map = file.path(dir, "maps", paste0("page_", page, ".jpg"))
    )
  stopifnot(
    "a catalog pond has no review image" = all(
      cards$review_image %in% review_files
    )
  )
  dir.create(file.path(dir, "images"), recursive = TRUE, showWarnings = FALSE)
  purrr::walk2(
    cards$review_image,
    cards$image,
    \(from, to) {
      magick::image_write(magick::image_read(from), to, format = "jpeg")
    }
  )
  logger::log_info("Wrote {nrow(cards)} card images to {dir}/images")
  csv <- cards |>
    dplyr::mutate(image = paste0("/", image), map = paste0("/", map)) |>
    dplyr::select(
      page,
      catalog_number,
      pond_id,
      lat,
      lon,
      maps_url,
      source_label,
      rating_label,
      area_text,
      nwi_text,
      road_text,
      image,
      map
    ) |>
    write_csv(file.path(dir, "catalog_cards.csv"))
  c(csv, cards$image)
}

#' Find the map extent for one catalog page.
#'
#' A square centered on the page's ponds, padded by 25% of their larger
#' extent on each side.
#'
#' @param ponds `sf` points of the page's ponds.
#' @return Named numeric vector: `xmin`, `ymin`, `xmax`, `ymax`.
page_extent <- function(ponds) {
  bbox <- sf::st_bbox(ponds)
  x <- (bbox[["xmin"]] + bbox[["xmax"]]) / 2
  y <- (bbox[["ymin"]] + bbox[["ymax"]]) / 2
  side <- 1.5 *
    max(bbox[["xmax"]] - bbox[["xmin"]], bbox[["ymax"]] - bbox[["ymin"]])
  c(
    xmin = x - side / 2,
    ymin = y - side / 2,
    xmax = x + side / 2,
    ymax = y + side / 2
  )
}

#' Draw the map for one catalog page.
#'
#' A square around the page's ponds, padded by 25% of their larger extent
#' on each side, over the NAIP 2022 mosaic, with roads, perennial streams,
#' a numbered label per pond, a north arrow, and a locator inset of the
#' study area in the bottom right corner, and a scale bar below the map.
#' Labels sit on their pond and move only to avoid each other, with a line
#' back to the pond. Roads take one style per `road_group`.
#'
#' @param path Path for the JPEG.
#' @param ponds `sf` points of the page's ponds, in EPSG:26910, with
#'   `catalog_number`.
#' @param naip_vrt_file Path to the NAIP VRT mosaic (EPSG:26910).
#' @param flowlines `sf` lines in EPSG:26910.
#' @param roads `sf` lines in EPSG:26910, with `road_group`, highways last
#'   so they draw on top.
#' @param study_area `sf` polygon of the study area in EPSG:26910, for the
#'   inset.
#' @return `path`.
write_catalog_page_map <- function(
  path,
  ponds,
  naip_vrt_file,
  flowlines,
  roads,
  study_area
) {
  extent <- page_extent(ponds)
  side <- extent[["xmax"]] - extent[["xmin"]]
  # 750 px is 2.5 in at 300 dpi; GDAL reads the tiles' overviews to
  # resample the mosaic to that size.
  base <- tempfile(fileext = ".tif")
  sf::gdal_utils(
    "warp",
    naip_vrt_file,
    base,
    # Outside the downloaded tiles the mosaic is 0 (black); mark it as no
    # data so the map's light gray background shows there instead.
    options = c(
      "-te",
      extent,
      "-ts",
      750,
      750,
      "-r",
      "average",
      "-srcnodata",
      0,
      "-dstnodata",
      0
    )
  )
  area <- sf::st_as_sfc(sf::st_bbox(extent, crs = sf::st_crs(ponds)))
  labels <- dplyr::bind_cols(
    sf::st_drop_geometry(ponds),
    sf::st_coordinates(ponds)
  )
  map <- ggplot2::ggplot() +
    tidyterra::geom_spatraster_rgb(data = terra::rast(base), maxcell = Inf) +
    ggplot2::geom_sf(
      data = sf::st_crop(roads, area),
      ggplot2::aes(
        color = road_group,
        linewidth = road_group,
        linetype = road_group
      )
    ) +
    ggplot2::scale_color_manual(
      values = c(
        highway = "gray92",
        "major road" = "gray82",
        "local road" = "gray70",
        "farm track" = "gray70"
      ),
      guide = "none"
    ) +
    ggplot2::scale_linewidth_manual(
      values = c(
        highway = 0.7,
        "major road" = 0.45,
        "local road" = 0.25,
        "farm track" = 0.25
      ),
      guide = "none"
    ) +
    ggplot2::scale_linetype_manual(
      values = c(
        highway = "solid",
        "major road" = "solid",
        "local road" = "solid",
        "farm track" = "22"
      ),
      guide = "none"
    ) +
    ggplot2::geom_sf(
      data = sf::st_crop(sf::st_geometry(flowlines), area),
      color = "blue",
      linewidth = 0.3
    ) +
    # point.size = NA: labels start on their pond and avoid only each other.
    ggrepel::geom_label_repel(
      data = labels,
      ggplot2::aes(X, Y, label = catalog_number),
      size = 2,
      fontface = "bold",
      label.padding = ggplot2::unit(0.12, "lines"),
      point.size = NA,
      min.segment.length = 0,
      fill = "#FFD54F",
      segment.color = "black",
      seed = 1
    ) +
    ggspatial::annotation_north_arrow(
      location = "tr",
      height = ggplot2::unit(0.3, "in"),
      width = ggplot2::unit(0.2, "in"),
      style = ggspatial::north_arrow_minimal(
        line_col = "white",
        fill = "white",
        text_col = "white",
        text_size = 6
      )
    ) +
    # A negative pad and clip = "off" put the scale bar below the map.
    ggspatial::annotation_scale(
      location = "bl",
      pad_x = ggplot2::unit(0, "in"),
      pad_y = ggplot2::unit(-0.25, "in"),
      height = ggplot2::unit(0.05, "in"),
      text_cex = 0.5
    ) +
    ggplot2::coord_sf(
      crs = sf::st_crs(ponds),
      xlim = extent[c("xmin", "xmax")],
      ylim = extent[c("ymin", "ymax")],
      expand = FALSE,
      datum = NA,
      clip = "off"
    ) +
    ggplot2::theme_void() +
    ggplot2::theme(
      plot.margin = ggplot2::margin(0, 0, 0.4, 0, "in"),
      # Matches the overview cell tint in docs/pond_catalog.typ.
      plot.background = ggplot2::element_rect(fill = "#DCDCDC", color = NA),
      # Shows where the map has no imagery; a muted tan blends with the dry
      # grassland around it.
      panel.background = ggplot2::element_rect(fill = "#B5A27E", color = NA)
    )
  # Locator inset: the study area with this map's extent in red, a quarter
  # of the map's width, in the first free corner of lower right, lower left
  # and upper left (the north arrow takes upper right). A corner is free when
  # no pond lies within it or within a label's width of it; a label is about
  # 0.2 in on the 2.5 in map, so 0.1 of the map side. With no free corner,
  # take the corner with the fewest ponds.
  inset_side <- side / 4
  label_width <- 0.1 * side
  corners <- dplyr::tibble(
    xmin = c(
      extent[["xmax"]] - inset_side,
      extent[["xmin"]],
      extent[["xmin"]]
    ),
    ymin = c(extent[["ymin"]], extent[["ymin"]], extent[["ymax"]] - inset_side)
  )
  ponds_near <- purrr::map2_int(
    corners$xmin,
    corners$ymin,
    \(xmin, ymin) {
      sum(
        dplyr::between(
          labels$X,
          xmin - label_width,
          xmin + inset_side + label_width
        ) &
          dplyr::between(
            labels$Y,
            ymin - label_width,
            ymin + inset_side + label_width
          )
      )
    }
  )
  # which.min() takes the first corner with the fewest ponds.
  corner <- corners[which.min(ponds_near), ]
  inset <- ggplot2::ggplot() +
    ggplot2::geom_sf(
      data = study_area,
      fill = "gray90",
      color = "gray40",
      linewidth = 0.2
    ) +
    ggplot2::geom_sf(data = area, fill = NA, color = "red", linewidth = 0.5) +
    ggplot2::coord_sf(crs = sf::st_crs(ponds), datum = NA, expand = FALSE) +
    ggplot2::theme_void() +
    ggplot2::theme(
      plot.background = ggplot2::element_rect(fill = "white", color = "black")
    )
  map <- map +
    ggplot2::annotation_custom(
      ggplot2::ggplotGrob(inset),
      xmin = corner$xmin,
      xmax = corner$xmin + inset_side,
      ymin = corner$ymin,
      ymax = corner$ymin + inset_side
    )
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  # 2.5 in wide, the card width; 0.4 in below the map for the scale bar.
  ggplot2::ggsave(path, map, width = 2.5, height = 2.9, dpi = 300)
  path
}

#' Color the catalog pages so that nearby pages differ.
#'
#' Going north to south, each page takes the next color in hue order after
#' the previous page's, skipping colors a nearby page already has and the
#' previous page's hue, so the pages use the whole palette and consecutive
#' pages always change hue. Two pages are nearby when any of their ponds lie
#' within 2 km of each other, about 0.25 in on the overview map.
#'
#' @param ponds `sf` points of the catalog ponds, in EPSG:26910, with `page`.
#' @param palette ColorBrewer Paired colors: each hue as a light then a dark
#'   color, so positions 2k - 1 and 2k share a hue.
#' @return Data frame with `page`, `color` and `text_color` (white on the
#'   dark colors, black on the light ones).
color_pages <- function(ponds, palette) {
  distances <- sf::st_distance(ponds)
  distances <- matrix(as.numeric(distances), nrow = nrow(ponds))
  hue <- ceiling(seq_along(palette) / 2)
  # The light colors, then the dark ones, so each step changes hue.
  hue_order <- c(
    seq(1, length(palette), by = 2),
    seq(2, length(palette), by = 2)
  )
  pages <- sort(unique(ponds$page))
  colors <- integer(length(pages))
  # Position in hue_order of the previous page's color.
  previous <- 0L
  for (i in seq_along(pages)) {
    this_page <- ponds$page == pages[[i]]
    nearby <- purrr::map_lgl(
      pages[seq_len(i - 1)],
      \(other) min(distances[this_page, ponds$page == other]) <= 2000
    )
    # hue_order positions, starting after the previous page's color.
    steps <- (previous + seq_along(hue_order) - 1L) %% length(hue_order) + 1L
    candidates <- hue_order[steps]
    previous_hue <- if (i > 1) hue[[colors[[i - 1]]]] else 0
    free <- candidates[
      !candidates %in% colors[seq_len(i - 1)][nearby] &
        hue[candidates] != previous_hue
    ]
    stopifnot("more nearby pages than palette colors" = length(free) > 0)
    colors[[i]] <- free[[1]]
    previous <- match(colors[[i]], hue_order)
  }
  dplyr::tibble(
    page = pages,
    color = palette[colors],
    text_color = dplyr::if_else(colors %% 2 == 0, "white", "black")
  )
}

#' Draw one panel of the overview map of the catalog pages.
#'
#' The study area in the page maps' inset style, with roads other than farm
#' tracks, a labeled black square per town inside the map, a dot per pond in
#' its page's color and the PDF page number at the center of each page's
#' ponds. Labels move only to avoid each other.
#'
#' @param path Path for the JPEG.
#' @param ponds `sf` points of the panel's ponds, in EPSG:26910, with `page`
#'   and `color`.
#' @param roads `sf` lines in EPSG:26910 with `road_group`, clipped to the
#'   study area.
#' @param study_area `sf` polygon of the study area in EPSG:26910.
#' @param towns `sf` points in EPSG:26910, with `name`.
#' @param first_page PDF page number of catalog page 1.
#' @param width,height Largest size of the panel, in inches; the panel keeps
#'   the map's shape inside it.
#' @return `path`.
write_catalog_index_panel <- function(
  path,
  ponds,
  roads,
  study_area,
  towns,
  first_page,
  width,
  height
) {
  # The panel's ponds, padded by 10% of their larger extent on each side.
  bbox <- sf::st_bbox(ponds)
  pad <- 0.1 *
    max(bbox[["xmax"]] - bbox[["xmin"]], bbox[["ymax"]] - bbox[["ymin"]])
  xlim <- c(bbox[["xmin"]] - pad, bbox[["xmax"]] + pad)
  ylim <- c(bbox[["ymin"]] - pad, bbox[["ymax"]] + pad)
  # Only the towns inside the map, so ggrepel doesn't pull an outside town's
  # label onto its edge.
  town_points <- dplyr::bind_cols(
    sf::st_drop_geometry(towns),
    sf::st_coordinates(towns)
  ) |>
    dplyr::filter(
      dplyr::between(X, xlim[[1]], xlim[[2]]),
      dplyr::between(Y, ylim[[1]], ylim[[2]])
    )
  dots <- dplyr::bind_cols(
    sf::st_drop_geometry(ponds),
    sf::st_coordinates(ponds)
  )
  labels <- dots |>
    dplyr::summarise(
      X = mean(X),
      Y = mean(Y),
      .by = c(page, color, text_color)
    ) |>
    dplyr::mutate(pdf_page = page + first_page - 1)
  map <- ggplot2::ggplot() +
    ggplot2::geom_sf(
      data = study_area,
      fill = "gray90",
      color = "gray40",
      linewidth = 0.3
    ) +
    ggplot2::geom_sf(
      data = roads,
      ggplot2::aes(color = road_group, linewidth = road_group)
    ) +
    ggplot2::scale_color_manual(
      values = c(
        highway = "gray25",
        "major road" = "gray45",
        "local road" = "gray70"
      ),
      guide = "none"
    ) +
    ggplot2::scale_linewidth_manual(
      values = c(highway = 0.6, "major road" = 0.35, "local road" = 0.1),
      guide = "none"
    ) +
    ggplot2::geom_point(
      data = town_points,
      ggplot2::aes(X, Y),
      shape = 15,
      size = 2.5
    ) +
    ggrepel::geom_text_repel(
      data = town_points,
      ggplot2::aes(X, Y, label = name),
      size = 4,
      fontface = "bold",
      bg.color = "white",
      bg.r = 0.15,
      point.size = 2.5,
      seed = 1
    ) +
    ggplot2::geom_point(
      data = dots,
      ggplot2::aes(X, Y),
      fill = dots$color,
      color = "black",
      shape = 21,
      size = 1.6,
      stroke = 0.5
    ) +
    ggrepel::geom_label_repel(
      data = labels,
      ggplot2::aes(X, Y, label = pdf_page),
      fill = labels$color,
      color = labels$text_color,
      size = 3,
      fontface = "bold",
      label.padding = ggplot2::unit(0.15, "lines"),
      point.size = NA,
      min.segment.length = 0,
      seed = 1
    ) +
    ggspatial::annotation_north_arrow(
      location = "tr",
      height = ggplot2::unit(0.4, "in"),
      width = ggplot2::unit(0.3, "in"),
      style = ggspatial::north_arrow_minimal(text_size = 8)
    ) +
    ggspatial::annotation_scale(location = "bl", text_cex = 0.7) +
    ggplot2::coord_sf(
      crs = sf::st_crs(ponds),
      xlim = xlim,
      ylim = ylim,
      expand = FALSE,
      datum = NA
    ) +
    ggplot2::theme_void()
  # Fit the map's shape inside width by height.
  shape <- diff(ylim) / diff(xlim)
  panel_width <- min(width, height / shape)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  ggplot2::ggsave(
    path,
    map,
    width = panel_width,
    height = panel_width * shape,
    dpi = 300
  )
  path
}

#' Draw the overview maps of the catalog pages, one per county.
#'
#' Each page goes on the map of the county that holds most of its ponds, so
#' each map shows its part of the coast at a larger scale. Each map fills a
#' page of its own.
#'
#' @param dir Directory for the map JPEGs.
#' @param ponds `sf` points of the catalog ponds, in EPSG:26910, with `page`.
#' @param roads `sf` lines in EPSG:26910, with `road_group`.
#' @param study_area `sf` polygon of the study area in EPSG:26910.
#' @param counties `sf` polygons of San Mateo and Santa Cruz counties, with
#'   `NAME`.
#' @param towns `sf` points in EPSG:26910, with `name`.
#' @param first_page PDF page number of catalog page 1.
#' @return Paths of `<dir>/index_san_mateo.jpg` and
#'   `<dir>/index_santa_cruz.jpg`.
write_catalog_index_maps <- function(
  dir,
  ponds,
  roads,
  study_area,
  counties,
  towns,
  first_page
) {
  # ColorBrewer Paired, first 10 colors: five light/dark hue pairs, without
  # the light yellow, which vanishes on the gray map. https://colorbrewer2.org
  palette <- scales::pal_brewer(palette = "Paired")(10)
  counties <- sf::st_transform(counties, sf::st_crs(ponds))
  ponds <- ponds |>
    # Nearest county, so a pond on the shoreline still gets one.
    dplyr::mutate(
      county = counties$NAME[sf::st_nearest_feature(ponds, counties)]
    ) |>
    dplyr::add_count(page, county) |>
    dplyr::mutate(panel_county = county[which.max(n)], .by = page) |>
    dplyr::left_join(color_pages(ponds, palette), by = "page")
  study_roads <- roads |>
    dplyr::filter(road_group != "farm track") |>
    sf::st_intersection(sf::st_geometry(study_area))
  # Under the heading and note, a page has 7.5 by about 8.5 in
  # (docs/pond_catalog.typ).
  c(
    write_catalog_index_panel(
      file.path(dir, "index_san_mateo.jpg"),
      dplyr::filter(ponds, panel_county == "San Mateo"),
      study_roads,
      study_area,
      towns,
      first_page,
      width = 7.5,
      height = 8.5
    ),
    write_catalog_index_panel(
      file.path(dir, "index_santa_cruz.jpg"),
      dplyr::filter(ponds, panel_county == "Santa Cruz"),
      study_roads,
      study_area,
      towns,
      first_page,
      width = 7.5,
      height = 8.5
    )
  )
}

#' Write the data and images for the catalog PDF.
#'
#' The card CSV and images, a map for each page, and the overview maps,
#' which docs/pond_catalog.typ lays out ([compile_typst()]).
#'
#' @param catalog_files Paths from [write_pond_catalog()].
#' @param review_files Paths from [write_review_files()].
#' @param naip_vrt_file Path to the NAIP VRT mosaic.
#' @param flowlines_file Path to the NHD flowlines GeoPackage
#'   ([download_nhd_flowlines()]); the maps draw perennial streams only.
#' @param roads_file Path to the Overture roads GeoPackage
#'   ([download_overture_roads()]); the maps draw the classes in
#'   `road_groups`.
#' @param coastal_file Path to the study area GeoPackage
#'   ([build_coastal_zone()]), for the locator inset and overview map.
#' @param counties_file Path to the county borders GeoPackage
#'   ([download_county_borders()]), to split the overview maps by county.
#' @param study_area_file Path to config/study_area.yml, for the Half Moon
#'   Bay and Santa Cruz points (NAD83, EPSG:4269) on the overview maps.
#' @return Paths of the card CSV and images, the page maps and the overview
#'   maps.
write_catalog_pdf_files <- function(
  catalog_files,
  review_files,
  naip_vrt_file,
  flowlines_file,
  roads_file,
  coastal_file,
  counties_file,
  study_area_file
) {
  dir <- "data/derived/catalog_pdf"
  catalog_file <- stringr::str_subset(catalog_files, "\\.gpkg$")
  card_files <- write_catalog_cards(dir, catalog_file, review_files)
  cards <- readr::read_csv(card_files[[1]], show_col_types = FALSE)
  points <- sf::st_read(
    catalog_file,
    layer = "farm_pond_catalog_points",
    quiet = TRUE
  ) |>
    dplyr::inner_join(
      dplyr::select(cards, pond_id, page),
      by = "pond_id"
    )
  # NHD FCode 46006: stream/river, perennial.
  flowlines <- sf::st_read(flowlines_file, quiet = TRUE) |>
    dplyr::filter(fcode == 46006) |>
    sf::st_transform(sf::st_crs(points))
  roads <- sf::st_read(roads_file, quiet = TRUE) |>
    dplyr::inner_join(road_groups, by = "class") |>
    sf::st_transform(sf::st_crs(points)) |>
    dplyr::arrange(factor(
      road_group,
      levels = c("farm track", "local road", "major road", "highway")
    )) |>
    # Each line keeps its group when cropped.
    sf::st_set_agr("constant")
  study_area <- sf::st_read(coastal_file, quiet = TRUE) |>
    sf::st_transform(sf::st_crs(points))
  maps <- purrr::map_chr(
    unique(points$page),
    \(page_number) {
      write_catalog_page_map(
        file.path(dir, "maps", paste0("page_", page_number, ".jpg")),
        dplyr::filter(points, page == page_number),
        naip_vrt_file,
        flowlines,
        roads,
        study_area
      )
    }
  )
  logger::log_info("Wrote {length(maps)} page maps to {dir}/maps")
  config <- yaml::read_yaml(study_area_file)
  towns <- sf::st_sf(
    name = c("Half Moon Bay", "Santa Cruz"),
    geometry = sf::st_sfc(
      sf::st_point(c(config$half_moon_bay$lng, config$half_moon_bay$lat)),
      sf::st_point(c(config$santa_cruz$lng, config$santa_cruz$lat)),
      crs = 4269
    )
  ) |>
    sf::st_transform(sf::st_crs(points))
  # The front matter and the two overview maps are PDF pages 1 to 3.
  index_maps <- write_catalog_index_maps(
    file.path(dir, "maps"),
    points,
    roads,
    study_area,
    sf::st_read(counties_file, quiet = TRUE),
    towns,
    first_page = 4
  )
  c(card_files, maps, index_maps)
}
