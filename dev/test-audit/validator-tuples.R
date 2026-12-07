# The validator tuple snapshot (ROBO-ackuvkaa): every (code, severity, line)
# the three exported validators return while the legacy suite runs, keyed by
# test file, test title and a hash of the input. Phase 2 of the test
# refactor (_scratch/test-refactor-spec.md rev 2, section 6) seeds its
# structured diagnostic tables from it.
#
#   Rscript dev/test-audit/validator-tuples.R <output directory> [filter]
#
# writes validator-tuples.csv. `filter` is a testthat file filter (a regular
# expression on the test file name without `test-` and `.R`) for a trial
# run on a few files; without it the whole legacy suite runs, which takes
# well over ten minutes. Run it in an R session of its own, never inside a
# coverage run: the tracer would distort the counts.
#
# The package is loaded from source with pkgload::load_all(), as
# devtools::test() does, and robots_validate_text(), robots_validate_full()
# and robots_validate_url() are traced in its namespace, so a call made bare
# or through robotstxtr:: is seen alike. Only the outermost validator call is
# recorded. A call that errors is not recorded; one that returns no
# diagnostic gets a row with an empty code. input_sha256 is the SHA-256 of
# the input bytes (each element followed by a NUL); for robots_validate_url()
# a local test server's authority (127.0.0.1 or localhost and its port,
# which change every run) is replaced by `<local>` first. Rows are unique,
# with `calls` counting repeats, and sorted, so a rerun at the same commit
# writes the same bytes.
#
# NOT_CRAN must be unset: test-security.R and test-osv.R must not run their
# network tests natively.

local({
  file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
  here <- dirname(sub("^--file=", "", file_arg[[1L]]))
  sys.source(file.path(here, "audit-common.R"), envir = globalenv())
})

tuples <- new.env()
tuples$rows <- list()
tuples$depth <- 0L
tuples$file <- NA_character_
tuples$test <- NA_character_

input_hash <- function(fun, x) {
  if (is.null(x)) {
    return(NA_character_)
  }
  if (is.raw(x)) {
    return(cli::hash_raw_sha256(x))
  }
  if (!is.character(x)) {
    return(NA_character_)
  }
  if (identical(fun, "robots_validate_url")) {
    x <- sub("^([A-Za-z]+://)(127[.]0[.]0[.]1|localhost)(:[0-9]+)?",
             "\\1<local>", x)
  }
  bytes <- unlist(lapply(x, function(s) c(charToRaw(s), as.raw(0L))))
  cli::hash_raw_sha256(if (is.null(bytes)) raw() else bytes)
}

tuple_enter <- function() {
  tuples$depth <- tuples$depth + 1L
}

tuple_leave <- function(fun, input, value) {
  tuples$depth <- tuples$depth - 1L
  if (tuples$depth > 0L || !inherits(value, "robots_validations")) {
    return(invisible(NULL))
  }
  d <- value$diagnostics
  row <- if (nrow(d)) {
    data.frame(code = d$code, severity = d$severity, line = d$line,
               stringsAsFactors = FALSE)
  } else {
    data.frame(code = "", severity = "", line = NA_integer_,
               stringsAsFactors = FALSE)
  }
  row <- data.frame(file = tuples$file, test = tuples$test, validator = fun,
                    input_sha256 = input_hash(fun, input), row,
                    stringsAsFactors = FALSE)
  tuples$rows[[length(tuples$rows) + 1L]] <- row
  invisible(NULL)
}

trace_validator <- function(fun, arg, ns) {
  exit <- bquote(
    tuple_leave(
      .(fun),
      tryCatch(get(.(arg), inherits = FALSE), error = function(e) NULL),
      returnValue(NULL)
    )
  )
  # Both expressions run in the validator's frame, whose enclosures end in
  # the global environment, where this script defines the two functions.
  suppressMessages(trace(
    fun, tracer = quote(tuple_enter()), exit = exit, where = ns,
    print = FALSE
  ))
}

tuple_reporter <- function() {
  generator <- R6::R6Class(
    "TupleReporter",
    inherit = testthat::CheckReporter,
    public = list(
      start_file = function(filename) {
        tuples$file <- basename(filename)
        super$start_file(filename)
      },
      start_test = function(context, test) {
        tuples$test <- test
        super$start_test(context, test)
      },
      end_test = function(context, test) {
        tuples$test <- NA_character_
        super$end_test(context, test)
      }
    )
  )
  generator$new()
}

main <- function(args) {
  script_dir <- audit_script_dir()
  root <- audit_root(script_dir)
  outdir <- audit_outdir(args)
  filter <- if (length(args) >= 2L) args[[2L]] else NULL
  if (identical(Sys.getenv("NOT_CRAN"), "true")) {
    stop("unset NOT_CRAN: test-security.R and test-osv.R must not run ",
         "their network tests natively", call. = FALSE)
  }
  header <- audit_header(
    root, "validator-tuples.csv", packages = c("testthat", "pkgload"),
    extra = c(
      paste0("source: tests/testthat/, filter ",
             if (is.null(filter)) "<none>" else filter),
      "columns: one row per distinct tuple; calls counts its repeats"
    )
  )

  pkgload::load_all(root, helpers = FALSE, quiet = TRUE)
  ns <- asNamespace("robotstxtr")
  trace_validator("robots_validate_text", "robots_txt", ns)
  trace_validator("robots_validate_full", "robots_txt", ns)
  trace_validator("robots_validate_url", "url", ns)

  testthat::test_dir(
    file.path(root, "tests", "testthat"),
    filter = filter,
    package = "robotstxtr",
    load_package = "none",
    reporter = tuple_reporter(),
    stop_on_failure = FALSE
  )

  rows <- do.call(rbind, tuples$rows)
  if (is.null(rows)) {
    stop("no validator call was recorded", call. = FALSE)
  }
  key <- do.call(paste, c(rows, sep = "\u001f"))
  first <- !duplicated(key)
  out <- rows[first, ]
  out$calls <- as.integer(table(factor(key, levels = key[first])))
  out <- out[order(out$file, out$test, out$validator, out$input_sha256,
                   out$line, out$code, out$severity, method = "radix"), ]
  rownames(out) <- NULL
  write_audit_csv(out, file.path(outdir, "validator-tuples.csv"), header)
  message(length(tuples$rows), " validator calls recorded")
  invisible(NULL)
}

main(commandArgs(trailingOnly = TRUE))
