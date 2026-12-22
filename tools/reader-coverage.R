# From the source root, run Rscript --vanilla tools/reader-coverage.R
# to print the offline reference as Markdown.
Sys.setenv(MAKEFLAGS = "-j1")
pkgload::load_all(quiet = TRUE, helpers = FALSE)
source("tests/testthat/helper-spec-runner.R")
source("tests/spec/ai-readers/family.R")
source("tests/spec/reader-map.R")
coverage <- reader_map("tests/spec", robots_engine_contract_v1()$readers)
cat(render_reader_map(coverage), sep = "\n")
