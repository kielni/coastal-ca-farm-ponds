"""
OmniWaterMask water areas of 300 m² or more on farm and grazing land
(OWM-300), outlined by `share_after_opening`, the share of each area left
after a 5 m morphological opening, to review whether shape tells ponds from
creeks (TODO.md "ponds from OmniWaterMask water").

The R pipeline (make analysis) writes the polygons to
data/derived/farm_owm_300.gpkg (`filter_farm_owm()` in R/omni_water_mask.R)
and their shape measures to data/derived/owm_metrics.csv (`write_metrics()`
in R/metrics.R); this layer joins the two by `pond_id` for display.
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
    SimpleFill,
    Symbol,
)

from ..palette import (
    SHARE_AFTER_OPENING_25,
    SHARE_AFTER_OPENING_50,
    SHARE_AFTER_OPENING_75,
    SHARE_AFTER_OPENING_100,
    TRANSPARENT,
)
from ..util import CRS

log = logging.getLogger(__name__)


def build_owm_300_shapes(layer: BoundLayer) -> None:
    """Join the OWM-300 polygons to their shape measures by `pond_id`."""
    polygons = gpd.read_file(layer.raw_path).to_crs(CRS)
    metrics = pd.read_csv(
        "data/derived/owm_metrics.csv",
        usecols=["pond_id", "elongation", "share_after_opening"],
    )
    shapes = polygons.merge(metrics, on="pond_id", how="left", validate="1:1")
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    shapes.to_file(layer.path, driver="GPKG")
    log.info(f"owm_300_shapes: wrote {len(shapes)} OWM-300 polygons")


# (rule filter, legend label, outline color); display bins only, not a
# cutoff. Outlines only, so the imagery shows through.
_SHARE_AFTER_OPENING_CLASSES: list[tuple[str, str, Color]] = [
    (
        '"share_after_opening" < 0.25',
        "Under 0.25 left after opening",
        SHARE_AFTER_OPENING_25,
    ),
    (
        '"share_after_opening" >= 0.25 AND "share_after_opening" < 0.5',
        "0.25-0.5",
        SHARE_AFTER_OPENING_50,
    ),
    (
        '"share_after_opening" >= 0.5 AND "share_after_opening" < 0.75',
        "0.5-0.75",
        SHARE_AFTER_OPENING_75,
    ),
    ('"share_after_opening" >= 0.75', "0.75 or more", SHARE_AFTER_OPENING_100),
]

owm_300_shapes = Layer(
    id="owm_300_shapes",
    name="OWM-300 by Share Left After Opening",
    type="vector",
    raw_file="data/derived/farm_owm_300.gpkg",
    source_description="OWM-300 polygons with elongation and share_after_opening",
    source_origin="R/omni_water_mask.R and R/metrics.R on OmniWaterMask 0.7.0b1",
    datasource="data/derived/owm_300_shapes.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=RuleRenderer(
        rules_key="share_after_opening",
        rules=[
            Rule(key=f"open_{i}", label=label, filter=expr, symbol_index=i)
            for i, (expr, label, _) in enumerate(_SHARE_AFTER_OPENING_CLASSES)
        ],
        symbols=[
            Symbol(
                type="fill",
                layers=[
                    SimpleFill(
                        color=TRANSPARENT, outline_color=color, outline_width=0.6
                    )
                ],
            )
            for _, _, color in _SHARE_AFTER_OPENING_CLASSES
        ],
    ),
    action=PythonAction(fn=build_owm_300_shapes),
)
