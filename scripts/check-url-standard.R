#!/usr/bin/env Rscript
# check-url-standard v1
#
# Every call in R/*.R of a rurl function that has the argument `url_standard`
# must pass it. rurl's default has changed before, and a call without the
# argument would read URLs in another way after such a change (#222).
#
#   Rscript scripts/check-url-standard.R [root]   # root defaults to "."
#
# A cheap gate of the fleet-ci local gate (.fleet-ci.yml). Needs rurl. Exit 1 on
# any such call, naming its file and line, on a rurl function that is passed on
# instead of called, and on finding no call at all, which would let the check
# pass vacuously. The optional root points the check at a copy of the tree, for
# the red cases.

args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[[1L]] else "."
r_files <- sort(list.files(file.path(root, "R"), pattern = "[.]R$",
                           full.names = TRUE))

# The parse data of R writes `rurl::f(...)` as an expression that holds the
# expression `rurl::f`, a bracket, and the arguments with their names.
calls_of <- function(file) {
  data <- utils::getParseData(parse(file, keep.source = TRUE))
  at <- which(data$token == "SYMBOL_PACKAGE" & data$text == "rurl")
  found <- lapply(at, function(i) {
    of <- data$parent[[i]]
    name <- data$text[data$parent == of &
                        data$token %in% c("SYMBOL_FUNCTION_CALL", "SYMBOL")]
    call <- data$parent[data$id == of]
    inside <- data[data$parent == call, ]
    inside <- inside[order(inside$line1, inside$col1), ]
    named <- which(inside$token == "SYMBOL_SUB" & inside$text == "url_standard")
    # `url_standard = ` with nothing after it would mean the default.
    passed <- length(named) == 1L &&
      identical(inside$token[named + 1:2], c("EQ_SUB", "expr"))
    data.frame(where = sprintf("R/%s:%d", basename(file), data$line1[[i]]),
               name = name, called = "'('" %in% inside$token &&
                 identical(inside$id[[1L]], of), passed = passed)
  })
  do.call(rbind, found)
}

calls <- do.call(rbind, lapply(r_files, calls_of))
if (!is.null(calls)) {
  reads <- vapply(calls$name, function(name) {
    "url_standard" %in% names(formals(getExportedValue("rurl", name)))
  }, NA)
  calls <- calls[reads, ]
}
if (is.null(calls) || nrow(calls) == 0L) {
  cat("check-url-standard: no rurl call with `url_standard` in R/*.R; ",
      "the check would pass vacuously\n", sep = "")
  quit(status = 1L)
}
bad <- calls[!calls$called | !calls$passed, ]
if (nrow(bad) > 0L) {
  cat(sprintf("check-url-standard: %s: rurl::%s() without `url_standard`\n",
              bad$where, bad$name), sep = "")
  quit(status = 1L)
}
cat(sprintf("check-url-standard: %d rurl calls in R/ name their URL standard\n",
            nrow(calls)))
