#!/bin/bash
# Preview a raster or vector dataset as a PNG and open it in macOS Preview,
# which supplies zoom and scrolling.
#
# Usage: tools/preview.sh <file> <out.png>
#
# Raster (anything gdalinfo reads): cuts one full-resolution window, at most
# 2048 x 2048 pixels, from the center of the raster.
#   - 3+ bands: bands 1-3 as RGB; 1-2 bands: band 1 as gray
#   - Byte data (NAIP) as is; other types stretched min-max to 0-255
#
# Vector (anything ogrinfo reads): draws every layer's features black on
# white, sized so the longer side is 4096 pixels. Fills every pixel a
# feature touches, so narrow polygons and lines stay visible.
#
# Requires the GDAL command-line tools (gdalinfo, gdal_translate, ogrinfo,
# gdal_rasterize) and jq on the PATH, for example from Homebrew
# (brew install gdal jq). These are system installs, not R or Python
# dependencies, so DESCRIPTION and pyproject.toml don't record them.

set -euo pipefail

# Don't write .aux.xml sidecar files next to the PNG.
export GDAL_PAM_ENABLED=NO

if [ $# -ne 2 ]; then
  echo "Usage: $0 <file> <out.png>" >&2
  exit 1
fi
file=$1
out=$2

if [ ! -f "$file" ]; then
  echo "preview: file not found: $file" >&2
  exit 1
fi
mkdir -p "$(dirname "$out")"

if info=$(gdalinfo -json "$file" 2>/dev/null); then
  width=$(jq '.size[0]' <<<"$info")
  height=$(jq '.size[1]' <<<"$info")
  n_bands=$(jq '.bands | length' <<<"$info")
  data_type=$(jq -r '.bands[0].type' <<<"$info")

  xsize=$((width < 2048 ? width : 2048))
  ysize=$((height < 2048 ? height : 2048))
  xoff=$(((width - xsize) / 2))
  yoff=$(((height - ysize) / 2))

  if [ "$n_bands" -ge 3 ]; then
    bands=(-b 1 -b 2 -b 3)
  else
    bands=(-b 1)
  fi
  scale=()
  if [ "$data_type" != "Byte" ]; then
    scale=(-scale)
  fi

  gdal_translate -q -srcwin "$xoff" "$yoff" "$xsize" "$ysize" \
    "${bands[@]}" ${scale[@]+"${scale[@]}"} -ot Byte -of PNG "$file" "$out"

elif info=$(ogrinfo -json -so "$file" 2>/dev/null); then
  # Combined extent of all layers, as xmin ymin xmax ymax.
  read -r xmin ymin xmax ymax < <(jq -r '
    [.layers[].geometryFields[0].extent | select(. != null)]
    | [(map(.[0]) | min), (map(.[1]) | min), (map(.[2]) | max),
       (map(.[3]) | max)]
    | @tsv' <<<"$info")
  # Image size: longer side 4096 pixels, shorter side in proportion.
  read -r ts_x ts_y < <(jq -rn \
    --argjson w "$(jq -n "$xmax - $xmin")" \
    --argjson h "$(jq -n "$ymax - $ymin")" '
    if $w >= $h then [4096, ([1, (4096 * $h / $w | round)] | max)]
    else [([1, (4096 * $w / $h | round)] | max), 4096] end
    | @tsv')

  layers=()
  while IFS= read -r name; do
    layers+=(-l "$name")
  done < <(jq -r '.layers[].name' <<<"$info")

  # gdal_rasterize can't write PNG directly; write a GeoTIFF, then convert.
  tmp_dir=$(mktemp -d -t preview)
  trap 'rm -rf "${tmp_dir:?}"' EXIT
  gdal_rasterize -q "${layers[@]}" -burn 0 -init 255 -at \
    -te "$xmin" "$ymin" "$xmax" "$ymax" -ts "$ts_x" "$ts_y" \
    -ot Byte -of GTiff "$file" "$tmp_dir/preview.tif"
  gdal_translate -q -of PNG "$tmp_dir/preview.tif" "$out"

else
  echo "preview: neither gdalinfo nor ogrinfo can read: $file" >&2
  exit 1
fi

echo "Wrote $out"
open "$out"
