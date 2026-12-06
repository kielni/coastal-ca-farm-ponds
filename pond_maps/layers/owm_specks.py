"""
Every OmniWaterMask water area on one NAIP tile, outlined by size, to help
choose the minimum pond size (TODO.md "water size distributions").

Tile `ca_m_3712246_ne` (around La Honda) has 21.8 km² of farm and grazing
land, the third most of the 45 tiles, and the most water areas of the five
tiles with the most farmland: 11,418, of which 8,914 are under 10 m²
(November 2026). Keeps every contiguous area, with no minimum, and its
area (`area_m2`).

Also defines the NAIP layers for the same tile (true color, false color and
color infrared), for maps that show the specks over the imagery.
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
    Symbol,
)
from rasterio.features import shapes
from shapely.geometry import shape

from ..palette import (
    SPECK_100,
    SPECK_300,
    SPECK_500,
    SPECK_1000,
    SPECK_LARGEST,
    TRANSPARENT,
)
from ..util import CRS

log = logging.getLogger(__name__)

SPECK_TILE = "ca_m_3712246_ne_10_060_20220519"


def build_owm_specks(layer: BoundLayer) -> None:
    """Polygonize one tile's water mask with no minimum area.

    Water pixels (value 1) that touch along an edge form one polygon.
    """
    with rasterio.open(layer.raw_path) as src:
        band = src.read(1)
        polygons = [
            shape(geometry)
            for geometry, _ in shapes(band, mask=band == 1, transform=src.transform)
        ]
        mask_crs = src.crs
    areas = gpd.GeoDataFrame(geometry=polygons, crs=mask_crs).to_crs(CRS)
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
