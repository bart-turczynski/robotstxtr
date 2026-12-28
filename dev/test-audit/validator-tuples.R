# The validator tuple snapshot (ROBO-ackuvkaa): every (code, severity, line)
# the three exported validators return while the legacy suite runs, keyed by
# test file, test title and a hash of the input. Phase 2 of the test
# refactor (design/test-refactor-spec.md rev 2, section 6) seeds its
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
# recorded. A call that errors is not recorded, and the header and the run
# output say how many did. A failure of the capture itself leaves the test
# alone and stops the run at the end, writing nothing.
#
# input_sha256 is the SHA-256 of the call's input bytes (each element
# followed by a NUL); for robots_validate_url() a local test server's
# authority (127.0.0.1 or localhost and its port, which change every run) is
# replaced by `<local>` first. Each row also names its document: component
# (origin or destination), source_id and document_sha256, the SHA-256 of
# the validated body (for a supplied text, its input hash; for a fetched
# source with no stored body, ""). So two bodies served at one URL, and the
# documents of one multi-URL call, stay apart. A diagnostic about an invalid
# input URL has no document and keeps its input_id. A document that draws
# no diagnostic gets a row with an empty code. Rows are unique: in_call
# counts a row's repeats within one call, calls the validator calls that
# produced it. They are sorted, so a rerun at the same commit writes the
# same bytes.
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
tuples$calls <- 0L
tuples$errors <- 0L
tuples$capture_errors <- character()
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

# The SHA-256 of each validated document, named by its source_id. A supplied
# text is its own document; robots_validate_url() keeps the fetched bodies in
# its local `fetched` (origin rows and opt-in destination rows), and a source
# that stored no body gets "" (its acquisition rows still say why).
document_hashes <- function(fun, input, fetched, value) {
  if (!identical(fun, "robots_validate_url")) {
    ids <- value$documents$source_id
    return(stats::setNames(rep(input_hash(fun, input), length(ids)), ids))
  }
  body_hashes <- function(frame) {
    if (is.null(frame) || !nrow(frame)) {
      return(character())
    }
    hashes <- vapply(frame$body, function(body) {
      if (is.raw(body)) cli::hash_raw_sha256(body) else ""
    }, character(1L))
    stats::setNames(hashes, frame$source_id)
  }
  c(body_hashes(fetched$robots), body_hashes(fetched$destinations))
}

# One validator call's rows: one per distinct (document, diagnostic) with
# `in_call` counting its repeats inside the call, plus an empty-code row for
# each document that drew no diagnostic. Diagnostics without a document (an
# invalid input URL) keep their input_id instead.
call_rows <- function(fun, input, fetched, value) {
  hashes <- document_hashes(fun, input, fetched, value)
  pick <- function(d, component) {
    if (is.null(d) || !nrow(d)) {
      return(NULL)
    }
    data.frame(component = component, source_id = d$source_id,
               input_id = d$input_id, code = d$code, severity = d$severity,
               line = d$line, stringsAsFactors = FALSE)
  }
  diag <- rbind(pick(value$diagnostics, "origin"),
                pick(value$destination_diagnostics, "destination"))
  doc_frame <- function(d, component) {
    ids <- as.character(d$source_id)
    data.frame(component = rep(component, length(ids)), source_id = ids,
               stringsAsFactors = FALSE)
  }
  documents <- rbind(doc_frame(value$documents, "origin"),
                     doc_frame(value$destination_documents, "destination"))
  quiet <- documents[!(paste(documents$component, documents$source_id) %in%
                         paste(diag$component, diag$source_id)), ,
                     drop = FALSE]
  if (nrow(quiet)) {
    diag <- rbind(diag, data.frame(
      component = quiet$component, source_id = quiet$source_id,
      input_id = NA_integer_, code = "", severity = "", line = NA_integer_,
      stringsAsFactors = FALSE
    ))
  }
  if (is.null(diag)) {
    diag <- data.frame(component = "origin", source_id = NA_character_,
                       input_id = NA_integer_, code = "", severity = "",
                       line = NA_integer_, stringsAsFactors = FALSE)
  }
  rows <- data.frame(
    file = tuples$file, test = tuples$test, validator = fun,
    input_sha256 = input_hash(fun, input), diag[c("component", "source_id")],
    document_sha256 = unname(hashes[diag$source_id]),
    diag[c("input_id", "code", "severity", "line")],
    stringsAsFactors = FALSE
  )
  key <- do.call(paste, c(rows, sep = "\u001f"))
  first <- !duplicated(key)
  out <- rows[first, , drop = FALSE]
  out$in_call <- as.integer(table(factor(key, levels = key[first])))
  out
}

tuple_leave <- function(fun, input, fetched, value) {
  tuples$depth <- tuples$depth - 1L
  if (tuples$depth > 0L) {
    return(invisible(NULL))
  }
  tuples$calls <- tuples$calls + 1L
  if (!inherits(value, "robots_validations")) {
    tuples$errors <- tuples$errors + 1L
    return(invisible(NULL))
  }
  # A capture bug must neither fail the test it runs in nor pass unseen:
  # it is kept and stops the run at the end.
  rows <- tryCatch(call_rows(fun, input, fetched, value), error = function(e) {
    tuples$capture_errors <- c(tuples$capture_errors, paste0(
      tuples$file, " / ", tuples$test, ": ", conditionMessage(e)
    ))
    NULL
  })
  tuples$rows[[length(tuples$rows) + 1L]] <- rows
  invisible(NULL)
}

trace_validator <- function(fun, arg, ns) {
  exit <- bquote(
    tuple_leave(
      .(fun),
      tryCatch(get(.(arg), inherits = FALSE), error = function(e) NULL),
      tryCatch(get("fetched", inherits = FALSE), error = function(e) NULL),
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
  # testthat's skip_on_cran() reads NOT_CRAN the same way.
  if (isTRUE(as.logical(Sys.getenv("NOT_CRAN")))) {
    stop("unset NOT_CRAN: test-security.R and test-osv.R must not run ",
         "their network tests natively", call. = FALSE)
  }

  pkgload::load_all(root, helpers = FALSE, quiet = TRUE)
  ns <- asNamespace("robotstxtr")
  trace_validator("robots_validate_text", "robots_txt", ns)
  trace_validator("robots_validate_full", "robots_txt", ns)
  trace_validator("robots_validate_url", "url", ns)

  # One process: a parallel one would run without the traces.
  Sys.setenv(TESTTHAT_PARALLEL = "false")
  testthat::test_dir(
    file.path(root, "tests", "testthat"),
    filter = filter,
    package = "robotstxtr",
    load_package = "none",
    reporter = tuple_reporter(),
    stop_on_failure = FALSE
  )

  if (length(tuples$capture_errors)) {
    stop("the tuple capture failed on ", length(tuples$capture_errors),
         " call(s):\n", paste(tuples$capture_errors, collapse = "\n"),
         call. = FALSE)
  }
  rows <- do.call(rbind, tuples$rows)
  if (is.null(rows)) {
    stop("no validator call was recorded", call. = FALSE)
  }
  # Each call contributes a key at most once (call_rows() collapsed its
  # repeats into in_call), so `calls` counts validator calls.
  key <- do.call(paste, c(rows, sep = "\u001f"))
  first <- !duplicated(key)
  out <- rows[first, ]
  out$calls <- as.integer(table(factor(key, levels = key[first])))
  out <- out[order(out$file, out$test, out$validator, out$input_sha256,
                   out$component, out$source_id, out$document_sha256,
                   out$input_id, out$line, out$code, out$severity,
                   out$in_call, method = "radix"), ]
  rownames(out) <- NULL
  recorded <- tuples$calls - tuples$errors
  header <- audit_header(
    root, "validator-tuples.csv", packages = c("testthat", "pkgload"),
    extra = c(
      paste0("source: tests/testthat/, filter ",
             if (is.null(filter)) "<none>" else filter),
      paste0("validator calls: ", tuples$calls, ", recorded ", recorded,
             ", errored and left out ", tuples$errors),
      paste0("columns: one row per distinct (call input, document, ",
             "diagnostic); in_call counts its repeats inside one call, ",
             "calls the validator calls that produced it")
    )
  )
  write_audit_csv(out, file.path(outdir, "validator-tuples.csv"), header)
  message(tuples$calls, " validator calls: ", recorded, " recorded, ",
          tuples$errors, " errored and left out")
  invisible(NULL)
}

main(commandArgs(trailingOnly = TRUE))
