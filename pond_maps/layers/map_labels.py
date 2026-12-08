"""
Ocean and county name labels for the study area map.

pond_maps/map_labels.geojson holds the label text and positions, placed by eye.
alidade labels have no italic option, so the text uses matplotlib math text
(`$\\it{...}$`), which renders as italic only in the PNG maps, not in QGIS.
"""

from alidade.models import Label, Layer, SimpleMarker, SingleSymbol, Symbol

from ..palette import TRANSPARENT

map_labels = Layer(
    id="study_area_labels",
    name="",  # no legend entry
    type="vector",
    datasource="map_labels.geojson",
    crs="EPSG:4326",
    geometry_type="Point",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="marker",
            layers=[
                SimpleMarker(color=TRANSPARENT, outline_color=TRANSPARENT, size=0.1)
            ],
        )
    ),
    # Smaller than the city labels: 7 pt in the PNG (alidade halves label sizes).
    label=Label(field="label", font_size=14.0, bold=False, placement="center"),
)
