# Colors and theme shared by all charts.

# Data colors come from the ColorBrewer Dark2 palette (scale_*_brewer), one
# color per series in the same order in every chart:
# https://colorbrewer2.org
brewer_palette <- "Dark2"

# Metric charts color ponds by source: a dark ColorBrewer blue for NWI,
# and a dark ColorBrewer gray for OmniWaterMask (OWM).
# https://colorbrewer2.org
source_colors <- c(
  "NWI" = "#08519C", # Blues, 9-class, 8th
  "OWM" = "#636363" # Greys, 9-class, 7th
)
# Pond candidates by which sources map them: the same blue for ponds both
# sources map, the same gray for OWM only, and a mid blue from the same
# Blues palette for ponds only NWI maps.
candidate_colors <- c(
  "both" = "#08519C", # Blues, 9-class, 8th
  "OWM only" = "#636363", # Greys, 9-class, 7th
  "NWI only" = "#4292C6" # Blues, 9-class, 6th
)

# Non-data colors.
colors <- list(
  muted = "#52514e", # frames, captions, labels and reference lines
  surface = "#fcfcfb"
)

#' Theme shared by all charts
chart_theme <- function() {
  ggplot2::theme_minimal(base_size = 10) +
    ggplot2::theme(
      plot.background = ggplot2::element_rect(
        fill = colors$surface,
        color = NA
      ),
      # Centered over the whole chart, not only the panel.
      plot.title.position = "plot",
      plot.title = ggplot2::element_text(
        face = "bold",
        size = ggplot2::rel(1.4),
        hjust = 0.5
      ),
      axis.line = ggplot2::element_line(color = colors$muted, linewidth = 0.4),
      panel.grid.minor = ggplot2::element_blank(),
      plot.caption = ggplot2::element_text(hjust = 0, color = colors$muted)
    )
}

#' Label for a reference line, placed at the panel's edge
#'
#' A vertical line's label sits just right of the line, inside the panel's
#' top edge; a horizontal line's label sits just above the line, inside the
#' panel's right edge.
#'
#' @param position Position of the line, in data units.
#' @param label Text to show.
#' @param aesthetic "x" for a vertical line, "y" for a horizontal one.
#' @return A ggplot2 annotation layer.
line_label <- function(position, label, aesthetic = "x") {
  if (aesthetic == "x") {
    ggplot2::annotate(
      "text",
      x = position,
      y = Inf,
      label = label,
      hjust = -0.05,
      vjust = 1.5,
      size = 3,
      color = colors$muted
    )
  } else {
    ggplot2::annotate(
      "text",
      x = Inf,
      y = position,
      label = label,
      hjust = 1.05,
      vjust = -0.5,
      size = 3,
      color = colors$muted
    )
  }
}

#' Format dates as M/D/YYYY for display, without leading zeros.
#'
#' @param dates Dates, or character dates as "YYYY-MM-DD".
#' @return Character vector, for example "3/24/2026".
format_display_date <- function(dates) {
  parts <- as.POSIXlt(dates)
  sprintf("%d/%d/%d", parts$mon + 1, parts$mday, parts$year + 1900)
}
