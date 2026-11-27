"""
Sentinel-2 water and the filtered ponds, for a study area map and
pixel-scale detail maps (TODO.md "Sentinel metrics and visualizations").

The R pipeline (R/sentinel.R, make analysis) writes the data:

  - data/derived/pond_metrics.gpkg: the filtered ponds, from NAIP 2022
    OmniWaterMask and NWI, with `pond_id`, `sources` and `area_m2`.
  - data/derived/sentinel_owm_rainy.gpkg and sentinel_owm_dry.gpkg:
    OmniWaterMask water areas of 300 m² or more on farm and grazing land,
    from Sentinel-2 on 2026-03-24 (rainy season) and 2026-10-15 (end of the
    dry season).
  - data/raw/sentinel/<season>_10SEG_rgbn.tif: the Sentinel-2 bands red,
    green, blue and NIR (10 m) for tile 10SEG, clipped to the ponds; the
    detail maps' three ponds lie in this tile. EPSG:32610 (WGS 84 / UTM
    10N), within about a meter of the project CRS.

`sentinel_pond_sources` is the only layer built here: one point per pond,
classed like layers/farm_pond_sources.py. A filtered pond and a Sentinel
water area match when they intersect, in either season, the same rule as
R's `write_sentinel_overlap()`. Sentinel water areas from both seasons that
match no filtered pond merge where they overlap, so one water area found in
both seasons is one point.
"""

import logging

import geopandas as gpd
import pandas as pd
import shapely
from alidade.color import Color
from alidade.models import (
    BoundLayer,
    Layer,
    MultibandColorRenderer,
    PythonAction,
    Rule,
    RuleRenderer,
    SimpleFill,
    SimpleMarker,
    SingleSymbol,
    Symbol,
)

from ..palette import (
    POND_BOTH,
    POND_NWI_ONLY,
    POND_OWM_ONLY,
    SENTINEL_FILTERED_POND,
    SENTINEL_WATER_DRY,
    SENTINEL_WATER_RAINY,
    TRANSPARENT,
    WHITE,
)
from ..util import CRS

log = logging.getLogger(__name__)


def outline_renderer(color: Color) -> SingleSymbol:
    """Return an unfilled polygon renderer outlined in `color`."""
    return SingleSymbol(
        symbol=Symbol(
            type="fill",
            layers=[
                SimpleFill(color=TRANSPARENT, outline_color=color, outline_width=0.6)
            ],
        )
    )


def build_filtered_pond_outlines(layer: BoundLayer) -> None:
    """Write the filtered ponds with their holes filled, for display.

    NAIP OmniWaterMask leaves small holes inside some ponds (patches it marks
    as not water, such as floating vegetation or glint); an outline symbol
    draws each hole as a ring inside the pond. Keeping each part's outer
    ring draws the pond's edge only.
    """
    ponds = gpd.read_file(layer.raw_path).to_crs(CRS)
    parts = ponds[["pond_id", "geometry"]].explode(index_parts=False)
    outer = shapely.polygons(shapely.get_exterior_ring(parts.geometry.to_numpy()))
    outlines = gpd.GeoDataFrame(
        {"pond_id": parts["pond_id"].to_numpy()}, geometry=outer, crs=CRS
    ).dissolve(by="pond_id", as_index=False)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    outlines.to_file(layer.path, driver="GPKG")
    log.info(f"filtered_ponds: wrote {len(outlines)} pond outlines without holes")


# Drawn from a display copy with holes filled; the R output keeps its holes.
filtered_ponds = Layer(
    id="filtered_ponds",
    name="Filtered ponds (NAIP 2022, NWI)",
    type="vector",
    raw_file="data/derived/pond_metrics.gpkg",
    source_description="Ponds that pass the pond rule, outer outline only",
    source_origin="R/metrics.R on NAIP 2022 OmniWaterMask and NWI",
    datasource="data/derived/filtered_pond_outlines.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=outline_renderer(SENTINEL_FILTERED_POND),
    action=PythonAction(fn=build_filtered_pond_outlines),
)

sentinel_owm_rainy = Layer(
    id="sentinel_owm_rainy",
    name="Sentinel-2 water, rainy season (2026-03-24)",
    type="vector",
    source_description="OmniWaterMask water areas of 300 m² or more",
    source_origin="R/sentinel.R, OmniWaterMask 0.7.0b1 on Sentinel-2 (10 m)",
    datasource="data/derived/sentinel_owm_rainy.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=outline_renderer(SENTINEL_WATER_RAINY),
)

sentinel_owm_dry = sentinel_owm_rainy.model_copy(
    update={
        "id": "sentinel_owm_dry",
        "name": "Sentinel-2 water, dry season (2026-10-15)",
        "datasource": "data/derived/sentinel_owm_dry.gpkg",
        "renderer": outline_renderer(SENTINEL_WATER_DRY),
    }
)

# 2nd to 98th percentile stretch: the bands hold 16-bit reflectance, so a
# min-max stretch would leave the image dark.
sentinel_rainy_true_color = Layer(
    id="sentinel_rainy_true_color",
    name="Sentinel-2 2026-03-24 (true color, 10 m)",
    type="raster",
    datasource="data/raw/sentinel/rainy_10SEG_rgbn.tif",
    provider="gdal",
    crs="EPSG:32610",
    renderer=MultibandColorRenderer(
        red_band=1, green_band=2, blue_band=3, stretch="cumulative_cut"
    ),
)

sentinel_dry_true_color = sentinel_rainy_true_color.model_copy(
    update={
        "id": "sentinel_dry_true_color",
        "name": "Sentinel-2 2026-10-15 (true color, 10 m)",
        "datasource": "data/raw/sentinel/dry_10SEG_rgbn.tif",
    }
)

naip_2022_true_color = Layer(
    id="naip_2022_mosaic_true_color",
    name="NAIP 2022 (true color, 0.6 m)",
    type="raster",
    datasource="data/raw/naip/naip_2022.vrt",
    provider="gdal",
    crs=CRS,
    renderer=MultibandColorRenderer(red_band=1, green_band=2, blue_band=3),
)


def build_sentinel_pond_sources(layer: BoundLayer) -> None:
    """Class each filtered pond and each unmatched Sentinel water area by
    whether a filtered pond and Sentinel water both map it.
    """
    ponds_layer, rainy_layer, dry_layer = layer.inputs
    # The R output itself, holes included; the ponds layer draws a filled copy.
    ponds = gpd.read_file(ponds_layer.raw_path).to_crs(CRS)
    water = pd.concat(
        [
            gpd.read_file(rainy_layer.path).to_crs(CRS),
            gpd.read_file(dry_layer.path).to_crs(CRS),
        ],
        ignore_index=True,
    )
    has_water = ponds.intersects(water.union_all())
    pond_points = gpd.GeoDataFrame(
        {
            "pond_id": ponds["pond_id"],
            "source": has_water.map({True: "both", False: "pond_only"}),
            "area_m2": ponds["area_m2"],
        },
        geometry=ponds.representative_point(),
        crs=CRS,
    )
    # Sentinel water areas that match no filtered pond, merged across seasons.
    unmatched = water[~water.intersects(ponds.union_all())]
    merged = gpd.GeoDataFrame(geometry=[unmatched.union_all()], crs=CRS).explode(
        index_parts=False
    )
    sentinel_points = gpd.GeoDataFrame(
        {
            "pond_id": None,
            "source": "sentinel_only",
            "area_m2": merged.area.round(2).to_numpy(),
        },
        geometry=merged.representative_point().to_numpy(),
        crs=CRS,
    )
    points = pd.concat([pond_points, sentinel_points], ignore_index=True)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    points.to_file(layer.path, driver="GPKG")
    by_source = points["source"].value_counts()
    log.info(
        f"sentinel_pond_sources: {by_source.get('both', 0)} both, "
        f"{by_source.get('pond_only', 0)} filtered pond only, "
        f"{by_source.get('sentinel_only', 0)} Sentinel-2 only"
    )


# (source value, legend label, marker color, QGIS marker shape), in the
# colors and shapes of layers/farm_pond_sources.py; listed bottom to top in
# draw order so the single-source points draw over the matched ones.
_CLASSES = [
    ("both", "Filtered pond and Sentinel-2 water", POND_BOTH, "cross_fill"),
    ("pond_only", "Filtered pond only", POND_NWI_ONLY, "square"),
    (
        "sentinel_only",
        "Sentinel-2 water only (300 m² or more)",
        POND_OWM_ONLY,
        "triangle",
    ),
]

sentinel_pond_sources = Layer(
    id="sentinel_pond_sources",
    name="Filtered Ponds and Sentinel-2 Water",
    type="vector",
    inputs=[filtered_ponds, sentinel_owm_rainy, sentinel_owm_dry],
    datasource="data/derived/sentinel_pond_sources.gpkg",
    crs=CRS,
    geometry_type="Point",
    renderer=RuleRenderer(
        rules_key="source",
        rules=[
            Rule(
                key=f"source_{value}",
                label=label,
                filter=f"\"source\" = '{value}'",
                symbol_index=i,
            )
            for i, (value, label, _, _) in enumerate(_CLASSES)
        ],
        symbols=[
            Symbol(
                type="marker",
                layers=[
                    SimpleMarker(
                        name=shape,
                        color=color,
                        outline_color=WHITE,
                        outline_width=0.2,
                        size=2.0,
                    )
                ],
            )
            for _, _, color, shape in _CLASSES
        ],
    ),
    action=PythonAction(fn=build_sentinel_pond_sources),
)
