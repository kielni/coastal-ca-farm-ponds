"""
Pond candidates by source: found by both NWI and OmniWaterMask, NWI only, or
OmniWaterMask only (300 m² or more).

The R pipeline (`build_pond_candidates()` in R/metrics.R, target
`merged_pond_candidates`) writes the candidate outlines to
data/derived/pond_candidates_all.gpkg, with `sources` ("both", "NWI only"
or "OWM only"). This layer draws each candidate as one point, at a point
inside its outline, so small ponds stay visible at full-map scale.
"""

import logging

import geopandas as gpd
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

log = logging.getLogger(__name__)

# (sources value, legend label, marker color, QGIS marker shape); listed
# bottom to top in draw order so the single-source ponds draw over the
# matched ones. Shape and color both differ, so the classes read apart
# without relying on color alone. "cross_fill" is a filled plus.
_CLASSES = [
    ("both", "Both NWI and OmniWaterMask", POND_BOTH, "cross_fill"),
    ("NWI only", "NWI only", POND_NWI_ONLY, "square"),
    ("OWM only", "OmniWaterMask only (300 m² or more)", POND_OWM_ONLY, "triangle"),
]


def build_pond_sources(layer: BoundLayer) -> None:
    """Write one point per pond candidate, inside its outline."""
    ponds = gpd.read_file(layer.raw_path).to_crs(CRS)
    points = ponds[["pond_id", "sources", "geometry"]].set_geometry(
        ponds.representative_point()
    )
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    points.to_file(layer.path, driver="GPKG")
    by_source = points["sources"].value_counts()
    log.info(
        f"pond_sources: {len(points)} candidates: {by_source.get('both', 0)} "
        f"both, {by_source.get('NWI only', 0)} NWI only, "
        f"{by_source.get('OWM only', 0)} OmniWaterMask only"
    )


pond_sources = Layer(
    id="pond_sources",
    name="Pond candidates by source (NWI, OmniWaterMask)",
    type="vector",
    raw_file="data/derived/pond_candidates_all.gpkg",
    source_description="Pond candidates from NWI and OmniWaterMask, with sources",
    source_origin="R/metrics.R on NWI and NAIP 2022 OmniWaterMask",
    datasource="data/derived/pond_sources.gpkg",
    crs=CRS,
    geometry_type="Point",
    renderer=RuleRenderer(
        rules_key="sources",
        rules=[
            Rule(
                key=f"source_{i}",
                label=label,
                filter=f"\"sources\" = '{value}'",
                symbol_index=i,
            )
            for i, (value, label, _, _) in enumerate(_CLASSES)
        ],
        symbols=[
            Symbol(
                type="marker",
                layers=[
                    SimpleMarker(
                        name=shape,
                        color=color,
                        outline_color=WHITE,
                        outline_width=0.2,
                        # Large enough to read class and density at full-map
                        # scale; nearby markers may overlap, and this map
                        # does not show precise locations.
                        size=2.0,
                    )
                ],
            )
            for _, _, color, shape in _CLASSES
        ],
    ),
    action=PythonAction(fn=build_pond_sources),
)
