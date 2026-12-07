# The coverage baseline (ROBO-ackuvkaa): per-function line coverage of R/
# and of the C++ glue in src/, which the v2 suite must match or beat before
# the cutover (design/test-refactor-spec.md rev 2, section 6, Phase 4).
#
#   ROBOTSTXTR_TEST_SUITE=legacy \
#     Rscript dev/test-audit/coverage-baseline.R <output directory> [filter]
#
# writes coverage-baseline.csv and coverage-baseline.rds (the covr object,
# for a later per-line comparison). Without `filter`, it runs
# covr::package_coverage(type = "tests"), which runs tests/testthat.R and so
# follows ROBOTSTXTR_TEST_SUITE (legacy, v2 or both; legacy when unset). With
# `filter`, a testthat file filter, it runs only the matching legacy test
# files, for a trial.
#
# It mirrors fleet-ci's T2 `coverage` job: covr reads .covrignore (the
# vendored matchers are excluded) and the default exclusions (cpp11.cpp,
# R/cpp11.R), the slow tier runs (ROBOTSTXTR_SLOW_TESTS unset), the timing
# tier does not (ROBOTSTXTR_TIMING unset) and NOT_CRAN is unset, so the
# skip_on_cran() network tests of test-security.R and test-osv.R skip. covr
# rebuilds the C++ with --coverage at -O0: expect 20 to 60 minutes for the
# whole legacy suite. covr is not in DESCRIPTION; it must be installed.
#
# A row is one function (covr's `functions` column). gcov rows for src/ that
# carry no function name are kept per line instead: function is empty and
# first_line is that line. Rows are sorted, and the header holds no
# timestamp, so a rerun at the same commit writes the same bytes.

local({
  file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
  here <- dirname(sub("^--file=", "", file_arg[[1L]]))
  sys.source(file.path(here, "audit-common.R"), envir = globalenv())
})

# covr's own line table, as covr::percent_coverage() counts it: each
# expression covers every line from its first to its last, and a line counts
# as covered only when every expression on it ran (the minimum), blank lines
# excluded. The rows below partition that table, so their `lines` and
# `covered` add up to the header's overall figure.
per_function <- function(cov) {
  lines <- covr::tally_coverage(cov, by = "line")
  lines$functions <- as.character(lines$functions)
  lines$functions[is.na(lines$functions)] <- ""
  unit <- ifelse(nzchar(lines$functions),
                 paste(lines$filename, lines$functions, sep = "\r"),
                 paste(lines$filename, lines$line, sep = "\r"))
  out <- do.call(rbind, lapply(split(lines, unit), function(u) {
    covered <- sum(u$value > 0)
    data.frame(
      file = u$filename[[1L]],
      function_name = u$functions[[1L]],
      first_line = min(u$line),
      lines = nrow(u),
      covered = covered,
      percent = sprintf("%.2f", 100 * covered / nrow(u)),
      stringsAsFactors = FALSE
    )
  }))
  out <- out[order(out$file, out$first_line, out$function_name,
                   method = "radix"), ]
  rownames(out) <- NULL
  out
}

main <- function(args) {
  script_dir <- audit_script_dir()
  root <- audit_root(script_dir)
  outdir <- audit_outdir(args)
  filter <- if (length(args) >= 2L) args[[2L]] else NULL
  if (!requireNamespace("covr", quietly = TRUE)) {
    stop("covr is not installed", call. = FALSE)
  }
  # testthat's skip_on_cran() reads NOT_CRAN the same way.
  if (isTRUE(as.logical(Sys.getenv("NOT_CRAN")))) {
    stop("unset NOT_CRAN, as the T2 coverage job has it", call. = FALSE)
  }
  if (!nzchar(Sys.getenv("ROBOTSTXTR_TEST_SUITE"))) {
    Sys.setenv(ROBOTSTXTR_TEST_SUITE = "legacy")
  }

  cov <- if (is.null(filter)) {
    covr::package_coverage(root, type = "tests", quiet = TRUE)
  } else {
    code <- sprintf(
      paste0("testthat::test_dir(%s, filter = %s, package = \"robotstxtr\",",
             " load_package = \"installed\", stop_on_failure = FALSE)"),
      deparse(file.path(root, "tests", "testthat")), deparse(filter)
    )
    covr::package_coverage(root, type = "none", code = code, quiet = TRUE)
  }
  saveRDS(cov, file.path(outdir, "coverage-baseline.rds"))

  rows <- per_function(cov)
  overall <- covr::percent_coverage(cov)
  if (!isTRUE(all.equal(100 * sum(rows$covered) / sum(rows$lines),
                        overall))) {
    stop("the per-function rows do not add up to covr's overall figure",
         call. = FALSE)
  }
  header <- audit_header(
    root, "coverage-baseline.csv", packages = c("covr", "testthat"),
    extra = c(
      paste0("tests: ", if (is.null(filter)) {
        "tests/testthat.R (type = \"tests\")"
      } else {
        paste0("tests/testthat/, filter ", filter)
      }),
      paste0("overall line coverage: ", sprintf("%.2f", overall), "% (",
             sum(rows$covered), " of ", sum(rows$lines),
             " lines; the rows add up to it)"),
      "exclusions: .covrignore and covr's defaults (src/cpp11.cpp, R/cpp11.R)",
      "src/ rows without a gcov function name are per line"
    )
  )
  write_audit_csv(rows, file.path(outdir, "coverage-baseline.csv"), header)
  invisible(NULL)
}

main(commandArgs(trailingOnly = TRUE))
