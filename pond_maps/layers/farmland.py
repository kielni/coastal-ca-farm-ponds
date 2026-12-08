"""
Farm, grazing and water land use in the study area, from FMMP 2022.

The R pipeline (`build_coastal_farmland()` in R/study_area.R, target
`farmland_file`) writes data/derived/coastal_farmland.gpkg: the FMMP
Important Farmland polygons clipped to the coastal zone, with a `land_use`
column of "farmland", "grazing" or "water".
"""

from alidade.models import Layer, Rule, RuleRenderer, SimpleFill, Symbol

from ..palette import (
    FARMLAND_EDGE,
    FMMP_FARMLAND,
    FMMP_GRAZING,
    FMMP_WATER,
)
from ..util import CRS

# (land_use value, legend label, fill color)
_CLASSES = [
    ("farmland", "Farmland", FMMP_FARMLAND),
    ("grazing", "Grazing land", FMMP_GRAZING),
    ("water", "Water", FMMP_WATER),
]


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
    source_description="Important Farmland polygons by land use category",
    source_origin="R/study_area.R on California Department of Conservation, FMMP 2022",
    datasource="data/derived/coastal_farmland.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=RuleRenderer(rules_key="land_use", rules=_rules, symbols=_symbols),
)

# Same data and colors, with Water hidden, for the study area map.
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
