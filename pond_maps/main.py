from alidade.models import Map

from .layers.cities import cities
from .layers.coastal_watersheds import coastal_watersheds
from .layers.counties import counties
from .layers.farm_overture_water import farm_overture_water
from .layers.farm_pond_sources import farm_pond_sources
from .layers.farm_wetlands import farm_pond_points
from .layers.farmland import farmland, farmland_context
from .layers.farmland_buffer import farmland_buffer
from .layers.overture_water import overture_water
from .layers.study_area_box import study_area_box
from .layers.study_area_limits import study_area_limits
from .layers.watersheds import watersheds
from .util import CRS, EXTENT
from .layers.farm_wetlands import farm_wetlands

map_study_area = Map(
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

map_wetlands = Map(
    id="pond_maps",
    title="Farm Ponds",
    crs=CRS,
    # No extent: alidade fits the map to the visible layers (the coastal
    # zone) plus 5% padding, instead of the full two-county EXTENT. The
    # coastal zone runs northwest to southeast, leaving the top right empty
    # for the legend.
    legend_loc="upper right",
    # Wetlands in full color on top; muted farmland and the coastal zone
    # (coastline and eastern ridge limit) plus north/south limits as context.
    layers=[
        farm_pond_sources,
        farm_overture_water,
        overture_water,
        study_area_limits,
        coastal_watersheds,
        # Hidden; listed so alidade-build builds it for the NAIP download.
        farmland_buffer,
    ],
)

maps = [map_study_area, map_wetlands]
spec = map_wetlands
