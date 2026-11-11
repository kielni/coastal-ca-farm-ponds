# R analysis pipeline.
#
# Run from the repo root so Rscript loads .Rprofile and activates renv:
#   make -f analysis/Makefile <target>

RAW = data/raw
DOWNLOAD = analysis/download

.PHONY: deps lint-r download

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

download: $(RAW)/counties.gpkg $(RAW)/watersheds.gpkg $(RAW)/farmland.gpkg \
	$(RAW)/wetlands.gpkg $(RAW)/overture_water.gpkg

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
