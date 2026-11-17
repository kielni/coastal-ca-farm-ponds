"""Project color palette for pond_maps.

All layer files import named constants from here. No layer file should
construct a Color directly or use an inline string.
"""

from alidade.color import BLACK, TRANSPARENT, WHITE, Color

__all__ = [
    "BLACK",
    "CITY_MARKER",
    "CITY_MARKER_EDGE",
    "COASTAL_FILL",
    "COASTAL_LINE",
    "COUNTY_LINE",
    "FARMLAND_EDGE",
    "FMMP_FARMLAND",
    "FMMP_GRAZING",
    "FMMP_WATER",
    "NON_FARMLAND_SHADE",
    "NWI_DEEPWATER",
    "NWI_EMERGENT",
    "NWI_ESTUARINE",
    "NWI_FORESTED_SHRUB",
    "NWI_LAKE",
    "NWI_POND",
    "NWI_RIVERINE",
    "OPEN_FRAC_25",
    "OPEN_FRAC_50",
    "OPEN_FRAC_75",
    "OPEN_FRAC_100",
    "OVERTURE_LAKE",
    "OVERTURE_POND",
    "OVERTURE_RESERVOIR",
    "OVERTURE_WATER",
    "OWM_WATER",
    "POND_BOTH",
    "POND_NWI_ONLY",
    "POND_OVERTURE_ONLY",
    "SPECK_100",
    "SPECK_300",
    "SPECK_500",
    "SPECK_1000",
    "SPECK_LARGEST",
    "STUDY_AREA_LINE",
    "TRANSPARENT",
    "WATERSHED_LINE",
    "WHITE",
]

# Boundaries
COUNTY_LINE = Color.from_hex("#404040")
WATERSHED_LINE = Color.from_hex("#2b6cb0")
COASTAL_FILL = Color.from_hex("#f0f0f0")  # light gray; blue read as water
COASTAL_LINE = Color.from_hex("#54278f")  # dark purple; distinct from COUNTY_LINE
STUDY_AREA_LINE = COASTAL_LINE  # box edges match the ridgeline

# City markers
CITY_MARKER = Color.from_hex("#d62728")
CITY_MARKER_EDGE = Color.from_hex("#ffffff")

# FMMP land use classes (farmland, grazing, water); see layers/farmland.py.
FARMLAND_EDGE = Color.from_hex("#808080", alpha=80)
FMMP_FARMLAND = Color.from_hex("#5aae61")
FMMP_GRAZING = Color.from_hex("#dfc27d")
FMMP_WATER = Color.from_hex("#9ecae1")

# NWI wetland types (WETLAND_TYPE); see layers/wetlands.py. RGB values from
# the Wetlands Mapper legend, https://www.fws.gov/node/268025.
NWI_POND = Color.from_hex("#688cc0")  # 104, 140, 192
NWI_EMERGENT = Color.from_hex("#7fc31c")  # 127, 195, 28
NWI_FORESTED_SHRUB = Color.from_hex("#008837")  # 0, 136, 55
NWI_LAKE = Color.from_hex("#13007c")  # 19, 0, 124
NWI_RIVERINE = Color.from_hex("#0190bf")  # 1, 144, 191
NWI_ESTUARINE = Color.from_hex("#66c2a5")  # 102, 194, 165
NWI_DEEPWATER = Color.from_hex("#007c88")  # 0, 124, 136

# Overture Maps water subtypes (subtype); see layers/overture_water.py.
# Distinct from the NWI colors so the two sources read apart when overlaid.
OVERTURE_POND = Color.from_hex("#1f78b4")
OVERTURE_RESERVOIR = Color.from_hex("#6a3d9a")
OVERTURE_LAKE = Color.from_hex("#08306b")
OVERTURE_WATER = Color.from_hex("#a6cee3")

# Farm pond source agreement (source); see layers/farm_pond_sources.py.
# Saturated hues that stand out on the light map and differ from each other
# in hue and lightness: magenta (NWI), orange (Overture), dark gray (both).
# Avoids blue (reads as water), red (reads as bad), purple (matches
# COASTAL_LINE) and green (matches FMMP_FARMLAND). Marker shapes in
# layers/farm_pond_sources.py separate the classes too.
POND_NWI_ONLY = Color.from_hex("#c51b7d")
POND_OVERTURE_ONLY = Color.from_hex("#e66101")
POND_BOTH = Color.from_hex("#4d4d4d")
# OmniWaterMask water areas: bright blue, distinct from OVERTURE_POND and NWI_POND.
OWM_WATER = Color.from_hex("#0066ff")
# OmniWaterMask specks by size, as outlines over NAIP imagery (owm_specks).
# Bright, saturated hues for contrast with green and brown imagery.
SPECK_100 = WHITE  # under 100 m²; red vanished on color infrared
SPECK_300 = Color.from_hex("#ff7f00")  # 100-300 m²
SPECK_500 = Color.from_hex("#ffff33")  # 300-500 m²
SPECK_1000 = Color.from_hex("#ff00ff")  # 500-1000 m²
SPECK_LARGEST = Color.from_hex("#00ffff")  # 1000 m² or more
# OWM-300 areas by open_frac, the share left after opening (owm_300_shapes):
# the same bright hues as the specks, cyan for the most pond-like.
OPEN_FRAC_25 = WHITE  # under 0.25
OPEN_FRAC_50 = Color.from_hex("#ff7f00")  # 0.25-0.5
OPEN_FRAC_75 = Color.from_hex("#ffff33")  # 0.5-0.75
OPEN_FRAC_100 = Color.from_hex("#00ffff")  # 0.75 or more
# Light gray, semi-transparent, over land that isn't farm or grazing land.
NON_FARMLAND_SHADE = Color.from_hex("#d9d9d9", alpha=170)
