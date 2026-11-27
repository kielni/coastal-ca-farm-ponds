"""
National Hydrography Dataset (NHD) flowlines, clipped to the coastal zone.

For review of which ponds lie on or next to a mapped stream (R/nhd.R,
`write_stream_distance`).

Raw data downloaded by the R pipeline (R/nhd.R, `download_nhd_flowlines`)
from the USGS NHD map service, layer 6 (Flowline - Large Scale, 1:24,000),
queried by the study area bounding box in config/study_area.yml. The R step
adds `stream_type`, a description of the FCode.
https://hydro.nationalmap.gov/arcgis/rest/services/nhd/MapServer/6
"""

import logging

import geopandas as gpd
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    Rule,
    RuleRenderer,
    SimpleLine,
    Symbol,
)

from ..palette import (
    NHD_ARTIFICIAL_PATH,
    NHD_CANAL_DITCH,
    NHD_COASTLINE,
    NHD_CONNECTOR,
    NHD_EPHEMERAL,
    NHD_INTERMITTENT,
    NHD_PERENNIAL,
    NHD_PIPELINE,
)
from ..util import CRS, clip_study_area
from .coastal_watersheds import coastal_watersheds

log = logging.getLogger(__name__)


# (rule key, stream_type value, line color, line width in mm); the values
# R/nhd.R writes.
_CLASSES = [
    ("perennial", "Stream, perennial", NHD_PERENNIAL, 0.6),
    ("intermittent", "Stream, intermittent", NHD_INTERMITTENT, 0.4),
    ("ephemeral", "Stream, ephemeral", NHD_EPHEMERAL, 0.3),
    ("canal_ditch", "Canal or ditch", NHD_CANAL_DITCH, 0.4),
    ("artificial_path", "Artificial path", NHD_ARTIFICIAL_PATH, 0.4),
    ("connector", "Connector", NHD_CONNECTOR, 0.3),
    ("pipeline", "Pipeline", NHD_PIPELINE, 0.3),
    ("coastline", "Coastline", NHD_COASTLINE, 0.3),
]


def build_nhd_flowlines(layer: BoundLayer) -> None:
    """Clip NHD flowlines to the coastal zone (study area)."""
    (coastal_layer,) = layer.inputs
    gdf = gpd.read_file(layer.raw_path).to_crs(CRS)
    clipped = clip_study_area(gdf, coastal_layer.path)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    clipped.to_file(layer.path, driver="GPKG")
    log.info(
        f"nhd_flowlines: kept {len(clipped)} of {len(gdf)} flowlines after "
        "clipping to the coastal zone"
    )


_rules = [
    Rule(
        key=f"stream_type_{key}",
        label=value,
        filter=f"\"stream_type\" = '{value}'",
        symbol_index=i,
    )
    for i, (key, value, _, _) in enumerate(_CLASSES)
]

_symbols = [
    Symbol(
        type="line",
        layers=[SimpleLine(line_color=color, line_width=width)],
    )
    for _, _, color, width in _CLASSES
]

nhd_flowlines = Layer(
    id="nhd_flowlines",
    name="Flowlines (NHD)",
    type="vector",
    inputs=[coastal_watersheds],
    raw_file="data/raw/nhd_flowlines.gpkg",
    source_description="Stream, canal, pipeline and artificial path lines by stream type",
    source_origin="USGS National Hydrography Dataset map service",
    datasource="data/derived/nhd_flowlines.gpkg",
    crs=CRS,
    geometry_type="LineString",
    renderer=RuleRenderer(rules_key="stream_type", rules=_rules, symbols=_symbols),
    action=PythonAction(fn=build_nhd_flowlines),
)
