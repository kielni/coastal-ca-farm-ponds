# R analysis pipeline.
#
# Run from the repo root so Rscript loads .Rprofile and activates renv:
#   make -f analysis/Makefile <target>

RAW = data/raw
R = analysis/R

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

download: $(RAW)/counties.gpkg $(RAW)/watersheds.gpkg

$(RAW)/counties.gpkg:
	Rscript $(R)/study_area_download.R counties $@

$(RAW)/watersheds.gpkg:
	Rscript $(R)/study_area_download.R watersheds $@
