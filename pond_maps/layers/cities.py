"""
Half Moon Bay and Santa Cruz city markers, the north and south ends of the
study area.

Coordinates come from config/study_area.yml (Census 2023 Gazetteer internal
points, NAD83), shared with the R analysis. The YAML file is this layer's
raw_file, so editing the coordinates rebuilds the layer.
"""

import logging

import geopandas as gpd
import yaml
from alidade.models import (
    BoundLayer,
    Label,
    Layer,
    PythonAction,
    SimpleMarker,
    SingleSymbol,
    Symbol,
)
from shapely.geometry import Point

from ..palette import CITY_MARKER, CITY_MARKER_EDGE, WHITE
from ..util import CRS

log = logging.getLogger(__name__)


# config/study_area.yml key → label shown on the map
CITY_NAMES = {
    "half_moon_bay": "Half Moon Bay",
    "santa_cruz": "Santa Cruz",
}


def build_cities(layer: BoundLayer) -> None:
    """Write city points from config/study_area.yml, reprojected to CRS."""
    with open(layer.raw_path) as f:
        config = yaml.safe_load(f)
    names = list(CITY_NAMES.values())
    points = [Point(config[key]["lng"], config[key]["lat"]) for key in CITY_NAMES]
    # Gazetteer coordinates are NAD83 (EPSG:4269).
    gdf = gpd.GeoDataFrame({"name": names}, geometry=points, crs="EPSG:4269")
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    gdf.to_crs(CRS).to_file(layer.path, driver="GPKG")
    log.info(f"cities: wrote {len(gdf)} city points")


cities = Layer(
    id="study_cities",
    name="Cities",
    type="vector",
    raw_file="../config/study_area.yml",
    source_description="Half Moon Bay and Santa Cruz city internal points",
    source_origin="US Census Bureau, 2023 Gazetteer Files, California places",
    datasource="data/derived/cities.gpkg",
    crs=CRS,
    geometry_type="Point",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="marker",
            layers=[
                SimpleMarker(
                    color=CITY_MARKER,
                    outline_color=CITY_MARKER_EDGE,
                    outline_width=0.4,
                    size=3.0,
                )
            ],
        )
    ),
    # 16 pt in QGIS, 8 pt in the PNG (alidade halves label sizes).
    label=Label(field="name", font_size=16.0, halo_color=WHITE),
    action=PythonAction(fn=build_cities),
)
