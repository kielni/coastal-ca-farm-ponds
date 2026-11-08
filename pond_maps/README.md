# Farm Ponds

<!-- auto:begin -->
## Data Sources

| File | Description | Origin |
|---|---|---|
| `../config/study_area.yml` | Half Moon Bay and Santa Cruz city internal points | US Census Bureau, 2023 Gazetteer Files, California places |
| `data/raw/counties.gpkg` | San Mateo and Santa Cruz county boundaries | US Census Bureau, 2023 cartographic boundary files (tigris) |
| `data/raw/watersheds.gpkg` | HU12 subwatershed polygons intersecting the study area | USGS Watershed Boundary Dataset map service |
| `data/raw/farmland.gpkg` | Important Farmland polygons by land use category | California Department of Conservation, FMMP 2022 |

## Processing Steps

1. **Cities** — Write city points from config/study_area.yml, reprojected to CRS
2. **Study area box** — Write a box between the city points across the counties
3. **Study area limits** — Clip the box's north and south edges to the counties
4. **Coastal zone (Pacific-draining watersheds)** — Dissolve coastal HU12s; clip to the counties, then the study area box
5. **Watersheds (HU12)** — Keep coastal HU12s; clip to the coastal zone (study area)
6. **Farm and Grazing Land (FMMP 2022)** — Label FMMP polygons with a land use class, drop unlisted categories,

## Data Flow

```mermaid
flowchart LR
    study_area_box --> study_area_limits
    study_counties --> study_area_limits
    study_cities --> study_area_box
    study_counties --> study_area_box
    coastal_watersheds --> wbd_watersheds
    coastal_watersheds --> fmmp_farmland
    study_counties --> coastal_watersheds
    study_area_box --> coastal_watersheds
```
<!-- auto:end -->
