"""
Every OmniWaterMask water area on one NAIP tile, outlined by size, to help
choose the minimum pond size (TODO.md "water size distributions").

Tile `ca_m_3712246_ne` (around La Honda) has 21.8 km² of farm and grazing
land, the third most of the 45 tiles, and the most water areas of the five
tiles with the most farmland: 11,418, of which 8,914 are under 10 m²
(November 2026). Keeps every contiguous area, with no minimum, and its
area (`area_m2`).

Also defines the NAIP layers for the same tile (true and false color) and
an outline-only copy of the farmland layer, for maps that show the specks
over the imagery.
"""

import logging

import geopandas as gpd
import rasterio
from alidade.color import Color
from alidade.models import (
    BoundLayer,
    Layer,
    MultibandColorRenderer,
    PythonAction,
    Rule,
    RuleRenderer,
    SimpleFill,
    SingleSymbol,
    Symbol,
)
from shapely.geometry import box

from ..palette import (
    NON_FARMLAND_SHADE,
    SPECK_100,
    SPECK_300,
    SPECK_500,
    SPECK_1000,
    SPECK_LARGEST,
    TRANSPARENT,
    WHITE,
)
from ..util import CRS
from .farm_owm_water import water_areas
from .farmland import farmland

log = logging.getLogger(__name__)

SPECK_TILE = "ca_m_3712246_ne_10_060_20220519"


def build_owm_specks(layer: BoundLayer) -> None:
    """Polygonize one tile's water mask with no minimum area."""
    areas = water_areas(layer.raw_path).to_crs(CRS)
    areas["area_m2"] = areas.area.round(2)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    areas.to_file(layer.path, driver="GPKG")
    large = (areas["area_m2"] >= 300).sum()
    log.info(
        f"owm_specks: {len(areas)} water areas on {SPECK_TILE}, {large} of "
        f"300 m² or more"
    )


# (rule filter, legend label, outline color); display bins only, not a
# cutoff. Outlines only, so the imagery shows through.
_SIZE_CLASSES = [
    ('"area_m2" < 100', "Under 100 m²", SPECK_100),
    ('"area_m2" >= 100 AND "area_m2" < 300', "100-300 m²", SPECK_300),
    ('"area_m2" >= 300 AND "area_m2" < 500', "300-500 m²", SPECK_500),
    ('"area_m2" >= 500 AND "area_m2" < 1000', "500-1000 m²", SPECK_1000),
    ('"area_m2" >= 1000', "1000 m² or more", SPECK_LARGEST),
]


def size_renderer(classes: list[tuple[str, str, Color]]) -> RuleRenderer:
    """Outline each size class in its color; draw no other features."""
    return RuleRenderer(
        rules_key="area_m2",
        rules=[
            Rule(key=f"size_{i}", label=label, filter=expr, symbol_index=i)
            for i, (expr, label, _) in enumerate(classes)
        ],
        symbols=[
            Symbol(
                type="fill",
                layers=[
                    SimpleFill(
                        color=TRANSPARENT, outline_color=color, outline_width=0.4
                    )
                ],
            )
            for _, _, color in classes
        ],
    )


owm_specks = Layer(
    id="owm_specks_tile",
    name="OmniWaterMask Water Areas by Size",
    type="vector",
    raw_file=f"data/derived/water_mask/{SPECK_TILE}_OmniWaterMask_0.7.0b1.tif",
    source_description="OmniWaterMask water mask for one NAIP tile",
    source_origin="OmniWaterMask 0.7.0b1 on NAIP 2022 (0.6 m)",
    datasource="data/derived/owm_specks.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=size_renderer(_SIZE_CLASSES),
    action=PythonAction(fn=build_owm_specks),
)

# Same data, drawing only the classes of 300 m² or more.
owm_specks_300 = owm_specks.model_copy(
    update={
        "id": "owm_specks_300",
        "name": "OmniWaterMask Water Areas of 300 m² or More",
        "renderer": size_renderer(_SIZE_CLASSES[2:]),
    }
)

naip_true_color = Layer(
    id="naip_true_color",
    name="NAIP 2022 (true color)",
    type="raster",
    datasource=f"data/raw/naip/{SPECK_TILE}.tif",
    provider="gdal",
    crs=CRS,
    renderer=MultibandColorRenderer(red_band=1, green_band=2, blue_band=3),
)

# NIR, red, green: water is dark in NIR and vegetation bright, so dark tree
# shadows in true color stand apart from water.
naip_false_color = naip_true_color.model_copy(
    update={
        "id": "naip_false_color",
        "name": "NAIP 2022 (false color: NIR, red, green)",
        "visible": False,
        "renderer": MultibandColorRenderer(red_band=4, green_band=1, blue_band=2),
    }
)

# The same color infrared (CIR) bands, shown, for maps drawn over CIR alone.
naip_cir = naip_false_color.model_copy(
    update={
        "id": "naip_color_infrared",
        "name": "NAIP 2022 (color infrared)",
        "visible": True,
    }
)

# Same data as farmland, drawn as outlines over the imagery.
farmland_outline = farmland.model_copy(
    update={
        "renderer": RuleRenderer(
            rules_key="land_use",
            rules=[
                Rule(
                    key="farm_or_grazing",
                    label="Farm and grazing land",
                    filter="\"land_use\" != 'water'",
                    symbol_index=0,
                )
            ],
            symbols=[
                Symbol(
                    type="fill",
                    layers=[
                        SimpleFill(
                            color=TRANSPARENT,
                            outline_color=WHITE,
                            outline_width=0.6,
                        )
                    ],
                )
            ],
        )
    }
)


def build_non_farmland(layer: BoundLayer) -> None:
    """Write the speck tile's footprint minus farm and grazing land."""
    (farmland_layer,) = layer.inputs
    with rasterio.open(layer.raw_path) as src:
        footprint = box(*src.bounds)
    farm = gpd.read_file(farmland_layer.path).to_crs(CRS)
    farm = farm[farm["land_use"] != "water"]
    outside = footprint.difference(farm.union_all())
    gdf = gpd.GeoDataFrame(geometry=[outside], crs=CRS)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    gdf.to_file(layer.path, driver="GPKG")
    log.info(
        f"non_farmland: {outside.area / 1e6:.1f} km² of {footprint.area / 1e6:.1f} "
        f"km² on {SPECK_TILE} is not farm or grazing land"
    )


# Light gray over everything that isn't farm or grazing land, so the speck
# maps show which specks the farmland rule keeps.
non_farmland = Layer(
    id="non_farmland_shade",
    name="Not farm or grazing land",
    type="vector",
    inputs=[farmland],
    raw_file=f"data/raw/naip/{SPECK_TILE}.tif",
    source_description="NAIP tile footprint, for the shaded area's extent",
    source_origin="NAIP 2022 tile footprint minus FMMP 2022 farm and grazing land",
    datasource="data/derived/non_farmland.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="fill",
            layers=[SimpleFill(color=NON_FARMLAND_SHADE, outline_color=TRANSPARENT)],
        )
    ),
    action=PythonAction(fn=build_non_farmland),
)
