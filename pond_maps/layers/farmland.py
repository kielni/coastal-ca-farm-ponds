"""
Farm, grazing and water land use in the study area, from FMMP 2022.

Keeps the original FMMP Important Farmland polygons and attributes, and adds
a `land_use` column that groups the categories (`polygon_ty`) into three
classes:

- farmland: Prime (P), Statewide Importance (S), Unique (U), and Local
  Importance (L)
- grazing: Grazing Land (G)
- water: Water (W)

Drops Urban and Built-up Land (D) and Other Land (X), then clips to the
coastal zone, which is the study area (`util.clip_study_area`).

Raw data downloaded by the R pipeline (analysis/download/study_area.R,
`farmland`) from the California Department of Conservation FMMP 2022
Important Farmland map service, queried by the study area bounding box in
config/study_area.yml.
https://gis.conservation.ca.gov/server/rest/services/DLRP/CaliforniaImportantFarmland_2022/MapServer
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
    FARMLAND_EDGE,
    FMMP_FARMLAND,
    FMMP_GRAZING,
    FMMP_WATER,
)
from ..util import CRS, clip_study_area
from .coastal_watersheds import coastal_watersheds

log = logging.getLogger(__name__)


# FMMP polygon_ty code → land use class; codes not listed are dropped.
LAND_USE_BY_CODE = {
    "P": "farmland",
    "S": "farmland",
    "U": "farmland",
    "L": "farmland",
    "G": "grazing",
    "W": "water",
}

# (land_use value, legend label, fill color)
_CLASSES = [
    ("farmland", "Farmland", FMMP_FARMLAND),
    ("grazing", "Grazing Land", FMMP_GRAZING),
    ("water", "Water", FMMP_WATER),
]


def build_farmland(layer: BoundLayer) -> None:
    """Label FMMP polygons with a land use class, drop unlisted categories,
    and clip to the coastal zone (study area).
    """
    (coastal_layer,) = layer.inputs
    gdf = gpd.read_file(layer.raw_path).to_crs(CRS)
    gdf["land_use"] = gdf["polygon_ty"].map(LAND_USE_BY_CODE)
    kept = gdf.dropna(subset=["land_use"])
    clipped = clip_study_area(kept, coastal_layer.path)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    clipped.to_file(layer.path, driver="GPKG")
    log.info(
        f"farmland: kept {len(kept)} of {len(gdf)} FMMP polygons in listed "
        f"categories; {len(clipped)} after clipping to the coastal zone"
    )


_rules = [
    Rule(
        key=f"land_use_{value}",
        label=label,
        filter=f"\"land_use\" = '{value}'",
        symbol_index=i,
    )
    for i, (value, label, _) in enumerate(_CLASSES)
]

_symbols = [
    Symbol(
        type="fill",
        layers=[
            SimpleFill(color=color, outline_color=FARMLAND_EDGE, outline_width=0.1)
        ],
    )
    for _, _, color in _CLASSES
]

farmland = Layer(
    id="fmmp_farmland",
    name="Farm and Grazing Land (FMMP 2022)",
    type="vector",
    inputs=[coastal_watersheds],
    raw_file="data/raw/farmland.gpkg",
    source_description="Important Farmland polygons by land use category",
    source_origin="California Department of Conservation, FMMP 2022",
    datasource="data/derived/farmland.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=RuleRenderer(rules_key="land_use", rules=_rules, symbols=_symbols),
    action=PythonAction(fn=build_farmland),
)

# Same data and colors, with Water hidden, as context under the ponds in
# map_wetlands.
_context_classes = [c for c in _CLASSES if c[0] != "water"]

farmland_context = farmland.model_copy(
    update={
        "renderer": RuleRenderer(
            rules_key="land_use",
            rules=[
                Rule(
                    key=f"land_use_{value}",
                    label=label,
                    filter=f"\"land_use\" = '{value}'",
                    symbol_index=i,
                )
                for i, (value, label, _) in enumerate(_context_classes)
            ],
            symbols=[
                Symbol(
                    type="fill",
                    layers=[
                        SimpleFill(
                            color=color,
                            outline_color=FARMLAND_EDGE,
                            outline_width=0.1,
                        )
                    ],
                )
                for _, _, color in _context_classes
            ],
        )
    }
)
