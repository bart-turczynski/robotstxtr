# Test-only v1 adapter. No fixture or expectation access.
replay_bytes <- function(hex) {
  if (!is.character(hex) || length(hex) != 1L ||
      !grepl("\\A(?:[0-9a-fA-F]{2})*\\z", hex, perl = TRUE)) {
    stop("invalid body_hex")
  }
  if (!nzchar(hex)) return(raw())
  at <- seq.int(1L, nchar(hex), by = 2L)
  as.raw(strtoi(substring(hex, at, at + 1L), base = 16L))
}

# Join declarations and access rules by the backend's group IDs. A group
# with no rules still contributes its declarations, including on Bing.
replay_groups <- function(body, reader, token) {
  agents <- robotstxtr::robots_inspect_user_agents(body, backend = reader)
  if (agents$backend_status$view_status == "not_parsed") return("unsupported")
  docs <- data.frame(document_id = "request", body = I(list(body)))
  rules <- robotstxtr::robots_compare_documents(
    docs, tokens = token, readers = reader, levels = "rules",
    derive_probes = FALSE
  )$rules
  lines <- c(agents$declarations$line, rules$line)
  ids <- c(agents$declarations$group_id, rules$group_id)
  lapply(unname(split(lines, ids)), function(x) as.list(sort(x)))
}

# Only the native test interface exposes rules for the deciding token.
# Use the same package test environment for standalone and testthat runs.
replay_bing <- function(body, token) {
  pkg <- testthat::test_env("robotstxtr")
  view <- pkg$parse_inventory_bing_v1(body, token)
  trace <- list(reading = pkg$bing_token_reading(token),
                groups = "unsupported", selected = "unsupported",
                rules = "unsupported")
  if (!view$parsed) return(trace)
  trace$groups <- lapply(view$groups$lines, as.list)
  if (!is.null(view$selected[[1L]])) {
    trace$selected <- as.list(view$selected[[1L]])
  }
  rules <- view$rules
  trace$rules <- lapply(seq_along(rules$line), function(i) {
    list(rules$line[i], rules$type[i],
         paste(as.character(rules$value_raw[[i]]), collapse = ""))
  })
  trace
}

replay_adapter <- function(request) {
  keys <- c("version", "id", "reader", "token", "recipe", "body_hex", "url")
  stopifnot(
    !anyDuplicated(names(request)), setequal(names(request), keys),
    all(vapply(request, is.character, logical(1L))),
    all(lengths(request) == 1L), request$version == "1",
    request$recipe == "rfc3986", nzchar(request$id),
    request$reader %in% c("bing", "google", "rfc9309")
  )
  body <- replay_bytes(request$body_hex)
  out <- robotstxtr::robots_evaluate_text_v1(
    body, request$url, reader = request$reader,
    robots_product_token = request$token
  )$results
  stopifnot(nrow(out) == 1L, all(c(
    "url_decision", "reason", "group_token", "matched_line"
  ) %in% names(out)))
  response <- list(
    version = "1", id = request$id,
    decision = if (is.na(out$url_decision)) {
      "non-decision"
    } else out$url_decision,
    reason = out$reason, group_token = out$group_token,
    matched_line = out$matched_line
  )
  if (request$reader == "bing" &&
      requireNamespace("testthat", quietly = TRUE)) {
    response <- c(response, replay_bing(body, request$token))
  } else if (request$reader != "rfc9309") {
    # Without testthat the public rule inventory covers Bingbot only.
    if (request$reader == "bing" && request$token != "bingbot") {
      response$groups <- "unsupported"
    } else {
      response$groups <- replay_groups(body, request$reader, request$token)
    }
  }
  response
}

replay_json <- function(response) {
  jsonlite::toJSON(response, auto_unbox = TRUE, na = "null", null = "null")
}

replay_main <- function() {
  input <- readLines(file("stdin", encoding = "UTF-8"), warn = FALSE)
  requests <- lapply(input, jsonlite::parse_json, simplifyVector = FALSE)
  stopifnot(length(requests) > 0L,
            !anyDuplicated(vapply(requests, "[[", character(1L), "id")))
  for (request in requests) {
    cat(replay_json(replay_adapter(request)), "\n", sep = "")
  }
}

if (sys.nframe() == 0L) replay_main()
