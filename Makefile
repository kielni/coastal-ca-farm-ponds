.PHONY: pdf clean preview lint deps lint-r analysis review

# Build the proposal and the final report.
pdf: docs/proposal.pdf docs/final_report.pdf

# Run the R targets pipeline (_targets.R): downloads, NAIP imagery,
# OmniWaterMask water masks, shape measures and size figures. targets skips
# steps whose code and inputs are unchanged; targets::tar_outdated() lists
# the steps the next run would rerun. The NAIP image download costs money;
# see _targets.R. Run from the repo root so Rscript loads .Rprofile and
# activates renv.
analysis:
	Rscript -e 'targets::tar_make()'

# Rate the review candidates in a local Shiny app (R/review_app.R); ratings go
# to data/pond_ratings.csv. tar_load_globals() loads the R/ functions and the
# minimum area from _targets.R. Run `make analysis` first to write the
# candidates and images.
review:
	Rscript -e 'targets::tar_load_globals(); run_review_app(min_area)'

# Install R packages listed in DESCRIPTION and record them in renv.lock.
# Pass package names explicitly: with pak enabled, a bare renv::install()
# treats the project as an R package and fails without a Package field.
# Reruns when DESCRIPTION changes. renv skips rewriting an unchanged lockfile,
# so touch it to keep Make from rerunning this rule every time.
deps: renv.lock

renv.lock: DESCRIPTION
	Rscript -e 'renv::install(renv::dependencies("DESCRIPTION")$$Package); renv::snapshot()'
	touch $@

# Check R formatting (Air) and lint R code (lintr, configured in .lintr).
# lint_dir() returns lints without failing, so exit nonzero when any exist.
lint-r:
	air format R _targets.R
	Rscript -e 'lints <- c(lintr::lint_dir("R"), lintr::lint("_targets.R")); print(lints); quit(status = length(lints) > 0)'

docs/proposal.pdf: docs/proposal.typ docs/details.typ docs/final.bib
	typst compile docs/proposal.typ docs/proposal.pdf

docs/final_report.pdf: docs/final_report.typ docs/details.typ docs/final.bib
	typst compile docs/final_report.typ docs/final_report.pdf

# Format and lint Python code (ruff), then type-check it (mypy).
lint:
	uv run ruff format pond_maps tools
	uv run ruff check pond_maps tools
	uv run mypy pond_maps tools

clean:
	rm -f docs/proposal.pdf docs/final_report.pdf

# Preview a raster or vector dataset as a PNG in macOS Preview.
#   make preview FILE=data/derived/wetlands.gpkg OUT=data/preview/wetlands.png
# OUT defaults to data/preview/<file name without extension>.png.
OUT ?= data/preview/$(basename $(notdir $(FILE))).png
preview:
	@if [ -z "$(FILE)" ]; then echo "Usage: make preview FILE=<path> [OUT=<png>]"; exit 1; fi
	tools/preview.sh $(FILE) $(OUT)

# MapTiler web map (web_map/). Settings (AWS_REGION, SITE_BUCKET, SITE_URL,
# MAPTILER_API_KEY) come from web_map/local.env
-include web_map/local.env
MAP_SITE = web_map/dist

.PHONY: render-map deploy-map

# Assemble web_map/dist/ with the same layout as the bucket, with the
# MapTiler key filled into map.js.
render-map:
	mkdir -p $(MAP_SITE)
	cp web_map/index.html web_map/map.css data/derived/farm_pond_catalog_points.geojson \
		data/derived/coastal_farmland.geojson $(MAP_SITE)/
	sed 's|__MAPTILER_API_KEY__|$(MAPTILER_API_KEY)|' web_map/map.js > $(MAP_SITE)/map.js

deploy-map: render-map
	aws s3 cp $(MAP_SITE)/index.html s3://$(SITE_BUCKET)/index.html \
		--region $(AWS_REGION) --content-type text/html --cache-control no-cache
	aws s3 cp $(MAP_SITE)/map.css s3://$(SITE_BUCKET)/map.css \
		--region $(AWS_REGION) --content-type text/css --cache-control no-cache
	aws s3 cp $(MAP_SITE)/map.js s3://$(SITE_BUCKET)/map.js \
		--region $(AWS_REGION) --content-type text/javascript --cache-control no-cache
	aws s3 cp $(MAP_SITE)/farm_pond_catalog_points.geojson \
		s3://$(SITE_BUCKET)/farm_pond_catalog_points.geojson \
		--region $(AWS_REGION) --content-type application/geo+json --cache-control no-cache
	aws s3 cp $(MAP_SITE)/coastal_farmland.geojson \
		s3://$(SITE_BUCKET)/coastal_farmland.geojson \
		--region $(AWS_REGION) --content-type application/geo+json --cache-control no-cache
	@echo "Deployed to $(SITE_URL)/index.html"

# alidade map targets (dump, build, build-all, map, extent, validate,
# publish). Included after `pdf` so `pdf` stays the default goal.
# DIR defaults to the pond_maps project; override with DIR=<dir>.
DIR ?= pond_maps
include $(shell uv run alidade-mkinclude)
