#' Compute the grouping keys used by robots_fetch
#'
#' A key is the address of the robots.txt file that covers a URL: its scheme,
#' host and port, then `/robots.txt`. URLs with the same key share one file, so
#' [robots_fetch()] and the other functions that fetch ask for it once per call;
#' only [robots_compare_fetches()] repeats requests. This function makes no
#' request.
#'
#' @param url Character vector of input URLs.
#' @return An unnamed character vector in input order. Invalid inputs have
#'   missing keys. This uses the same offline origin rules as [robots_fetch()].
#'   A key does not establish that the guard will allow a request.
#'
#'   A key is `NA` for exactly the URLs that [robots_evaluate_url_v1()]
#'   answers with `error_class = "robots_invalid_url"` when `reader`,
#'   `url_normalization` and `url_steps` are left at their defaults. A URL
#'   with a key gets no such error there.
#' @examples
#' robots_origin_key(c("https://example.com/a?b=1", "HTTPS://EXAMPLE.com:443/",
#'                     "http://example.com/", "example.com"))
#' @export
robots_origin_key <- function(url) {
  url <- validate_url_type(url)
  robots_origin(url)
}

#' Collect private evidence during one robots_fetch call
#'
#' For authorized operators only. Pass a fresh collector as `capture` to
#' [robots_fetch()]. No extra requests or lookups are made. Diagnostics
#' consume time within the same deadlines. Use bounded batches.
#'
#' Only use with permission to retain sensitive data and encrypted private
#' storage. This in-memory collector provides no access control, encryption
#' or automatic deletion. Protect the ordinary result too. Inspection and
#' serialization can reveal credentials, cookies, addresses and binary data.
#' Keep these objects out of logs. Only the collector's display methods and
#' `summary()` give counts alone; the ordinary result's leave out URLs and
#' other input text (see [robots_display]). Extraction returns sensitive data
#' invisibly.
#'
#' @param call_id A nonempty string unique to the call, assigned by the caller.
#' @param include_sensitive Set to `TRUE` to consent to retaining queries,
#'   arbitrary headers and bodies, input URLs and private network diagnostics.
#'   Otherwise construction fails before any acquisition.
#'   Use plain vectors with optional names as fetch inputs.
#' @param capture A collector created by `robots_capture()`.
#' @return `robots_capture()` returns a single-use collector.
#'   `robots_capture_data()` returns a private list with schema, call ID,
#'   versions, controls (`redirect_limit` and `connect_timeout` as used
#'   among them), policy and the original `result`, including both
#'   maps when requested. Index `links` by source ID from either table to
#'   get the name in `acquisitions`. Reuse points to the original name.
#'   Invalid inputs remain detached in `result$map`.
#'
#'   Each acquisition contains a fetch evidence row (body omitted here),
#'   two unused fields for a request budget (always `NULL`), and ordered
#'   hops. Times are
#'   double seconds, wall start and end since the Unix epoch and elapsed
#'   from `proc.time()`. Each hop separates the preparation input, prepared
#'   URL, diagnostic observations, guard record, and response. The original
#'   parsed Location is in `response$headers`. The redirect log in
#'   `evidence$redirect_hops` gives the interpreted target, which may fall
#'   back to the original value. A local stop can leave no next preparation
#'   or a prepared hop without a fetch. A hop's `target` is the redirect
#'   log value. Check `ambiguous_location` for conflicting fields, empty
#'   authority or failed resolution. See `local_stop` on the acquisition.
#'
#'   Response bodies are decoded bytes, including redirects and errors.
#'   A missing response differs from an empty raw body. Private components
#'   follow [ssrfr::ssrf_fetch_private()], with ceilings of 65536 header
#'   bytes and 1048576 accepted failure bytes under the guard limits.
#'   Preserve component states, source extent and copy loss separately.
#'   Neither buffer is a wire transcript. Planned method and protocol
#'   are separate from observed reports, which can be unavailable.
#'
#'   A hop's `private$errors` holds what curl said of each attempt that curl
#'   ended with an error, those that failed over to another address included:
#'   the attempt's index, the class of curl's error and its text as raw bytes
#'   (`rawToChar()` reads them). An attempt the guard stopped, as at a size
#'   limit, has no such error. At most 64 attempts and 1024 bytes of each text
#'   are kept. It tells an expired certificate from one for
#'   another host, where `fetch_outcome` is `tls_error` for both. The
#'   text can name the host and the address and repeat words from the server's
#'   certificate, so it is here alone: no result, error message or printed
#'   output holds it. It is for people to read, and its words differ between
#'   versions of curl. An ssrfr build that cannot keep these errors leaves
#'   `private$errors` out.
#'
#'   Check `finished` and `complete` before using records. An interrupted
#'   call leaves `finished` false. Recording errors, incomplete diagnostics
#'   and capped or unavailable payload copies leave `complete` false.
#'   Even a complete record can describe a failed request or unavailable
#'   observations. Never replay a
#'   request to fill a gap.
#' @examples
#' private <- robots_capture("example", include_sensitive = TRUE)
#' result <- robots_fetch("invalid", capture = private)
#' summary(private)
#' evidence <- robots_capture_data(private)
#' @export
robots_capture <- function(call_id, include_sensitive = FALSE) {
  if (!identical(include_sensitive, TRUE) || missing(call_id) ||
        !is.null(attributes(call_id)) || !is_nonempty_string(call_id)) {
    capture_abort()
  }
  x <- new.env(parent = emptyenv())
  class(x) <- "robots_capture"
  x$call_id <- call_id
  x$include_sensitive <- TRUE
  lockBinding("include_sensitive", x)
  x$fresh <- TRUE
  x$finished <- FALSE
  x$loss <- FALSE
  x$links <- character()
  x$acquisitions <- list()
  x
}

capture_abort <- function() {
  robots_abort(
    "A valid private collector, call ID and explicit consent are required.",
    "robotstxtr_capture_error"
  )
}

#' @rdname robots_capture
#' @export
robots_capture_data <- function(capture) {
  if (!is.environment(capture) || !inherits(capture, "robots_capture")) {
    capture_abort()
  }
  invisible(list(
    schema = "robots_capture/v1", call_id = capture$call_id,
    finished = capture$finished, complete = capture$finished && !capture$loss,
    time = capture$time, versions = capture$versions,
    controls = capture$controls, policy = capture$policy,
    result = capture$result, links = capture$links,
    acquisitions = capture$acquisitions
  ))
}

#' @export
summary.robots_capture <- function(object, ...) {
  list(acquisitions = length(object$acquisitions),
       sources = length(object$links))
}

#' @export
format.robots_capture <- function(x, ...) {
  counts <- summary(x)
  sprintf("<private capture> %d acquisitions, %d sources",
          counts$acquisitions, counts$sources)
}

#' @export
print.robots_capture <- function(x, ...) {
  cat(format(x), "\n", sep = "")
  invisible(x)
}

#' @exportS3Method utils::str
str.robots_capture <- function(object, ...) print(object)

capture_clock <- function() {
  list(epoch = as.double(Sys.time()), elapsed = proc.time()[["elapsed"]])
}

capture_time <- function(start) {
  end <- capture_clock()
  list(start = start$epoch, end = end$epoch,
       elapsed = end$elapsed - start$elapsed)
}

# `settings` is the call's fetch settings (R/fetch-settings.R).
capture_start <- function(capture, settings, destination, url) {
  capture_check_fresh(capture)
  capture_check_plain(list(
    url, settings[["fetch_user_agent"]], settings[["safety_level"]],
    settings[["fetch_allow_ranges"]], destination
  ))
  # Earlier builds with the same version lack the private API. Fail before
  # even the first preparation, including on an invalid-only batch.
  required <- c("ssrf_prepare_hop_diagnostic", "ssrf_fetch_private",
                "ssrf_extract_sensitive", "ssrf_hop_record")
  if (!all(required %in% getNamespaceExports(loadNamespace("ssrfr")))) {
    robots_abort("This ssrfr build lacks private capture support.",
                 "robotstxtr_capture_error")
  }
  capture$fresh <- FALSE
  lockBinding("fresh", capture)
  capture$start <- capture_clock()
  capture$versions <- vapply(c("robotstxtr", "ssrfr", "rurl"), function(pkg) {
    as.character(getNamespaceVersion(loadNamespace(pkg)))
  }, character(1L))
  capture$controls <- list(
    fetch_ua = settings[["fetch_user_agent"]],
    timeout = settings[["timeout"]], max_bytes = settings[["max_bytes"]],
    safety_level = settings[["safety_level"]],
    fetch_allow_ranges = settings[["fetch_allow_ranges"]],
    destination_robots = destination,
    method = "GET", protocol = "HTTP/1.1",
    redirect_limit = settings[["redirect_limit"]],
    connect_timeout = settings[["connect_timeout"]]
  )
}

capture_check_fresh <- function(capture) {
  if (!is.environment(capture) || !inherits(capture, "robots_capture") ||
      !identical(capture$include_sensitive, TRUE) ||
      !identical(capture$fresh, TRUE)) {
    capture_abort()
  }
}

# Keep caller-supplied classes, closures and arbitrary attributes out of
# the private record, including the original map and policy.
capture_check_plain <- function(values) {
  for (x in values) {
    if (length(setdiff(names(attributes(x)), "names")) ||
        !is.null(attributes(names(x)))) {
      robots_abort("Capture requires plain vectors with optional names.",
                   "robotstxtr_capture_error")
    }
  }
}

capture_finish <- function(capture, result) {
  capture$time <- capture_time(capture$start)
  capture$result <- result
  capture$finished <- TRUE
}

# Force only recording work here. A missing measurement must neither change
# the outcome nor cause a second call. Never save a condition or its text.
capture_write <- function(capture, expr) {
  lost <- function(cnd) {
    capture$loss <- TRUE
    NULL
  }
  catch_error(tryCatch(force(expr), warning = lost, message = lost), lost)
}

capture_chain <- function(capture, id, url, settings, policy, budget,
                          result) {
  evidence <- source_results_to_evidence_v1(
    list(result), id, url, settings
  )
  evidence$body <- NULL
  capture$policy <- unclass(policy)
  capture$acquisitions[[id]] <- list(
    time = capture_time(capture$started),
    budget_before = capture$remaining, budget_after = budget$remaining,
    local_stop = if (identical(result$fetch_outcome, "budget_exhausted")) {
      "budget_exhausted"
    } else {
      result$terminal_redirect_reason
    },
    evidence = evidence, hops = capture$hops
  )
  capture$links[[id]] <- id
  capture$hops <- NULL
}
