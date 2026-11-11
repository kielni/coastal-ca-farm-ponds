# Farm Ponds

<!-- auto:begin -->
## Data Sources

| File | Description | Origin |
|---|---|---|
| `data/raw/overture_water.gpkg` | Water polygons by subtype (pond, reservoir, lake, water) | Overture Maps Foundation, from OpenStreetMap (ODbL) |
| `data/raw/farmland.gpkg` | Important Farmland polygons by land use category | California Department of Conservation, FMMP 2022 |
| `data/raw/watersheds.gpkg` | HU12 subwatershed polygons intersecting the study area | USGS Watershed Boundary Dataset map service |

## Processing Steps

1. **Ponds on Farm and Grazing Land** — Replace each farm pond polygon with its representative point
2. **Coastal zone (Pacific-draining watersheds)** — Dissolve coastal HU12s; clip to the counties, then the study area box
3. **Water (Overture Maps)** — Clip Overture water polygons to the coastal zone (study area)
4. **Study area limits** — Clip the box's north and south edges to the coastal zone
5. **Farm and Grazing Land (FMMP 2022)** — Label FMMP polygons with a land use class, drop unlisted categories,
6. **Water on Farm and Grazing Land (Overture Maps)** — Keep Overture water polygons whose representative point lies inside

## Data Flow

```mermaid
flowchart LR
    nwi_farm_wetlands --> farm_pond_points
    overture_water --> farm_overture_water
    fmmp_farmland --> farm_overture_water
    coastal_watersheds --> overture_water
    study_area_box --> study_area_limits
    coastal_watersheds --> study_area_limits
    coastal_watersheds --> fmmp_farmland
    study_counties --> coastal_watersheds
    study_area_box --> coastal_watersheds
```
<!-- auto:end -->
