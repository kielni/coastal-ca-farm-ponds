"""
National Wetlands Inventory (NWI) wetland and deepwater polygons, clipped to
the coastal zone, which is the study area (`util.clip_study_area`).

Keeps all NWI wetland types and attributes; colors follow the Wetlands
Mapper legend for `WETLAND_TYPE` (https://www.fws.gov/node/268025).

Raw data downloaded by the R pipeline (analysis/download/mapped_water.R,
`wetlands`) from the US Fish and Wildlife Service NWI Wetlands map service,
layer 0, queried by the study area bounding box in config/study_area.yml.
https://fwspublicservices.wim.usgs.gov/wetlandsmapservice/rest/services/Wetlands/MapServer/0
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
    NWI_DEEPWATER,
    NWI_EMERGENT,
    NWI_ESTUARINE,
    NWI_FORESTED_SHRUB,
    NWI_LAKE,
    NWI_POND,
    NWI_RIVERINE,
)
from ..util import CRS, clip_study_area
from .coastal_watersheds import coastal_watersheds

log = logging.getLogger(__name__)


# (rule key, WETLAND_TYPE value, fill color); the study area download has
# these seven types.
_CLASSES = [
    ("pond", "Freshwater Pond", NWI_POND),
    ("emergent", "Freshwater Emergent Wetland", NWI_EMERGENT),
    ("forested_shrub", "Freshwater Forested/Shrub Wetland", NWI_FORESTED_SHRUB),
    ("lake", "Lake", NWI_LAKE),
    ("riverine", "Riverine", NWI_RIVERINE),
    ("estuarine", "Estuarine and Marine Wetland", NWI_ESTUARINE),
    ("deepwater", "Estuarine and Marine Deepwater", NWI_DEEPWATER),
]


def build_wetlands(layer: BoundLayer) -> None:
    """Repair invalid NWI polygons and clip to the coastal zone (study area).

    The raw download has 32 self-intersecting polygons (November 2026),
    which make the clip fail with a GEOS TopologyException.
    """
    (coastal_layer,) = layer.inputs
    gdf = gpd.read_file(layer.raw_path).to_crs(CRS)
    gdf.geometry = gdf.geometry.make_valid()
    clipped = clip_study_area(gdf, coastal_layer.path)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    clipped.to_file(layer.path, driver="GPKG")
    log.info(
        f"wetlands: kept {len(clipped)} of {len(gdf)} NWI polygons after "
        "clipping to the coastal zone"
    )


_rules = [
    Rule(
        key=f"wetland_type_{key}",
        label=value,
        filter=f"\"WETLAND_TYPE\" = '{value}'",
        symbol_index=i,
    )
    for i, (key, value, _) in enumerate(_CLASSES)
]

_symbols = [
    Symbol(
        type="fill",
        layers=[SimpleFill(color=color, outline_color=color, outline_width=0.1)],
    )
    for _, _, color in _CLASSES
]

wetlands = Layer(
    id="nwi_wetlands",
    name="Wetlands (NWI)",
    type="vector",
    inputs=[coastal_watersheds],
    raw_file="data/raw/wetlands.gpkg",
    source_description="Wetland and deepwater polygons by wetland type",
    source_origin="US Fish and Wildlife Service, National Wetlands Inventory",
    datasource="data/derived/wetlands.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=RuleRenderer(rules_key="WETLAND_TYPE", rules=_rules, symbols=_symbols),
    action=PythonAction(fn=build_wetlands),
)
