"""
OmniWaterMask water areas of 300 m² or more on farm and grazing land
(OWM-300), outlined by `open_frac`, the share of each area left after a 5 m
morphological opening, to review whether shape tells ponds from creeks
(TODO.md "ponds from OmniWaterMask water").

R/shape_measures.R writes the data (make analysis); this
layer only draws it.
"""

from alidade.color import Color
from alidade.models import Layer, Rule, RuleRenderer, SimpleFill, Symbol

from ..palette import (
    OPEN_FRAC_25,
    OPEN_FRAC_50,
    OPEN_FRAC_75,
    OPEN_FRAC_100,
    TRANSPARENT,
)
from ..util import CRS

# (rule filter, legend label, outline color); display bins only, not a
# cutoff. Outlines only, so the imagery shows through.
_OPEN_FRAC_CLASSES: list[tuple[str, str, Color]] = [
    ('"open_frac" < 0.25', "Under 0.25 left after opening", OPEN_FRAC_25),
    ('"open_frac" >= 0.25 AND "open_frac" < 0.5', "0.25-0.5", OPEN_FRAC_50),
    ('"open_frac" >= 0.5 AND "open_frac" < 0.75', "0.5-0.75", OPEN_FRAC_75),
    ('"open_frac" >= 0.75', "0.75 or more", OPEN_FRAC_100),
]

owm_300_shapes = Layer(
    id="owm_300_shapes",
    name="OWM-300 by Share Left After Opening",
    type="vector",
    source_description="OWM-300 polygons with elongation and open_frac",
    source_origin="R/shape_measures.R on OmniWaterMask 0.7.0b1",
    datasource="data/derived/owm_300_shapes.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=RuleRenderer(
        rules_key="open_frac",
        rules=[
            Rule(key=f"open_{i}", label=label, filter=expr, symbol_index=i)
            for i, (expr, label, _) in enumerate(_OPEN_FRAC_CLASSES)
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
            for _, _, color in _OPEN_FRAC_CLASSES
        ],
    ),
)
