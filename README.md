# tator

R client for [Tator](https://www.tator.io), a web-based video and image annotation platform developed by [CVision AI](https://www.cvisionai.com).

## Installation

Install directly from GitHub:

```r
# install.packages("remotes")
remotes::install_github("cvisionai/tator-r")
```

Or from a local checkout of this repository:

```r
R CMD INSTALL scripts/packages/tator-r
```

## Quick Start

```r
library(tator)

# Connects to the server, caches the OpenAPI schema with ETag validation,
# and binds all API operations dynamically.
api <- get_api(
  host = "https://cloud.tator.io",
  token = Sys.getenv("TATOR_TOKEN")
)

# Style 1: Dynamic methods on the API client (mirrors tator-py)
medias <- api$get_media_list(project = 1, stop = 50)

# Style 2: Pipe-friendly static wrappers with native ?tator_* help
medias <- api |>
  tator_get_media_list(project = 1, stop = 50)

# Convert responses to a data frame / tibble (flattening `attributes`)
df <- to_dataframe(medias)

# Paginate large queries
all_locs <- paginate_all(
  api,
  "get_localization_list",
  project = 1,
  batch_size = 1000,
  as_df = TRUE
)

# Bulk create with automatic chunking, retries, and adaptive backoff
responses <- chunked_create(
  api$create_localization_list,
  project = 1,
  body = localization_specs,
  chunk_size = 500
)

# Upload & download media via presigned object storage URLs
res <- upload_media(api, type_id = 12, path = "video.mp4")
download_media(api, medias[[1]], out_path = "downloaded.mp4", quality = 720, media_type = "streaming")
```

## Discovering Endpoints & Agent-Friendly Docs

Inspect live endpoints and parameter descriptions directly in R (human or machine-readable):

```r
api$operations("localization")
api$help("get_localization_list")                    # styled console output
api$help("get_localization_list", format = "json")   # structured JSON for scripts / AI agents
tator_guide("llms")                                  # bundled quick-reference guide
tator_guide("endpoints")                             # compact table of all 239 endpoints
```

For AI coding agents and LLM tooling, this package ships:
- [`llms.txt`](https://github.com/cvisionai/tator-r/blob/main/llms.txt) (also bundled at `inst/llms.txt` and published at `/llms.txt` via `pkgdown`)
- [`inst/endpoints-reference.md`](https://github.com/cvisionai/tator-r/blob/main/inst/endpoints-reference.md) (compact 239-endpoint reference table, also published as `/llms-full.txt`)
- [`inst/skills/tator-r/SKILL.md`](https://github.com/cvisionai/tator-r/blob/main/inst/skills/tator-r/SKILL.md) (bundled Agent Skill)
- [`AGENTS.md`](https://github.com/cvisionai/tator-r/blob/main/AGENTS.md) (architecture, dev commands, and package invariants)

## Examples

- **Interactive Shiny Explorer GUI:** [`examples/shiny_explorer/app.R`](https://github.com/cvisionai/tator-r/blob/main/examples/shiny_explorer/app.R) — enter any Tator Host & Token to browse media, preview frames, plot flattened attributes, test uploads/downloads, and inspect the live OpenAPI schema (`make explorer`).
- **Walkthrough Notebook:** [`examples/notebooks/tator_walkthrough.Rmd`](https://github.com/cvisionai/tator-r/blob/main/examples/notebooks/tator_walkthrough.Rmd) — end-to-end R Markdown showcase covering queries, `to_dataframe()`, `ggplot2` visualizations, `chunked_create()`, presigned transfers, and error handling.

## Development

```sh
make generate   # Regenerate thin static wrappers + roxygen docs from schema.yaml
make test       # Run testthat unit tests (and live integration tests if TATOR_HOST/TATOR_TOKEN set)
make check      # Run R CMD check
```
