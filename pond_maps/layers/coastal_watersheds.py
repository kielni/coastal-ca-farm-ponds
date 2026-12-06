"""
Coastal zone: land between the Pacific coast and the Coast Range crest.

The R pipeline (`build_coastal_zone()` in R/study_area.R, target
`coastal_file`) writes this polygon to data/derived/coastal_zone.gpkg: the
HU12 watersheds that drain to the Pacific, dissolved and clipped to the
counties and the study area box. WBD boundaries follow drainage divides, so
the inland edge follows the crest of the Santa Cruz Mountains.

This polygon is the study area: other layers clip to it
(`util.clip_study_area`).
"""

from alidade.models import Layer, SimpleFill, SingleSymbol, Symbol

from ..palette import COASTAL_FILL, COASTAL_LINE
from ..util import CRS

# HU8 subbasins that drain to the Pacific (quoted: leading digits matter).
COASTAL_HU8 = (
    "18050006",  # San Francisco Coastal South
    "18060015",  # San Lorenzo-Soquel
)

coastal_watersheds = Layer(
    id="coastal_watersheds",
    name="Coastal zone (Pacific-draining watersheds)",
    type="vector",
    source_description="Pacific-draining HU12 watersheds, dissolved and clipped",
    source_origin="R/study_area.R on the USGS Watershed Boundary Dataset",
    datasource="data/derived/coastal_zone.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="fill",
            layers=[
                SimpleFill(
                    color=COASTAL_FILL,
                    outline_color=COASTAL_LINE,
                    outline_width=0.8,
                )
            ],
        )
    ),
)
