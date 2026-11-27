# Project instructions

## R conventions

- Native pipe `|>` and `\(x)` lambdas, not `%>%` and `function(x)`
- Paths via `here::here("data", "raw", ...)`, never `setwd()`
- tidyverse style guide (snake_case, `TRUE`/`FALSE`); Air enforces most of it
- `#'` roxygen blocks only for function headers; `#` for all other comments, including constants
- Use {targets} for anything that resembles a pipeline or chain of dependencies: add steps to `_targets.R` as targets and write their logic as functions in `R/`, rather than standalone scripts or Make rules. Run with `make analysis`.
- Prefer targets; do not create workarounds to avoid calling targets.
- Make each target a logical unit of work, not one target per function. Give slow or external steps (downloads, model runs) their own targets so targets can skip them; group quick steps that change together into one target whose function calls the smaller functions (for example, one target that writes all of a section's tables and charts).
- Prioritize readability (see global CLAUDE.md, "Approach"); prefer widely adopted packages to reinventing patterns using base R. Examples: dplyr, tidyr, purrr, stringr, readr, glue, forcats, scales, httr2, here
- Roxygen: title is one short imperative sentence ending in a period. Say what the function does; leave out how it works and why, unless the reason isn't obvious from the code. Use bullet lists for categories or steps. Skip cross-references to other functions unless needed.
- Chart docs: one line, `Caption: ...`; no notes about where the caption goes.
- Comments on constants: one line, or none when the name says it.
- Use ASCII in labels and docs (hyphen, not en dash or Unicode minus); `m²` and `≥` are fine.
- Dates shown to people (captions, labels, chart text) as M/D/YYYY; dates used only in code (parameters, file names, queries) as YYYY-MM-DD.
