# Standalone runner for the union replay's tests, from the package root:
#   Rscript dev/union-replay/tests/run.R
# The frozen records and the fixtures are read from the git objects of
# robotstxt-cpp-bing and robotstxtyandex: UNION_REPLAY_BING and
# UNION_REPLAY_YANDEX name those checkouts, by default the ones beside this
# repository's main checkout. No gate runs this file, and no network is used.
ur_beside <- function(name) {
  common <- system2("git", c("rev-parse", "--path-format=absolute",
                             "--git-common-dir"), stdout = TRUE)
  file.path(dirname(dirname(common)), name)
}
ur_siblings <- c(UNION_REPLAY_BING = "robotstxt-cpp-bing",
                 UNION_REPLAY_YANDEX = "robotstxtyandex")
for (ur_var in names(ur_siblings)) {
  if (!nzchar(Sys.getenv(ur_var))) {
    do.call(Sys.setenv,
            stats::setNames(list(ur_beside(ur_siblings[[ur_var]])), ur_var))
  }
  if (!dir.exists(Sys.getenv(ur_var))) {
    stop("set ", ur_var, " to a ", ur_siblings[[ur_var]], " checkout",
         call. = FALSE)
  }
}
pkgload::load_all(".", quiet = TRUE)
# One process: a parallel one would not have the package loaded from source.
Sys.setenv(TESTTHAT_PARALLEL = "false")
testthat::test_dir("dev/union-replay/tests", stop_on_failure = TRUE)
