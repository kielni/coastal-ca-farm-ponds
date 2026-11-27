from alidade.models import Extent, Map

from .layers.cities import cities
from .layers.coastal_watersheds import coastal_watersheds
from .layers.counties import counties
from .layers.farm_overture_water import farm_overture_water
from .layers.farm_owm_water import farm_owm_water
from .layers.farm_pond_sources import farm_pond_sources
from .layers.farmland import farmland
from .layers.farmland_buffer import farmland_buffer
from .layers.naip_years import (
    naip_2016_cir,
    naip_2016_true_color,
    naip_2018_cir,
    naip_2018_true_color,
    naip_2020_cir,
    naip_2020_true_color,
)
from .layers.nhd_flowlines import nhd_flowlines
from .layers.owm_300_shapes import owm_300_shapes
from .layers.owm_specks import (
    farmland_outline,
    naip_cir,
    naip_false_color,
    naip_true_color,
    non_farmland,
    owm_specks,
    owm_specks_300,
)
from .layers.pond_boxes import nwi_pond_boxes, owm_300_boxes, pond_id_labels
from .layers.sentinel import (
    filtered_ponds,
    naip_2022_true_color,
    sentinel_dry_true_color,
    sentinel_owm_dry,
    sentinel_owm_rainy,
    sentinel_pond_sources,
    sentinel_rainy_true_color,
)
from .layers.sentinel_2026 import sentinel_2026_true_color
from .layers.study_area_box import study_area_box
from .layers.study_area_limits import study_area_limits
from .layers.watersheds import watersheds
from .util import CRS, EXTENT

map_study_area = Map(
    id="pond_maps",
    title="Farm Ponds",
    crs=CRS,
    extent=EXTENT,
    layers=[
        cities,
        study_area_limits,
        study_area_box,
        counties,
        watersheds,
        farmland,
        coastal_watersheds,
    ],
)

map_wetlands = Map(
    id="pond_maps",
    title="Farm Ponds",
    crs=CRS,
    # No extent: alidade fits the map to the visible layers (the coastal
    # zone) plus 5% padding, instead of the full two-county EXTENT. The
    # coastal zone runs northwest to southeast, leaving the top right empty
    # for the legend.
    legend_loc="upper right",
    # Wetlands in full color on top; muted farmland and the coastal zone
    # (coastline and eastern ridge limit) plus north/south limits as context.
    layers=[
        farm_pond_sources,
        study_area_limits,
        coastal_watersheds,
        # Hidden; listed so alidade-build builds them: farmland_buffer for
        # the NAIP download, farm_overture_water for the R pipeline,
        # farm_owm_water (already drawn in farm_pond_sources) for both, and
        # the pond boxes and ids for map_naip_2018_2022.
        farmland_buffer,
        farm_overture_water,
        farm_owm_water.model_copy(update={"visible": False}),
        nwi_pond_boxes.model_copy(update={"visible": False}),
        owm_300_boxes.model_copy(update={"visible": False}),
        pond_id_labels.model_copy(update={"visible": False}),
    ],
)

# OmniWaterMask water areas by size over NAIP tile ca_m_3712246_ne, to help
# choose the minimum pond size (TODO.md "water size distributions"). Open
# pond_maps/output/project.qgs in QGIS and zoom to about 1:1000 to see
# single 0.6 m pixels; toggle false color to tell shadows from water.
map_specks = Map(
    id="specks",
    title="OmniWaterMask Water Areas by Size",
    crs=CRS,
    # Footprint of the NAIP tile (gdalinfo).
    extent=Extent(xmin=560670, ymin=4129560, xmax=566658, ymax=4136940, crs=CRS),
    layers=[owm_specks, naip_false_color, naip_true_color],
)

# The same tile, showing only water areas of 300 m² or more.
map_specks_300 = map_specks.model_copy(
    update={
        "id": "specks_300",
        "title": "OmniWaterMask Water Areas of 300 m² or More",
        "layers": [owm_specks_300, naip_false_color, naip_true_color],
    }
)

# 500 m detail of the same tile: the square on farm or grazing land with the
# most small water areas (under 40 m², the smallest mapped Overture pond,
# used as a reference size, not a cutoff), 138 of them, from
# find_speck_window() in claude.py (500 m grid aligned to the tile corner,
# 2026-11-14). The whole square is one FMMP Grazing Land polygon.
map_speck_detail = Map(
    id="speck_detail",
    title="OmniWaterMask Water Areas, 500 m Detail",
    crs=CRS,
    extent=Extent(xmin=560670, ymin=4136060, xmax=561170, ymax=4136560, crs=CRS),
    # Shading sits above the imagery and below the specks and outlines.
    layers=[
        owm_specks,
        farmland_outline,
        non_farmland,
        naip_false_color,
        naip_true_color,
    ],
)

# The same 500 m square, showing only water areas of 300 m² or more.
map_speck_detail_300 = map_speck_detail.model_copy(
    update={
        "id": "speck_detail_300",
        "title": "OmniWaterMask Water Areas of 300 m² or More, 500 m Detail",
        "layers": [owm_specks_300, *map_speck_detail.layers[1:]],
    }
)


def cir_version(speck_map: Map) -> Map:
    """Return a copy of a speck map drawn over color infrared NAIP only."""
    layers = [
        layer
        for layer in speck_map.layers
        if layer not in (naip_false_color, naip_true_color)
    ]
    return speck_map.model_copy(
        update={
            "id": f"{speck_map.id}_cir",
            "title": f"{speck_map.title} (Color Infrared)",
            "layers": [*layers, naip_cir],
        }
    )


# OWM-300 areas on the speck tile, outlined by the share left after a 5 m
# opening, to check whether shape tells ponds from creeks.
map_owm_300_shapes = map_specks.model_copy(
    update={
        "id": "owm_300_shapes",
        "title": "OWM-300 by Share Left After 5 m Opening",
        "layers": [owm_300_shapes, naip_false_color, naip_true_color],
    }
)

# Pond candidates on tile ca_m_3712246_ne in NAIP 2022 (May), 2020 (May),
# 2018 (August) and 2016 (June), to tell ponds, which stay put, from tree
# shadows, which move with the sun (TODO.md "plan to compare 2018 and 2022 NAIP"). Review in QGIS
# (pond_maps/output/project.qgs): toggle the imagery layers to compare years.
map_naip_2018_2022 = Map(
    id="naip_2018_2022",
    title="Pond Candidates in NAIP 2016 to 2022",
    crs=CRS,
    # Footprint of the 2018 tile (STAC item
    # ca_m_3712246_ne_10_060_20180804_20190210), about 50 m inside the 2022
    # tile on each side.
    extent=Extent(xmin=560718, ymin=4129608, xmax=566610, ymax=4136892, crs=CRS),
    # Only 2022 true color shows at first.
    layers=[
        pond_id_labels,
        nwi_pond_boxes,
        owm_300_boxes,
        sentinel_2026_true_color.model_copy(update={"visible": False}),
        naip_2020_true_color.model_copy(update={"visible": False}),
        naip_2020_cir.model_copy(update={"visible": False}),
        naip_2018_true_color.model_copy(update={"visible": False}),
        naip_2018_cir.model_copy(update={"visible": False}),
        naip_2016_true_color.model_copy(update={"visible": False}),
        naip_2016_cir.model_copy(update={"visible": False}),
        naip_true_color,
        naip_cir.model_copy(update={"visible": False}),
    ],
)

# Filtered ponds by whether Sentinel-2 OmniWaterMask water overlaps them, in
# the style of map_wetlands.
map_sentinel = Map(
    id="sentinel",
    title="Filtered Ponds and Sentinel-2 Water",
    crs=CRS,
    # No extent: fit to the visible layers, as map_wetlands does.
    legend_loc="upper right",
    layers=[
        sentinel_pond_sources,
        study_area_limits,
        coastal_watersheds,
        # Hidden; listed so alidade-build builds the hole-free pond outlines
        # the detail maps draw.
        filtered_ponds.model_copy(update={"visible": False}),
    ],
)

# Pixel-scale detail: three filtered ponds of about 500, 2,000 and
# 10,000 m², each centered in a 300 m square (30 x 30 Sentinel-2 pixels) so
# all three share one scale, from pick_sentinel_detail_ponds() in
# pond_maps/sentinel_detail.py (2026-11-27). The 489 m² pond is mapped by
# NAIP and NWI but Sentinel finds no water; the 2,045 m² pond holds
# Sentinel water in the rainy season only; the 10,598 m² pond in both
# seasons. Toggle NAIP 2022 to see the pond at 0.6 m and the dry-season
# image to compare.
map_sentinel_pixels_500 = Map(
    id="sentinel_pixels_500",
    title="Sentinel-2 Pixels: 489 m² Pond (p_571300_4097840)",
    crs=CRS,
    extent=Extent(xmin=571150, ymin=4097690, xmax=571450, ymax=4097990, crs=CRS),
    layers=[
        filtered_ponds,
        sentinel_owm_rainy,
        sentinel_owm_dry,
        sentinel_rainy_true_color,
        sentinel_dry_true_color.model_copy(update={"visible": False}),
        naip_2022_true_color.model_copy(update={"visible": False}),
    ],
)
map_sentinel_pixels_2000 = map_sentinel_pixels_500.model_copy(
    update={
        "id": "sentinel_pixels_2000",
        "title": "Sentinel-2 Pixels: 2,045 m² Pond (p_555550_4133670)",
        "extent": Extent(xmin=555400, ymin=4133520, xmax=555700, ymax=4133820, crs=CRS),
    }
)
map_sentinel_pixels_10000 = map_sentinel_pixels_500.model_copy(
    update={
        "id": "sentinel_pixels_10000",
        "title": "Sentinel-2 Pixels: 10,598 m² Pond (p_554940_4131720)",
        "extent": Extent(xmin=554790, ymin=4131570, xmax=555090, ymax=4131870, crs=CRS),
    }
)

# Filtered ponds over NHD flowlines by stream type, to review which ponds
# lie on or next to a mapped stream (TODO.md "stream lines from NHD").
map_streams = Map(
    id="streams",
    title="Filtered Ponds and NHD Flowlines",
    crs=CRS,
    # No extent: fit to the visible layers, as map_wetlands does.
    legend_loc="upper right",
    layers=[filtered_ponds, nhd_flowlines, study_area_limits, coastal_watersheds],
)

sentinel_maps = [
    map_sentinel,
    map_sentinel_pixels_500,
    map_sentinel_pixels_2000,
    map_sentinel_pixels_10000,
]

speck_maps = [
    map_specks,
    map_specks_300,
    map_speck_detail,
    map_speck_detail_300,
    map_owm_300_shapes,
]

maps = [
    map_study_area,
    map_wetlands,
    map_naip_2018_2022,
    map_streams,
    *sentinel_maps,
    *speck_maps,
    *[cir_version(speck_map) for speck_map in speck_maps],
]
# make build only builds the layers of spec and writes only spec to
# output/project.qgs; map_wetlands holds farm_owm_water, which also writes
# the OWM-300 polygons. Set to map_naip_2018_2022 for the 2018 review in
# QGIS; set back to map_wetlands to rebuild the pond layers. Set to
# map_sentinel to build sentinel_pond_sources.
spec = map_sentinel
