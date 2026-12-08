# Coastal California farm ponds

<p>
  <img src="docs/figures/p_555120_4125860_context_rgb.png" width="24%" alt="Pond 85, true color aerial image">
  <img src="docs/figures/p_551560_4138570_context_false_color.png" width="24%" alt="Pond 18, false color aerial image">
  <img src="docs/figures/p_551060_4144520_context_rgb.png" width="24%" alt="Pond 6, true color aerial image">
  <img src="docs/figures/p_554780_4124610_context_false_color.png" width="24%" alt="Pond 90, false color aerial image">
</p>

This project maps farm ponds in coastal San Mateo and Santa Cruz counties, to help plan outreach for small-scale rainbow trout aquaculture. It found 141 ponds of at least 300 m² on farm and grazing land, including 20 that do not appear on existing maps. Of these, 54 ponds cover at least 0.25 acres and sit within 50 m of a road, making them good first candidates for outreach. An R pipeline runs [OmniWaterMask](https://github.com/DPIRD-DMA/OmniWaterMask) water detection on 2022 NAIP aerial imagery, merges the results with ponds from the National Wetlands Inventory, and filters the candidates by size and shape. After a visual review of the candidates, the pipeline adds road and stream distances and builds a PDF pond catalog.

- [Final report](docs/final_report.pdf): findings, recommendations, and methods
- [Pond catalog](docs/pond_catalog.pdf): images and details for 159 ponds (141 confirmed, 18 unclear)
- [Interactive web map](https://coastal-ca-farm-ponds.s3.us-east-1.amazonaws.com/index.html)
- [GeoPackage](docs/farm_pond_catalog.gpkg) for use with GIS software

## Setup

The analysis is an R [targets](https://docs.ropensci.org/targets/) pipeline, which runs OmniWaterMask in Python. Data exploration and report maps are also in Python. These instructions are for macOS with [Homebrew](https://brew.sh/).

### Python

1. Install [uv](https://docs.astral.sh/uv/):

   ```sh
   brew install uv
   ```

2. Install Python and the project dependencies:

   ```sh
   uv sync
   ```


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

3. Install the project packages from `renv.lock` into the project library (`renv/library/`, gitignored). Run this from the repo root, where the project `.Rprofile` activates renv.

   ```sh
   Rscript -e 'renv::restore()'
   ```

   To add a package, add it to `DESCRIPTION` and run `make deps`, which installs it and records it in `renv.lock`.

4. Install [Typst](https://typst.app/), which builds the PDFs:

   ```sh
   brew install typst
   ```

5. Editor tooling:
   - [Air](https://posit-dev.github.io/air/editor-vscode.html) VSCode extension (formatter)
   - [Air CLI](https://posit-dev.github.io/air/cli.html), used by `make lint-r`; the extension's bundled binary isn't on your PATH:

     ```sh
     curl -LsSf https://github.com/posit-dev/air/releases/latest/download/air-installer.sh | sh
     ```
   - VS Code R extension (REditorSupport) plus `languageserver` and `httpgd` in your user library (run outside the repo):

     ```sh
     Rscript -e 'install.packages(c("languageserver", "httpgd"))'
     ```

### AWS

The pipeline downloads NAIP imagery from [`naip-analytic`](https://registry.opendata.aws/naip/), a Requester Pays S3 bucket. The download costs about $1.80 for 19.9 GB. The web map also uses S3 for hosting.

Set up AWS credentials as described in the [paws documentation](https://github.com/paws-r/paws/blob/main/docs/credentials.md). Deploying the web map also requires the [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/cli-chap-getting-started.html).

## Run the analysis

1. Create the data directories and copy in the visual review ratings (`data/` is gitignored):

   ```sh
   mkdir -p data/raw data/derived
   cp docs/pond_ratings.csv data/pond_ratings.csv
   ```

2. Run the [targets](https://docs.ropensci.org/targets/) pipeline in `_targets.R`. The first run takes more than an hour: about 35 minutes to download the NAIP imagery and 40 minutes to run OmniWaterMask on an M4 MacBook Air. Later runs skip steps whose code and inputs are unchanged.

   ```sh
   make analysis
   ```

3. To change the ratings, open the review app, then run `make analysis` again:

   ```sh
   make review
   ```

## Deploy the web map

The web map uses [MapTiler](https://www.maptiler.com); create an account and API key to deploy the map.

1. Set up `web_map/local.env` (gitignored):

   ```sh
   AWS_REGION=us-east-1
   SITE_BUCKET=<bucket name>
   SITE_URL=https://<bucket name>.s3.us-east-1.amazonaws.com
   MAPTILER_API_KEY=<key>
   ```

3. Create the S3 bucket (once). The script makes its contents publicly readable.

   ```sh
   web_map/aws_setup.sh
   ```

4. Upload the map and the pond data from `make analysis`:

   ```sh
   make deploy-map
   ```
