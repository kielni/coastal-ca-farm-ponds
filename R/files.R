# Save target values to files. Each function returns the path, so a
# `format = "file"` target can track the file.

#' Write an `sf` object to a GeoPackage
#'
#' @param x `sf` object.
#' @param path Path for the GeoPackage.
#' @return `path`.
write_gpkg <- function(x, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  sf::st_write(x, path, delete_dsn = TRUE, quiet = TRUE)
  logger::log_info("Wrote {path}")
  path
}

#' Write a data frame to a CSV file, without row names
#'
#' @param x Data frame.
#' @param path Path for the CSV file.
#' @return `path`.
write_csv <- function(x, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  write.csv(x, path, row.names = FALSE)
  logger::log_info("Wrote {path}")
  path
}

#' Save a ggplot as a PNG at 200 dpi
#'
#' @param plot A ggplot.
#' @param path Path for the PNG.
#' @param width,height Size in inches.
#' @return `path`.
save_plot <- function(plot, path, width, height) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  ggplot2::ggsave(path, plot, width = width, height = height, dpi = 200)
  logger::log_info("Wrote {path}")
  path
}
