# R analysis pipeline.
#
# Run from the repo root so Rscript loads .Rprofile and activates renv:
#   make -f analysis/Makefile <target>

RAW = data/raw
DOWNLOAD = analysis/download
DERIVED = data/derived
DERIVE = analysis/derive

.PHONY: deps lint-r download derive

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
	air format --check analysis
	Rscript -e 'lints <- lintr::lint_dir("analysis"); print(lints); quit(status = length(lints) > 0)'

# naip download uses requester-pays AWS: the NAIP VRT downloads 45 tiles
# (19.9 GB) from s3://naip-analytic in us-west-2. Requires an AWS account with
# credentials that paws (community-maintained AWS SDK for R) can find.
# The data transfer cost is about $1.80 for all 45 tiles. It takes about 35
# minutes; and likely needs a few restarts due to connection errors (already
# downloaded tiles are skipped).
download: $(RAW)/counties.gpkg $(RAW)/watersheds.gpkg $(RAW)/farmland.gpkg \
	$(RAW)/wetlands.gpkg $(RAW)/overture_water.gpkg $(RAW)/naip/naip_2022.vrt

$(RAW)/counties.gpkg:
	Rscript $(DOWNLOAD)/study_area.R counties $@

# Bbox queries: re-download when config/study_area.yml (study_bbox) changes.
$(RAW)/watersheds.gpkg: config/study_area.yml
	Rscript $(DOWNLOAD)/study_area.R watersheds $@

$(RAW)/farmland.gpkg: config/study_area.yml
	Rscript $(DOWNLOAD)/study_area.R farmland $@

$(RAW)/wetlands.gpkg: config/study_area.yml
	Rscript $(DOWNLOAD)/mapped_water.R wetlands $@

$(RAW)/overture_water.gpkg: config/study_area.yml
	Rscript $(DOWNLOAD)/mapped_water.R overture_water $@

# Needs data/derived/farmland.gpkg from pond_maps. Free (Planetary Computer
# STAC search, no account). Rebuilding it reruns the VRT rule below, which
# downloads any needed tiles missing from $(RAW)/naip from paid AWS storage
# (see download).
$(RAW)/naip_tiles.gpkg: config/study_area.yml data/derived/farmland.gpkg
	Rscript $(DOWNLOAD)/naip.R naip_tiles $@

# Downloads missing tiles, then builds the VRT.
# See note above about costs and AWS setup requirements.
$(RAW)/naip/naip_2022.vrt: $(RAW)/naip_tiles.gpkg
	Rscript $(DOWNLOAD)/naip.R naip_vrt $@

derive: $(DERIVED)/water_mask/water_mask_2022.vrt

# Runs OmniWaterMask (Python, tools/water_mask.py) on the 45 NAIP tiles,
# then mosaics the masks in R. About 65 s per tile, 50 minutes for all 45
# (November 2026); tiles that already have a mask are skipped, so a rerun
# continues after a failure.
$(DERIVED)/water_mask/water_mask_2022.vrt: $(RAW)/naip/naip_2022.vrt
	uv run python tools/water_mask.py $(DERIVED)/water_mask $(RAW)/naip/*.tif
	Rscript $(DERIVE)/water_mask.R $@
