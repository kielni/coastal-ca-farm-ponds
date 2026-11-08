from alidade.models import Map

from .layers.cities import cities
from .layers.coastal_watersheds import coastal_watersheds
from .layers.counties import counties
from .layers.farmland import farmland
from .layers.study_area_box import study_area_box
from .layers.study_area_limits import study_area_limits
from .layers.watersheds import watersheds
from .util import CRS, EXTENT

"""
1: Farm Ponds
"""
map_main = Map(
    id="pond_maps",
    title="Farm Ponds",
    crs=CRS,
    extent=EXTENT,
    layers=[
        cities,
        study_area_limits,
        study_area_box,
        counties,
        watersheds,
        farmland,
        coastal_watersheds,
    ],
)

maps = [map_main]
spec = map_main
