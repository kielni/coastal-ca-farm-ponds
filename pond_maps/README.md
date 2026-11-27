# Farm Ponds

<!-- auto:begin -->
## Data Sources

| File | Description | Origin |
|---|---|---|
| `data/raw/watersheds.gpkg` | HU12 subwatershed polygons intersecting the study area | USGS Watershed Boundary Dataset map service |
| `data/derived/pond_metrics.gpkg` | Ponds that pass the pond rule, outer outline only | R/metrics.R on NAIP 2022 OmniWaterMask and NWI |

## Processing Steps

1. **Filtered ponds (NAIP 2022, NWI)** — Write the filtered ponds with their holes filled, for display
2. **Filtered Ponds and Sentinel-2 Water** — Class each filtered pond and each unmatched Sentinel water area by
3. **Coastal zone (Pacific-draining watersheds)** — Dissolve coastal HU12s; clip to the counties, then the study area box
4. **Study area limits** — Clip the box's north and south edges to the coastal zone

## Data Flow

```mermaid
flowchart LR
    filtered_ponds --> sentinel_pond_sources
    sentinel_owm_rainy --> sentinel_pond_sources
    sentinel_owm_dry --> sentinel_pond_sources
    study_area_box --> study_area_limits
    coastal_watersheds --> study_area_limits
    study_counties --> coastal_watersheds
    study_area_box --> coastal_watersheds
```
<!-- auto:end -->
