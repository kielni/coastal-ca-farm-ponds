"""
NWI ponds and lakes (WETLAND_TYPE "Freshwater Pond" or "Lake") that sit on
FMMP farm and grazing land.

Keeps lakes so the NWI set covers the same kinds of water as the Overture
farm water (layers/farm_overture_water.py, which keeps lakes) when
layers/farm_pond_sources.py compares the two.

Keeps a pond when its representative point falls inside an FMMP farmland or
grazing polygon (layers/farmland.py). Skips other NWI wetland types and FMMP
Water polygons (large reservoirs and lagoons, not farmland);
layers/wetlands.py keeps them all. Unlike a plain overlap test, this drops
ponds that only clip the edge of a field. `representative_point()` always
lies inside its polygon, unlike the centroid of a curved or ring-shaped pond.

Keeps the original NWI geometries and attributes, and uses the same
`WETLAND_TYPE` colors as layers/wetlands.py. `farm_pond_points` draws
each pond as a point marker at its representative point, so small ponds stay
visible at the scale of the whole study area.
"""

import logging

import geopandas as gpd
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    SimpleMarker,
    SingleSymbol,
    Symbol,
)

from ..palette import NWI_POND, WHITE
from ..util import CRS
from .farmland import farmland
from .wetlands import wetlands

log = logging.getLogger(__name__)


def build_farm_wetlands(layer: BoundLayer) -> None:
    """Keep NWI ponds and lakes whose representative point lies inside FMMP
    farmland or grazing land.
    """
    wetlands_layer, farmland_layer = layer.inputs
    wet = gpd.read_file(wetlands_layer.path).to_crs(CRS)
    wet = wet[wet["WETLAND_TYPE"].isin(["Freshwater Pond", "Lake"])]
    farm = gpd.read_file(farmland_layer.path).to_crs(CRS)
    farm = farm[farm["land_use"] != "water"]
    points = wet.set_geometry(wet.representative_point())
    joined = gpd.sjoin(points, farm[["geometry"]], predicate="within")
    on_farm = wet.loc[joined.index.unique()]
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    on_farm.to_file(layer.path, driver="GPKG")
    log.info(
        f"farm_wetlands: kept {len(on_farm)} of {len(wet)} NWI ponds and lakes "
        "on farm and grazing land"
    )


farm_wetlands = Layer(
    id="nwi_farm_wetlands",
    name="Ponds and Lakes on Farm and Grazing Land",
    type="vector",
    inputs=[wetlands, farmland],
    datasource="data/derived/farm_wetlands.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=wetlands.renderer,
    action=PythonAction(fn=build_farm_wetlands),
)


def build_farm_pond_points(layer: BoundLayer) -> None:
    """Replace each farm pond polygon with its representative point."""
    (ponds_layer,) = layer.inputs
    ponds = gpd.read_file(ponds_layer.path).to_crs(CRS)
    points = ponds.set_geometry(ponds.representative_point())
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    points.to_file(layer.path, driver="GPKG")
    log.info(f"farm_pond_points: wrote {len(points)} farm pond points")


farm_pond_points = Layer(
    id="farm_pond_points",
    name="Ponds and Lakes on Farm and Grazing Land",
    type="vector",
    inputs=[farm_wetlands],
    datasource="data/derived/farm_pond_points.gpkg",
    crs=CRS,
    geometry_type="Point",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="marker",
            layers=[
                SimpleMarker(
                    color=NWI_POND,
                    outline_color=WHITE,
                    outline_width=0.2,
                    size=1.0,
                )
            ],
        )
    ),
    action=PythonAction(fn=build_farm_pond_points),
)
