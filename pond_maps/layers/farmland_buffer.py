"""
FMMP farm, grazing and water land buffered by 100 m.

Buffers each polygon from layers/farmland.py (farmland, grazing and water
classes) by 100 m in the project CRS (meters), then merges overlapping
buffers into one polygon per connected area. Merging drops the FMMP
attributes; the output has geometry only.
"""

import logging

import geopandas as gpd
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    SimpleFill,
    SingleSymbol,
    Symbol,
)

from ..palette import FARMLAND_EDGE, TRANSPARENT
from ..util import CRS
from .farmland import farmland

log = logging.getLogger(__name__)


def build_farmland_buffer(layer: BoundLayer) -> None:
    """Buffer FMMP farmland, grazing and water polygons by 100 m and merge
    overlapping buffers.
    """
    (farmland_layer,) = layer.inputs
    farm = gpd.read_file(farmland_layer.path).to_crs(CRS)
    merged = gpd.GeoDataFrame(geometry=[farm.buffer(100).union_all()], crs=CRS).explode(
        index_parts=False
    )
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    merged.to_file(layer.path, driver="GPKG")
    log.info(
        f"farmland_buffer: buffered {len(farm)} FMMP polygons by 100 m and "
        f"merged them into {len(merged)} polygons"
    )


farmland_buffer = Layer(
    id="fmmp_farmland_buffer",
    name="Farm and Grazing Land, 100 m Buffer",
    type="vector",
    inputs=[farmland],
    datasource="data/derived/farmland_buffer.gpkg",
    crs=CRS,
    visible=False,
    geometry_type="Polygon",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="fill",
            layers=[
                SimpleFill(
                    color=TRANSPARENT,
                    outline_color=FARMLAND_EDGE,
                    outline_width=0.3,
                )
            ],
        )
    ),
    action=PythonAction(fn=build_farmland_buffer),
)
