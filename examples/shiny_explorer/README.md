# Tator R Shiny Explorer

Interactive Shiny GUI for testing and exploring the `tator` R client against any Tator server (`https://cloud.tator.io`, local Docker Compose, etc.).

## Prerequisites

Install the `tator` package and Shiny UI dependencies:

```r
install.packages(c("shiny", "bslib", "DT", "ggplot2"))
```

## Running

From `scripts/packages/tator-r`:

```sh
make explorer
```

Or directly in R:

```r
shiny::runApp("examples/shiny_explorer", port = 8787)
```

Then open <http://127.0.0.1:8787> in your browser, enter your **Tator Host** and **Tator Token**, and click **Connect**.
