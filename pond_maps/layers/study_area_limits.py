"""
North and south study area limits, drawn only inside the coastal zone.

Takes the north and south edges of the study area box (Half Moon Bay + 1000 m,
Santa Cruz - 3000 m) and clips them to the coastal zone (study area), so the
lines run from the coast to the Coast Range crest instead of across the whole
map. Display only; other layers clip to the coastal zone polygon.
"""

import logging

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
from .coastal_watersheds import coastal_watersheds
from .study_area_box import study_area_box

log = logging.getLogger(__name__)


def build_study_area_limits(layer: BoundLayer) -> None:
    """Clip the box's north and south edges to the coastal zone."""
    box_layer, coastal_layer = layer.inputs
    minx, miny, maxx, maxy = gpd.read_file(box_layer.path).to_crs(CRS).total_bounds
    edges = gpd.GeoDataFrame(
        {"name": ["north", "south"]},
        geometry=[
            LineString([(minx, maxy), (maxx, maxy)]),
            LineString([(minx, miny), (maxx, miny)]),
        ],
        crs=CRS,
    )
    mask = gpd.read_file(coastal_layer.path).to_crs(CRS)
    clipped = gpd.clip(edges, mask, keep_geom_type=True)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    clipped.to_file(layer.path, driver="GPKG")
    log.info(
        f"study_area_limits: kept {len(clipped)} of {len(edges)} north/south "
        "edges inside the coastal zone"
    )


study_area_limits = Layer(
    id="study_area_limits",
    name="Study area limits",
    type="vector",
    inputs=[study_area_box, coastal_watersheds],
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
