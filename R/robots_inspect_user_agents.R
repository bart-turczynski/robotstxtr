#' Inspect literal robots.txt crawler declarations
#'
#' Inspects one supplied body offline without changing crawl decisions or
#' inferring crawler identities. Literal declarations and syntax flags cover
#' the whole supplied body, including lines beyond the parser input window.
#' Backend interpretation comes only from that backend's parse inventory.
#'
#' @inheritParams robots_validate_text
#' @param backend One of `"google"`, `"bing"`, `"yandex"`, or `"rfc9309"`.
#'   A backend without a parse inventory reports `not_available`; it never
#'   borrows Google's interpretation. `"bing"` gives Bingbot's reading, which
#'   obeys the misspelled names `User agent` and `Useragent`; AdIdxBot obeys
#'   only the first, and any other token neither.
#'
#' @return A list with `schema_version` (`"1"`), `source_id`, `backend`,
#'   `matcher_revision`, the exact supplied `body` (raw), and these tables:
#'   * `declarations`: one row per literal User-agent line or line Google's
#'     parser accepts as User-agent, in source order. `declaration_id`,
#'     `source_id`, `line`, `first_byte`, and `last_byte` identify the source
#'     span (one-based, excluding its line ending). `line_raw` and
#'     `literal_raw` are lists of raw vectors; the latter drops the delimiter,
#'     surrounding ASCII whitespace and the comment, but keeps NUL and invalid
#'     UTF-8 bytes. `literal` is UTF-8 text, or `NA` for invalid UTF-8 or NUL.
#'     Raw columns are authoritative and are never truncated. A backend may
#'     truncate its parser value at NUL, a line buffer or its input window;
#'     this never truncates the literal evidence.
#'     `case_folded` folds ASCII letters only. Flags are `leading_slash`,
#'     `has_slash`, `internal_whitespace` (ASCII whitespace),
#'     `suffix_like` (slash or whitespace after the first byte),
#'     `no_leading_product_token`, `rfc_identifier`, and `wildcard`.
#'     `rfc_valid` means exactly `[A-Za-z_-]+` or `*` (RFC 9309 section 2.2.1).
#'     `suffix_candidate_raw` and `suffix_candidate` cut at the first slash
#'     or ASCII whitespace; these are spelling candidates, never identities
#'     or matcher tokens. `kind` distinguishes `wildcard`,
#'     `usage_control_candidate` (a `__usage_` prefix), and `unresolved`.
#'     `group_id`, `parser_value_raw` and `matcher_token` describe only the
#'     selected backend's parse. Google cuts to its leading product token;
#'     Bing and Yandex preserve their parser's entire field. A token here is
#'     a declaration interpretation, not a claim that a crawler selects it.
#'     `interpretation_status` is `parsed`, `ignored`, `outside_window`,
#'     `not_parsed`, or `not_available`. `parser_value_raw` is `NULL` when
#'     unavailable; `matcher_token` is `NA` then, or when not valid
#'     UTF-8 text. An empty Google token means no leading product token.
#'   * `views`: one row per declaration per named operation, retaining
#'     `declaration_id`, `included`, `reason`, `value_raw` and `value`.
#'     `literal` includes every declaration; `exclude_slash_or_whitespace`
#'     excludes slash-led or ASCII-whitespace-containing values;
#'     `suffix_candidate` cuts every value at its first slash or whitespace;
#'     `rfc_valid` keeps RFC-valid values; `rfc_case_folded` also folds ASCII
#'     letters. Exclusions retain their input bytes and reason. Empty suffix
#'     candidates remain included. Nothing changes the source rows.
#'   * `counts`: per operation, `denominator` (all declaration occurrences),
#'     `included`, `excluded` and `distinct_values` (exact bytes, after that
#'     operation). Repeated declarations count repeatedly in the denominator.
#'   * `backend_status`: the selected inventory's capability and window row,
#'     as described by [robots_compare_documents()].
#'   * `diagnostics`: the [robots_validate_text()] diagnostics, with
#'     `per_line = TRUE`, which use Google's validation profile,
#'     independent of `backend`.
#'
#' @examples
#' text <- paste("User-agent: Googlebot/1.2", "Disallow: /private",
#'               "User-agent: MJ12bot", "Disallow: /", sep = "\n")
#' inventory <- robots_inspect_user_agents(text)
#' inventory$declarations[c("literal", "rfc_valid", "matcher_token")]
#' inventory$counts
#' # Malformed bytes are retained in literal_raw, even without text:
#' robots_inspect_user_agents(c(charToRaw("User-agent: "), as.raw(255)))
#' @export
robots_inspect_user_agents <- function(robots_txt, backend = "google",
                                       source_id = "supplied") {
  validate_source_id(source_id)
  if (!is.character(backend) || length(backend) != 1L || is.na(backend) ||
        !backend %in% c("google", "bing", "yandex", "rfc9309")) {
    robots_abort("`backend` must be google, bing, yandex, or rfc9309.",
                 "robotstxtr_invalid_matcher_backend")
  }
  body <- validation_body_bytes(robots_txt)
  lines <- split_validation_lines(body)
  ranges <- parse_inventory_lines_v1(body)
  parsed <- as.data.frame(robotstxtr_validation_parse_(body),
                          stringsAsFactors = FALSE)
  accepted <- parsed$line[parsed$type == "user-agent"]
  fields <- lapply(seq_along(lines), function(k) {
    inspect_agent_field(
      lines[[k]], k == 1L,
      isTRUE(parsed$missing_colon[match(k, parsed$line)])
    )
  })
  literal_line <- vapply(fields, function(x) identical(x$key, "user-agent"),
                         logical(1L))
  at <- which(literal_line | seq_along(lines) %in% accepted)
  values <- lapply(fields[at], `[[`, "value")
  n <- length(at)
  slash <- as.raw(0x2f)
  space <- as.raw(c(0x09:0x0d, 0x20))
  has <- function(set) vapply(values, function(x) any(x %in% set), logical(1L))
  leading <- vapply(values, function(x) length(x) > 0L && x[[1L]] == slash,
                    logical(1L))
  candidates <- lapply(values, function(x) {
    stop_at <- which(x %in% c(slash, space))
    if (length(stop_at)) x[seq_len(stop_at[[1L]] - 1L)] else x
  })
  leading_token <- validation_agent_readings(values)
  identifier <- vapply(values, function(x) {
    length(x) > 0L && all(x %in% charToRaw(paste0(
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
    )))
  }, logical(1L))
  wildcard <- vapply(values, identical, logical(1L), charToRaw("*"))
  folded <- lapply(values, ascii_lower_raw_v1)
  text <- vapply(values, inspect_agent_text, character(1L))
  kind <- rep("unresolved", n)
  safe_text <- text
  safe_text[is.na(safe_text)] <- ""
  kind[startsWith(safe_text, "__usage_")] <-
    "usage_control_candidate"
  kind[wildcard] <- "wildcard"
  declarations <- data.frame(
    declaration_id = seq_len(n), source_id = rep(source_id, n),
    line = as.integer(at), first_byte = ranges$first_byte[at],
    last_byte = ranges$last_byte[at], literal = text,
    case_folded = vapply(folded, inspect_agent_text, character(1L)),
    leading_slash = leading, has_slash = has(slash),
    internal_whitespace = has(space),
    suffix_like = vapply(values, function(x) {
      any(which(x %in% c(slash, space)) > 1L)
    }, logical(1L)),
    no_leading_product_token = !nzchar(leading_token) | leading_token == "*",
    rfc_identifier = identifier, wildcard = wildcard,
    rfc_valid = identifier | wildcard,
    suffix_candidate = vapply(candidates, inspect_agent_text, character(1L)),
    kind = kind, stringsAsFactors = FALSE
  )
  declarations$line_raw <- lines[at]
  declarations$literal_raw <- values
  declarations$suffix_candidate_raw <- candidates
  inventory <- parse_inventory_v1(body, backend)
  declarations <- inspect_agent_backend(declarations, inventory, body, backend)
  views <- inspect_agent_views(declarations, candidates, folded)
  operations <- c("literal", "exclude_slash_or_whitespace", "suffix_candidate",
                  "rfc_valid", "rfc_case_folded")
  counts <- data.frame(operation = operations, denominator = rep(n, 5L),
                        included = integer(5L), excluded = integer(5L),
                        distinct_values = integer(5L))
  for (k in seq_along(operations)) {
    v <- views[views$operation == operations[[k]], , drop = FALSE]
    counts$included[[k]] <- sum(v$included)
    counts$excluded[[k]] <- sum(!v$included)
    counts$distinct_values[[k]] <- length(unique(vapply(
      v$value_raw[v$included], bing_corpus_bytes_to_hex, character(1L)
    )))
  }
  list(schema_version = "1", source_id = source_id, backend = backend,
       matcher_revision = unname(
         robots_engine_contract_v1()$matcher_revisions[backend]
       ),
       body = body, declarations = declarations, views = views, counts = counts,
       backend_status = inventory$readers,
       diagnostics = robots_validate_text(body, source_id,
                                          per_line = TRUE)$diagnostics)
}

# Physical declarations: full value before '#', with ASCII edge space removed.
# The raw line, including a BOM, survives separately. Accepted misspellings
# and missing colons are also discovered from Google's actual parser above.
inspect_agent_field <- function(bytes, first, missing_colon) {
  if (first && length(bytes) >= 3L &&
        identical(bytes[1:3], validation_bom)) {
    bytes <- bytes[-(1:3)]
  }
  hash <- match(as.raw(0x23), bytes)
  if (!is.na(hash)) bytes <- bytes[seq_len(hash - 1L)]
  bytes <- parse_inventory_strip_v1(bytes)
  colon <- match(as.raw(0x3a), bytes)
  split <- if (!is.na(colon) && !missing_colon) colon else {
    match(TRUE, bytes %in% as.raw(c(0x09:0x0d, 0x20)))
  }
  if (is.na(split)) split <- length(bytes) + 1L
  key <- parse_inventory_strip_v1(bytes[seq_len(split - 1L)])
  list(key = inspect_agent_text(ascii_lower_raw_v1(key)),
       value = parse_inventory_strip_v1(validation_raw_slice(
         bytes, split + 1L, length(bytes)
       )))
}

inspect_agent_text <- function(bytes) {
  if (any(bytes == as.raw(0L)) || !validation_utf8_line(bytes)) {
    return(NA_character_)
  }
  value <- rawToChar(bytes)
  Encoding(value) <- "UTF-8"
  value
}

inspect_agent_backend <- function(rows, inventory, body, backend) {
  n <- nrow(rows)
  capability <- inventory$readers$view_status[[1L]]
  rows$interpretation_status <- rep(switch(
    capability, not_available = "not_available", not_parsed = "not_parsed",
    "ignored"
  ), n)
  rows$group_id <- rep(NA_integer_, n)
  rows$matcher_token <- rep(NA_character_, n)
  rows$parser_value_raw <- rep(list(NULL), n)
  if (backend == "google") {
    limit <- inventory$readers$input_bytes[[1L]]
    rows$interpretation_status[rows$last_byte > limit] <- "outside_window"
    window <- if (limit == 0L) raw() else body[seq_len(limit)]
    parsed <- as.data.frame(robotstxtr_validation_parse_(window),
                            stringsAsFactors = FALSE)
    groups <- validation_groups(parsed)$agents
    ix <- match(rows$line, groups$line)
    read <- which(!is.na(ix))
    rows$group_id[read] <- groups$group[ix[read]]
    values <- parsed$value[match(rows$line[read], parsed$line)]
    rows$parser_value_raw[read] <- lapply(values, charToRaw)
    rows$matcher_token[read] <- validation_agent_readings(lapply(values,
                                                               charToRaw))
    rows$interpretation_status[read] <- "parsed"
  } else {
    groups <- inventory$groups
    for (k in which(groups$status == "available")) {
      # Only declarations within this native group's own source lines count.
      # A rule line cannot enter rows, and empty ignored declarations do not
      # occur in the group's source lines. Never derive a group from Google.
      read <- which(rows$line %in% groups$lines[[k]])
      values <- groups$group_agents[[k]]
      if (length(read) != length(values)) {
        robots_abort("The backend inventory's declaration lines disagree.",
                     "robotstxtr_inventory_invariant")
      }
      rows$group_id[read] <- groups$group_id[[k]]
      rows$parser_value_raw[read] <- values
      rows$matcher_token[read] <- vapply(values, inspect_agent_text,
                                        character(1L))
      rows$interpretation_status[read] <- "parsed"
    }
  }
  rows
}

inspect_agent_views <- function(rows, candidates, folded) {
  n <- nrow(rows)
  keep <- !rows$leading_slash & !rows$internal_whitespace
  reason <- rep("internal_whitespace", n)
  reason[rows$leading_slash] <- "leading_slash"
  reason[rows$leading_slash & rows$internal_whitespace] <-
    "leading_slash;internal_whitespace"
  rfc_reason <- ifelse(rows$rfc_valid, "included", "outside_rfc_syntax")
  operations <- c("literal", "exclude_slash_or_whitespace", "suffix_candidate",
                  "rfc_valid", "rfc_case_folded")
  included <- c(rep(TRUE, n), keep, rep(TRUE, n), rep(rows$rfc_valid, 2L))
  out <- data.frame(
    declaration_id = rep(rows$declaration_id, 5L),
    operation = rep(operations, each = n), included = included,
    reason = c(rep("included", n), ifelse(keep, "included", reason),
               rep("cut_at_slash_or_whitespace", n), rfc_reason, rfc_reason),
    stringsAsFactors = FALSE
  )
  folded[!rows$rfc_valid] <- rows$literal_raw[!rows$rfc_valid]
  out$value_raw <- c(rows$literal_raw, rows$literal_raw, candidates,
                     rows$literal_raw, folded)
  out$value <- vapply(out$value_raw, inspect_agent_text, character(1L))
  out
}
