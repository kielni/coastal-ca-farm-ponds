"""
Download the NAIP 2016, 2018 and 2020 tiles ca_m_3712246_ne to compare with
the 2022 imagery.

The 2018 tile is the one with the most ponds of all three source classes
(tools/rank_naip_tiles.py; TODO.md "NAIP time series"), and the same
quarter quad as the 2022 tile behind the speck maps. The 2016 and 2020 tiles
cover the same quarter quad. It's a one-off download for review, not part of
the targets pipeline.

Source: the Planetary Computer NAIP collection (all three EPSG:26910, 0.6 m,
4 bands red, green, blue, NIR; about 440 MB each):

- 2016: STAC item `ca_m_3712246_ne_10_.6_20160619_20161004`
- 2018: STAC item `ca_m_3712246_ne_10_060_20180804_20190210`
- 2020: STAC item `ca_m_3712246_ne_10_060_20200527`

The Azure storage is free to read with a SAS token from the Planetary
Computer token API; no account is needed.
https://planetarycomputer.microsoft.com/docs/concepts/sas/

Saves each file unchanged to data/raw/naip_<year>/, writing to `.part` and
renaming on success, so a failed download never leaves a file that looks
complete. Skips each file that exists.

Usage:
    uv run python tools/naip_tiles.py
"""

import json
import logging
import shutil
import urllib.request
from pathlib import Path

from tqdm import tqdm

log = logging.getLogger(__name__)

# Local path and blob path (under naip/v002/ca/) for each year. The 2016 blob
# uses "h" in place of "060" in its name; the local name keeps the 060 pattern.
TILES = {
    2016: (
        "data/raw/naip_2016/ca_m_3712246_ne_10_060_20160619.tif",
        "2016/ca_060cm_2016/37122/m_3712246_ne_10_h_20160619.tif",
    ),
    2018: (
        "data/raw/naip_2018/ca_m_3712246_ne_10_060_20180804.tif",
        "2018/ca_060cm_2018/37122/m_3712246_ne_10_060_20180804_20190210.tif",
    ),
    2020: (
        "data/raw/naip_2020/ca_m_3712246_ne_10_060_20200527.tif",
        "2020/ca_060cm_2020/37122/m_3712246_ne_10_060_20200527.tif",
    ),
}


def download(path: Path, blob: str, token: str) -> None:
    """Download one blob to path via a .part file."""
    url = f"https://naipeuwest.blob.core.windows.net/naip/v002/ca/{blob}?{token}"
    path.parent.mkdir(parents=True, exist_ok=True)
    part = path.with_name(f"{path.name}.part")
    log.info(f"Downloading {blob} to {path}")
    with (
        urllib.request.urlopen(url) as response,
        part.open("wb") as out,
        tqdm.wrapattr(
            response,
            "read",
            total=int(response.headers["Content-Length"]),
            desc=path.name,
        ) as source,
    ):
        shutil.copyfileobj(source, out)
    part.rename(path)
    log.info(f"Wrote {path} ({path.stat().st_size / 1e6:.0f} MB)")


def main() -> None:
    """Download each tile that isn't already on disk."""
    logging.basicConfig(
        level=logging.INFO, format="%(levelname)s [%(asctime)s] %(message)s"
    )
    missing: dict[Path, str] = {}
    for year, (local, blob) in TILES.items():
        path = Path(local)
        if path.exists():
            log.info(f"{path} exists; skipping {year}")
        else:
            missing[path] = blob
    if not missing:
        return

    with urllib.request.urlopen(
        "https://planetarycomputer.microsoft.com/api/sas/v1/token/naip"
    ) as response:
        token = json.load(response)["token"]
    for path, blob in missing.items():
        download(path, blob, token)


if __name__ == "__main__":
    main()
