"""
Run OmniWaterMask on NAIP tiles and write one water mask per tile.

Usage:
    uv run python tools/owm.py <output dir> <tile.tif> [<tile.tif> ...]

Each mask is a single-band Byte GeoTIFF on its tile's grid (0 = non-water,
1 = water), named `<tile stem>_OmniWaterMask_<version>.tif`.
Skip tiles whose mask already exists, so a rerun continues after a failure.

OmniWaterMask downloads Overture vectors for each tile at run time and
caches them in data/cache/omniwatermask/.
https://github.com/DPIRD-DMA/OmniWaterMask
"""

import argparse
import logging
import sys
from pathlib import Path

from omniwatermask import make_water_mask

log = logging.getLogger(__name__)


def main() -> None:
    """Parse the output directory and tile paths, then write the masks."""
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[1])
    parser.add_argument("output_dir", type=Path, help="directory for the masks")
    parser.add_argument("tiles", type=Path, nargs="+", help="NAIP GeoTIFFs")
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.INFO, format="%(levelname)s [%(asctime)s] %(message)s"
    )
    log.info(f"Writing water masks for {len(args.tiles)} tiles to {args.output_dir}")
    # returns a path for every tile that has a mask
    masks = make_water_mask(
        scene_paths=args.tiles,
        # NAIP bands are red, green, blue, NIR.
        band_order=[1, 2, 3, 4],
        output_dir=args.output_dir,
        overwrite=False,
        cache_dir=Path("data/cache/omniwatermask"),
    )
    # exit if any masks are missing
    done = {Path(mask).name.split("_OmniWaterMask_")[0] for mask in masks}
    missing = [tile.name for tile in args.tiles if tile.stem not in done]
    if missing:
        sys.exit(f"No water mask for {len(missing)} tiles: {', '.join(missing)}")
    log.info(f"{len(masks)} water masks in {args.output_dir}")


if __name__ == "__main__":
    main()
