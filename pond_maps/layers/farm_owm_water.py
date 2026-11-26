"""
OmniWaterMask water areas on FMMP farm and grazing land, drawn as points.

Turns the OmniWaterMask water masks (R/omni_water_mask.R, one mask
per NAIP tile, 1 = water, 0.6 m) into contiguous water areas: each group of
water pixels that touch along an edge becomes one polygon. Keeps every area,
down to single pixels (0.36 m²), with its area (`area_m2`), because the
minimum pond size is still to be decided from the size distributions
(TODO.md "water size distributions").

Adjacent NAIP tiles overlap, so the same pond can appear in two masks;
merging overlapping polygons counts it once. Then keeps an area when its
representative point lies inside an FMMP farmland or grazing polygon
(layers/farmland.py), the same rule as layers/farm_wetlands.py, and draws
it as a point. Also writes the kept areas as polygons to
farm_owm_water_polygons.gpkg, for the shape measures in R/shape_measures.R.

Porting to R (the analysis deliverable is R): each step has an sf or terra
equivalent.
  - water_areas(): `terra::rast(path)`, set non-water cells to NA, then
    `terra::as.polygons(r, dissolve = TRUE)` and `terra::disagg()` for one
    polygon per contiguous area, then `sf::st_as_sf()`. Check that the
    count matches rasterio's: `shapes()` joins pixels along edges only, so
    pixels that touch only at a corner are separate areas.
  - Areas touching farmland: `sf::st_filter(areas, farm, .predicate =
    sf::st_intersects)`.
  - Merge of tile overlaps: `sf::st_union()` of all tiles, then
    `sf::st_cast("POLYGON")`.
  - Representative point: `sf::st_point_on_surface()`; keep areas whose
    point is `sf::st_within()` a farm or grazing polygon.
"""

import logging
from pathlib import Path

import geopandas as gpd
import pandas as pd
import rasterio
from alidade.models import (
    BoundLayer,
    Layer,
    PythonAction,
    Rule,
    RuleRenderer,
    SimpleMarker,
    Symbol,
)
from rasterio.features import shapes
from shapely.geometry import shape

from ..palette import OWM_WATER, WHITE
from ..util import CRS
from .farmland import farmland

log = logging.getLogger(__name__)


def water_areas(mask_path: Path) -> gpd.GeoDataFrame:
    """Return every contiguous water area in one mask, in the mask's CRS.

    Water pixels (value 1) that touch along an edge form one polygon.
    """
    with rasterio.open(mask_path) as src:
        band = src.read(1)
        polygons = [
            shape(geometry)
            for geometry, _ in shapes(band, mask=band == 1, transform=src.transform)
        ]
        return gpd.GeoDataFrame(geometry=polygons, crs=src.crs)


def build_farm_owm_water(layer: BoundLayer) -> None:
    """Find contiguous OmniWaterMask water areas on farm and grazing land."""
    (farmland_layer,) = layer.inputs
    farm = gpd.read_file(farmland_layer.path).to_crs(CRS)
    farm = farm[farm["land_use"] != "water"]
    masks = sorted(layer.raw_path.parent.glob("*_OmniWaterMask_*.tif"))
    # Keep areas that touch farm or grazing land before merging, so the merge
    # handles tens of thousands of polygons rather than about a million; any
    # area whose representative point is on farmland touches it.
    touching = []
    for path in masks:
        areas = water_areas(path).to_crs(CRS)
        near = gpd.sjoin(areas, farm[["geometry"]], predicate="intersects")
        touching.append(areas.loc[near.index.unique()])
    tiles = pd.concat(touching)
    merged = (
        gpd.GeoDataFrame(geometry=[tiles.union_all()], crs=CRS)
        .explode(index_parts=False)
        .reset_index(drop=True)
    )
    merged["area_m2"] = merged.area.round(2)

    points = merged.set_geometry(merged.representative_point())
    joined = gpd.sjoin(points, farm[["geometry"]], predicate="within")
    on_farm = points.loc[joined.index.unique()]

    layer.path.parent.mkdir(parents=True, exist_ok=True)
    on_farm.to_file(layer.path, driver="GPKG")
    # The same areas as polygons, for the shape measures in
    # R/shape_measures.R; the map draws only the points.
    polygons_path = layer.path.with_name("farm_owm_water_polygons.gpkg")
    merged.loc[on_farm.index].to_file(polygons_path, driver="GPKG")
    log.info(
        f"farm_owm_water: {len(tiles)} water areas touching farm or grazing "
        f"land in {len(masks)} masks; {len(merged)} after merging tile "
        f"overlaps; {len(on_farm)} on farm and grazing land; polygons in "
        f"{polygons_path.name}"
    )


farm_owm_water = Layer(
    id="owm_farm_water",
    name="OmniWaterMask Water on Farm and Grazing Land",
    type="vector",
    inputs=[farmland],
    raw_file="data/derived/water_mask/water_mask_2022.vrt",
    source_description="Contiguous water areas, no minimum size, as points",
    source_origin="OmniWaterMask 0.7.0b1 on NAIP 2022 (0.6 m)",
    datasource="data/derived/farm_owm_water.gpkg",
    crs=CRS,
    geometry_type="Point",
    # The data keeps every area; the map draws only those of 300 m² or more.
    renderer=RuleRenderer(
        rules_key="area_m2",
        rules=[
            Rule(
                key="area_300",
                label="OmniWaterMask water, 300 m² or more",
                filter='"area_m2" >= 300',
                symbol_index=0,
            )
        ],
        symbols=[
            Symbol(
                type="marker",
                layers=[
                    SimpleMarker(
                        color=OWM_WATER,
                        outline_color=WHITE,
                        outline_width=0.2,
                        size=1.0,
                    )
                ],
            )
        ],
    ),
    action=PythonAction(fn=build_farm_owm_water),
)
