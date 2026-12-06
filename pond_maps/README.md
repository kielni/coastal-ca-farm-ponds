# Farm Ponds

<!-- auto:begin -->
## Data Sources

| File | Description | Origin |
|---|---|---|
| `data/derived/pond_candidates_all.gpkg` | Pond candidates from NWI and OmniWaterMask, with sources | R/metrics.R on NWI and NAIP 2022 OmniWaterMask; review ratings |
| `data/derived/coastal_zone.gpkg` | Pacific-draining HU12 watersheds, dissolved and clipped | R/study_area.R on the USGS Watershed Boundary Dataset |

## Processing Steps

1. **Pond candidates by source (NWI, OmniWaterMask)** — Write one point per pond candidate, with its review result
2. **Study area limits** — Clip the box's north and south edges to the coastal zone

## Data Flow

```mermaid
flowchart LR
    study_area_box --> study_area_limits
    coastal_watersheds --> study_area_limits
```
<!-- auto:end -->
