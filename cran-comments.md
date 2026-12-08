## Test environments

* Local macOS (arm64, R 4.6.2): `R CMD check --as-cran --no-manual`
* GitHub Actions (`cvisionai/tator-r` R-CMD-check workflow):
  * `macos-latest` (R release)
  * `windows-latest` (R release)
  * `ubuntu-latest` (R release)
  * `ubuntu-latest` (R oldrel-1)
* TODO before final upload: Win-Builder (`R-devel` and `R-release`) via
  `devtools::check_win_devel()` / `devtools::check_win_release()` (or upload
  tarball to <https://win-builder.r-project.org/>)

## R CMD check results

0 errors | 0 warnings | 1 note

* This is a new release (`tator` 0.1.0).

## Downstream dependencies

There are currently no downstream dependencies for this package.

## Additional notes

* Live API examples are wrapped in `\dontrun{}` because they require an
  authenticated Tator server token (`TATOR_TOKEN`) and server-specific project,
  media, or state IDs. Offline utilities (`to_dataframe()`, `tator_filter()`,
  `tator_encode_search()`, `to_sf()`) have runnable examples.
* Optional heavy dependencies (`magick`, `sf`, `tibble`, `ggplot2`) are listed
  in `Suggests` and guarded with `requireNamespace()`.
* The OpenAPI schema cache is strictly in-memory (no writes to the user's
  filesystem).
