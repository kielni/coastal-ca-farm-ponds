# Shiny app to rate the review candidates as pond, not pond or unclear.
# Run with `make review`; the review_files target writes the candidates and
# images.

# Review candidates and images, from the review_files target
review_dir <- "data/derived/review"
# One row per rating: pond_id, rating, time; the latest rating of a pond wins
ratings_path <- "data/pond_ratings.csv"

#' Run the review app.
#'
#' Read the review candidates and the ratings, drop rated ponds and shuffle
#' the rest. Each rating is appended to `ratings_path` at once. Keys P, N,
#' U and Enter rate pond, not pond, unclear and go to the next pond
#' (app/review.js).
#'
#' @param min_area Minimum pond area, in square meters (m²); the area bar's
#'   low end.
#' @return Called for its side effect: runs the app until stopped.
run_review_app <- function(min_area) {
  ponds <- sf::st_read(
    file.path(review_dir, "review_ponds.gpkg"),
    quiet = TRUE
  ) |>
    sf::st_drop_geometry()
  rated <- ponds$pond_id %in% read_ratings()$pond_id
  # Shuffle, so the group order doesn't bias ratings.
  queue <- dplyr::slice_sample(ponds[!rated, ], prop = 1)
  # Share and elongation bars span the review candidates, since rejected
  # candidates fall outside the thresholds.
  bars <- dplyr::tribble(
    ~column               , ~label                    , ~low                           , ~high                 , ~pond_end , ~log_scale , ~tick , ~accuracy ,
    "area_m2"             , "Area (m²)"               , min_area                       , max(ponds$area_m2)    , "none"    , TRUE       , NA    , 1         ,
    "mean_ndwi"           , "Mean NDWI"               ,                             -1 ,                     1 , "high"    , FALSE      ,     0 , 0.01      ,
    "share_after_opening" , "Share after 5 m opening" , min(ponds$share_after_opening) ,                     1 , "high"    , FALSE      , NA    , 0.01      ,
    "elongation"          , "Elongation"              ,                              1 , max(ponds$elongation) , "low"     , FALSE      , NA    , 0.1
  )
  shiny::addResourcePath("review", review_dir)
  app <- shiny::shinyApp(
    ui = shiny::fluidPage(
      shiny::includeCSS("app/review.css"),
      shiny::includeScript("app/review.js"),
      shiny::uiOutput("pond_page"),
      shiny::div(
        class = "buttons",
        shiny::span(
          class = "ratings",
          shiny::actionButton("pond", "Pond", class = "rate-pond"),
          shiny::actionButton("not_pond", "Not pond", class = "rate-not-pond"),
          shiny::actionButton("unclear", "Unclear", class = "rate-unclear")
        ),
        shiny::actionButton("next_pond", "Next")
      ),
      shiny::p(shiny::textOutput("progress"))
    ),
    server = \(input, output, session) {
      review_server(input, output, queue, bars, sum(rated), nrow(ponds))
    }
  )
  shiny::runApp(app, launch.browser = TRUE)
}

#' Serve the review app.
#'
#' @param input,output Shiny server arguments.
#' @param queue Unrated review candidates, in review order.
#' @param bars One row per number bar (see [number_bar()]).
#' @param rated Number of review candidates already rated.
#' @param total Number of review candidates.
#' @return Nothing; registers outputs and observers.
review_server <- function(input, output, queue, bars, rated, total) {
  state <- shiny::reactiveValues(i = 1, rated = rated, last = NULL)
  output$pond_page <- shiny::renderUI(
    review_page(queue, state$i, bars, state$last)
  )
  output$progress <- shiny::renderText(
    paste(state$rated, "of", total, "rated")
  )
  shiny::observeEvent(input$pond, record_rating(state, queue, "pond"))
  shiny::observeEvent(input$not_pond, record_rating(state, queue, "not_pond"))
  shiny::observeEvent(input$unclear, record_rating(state, queue, "unclear"))
  shiny::observeEvent(input$next_pond, {
    state$i <- state$i + 1
  })
}

#' Read the ratings file, or no ratings if it doesn't exist yet.
#'
#' @return Data frame with `pond_id`, `rating` and `time`.
read_ratings <- function() {
  if (!file.exists(ratings_path)) {
    return(dplyr::tibble(pond_id = character(), rating = character()))
  }
  readr::read_csv(ratings_path, col_types = "ccc")
}

#' Append a rating for the current pond and move to the next one.
#'
#' @param state Shiny `reactiveValues` with `i`, `rated` and `last`.
#' @param queue Unrated review candidates, in review order.
#' @param rating "pond", "not_pond" or "unclear".
#' @return Nothing; updates `state` and `ratings_path`.
record_rating <- function(state, queue, rating) {
  if (state$i > nrow(queue)) {
    return(invisible())
  }
  pond <- queue[state$i, ]
  readr::write_csv(
    dplyr::tibble(
      pond_id = pond$pond_id,
      rating = rating,
      time = format(Sys.time(), "%Y-%m-%dT%H:%M:%S")
    ),
    ratings_path,
    append = file.exists(ratings_path)
  )
  # Show the source only after rating, so it doesn't sway the rating.
  state$last <- paste0(
    "Rated ",
    pond$pond_id,
    " ",
    rating,
    "; source: ",
    pond$sources
  )
  state$rated <- state$rated + 1
  state$i <- state$i + 1
}

#' Build the page for one pond: heading, number bars and images.
#'
#' @param queue Unrated review candidates, in review order.
#' @param i Position of the current pond in `queue`.
#' @param bars One row per number bar.
#' @param last Message about the last rating, or `NULL`.
#' @return A Shiny tag list.
review_page <- function(queue, i, bars, last) {
  if (i > nrow(queue)) {
    return(shiny::tagList(
      shiny::p(class = "last", last),
      shiny::h2("Done: no unrated ponds left")
    ))
  }
  pond <- queue[i, ]
  images <- c(
    "detail_rgb",
    "detail_false_color",
    "context_rgb",
    "context_false_color"
  )
  shiny::tagList(
    shiny::p(class = "last", last),
    shiny::h2(pond$pond_id),
    shiny::div(
      class = "bars",
      purrr::pmap(bars, \(column, ...) number_bar(pond[[column]], ...))
    ),
    shiny::div(
      class = "images",
      purrr::map(
        images,
        \(image) {
          shiny::img(
            src = file.path("review", pond$pond_id, paste0(image, ".png"))
          )
        }
      )
    )
  )
}

#' Build a labeled bar showing where a value falls in a range.
#'
#' @param value The pond's value.
#' @param label Name of the measure.
#' @param low,high Ends of the bar; values outside are pinned to the ends.
#' @param pond_end Which values mean pond: "high", "low" (drawn reversed,
#'   so the pond end is always on the right) or "none".
#' @param log_scale `TRUE` to place values on a log scale.
#' @param tick Value marked with a tick, or `NA` for none.
#' @param accuracy Rounding for the displayed numbers.
#' @return A Shiny tag.
number_bar <- function(
  value,
  label,
  low,
  high,
  pond_end,
  log_scale,
  tick,
  accuracy
) {
  scale <- if (log_scale) log10 else identity
  position <- (scale(c(value, tick)) - scale(low)) / (scale(high) - scale(low))
  position <- pmin(pmax(position, 0), 1)
  ends <- scales::number(c(low, high), accuracy = accuracy, big.mark = ",")
  # Every bar runs from less to more likely pond, left to right, so a
  # measure where low values mean pond is drawn high to low.
  if (pond_end == "low") {
    position <- 1 - position
    ends <- rev(ends)
  }
  direction <- if (pond_end == "none") {
    c("size only", "")
  } else {
    c("less likely pond", "more likely pond")
  }
  shiny::div(
    shiny::div(
      label,
      ": ",
      shiny::strong(scales::number(value, accuracy = accuracy, big.mark = ","))
    ),
    shiny::div(
      class = "track",
      if (!is.na(tick)) {
        shiny::div(
          class = "tick",
          style = sprintf("left: %.1f%%", 100 * position[[2]])
        )
      },
      shiny::div(
        class = "marker",
        style = sprintf("left: %.1f%%", 100 * position[[1]])
      )
    ),
    shiny::div(class = "ends", shiny::span(ends[[1]]), shiny::span(ends[[2]])),
    shiny::div(
      class = "ends direction",
      shiny::span(direction[[1]]),
      shiny::span(direction[[2]])
    )
  )
}
