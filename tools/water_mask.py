"""
Run OmniWaterMask on NAIP tiles and write one water mask per tile.

A thin runner with no analysis logic, called from the R targets pipeline
(`water_masks()` in R/water_mask.R, target `water_mask_files` in _targets.R);
the pipeline downloads the tiles before it (R/naip.R) and builds the mask
mosaic after it. OmniWaterMask is a Python library, so this step can't run
in R.

Usage:
    uv run python tools/water_mask.py <output dir> <tile.tif> [<tile.tif> ...]

Each mask is a single-band Byte GeoTIFF on its tile's grid (0 = non-water,
1 = water), named `<tile stem>_OmniWaterMask_<version>.tif`. Skips tiles
whose mask already exists, so a rerun continues after a failure.
OmniWaterMask downloads Overture vectors for each tile at run time and
caches them in data/cache/omniwatermask/.
https://github.com/DPIRD-DMA/OmniWaterMask
"""

import argparse
import logging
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
    masks = make_water_mask(
        scene_paths=args.tiles,
        # NAIP bands are red, green, blue, NIR.
        band_order=[1, 2, 3, 4],
        output_dir=args.output_dir,
        overwrite=False,
        cache_dir=Path("data/cache/omniwatermask"),
    )
    # make_water_mask() logs and skips a tile whose vector data fails to
    # download, so a short list means some tiles have no mask.
    log.info(f"Wrote {len(masks)} of {len(args.tiles)} water masks")


if __name__ == "__main__":
    main()
