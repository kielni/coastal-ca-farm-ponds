# Load shared values from config/*.yml and convert them to R types.
# The YAML files hold the values and their sources; edit them there.

study_area <- yaml::read_yaml("config/study_area.yml")

#' Study area bounding box as an `sf` bbox.
study_bbox <- with(
  study_area$study_bbox,
  sf::st_bbox(c(xmin = xmin, ymin = ymin, xmax = xmax, ymax = ymax), crs = crs)
)
