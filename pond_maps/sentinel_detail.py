"""
Pick the three filtered ponds for the Sentinel-2 pixel-scale detail maps
(`map_sentinel_pixels_*` in main.py).

For each target size (about 500, 2,000 and 10,000 m²), prints the filtered
ponds closest in area, whether a rainy- or dry-season Sentinel-2 water area
overlaps each, and a 300 m square extent (30 x 30 Sentinel-2 pixels)
centered on the pond's representative point, rounded to 10 m. Copy the
chosen extents into main.py; the maps keep fixed extents so they don't
change when the data does.

Reads the R pipeline's outputs (make analysis): the filtered ponds
(data/derived/pond_metrics.gpkg) and each season's Sentinel-2 water areas
(data/derived/sentinel_owm_rainy.gpkg, sentinel_owm_dry.gpkg).

Usage:
    uv run python -m pond_maps.sentinel_detail
"""

import geopandas as gpd

from .util import CRS


def pick_sentinel_detail_ponds() -> None:
    """Print candidate ponds and extents for the Sentinel-2 detail maps."""
    ponds = gpd.read_file("data/derived/pond_metrics.gpkg").to_crs(CRS)
    rainy = gpd.read_file("data/derived/sentinel_owm_rainy.gpkg").to_crs(CRS)
    dry = gpd.read_file("data/derived/sentinel_owm_dry.gpkg").to_crs(CRS)
    ponds["rainy"] = ponds.intersects(rainy.union_all())
    ponds["dry"] = ponds.intersects(dry.union_all())
    points = ponds.representative_point()
    # A 300 m square around the point, rounded to 10 m.
    x = points.x.round(-1).astype(int)
    y = points.y.round(-1).astype(int)
    ponds["xmin"] = x - 150
    ponds["ymin"] = y - 150
    ponds["xmax"] = x + 150
    ponds["ymax"] = y + 150
    for target in [500, 2000, 10000]:
        nearest = ponds.loc[(ponds["area_m2"] - target).abs().nsmallest(4).index]
        print(f"\nabout {target} m²:")
        for pond in nearest.drop(columns="geometry").to_dict("records"):
            print(
                f"  {pond['pond_id']} {pond['area_m2']:.0f} m² {pond['sources']}, "
                f"Sentinel water rainy {pond['rainy']}, dry {pond['dry']}; "
                f"extent xmin={pond['xmin']} ymin={pond['ymin']} "
                f"xmax={pond['xmax']} ymax={pond['ymax']}"
            )


if __name__ == "__main__":
    pick_sentinel_detail_ponds()
