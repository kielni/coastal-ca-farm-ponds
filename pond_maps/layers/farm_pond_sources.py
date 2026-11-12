"""
Farm ponds by source: mapped by both NWI and Overture, NWI only, or Overture
only.

Compares the NWI farm ponds and lakes (layers/farm_wetlands.py) with the
Overture farm water (layers/farm_overture_water.py). An NWI polygon and an
Overture polygon match when they intersect; the rule has no tolerance.
Matches chain into clusters: one Overture reservoir that overlaps three NWI
ponds forms one cluster with all four polygons. Polygons that intersect only
polygons from their own dataset stay separate, so adjacent NWI ponds with no
Overture match count as separate ponds.

Each cluster becomes one point at the representative point of its dissolved
polygons, with `source` ("both", "nwi_only", "overture_only") and the number
of polygons it holds from each dataset (`n_nwi`, `n_overture`).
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

from ..palette import POND_BOTH, POND_NWI_ONLY, POND_OVERTURE_ONLY, WHITE
from ..util import CRS
from .farm_overture_water import farm_overture_water
from .farm_wetlands import farm_wetlands

log = logging.getLogger(__name__)


# (source value, legend label, marker color, QGIS marker shape); listed
# bottom to top in draw order so the single-source ponds draw over the
# matched ones. Shape and color both differ, so the classes read apart
# without relying on color alone.
_CLASSES = [
    ("both", "Both NWI and Overture", POND_BOTH, "circle"),
    ("nwi_only", "NWI only", POND_NWI_ONLY, "square"),
    ("overture_only", "Overture only", POND_OVERTURE_ONLY, "triangle"),
]


def _find(parent: list[int], i: int) -> int:
    """Return the root of `i` in a union-find forest, halving the path."""
    while parent[i] != i:
        parent[i] = parent[parent[i]]
        i = parent[i]
    return i


def build_farm_pond_sources(layer: BoundLayer) -> None:
    """Cluster intersecting NWI and Overture farm ponds and label each
    cluster by which datasets map it.
    """
    nwi_layer, overture_layer = layer.inputs
    nwi = gpd.read_file(nwi_layer.path).to_crs(CRS)
    overture = gpd.read_file(overture_layer.path).to_crs(CRS)
    polygons = gpd.GeoDataFrame(
        pd.concat(
            [
                nwi[["geometry"]].assign(dataset="nwi"),
                overture[["geometry"]].assign(dataset="overture"),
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
        .reindex(columns=["nwi", "overture"], fill_value=0)
    )
    clusters = polygons[["cluster", "geometry"]].dissolve(by="cluster")
    clusters["n_nwi"] = counts["nwi"]
    clusters["n_overture"] = counts["overture"]
    clusters["source"] = "both"
    clusters.loc[clusters["n_overture"] == 0, "source"] = "nwi_only"
    clusters.loc[clusters["n_nwi"] == 0, "source"] = "overture_only"
    points = clusters.set_geometry(clusters.representative_point())
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    points.reset_index(drop=True).to_file(layer.path, driver="GPKG")
    by_source = points["source"].value_counts()
    log.info(
        f"farm_pond_sources: {len(points)} ponds from {len(nwi)} NWI and "
        f"{len(overture)} Overture polygons: {by_source.get('both', 0)} both, "
        f"{by_source.get('nwi_only', 0)} NWI only, "
        f"{by_source.get('overture_only', 0)} Overture only"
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
    name="Farm Ponds by Source (NWI, Overture)",
    type="vector",
    inputs=[farm_wetlands, farm_overture_water],
    datasource="data/derived/farm_pond_sources.gpkg",
    crs=CRS,
    geometry_type="Point",
    renderer=RuleRenderer(rules_key="source", rules=_rules, symbols=_symbols),
    action=PythonAction(fn=build_farm_pond_sources),
)
