"""
San Mateo and Santa Cruz county boundaries, clipped to the shoreline.

Downloaded by the R pipeline (analysis/download/study_area.R, `counties`)
from the US Census cartographic boundary file cb_2023_us_county_500k via the
tigris package.
https://www.census.gov/geographies/mapping-files/time-series/geo/cartographic-boundary.html
"""

from alidade.models import Layer, SimpleFill, SingleSymbol, Symbol

from ..palette import COUNTY_LINE, TRANSPARENT

counties = Layer(
    id="study_counties",
    name="Counties",
    type="vector",
    datasource="data/raw/counties.gpkg",
    source_description="San Mateo and Santa Cruz county boundaries",
    source_origin="US Census Bureau, 2023 cartographic boundary files (tigris)",
    crs="EPSG:4269",
    geometry_type="Polygon",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="fill",
            layers=[
                SimpleFill(
                    color=TRANSPARENT,
                    outline_color=COUNTY_LINE,
                    outline_width=0.6,
                )
            ],
        )
    ),
)
