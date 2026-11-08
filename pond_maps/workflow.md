# Farm Ponds — workflow

CRS: EPSG:26910.

---

## Step 1 — Create project

Scaffolded with `alidade-init`.

---

## Step 2 — Study area source layers

Added raw source layers for the three datasets the R pipeline downloads
(`make download`, analysis/download/study_area.R) into `data/raw/`. No build
functions; alidade reads the GeoPackages directly through the `data` symlink.

- Counties: San Mateo and Santa Cruz outlines (Census cb_2023, EPSG:4269)
- Watersheds: WBD HU12 outlines intersecting the study bbox (EPSG:4326)
- Farmland: FMMP 2022 polygons, one rule per `polygon_ty` category
  (P, S, U, L, G, D, X, W); greens for cropland, tan for grazing

Draw order (top to bottom): counties, watersheds, farmland.

**Files created:**
- `layers/counties.py` — `counties`; datasource `data/raw/counties.gpkg`
- `layers/watersheds.py` — `watersheds`; datasource `data/raw/watersheds.gpkg`
- `layers/farmland.py` — `farmland`; datasource `data/raw/farmland.gpkg`

**Files changed:**
- `palette.py` — boundary line colors and FMMP category fills
- `main.py` — added the three layers to `map_main`

---

## Step 3 — Farmland reclassified to land use

Changed `farmland` from a raw source layer to a derived layer. The build
function reads `data/raw/farmland.gpkg`, maps FMMP `polygon_ty` codes to a
new `land_use` column (P, S, U, L → farmland; G → grazing; W → water), drops
Urban and Built-up (D) and Other Land (X), reprojects to EPSG:26910, and
dissolves to one feature per class. Matches the proposal's method: "dissolve
multiple categories to farm and grazing land use types".

**Files changed:**
- `layers/farmland.py` — `build_farmland`; output `data/derived/farmland.gpkg`
- `palette.py` — replaced the eight FMMP category fills with `FMMP_FARMLAND`,
  `FMMP_GRAZING`, `FMMP_WATER`

**Revision:** dropped the dissolve. The output keeps every original FMMP
polygon and attribute; `land_use` is an added column. 546 polygons: farmland
422 (P 89, S 43, U 245, L 45), grazing 114, water 10.

---

## Step 4 — City markers

Added Half Moon Bay and Santa Cruz as labeled point markers, the north and
south ends of the study area. The build function reads the coordinates from
`config/study_area.yml` (repo root, shared with the R analysis) via
`raw_file="../config/study_area.yml"`; no symlink. GEN.mk lists the YAML as
a prerequisite, so editing the coordinates rebuilds the layer.

**Files created:**
- `layers/cities.py` — `build_cities`; output `data/derived/cities.gpkg`

**Files changed:**
- `palette.py` — `CITY_MARKER`, `CITY_MARKER_EDGE`
- `main.py` — `cities` on top of the layer list

---

## Step 5 — Study area box; clip watersheds and farmland

Added `study_area_box`: north edge at the Half Moon Bay point, south edge at
the Santa Cruz point, west and east edges at the counties' extent, buffered
1000 m on all sides (mitred joins keep square corners). Built in EPSG:26910.

Changed `watersheds` from a raw source layer to a derived layer clipped to
the box, and added the same clip to `farmland`. Both use
`gpd.clip(..., keep_geom_type=True)` to drop line or point slivers.

**Files created:**
- `layers/study_area_box.py` — `build_study_area_box`; inputs `cities`,
  `counties`; output `data/derived/study_area_box.gpkg`

**Files changed:**
- `layers/watersheds.py` — `build_watersheds`; output
  `data/derived/watersheds.gpkg`
- `layers/farmland.py` — input `study_area_box`; clips after relabeling
- `palette.py` — `STUDY_AREA_LINE`
- `main.py` — `study_area_box` below `cities` in the layer list

Legend position: alidade's PNG renderer fixes the legend at upper left
(`render_map.py`); moving it needs a change in alidade.

**Revision:** watersheds and farmland now clip in two steps through
`util.clip_study_area`: first to the county polygons (shoreline-clipped, so
offshore HU12 units and land outside the two counties drop out), then to
the study area box. Both layers take `counties` and `study_area_box` as
inputs. Result: 25 watershed polygons, 478 farmland polygons.

---

## Step 6 — Coastal zone from watersheds

Added `coastal_watersheds`: HU12s in HU8 subbasins that drain to the Pacific
(`COASTAL_HU8` = 18050006 San Francisco Coastal South, 18060015 San
Lorenzo-Soquel), dissolved to one polygon and clipped to the counties
(shoreline). Its inland edge follows the Coast Range drainage divide. In
this download every HU12 in those HU8s traces through `tohuc` to OCEAN;
18050003 and 18050004 drain to San Francisco Bay.

`util.clip_study_area` now clips to the coastal zone (already within the
counties), then the study area box. The `watersheds` layer also filters to
`COASTAL_HU8` before clipping, because clipping bay-draining HU12s against
the shared divide left 26 zero-area slivers.

HU8 codes live in `layers/coastal_watersheds.py`, not config/study_area.yml,
so editing them triggers a rebuild (alidade tracks one raw_file per layer).

Result: coastal zone 1 polygon; watersheds 17 (12 in 18050006, 5 in
18060015); farmland 502 (farmland 405, grazing 94, water 3).

**Files created:**
- `layers/coastal_watersheds.py` — `build_coastal_watersheds`; input
  `counties`; output `data/derived/coastal_watersheds.gpkg`

**Files changed:**
- `util.py` — `clip_study_area(gdf, coastal_path, box_path)`
- `layers/watersheds.py`, `layers/farmland.py` — inputs
  `coastal_watersheds`, `study_area_box`
- `palette.py` — `COASTAL_LINE`
- `main.py` — `coastal_watersheds` in the layer list

**Revision:** gave the coastal zone a pale blue-gray fill (`COASTAL_FILL`,
#e8f1f5) to highlight the study area, and moved `coastal_watersheds` to the
bottom of the layer list so farmland, watersheds, and county outlines draw
over it.

**Revision:** the blue-gray fill read as water; changed `COASTAL_FILL` to a
very light purple (#efedf5). Clipped the coastal zone to `study_area_box`
too, so the fill stops at the Half Moon Bay and Santa Cruz lines and the
coastal zone is the complete study area polygon. `util.clip_study_area` now
clips to that one polygon; `watersheds` and `farmland` take only
`coastal_watersheds` as input.

**Revision:** `study_area_box` south edge now sits 3000 m below the Santa
Cruz point (north, west, east stay 1000 m) to include the coast southwest of
the city (Westside, Lighthouse Point). Built as an explicit box instead of a
uniform buffer. Farmland 538 polygons. Ridgeline (`COASTAL_LINE`) changed to
dark purple (#54278f) to stand apart from the dark gray county outlines.

**Revision:** study area box edges now use the ridgeline purple
(`STUDY_AREA_LINE = COASTAL_LINE`) instead of red; city markers stay red.

---

## Step 7 — North/south limit lines clipped to counties

Added `study_area_limits`: the north and south edges of `study_area_box` as
lines, clipped to the county polygons, so they run from the coast to the
county border instead of across the map. Set `study_area_box` to
`visible=False`; it still builds as the clip mask but no longer draws.

**Files created:**
- `layers/study_area_limits.py` — `build_study_area_limits`; inputs
  `study_area_box`, `counties`; output `data/derived/study_area_limits.gpkg`

**Files changed:**
- `layers/study_area_box.py` — `visible=False`
- `main.py` — `study_area_limits` above `study_area_box`
