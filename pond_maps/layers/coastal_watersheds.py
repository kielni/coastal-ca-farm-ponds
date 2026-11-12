"""
Coastal zone: land between the Pacific coast and the Coast Range crest.

Selects HU12 watersheds in HU8 subbasins that drain to the Pacific, dissolves
them into one polygon, and clips it to the county polygons (shoreline-clipped,
which trims the offshore parts of "Frontal Pacific Ocean" units and the
Monterey Bay water unit), then to the study area box (Half Moon Bay to Santa
Cruz, plus 1000 m). WBD boundaries follow drainage divides, so the inland
edge follows the crest of the Santa Cruz Mountains.

This polygon is the study area: other layers clip to it
(`util.clip_study_area`).

In this download, every HU12 in these two HU8s drains to OCEAN through its
`tohuc` chain; HU8s 18050003 and 18050004 drain to San Francisco Bay.
"""

import logging

import geopandas as gpd
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    SimpleFill,
    SingleSymbol,
    Symbol,
)

from ..palette import COASTAL_FILL, COASTAL_LINE
from ..util import CRS
from .counties import counties
from .study_area_box import study_area_box

log = logging.getLogger(__name__)


# HU8 subbasins that drain to the Pacific (quoted: leading digits matter).
COASTAL_HU8 = (
    "18050006",  # San Francisco Coastal South
    "18060015",  # San Lorenzo-Soquel
)


def build_coastal_watersheds(layer: BoundLayer) -> None:
    """Dissolve coastal HU12s; clip to the counties, then the study area box."""
    counties_layer, box_layer = layer.inputs
    gdf = gpd.read_file(layer.raw_path).to_crs(CRS)
    coastal = gdf[gdf["huc12"].str.startswith(COASTAL_HU8)]
    dissolved = coastal[["geometry"]].dissolve()
    dissolved["name"] = "coastal zone"
    counties_mask = gpd.read_file(counties_layer.path).to_crs(CRS)
    box_mask = gpd.read_file(box_layer.path).to_crs(CRS)
    in_counties = gpd.clip(dissolved, counties_mask, keep_geom_type=True)
    clipped = gpd.clip(in_counties, box_mask, keep_geom_type=True)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    clipped.to_file(layer.path, driver="GPKG")
    log.info(
        f"coastal_watersheds: dissolved {len(coastal)} of {len(gdf)} HU12s "
        f"into {len(clipped)} coastal zone polygon(s)"
    )


coastal_watersheds = Layer(
    id="coastal_watersheds",
    name="Coastal zone (Pacific-draining watersheds)",
    type="vector",
    inputs=[counties, study_area_box],
    raw_file="data/raw/watersheds.gpkg",
    source_description="HU12 subwatershed polygons intersecting the study area",
    source_origin="USGS Watershed Boundary Dataset map service",
    datasource="data/derived/coastal_watersheds.gpkg",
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
    action=PythonAction(fn=build_coastal_watersheds),
)
