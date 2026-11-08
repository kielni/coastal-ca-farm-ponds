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
    "STUDY_AREA_LINE",
    "TRANSPARENT",
    "WATERSHED_LINE",
    "WHITE",
]

# Boundaries
COUNTY_LINE = Color.from_hex("#404040")
WATERSHED_LINE = Color.from_hex("#2b6cb0")
COASTAL_FILL = Color.from_hex("#efedf5")  # very light purple; blue read as water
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
