"""
Clip the Sentinel-2 scene from 2026-04-23 to the NAIP tile ca_m_3712246_ne.

Gives a recent image of the pond review tile (TODO.md "NAIP time series") with
bands NAIP lacks: SWIR (B11) and a per-pixel scene classification (SCL:
clouds, cloud shadows, water). Sentinel-2 pixels are 10 m (B03, B08,
visual) or 20 m (B11, SCL), so a 300 m² pond covers about 3 pixels at 10 m;
the image shows context and larger ponds, not small pond outlines.

Source: Planetary Computer collection `sentinel-2-l2a` (surface reflectance),
found by STAC search over the 2018 NAIP tile footprint on 2026-04-23; one
scene, S2C_MSIL2A_20260423T184921_R113_T10SEG_20260423T230910 (15.8% cloud
over the whole scene). The Azure storage is free to read with a SAS token
from the Planetary Computer token API; no account is needed.
https://planetarycomputer.microsoft.com/dataset/sentinel-2-l2a

Reads only the tile's area from each cloud-optimized GeoTIFF and saves it
in the scene's own grid and CRS (EPSG:32610, WGS 84 / UTM zone 10N, within
about a meter of the project's EPSG:26910), not resampled, to
data/raw/sentinel_2026/<scene id>_<asset>.tif. Skips assets already saved.

Usage:
    uv run python tools/sentinel_2026.py
"""

import json
import logging
import urllib.request
from pathlib import Path

import rasterio
from rasterio.warp import transform_bounds
from rasterio.windows import from_bounds

log = logging.getLogger(__name__)

# The 2018 NAIP tile; its footprint is the area to clip.
NAIP_TILE = Path("data/raw/naip_2018/ca_m_3712246_ne_10_060_20180804.tif")
# True color, green and NIR (NDWI), SWIR, and the scene classification.
ASSETS = ["visual", "B03", "B08", "B11", "SCL"]


def search_scene(bounds_4326: tuple[float, float, float, float]) -> dict:
    """Return the one sentinel-2-l2a item over `bounds_4326` on 2026-04-23."""
    bbox = ",".join(str(value) for value in bounds_4326)
    url = (
        "https://planetarycomputer.microsoft.com/api/stac/v1/search"
        f"?collections=sentinel-2-l2a&bbox={bbox}"
        "&datetime=2026-04-23T00:00:00Z/2026-04-23T23:59:59Z"
    )
    with urllib.request.urlopen(url) as response:
        items = json.load(response)["features"]
    if len(items) != 1:
        ids = [item["id"] for item in items]
        raise RuntimeError(f"Expected one scene on 2026-04-23, found {ids}")
    return items[0]


def clip_asset(href: str, bounds: tuple[float, float, float, float], out: Path) -> None:
    """Save the part of the GeoTIFF at `href` inside `bounds` (its own CRS)."""
    with rasterio.open(href) as src:
        window = from_bounds(*bounds, transform=src.transform)
        window = window.round_offsets().round_lengths()
        data = src.read(window=window)
        profile = {
            "driver": "GTiff",
            "dtype": src.dtypes[0],
            "count": src.count,
            "crs": src.crs,
            "transform": src.window_transform(window),
            "width": data.shape[2],
            "height": data.shape[1],
            "nodata": src.nodata,
            "compress": "deflate",
        }
    # Write to .part and rename on success, so a failed read never leaves a
    # file that looks complete.
    part = out.with_name(f"{out.name}.part")
    with rasterio.open(part, "w", **profile) as dst:
        dst.write(data)
    part.rename(out)


def main() -> None:
    """Find the scene, then clip each asset to the NAIP tile."""
    logging.basicConfig(
        level=logging.INFO, format="%(levelname)s [%(asctime)s] %(message)s"
    )
    with rasterio.open(NAIP_TILE) as naip:
        naip_crs = naip.crs
        naip_bounds = tuple(naip.bounds)
    item = search_scene(transform_bounds(naip_crs, "EPSG:4326", *naip_bounds))
    scene_crs = f"EPSG:{item['properties']['proj:epsg']}"
    bounds = transform_bounds(naip_crs, scene_crs, *naip_bounds)
    log.info(
        f"Scene {item['id']}, {item['properties']['eo:cloud_cover']:.1f}% "
        f"cloud over the whole scene"
    )

    with urllib.request.urlopen(
        "https://planetarycomputer.microsoft.com/api/sas/v1/token/sentinel-2-l2a"
    ) as response:
        token = json.load(response)["token"]

    out_dir = Path("data/raw/sentinel_2026")
    out_dir.mkdir(parents=True, exist_ok=True)
    for asset in ASSETS:
        out = out_dir / f"{item['id']}_{asset}.tif"
        if out.exists():
            log.info(f"{out} exists; skipping")
            continue
        href = f"{item['assets'][asset]['href']}?{token}"
        clip_asset(href, bounds, out)
        log.info(f"Wrote {out} ({out.stat().st_size / 1e6:.1f} MB)")


if __name__ == "__main__":
    main()
