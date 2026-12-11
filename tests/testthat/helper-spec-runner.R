# The Layer 1 runner: reads tests/spec/, validates each case against
# schema.json with a small validator for exactly the keywords the schema
# uses, builds each case's body, runs it through the public entry points
# under each engine it names, and compares the published row with the
# case's expectation. Every function here starts with `spec_`, since all v2
# helper files share one environment.

spec_dir <- function() {
  testthat::test_path("..", "spec")
}

spec_read_json <- function(path) {
  jsonlite::fromJSON(path, simplifyVector = FALSE)
}

spec_read_cases <- function(path = file.path(spec_dir(), "compliance.jsonl")) {
  lines <- readLines(path, encoding = "UTF-8", warn = FALSE)
  lines <- lines[nzchar(lines)]
  lapply(lines, jsonlite::fromJSON, simplifyVector = FALSE)
}

spec_engines <- function() {
  c("rfc9309", "google", "bing", "yandex", "chatgpt", "claude")
}

# ---- Schema validation -------------------------------------------------

# The keywords the validator implements. Any other keyword in the schema is
# an error, so a schema edit cannot add a constraint nobody checks.
spec_schema_keywords <- function() {
  c(
    "$schema", "$id", "$comment", "$defs", "$ref", "title", "description",
    "type", "enum", "const", "required", "properties",
    "additionalProperties", "items", "pattern", "oneOf", "minimum",
    "maximum", "minItems", "minLength", "uniqueItems"
  )
}

# jsonlite reads `{}` as a list with empty names and `[]` as one with none.
spec_is_object <- function(x) {
  is.list(x) && !is.null(names(x))
}

spec_is_array <- function(x) {
  is.list(x) && is.null(names(x))
}

spec_is_integer <- function(x) {
  is.numeric(x) && length(x) == 1L && !is.na(x) && x == round(x)
}

spec_type_ok <- function(x, type) {
  known <- c("object", "array", "string", "integer", "number", "boolean",
             "null")
  if (!type %in% known) {
    stop(sprintf("schema type '%s' is not implemented", type))
  }
  switch(
    type,
    object = spec_is_object(x),
    array = spec_is_array(x),
    string = is.character(x) && length(x) == 1L,
    integer = spec_is_integer(x),
    number = is.numeric(x) && length(x) == 1L,
    boolean = is.logical(x) && length(x) == 1L,
    null = is.null(x)
  )
}

spec_resolve_ref <- function(ref, root) {
  if (!startsWith(ref, "#/$defs/")) {
    stop(sprintf("schema $ref '%s' is not implemented", ref))
  }
  def <- root[["$defs"]][[substring(ref, 9L)]]
  if (is.null(def)) {
    stop(sprintf("schema $ref '%s' names no definition", ref))
  }
  def
}

# Returns a character vector of errors, empty when `x` is valid.
spec_validate <- function(x, schema, root = schema, at = "$") {
  unknown <- setdiff(names(schema), spec_schema_keywords())
  if (length(unknown) > 0L) {
    stop(sprintf(
      "schema keyword(s) not implemented at %s: %s", at, toString(unknown)
    ))
  }
  if (!is.null(schema[["$ref"]])) {
    return(spec_validate(x, spec_resolve_ref(schema[["$ref"]], root), root, at))
  }
  errors <- character()
  fail <- function(msg) sprintf("%s: %s", at, msg)
  if (!is.null(schema$type)) {
    types <- unlist(schema$type)
    if (!any(vapply(types, function(t) spec_type_ok(x, t), logical(1L)))) {
      return(fail(sprintf("not of type %s", toString(types))))
    }
  }
  if (!is.null(schema$enum) &&
        !any(vapply(schema$enum, identical, logical(1L), x))) {
    errors <- c(errors, fail("not in enum"))
  }
  if (!is.null(schema[["const"]]) && !identical(schema[["const"]], x)) {
    errors <- c(errors, fail("not the const value"))
  }
  if (is.character(x) && length(x) == 1L) {
    if (!is.null(schema$pattern) &&
          !grepl(schema$pattern, x, perl = TRUE)) {
      errors <- c(errors, fail(sprintf("does not match %s", schema$pattern)))
    }
    if (!is.null(schema$minLength) &&
          nchar(x, type = "chars") < schema$minLength) {
      errors <- c(errors, fail("shorter than minLength"))
    }
  }
  if (is.numeric(x) && length(x) == 1L) {
    if (!is.null(schema$minimum) && x < schema$minimum) {
      errors <- c(errors, fail("below minimum"))
    }
    if (!is.null(schema$maximum) && x > schema$maximum) {
      errors <- c(errors, fail("above maximum"))
    }
  }
  if (spec_is_array(x)) {
    if (!is.null(schema$minItems) && length(x) < schema$minItems) {
      errors <- c(errors, fail("fewer items than minItems"))
    }
    if (isTRUE(schema$uniqueItems) && anyDuplicated(x) > 0L) {
      errors <- c(errors, fail("items are not unique"))
    }
    if (!is.null(schema$items)) {
      for (i in seq_along(x)) {
        errors <- c(errors, spec_validate(
          x[[i]], schema$items, root, sprintf("%s[%d]", at, i)
        ))
      }
    }
  }
  if (spec_is_object(x)) {
    missing <- setdiff(unlist(schema$required), names(x))
    if (length(missing) > 0L) {
      errors <- c(errors, fail(sprintf("missing %s", toString(missing))))
    }
    props <- schema$properties
    for (key in names(x)) {
      if (!is.null(props[[key]])) {
        errors <- c(errors, spec_validate(
          x[[key]], props[[key]], root, paste0(at, ".", key)
        ))
      } else if (identical(schema$additionalProperties, FALSE)) {
        errors <- c(errors, fail(sprintf("unknown property '%s'", key)))
      } else if (is.list(schema$additionalProperties)) {
        errors <- c(errors, spec_validate(
          x[[key]], schema$additionalProperties, root, paste0(at, ".", key)
        ))
      }
    }
  }
  if (!is.null(schema$oneOf)) {
    hits <- vapply(schema$oneOf, function(s) {
      length(spec_validate(x, s, root, at)) == 0L
    }, logical(1L))
    if (sum(hits) != 1L) {
      errors <- c(errors, fail(sprintf(
        "matches %d of the oneOf branches, not exactly one", sum(hits)
      )))
    }
  }
  errors
}

# Rules the schema keywords above cannot state: which fields go with which
# kind and input surface.
spec_case_shape_errors <- function(case) {
  errors <- character()
  is_size <- identical(case$kind, "size_status")
  if (is_size != !is.null(case$input)) {
    errors <- c(errors, "`input` is set exactly on size_status cases")
  }
  is_origin <- identical(case$kind, "origin_key")
  if (is_origin != ("requested_url" %in% names(case))) {
    errors <- c(errors, "`requested_url` is set exactly on origin_key cases")
  }
  bytes <- spec_body(case)
  input <- if (is.null(case$input)) "supplied" else case$input
  if (!is.null(case$max_bytes) && !input %in% c("fetched", "cut")) {
    errors <- c(errors, "`max_bytes` is set only on fetched or cut cases")
  }
  if (!is.null(case$http_status) && !identical(input, "fetched")) {
    errors <- c(errors, "`http_status` is set only on fetched cases")
  }
  # Checked here as well as by the schema, so a bad value is a shape error
  # rather than an R error in the size checks below.
  ceiling_ok <- is.null(case$max_bytes) ||
    spec_is_whole_in(case$max_bytes, 1L, 2097152L)
  if (!ceiling_ok) {
    errors <- c(errors, "`max_bytes` is a whole number from 1 to 2097152")
  }
  status <- case$http_status
  if (!is.null(status) && !spec_is_whole_in(status, 200L, 599L)) {
    errors <- c(errors, "`http_status` is a whole number from 200 to 599")
  } else if (!is.null(status) && status >= 300 && status <= 399 &&
               !status %in% spec_followed_redirects()) {
    errors <- c(errors, paste(
      "a 3xx `http_status` is one the fetcher follows:",
      toString(spec_followed_redirects())
    ))
  }
  ceiling <- if (ceiling_ok) spec_max_bytes(case) else NA_integer_
  if (identical(input, "cut") && isTRUE(length(bytes) <= ceiling)) {
    errors <- c(errors, "a cut body must exceed the fetch ceiling")
  }
  if (identical(input, "fetched") && isTRUE(length(bytes) > ceiling)) {
    errors <- c(errors, "a fetched body must fit the fetch ceiling")
  }
  if (input %in% c("fetched", "cut") &&
        !grepl("{loopback}", case$target, fixed = TRUE)) {
    errors <- c(errors, "a fetched or cut body is served on {loopback}")
  }
  if (length(errors) > 0L) {
    errors <- paste0(case$id, ": ", errors)
  }
  errors
}

# One number with no fraction, from `lo` to `hi`.
spec_is_whole_in <- function(x, lo, hi) {
  is.numeric(x) && length(x) == 1L && !is.na(x) && x == trunc(x) &&
    x >= lo && x <= hi
}

# The 3xx statuses the fetcher follows (acquire_followable() in
# R/acquire.R). It follows no other 3xx, so a case serving one would not
# reach the redirect budget the loopback server's 3xx chain is built for.
spec_followed_redirects <- function() c(301L, 302L, 303L, 307L, 308L)

# ---- Bodies ------------------------------------------------------------

# The fetch ceiling of robots_evaluate_url_v1(), robots_fetch() and
# robots_validate_url() (design/engine-profiles.md section 7).
spec_default_max_bytes <- function() 524288L

# The ceiling a case is fetched with: its `max_bytes`, else the default.
spec_max_bytes <- function(case) {
  if (is.null(case$max_bytes)) {
    return(spec_default_max_bytes())
  }
  as.integer(case$max_bytes)
}

# The status the loopback server answers a case with: its `http_status`,
# else 200.
spec_http_status <- function(case) {
  if (is.null(case$http_status)) {
    return(200L)
  }
  as.integer(case$http_status)
}

spec_hex_to_raw <- function(hex) {
  if (!nzchar(hex)) {
    return(raw(0))
  }
  starts <- seq.int(1L, nchar(hex), by = 2L)
  as.raw(strtoi(substring(hex, starts, starts + 1L), 16L))
}

# Comment lines of exactly `n` bytes: `#` runs of at most 99 bytes, each
# ended by LF. Built as bytes, so no locale can change the count.
spec_padding <- function(n) {
  if (n < 0L) {
    stop("body_gen: head and tail are longer than pad_to")
  }
  if (n == 0L) {
    return(raw(0))
  }
  if (n == 1L) {
    return(charToRaw("\n"))
  }
  hash <- charToRaw("#")
  lf <- charToRaw("\n")
  full <- n %/% 100L
  rest <- n %% 100L
  line <- c(rep(hash, 99L), lf)
  out <- rep(line, full)
  if (rest == 1L) {
    # A one-byte remainder joins the last full line.
    out <- c(out[-length(out)], hash, lf)
  } else if (rest > 1L) {
    out <- c(out, rep(hash, rest - 1L), lf)
  }
  out
}

spec_body <- function(case) {
  if (!is.null(case$body_hex)) {
    return(spec_hex_to_raw(case$body_hex))
  }
  gen <- case$body_gen
  head <- if (is.null(gen$head)) raw(0) else charToRaw(enc2utf8(gen$head))
  tail <- if (is.null(gen$tail)) raw(0) else charToRaw(enc2utf8(gen$tail))
  pad <- spec_padding(as.integer(gen$pad_to) - length(head) - length(tail))
  c(head, pad, tail)
}

# ---- Running a case ----------------------------------------------------

spec_is_fetched <- function(case) {
  identical(case$kind, "origin_key") ||
    (identical(case$kind, "size_status") &&
       case$input %in% c("fetched", "cut"))
}

spec_fill_loopback <- function(x, server) {
  if (is.null(x) || is.null(server)) {
    return(x)
  }
  sub("{loopback}", server$authority, x, fixed = TRUE)
}

# One loopback server per test file. It answers `/robots.txt` with the
# status last written to its status file and, outside 3xx, the bytes last
# written to its body file as text/plain. A 3xx sends `/robots.txt` to
# `/hop/1`, `/hop/1` to `/hop/2` and so on, so the chain never ends.
spec_local_server <- function(env = parent.frame()) {
  body_file <- tempfile("spec-body-")
  status_file <- tempfile("spec-status-")
  writeBin(raw(0), body_file)
  writeLines("200", status_file)
  app <- webfakes::new_app()
  app$locals$body_file <- body_file
  app$locals$status_file <- status_file
  serve <- function(req, res) {
    locals <- req$app$locals
    status <- as.integer(readLines(locals$status_file, warn = FALSE)[[1L]])
    res$set_status(status)
    if (status >= 300L && status <= 399L) {
      hop <- suppressWarnings(as.integer(sub("^/hop/", "", req$path)))
      hop <- if (is.na(hop)) 1L else hop + 1L
      res$set_header("Location", sprintf("/hop/%d", hop))
      return(res$send(""))
    }
    res$set_type("text/plain")
    res$send(readBin(locals$body_file, "raw",
                     n = file.size(locals$body_file)))
  }
  app$get("/robots.txt", serve)
  app$get(webfakes::new_regexp("^/hop/[0-9]+$"), serve)
  process <- webfakes::local_app_process(app, .local_envir = env)
  url <- process$url()
  list(
    body_file = body_file,
    status_file = status_file,
    authority = sub("/$", "", sub("^http://", "", url))
  )
}

# The arguments each engine is run with. The four engine readers take the
# case's token and URL reading; the two agent readers fix both and run with
# their measured token, so the case passes neither.
spec_engine_args <- function(case, engine) {
  args <- list(reader = engine)
  if (!engine %in% c("chatgpt", "claude")) {
    args$robots_product_token <- case$user_agent
    if (!is.null(case$normalization)) {
      args$url_normalization <- case$normalization
    }
  }
  args
}

# The decision a row publishes: `url_decision` when it has one, else the
# no-decision state it stands in, which stays what it is. Columns are read
# exactly, so a renamed or missing one comes back NULL, which the
# comparison reports as a mismatch.
spec_row_decision <- function(row) {
  decision <- row[["url_decision"]]
  if (length(decision) != 1L || !is.na(decision)) {
    return(decision)
  }
  status <- row[["policy_status"]]
  if (!identical(status, "evaluated")) {
    return(status)
  }
  row[["matcher_status"]]
}

# Muffles only Claude-User's whole-host refusal warning, which a size case
# expects; any other warning still reaches the test.
spec_quiet_refusal <- function(expr) {
  withCallingHandlers(expr, robotstxtr_claude_host_refused = function(w) {
    invokeRestart("muffleWarning")
  })
}

spec_evaluate <- function(case, engine, server = NULL) {
  args <- spec_engine_args(case, engine)
  target <- spec_fill_loopback(case$target, server)
  body <- spec_body(case)
  if (spec_is_fetched(case)) {
    if (!is.null(server)) {
      writeBin(body, server$body_file)
      writeLines(as.character(spec_http_status(case)), server$status_file)
    }
    args <- c(list(
      url = target, timeout = 30, max_bytes = spec_max_bytes(case),
      fetch_allow_ranges = "127.0.0.0/8"
    ), args)
    out <- spec_quiet_refusal(do.call(robots_evaluate_url_v1, args))
  } else {
    args <- c(list(robots_txt = body, url = target), args)
    out <- spec_quiet_refusal(do.call(robots_evaluate_text_v1, args))
  }
  spec_outcome(out)
}

# What the comparison reads from one facade result: the first row's
# decision and basis, and the URL its evidence row requested.
spec_outcome <- function(out) {
  row <- out$results[1L, , drop = FALSE]
  # A refused URL has no evidence row: nothing was requested.
  evidence <- match(row[["source_id"]], out$evidence[["source_id"]])
  list(
    decision = spec_row_decision(row),
    basis = row[["reason"]],
    requested_url = out$evidence[["requested_url"]][evidence]
  )
}

# A value as one string for a message. sprintf() drops a whole message when
# an argument has length zero, so anything but one value is named instead.
spec_show <- function(x) {
  if (length(x) != 1L) {
    return(sprintf("<length %d>", length(x)))
  }
  as.character(x)
}

# The mismatches between one engine's expectation and what it returned.
# A value of any length but one is a mismatch.
spec_expectation_mismatches <- function(tag, want, got) {
  out <- character()
  if (!is.null(want$allowed)) {
    if (length(got$decision) != 1L ||
          !got$decision %in% unlist(want$allowed)) {
      out <- c(out, sprintf(
        "%s decision %s is not one of %s", tag, spec_show(got$decision),
        toString(unlist(want$allowed))
      ))
    }
    return(out)
  }
  if (!identical(got$decision, want$decision)) {
    out <- c(out, sprintf(
      "%s decision: expected %s, got %s", tag, want$decision,
      spec_show(got$decision)
    ))
  }
  if (!identical(got$basis, want$basis)) {
    out <- c(out, sprintf(
      "%s basis: expected %s, got %s", tag, want$basis, spec_show(got$basis)
    ))
  }
  out
}

# Every mismatch between the case and the live engines, as strings naming
# the case and the engine; empty when the case holds.
spec_case_mismatches <- function(case, server = NULL) {
  out <- character()
  for (engine in intersect(spec_engines(), names(case$expect))) {
    want <- case$expect[[engine]]
    if (identical(want, "unverified")) {
      next
    }
    got <- spec_evaluate(case, engine, server)
    tag <- sprintf("[%s/%s]", case$id, engine)
    out <- c(out, spec_expectation_mismatches(tag, want, got))
    if ("requested_url" %in% names(case)) {
      want_url <- spec_fill_loopback(case$requested_url, server)
      want_url <- if (is.null(want_url)) NA_character_ else want_url
      if (!identical(got$requested_url, want_url)) {
        out <- c(out, sprintf(
          "%s requested_url: expected %s, got %s", tag, want_url,
          spec_show(got$requested_url)
        ))
      }
    }
  }
  out
}

# ---- The divergence-family meta-test -----------------------------------

# The single decisions a case pins: absent keys, "unverified" and `allowed`
# lists are no decision.
spec_pinned_decisions <- function(case) {
  pinned <- Filter(function(x) is.list(x) && !is.null(x$decision),
                   case$expect)
  vapply(pinned, function(x) x$decision, character(1L))
}

# The families 1..15 that no case shows two engines disagreeing on.
spec_families_without_disagreement <- function(cases) {
  covered <- integer()
  for (case in cases) {
    if (length(unique(spec_pinned_decisions(case))) > 1L) {
      covered <- c(covered, as.integer(unlist(case$families)))
    }
  }
  setdiff(1:15, covered)
}

# SHA-256 of a single file using base tools::sha256sum (added in R 4.5.0).
# Looked up at run time so R CMD check on R < 4.5.0 does not flag a missing
# export; pin tests skip cleanly on R < 4.5.0.
spec_sha256_file <- function(path) {
  if (getRversion() < "4.5.0") {
    testthat::skip("tools::sha256sum requires R >= 4.5.0")
  }
  sha256sum <- getExportedValue("tools", "sha256sum")
  unname(sha256sum(path))
}
