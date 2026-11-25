"""
Farm ponds by source: mapped by both NWI and OmniWaterMask, NWI only, or
OmniWaterMask only.

Compares the NWI farm ponds and lakes (layers/farm_wetlands.py) with the
OmniWaterMask water areas of 300 m² or more on farm and grazing land
(OWM-300; the polygons that layers/farm_owm_water.py writes to
farm_owm_water_polygons.gpkg). An NWI polygon and an OWM-300 polygon match
when they intersect; the rule has no tolerance, the same as `overlap_hits()`
in R/water_sizes.R. Matches chain into clusters: one OWM-300 area that
overlaps three NWI ponds forms one cluster with all four polygons. Polygons
that intersect only polygons from their own dataset stay separate, so
adjacent NWI ponds with no OWM-300 match count as separate ponds.

Each cluster becomes one point at the representative point of its dissolved
polygons, with `pond_id` (1 to n, numbered west to east), `source` ("both",
"nwi_only", "owm_only") and the number of polygons it holds from each
dataset (`n_nwi`, `n_owm`).
"""

import logging

import geopandas as gpd
import pandas as pd
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    Rule,
    RuleRenderer,
    SimpleMarker,
    Symbol,
)

from ..palette import POND_BOTH, POND_NWI_ONLY, POND_OWM_ONLY, WHITE
from ..util import CRS
from .farm_owm_water import farm_owm_water
from .farm_wetlands import farm_wetlands

log = logging.getLogger(__name__)


# (source value, legend label, marker color, QGIS marker shape); listed
# bottom to top in draw order so the single-source ponds draw over the
# matched ones. Shape and color both differ, so the classes read apart
# without relying on color alone. "cross_fill" is a filled plus.
_CLASSES = [
    ("both", "Both NWI and OmniWaterMask", POND_BOTH, "cross_fill"),
    ("nwi_only", "NWI only", POND_NWI_ONLY, "square"),
    ("owm_only", "OmniWaterMask only (300 m² or more)", POND_OWM_ONLY, "triangle"),
]


def _find(parent: list[int], i: int) -> int:
    """Return the root of `i` in a union-find forest, halving the path."""
    while parent[i] != i:
        parent[i] = parent[parent[i]]
        i = parent[i]
    return i


def build_farm_pond_sources(layer: BoundLayer) -> None:
    """Cluster intersecting NWI and OWM-300 farm ponds and label each
    cluster by which datasets map it.
    """
    nwi_layer, owm_layer = layer.inputs
    nwi = gpd.read_file(nwi_layer.path).to_crs(CRS)
    # The OWM layer itself holds points; its action writes the polygons
    # alongside.
    owm = gpd.read_file(
        owm_layer.path.with_name("farm_owm_water_polygons.gpkg")
    ).to_crs(CRS)
    owm = owm[owm["area_m2"] >= 300]
    polygons = gpd.GeoDataFrame(
        pd.concat(
            [
                nwi[["geometry"]].assign(dataset="nwi"),
                owm[["geometry"]].assign(dataset="owm"),
            ],
            ignore_index=True,
        ),
        crs=CRS,
    )

    is_nwi = polygons["dataset"] == "nwi"
    pairs = gpd.sjoin(polygons[is_nwi], polygons[~is_nwi], predicate="intersects")
    parent = list(range(len(polygons)))
    for a, b in zip(pairs.index, pairs["index_right"]):
        parent[_find(parent, a)] = _find(parent, b)
    polygons["cluster"] = [_find(parent, i) for i in range(len(polygons))]

    counts = (
        polygons.groupby(["cluster", "dataset"])
        .size()
        .unstack(fill_value=0)
        .reindex(columns=["nwi", "owm"], fill_value=0)
    )
    clusters = polygons[["cluster", "geometry"]].dissolve(by="cluster")
    clusters["n_nwi"] = counts["nwi"]
    clusters["n_owm"] = counts["owm"]
    clusters["source"] = "both"
    clusters.loc[clusters["n_owm"] == 0, "source"] = "nwi_only"
    clusters.loc[clusters["n_nwi"] == 0, "source"] = "owm_only"
    points = clusters.set_geometry(clusters.representative_point())
    # Number ponds west to east, then south to north, so an id depends only
    # on the pond locations, not on the clustering order, and stays the same
    # while the inputs do; review ratings refer to it.
    points = points.assign(x=points.geometry.x, y=points.geometry.y)
    points = points.sort_values(["x", "y"]).drop(columns=["x", "y"])
    points = points.reset_index(drop=True)
    points.insert(0, "pond_id", points.index + 1)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    points.to_file(layer.path, driver="GPKG")
    by_source = points["source"].value_counts()
    log.info(
        f"farm_pond_sources: {len(points)} ponds from {len(nwi)} NWI and "
        f"{len(owm)} OWM-300 polygons: {by_source.get('both', 0)} both, "
        f"{by_source.get('nwi_only', 0)} NWI only, "
        f"{by_source.get('owm_only', 0)} OmniWaterMask only"
    )


_rules = [
    Rule(
        key=f"source_{value}",
        label=label,
        filter=f"\"source\" = '{value}'",
        symbol_index=i,
    )
    for i, (value, label, _, _) in enumerate(_CLASSES)
]

_symbols = [
    Symbol(
        type="marker",
        layers=[
            SimpleMarker(
                name=shape,
                color=color,
                outline_color=WHITE,
                outline_width=0.2,
                # Large enough to read class and density at full-map scale;
                # nearby markers may overlap, and this map does not show
                # precise locations.
                size=2.0,
            )
        ],
    )
    for _, _, color, shape in _CLASSES
]

farm_pond_sources = Layer(
    id="farm_pond_sources",
    name="Farm Ponds by Source (NWI, OmniWaterMask)",
    type="vector",
    inputs=[farm_wetlands, farm_owm_water],
    datasource="data/derived/farm_pond_sources.gpkg",
    crs=CRS,
    geometry_type="Point",
    renderer=RuleRenderer(rules_key="source", rules=_rules, symbols=_symbols),
    action=PythonAction(fn=build_farm_pond_sources),
)
