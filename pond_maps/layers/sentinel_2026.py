"""
Sentinel-2 true color from 2026-04-23 over NAIP tile ca_m_3712246_ne, to
compare a recent spring image with NAIP 2018 and 2022 (TODO.md "NAIP time
series").

tools/sentinel_2026.py clips the scene's `visual` asset (10 m, red, green,
blue) to the tile; this layer only draws it. The file keeps the scene's CRS,
EPSG:32610 (WGS 84 / UTM zone 10N), within about a meter of the project's
EPSG:26910, so QGIS overlays it without visible shift.
"""

from alidade.models import Layer, MultibandColorRenderer

sentinel_2026_true_color = Layer(
    id="sentinel_2026_true_color",
    name="Sentinel-2 2026-04-23 (true color, 10 m)",
    type="raster",
    datasource=(
        "data/raw/sentinel_2026/"
        "S2C_MSIL2A_20260423T184921_R113_T10SEG_20260423T230910_visual.tif"
    ),
    provider="gdal",
    crs="EPSG:32610",
    renderer=MultibandColorRenderer(red_band=1, green_band=2, blue_band=3),
)
