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
  if (request$reader != "rfc9309") {
    # The current Bing inventory describes Bingbot only.
    if (request$reader == "bing" && request$token != "bingbot") {
      response$groups <- "unsupported"
    } else {
      inventory <- asNamespace("robotstxtr")$parse_inventory_v1(
        body, request$reader
      )
      response$groups <- lapply(inventory$groups$lines, as.list)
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
