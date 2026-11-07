# Values shared by download and analysis steps.

#' Study area bounding box: Half Moon Bay to Santa Cruz, inland past the
#' Coast Range crest. Drawn in ArcGIS Pro as a WGS 1984 rectangle; generous,
#' since the study area step trims to watersheds and farmland.
study_bbox <- sf::st_bbox(
  c(xmin = -122.519531, ymin = 36.940888, xmax = -121.986694, ymax = 37.464827),
  crs = 4326
)
