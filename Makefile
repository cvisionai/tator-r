SCHEMA_PATH ?= ../../../api/main/schema/schema.yaml

.PHONY: generate document test check install explorer clean

generate:
	Rscript tools/generate_wrappers.R "$(SCHEMA_PATH)" R/api-generated.R inst/endpoints-reference.md
	cp inst/llms.txt llms.txt
	mkdir -p pkgdown/assets
	cp inst/llms.txt pkgdown/assets/llms.txt
	cp inst/endpoints-reference.md pkgdown/assets/llms-full.txt
	Rscript -e "roxygen2::roxygenise('.')"

document:
	Rscript -e "roxygen2::roxygenise('.')"

test:
	Rscript -e "testthat::test_local('.')"

check:
	_R_CHECK_FORCE_SUGGESTS_=false Rscript -e "rcmdcheck::rcmdcheck('.', args = c('--no-manual'), error_on = 'note')"

install:
	R CMD INSTALL .

explorer:
	Rscript -e "shiny::runApp('examples/shiny_explorer', host = '127.0.0.1', port = 8787, launch.browser = FALSE)"

clean:
	rm -rf *.Rcheck *.tar.gz
