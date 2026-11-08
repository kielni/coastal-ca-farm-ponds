"""
North and south study area limits, drawn only inside the counties.

Takes the north and south edges of the study area box (Half Moon Bay + 1000 m,
Santa Cruz - 3000 m) and clips them to the county polygons, so the lines run
from the coast to the county border instead of across the whole map. Display
only; other layers clip to the coastal zone polygon.
"""

import geopandas as gpd
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    SimpleLine,
    SingleSymbol,
    Symbol,
)
from shapely.geometry import LineString

from ..palette import STUDY_AREA_LINE
from ..util import CRS
from .counties import counties
from .study_area_box import study_area_box


def build_study_area_limits(layer: BoundLayer) -> None:
    """Clip the box's north and south edges to the counties."""
    box_layer, counties_layer = layer.inputs
    minx, miny, maxx, maxy = gpd.read_file(box_layer.path).to_crs(CRS).total_bounds
    edges = gpd.GeoDataFrame(
        {"name": ["north", "south"]},
        geometry=[
            LineString([(minx, maxy), (maxx, maxy)]),
            LineString([(minx, miny), (maxx, miny)]),
        ],
        crs=CRS,
    )
    mask = gpd.read_file(counties_layer.path).to_crs(CRS)
    clipped = gpd.clip(edges, mask, keep_geom_type=True)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    clipped.to_file(layer.path, driver="GPKG")


study_area_limits = Layer(
    id="study_area_limits",
    name="Study area limits",
    type="vector",
    inputs=[study_area_box, counties],
    datasource="data/derived/study_area_limits.gpkg",
    crs=CRS,
    geometry_type="LineString",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="line",
            layers=[SimpleLine(line_color=STUDY_AREA_LINE, line_width=0.6)],
        )
    ),
    action=PythonAction(fn=build_study_area_limits),
)
