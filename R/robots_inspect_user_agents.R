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
#'   obeys the misspelled names `User agent`, `Useragent` and `User-agents` and
#'   the line `User-agent Other`, which has no colon; AdIdxBot obeys the same,
#'   and any other token none of them.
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
#'   * `annotations`: join by `declaration_id`. Each `literal` has an
#'     `evidence` level. Only `exact` and ASCII `case_variant` matches get a
#'     `canonical` spelling, `operator`, `purpose` and `status` from the list.
#'     A `near_miss` gives only a spelling `suggestion`. It uses the same
#'     candidate rules as the validator before backend checks. Other values are
#'     `unresolved`. The match or suggestion cites its record's `origin`
#'     (package or user), `source`, `read` date and `note`. Missing fields
#'     are `NA`. Keep your input table with the result for reproducibility.
#'     `crawler_revision` versions the package list and annotation rules.
#'     Purposes include downstream uses such as training. A control token
#'     governs use of content. No annotation verifies a visitor or activity.
#'   * `coverage`: counts of distinct `listed` and `unlisted` whole literals
#'     after ASCII case folding, excluding wildcards, empty and unreadable
#'     values. Suggestions and unlisted malformed text count as unlisted.
#'   * `backend_status`: one row on how the selected backend read the file:
#'     `reader` and `matcher_backend`; `reader_view` (which of the reader's
#'     readings it is); `body_limit_bytes` and `input_bytes` (the size limit,
#'     and the bytes read); `view_status`; and whether it lists `groups`,
#'     `rules`, `other_lines` and `diagnostics`, with a `note` on what it
#'     cannot.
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
#' # Join local annotations to source lines without changing permissions.
#' body <- "User-agent: ShopBot\nDisallow: /private"
#' url <- "https://example.test/private"
#' before <- allowed_by_robots_text(body, url, "ShopBot")
#' local <- data.frame(token = "ShopBot", operator = "Example",
#'                     purpose = "search|seo", source = "Team handbook v2",
#'                     read = "2026-01-31")
#' x <- robots_inspect_user_agents(body, extra_crawlers = local)
#' merge(x$declarations[c("declaration_id", "line")], x$annotations,
#'       by = "declaration_id")
#' stopifnot(identical(before, allowed_by_robots_text(body, url, "ShopBot")))
#' @export
robots_inspect_user_agents <- function(robots_txt, backend = "google",
                                       source_id = "supplied",
                                       extra_crawlers = NULL) {
  source_id <- validate_source_id(source_id)
  if (!is_one_string(backend) ||
        !backend %in% c("google", "bing", "yandex", "rfc9309")) {
    robots_abort("`backend` must be google, bing, yandex, or rfc9309.",
                 "robotstxtr_invalid_matcher_backend")
  }
  backend <- bare_strings(backend)
  extra <- validate_extra_crawlers(extra_crawlers)
  body <- validation_body_bytes(robots_txt)
  reading <- google_body_reading(body, all = TRUE)
  ranges <- reading$lines
  lines <- google_body_split(body, ranges)
  parsed <- reading$parsed
  accepted <- parsed$line[parsed$type == "user-agent"]
  missing_colon <- parsed$missing_colon[match(seq_along(lines), parsed$line)]
  fields <- lapply(seq_along(lines), function(k) {
    inspect_agent_field(lines[[k]], k == 1L, isTRUE(missing_colon[[k]]))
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
  leading_token <- google_body_agent_tokens(values)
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
  declarations <- inspect_agent_backend(declarations, inventory, reading,
                                        backend)
  views <- inspect_agent_views(declarations, candidates, folded)
  counts <- inspect_agent_counts(views, n)
  crawlers <- validation_crawler_list(extra)
  added <- if (is.data.frame(extra)) nrow(extra) else length(extra)
  annotations <- inspect_agent_crawlers(declarations, crawlers, added)
  names_in_file <- !wildcard & !is.na(text) & nzchar(text) &
    !duplicated(declarations$case_folded)
  listed <- !is.na(annotations$canonical)
  coverage <- data.frame(listed = sum(names_in_file & listed),
                         unlisted = sum(names_in_file & !listed))
  list(schema_version = "1", source_id = source_id, backend = backend,
       matcher_revision = unname(
         robots_engine_contract_v1()$matcher_revisions[backend]
       ),
       body = body, declarations = declarations, views = views, counts = counts,
       crawler_revision = "2026-12-27.1", annotations = annotations,
       coverage = coverage, backend_status = inventory$readers,
       diagnostics = robots_validate_text(body, source_id,
                                          per_line = TRUE,
                                          extra_crawlers = extra)$diagnostics)
}

# One row per operation of `views`, over the `n` declarations.
inspect_agent_counts <- function(views, n) {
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
  counts
}

# Compare whole literals only. A spelling suggestion cites its candidate
# record but never gives the declaration that record's attributes.
inspect_agent_crawlers <- function(rows, crawlers, added) {
  hit <- match(rows$case_folded, ascii_lower(crawlers$token))
  canonical <- crawlers$token[hit]
  open <- which(is.na(hit) & !is.na(rows$literal) & !rows$wildcard &
                  nzchar(rows$literal))
  suggested <- rep(NA_integer_, nrow(rows))
  if (length(open)) {
    values <- unique(rows$literal[open])
    near <- user_agent_near_miss_match(values, crawlers)
    suggested[open] <- near[match(rows$literal[open], values)]
  }
  evidence <- rep("unresolved", nrow(rows))
  evidence[!is.na(suggested)] <- "near_miss"
  evidence[!is.na(hit)] <- "case_variant"
  evidence[which(rows$literal == canonical)] <- "exact"
  record <- hit
  record[open] <- suggested[open]
  origin <- rep("package", nrow(crawlers))
  origin[seq_len(added) + nrow(crawlers) - added] <- "user"
  data.frame(
    declaration_id = rows$declaration_id, literal = rows$literal,
    evidence = evidence, canonical = canonical,
    suggestion = crawlers$token[suggested], operator = crawlers$operator[hit],
    purpose = crawlers$purpose[hit], status = crawlers$status[hit],
    origin = origin[record], source = crawlers$source[record],
    read = crawlers$read[record], note = crawlers$note[record],
    stringsAsFactors = FALSE
  )
}

# Physical declarations: full value before '#', with ASCII edge space removed.
# The raw line, including a BOM, survives separately. Accepted misspellings
# and missing colons are also discovered from Google's actual parser above.
# Not the Google body reading (google_body_raw()), on purpose: this is what
# the author wrote, so nothing is cut at a NUL or at the line buffer, and a
# key may end at any ASCII space.
inspect_agent_field <- function(bytes, first, missing_colon) {
  if (first && length(bytes) >= 3L &&
        identical(bytes[1:3], utf8_bom)) {
    bytes <- bytes[-(1:3)]
  }
  hash <- match(as.raw(0x23), bytes)
  if (!is.na(hash)) bytes <- bytes[seq_len(hash - 1L)]
  bytes <- google_body_strip(bytes)
  colon <- match(as.raw(0x3a), bytes)
  split <- if (!is.na(colon) && !missing_colon) colon else {
    match(TRUE, bytes %in% as.raw(c(0x09:0x0d, 0x20)))
  }
  if (is.na(split)) split <- length(bytes) + 1L
  key <- google_body_strip(bytes[seq_len(split - 1L)])
  list(key = inspect_agent_text(ascii_lower_raw_v1(key)),
       value = google_body_strip(validation_raw_slice(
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

# `reading`: the whole body's google_body_reading().
inspect_agent_backend <- function(rows, inventory, reading, backend) {
  n <- nrow(rows)
  capability <- inventory$readers$view_status[[1L]]
  rows$interpretation_status <- rep(switch(
    capability, not_available = "not_available", not_parsed = "not_parsed",
    "ignored"
  ), n)
  rows$group_id <- rep(NA_integer_, n)
  rows$matcher_token <- rep(NA_character_, n)
  rows$parser_value_raw <- rep(list(NULL), n)
  # Bing's window (bing_body_window()) is Google's, line for line.
  inside <- reading$lines$inside[rows$line]
  if (backend %in% c("google", "bing")) {
    rows$interpretation_status[!inside] <- "outside_window"
  }
  if (backend == "google") {
    agents <- reading$groups$agents
    ix <- match(rows$line, agents$line)
    read <- which(!is.na(ix) & inside)
    agents <- agents[ix[read], , drop = FALSE]
    rows$group_id[read] <- agents$group
    parsed <- reading$parsed
    values <- parsed$value[match(agents$line, parsed$line)]
    rows$parser_value_raw[read] <- lapply(values, charToRaw)
    rows$matcher_token[read] <- ifelse(agents$global, "*", agents$token)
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
