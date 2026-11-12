# Farm Ponds

<!-- auto:begin -->
## Data Sources

| File | Description | Origin |
|---|---|---|
| `data/raw/overture_water.gpkg` | Water polygons by subtype (pond, reservoir, lake, water) | Overture Maps Foundation, from OpenStreetMap (ODbL) |
| `data/raw/watersheds.gpkg` | HU12 subwatershed polygons intersecting the study area | USGS Watershed Boundary Dataset map service |

## Processing Steps

1. **Coastal zone (Pacific-draining watersheds)** — Dissolve coastal HU12s; clip to the counties, then the study area box
2. **Water (Overture Maps)** — Clip Overture water polygons to the coastal zone (study area)
3. **Study area limits** — Clip the box's north and south edges to the coastal zone
4. **Water on Farm and Grazing Land (Overture Maps)** — Keep Overture water polygons whose representative point lies inside
5. **Farm Ponds by Source (NWI, Overture)** — Cluster intersecting NWI and Overture farm ponds and label each

## Data Flow

```mermaid
flowchart LR
    nwi_farm_wetlands --> farm_pond_sources
    farm_overture_water --> farm_pond_sources
    overture_water --> farm_overture_water
    fmmp_farmland --> farm_overture_water
    coastal_watersheds --> overture_water
    study_area_box --> study_area_limits
    coastal_watersheds --> study_area_limits
    study_counties --> coastal_watersheds
    study_area_box --> coastal_watersheds
```
<!-- auto:end -->
