# One fault, in a process of its own: run.R starts it. It answers the fault's
# probes, then runs the test files in turn until one fails.
args <- commandArgs(trailingOnly = TRUE)
job <- readRDS(args[[1L]])
.libPaths(c(job$lib, .libPaths()))
Sys.setenv(NOT_CRAN = "true")
suppressPackageStartupMessages(library(robotstxtr))

if (!is.null(job$r_file)) {
  ns <- asNamespace("robotstxtr")
  for (name in ls(ns, all.names = TRUE)) unlockBinding(name, ns)
  sys.source(job$r_file, envir = ns)
}

columns <- c("url_decision", "reason", "matched_line", "group_token",
             "rfc9309_basis", "rfc9309_basis_points")
answer <- function(p) {
  tryCatch({
    out <- suppressMessages(robots_evaluate_text_v1(
      p$body, paste0("https://example.com", p$path), p$token,
      reader = job$backend, url_normalization = "none"
    ))$results
    do.call(paste, c(lapply(out[intersect(columns, names(out))],
                            as.character), sep = " "))
  }, error = function(e) paste("error:", conditionMessage(e)))
}
result <- list(answers = lapply(job$probes, answer), failed = list())
saveRDS(result, args[[2L]])

for (file in job$tests) {
  run <- as.data.frame(testthat::test_file(
    file.path(job$source, "tests", "testthat", file), reporter = "silent",
    package = "robotstxtr", load_package = "installed",
    stop_on_failure = FALSE
  ))
  bad <- unique(run$test[run$failed > 0 | run$error])
  bad <- setdiff(bad, job$known[[file]])
  result$failed[[file]] <- bad
  saveRDS(result, args[[2L]])
  if (length(bad) > 0L && !job$all) break
}
result$done <- TRUE
saveRDS(result, args[[2L]])
