"""
Study area box: Half Moon Bay to Santa Cruz, across the full width of the two
counties.

- north: Half Moon Bay city point (cities layer) + 1000 m
- south: Santa Cruz city point (cities layer) - 3000 m, so the box includes
  the coast southwest of the city (Westside, Lighthouse Point), which curves
  south of the city point
- west and east: San Mateo and Santa Cruz county extent (counties layer)
  + 1000 m

Built in the project CRS (meters), so the north and south edges follow UTM
grid lines rather than lines of latitude.
"""

import logging
from typing import cast

import geopandas as gpd
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    SimpleFill,
    SingleSymbol,
    Symbol,
)
from shapely.geometry import Point, box

from ..palette import STUDY_AREA_LINE, TRANSPARENT
from ..util import CRS
from .cities import CITY_NAMES, cities
from .counties import counties

log = logging.getLogger(__name__)


def build_study_area_box(layer: BoundLayer) -> None:
    """Write a box between the city points across the counties."""
    cities_layer, counties_layer = layer.inputs
    points = gpd.read_file(cities_layer.path).to_crs(CRS).set_index("name")
    north = cast(Point, points.geometry.loc[CITY_NAMES["half_moon_bay"]]).y + 1000
    # 3000 m reaches the coast southwest of Santa Cruz (Lighthouse Point).
    south = cast(Point, points.geometry.loc[CITY_NAMES["santa_cruz"]]).y - 3000
    minx, _, maxx, _ = gpd.read_file(counties_layer.path).to_crs(CRS).total_bounds
    geometry = box(minx - 1000, south, maxx + 1000, north)
    gdf = gpd.GeoDataFrame({"name": ["study area box"]}, geometry=[geometry], crs=CRS)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    gdf.to_file(layer.path, driver="GPKG")
    log.info(f"study_area_box: wrote {len(gdf)} study area box")


study_area_box = Layer(
    id="study_area_box",
    name="Study area box",
    type="vector",
    inputs=[cities, counties],
    datasource="data/derived/study_area_box.gpkg",
    crs=CRS,
    # Clip mask only; study_area_limits draws the north and south edges.
    visible=False,
    geometry_type="Polygon",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="fill",
            layers=[
                SimpleFill(
                    color=TRANSPARENT,
                    outline_color=STUDY_AREA_LINE,
                    outline_style="dash",
                    outline_width=0.6,
                )
            ],
        )
    ),
    action=PythonAction(fn=build_study_area_box),
)
