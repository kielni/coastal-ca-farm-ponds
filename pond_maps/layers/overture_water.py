"""
Overture Maps water polygons, clipped to the coastal zone, which is the study
area (`util.clip_study_area`).

Keeps the subtypes and attributes from the download: `pond`, `reservoir`,
`lake` and `water` (the catch-all for OSM `natural=water` without a
`water=*` type). Overture's water data comes from OpenStreetMap;
(c) OpenStreetMap contributors, ODbL.

Raw data downloaded by the R pipeline (analysis/download/mapped_water.R,
`overture_water`) from Overture Maps release 2026-10-21.0, base theme, water
type, queried by the study area bounding box in config/study_area.yml.
https://docs.overturemaps.org/schema/reference/base/water/
"""

import logging

import geopandas as gpd
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    Rule,
    RuleRenderer,
    SimpleFill,
    Symbol,
)

from ..palette import (
    OVERTURE_LAKE,
    OVERTURE_POND,
    OVERTURE_RESERVOIR,
    OVERTURE_WATER,
)
from ..util import CRS, clip_study_area
from .coastal_watersheds import coastal_watersheds

log = logging.getLogger(__name__)


# (subtype value, legend label, fill color)
_CLASSES = [
    ("pond", "Pond", OVERTURE_POND),
    ("reservoir", "Reservoir", OVERTURE_RESERVOIR),
    ("lake", "Lake", OVERTURE_LAKE),
    ("water", "Water (untyped)", OVERTURE_WATER),
]


def build_overture_water(layer: BoundLayer) -> None:
    """Clip Overture water polygons to the coastal zone (study area)."""
    (coastal_layer,) = layer.inputs
    gdf = gpd.read_file(layer.raw_path).to_crs(CRS)
    clipped = clip_study_area(gdf, coastal_layer.path)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    clipped.to_file(layer.path, driver="GPKG")
    log.info(
        f"overture_water: kept {len(clipped)} of {len(gdf)} Overture water "
        "polygons after clipping to the coastal zone"
    )


_rules = [
    Rule(
        key=f"subtype_{value}",
        label=label,
        filter=f"\"subtype\" = '{value}'",
        symbol_index=i,
    )
    for i, (value, label, _) in enumerate(_CLASSES)
]

_symbols = [
    Symbol(
        type="fill",
        layers=[SimpleFill(color=color, outline_color=color, outline_width=0.1)],
    )
    for _, _, color in _CLASSES
]

overture_water = Layer(
    id="overture_water",
    name="Water (Overture Maps)",
    type="vector",
    inputs=[coastal_watersheds],
    raw_file="data/raw/overture_water.gpkg",
    source_description="Water polygons by subtype (pond, reservoir, lake, water)",
    source_origin="Overture Maps Foundation, from OpenStreetMap (ODbL)",
    datasource="data/derived/overture_water.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=RuleRenderer(rules_key="subtype", rules=_rules, symbols=_symbols),
    visible=False,
    action=PythonAction(fn=build_overture_water),
)
