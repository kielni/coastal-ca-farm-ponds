source("renv/activate.R")

# Install from a date-pinned Posit Public Package Manager (P3M) snapshot of
# CRAN so package versions are reproducible; update the date to upgrade.
options(repos = c(CRAN = "https://packagemanager.posit.co/cran/2026-11-01"))

# Install packages with pak (parallel downloads, better dependency
# resolution) instead of install.packages().
options(renv.config.pak.enabled = TRUE)
