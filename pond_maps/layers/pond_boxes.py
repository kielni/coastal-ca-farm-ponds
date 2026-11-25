"""
Pond bounding boxes and pond id labels, for reviewing pond candidates in
NAIP 2018 and 2022 imagery (TODO.md "plan to compare 2018 and 2022 NAIP").

Draws each pond's bounding box rather than its outline. The two years can
be offset by a few meters, and an exact outline drawn on offset imagery
hides the water edge it should show; a box marks where to look and leaves
the pond and its edge in view in both years.

  - `nwi_pond_boxes`: NWI farm ponds and lakes (layers/farm_wetlands.py),
    dotted cyan.
  - `owm_300_boxes`: OmniWaterMask areas of 300 m² or more (OWM-300;
    R/shape_measures.R writes data/derived/owm_300_shapes.gpkg), yellow.
  - Where a cyan and a yellow box overlap, both datasets map the pond.
  - `pond_id_labels`: the farm_pond_sources points inside the 2018 tile,
    labeled with `pond_id`, so a pond on screen matches a row in the
    ratings file and the attribute table lists only ponds to review.
"""

import logging

import geopandas as gpd
import rasterio
from alidade.color import Color
from alidade.models import (
    BoundLayer,
    Label,
    Layer,
    PythonAction,
    SimpleFill,
    SimpleMarker,
    SingleSymbol,
    Symbol,
)
from shapely.geometry import box

from ..palette import BOX_NWI, BOX_OWM, POND_ID_LABEL, TRANSPARENT
from ..util import CRS
from .farm_pond_sources import farm_pond_sources
from .farm_wetlands import farm_wetlands
from .owm_300_shapes import owm_300_shapes

log = logging.getLogger(__name__)


def build_pond_boxes(layer: BoundLayer) -> None:
    """Replace each input polygon with its bounding box."""
    (polygons_layer,) = layer.inputs
    polygons = gpd.read_file(polygons_layer.path).to_crs(CRS)
    boxes = polygons.set_geometry(polygons.envelope)
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    boxes.to_file(layer.path, driver="GPKG")
    log.info(f"{layer.id}: wrote {len(boxes)} boxes")


def box_renderer(color: Color, outline_style: str) -> SingleSymbol:
    """Return an unfilled rectangle renderer in `color` and `outline_style`."""
    return SingleSymbol(
        symbol=Symbol(
            type="fill",
            layers=[
                SimpleFill(
                    color=TRANSPARENT,
                    outline_color=color,
                    outline_style=outline_style,
                    outline_width=0.6,
                )
            ],
        )
    )


nwi_pond_boxes = Layer(
    id="nwi_pond_boxes",
    name="NWI ponds (bounding box)",
    type="vector",
    inputs=[farm_wetlands],
    datasource="data/derived/nwi_pond_boxes.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    # Dotted and drawn above the solid OWM-300 boxes, so where the two
    # coincide, both show.
    renderer=box_renderer(BOX_NWI, "dot"),
    action=PythonAction(fn=build_pond_boxes),
)

owm_300_boxes = Layer(
    id="owm_300_boxes",
    name="OmniWaterMask 300 m² or more (bounding box)",
    type="vector",
    inputs=[owm_300_shapes],
    datasource="data/derived/owm_300_boxes.gpkg",
    crs=CRS,
    geometry_type="Polygon",
    renderer=box_renderer(BOX_OWM, "solid"),
    action=PythonAction(fn=build_pond_boxes),
)


def build_pond_id_labels(layer: BoundLayer) -> None:
    """Keep the farm_pond_sources points inside the NAIP 2018 tile."""
    (ponds_layer,) = layer.inputs
    ponds = gpd.read_file(ponds_layer.path).to_crs(CRS)
    with rasterio.open(layer.raw_path) as src:
        footprint = box(*src.bounds)
    inside = ponds[ponds.within(footprint)]
    layer.path.parent.mkdir(parents=True, exist_ok=True)
    inside.to_file(layer.path, driver="GPKG")
    by_source = inside["source"].value_counts()
    log.info(
        f"pond_id_labels: {len(inside)} of {len(ponds)} ponds inside the "
        f"2018 tile: {by_source.get('both', 0)} both, "
        f"{by_source.get('nwi_only', 0)} NWI only, "
        f"{by_source.get('owm_only', 0)} OmniWaterMask only"
    )


# The farm_pond_sources points inside the 2018 tile only, so the attribute
# table lists just the ponds to review; no marker, so only the label shows
# and the pond stays in view.
pond_id_labels = Layer(
    id="pond_id_labels",
    name="Pond ids (2018 tile)",
    type="vector",
    inputs=[farm_pond_sources],
    raw_file="data/raw/naip_2018/ca_m_3712246_ne_10_060_20180804.tif",
    datasource="data/derived/pond_id_labels.gpkg",
    crs=CRS,
    geometry_type="Point",
    renderer=SingleSymbol(
        symbol=Symbol(
            type="marker",
            layers=[
                SimpleMarker(color=TRANSPARENT, outline_color=TRANSPARENT, size=0.1)
            ],
        )
    ),
    label=Label(field="pond_id", color=POND_ID_LABEL),
    action=PythonAction(fn=build_pond_id_labels),
)
