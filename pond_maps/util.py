"""Shared constants and spatial helpers for pond_maps."""

from pathlib import Path

import geopandas as gpd
from alidade.models import Extent

CRS = "EPSG:26910"

# Map extent: bounding box of San Mateo and Santa Cruz counties
# (data/raw/counties.gpkg, from `ogrinfo -so`), NAD83 degrees reprojected to
# the project CRS.
EXTENT = Extent(
    xmin=-122.520852,
    ymin=36.850648,
    xmax=-121.581154,
    ymax=37.708617,
    crs="EPSG:4269",
).to_crs(CRS)


def clip_study_area(gdf: gpd.GeoDataFrame, coastal_path: Path) -> gpd.GeoDataFrame:
    """Clip to the coastal zone, which is the study area.

    The coastal zone (layers/coastal_watersheds.py) is already clipped to the
    shoreline-clipped county polygons and the study area box, so it keeps
    land in San Mateo and Santa Cruz counties between the coast and the Coast
    Range crest, from Half Moon Bay to Santa Cruz (plus 1000 m). Drops line
    and point slivers left along clip edges.
    """
    coastal = gpd.read_file(coastal_path).to_crs(gdf.crs)
    return gpd.clip(gdf, coastal, keep_geom_type=True)
