.PHONY: pdf clean preview lint

# Build the proposal and the final report.
pdf: docs/proposal.pdf docs/final.pdf

# R targets (deps, lint-r, download) live in analysis/Makefile.
include analysis/Makefile

docs/proposal.pdf: docs/proposal.typ docs/details.typ docs/final.bib
	typst compile docs/proposal.typ docs/proposal.pdf

docs/final.pdf: docs/final.typ docs/details.typ docs/final.bib
	typst compile docs/final.typ docs/final.pdf

# Format and lint Python code (ruff), then type-check it (mypy).
lint:
	uv run ruff format pond_maps tools
	uv run ruff check pond_maps tools
	uv run mypy pond_maps tools

clean:
	rm -f docs/proposal.pdf docs/final.pdf

# Preview a raster or vector dataset as a PNG in macOS Preview.
#   make preview FILE=data/derived/wetlands.gpkg OUT=data/preview/wetlands.png
# OUT defaults to data/preview/<file name without extension>.png.
OUT ?= data/preview/$(basename $(notdir $(FILE))).png
preview:
	@if [ -z "$(FILE)" ]; then echo "Usage: make preview FILE=<path> [OUT=<png>]"; exit 1; fi
	tools/preview.sh $(FILE) $(OUT)

# alidade map targets (dump, build, build-all, map, extent, validate,
# publish). Included after `pdf` so `pdf` stays the default goal.
# DIR defaults to the pond_maps project; override with DIR=<dir>.
DIR ?= pond_maps
include $(shell uv run alidade-mkinclude)
