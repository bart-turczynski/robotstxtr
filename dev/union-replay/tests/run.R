# Standalone runner for the union replay's tests, from the package root:
#   Rscript dev/union-replay/tests/run.R
# The frozen records are read from robotstxt-cpp-bing's git objects:
# UNION_REPLAY_BING names that checkout, by default the one beside this
# repository's main checkout. No gate runs this file, and no network is used.
ur_default_bing <- function() {
  common <- system2("git", c("rev-parse", "--path-format=absolute",
                             "--git-common-dir"), stdout = TRUE)
  file.path(dirname(dirname(common)), "robotstxt-cpp-bing")
}
if (!nzchar(Sys.getenv("UNION_REPLAY_BING"))) {
  Sys.setenv(UNION_REPLAY_BING = ur_default_bing())
}
if (!dir.exists(Sys.getenv("UNION_REPLAY_BING"))) {
  stop("set UNION_REPLAY_BING to a robotstxt-cpp-bing checkout",
       call. = FALSE)
}
pkgload::load_all(".", quiet = TRUE)
testthat::test_dir("dev/union-replay/tests", stop_on_failure = TRUE)
