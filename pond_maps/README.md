# Farm Ponds

<!-- auto:begin -->
## Data Sources

| File | Description | Origin |
|---|---|---|
| `data/derived/water_mask/water_mask_2022.vrt` | Contiguous water areas, no minimum size, as points | OmniWaterMask 0.7.0b1 on NAIP 2022 (0.6 m) |
| `data/raw/overture_water.gpkg` | Water polygons by subtype (pond, reservoir, lake, water) | Overture Maps Foundation, from OpenStreetMap (ODbL) |
| `data/raw/watersheds.gpkg` | HU12 subwatershed polygons intersecting the study area | USGS Watershed Boundary Dataset map service |

## Processing Steps

1. **OmniWaterMask Water on Farm and Grazing Land** — Find contiguous OmniWaterMask water areas on farm and grazing land
2. **Farm and Grazing Land, 100 m Buffer** — Buffer FMMP farmland, grazing and water polygons by 100 m and merge
3. **Coastal zone (Pacific-draining watersheds)** — Dissolve coastal HU12s; clip to the counties, then the study area box
4. **Water (Overture Maps)** — Clip Overture water polygons to the coastal zone (study area)
5. **Study area limits** — Clip the box's north and south edges to the coastal zone
6. **Water on Farm and Grazing Land (Overture Maps)** — Keep Overture water polygons whose representative point lies inside
7. **Farm Ponds by Source (NWI, Overture)** — Cluster intersecting NWI and Overture farm ponds and label each

## Data Flow

```mermaid
flowchart LR
    fmmp_farmland --> owm_farm_water
    nwi_farm_wetlands --> farm_pond_sources
    farm_overture_water --> farm_pond_sources
    overture_water --> farm_overture_water
    fmmp_farmland --> farm_overture_water
    coastal_watersheds --> overture_water
    study_area_box --> study_area_limits
    coastal_watersheds --> study_area_limits
    study_counties --> coastal_watersheds
    study_area_box --> coastal_watersheds
    fmmp_farmland --> fmmp_farmland_buffer
```
<!-- auto:end -->
