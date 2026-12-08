# Tator R Walkthrough Notebook

[tator_walkthrough.Rmd](tator_walkthrough.Rmd) is an R Markdown notebook
designed both for showcasing `tator-r` to R users and as a gentle introduction
for non-R developers.

## How to Open or Render

- **RStudio / Positron / VS Code:** Open `tator_walkthrough.Rmd` and click
  **Knit** (or run individual chunks interactively).
- **Command line (HTML report, requires `pandoc` or Quarto):**
  ```sh
  export TATOR_HOST="https://cloud.tator.io"
  export TATOR_TOKEN="your-api-token"
  Rscript -e "rmarkdown::render('examples/notebooks/tator_walkthrough.Rmd')"
  ```
- **Command line (Markdown + PNG figures via `knitr`, no pandoc required):**
  ```sh
  Rscript -e "knitr::knit('examples/notebooks/tator_walkthrough.Rmd', output = '/tmp/tator_walkthrough.md')"
  ```

If `TATOR_TOKEN` is not set, the notebook automatically renders in offline
preview mode with sample data so all data-frame and `ggplot2` examples still
execute cleanly.
