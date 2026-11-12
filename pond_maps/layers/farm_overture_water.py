"""
Overture Maps water polygons that sit on FMMP farm and grazing land.

Keeps a polygon when its representative point falls inside an FMMP farmland
or grazing polygon (layers/farmland.py), the same rule as the NWI farm ponds
(layers/farm_wetlands.py), so the two sources compare directly. Skips FMMP
Water polygons (large reservoirs and lagoons, not farmland). Keeps every
subtype from layers/overture_water.py (pond, reservoir, lake, water).

Keeps the original geometries and attributes, and uses the same subtype
colors as layers/overture_water.py.
"""

import logging

import geopandas as gpd
from alidade.models import BoundLayer, Layer, PythonAction

from ..util import CRS
from .farmland import farmland
from .overture_water import overture_water

log = logging.getLogger(__name__)


def build_farm_overture_water(layer: BoundLayer) -> None:
    """Keep Overture water polygons whose representative point lies inside
    FMMP farmland or grazing land.
    """
    water_layer, farmland_layer = layer.inputs
    water = gpd.read_file(water_layer.path).to_crs(CRS)
    farm = gpd.read_file(farmland_layer.path).to_crs(CRS)
    farm = farm[farm["land_use"] != "water"]
    points = water.set_geometry(water.representative_point())
    joined = gpd.sjoin(points, farm[["geometry"]], predicate="within")
    on_farm = water.loc[joined.index.unique()]
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    on_farm.to_file(layer.path, driver="GPKG")
    log.info(
        f"farm_overture_water: kept {len(on_farm)} of {len(water)} Overture "
        "water polygons on farm and grazing land"
    )


farm_overture_water = Layer(
    id="farm_overture_water",
    name="Water on Farm and Grazing Land (Overture Maps)",
    type="vector",
    inputs=[overture_water, farmland],
    datasource="data/derived/farm_overture_water.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=overture_water.renderer,
    visible=False,
    action=PythonAction(fn=build_farm_overture_water),
)
