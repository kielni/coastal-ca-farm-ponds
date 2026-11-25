"""
Rank NAIP 2018 tiles by how many farm ponds of each source they hold.

Picks a NAIP 2018 tile to compare with the May 2022 imagery: the 2018 tiles
were flown in August and September, so tree shadows fall differently, while
ponds stay put (TODO.md "NAIP time series"). A useful tile holds ponds of all
three classes in data/derived/farm_pond_sources.gpkg (pond_maps layer
farm_pond_sources): NWI only, OmniWaterMask only (300 m² or more), and both.

Reads the 2018 tile footprints from the Planetary Computer STAC API,
collection `naip`, over the bounds of the 2022 tiles (data/raw/naip_tiles.gpkg),
counts the pond points inside each footprint, and logs the top 5 tiles ranked
by the smallest of the three counts, then by the total.
https://planetarycomputer.microsoft.com/dataset/naip

Usage:
    uv run python tools/rank_naip_tiles.py
"""

import json
import logging
import urllib.request

import geopandas as gpd

log = logging.getLogger(__name__)

SOURCES = ["nwi_only", "owm_only", "both"]
# NAD83 / UTM zone 10N, the project CRS (pond_maps/util.py), in meters.
CRS = "EPSG:26910"


def naip_2018_tiles() -> gpd.GeoDataFrame:
    """Return the NAIP 2018 tile footprints over the 2022 tile bounds."""
    xmin, ymin, xmax, ymax = (
        gpd.read_file("data/raw/naip_tiles.gpkg").to_crs("EPSG:4326").total_bounds
    )
    url = (
        "https://planetarycomputer.microsoft.com/api/stac/v1/search"
        f"?collections=naip&bbox={xmin},{ymin},{xmax},{ymax}"
        "&datetime=2018-01-01/2018-12-31&limit=200"
    )
    # gpd.read_file(url) first sends a Range request, which the STAC API
    # answers with 502, so fetch the GeoJSON directly.
    with urllib.request.urlopen(url) as response:
        features = json.load(response)["features"]
    if len(features) == 200:
        log.warning("200 tiles returned, the STAC page limit; some may be missing")
    tiles = gpd.GeoDataFrame.from_features(features, crs="EPSG:4326").to_crs(CRS)
    tiles["id"] = [feature["id"] for feature in features]
    return tiles


def main() -> None:
    """Count ponds by source in each NAIP 2018 tile and log the top 5."""
    logging.basicConfig(
        level=logging.INFO, format="%(levelname)s [%(asctime)s] %(message)s"
    )
    tiles = naip_2018_tiles()
    log.info(f"{len(tiles)} NAIP 2018 tiles over the study area")

    ponds = gpd.read_file("data/derived/farm_pond_sources.gpkg").to_crs(CRS)
    # Adjacent tiles overlap, so a pond near an edge counts in both.
    joined = gpd.sjoin(ponds, tiles[["id", "datetime", "geometry"]], predicate="within")
    counts = (
        joined.groupby(["id", "source"])
        .size()
        .unstack(fill_value=0)
        .reindex(columns=SOURCES, fill_value=0)
    )
    counts["min"] = counts[SOURCES].min(axis=1)
    counts["total"] = counts[SOURCES].sum(axis=1)
    dates = tiles.set_index("id")["datetime"].astype(str).str[:10]
    counts["date"] = dates.reindex(counts.index)
    top = counts.sort_values(["min", "total"], ascending=False).head(5)
    log.info(f"Top 5 tiles by smallest class count, then total:\n{top.to_string()}")


if __name__ == "__main__":
    main()
