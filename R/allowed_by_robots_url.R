#' Fetch robots.txt and match URLs under the deterministic fetch policy
#'
#' Fetches the governing `/robots.txt` for one or more target URLs and matches
#' each URL against the fetched body using the vendored, upstream-test-validated
#' Google robots.txt matcher. This is the URL-first headline path: it combines
#' the grouped fetch stage (`robots_fetch()`) with matching and rich
#' per-row decisions, returning a `robots_decisions` object.
#'
#' Each URL's fetch-origin grouping key `scheme://host[:port]/robots.txt` is
#' built from the URL alone. The URL must begin with an explicit `http://` or
#' `https://` (in any letter case); a scheme-relative (`//host/...`) or
#' scheme-less URL is invalid, never defaulted to HTTP. The scheme and host are
#' put in lower case, an IDN host is converted to its ASCII form, a default
#' port (80 for `http`, 443 for `https`) is dropped while any other port is
#' kept, an IPv6 literal stays bracketed, userinfo is dropped, and the path,
#' query, and fragment are replaced by `/robots.txt`. Within one call each
#' distinct grouping key is fetched exactly once and every fetch-eligible row
#' sharing that key reuses the same source body; source IDs are assigned
#' `robots_1`, `robots_2`, and so on in first-occurrence order. There is no
#' persistent, cross-call, or hidden HTTP cache.
#'
#' The original input URL string is passed to the matcher unchanged. R does not
#' clean, decode, canonicalize, or reserialize it: percent escapes, Unicode,
#' path case, query strings, and fragments all reach the matcher as supplied.
#' `rurl` is used only to construct the fetch-origin grouping key, never to
#' transform the matcher input. The upstream matcher requires an appropriately
#' encoded, `%`-escaped full URL (per RFC 3986); callers are responsible for
#' supplying it in that form.
#'
#' `url` may have length zero (an empty result is returned). `user_agent` must
#' be a character vector of length one or `length(url)`: a scalar user agent
#' expands across every URL, and no other recycling is allowed. A wrong R type,
#' a `user_agent` length mismatch, or an invalid `timeout`, `max_bytes`, or
#' `fetch_user_agent` are call-level errors.
#'
#' A URL the origin key and the matcher would read apart is invalid input
#' too: the key reads it as the WHATWG URL Standard does, the matcher reads
#' the raw string, so a raw `\` before the query, a tab, LF or CR, a `;` in
#' the authority (where Google's matcher starts the path), or an authority
#' that a strict RFC 3986 reading puts on another host or refuses, such as
#' `https://evil.com\@good.com/x` or `https://user;@good.com/private`,
#' gives an `input_unknown` row and is never fetched.
#'
#' A missing (`NA`), empty (`""`), malformed, or non-HTTP(S) URL, a URL with
#' an empty host such as `https:///example.com/` (RFC 9110 section 4.2.1), or
#' a missing or empty user-agent element, does not abort the call: that row
#' yields a per-row `input_unknown` decision with `allowed = NA`. URL validity
#' is checked before user-agent validity, so each invalid row has one
#' deterministic primary error class. An invalid row is fully detached: it
#' never causes an HTTP request and its `source_id`, `robots_url`, and
#' `http_status` are `NA` with `fetch_outcome = "input_invalid"`. A row with a
#' valid URL but invalid user agent stays detached even when a valid sibling
#' row causes the same origin to be fetched.
#'
#' Per-row decisions follow the fetch outcome; the section "What each HTTP
#' status gives" below lists them. For matched rows, `matched_line`,
#' `matched_rule_type`, and `matched_rule_value` are correlated from the parse
#' callbacks of the same source body, as in [allowed_by_robots_text()].
#'
#' The user agent selects its group as in [allowed_by_robots_text()]: no
#' parent-token fallback and no exemption from `*`, unlike the `google`
#' ruleset of [robots_evaluate_url_v1()]. A user agent that is not an
#' RFC 9309 `identifier` (ASCII letters, `_` and `-`), such as
#' `"Googlebot/2.1"` or `"MJ12bot"`, is fetched for and matched as given, so it
#' silently reads `User-agent: *`, even where the file has a group
#' `User-agent: MJ12bot`, which Google's parser reads as `MJ`.
#' [robots_evaluate_url_v1()] refuses it on every backend before any fetch.
#'
#' A robots.txt over 512,000 bytes (Google's documented 500 KiB limit) is read
#' differently by each Google entry point (`design/engine-profiles.md`
#' section 7, in the source repository,
#' <https://gitlab.com/bart-turczynski/robotstxtr>). This function stores the
#' first `max_bytes` bytes of a 2xx body, 512,000 by default, and matches its
#' complete lines: a rule after the cut, or a line the cut splits, is not read,
#' and neither is a line that ends at byte 512,000 when its line break is byte
#' 512,001, since that break is not stored. [robots_evaluate_text_v1()] and
#' [robots_evaluate_url_v1()] with the Google backend match the complete lines
#' of the first 512,000 bytes too, but look one byte past them, so they keep
#' that last line. [allowed_by_robots_text()] has no window: it reads the whole
#' supplied body, as Google's open-source engine does. Google does not document
#' how it reads a split line; dropping it is this package's choice.
#'
#' @inheritParams allowed_by_robots_text
#' @inheritParams robots_fetch
#' @param url A character vector of target URLs. May have length zero (an empty
#'   result is returned). The original string is passed to the matcher
#'   unchanged. A wrong R type is a call-level error.
#' @param max_bytes A single positive, finite, whole-number decoded-body byte
#'   limit no greater than `.Machine$integer.max`, coerced to integer. A
#'   whole-number double (for example `524288`) is accepted; fractional,
#'   non-positive, out-of-range, or non-scalar values are call-level errors.
#'   Defaults to `512000L` (500 KiB), the window Google parses. A 2xx body over
#'   the limit is cut at it and matched up to its last complete line, as RFC
#'   9309 section 2.5 allows; its source row has `body_truncated = TRUE`. A
#'   larger value reads further than Google does: `524288L`, the default of
#'   [robots_fetch()], [robots_validate_url()] and [robots_evaluate_url_v1()],
#'   also reads the complete lines between bytes 512,000 and 524,288. RFC 9309
#'   section 2.5 asks a crawler to parse at least 500 KiB (`512000` bytes); a
#'   smaller value is accepted but falls below that floor.
#' @param fetch_user_agent `NULL` (use the package fetch user agent) or a single
#'   non-empty character HTTP user agent to send instead. This is never the
#'   matcher `user_agent`. It is the only header you can set: no other header,
#'   cookie or login is taken or sent. For a site behind a login, read its
#'   `robots.txt` yourself and give the text to [robots_evaluate_text_v1()].
#'
#' @section What each HTTP status gives:
#'
#' The status is that of the final response, after redirects.
#'
#' * 200 to 299, except 206: `fetched`. The file's rules decide
#'   (`rule_allow`, `rule_disallow` or `default_allow`).
#' * 404 and 410: `missing`. `allowed` is `TRUE`, with `missing_allow`.
#'
#' Every other outcome gives `allowed = NA` with `fetch_unknown`:
#'
#' * 206: `partial_response`.
#' * Any other 4xx (401, 403 and 429 among them) and every 5xx: `http_error`.
#' * A redirect that was not, or could not be, followed: `redirect_error`.
#' * A failed TLS connection: `tls_error`.
#' * A DNS, connection or other network failure: `network_error`.
#' * Out of time: `timeout`.
#' * A body over `max_bytes` whose status is not 2xx, 4xx or 5xx:
#'   `body_too_large`.
#' * An address that the network guard refuses: `ssrf_blocked`.
#'
#' An empty 2xx body is valid and allows everything (`default_allow`).
#'
#' [robots_evaluate_url_v1()] differs: under its `google` ruleset every 4xx
#' except 429 allows everything, as Google documents.
#' [as_legacy_robots_decisions_v1()] turns that `allow` into `NA`, except for
#' a 404 or 410.
#'
#' @return An S3 object of class `robots_decisions`: a named list with two
#'   components, `results` (one row per input URL, in input order) and `robots`
#'   (one row per fetched source body). Each fetched body is stored once as a
#'   raw vector in `robots$body`. Large body values never appear in `results`.
#'   With `destination_robots = TRUE` it also has the `destinations` and
#'   `destination_map` components of [robots_fetch()] (a destination that
#'   reuses an origin's result stores a copy of its body in
#'   `destinations$body`), and `results` gains
#'   `destination_source_id`, `destination_allowed`,
#'   `destination_decision_source`, `destination_matched_line`,
#'   `destination_matched_rule_type` and `destination_matched_rule_value`:
#'   the input URL, as given, matched against the destination's robots.txt
#'   by the same rules as the origin columns, and `NA` on a row with no
#'   destination read. They are the destination's decisions, for the caller
#'   to weigh: `allowed` and `decision_source` stay those of the file the
#'   origin reached.
#'
#' @examples
#' # A refused origin is decided before any request, so this runs offline: a
#' # loopback address is never fetched, and its decision is unknown (NA).
#' allowed_by_robots_url("http://127.0.0.1/page", "my-bot")$results
#'
#' # Matching a body you already hold needs no HTTP at all.
#' allowed_by_robots_text(
#'   "user-agent: *\nDisallow: /private\n",
#'   c("https://example.com/page", "https://example.com/private"),
#'   "my-bot"
#' )
#'
#' if (interactive()) {
#'   # A live fetch of https://example.com/robots.txt, then matching.
#'   allowed_by_robots_url(
#'     c("https://example.com/page", "https://example.com/private"),
#'     "my-bot"
#'   )
#' }
#'
#' @seealso [allowed_by_robots_text()] to match a supplied body without HTTP,
#'   and [robots_fetch()] for the fetch stage on its own.
#' @export
allowed_by_robots_url <- function(url, user_agent, timeout = 10,
                                  max_bytes = 512000L,
                                  fetch_user_agent = NULL,
                                  safety_level = "strict",
                                  fetch_allow_ranges = character(),
                                  destination_robots = FALSE,
                                  redirect_limit = 5L,
                                  connect_timeout = NULL) {
  # --- Call-level validation / shared fetch controls (PRD 6.6). Complete ALL
  # validation before building the fetch plan so a bad argument aborts the whole
  # call even when no row is fetch-eligible. --------------------------------
  # destination_robots first, as robots_fetch() checks it (ROBO-ybhwztid).
  validate_destination_robots(destination_robots)
  url <- validate_url_type(url)
  n <- length(url)
  user_agent <- expand_user_agent(user_agent, n)
  settings <- checked_fetch_settings(
    timeout = timeout, max_bytes = max_bytes,
    fetch_user_agent = fetch_user_agent,
    safety_level = safety_level, fetch_allow_ranges = fetch_allow_ranges,
    redirect_limit = redirect_limit, connect_timeout = connect_timeout,
    limits_last = FALSE
  )

  # --- Per-row eligibility (PRD 6.6). A URL is invalid when missing, empty,
  # malformed, non-HTTP(S), or split apart by the WHATWG reading the key uses
  # and the raw string the matcher reads: robots_origin() returns NA for
  # exactly those (it encodes the scheme guard, the rurl parse and
  # origin_raw_split(), ROBO-bbnrfsky). URL validity is checked BEFORE
  # user-agent validity so each invalid row has one deterministic primary error
  # class. A row is fetch-eligible only when BOTH are valid; a valid-URL /
  # invalid-UA row is excluded and never triggers a request (detachment rule).
  origin <- robots_origin(url)
  url_valid <- !is.na(origin)
  ua_valid <- !is.na(user_agent) & user_agent != ""
  eligible <- url_valid & ua_valid

  # --- Fetch stage, as robots_fetch() runs it (PRD 6.5): one fetch per origin
  # of the eligible rows, and each row's source columns in input order.
  fetched <- fetch_sources(origin, eligible, settings)
  robots <- fetched$robots
  followed <- if (destination_robots) {
    destination_follow_ups(robots, fetched$results, settings, fetched$policy)
  }
  columns <- fetched$columns

  # --- Input-invalid error metadata (PRD 6.6). URL error takes precedence over
  # user-agent error. These rows have no source.
  invalid_url <- which(!url_valid)
  invalid_ua <- which(url_valid & !ua_valid)
  columns$error_stage[invalid_url] <- "origin"
  columns$error_class[invalid_url] <- "robots_invalid_url"
  columns$error_message[invalid_url] <-
    "URL is missing, empty, malformed, or not HTTP(S)."
  columns$error_stage[invalid_ua] <- "input"
  columns$error_class[invalid_ua] <- "robots_invalid_user_agent"
  columns$error_message[invalid_ua] <- "User agent is missing or empty."

  # --- Match each row against its source body (PRD 6.2, 6.6).
  matched <- match_source_rows(
    robots, url, user_agent, columns$source_id, columns$fetch_outcome
  )

  results <- data.frame(
    input_id = seq_len(n),
    url = url,
    user_agent = user_agent,
    allowed = matched$allowed,
    decision_source = matched$decision_source,
    source_id = columns$source_id,
    robots_url = columns$robots_url,
    http_status = columns$http_status,
    fetch_outcome = columns$fetch_outcome,
    error_stage = columns$error_stage,
    error_class = columns$error_class,
    error_message = columns$error_message,
    matched_line = matched$matched_line,
    matched_rule_type = matched$matched_rule_type,
    matched_rule_value = matched$matched_rule_value,
    stringsAsFactors = FALSE
  )

  if (!destination_robots) {
    return(new_robots_decisions(results, robots))
  }
  # --- Opt-in destination decisions (ROBO-ybhwztid), in their own columns.
  results <- cbind(
    results, destination_decision_columns(
      followed, url, user_agent, columns$source_id
    )
  )
  decisions <- new_robots_decisions(results, robots)
  decisions$destinations <- followed$destinations
  decisions$destination_map <- followed$destination_map
  decisions
}

# The destination_* columns: each row whose origin was followed up, matched
# as given against its destination's robots.txt; NA on every other row.
# `followed` is destination_follow_ups()'s result.
destination_decision_columns <- function(followed, url, user_agent,
                                         source_id_col) {
  n <- length(url)
  links <- followed$destination_map
  dest_id <- links$destination_source_id[
    match(source_id_col, links$origin_source_id)
  ]
  out <- data.frame(
    destination_source_id = dest_id,
    destination_allowed = rep(NA, n),
    destination_decision_source = rep(NA_character_, n),
    destination_matched_line = rep(NA_integer_, n),
    destination_matched_rule_type = rep(NA_character_, n),
    destination_matched_rule_value = rep(NA_character_, n),
    stringsAsFactors = FALSE
  )
  rows <- which(!is.na(dest_id))
  dests <- followed$destinations
  matched <- match_source_rows(
    dests, url[rows], user_agent[rows], dest_id[rows],
    dests$fetch_outcome[match(dest_id[rows], dests$source_id)]
  )
  for (col in names(matched)) {
    out[[paste0("destination_", col)]][rows] <- matched[[col]]
  }
  out
}

# The decision columns of every row: `url` and `user_agent` matched against
# the body of the `robots` row named by `source_id_col`, under the row's
# `fetch_outcome_col` (never NA). The one matching path for origin and
# destination rows (ROBO-ybhwztid), and for the supplied body of
# allowed_by_robots_text(), which it reads as a fetched, uncut source.
match_source_rows <- function(robots, url, user_agent, source_id_col,
                              fetch_outcome_col) {
  n <- length(url)
  url <- url_native_as_utf8_v1(bytes_as_utf8_v1(url))
  user_agent <- url_native_as_utf8_v1(user_agent)
  # --- Decode each fetched source body to the matcher string ONCE (PRD 6.2
  # bridge): `decode_matcher_body()` ends each line at its first NUL byte, as
  # Google's parser does (ROBO-pvqrfvol), and marks the result UTF-8
  # (R/body-decode.R). Non-fetched sources store no body and are not matched.
  # Keyed by source_id so the per-(source, UA) matcher grouping below reuses
  # one decoded body per source.
  source_body_utf8 <- vector("list", nrow(robots))
  names(source_body_utf8) <- robots$source_id
  for (i in seq_len(nrow(robots))) {
    if (identical(robots$fetch_outcome[[i]], "fetched")) {
      # A cut body is read up to its last complete line (ROBO-ldpahknv).
      source_body_utf8[[i]] <- decode_matcher_body(readable_body(
        robots$body[[i]], robots$body_truncated[[i]]
      ))
    }
  }

  # --- Match fetched rows (PRD 6.2). Group by (source body, user_agent) so each
  # distinct body+UA combo runs the vectorized matcher exactly once, over the
  # rows' ORIGINAL url strings (their bytes unchanged). Non-fetched rows never
  # reach the matcher and keep allowed = NA / matching_line = NA.
  allowed <- rep(NA, n)
  matching_line <- rep(NA_integer_, n)
  fetched_idx <- which(fetch_outcome_col == "fetched")
  if (length(fetched_idx) > 0L) {
    for (sid in unique(source_id_col[fetched_idx])) {
      body_utf8 <- source_body_utf8[[sid]]
      src_rows <- fetched_idx[source_id_col[fetched_idx] == sid]
      # Grouped in one pass: a call may bring as many agents as URLs.
      agents <- user_agent[src_rows]
      for (g in split(src_rows, match(agents, unique(agents)))) {
        ua <- user_agent[[g[[1L]]]]
        allowed[g] <- robotstxtr_allowed_text_(body_utf8, url[g], ua)
        matching_line[g] <-
          robotstxtr_matching_line_text_(body_utf8, url[g], ua)
      }
    }
  }

  # --- Per-row decision_source + allowed (PRD 6.6). ------------------------
  allowed[fetch_outcome_col == "missing"] <- TRUE

  decision_source <- rep(NA_character_, n)
  decision_source[fetch_outcome_col == "input_invalid"] <- "input_unknown"
  decision_source[fetch_outcome_col == "missing"] <- "missing_allow"
  fail_outcomes <- c(
    "http_error", "redirect_error", "timeout", "network_error",
    "tls_error", "partial_response", "body_too_large", "ssrf_blocked"
  )
  decision_source[fetch_outcome_col %in% fail_outcomes] <- "fetch_unknown"
  fm <- fetch_outcome_col == "fetched"
  decision_source[fm & !allowed] <- "rule_disallow"
  decision_source[fm & allowed & matching_line > 0L] <- "rule_allow"
  decision_source[fm & allowed & matching_line <= 0L] <- "default_allow"

  # `matching_line() == 0` (or NA for non-fetched rows) maps to matched_line =
  # NA; positive lines are one-based and returned unchanged. rep(), not
  # ifelse(): with no rows the column stays an integer (#106).
  pos <- !is.na(matching_line) & matching_line > 0L
  matched_line <- rep(NA_integer_, n)
  matched_line[pos] <- matching_line[pos]

  # matched_rule_type starts decision-derived; a positive matching line replaces
  # it below with the CALLBACK-derived type (PRD 6.6, reused R3 join).
  type_by_decision <- c(
    rule_allow = "allow", rule_disallow = "disallow", default_allow = "none",
    missing_allow = "unknown", fetch_unknown = "unknown",
    input_unknown = "unknown"
  )
  matched_rule_type <- unname(type_by_decision[decision_source])
  matched_rule_value <- rep(NA_character_, n)

  # --- Match-metadata correlation (PRD 6.6, REUSE R3). For rows with a positive
  # matching line, run the parse collector ONCE per DISTINCT source body and
  # join by line to fill the callback-derived type and canonical value. A
  # positive matching line absent from its lookup raises a package error.
  if (any(pos)) {
    src_needed <- unique(source_id_col[pos])
    lookups <- stats::setNames(
      lapply(src_needed, function(sid) {
        collect_directive_lookup(source_body_utf8[[sid]])
      }),
      src_needed
    )
    correlated <- correlate_match_metadata(
      matching_line, source_id_col, matched_rule_type, matched_rule_value,
      lookups
    )
    matched_rule_type <- correlated$matched_rule_type
    matched_rule_value <- correlated$matched_rule_value

    # --- Ignored empty-path directives (PRD 6.6, R9). A matched row whose sole
    # matched directive has an empty path (callback value "") was ignored by
    # the matcher per Google, so restate it as default_allow/none/NA/NA. Runs
    # AFTER correlation and never changes `allowed`.
    normalized <- normalize_ignored_empty_path(
      decision_source, matched_rule_type, matched_line, matched_rule_value
    )
    decision_source <- normalized$decision_source
    matched_rule_type <- normalized$matched_rule_type
    matched_line <- normalized$matched_line
    matched_rule_value <- normalized$matched_rule_value
  }

  list(
    allowed = allowed, decision_source = decision_source,
    matched_line = matched_line, matched_rule_type = matched_rule_type,
    matched_rule_value = matched_rule_value
  )
}
