# Coastal California farm ponds

## Setup

The analysis is in R; data exploration and experimental maps are in Python.

### Python

1. Install [uv](https://docs.astral.sh/uv/):

   ```sh
   brew install uv
   ```

2. Check out [alidade](https://github.com/kielni/alidade) at `../../home/alidade`, the path `pyproject.toml` expects (relative to this repo):

   ```sh
   git clone https://github.com/kielni/alidade.git ../../home/alidade
   ```

3. Install Python and the project dependencies, with `alidade` as an editable package (uv reads the Python version from `.python-version` and installs it if needed):

   ```sh
   uv sync
   ```

   Changes in the alidade checkout take effect without reinstalling.

### R

1. Install [rig](https://github.com/r-lib/rig) and the current R release:

   ```sh
   brew tap r-lib/rig
   brew trust r-lib/rig
   brew install --cask rig
   rig add release      # install the latest R release
   rig list             # list installed R versions
   rig default 4.6      # set the default R version (4.6 = R 4.6.2)
   ```

2. Install [renv](https://rstudio.github.io/renv/) in your user library (run outside the repo):

   ```sh
   Rscript -e 'install.packages("renv")'
   ```

3. Install the project packages from `renv.lock` into the project library (`renv/library/`, gitignored). Run this from the repo root, where the project `.Rprofile` activates renv. The lockfile points at Posit Public    Package Manager binaries, so `terra` and `sf` come with GDAL, PROJ, and GEOS bundled; don't mix them with Homebrew GDAL.

   ```sh
   Rscript -e 'renv::restore()'
   ```

   To add a package, run `renv::install("<pkg>")` and then
   `renv::snapshot()` to record it in `renv.lock`.

4. Editor tooling:
   - [Air](https://posit-dev.github.io/air/editor-vscode.html) VSCode extension (formatter)
   - [Air CLI](https://posit-dev.github.io/air/cli.html), used by `make lint`; the
     extension's bundled binary isn't on your PATH:

     ```sh
     curl -LsSf https://github.com/posit-dev/air/releases/latest/download/air-installer.sh | sh
     ```
   - VS Code R extension (REditorSupport) plus `languageserver` and `httpgd` in your user library (run outside the repo):

     ```sh
     Rscript -e 'install.packages(c("languageserver", "httpgd"))'
     ```
