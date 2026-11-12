"""
Watershed Boundary Dataset 12-digit hydrologic units (HU12) in coastal HU8
subbasins, clipped to the coastal zone, which is the study area
(`util.clip_study_area`).

Filters by HU8 code before clipping: bay-draining HU12s share borders with
the coastal zone, and clipping them leaves zero-area slivers.

Raw data downloaded by the R pipeline (analysis/download/study_area.R,
`watersheds`) from the USGS WBD map service, layer 6, queried by the study
area bounding box in config/study_area.yml. The service serves the current
WBD.
https://hydro.nationalmap.gov/arcgis/rest/services/wbd/MapServer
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

from ..palette import TRANSPARENT, WATERSHED_LINE
from ..util import CRS, clip_study_area
from .coastal_watersheds import COASTAL_HU8, coastal_watersheds

log = logging.getLogger(__name__)


def build_watersheds(layer: BoundLayer) -> None:
    """Keep coastal HU12s; clip to the coastal zone (study area)."""
    (coastal_layer,) = layer.inputs
    gdf = gpd.read_file(layer.raw_path).to_crs(CRS)
    coastal = gdf[gdf["huc12"].str.startswith(COASTAL_HU8)]
    clipped = clip_study_area(coastal, coastal_layer.path)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    clipped.to_file(layer.path, driver="GPKG")
    log.info(
        f"watersheds: kept {len(coastal)} of {len(gdf)} HU12s in coastal HU8s; "
        f"{len(clipped)} after clipping to the coastal zone"
    )


watersheds = Layer(
    id="wbd_watersheds",
    name="Watersheds (HU12)",
    type="vector",
    inputs=[coastal_watersheds],
    raw_file="data/raw/watersheds.gpkg",
    source_description="HU12 subwatershed polygons intersecting the study area",
    source_origin="USGS Watershed Boundary Dataset map service",
    datasource="data/derived/watersheds.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="fill",
            layers=[
                SimpleFill(
                    color=TRANSPARENT,
                    outline_color=WATERSHED_LINE,
                    outline_width=0.3,
                )
            ],
        )
    ),
    action=PythonAction(fn=build_watersheds),
)
