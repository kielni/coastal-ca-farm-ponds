"""
Pond candidates by source: found by both NWI and OmniWaterMask, NWI only, or
OmniWaterMask only (300 m² or more), and whether the visual review kept them.

Reads:

  - data/derived/pond_candidates_all.gpkg (`build_pond_candidates()` in
    R/metrics.R): the candidate outlines, with `sources` ("both",
    "NWI only" or "OWM only").
  - data/pond_ratings.csv (the review app): one rating per reviewed
    candidate, "pond", "not_pond" or "unclear". The join fails if a
    candidate has two ratings.

A candidate counts as confirmed when its rating is "pond" or
"unclear", the ones the pond catalog keeps (`write_pond_catalog()` in
R/catalog.R). The others are not ponds: they failed the metrics (their
shape failed the review screen, `review_share_after_opening`, so nobody
rated them) or the visual review (rated "not_pond"). This layer draws each
candidate as one point, at a point inside its outline, so small ponds stay
visible at full-map scale: solid when confirmed, open when not.
"""

import logging

import geopandas as gpd
import pandas as pd
from alidade.color import Color
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    Rule,
    RuleRenderer,
    SimpleMarker,
    Symbol,
)

from ..palette import POND_BOTH, POND_NWI_ONLY, POND_OWM_ONLY, TRANSPARENT, WHITE
from ..util import CRS

log = logging.getLogger(__name__)

# (sources value, source name in the legend, marker color, QGIS marker
# shape). Shape and color both differ, so the classes read apart without
# relying on color alone. "cross_fill" is a filled plus.
_SOURCES = [
    ("both", "both NWI and OmniWaterMask", POND_BOTH, "cross_fill"),
    ("NWI only", "NWI only", POND_NWI_ONLY, "square"),
    ("OWM only", "OmniWaterMask only", POND_OWM_ONLY, "triangle"),
]


def build_pond_sources(layer: BoundLayer) -> None:
    """Write one point per pond candidate, with its review result."""
    ponds = gpd.read_file(layer.raw_path).to_crs(CRS)
    ratings = pd.read_csv("data/pond_ratings.csv")
    points = ponds[["pond_id", "sources", "geometry"]].set_geometry(
        ponds.representative_point()
    )
    points = points.merge(
        ratings[["pond_id", "rating"]], on="pond_id", how="left", validate="1:1"
    )
    confirmed = points["rating"].isin(["pond", "unclear"])
    points["review"] = confirmed.map({True: "confirmed", False: "not confirmed"})
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    points.to_file(layer.path, driver="GPKG")
    counts = points.groupby(["sources", "review"]).size()
    log.info(f"pond_sources: {len(points)} candidates by source and review:\n{counts}")


def _marker(shape: str, color: Color, confirmed: bool) -> Symbol:
    """Return a solid marker for confirmed candidates, an open one otherwise."""
    return Symbol(
        type="marker",
        layers=[
            SimpleMarker(
                name=shape,
                color=color if confirmed else TRANSPARENT,
                outline_color=WHITE if confirmed else color,
                outline_width=0.2 if confirmed else 0.4,
                # Large enough to read class and density at full-map scale;
                # nearby markers may overlap, and this map does not show
                # precise locations.
                size=2.0,
            )
        ],
    )


# Listed bottom to top in draw order: the open markers first, so the
# confirmed ponds draw over them.
_CLASSES = [
    (value, f"In {name}: not a pond", color, shape, False)
    for value, name, color, shape in _SOURCES
] + [
    (value, f"In {name}: pond", color, shape, True)
    for value, name, color, shape in _SOURCES
]

pond_sources = Layer(
    id="pond_sources",
    name="Pond candidates by source (NWI, OmniWaterMask)",
    type="vector",
    raw_file="data/derived/pond_candidates_all.gpkg",
    source_description="Pond candidates from NWI and OmniWaterMask, with sources",
    source_origin="R/metrics.R on NWI and NAIP 2022 OmniWaterMask; review ratings",
    datasource="data/derived/pond_sources.gpkg",
    crs=CRS,
    geometry_type="Point",
    renderer=RuleRenderer(
        rules_key="sources",
        rules=[
            Rule(
                key=f"source_{i}",
                label=label,
                filter=(
                    f'"sources" = \'{value}\' AND "review" = '
                    f"'{'confirmed' if confirmed else 'not confirmed'}'"
                ),
                symbol_index=i,
            )
            for i, (value, label, _, _, confirmed) in enumerate(_CLASSES)
        ],
        symbols=[
            _marker(shape, color, confirmed)
            for _, _, color, shape, confirmed in _CLASSES
        ],
    ),
    action=PythonAction(fn=build_pond_sources),
)
