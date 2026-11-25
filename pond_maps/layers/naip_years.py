"""
NAIP 2016, 2018 and 2020 imagery for tile ca_m_3712246_ne, to compare with
the 2022 tile (`naip_true_color` and `naip_cir` in layers/owm_specks.py) and
tell shadows from ponds (TODO.md "NAIP time series").

tools/naip_tiles.py downloads the tiles (flown 2016-06-19, 2018-08-04 and
2020-05-27; EPSG:26910, 0.6 m, bands red, green, blue, NIR); these layers
only draw them.
"""

from alidade.models import Layer, MultibandColorRenderer

from ..util import CRS

naip_2018_true_color = Layer(
    id="naip_2018_true_color",
    name="NAIP 2018 (true color)",
    type="raster",
    datasource="data/raw/naip_2018/ca_m_3712246_ne_10_060_20180804.tif",
    provider="gdal",
    crs=CRS,
    renderer=MultibandColorRenderer(red_band=1, green_band=2, blue_band=3),
)

# NIR, red, green: water is dark in NIR and vegetation bright, so tree
# shadows stand apart from water.
naip_2018_cir = naip_2018_true_color.model_copy(
    update={
        "id": "naip_2018_cir",
        "name": "NAIP 2018 (color infrared)",
        "renderer": MultibandColorRenderer(red_band=4, green_band=1, blue_band=2),
    }
)

naip_2016_true_color = naip_2018_true_color.model_copy(
    update={
        "id": "naip_2016_true_color",
        "name": "NAIP 2016 (true color)",
        "datasource": "data/raw/naip_2016/ca_m_3712246_ne_10_060_20160619.tif",
    }
)
naip_2016_cir = naip_2018_cir.model_copy(
    update={
        "id": "naip_2016_cir",
        "name": "NAIP 2016 (color infrared)",
        "datasource": naip_2016_true_color.datasource,
    }
)

naip_2020_true_color = naip_2018_true_color.model_copy(
    update={
        "id": "naip_2020_true_color",
        "name": "NAIP 2020 (true color)",
        "datasource": "data/raw/naip_2020/ca_m_3712246_ne_10_060_20200527.tif",
    }
)
naip_2020_cir = naip_2018_cir.model_copy(
    update={
        "id": "naip_2020_cir",
        "name": "NAIP 2020 (color infrared)",
        "datasource": naip_2020_true_color.datasource,
    }
)
