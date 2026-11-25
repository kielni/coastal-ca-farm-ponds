# Farm Ponds

<!-- auto:begin -->
## Data Sources

| File | Description | Origin |
|---|---|---|
| `data/raw/naip_2018/ca_m_3712246_ne_10_060_20180804.tif` | Pond ids (2018 tile) |  |
| `data/raw/sentinel_2026/S2C_MSIL2A_20260423T184921_R113_T10SEG_20260423T230910_visual.tif` | Sentinel-2 2026-04-23 (true color, 10 m) |  |
| `data/raw/naip_2020/ca_m_3712246_ne_10_060_20200527.tif` | NAIP 2020 (true color) |  |
| `data/raw/naip_2016/ca_m_3712246_ne_10_060_20160619.tif` | NAIP 2016 (true color) |  |
| `data/raw/naip/ca_m_3712246_ne_10_060_20220519.tif` | NAIP 2022 (true color) |  |

## Processing Steps

1. **Pond ids (2018 tile)** — Keep the farm_pond_sources points inside the NAIP 2018 tile
2. **NWI ponds (bounding box)** — Replace each input polygon with its bounding box
3. **OmniWaterMask 300 m² or more (bounding box)** — Replace each input polygon with its bounding box

## Data Flow

```mermaid
flowchart LR
    farm_pond_sources --> pond_id_labels
    nwi_farm_wetlands --> nwi_pond_boxes
    owm_300_shapes --> owm_300_boxes
```
<!-- auto:end -->
