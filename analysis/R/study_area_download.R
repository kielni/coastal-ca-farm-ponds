# Download datasets used to create study area polygons:
#   - county borders from US Census (via tigris)
#   - watersheds from Watershed Boundary Dataset
#   - farm and grazing land use areas from Farmland Mapping and Monitoring

library(sf)

#' Download San Mateo and Santa Cruz county boundaries
#'
#' Source: US Census cartographic boundary file cb_2023_us_county_500k,
#' clipped to the shoreline.
#' https://www.census.gov/geographies/mapping-files/time-series/geo/cartographic-boundary.html
#'
#' @param out Path for the output GeoPackage.
#' @return `out`, invisibly. Writes sf polygons for San Mateo and Santa Cruz
#'   counties in NAD83 (EPSG:4269).
counties <- function(out) {
  ca <- tigris::counties(state = "CA", cb = TRUE, year = 2023)
  ca <- ca[ca$NAME %in% c("San Mateo", "Santa Cruz"), ]
  st_write(ca, out, delete_dsn = TRUE, quiet = TRUE)
  invisible(out)
}

#' Download Watershed Boundary Dataset HU12 polygons for the study area
#'
#' Source: USGS WBD map service, layer 6 (12-digit HU), queried by bounding
#' box. The service serves the current WBD.
#' https://hydro.nationalmap.gov/arcgis/rest/services/wbd/MapServer
#'
#' @param out Path for the output GeoPackage.
#' @return `out`, invisibly.
watersheds <- function(out) {
  # TODO: create bounding box to include Half Moon Bay to Santa Cruz
  # Create a feature class. In Catalog, right-click your project geodatabase and
  #  choose New → Feature Class. Make it a polygon with coordinate system WGS 1984 (EPSG:4326).
  # Draw the box. On the Edit tab, open Create, choose the new layer, pick the Rectangle 
  #  tool, and drag across the study area. Then click Save on the Edit tab.
  # Read its extent. Right-click the layer and choose Properties → Source → Extent. 
  #   Because the layer is in WGS 1984, it lists Top, Bottom, Left and Right in degrees.
  # ?geometry=<Left>,<Bottom>,<Right>,<Top>
  url <- paste0(
    "https://hydro.nationalmap.gov/arcgis/rest/services/wbd/MapServer/6/query",
    "?geometry=-122.55,36.95,-121.95,37.5",
    "&geometryType=esriGeometryEnvelope&inSR=4326",
    "&spatialRel=esriSpatialRelIntersects",
    "&outFields=*&outSR=4326&f=geojson"
  )
  st_write(st_read(url, quiet = TRUE), out, delete_dsn = TRUE, quiet = TRUE)
  invisible(out)
}

farmland <- function(out) { 

}

main <- function(args) {
  dataset <- args[[1]]
  out <- args[[2]]
  switch(dataset,
    counties = counties(out),
    watersheds = watersheds(out),
    farmland = farmland(out),
    stop(paste("unknown dataset:", dataset))
  )
}

if (sys.nframe() == 0) {
  main(commandArgs(trailingOnly = TRUE))
}