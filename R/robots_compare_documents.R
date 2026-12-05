# robots_compare_documents(): compare robots.txt documents the caller holds
# or names (ROBO-wkxsizby, design/document-comparison.md). This file holds
# the spec's delivery units 2 and 3 (section 9): the full call, its input
# checks, local and URL rows, the `documents`, `readers` and `pairs` tables,
# body labels by distinct-body grouping and the byte-level `lexical_kinds`
# (unit 2); and the `decisions` level, with `pair_readers`, `cells`,
# `document_cells`, `decision_changes` and the caller's `probes` (unit 3).
# The `rules` level is a later unit; asking for it aborts with
# `robotstxtr_level_not_built`, so a requested table is never dropped
# silently. The function stays internal until the default call works
# (unit 4): no NAMESPACE entry, no man page.
#
# Later units build on the intake helpers below (cd_intake(), cd_scopes(),
# cd_body_labels(), cd_pair_plan()); keep them separate from the tables.

#' Compare robots.txt documents byte for byte and across readers
#'
#' Internal until the `rules` level lands (design/document-comparison.md
#' section 9). Every argument of the final
#' signature is validated now, so the signature never changes; a level this
#' build does not compute aborts with `robotstxtr_level_not_built`.
#'
#' `documents` is a data frame with one row per document: `document_id`
#' (unique, no `NA`) and exactly one source of `file` (a path), `body` (a
#' list column of raw vectors), `text` (character) or `url` (fetched through
#' [robots_compare_fetches()] only when `max_requests > 0`). Optional:
#' `comparison_set`, `order` (numeric or `POSIXct`), `observed_at`, `scheme`,
#' `host`, `port`, `capture_state` (`complete`, `truncated`, `unknown`),
#' `http_status`, `fetch_user_agent` and `label`. Any other column is an
#' error. On a `url` row the scope comes from the URL, `capture_state` from
#' the fetch's `body_truncated` and `http_status` from the response, so those
#' columns are not read there; `fetch_user_agent` is read on `url` rows only.
#'
#' Row faults never abort: a file that cannot be read is `read_error`; a
#' `url` that does not parse, a `fetch_user_agent` that is not a valid HTTP
#' field value, an `http_status` outside 100-599, a `capture_state` outside
#' its three values or a malformed scope is `input_invalid`.
#'
#' A row whose `http_status` is not 2xx is a policy outcome, not a body: it
#' stays `ok` and keeps its `body`, but has no `body_label`, and every pair
#' touching it reads `bytes_equal = NA`.
#'
#' @return A list of class `robotstxtr_document_comparison` with `documents`,
#'   `readers` and `pairs` (spec section 5). `body_returning` is character:
#'   `"TRUE"` on a `complete` document whose `body_label` appeared earlier,
#'   `complete`, in its set and scope while the document just before it is a
#'   `complete` different body; `"uncertain"` when a version between the
#'   first occurrence and this one is not `complete` or its bytes are unknown
#'   (`read_error`, a URL row not fetched), or this document or every earlier
#'   occurrence is not `complete`; `"FALSE"` otherwise, and on a document
#'   alone in its set and scope. `NA` without a label, and on every document
#'   of a set and scope of several whose `order` is missing or tied (only
#'   with explicit `pairs`; a warning of class
#'   `robotstxtr_recurrence_unordered` names them). An `ok` document without
#'   a label (a non-2xx status) is passed over. `http_status` and
#'   `capture_state` read `NA` where the given value was rejected.
#'   `lexical_kinds` labels the byte edit only, never its meaning: a kind is
#'   a difference on lines otherwise equal, `content` what still differs once
#'   BOM, line ends, blank lines, whitespace and comments are set aside.
#'
#'   With the `decisions` level the list adds `pair_readers`, `cells`,
#'   `document_cells`, `decision_changes` and `probes` (spec section 5).
#'   `urls` are the probes: an absolute `http://` or `https://` URL (ASCII
#'   case-insensitive), or a path starting with `/`.
#'   Each reader is evaluated in one `evaluate_rows_v1()` batch over every
#'   distinct evidence, token and probe. A path probe is evaluated once per
#'   body under the placeholder origin `https://scope.invalid`, since no URL
#'   step reads the origin; an absolute probe is evaluated as given, its one
#'   origin. `document_cells$url` is a path probe joined to the document's
#'   scope, `scope_assumed` `TRUE` where the document has none and the
#'   placeholder stands in; an absolute probe is kept as written, with
#'   `scope_assumed` `FALSE`.
#'
#'   A document is evaluated as the live engine decides the same bytes,
#'   status and cut. A `body`, `text` or `file` row with no `http_status`
#'   that is not `truncated` is supplied bytes, read by its rules as
#'   `robots_evaluate_text_v1()` reads them (spec section 2, `tokens`). A row
#'   with an `http_status` (a stored capture) or a `url` row is a fetched
#'   response, built as the fetch path builds one, so the reader's status
#'   policy and its size branches decide it: Yandex ignores a file over
#'   512,000 bytes, a 206 reads the partial-response policy, a stored 3xx
#'   (not followed) is a redirect without a usable target. A `truncated` row
#'   without an `http_status` is a cut capture, so a fetched 2xx body: it is
#'   evaluated as a 200. A `url` row's cut is its fetch's (`"ceiling"`, at
#'   `max_bytes`); a stored cut's cause is unknown (`termination_reason`
#'   `NA`).
#'
#'   Deviation from section 5, which keys `cells` on `body_label` alone:
#'   the same bytes evaluate differently under another status or cut (a
#'   google cut under 512,000 bytes is `incomplete_evidence`, a Yandex 200
#'   over 512,000 bytes `allow_all` where the supplied bytes read their
#'   rules), so `cells` and `document_cells` are keyed on (`body_label`,
#'   `capture_state`, `http_status`, `termination_reason`,
#'   `terminal_redirect_reason`): `capture_state` `"truncated"` or
#'   `"complete"`, `http_status` the final status evaluated (`NA` for
#'   supplied bytes), `termination_reason` `"ceiling"` for a `url` row's
#'   body cut or refused at `max_bytes`, `NA` for a stored cut, `"none"`
#'   otherwise, and `terminal_redirect_reason` a `url` row's own
#'   (`over_budget`, `loop`, `no_location` or `"none"`), `no_location` for a
#'   stored 3xx, `"none"` otherwise. A document whose `capture_state` is
#'   `unknown` is evaluated as complete; its recurrences read
#'   `"uncertain"`. A document with an `http_status` but no body label (not
#'   2xx, or a fetch that stored no body) has cells keyed `status_<code>` in
#'   `body_label` with `capture_state` `NA`; so has a `url` row whose fetch
#'   ended in a redirect error, under its last hop's status. A document that
#'   is not `ok` has no cells.
#'
#'   `cells$reader_status` is `"available"` where the reader decided the
#'   cell, `"not_available: <ticket>"` where it cannot (a token outside a
#'   sibling backend's profiles, an unregistered matcher) and
#'   `"not_evaluated"` where the evidence left it undecided (`reason` says
#'   why). `matched_rule_value_raw` is a list column: the matched rule's
#'   bytes as the bing, yandex and rfc9309 matchers return them, and the
#'   string `"not_available: ROBO-itlyjgav"` for google, chatgpt and claude,
#'   never `matched_rule_value`. `selected_group_lines` reads
#'   `"not_available: <ticket>"` for every reader (`"not_available:
#'   reserved"` for rfc9309, which no open ticket supplies).
#'
#'   `pair_readers` has one row per (pair, `from_reader`, `to_reader`):
#'   `status` is `not_compared` when a side's document is not `ok` or no
#'   probe was evaluated (`n_decision_changes` `NA`: nothing is claimed
#'   equal), `partial` when a side's reader has a `not_available`
#'   `selected_group` capability or a compared cell is `not_available`, else
#'   `compared`. `n_rule_changes` is `NA` until the `rules` level. A cell
#'   either side cannot supply is never compared, and never filled from the
#'   other side. `decision_changes` has one row per (pair, reader pair,
#'   token, probe) whose decision, decision source (`reason` or
#'   `matcher_status`), deciding line or selected group (`group_token`, where
#'   both readers report one) differs: `change` (a list column), `returning`
#'   and both sides' cell columns. `returning` is character, as
#'   `body_returning`: `"TRUE"` when the `to` side's decision, reason and
#'   deciding line under its reader equal those of an earlier version of its
#'   set and scope and a different one came in between, `"uncertain"`
#'   through a version that is not `complete` (a cut, a document that is
#'   not `ok`, a 2xx fetch that stored no body), `"FALSE"` otherwise. Equal
#'   cells mean no difference found on these probes, never equivalence.
#' @noRd
robots_compare_documents <- function(documents, tokens,
                                     readers = c("google", "bing", "yandex"),
                                     urls = NULL, pairs = NULL,
                                     derive_probes = TRUE, max_probes = 256L,
                                     url_normalization = NULL,
                                     levels = c("bytes", "decisions", "rules"),
                                     max_requests = 0, timeout = 10,
                                     max_bytes = 524288L,
                                     safety_level = "strict",
                                     fetch_allow_ranges = character()) {
  if (missing(documents)) {
    cd_invalid_documents("It is missing.")
  }
  if (missing(tokens)) {
    cd_invalid_tokens()
  }
  tokens <- cd_validate_tokens(tokens)
  readers <- cd_validate_readers(readers)
  cd_validate_urls(urls)
  derive_probes <- cd_validate_flag(derive_probes, "derive_probes")
  max_probes <- cd_validate_max_probes(max_probes)
  url_normalization <- cd_validate_url_normalization(
    url_normalization, readers
  )
  levels <- cd_validate_levels(levels, derive_probes)
  controls <- list(
    max_requests = cd_validate_max_requests(max_requests),
    timeout = validate_timeout(timeout),
    max_bytes = validate_max_bytes(max_bytes),
    safety_level = validate_safety_level(safety_level),
    fetch_allow_ranges = validate_fetch_allow_ranges(fetch_allow_ranges, TRUE)
  )
  docs <- cd_documents_frame(documents)
  rows <- cd_row_checks(docs)
  plan <- cd_pair_plan(docs, rows, pairs, readers)
  cd_require_built(levels)

  intake <- cd_intake(docs, rows, controls)
  labels <- cd_body_labels(intake)
  out <- list(
    documents = cd_documents_table(docs, rows, intake, labels),
    readers = cd_readers_table(readers),
    pairs = cd_pairs_table(docs, plan, intake, labels)
  )
  if ("decisions" %in% levels) {
    out <- c(out, cd_decisions(
      docs, rows, intake, labels, plan, readers, tokens,
      cd_probes_table(urls, max_probes), url_normalization, out$readers
    ))
  }
  structure(
    out,
    class = "robotstxtr_document_comparison",
    levels = levels,
    max_requests = controls$max_requests,
    requests_made = intake$requests_made,
    package_version = as.character(getNamespaceVersion("robotstxtr"))
  )
}

# --- Vocabulary ---------------------------------------------------------------

cd_levels <- c("bytes", "decisions", "rules", "diagnostics")
cd_built_levels <- c("bytes", "decisions")
cd_sources <- c("file", "body", "text", "url")
cd_columns <- c(
  "document_id", cd_sources, "comparison_set", "order", "observed_at",
  "scheme", "host", "port", "capture_state", "http_status",
  "fetch_user_agent", "label"
)
cd_capture_states <- c("complete", "truncated", "unknown")
cd_lexical_vocabulary <- c(
  "bom", "line_endings", "blank_lines", "whitespace", "comments", "content"
)

# --- Call-level checks (abort before any work, spec section 2) ---------------

cd_invalid_documents <- function(detail) {
  robots_abort(
    paste(
      "`documents` must be a data frame with a unique `document_id` and",
      "exactly one of `file`, `body`, `text` or `url` per row.", detail
    ),
    "robotstxtr_invalid_documents"
  )
}

cd_invalid_tokens <- function() {
  robots_abort(
    paste(
      "`tokens` must be a non-empty character vector of RFC 9309 product",
      "tokens (section 2.2.1: ASCII letters, `_` and `-` only); `*` names no",
      "crawler. A token is the robots.txt `User-agent:` group token, not the",
      "HTTP `User-Agent` string."
    ),
    "robotstxtr_invalid_tokens"
  )
}

# Every token is screened, whatever the reader: product_token_valid_v1()
# screens only the backends that publish the grammar.
cd_validate_tokens <- function(tokens) {
  if (!is.character(tokens) || length(tokens) == 0L || anyNA(tokens) ||
        !all(product_token_in_grammar_v1(tokens))) {
    cd_invalid_tokens()
  }
  unique(unname(tokens))
}

cd_validate_readers <- function(readers) {
  ids <- engine_readers_ids_v1()
  if (!is.character(readers) || length(readers) == 0L || anyNA(readers) ||
        !all(readers %in% ids) || anyDuplicated(readers) > 0L) {
    robots_abort(
      sprintf(
        "`readers` must name distinct readers among %s.",
        paste0("\"", ids, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_reader"
    )
  }
  unname(readers)
}

cd_validate_urls <- function(urls) {
  if (is.null(urls)) {
    return(invisible(NULL))
  }
  if (!is.character(urls) || anyNA(urls) || !all(nzchar(urls)) ||
        !all(cd_is_absolute(urls) | startsWith(urls, "/"))) {
    robots_abort(
      paste(
        "`urls` must be `NULL` or a character vector of absolute URLs or",
        "paths starting with `/`, with no `NA` or empty value."
      ),
      "robotstxtr_invalid_urls"
    )
  }
  invisible(urls)
}

cd_validate_flag <- function(x, name) {
  if (!is.logical(x) || length(x) != 1L || is.na(x)) {
    robots_abort(
      sprintf("`%s` must be a single `TRUE` or `FALSE`.", name),
      sprintf("robotstxtr_invalid_%s", name)
    )
  }
  x
}

cd_validate_max_probes <- function(max_probes) {
  if (!is.numeric(max_probes) || length(max_probes) != 1L ||
        is.na(max_probes) || max_probes < 0 ||
        max_probes != trunc(max_probes) ||
        max_probes > .Machine$integer.max) {
    robots_abort(
      paste(
        "`max_probes` must be a single whole number from 0 to",
        "`.Machine$integer.max`."
      ),
      "robotstxtr_invalid_max_probes"
    )
  }
  as.integer(max_probes)
}

# NULL keeps each reader's own default. A value with chatgpt or claude among
# the readers aborts, as reader_arguments_v1() refuses it for them: those
# readers are never skipped silently.
cd_validate_url_normalization <- function(url_normalization, readers) {
  if (is.null(url_normalization)) {
    return(NULL)
  }
  allowed <- engine_url_normalizations_v1()
  if (!is.character(url_normalization) || length(url_normalization) != 1L ||
        is.na(url_normalization) || !url_normalization %in% allowed) {
    robots_abort(
      sprintf(
        "`url_normalization` must be `NULL` or one of %s.",
        paste0("\"", allowed, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_url_normalization"
    )
  }
  agents <- intersect(readers, agent_preset_ids_v1())
  if (length(agents) > 0L) {
    reader_conflict_v1(
      agents[[1L]], "fixes the URL steps; leave `url_normalization` out."
    )
  }
  unname(url_normalization)
}

# `bytes` is always on. `derive_probes = TRUE` needs `rules`.
cd_validate_levels <- function(levels, derive_probes) {
  if (!is.character(levels) || length(levels) == 0L || anyNA(levels) ||
        !all(levels %in% cd_levels)) {
    robots_abort(
      sprintf(
        "`levels` must be a character vector of %s.",
        paste0("\"", cd_levels, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_levels"
    )
  }
  levels <- cd_levels[cd_levels %in% c("bytes", levels)]
  if (derive_probes && !"rules" %in% levels) {
    robots_abort(
      paste(
        "`derive_probes = TRUE` derives probes from the `rules` level: add",
        "\"rules\" to `levels`, or pass `derive_probes = FALSE`."
      ),
      "robotstxtr_invalid_levels"
    )
  }
  levels
}

# A requested level this build does not compute aborts rather than leaving
# its table out (spec section 7: nothing is dropped).
cd_require_built <- function(levels) {
  missing_levels <- setdiff(levels, cd_built_levels)
  if (length(missing_levels) > 0L) {
    robots_abort(
      sprintf(
        paste(
          "`levels` %s not built yet (design/document-comparison.md",
          "section 9); pass `levels = c(\"bytes\", \"decisions\")` and",
          "`derive_probes = FALSE`."
        ),
        paste0("\"", missing_levels, "\"", collapse = ", ")
      ),
      "robotstxtr_level_not_built"
    )
  }
  invisible(levels)
}

# 0, the default, means no network. Any other value is
# robots_compare_fetches()'s own budget, checked as it checks it.
cd_validate_max_requests <- function(max_requests) {
  if (is.numeric(max_requests) && length(max_requests) == 1L &&
        !is.na(max_requests) && max_requests == 0) {
    return(0L)
  }
  if (!is.numeric(max_requests) || length(max_requests) != 1L ||
        is.na(max_requests) || max_requests < 0 ||
        max_requests != trunc(max_requests) ||
        max_requests > .Machine$integer.max) {
    robots_abort(
      paste(
        "`max_requests` must be a single whole number from 0 (no network)",
        "to `.Machine$integer.max`."
      ),
      "robotstxtr_invalid_max_requests"
    )
  }
  as.integer(max_requests)
}

# A character column, or NULL when absent. A factor is read as its labels and
# a column of only NA (logical) as character NA.
cd_character <- function(x, name) {
  if (is.null(x)) {
    return(NULL)
  }
  if (is.factor(x) || (is.logical(x) && all(is.na(x)))) {
    x <- as.character(x)
  }
  if (!is.character(x)) {
    cd_invalid_documents(sprintf("Column `%s` is not character.", name))
  }
  unname(x)
}

cd_numeric <- function(x, name) {
  if (is.null(x)) {
    return(NULL)
  }
  if (is.logical(x) && all(is.na(x))) {
    x <- as.double(x)
  }
  if (!is.numeric(x)) {
    cd_invalid_documents(sprintf("Column `%s` is not numeric.", name))
  }
  as.double(unname(x))
}

# The order column as doubles: numeric or POSIXct, nothing else.
cd_order <- function(x) {
  if (is.null(x)) {
    return(NULL)
  }
  if (inherits(x, "POSIXct")) {
    return(as.double(unclass(x)))
  }
  cd_numeric(x, "order")
}

# The body column: a list of raw vectors, NULL where the row has no body.
cd_body_column <- function(x) {
  if (is.null(x)) {
    return(NULL)
  }
  if (!is.list(x)) {
    cd_invalid_documents("Column `body` is not a list column of raw vectors.")
  }
  ok <- vapply(x, function(b) is.null(b) || is.raw(b), logical(1L))
  if (!all(ok)) {
    cd_invalid_documents(sprintf(
      "Column `body` row %d is neither a raw vector nor `NULL`.",
      which(!ok)[[1L]]
    ))
  }
  lapply(unname(x), function(b) if (is.null(b)) NULL else as.vector(b))
}

# The document frame, read column by column. Returns the columns as a list
# (absent ones NULL), the source of each row and the number of rows.
cd_documents_frame <- function(documents) {
  if (!is.data.frame(documents)) {
    cd_invalid_documents("It is not a data frame.")
  }
  unknown <- setdiff(names(documents), cd_columns)
  if (length(unknown) > 0L) {
    cd_invalid_documents(sprintf(
      "Unknown column%s %s; the columns are %s.",
      if (length(unknown) == 1L) "" else "s",
      paste0("`", unknown, "`", collapse = ", "),
      paste0("`", cd_columns, "`", collapse = ", ")
    ))
  }
  n <- nrow(documents)
  id <- documents[["document_id"]]
  if (is.null(id)) {
    cd_invalid_documents("It has no `document_id` column.")
  }
  if (is.factor(id)) {
    id <- as.character(id)
  }
  if (!is.character(id) && !is.numeric(id)) {
    cd_invalid_documents("`document_id` is neither character nor numeric.")
  }
  id <- unname(id)
  missing_id <- is.na(id) | (is.character(id) & !nzchar(id))
  if (any(missing_id)) {
    cd_invalid_documents(sprintf(
      "`document_id` is missing on row %d.", which(missing_id)[[1L]]
    ))
  }
  if (anyDuplicated(id) > 0L) {
    cd_invalid_documents(sprintf(
      "`document_id` %s is duplicated.", id[[anyDuplicated(id)]]
    ))
  }
  cols <- list(
    document_id = id,
    file = cd_character(documents[["file"]], "file"),
    body = cd_body_column(documents[["body"]]),
    text = cd_character(documents[["text"]], "text"),
    url = cd_character(documents[["url"]], "url"),
    comparison_set = documents[["comparison_set"]],
    order = cd_order(documents[["order"]]),
    observed_at = documents[["observed_at"]],
    scheme = cd_character(documents[["scheme"]], "scheme"),
    host = cd_character(documents[["host"]], "host"),
    port = cd_numeric(documents[["port"]], "port"),
    capture_state = cd_character(documents[["capture_state"]],
                                 "capture_state"),
    http_status = cd_numeric(documents[["http_status"]], "http_status"),
    fetch_user_agent = cd_character(documents[["fetch_user_agent"]],
                                    "fetch_user_agent"),
    label = documents[["label"]]
  )
  given <- vapply(cd_sources, function(s) {
    x <- cols[[s]]
    if (is.null(x)) {
      return(rep(FALSE, n))
    }
    if (s == "body") {
      return(!vapply(x, is.null, logical(1L)))
    }
    !is.na(x)
  }, logical(n))
  given <- matrix(given, nrow = n)
  count <- rowSums(given)
  bad <- which(count != 1L)
  if (length(bad) > 0L) {
    cd_invalid_documents(sprintf(
      "Row %d names %s source.", bad[[1L]],
      if (count[[bad[[1L]]]] == 0L) "no" else "more than one"
    ))
  }
  set <- cols$comparison_set
  if (!is.null(set) && !is.atomic(set)) {
    cd_invalid_documents("Column `comparison_set` is not atomic.")
  }
  cols$source_kind <- cd_sources[max.col(given, ties.method = "first")]
  cols$set_id <- if (is.null(set)) rep(1L, n) else match(set, unique(set))
  cols$n <- n
  cols$echo <- lapply(
    documents[intersect(cd_echo_columns, names(documents))], unname
  )
  cols
}

# The input columns `documents` echoes, as given.
cd_echo_columns <- c(
  "document_id", "file", "url", "comparison_set", "order", "observed_at",
  "scheme", "host", "port", "fetch_user_agent", "label"
)

# --- Row checks (a fault marks its row, never the call) ----------------------

# The value of column `name` on every row, `na` where the column is absent.
cd_column <- function(docs, name, na) {
  x <- docs[[name]]
  if (is.null(x)) rep(na, docs$n) else x
}

# Per row: `invalid` (input_invalid), `bad_http` and `bad_state` (the
# rejected `http_status` and `capture_state` among them) and `scope`, the
# scope key
# `scheme://host:port` (lowercased, default port filled) or "none". A row
# whose scope cannot be read gets a key of its own, so it pairs with nothing
# by default.
cd_row_checks <- function(docs) {
  n <- docs$n
  is_url <- docs$source_kind == "url"
  http <- cd_column(docs, "http_status", NA_real_)
  bad_http <- !is_url & !is.na(http) &
    (http < 100 | http > 599 | http != trunc(http))
  state <- cd_column(docs, "capture_state", NA_character_)
  bad_state <- !is_url & !is.na(state) & !state %in% cd_capture_states
  agents <- cd_column(docs, "fetch_user_agent", NA_character_)
  bad_agent <- is_url & !is.na(agents) & !cd_agent_valid(agents)
  scope <- cd_scopes(docs)
  invalid <- bad_http | bad_state | bad_agent | is.na(scope)
  scope[is.na(scope)] <- sprintf("invalid:%d", which(is.na(scope)))
  list(
    invalid = invalid, scope = scope, is_url = is_url, bad_http = bad_http,
    bad_state = bad_state
  )
}

cd_agent_valid <- function(agents) {
  vapply(agents, function(a) {
    if (is.na(a)) {
      return(TRUE)
    }
    tryCatch(
      {
        validate_fetch_user_agent(a)
        TRUE
      },
      robotstxtr_invalid_fetch_user_agent = function(e) FALSE
    )
  }, logical(1L), USE.NAMES = FALSE)
}

# The scope key of every row: from robots_origin() on `url` rows, from
# `scheme`, `host` and `port` otherwise; "none" for a row with neither, NA
# for one that does not parse.
cd_scopes <- function(docs) {
  n <- docs$n
  scope <- rep("none", n)
  is_url <- docs$source_kind == "url"
  if (any(is_url)) {
    origin <- vapply(
      docs$url[is_url], robots_origin, character(1L), USE.NAMES = FALSE
    )
    scope[is_url] <- cd_origin_scope(origin)
  }
  scheme <- cd_column(docs, "scheme", NA_character_)
  host <- cd_column(docs, "host", NA_character_)
  port <- cd_column(docs, "port", NA_real_)
  given <- !is_url & (!is.na(scheme) | !is.na(host) | !is.na(port))
  if (any(given)) {
    scope[given] <- cd_given_scope(scheme[given], host[given], port[given])
  }
  scope
}

cd_default_port <- function(scheme) {
  ifelse(scheme == "https", "443", "80")
}

# robots_origin()'s `scheme://host[:port]/robots.txt` as a scope key, the
# default port filled in.
cd_origin_scope <- function(origin) {
  out <- rep(NA_character_, length(origin))
  ok <- !is.na(origin)
  o <- sub("/robots\\.txt$", "", origin[ok])
  scheme <- sub("://.*$", "", o)
  authority <- sub("^[a-z]+://", "", o)
  has_port <- grepl(":[0-9]+$", authority) &
    !grepl("^\\[[^]]*\\]$", authority)
  port <- ifelse(
    has_port, sub("^.*:", "", authority), cd_default_port(scheme)
  )
  host <- ifelse(has_port, sub(":[0-9]+$", "", authority), authority)
  out[ok] <- paste0(scheme, "://", host, ":", port)
  out
}

# The scope key of given `scheme`, `host` and `port`: the URL they name goes
# through robots_origin(), as a `url` row does, so one site keys alike either
# way (punycode, case, IPv6 brackets). NA when a part is malformed.
cd_given_scope <- function(scheme, host, port) {
  out <- rep(NA_character_, length(scheme))
  for (i in seq_along(scheme)) {
    url <- cd_scope_url(scheme[[i]], host[[i]], port[[i]])
    if (!is.na(url)) {
      out[[i]] <- cd_origin_scope(robots_origin(url))
    }
  }
  out
}

# `scheme://host[:port]/`, or NA for a scheme other than http or https, an
# empty host, a host holding a URL delimiter, a space or a control byte, a
# `:` outside an IPv6 literal, or a port outside 1-65535. A bare IPv6
# literal is bracketed.
cd_scope_url <- function(scheme, host, port) {
  if (is.na(scheme) || !ascii_lower(scheme) %in% c("http", "https") ||
        is.na(host) || !nzchar(host)) {
    return(NA_character_)
  }
  if (!is.na(port) && (port < 1 || port > 65535 || port != trunc(port))) {
    return(NA_character_)
  }
  v6_bracketed <- grepl("^\\[[0-9A-Fa-f:.]+\\]$", host)
  v6_bare <- grepl("^[0-9A-Fa-f.]*:[0-9A-Fa-f:.]*$", host)
  if (v6_bare) {
    host <- paste0("[", host, "]")
  } else if (!v6_bracketed &&
               grepl("[\\x01-\\x20/?#@\\[\\]\\\\%;:\\x7F]", host,
                     perl = TRUE, useBytes = TRUE)) {
    return(NA_character_)
  }
  port_part <- if (is.na(port)) "" else sprintf(":%d", as.integer(port))
  paste0(ascii_lower(scheme), "://", host, port_part, "/")
}

# --- Pairs --------------------------------------------------------------------

cd_invalid_pairs <- function(detail) {
  robots_abort(
    paste(
      "`pairs` must be `NULL` or a data frame of `from_document_id` and",
      "`to_document_id`, with optional `from_reader` and `to_reader`.", detail
    ),
    "robotstxtr_invalid_pairs"
  )
}

# The pair plan: `pairs` (pair_id, from, to: row indices) and
# `reader_pairs` (pair_id, from_reader, to_reader). Default: within each set
# and scope, each document against the next by `order`, under each reader
# against itself (spec section 4). A tie or a missing `order` in a set and
# scope of more than one document aborts.
cd_pair_plan <- function(docs, rows, pairs, readers) {
  if (is.null(pairs)) {
    return(cd_default_pairs(docs, rows, readers))
  }
  cd_explicit_pairs(docs, pairs, readers)
}

# One integer per (set, scope) group.
cd_groups <- function(docs, rows) {
  key <- paste(docs$set_id, rows$scope, sep = "\r")
  match(key, unique(key))
}

cd_default_pairs <- function(docs, rows, readers) {
  group <- cd_groups(docs, rows)
  ord <- cd_column(docs, "order", NA_real_)
  multi <- tabulate(group)[group] > 1L
  o <- order(group, ord)
  same_group <- group[o][-1L] == group[o][-length(o)]
  tie <- same_group & ord[o][-1L] == ord[o][-length(o)]
  if (any(multi & is.na(ord)) || any(tie, na.rm = TRUE)) {
    at <- if (any(multi & is.na(ord))) {
      which(multi & is.na(ord))[[1L]]
    } else {
      o[-1L][which(tie)[[1L]]]
    }
    robots_abort(
      sprintf(
        paste(
          "Ambiguous order: document `%s` shares its comparison set and scope",
          "with another document and has %s `order`. Give each document of a",
          "set and scope a distinct `order`, or pass `pairs`."
        ),
        docs$document_id[[at]],
        if (is.na(ord[[at]])) "no" else "a tied"
      ),
      "robotstxtr_ambiguous_order"
    )
  }
  from <- o[-length(o)][same_group]
  to <- o[-1L][same_group]
  cd_plan(from, to, rep(NA_character_, length(from)),
          rep(NA_character_, length(from)), readers)
}

cd_explicit_pairs <- function(docs, pairs, readers) {
  if (!is.data.frame(pairs)) {
    cd_invalid_pairs("It is not a data frame.")
  }
  known <- c("from_document_id", "to_document_id", "from_reader", "to_reader")
  unknown <- setdiff(names(pairs), known)
  if (length(unknown) > 0L) {
    cd_invalid_pairs(sprintf(
      "Unknown column%s %s.", if (length(unknown) == 1L) "" else "s",
      paste0("`", unknown, "`", collapse = ", ")
    ))
  }
  if (!all(known[1:2] %in% names(pairs))) {
    cd_invalid_pairs("A document id column is missing.")
  }
  ids <- cd_id_key(docs$document_id)
  from <- match(cd_id_key(pairs$from_document_id), ids)
  to <- match(cd_id_key(pairs$to_document_id), ids)
  if (anyNA(from) || anyNA(to)) {
    cd_invalid_pairs("A pair names a `document_id` not in `documents`.")
  }
  reader_col <- function(name) {
    x <- pairs[[name]]
    if (is.null(x)) {
      return(rep(NA_character_, nrow(pairs)))
    }
    if (is.factor(x) || (is.logical(x) && all(is.na(x)))) {
      x <- as.character(x)
    }
    if (!is.character(x) || !all(is.na(x) | x %in% readers)) {
      cd_invalid_pairs(sprintf(
        "Column `%s` must hold requested readers or `NA`.", name
      ))
    }
    unname(x)
  }
  cd_plan(from, to, reader_col("from_reader"), reader_col("to_reader"),
          readers)
}

# A document id as the string pairs are matched on: a number written out in
# full (1e5 is "100000", never "1e+05"), anything else as.character().
cd_id_key <- function(x) {
  if (!is.numeric(x)) {
    return(as.character(x))
  }
  vapply(x, function(v) {
    if (is.na(v)) {
      return(NA_character_)
    }
    format(v, scientific = FALSE, digits = 15L, trim = TRUE)
  }, character(1L), USE.NAMES = FALSE)
}

# The plan from row-index pairs. A reader pair with both readers NA means
# every requested reader against itself; one NA takes the other's reader.
cd_plan <- function(from, to, from_reader, to_reader, readers) {
  key <- paste(from, to)
  first <- !duplicated(key)
  pair_index <- match(key, key[first])
  pair_id <- sprintf("pair_%d", seq_len(sum(first)))
  from_reader[is.na(from_reader)] <- to_reader[is.na(from_reader)]
  to_reader[is.na(to_reader)] <- from_reader[is.na(to_reader)]
  both <- is.na(from_reader)
  expand <- rep(which(both), each = length(readers))
  reader_pairs <- data.frame(
    pair_id = c(pair_id[pair_index[!both]], pair_id[pair_index[expand]]),
    from_reader = c(from_reader[!both], rep(readers, sum(both))),
    to_reader = c(to_reader[!both], rep(readers, sum(both))),
    stringsAsFactors = FALSE
  )
  reader_pairs <- reader_pairs[!duplicated(reader_pairs), , drop = FALSE]
  rownames(reader_pairs) <- NULL
  list(
    pairs = data.frame(
      pair_id = pair_id, from = from[first], to = to[first],
      stringsAsFactors = FALSE
    ),
    reader_pairs = reader_pairs
  )
}

# --- Intake -------------------------------------------------------------------

# Every row's bytes, status, HTTP status and capture state. Local rows are
# read here; URL rows go through robots_compare_fetches() only when
# `max_requests > 0`, so an offline call never reaches it (it refuses a zero
# budget). Returns `bodies` (NULL where none), `status`, `http_status`,
# `capture_state`, `fetch` (robots_compare_fetches()'s columns for URL rows,
# NA elsewhere) and `requests_made`.
cd_intake <- function(docs, rows, controls) {
  n <- docs$n
  kind <- docs$source_kind
  status <- rep("ok", n)
  status[rows$invalid] <- "input_invalid"
  bodies <- vector("list", n)
  for (i in which(kind == "body")) {
    bodies[i] <- list(docs$body[[i]])
  }
  for (i in which(kind == "text")) {
    bodies[i] <- list(text_body_bytes_v1(docs$text[[i]]))
  }
  for (i in which(kind == "file" & !rows$invalid)) {
    body <- cd_read_file(docs$file[[i]])
    if (is.null(body)) {
      status[[i]] <- "read_error"
    } else {
      bodies[i] <- list(body)
    }
  }
  given_state <- cd_column(docs, "capture_state", NA_character_)
  # A file may be a cut capture; given bytes are the caller's own.
  state <- unname(c(file = "unknown", body = "complete", text = "complete",
                    url = NA_character_)[kind])
  state[!is.na(given_state)] <- given_state[!is.na(given_state)]
  # A rejected value is not echoed: the row is input_invalid.
  state[rows$bad_state] <- NA_character_
  http <- cd_column(docs, "http_status", NA_real_)
  http[rows$bad_http | kind == "url"] <- NA_real_
  http <- as.integer(http)
  fetch <- cd_fetch_frame(n)
  requests_made <- 0L
  url_rows <- which(kind == "url" & !rows$invalid)
  state[kind == "url"] <- NA_character_
  if (length(url_rows) > 0L) {
    fetched <- cd_fetch(
      docs$url[url_rows],
      cd_column(docs, "fetch_user_agent", NA_character_)[url_rows],
      controls
    )
    status[url_rows] <- fetched$status
    for (col in names(fetch)) {
      fetch[[col]][url_rows] <- fetched$frame[[col]]
    }
    bodies[url_rows] <- fetched$bodies
    http[url_rows] <- fetched$http_status
    truncated <- fetched$truncated
    fetched_state <- rep("unknown", length(url_rows))
    fetched_state[!is.na(truncated) & truncated] <- "truncated"
    fetched_state[!is.na(truncated) & !truncated] <- "complete"
    state[url_rows] <- fetched_state
    requests_made <- fetched$requests_made
  }
  no_body <- vapply(bodies, is.null, logical(1L))
  state[no_body] <- NA_character_
  list(
    bodies = bodies, status = status, http_status = http,
    capture_state = state, fetch = fetch, requests_made = requests_made
  )
}

# A file's exact bytes, or NULL when it cannot be read.
cd_read_file <- function(path) {
  tryCatch(
    {
      if (!file.exists(path) || dir.exists(path)) {
        return(NULL)
      }
      size <- file.info(path)$size
      readBin(path, what = "raw", n = max(size, 0))
    },
    error = function(e) NULL,
    warning = function(w) NULL
  )
}

# robots_compare_fetches()'s per-observation columns this table keeps: all
# but the plan keys, the status and the columns `documents` has its own of.
cd_fetch_columns <- function() {
  prototype <- cd_fetch_prototype()
  setdiff(names(prototype), c(
    "observation_id", "variant_id", "label", "repeat_index", "url",
    "observation_status", "http_status", "body_label", "body_size", "body"
  ))
}

cd_fetch_prototype <- function() {
  compare_observation_frame(compare_plan(validate_variants(character())),
                            list())
}

# Those columns for `n` rows, all NA (list columns NULL), typed as
# robots_compare_fetches() types them.
cd_fetch_frame <- function(n) {
  prototype <- cd_fetch_prototype()
  cols <- cd_fetch_columns()
  frame <- prototype[rep(NA_integer_, n), cols, drop = FALSE]
  rownames(frame) <- NULL
  as.list(frame)
}

# URL rows through robots_compare_fetches(), in batches of at most
# compare_max_observations (its plan cap), each given the budget the earlier
# ones left. A row never sent, or left unrequested by a batch, read
# `budget_exhausted`; with no budget every row is `not_requested` and the
# function is never called.
cd_fetch <- function(urls, agents, controls) {
  n <- length(urls)
  cols <- cd_fetch_columns()
  out <- list(
    status = rep("not_requested", n), frame = cd_fetch_frame(n),
    bodies = vector("list", n), http_status = rep(NA_integer_, n),
    truncated = rep(NA, n), requests_made = 0L
  )
  remaining <- controls$max_requests
  if (remaining < 1L) {
    return(out)
  }
  out$status[] <- "budget_exhausted"
  for (start in seq.int(1L, n, by = compare_max_observations)) {
    if (remaining < 1L) {
      break
    }
    idx <- start:min(n, start + compare_max_observations - 1L)
    res <- robots_compare_fetches(
      data.frame(
        url = urls[idx], fetch_user_agent = agents[idx],
        stringsAsFactors = FALSE
      ),
      max_requests = remaining, timeout = controls$timeout,
      max_bytes = controls$max_bytes, safety_level = controls$safety_level,
      fetch_allow_ranges = controls$fetch_allow_ranges
    )
    obs <- res$observations
    obs <- obs[order(obs$variant_id), , drop = FALSE]
    out$status[idx] <- cd_fetch_status(obs$observation_status)
    for (col in cols) {
      out$frame[[col]][idx] <- obs[[col]]
    }
    out$bodies[idx] <- obs$body
    out$http_status[idx] <- obs$http_status
    out$truncated[idx] <- obs$body_truncated
    spent <- attr(res, "requests_made")
    out$requests_made <- out$requests_made + spent
    remaining <- remaining - spent
  }
  out
}

cd_fetch_status <- function(observation_status) {
  map <- c(
    response = "ok", refused = "fetch_failed",
    acquisition_failure = "fetch_failed", input_invalid = "input_invalid",
    not_requested = "budget_exhausted", budget_exhausted = "budget_exhausted"
  )
  unname(map[observation_status])
}

# --- Body labels --------------------------------------------------------------

# The rows whose bytes are a robots body: `ok`, with a body, and an HTTP
# status that is absent or 2xx (a 4xx or 5xx is a policy outcome, spec
# section 3).
cd_labelable <- function(intake) {
  http <- intake$http_status
  intake$status == "ok" &
    !vapply(intake$bodies, is.null, logical(1L)) &
    (is.na(http) | (http >= 200L & http <= 299L))
}

# Report-local labels by exact bytes, in every capture state (spec section
# 3): one native grouping pass over every labelable body
# (matcher_body_groups_v1()), never a pairwise scan. Returns `label` per row
# (NA where none), `index` per row into `distinct_bodies`, and
# `distinct_bodies`.
cd_body_labels <- function(intake) {
  n <- length(intake$bodies)
  labelable <- which(cd_labelable(intake))
  index <- rep(NA_integer_, n)
  groups <- matcher_body_groups_v1(intake$bodies[labelable])
  index[labelable] <- groups$body_index
  label <- rep(NA_character_, n)
  label[!is.na(index)] <- sprintf("body_%d", index[!is.na(index)])
  list(
    label = label, index = index, distinct_bodies = groups$distinct_bodies
  )
}

# `body_returning` (spec section 5) within each set and scope, walking the
# documents in `order`; see cd_returning_walk(). A document whose bytes are
# not known (a status other than `ok`) is a version whose body is unknown, so
# it stays in the walk; an `ok` document without a label (a non-2xx policy
# outcome) is passed over, as the spec does not say whether its absence of
# a body separates two occurrences. NA for a document without a label, and
# for every document of a group whose order is missing or tied, which
# signals `robotstxtr_recurrence_unordered` (spec section 4: recurrence is
# found whatever the pairs are, so a group left out is said).
cd_body_returning <- function(docs, rows, labels, state, status) {
  n <- docs$n
  out <- rep(NA_character_, n)
  group <- cd_groups(docs, rows)
  ord <- cd_column(docs, "order", NA_real_)
  walked <- !is.na(labels) | status != "ok"
  unordered <- integer()
  for (members in split(seq_len(n), group)) {
    if (length(members) > 1L &&
          (anyNA(ord[members]) || anyDuplicated(ord[members]) > 0L)) {
      if (!all(is.na(labels[members]))) {
        unordered <- c(unordered, members[[1L]])
      }
      next
    }
    members <- members[order(ord[members])]
    members <- members[walked[members]]
    out[members] <- cd_returning_walk(labels[members], state[members])
  }
  if (length(unordered) > 0L) {
    cd_warn_unordered(docs, rows, unordered)
  }
  out
}

# One set and scope, in order. A document is sure when it has a label and is
# `complete`. For a labeled document whose label appeared earlier:
# - "FALSE" when the document just before is a sure one of the same label;
# - "TRUE" when this document is sure, the one just before is a sure one of
#   another label, and an earlier occurrence is sure;
# - "uncertain" when some document between the first occurrence and this one
#   is not a sure one of the same label: a different body may have sat
#   there (spec section 3: a recurrence through a body that is not
#   complete);
# - "FALSE" otherwise. A label not seen before is "FALSE"; no label is NA.
cd_returning_walk <- function(label, state) {
  out <- rep(NA_character_, length(label))
  sure <- !is.na(label) & !is.na(state) & state == "complete"
  for (k in which(!is.na(label))) {
    l <- label[[k]]
    same <- label %in% l
    seen <- which(same[seq_len(k - 1L)])
    if (length(seen) == 0L) {
      out[[k]] <- "FALSE"
      next
    }
    p <- k - 1L
    if (sure[[p]] && same[[p]]) {
      out[[k]] <- "FALSE"
    } else if (sure[[k]] && sure[[p]] && any(sure[seen])) {
      out[[k]] <- "TRUE"
    } else {
      between <- seq_len(p)
      between <- between[between > seen[[1L]]]
      open <- !all(sure[between] & same[between])
      out[[k]] <- if (open) "uncertain" else "FALSE"
    }
  }
  out
}

cd_warn_unordered <- function(docs, rows, first) {
  set <- docs$comparison_set
  set_name <- if (is.null(set)) {
    rep("(the default set)", length(first))
  } else {
    as.character(set[first])
  }
  where <- sprintf("set %s, scope %s", set_name, rows$scope[first])
  warning(structure(
    class = c("robotstxtr_recurrence_unordered", "warning", "condition"),
    list(
      message = paste0(
        "body_returning was not computed for ",
        paste(where, collapse = "; "),
        ": its documents have no usable order (a missing or tied `order`)."
      ),
      call = NULL
    )
  ))
}

# --- Tables -------------------------------------------------------------------

cd_documents_table <- function(docs, rows, intake, labels) {
  out <- data.frame(document_id = docs$document_id, stringsAsFactors = FALSE)
  for (col in setdiff(names(docs$echo), "document_id")) {
    out[[col]] <- docs$echo[[col]]
  }
  bodies <- intake$bodies
  sizes <- vapply(bodies, function(b) {
    if (is.null(b)) NA_integer_ else length(b)
  }, integer(1L))
  out$source_kind <- docs$source_kind
  out$document_status <- intake$status
  out$http_status <- intake$http_status
  out$capture_state <- intake$capture_state
  out$body_size <- sizes
  out$body_label <- labels$label
  out$body_returning <- cd_body_returning(
    docs, rows, labels$label, intake$capture_state, intake$status
  )
  out$body <- bodies
  for (col in names(intake$fetch)) {
    out[[col]] <- intake$fetch[[col]]
  }
  out
}

cd_pairs_table <- function(docs, plan, intake, labels) {
  p <- plan$pairs
  from_label <- labels$label[p$from]
  to_label <- labels$label[p$to]
  state <- intake$capture_state
  complete <- !is.na(state) & state == "complete"
  known <- !is.na(from_label) & !is.na(to_label) &
    complete[p$from] & complete[p$to]
  bytes_equal <- ifelse(known, from_label == to_label, NA)
  profiles <- new.env(parent = emptyenv())
  profile_of <- function(row) {
    key <- labels$label[[row]]
    if (is.null(profiles[[key]])) {
      profiles[[key]] <- cd_lexical_profile(intake$bodies[[row]])
    }
    profiles[[key]]
  }
  kinds <- lapply(seq_len(nrow(p)), function(k) {
    if (is.na(bytes_equal[[k]])) {
      return(NA_character_)
    }
    if (bytes_equal[[k]]) {
      return(character())
    }
    cd_lexical_kinds(profile_of(p$from[[k]]), profile_of(p$to[[k]]))
  })
  out <- data.frame(
    pair_id = p$pair_id,
    from_document_id = docs$document_id[p$from],
    to_document_id = docs$document_id[p$to],
    bytes_equal = bytes_equal,
    stringsAsFactors = FALSE
  )
  out$lexical_kinds <- kinds
  out
}

# --- Lexical kinds (byte level, reader-neutral; spec section 5) --------------

# A line's bytes as a string usable as a key. NUL and 0x01 are escaped
# (0x01 0x01 and 0x01 0x02) so embedded NUL survives; non-ASCII strings are
# marked "bytes", so every comparison is byte for byte in any locale.
cd_line_text <- function(bytes) {
  code <- as.integer(bytes)
  low <- code <= 1L
  if (any(low)) {
    width <- 1L + low
    end <- cumsum(width)
    out <- rep(bytes, width)
    out[end[low] - 1L] <- as.raw(1L)
    out[end[low]] <- as.raw(code[low] + 1L)
    bytes <- out
  }
  text <- rawToChar(bytes)
  Encoding(text) <- "bytes"
  text
}

# The lines of a body (BOM already removed): `content` without its
# terminator, and `term`, one of "LF", "CRLF", "CR", or "" for a last line
# with none.
cd_split_lines <- function(bytes) {
  n <- length(bytes)
  if (n == 0L) {
    return(list(content = character(), term = character()))
  }
  cr <- bytes == as.raw(0x0d)
  lf <- bytes == as.raw(0x0a)
  crlf <- cr & c(lf[-1L], FALSE)
  lone_lf <- lf & !c(FALSE, cr[-n])
  lone_cr <- cr & !crlf
  starts <- c(which(crlf), which(lone_lf), which(lone_cr))
  term <- rep(c("CRLF", "LF", "CR"),
              c(sum(crlf), sum(lone_lf), sum(lone_cr)))
  o <- order(starts)
  starts <- starts[o]
  term <- term[o]
  width <- ifelse(term == "CRLF", 2L, 1L)
  from <- c(1L, starts + width)
  to <- c(starts - 1L, n)
  if (from[[length(from)]] > n) {
    from <- from[-length(from)]
    to <- to[-length(to)]
  } else {
    term <- c(term, "")
  }
  content <- vapply(seq_along(from), function(i) {
    if (from[[i]] > to[[i]]) "" else cd_line_text(bytes[from[[i]]:to[[i]]])
  }, character(1L))
  list(content = content, term = term)
}

cd_sub <- function(pattern, replacement, x, all = FALSE) {
  f <- if (all) gsub else sub
  f(pattern, replacement, x, perl = TRUE, useBytes = TRUE)
}

# Blanks collapsed and trimmed, and none around the first colon.
cd_squash <- function(x) {
  x <- cd_sub("[ \t]+", " ", x, all = TRUE)
  x <- cd_sub("^ | $", "", x, all = TRUE)
  cd_sub(" ?: ?", ":", x)
}

# One body's lexical projections, computed once per distinct body.
cd_lexical_profile <- function(bytes) {
  bom <- length(bytes) >= 3L &&
    identical(bytes[1:3], as.raw(c(0xef, 0xbb, 0xbf)))
  if (bom) {
    bytes <- bytes[-(1:3)]
  }
  lines <- cd_split_lines(bytes)
  content <- lines$content
  has_comment <- grepl("#", content, fixed = TRUE, useBytes = TRUE)
  stripped <- cd_sub("[ \t]*#.*$", "", content)
  comment <- ifelse(has_comment, cd_sub("^.*?([ \t]*#.*)$", "\\1", content),
                    "")
  full <- cd_squash(stripped)
  blank <- grepl("^[ \t]*$", content, perl = TRUE, useBytes = TRUE)
  list(
    bom = bom,
    full = full,
    with_term = paste0(lines$term, "|", full),
    stripped = stripped,
    with_comment = paste0(full, "\001", comment),
    blank = blank,
    comment_only = content[!blank & has_comment & !nzchar(full)]
  )
}

# TRUE when some line differs in `raw` yet agrees in `p`: positionally when
# both bodies have as many lines, else as sets.
cd_kind_differs <- function(raw_a, p_a, raw_b, p_b) {
  if (length(raw_a) == length(raw_b)) {
    return(any(raw_a != raw_b & p_a == p_b))
  }
  any(!raw_a %in% raw_b & p_a %in% p_b) ||
    any(!raw_b %in% raw_a & p_b %in% p_a)
}

# Blank lines differ: the run of blank lines before each other line (and at
# the end) when both bodies have as many other lines, else their count.
cd_blank_differs <- function(a, b) {
  gaps <- function(blank) {
    diff(c(0L, which(!blank), length(blank) + 1L)) - 1L
  }
  ga <- gaps(a$blank)
  gb <- gaps(b$blank)
  if (length(ga) == length(gb)) {
    return(!identical(ga, gb))
  }
  sum(a$blank) != sum(b$blank)
}

cd_lexical_kinds <- function(a, b) {
  found <- c(
    bom = a$bom != b$bom,
    line_endings = cd_kind_differs(a$with_term, a$full, b$with_term, b$full),
    blank_lines = cd_blank_differs(a, b),
    whitespace = cd_kind_differs(a$stripped, a$full, b$stripped, b$full),
    comments = cd_kind_differs(
      a$with_comment, a$full, b$with_comment, b$full
    ) || !identical(sort(a$comment_only, method = "radix"),
                    sort(b$comment_only, method = "radix")),
    content = !identical(a$full[nzchar(a$full)], b$full[nzchar(b$full)])
  )
  kinds <- names(found)[found]
  # Bytes that differ always carry a kind: a difference the line checks do
  # not place is content.
  if (length(kinds) == 0L) "content" else kinds
}

# --- Readers ------------------------------------------------------------------

cd_itlyjgav <- "not_available: ROBO-itlyjgav"
# The Bing and Yandex inventories reach this package with the re-vendor
# (spec section 7), as parse_inventory_waiting_v1() says.
cd_jtsmzesl <- "not_available: ROBO-jtsmzesl"
# What no open ticket would supply (rfc9309's groups, rules and lines).
cd_reserved <- "not_available: reserved"

# What each reader can supply (spec section 7). One static table; only
# rfc9309's `decisions` is derived, from the matcher registry: `available`
# where the rfc9309 matcher is registered. A cell no reader of its own can
# fill is `not_available: <ticket>`, never Google's value; rfc9309's cells
# no open ticket would supply are `not_available: reserved`.
cd_capabilities <- function() {
  google_note <- paste(
    "selected_group: the group category only (own token, parent token, *),",
    "lines not_available until ROBO-itlyjgav; rules, groups: Google's parser",
    "view, raw bytes not_available until ROBO-itlyjgav"
  )
  sibling_note <- function(engine, tokens, inventory) {
    sprintf(
      paste(
        "decisions: %s profile tokens only (%s) until ROBO-jtsmzesl and",
        "ROBO-bqfdoimn; selected_group: not reported until ROBO-bqfdoimn;",
        "rules, groups, other_lines: no inventory until %s is vendored",
        "(ROBO-jtsmzesl); Google's view is not a substitute"
      ),
      engine, tokens, inventory
    )
  }
  google_like <- c(
    decisions = "available", selected_group = "limited", rules = "limited",
    groups = "limited", other_lines = cd_itlyjgav
  )
  sibling <- c(
    decisions = "limited", selected_group = "not_available: ROBO-bqfdoimn",
    rules = cd_jtsmzesl, groups = cd_jtsmzesl, other_lines = cd_jtsmzesl
  )
  rfc <- rep("not_available: reserved", 5L)
  cells <- rbind(
    google = google_like, bing = sibling, yandex = sibling, rfc9309 = rfc,
    chatgpt = google_like, claude = google_like
  )
  colnames(cells) <- names(google_like)
  data.frame(
    reader = rownames(cells),
    cells,
    diagnostics = "not_available: reserved",
    note = c(
      google_note,
      sibling_note("Bing", "bingbot, adidxbot", "BING-wkcgovqr"),
      sibling_note("Yandex", "Yandex, YandexAdditionalBot", "YDX-erlregdy"),
      paste(
        "decisions: the rfc9309 matcher decides (ROBO-tcgppljp); its",
        "selected group, rules, groups and other lines are not reported"
      ),
      google_note, google_note
    ),
    fidelity_note = c(
      paste(
        "this package's vendored Google robots.txt library, not the live",
        "Googlebot"
      ),
      paste(
        "this package's Bing backend, not the live engine; known gaps in",
        "design/engine-disagreements.md"
      ),
      paste(
        "this package's Yandex backend, not the live engine: the live engine",
        "ends a stacked User-agent run at a Crawl-delay, comment or blank",
        "line, this backend does not (class 1, ROBO-akmpmvht); further gaps",
        "in design/engine-disagreements.md"
      ),
      paste(
        "this package's rfc9309 matcher (ROBO-tcgppljp): one reading of",
        "RFC 9309, not any live crawler"
      ),
      paste(
        "the Google backend under ChatGPT's measured URL steps and body",
        "window, not the live agent"
      ),
      paste(
        "the Google backend under Claude's measured URL steps and refusal",
        "limit, not the live agent"
      )
    ),
    stringsAsFactors = FALSE,
    row.names = NULL
  )
}

cd_readers_table <- function(readers) {
  contract <- robots_engine_contract_v1()
  table <- engine_reader_table_v1()
  backend <- table$matcher_backend[match(readers, table$reader)]
  caps <- cd_capabilities()
  caps <- caps[match(readers, caps$reader), , drop = FALSE]
  availability <- unname(contract$matcher_availability[backend])
  rfc <- readers == "rfc9309" & availability == "available"
  caps$decisions[rfc] <- "available"
  out <- data.frame(
    reader = readers,
    backend = backend,
    revision = unname(contract$matcher_revisions[backend]),
    availability = availability,
    caps[, c("decisions", "selected_group", "rules", "groups",
             "other_lines", "diagnostics", "note", "fidelity_note")],
    stringsAsFactors = FALSE,
    row.names = NULL
  )
  out
}

# --- Decisions (spec section 9, unit 3) ---------------------------------------

# The documented placeholder origin of a path probe (spec section 2).
cd_probe_origin <- "https://scope.invalid"

# A probe is absolute when it starts with `http://` or `https://` (ASCII
# case-insensitive), the schemes a robots.txt governs (RFC 9309 section
# 2.3); anything else must be a path starting with `/`.
cd_is_absolute <- function(urls) {
  grepl("^https?://", urls, ignore.case = TRUE, perl = TRUE,
        useBytes = TRUE)
}

# The caller's probes, each once, in the order given. None is derived in
# this unit, so the cap drops nothing; both are recorded (spec section 5).
cd_probes_table <- function(urls, max_probes) {
  urls <- unique(if (is.null(urls)) character() else unname(urls))
  out <- data.frame(
    probe_id = sprintf("probe_%d", seq_along(urls)),
    url = urls,
    origin = rep("given", length(urls)),
    stringsAsFactors = FALSE
  )
  attr(out, "max_probes") <- max_probes
  attr(out, "dropped") <- 0L
  out
}

# The URL each probe is evaluated at: an absolute probe as given, a path
# under the placeholder origin. A robots.txt match reads the path and query
# only (RFC 9309 section 2.2.2) and no URL step reads the origin
# (R/url-preprocessing-v1.R), so one evaluation serves every scope.
cd_probe_eval_urls <- function(probes) {
  absolute <- cd_is_absolute(probes$url)
  ifelse(absolute, probes$url, paste0(cd_probe_origin, probes$url))
}

# The evaluation key of every `ok` document, from what decides its cells
# (owner principle: where the live engine decides a fetch, the comparator
# decides the same bytes, status and cut the same way):
# - `label`: its `body_label`, or `status_<code>` for a document with an
#   HTTP status but no labeled body (a non-2xx status, a fetch that stored
#   no body, or a fetch that ended in a redirect error);
# - `state`: "truncated", "complete" (`unknown` included), or NA without a
#   body;
# - `http`: the final status the evidence carries. NA marks supplied bytes:
#   a `body`, `text` or `file` row with no `http_status` that is not cut
#   (spec section 2, `tokens`). A row with an `http_status` (a stored
#   capture) or a `url` row is fetched evidence; so is a cut row without
#   one, since a cut capture is a fetched 2xx body: it is evaluated as 200.
#   A `url` row that ended in a redirect error has no `http_status`; its
#   final status is its last hop's (cd_last_hop_status());
# - `termination`: a `url` row's own fetch value ("ceiling" for a body cut
#   or refused at `max_bytes`, the only cut a fetch makes, else "none");
#   NA for a stored cut, whose cause is unknown; "none" otherwise;
# - `redirect`: the terminal redirect reason of the evidence: a `url` row's
#   own fetch value, "no_location" for a stored 3xx (cd_fetch_result()),
#   "none" otherwise. So a fetch that ran out of redirects on a 301 and a
#   stored 301 never share a key.
# NA throughout for a document that is not `ok` or has neither a body nor
# a status: it has no cells.
cd_cell_keys <- function(docs, intake, labels) {
  n <- length(intake$bodies)
  url_row <- docs$source_kind == "url"
  http <- intake$http_status
  outcome <- intake$fetch$fetch_outcome
  redirect_error <- url_row & intake$status == "ok" & !is.na(outcome) &
    outcome == "redirect_error"
  http[redirect_error] <- vapply(
    intake$fetch$redirect_hops[redirect_error], cd_last_hop_status,
    integer(1L)
  )
  has_label <- !is.na(labels$label)
  label <- rep(NA_character_, n)
  state <- rep(NA_character_, n)
  cut <- has_label & !is.na(intake$capture_state) &
    intake$capture_state == "truncated"
  label[has_label] <- labels$label[has_label]
  state[has_label] <- ifelse(cut[has_label], "truncated", "complete")
  status_row <- intake$status == "ok" & !has_label & !is.na(http)
  label[status_row] <- sprintf("status_%d", http[status_row])
  http[cut & is.na(http)] <- 200L
  termination <- rep("none", n)
  refused <- url_row & !is.na(outcome) & outcome == "body_too_large"
  termination[url_row & (cut | refused)] <- "ceiling"
  termination[!url_row & cut] <- NA_character_
  redirect <- rep("none", n)
  redirect[url_row] <- intake$fetch$terminal_redirect_reason[url_row]
  redirect[!url_row & !is.na(http) & http >= 300L & http <= 399L] <-
    "no_location"
  keep <- !is.na(label)
  key <- rep(NA_character_, n)
  key[keep] <- paste(label, state, http, termination, redirect,
                     sep = "\r")[keep]
  list(key = key, label = label, state = state, http = http,
       termination = termination, redirect = redirect)
}

# The status of a fetch's last redirect hop: the final status every
# redirect error records (acquire_robots() logs the hop before it returns
# `over_budget` or `loop`, acquire_no_location_result() logs it for
# `no_location`). NA without one.
cd_last_hop_status <- function(hops) {
  status <- if (length(hops) > 0L) hops[[length(hops)]]$status
  if (length(status) != 1L) NA_integer_ else as.integer(status)
}

# One evidence row per evaluation key. Supplied bytes are
# supplied_evidence_v1()'s row. Fetched evidence goes through the fetch
# path's own builders, make_source_result() and
# source_results_to_evidence_v1(), so source_evidence_status_v1() and then
# the reader's status policy and size branches decide it as they decide a
# fetch.
cd_evidence <- function(keys, intake) {
  first <- which(!is.na(keys$key) & !duplicated(keys$key))
  if (length(first) == 0L) {
    return(empty_evidence_v1())
  }
  ev <- do.call(rbind, lapply(first, function(i) {
    if (is.na(keys$http[[i]])) {
      return(supplied_evidence_v1(intake$bodies[[i]], keys$key[[i]]))
    }
    row <- source_results_to_evidence_v1(
      list(cd_fetch_result(keys, intake, i)), keys$key[[i]], NA_character_,
      NA_character_, NA_real_, NA_integer_, NA, NA_character_
    )
    # Every producer pairs a cut with `incomplete`; a stored cut has no
    # termination reason for source_evidence_status_v1() to read.
    if (isTRUE(row$body_truncated)) {
      row$evidence_status <- "incomplete"
    }
    row
  }))
  rownames(ev) <- NULL
  ev
}

# Document `i`'s fetched result, as make_source_result() assembles one. A
# `url` row keeps its fetch's outcome, status, redirect count and reason
# and observed bytes; its final status is the key's, which for a
# redirect error is the last hop's, as acquire_robots(),
# acquire_loop_result() and acquire_no_location_result() record it (their
# Location and message, which the observation does not keep, decide
# nothing). A stored capture is the response a fetch would have ended on:
# its status classified as classify_status() does, with its bytes (only a
# 2xx's are read); a stored 3xx was not followed, so it is a redirect without a
# usable target (acquire_no_location_result()), which the policy table
# reads as a protocol error.
cd_fetch_result <- function(keys, intake, i) {
  http <- keys$http[[i]]
  body <- intake$bodies[[i]]
  cut <- identical(keys$state[[i]], "truncated")
  fetch <- intake$fetch
  if (!is.na(fetch$fetch_outcome[[i]])) {
    observed <- fetch$observed_bytes[[i]]
    return(make_source_result(
      fetch$fetch_outcome[[i]], intake$http_status[[i]], NA_character_,
      fetch$redirect_count[[i]], body, NA_character_,
      terminal_redirect_reason = fetch$terminal_redirect_reason[[i]],
      observed_bytes = if (is.na(observed)) NULL else observed,
      body_truncated = cut,
      termination_reason = keys$termination[[i]],
      final_http_status = http
    ))
  }
  if (http >= 300L && http <= 399L) {
    return(acquire_no_location_result(NA_character_, http, 0L, list()))
  }
  make_source_result(
    classify_status(http), http, NA_character_, 0L, body, NA_character_,
    body_truncated = cut, termination_reason = keys$termination[[i]]
  )
}

# Whether a reader can say this cell: "available" when it decided it,
# "not_available: <ticket>" when it cannot (a token outside a sibling
# backend's profiles waits on its generic token mode, ROBO-bqfdoimn; a
# backend without a registered matcher), "not_evaluated" when the evidence
# left it undecided.
cd_reader_status <- function(res) {
  out <- rep("not_evaluated", nrow(res))
  out[!is.na(res$url_decision)] <- "available"
  out[res$matcher_status == "unsupported_profile" |
        res$reason == "unsupported_product_token"] <-
    "not_available: ROBO-bqfdoimn"
  # ROBO-tcgppljp landed: a matcher left unregistered waits on no ticket.
  out[res$matcher_status == "capability_unavailable"] <- cd_reserved
  out
}

# `selected_group_lines` per reader: no reader's evaluator returns the lines
# of its selected group yet (spec section 5). No open ticket would supply
# rfc9309's (spec section 7), so it is reserved.
cd_group_lines <- function(reader) {
  unname(c(
    google = cd_itlyjgav, chatgpt = cd_itlyjgav, claude = cd_itlyjgav,
    bing = "not_available: ROBO-bqfdoimn",
    yandex = "not_available: ROBO-bqfdoimn",
    rfc9309 = "not_available: reserved"
  )[reader])
}

cd_cell_columns <- c(
  "body_label", "capture_state", "http_status", "termination_reason",
  "terminal_redirect_reason",
  "reader", "token", "probe_id",
  "url_decision", "reason", "matcher_status", "matched_line",
  "matched_rule_type", "matched_rule_value_raw", "selected_group_lines",
  "group_token", "reader_status", "group_selection",
  "group_selection_provenance", "group_selection_source", "group_note",
  "rfc9309_basis", "rfc9309_basis_points"
)

# One reader's cells: one evaluate_rows_v1() batch over every evaluation
# key, token and probe (spec section 9: never a loop of
# robots_evaluate_text_v1()). Returns the cells and their keys.
cd_reader_cells <- function(reader, evidence, key_table, tokens, probes,
                            eval_urls, url_normalization) {
  table <- engine_reader_table_v1()
  row <- table[table$reader == reader, , drop = FALSE]
  n_tokens <- length(tokens)
  n_probes <- nrow(probes)
  key <- rep(evidence$source_id, each = n_tokens * n_probes)
  token <- rep(rep(tokens, each = n_probes), nrow(evidence))
  probe <- rep(seq_len(n_probes), nrow(evidence) * n_tokens)
  n <- length(key)
  url <- eval_urls[probe]
  backend <- rep(row$matcher_backend, n)
  url_valid <- !is.na(url) & nzchar(url)
  token_valid <- product_token_valid_v1(token, backend)
  source <- ifelse(url_valid & token_valid, key, NA_character_)
  # NULL is each engine reader's public default; an agent reader replaces
  # the mode with its own URL steps.
  mode <- if (is.null(url_normalization)) "rfc3986" else url_normalization
  refused <- new.env(parent = emptyenv())
  res <- withCallingHandlers(
    evaluate_rows_v1(
      url, token, rep(row$robots_policy_ruleset, n), backend, source,
      evidence, url_valid, token_valid, NA_character_, NA_real_,
      NA_integer_, NA, NA_character_, url_normalization = mode,
      reader = reader
    ),
    # The engine names its internal source ids; say the documents instead.
    robotstxtr_claude_host_refused = function(w) {
      refused$seen <- TRUE
      invokeRestart("muffleWarning")
    }
  )
  if (isTRUE(refused$seen)) {
    cd_warn_claude_refused(res, key, token, evidence, key_table)
  }
  at <- match(key, key_table$key)
  cells <- data.frame(
    body_label = key_table$label[at],
    capture_state = key_table$state[at],
    http_status = key_table$http[at],
    termination_reason = key_table$termination[at],
    terminal_redirect_reason = key_table$redirect[at],
    reader = rep(reader, n),
    token = token,
    probe_id = probes$probe_id[probe],
    stringsAsFactors = FALSE
  )
  for (col in c("url_decision", "reason", "matcher_status", "matched_line",
                "matched_rule_type", "group_token", "group_selection",
                "group_selection_provenance", "group_selection_source",
                "group_note", "rfc9309_basis", "rfc9309_basis_points")) {
    cells[[col]] <- res[[col]]
  }
  cells$matched_rule_value_raw <- if (reader %in% c("bing", "yandex",
                                                    "rfc9309")) {
    res$matched_rule_value_raw
  } else {
    rep(list(cd_itlyjgav), n)
  }
  cells$selected_group_lines <- rep(cd_group_lines(reader), n)
  cells$reader_status <- cd_reader_status(res)
  list(cells = cells[cd_cell_columns], key = key)
}

# The engine's `robotstxtr_claude_host_refused` warning, naming the
# documents whose claude cells read the refusal and each file's size.
cd_warn_claude_refused <- function(res, key, token, evidence, key_table) {
  hit <- !is.na(res$policy_reason) &
    res$policy_reason == "claude_file_over_500000_bytes"
  keys <- unique(key[hit])
  ev <- evidence[match(keys, evidence$source_id), , drop = FALSE]
  sizes <- vapply(seq_len(nrow(ev)), function(i) {
    claude_refusal_size_v1(ev[i, , drop = FALSE])
  }, character(1L))
  docs <- key_table$documents[match(keys, key_table$key)]
  other <- !all(claude_measured_token_v1(token[hit]))
  warning(structure(
    class = c("robotstxtr_claude_host_refused", "warning", "condition"),
    list(
      message = paste0(
        "reader = \"claude\": Claude's API refuses every URL on the host of ",
        "a robots.txt file over its 500,000-byte limit, so the claude cells ",
        "of ", paste0(docs, " (", sizes, " bytes)", collapse = "; "),
        " read that policy outcome (`reason = \"policy_disallow_all\"`), ",
        "not the file's rules.",
        if (other) {
          paste0(
            " For a token other than Claude-User this is assumed: it was ",
            "observed on Claude-User."
          )
        }
      ),
      call = NULL
    )
  ))
}

# A scope key's origin as a URL writes it: the default port left out.
cd_scope_origin <- function(scope) {
  out <- sub("^(https://.*):443$", "\\1", scope)
  sub("^(http://.*):80$", "\\1", out)
}

# One row per (document with cells, probe): a path probe joined to that
# document's scope, or to the placeholder origin where it has none
# (`scope_assumed`); an absolute probe as written, assuming nothing.
cd_document_cells <- function(docs, rows, keys, probes) {
  d <- which(!is.na(keys$key))
  n_probes <- nrow(probes)
  doc <- rep(d, each = n_probes)
  probe <- rep(seq_len(n_probes), length(d))
  url <- probes$url[probe]
  path <- !cd_is_absolute(url)
  no_scope <- rows$scope[doc] == "none"
  base <- cd_scope_origin(rows$scope[doc])
  base[no_scope] <- cd_probe_origin
  url[path] <- paste0(base[path], url[path])
  data.frame(
    document_id = docs$document_id[doc],
    body_label = keys$label[doc],
    capture_state = keys$state[doc],
    http_status = keys$http[doc],
    termination_reason = keys$termination[doc],
    terminal_redirect_reason = keys$redirect[doc],
    probe_id = probes$probe_id[probe],
    url = url,
    scope_assumed = path & no_scope,
    stringsAsFactors = FALSE
  )
}

# NA-aware inequality: two NA are equal, NA and a value differ.
cd_differs <- function(a, b) {
  (is.na(a) != is.na(b)) | (!is.na(a) & !is.na(b) & a != b)
}

cd_not_available <- function(x) {
  startsWith(x, "not_available")
}

# Both sides' cell columns `decision_changes` carries.
cd_change_columns <- c(
  "body_label", "capture_state", "http_status", "termination_reason",
  "terminal_redirect_reason",
  "url_decision", "reason", "matcher_status", "matched_line",
  "matched_rule_type", "group_token", "reader_status"
)

cd_change_vocabulary <- c(
  "decision", "reason", "deciding_line", "selected_group"
)

# The decisions level: cells once per (evaluation key, reader, token,
# probe), the documents joined to them, and per (pair, reader pair) the
# cells that differ.
cd_decisions <- function(docs, rows, intake, labels, plan, readers, tokens,
                         probes, url_normalization, readers_table) {
  keys <- cd_cell_keys(docs, intake, labels)
  evidence <- cd_evidence(keys, intake)
  # Whether each document's evidence is incomplete (a cut, or a 2xx whose
  # body was not stored), which the recurrence walk reads.
  ev_status <- evidence$evidence_status[match(keys$key, evidence$source_id)]
  keys$incomplete <- !is.na(ev_status) & ev_status == "incomplete"
  key_table <- data.frame(
    key = keys$key, label = keys$label, state = keys$state, http = keys$http,
    termination = keys$termination, redirect = keys$redirect,
    stringsAsFactors = FALSE
  )
  key_table <- key_table[!is.na(key_table$key) &
                           !duplicated(key_table$key), , drop = FALSE]
  # Each key's documents, as a warning names them.
  ids <- split(docs$document_id, factor(keys$key, levels = key_table$key))
  key_table$documents <- vapply(ids, function(x) {
    paste0("`", x, "`", collapse = ", ")
  }, character(1L), USE.NAMES = FALSE)
  eval_urls <- cd_probe_eval_urls(probes)
  # With no evidence or no probe each batch is empty and typed alike.
  parts <- lapply(readers, cd_reader_cells,
                  evidence = evidence, key_table = key_table,
                  tokens = tokens, probes = probes, eval_urls = eval_urls,
                  url_normalization = url_normalization)
  cells <- do.call(rbind, lapply(parts, `[[`, "cells"))
  rownames(cells) <- NULL
  cell_keys <- unlist(lapply(parts, `[[`, "key"), use.names = FALSE)
  cell_id <- paste(cell_keys, cells$reader, cells$token, cells$probe_id,
                   sep = "\r")
  changes <- cd_decision_changes(
    docs, rows, intake, plan, keys, cells, cell_id, tokens, probes,
    readers_table
  )
  list(
    pair_readers = changes$pair_readers,
    cells = cells,
    document_cells = cd_document_cells(docs, rows, keys, probes),
    decision_changes = changes$decision_changes,
    probes = probes
  )
}

# `pair_readers` and `decision_changes` (spec section 5). A reader pair is
# `not_compared` when a side's document has no cells (it is not `ok`),
# `partial` when a side's reader cannot supply a compared column or a
# compared cell, `compared` otherwise. A cell is compared only when both
# sides can supply it; neither side is ever filled from the other.
cd_decision_changes <- function(docs, rows, intake, plan, keys, cells,
                                cell_id, tokens, probes, readers_table) {
  rp <- plan$reader_pairs
  at <- match(rp$pair_id, plan$pairs$pair_id)
  from_doc <- plan$pairs$from[at]
  to_doc <- plan$pairs$to[at]
  cap <- function(reader, column) {
    readers_table[[column]][match(reader, readers_table$reader)]
  }
  # A reader without a selected group is the only reader-level gap: no
  # reader's `decisions` is not_available where its `selected_group` is
  # not (cd_capabilities()).
  group_na <- function(reader) cd_not_available(cap(reader, "selected_group"))
  # Without a probe nothing was evaluated, so nothing is compared.
  comparable <- !is.na(keys$key[from_doc]) & !is.na(keys$key[to_doc]) &
    nrow(probes) > 0L
  status <- ifelse(comparable, "compared", "not_compared")
  status[comparable & (group_na(rp$from_reader) |
                         group_na(rp$to_reader))] <- "partial"
  n_changes <- ifelse(comparable, 0L, NA_integer_)

  # Every (comparable reader pair, token, probe), vectorized.
  n_tp <- length(tokens) * nrow(probes)
  k <- rep(which(comparable), each = n_tp)
  token <- rep(rep(tokens, each = nrow(probes)), sum(comparable))
  probe_id <- rep(probes$probe_id, length(tokens) * sum(comparable))
  side <- function(doc, reader) {
    match(paste(keys$key[doc[k]], reader[k], token, probe_id, sep = "\r"),
          cell_id)
  }
  f <- side(from_doc, rp$from_reader)
  t <- side(to_doc, rp$to_reader)
  fc <- cells[f, , drop = FALSE]
  tc <- cells[t, , drop = FALSE]
  supplied <- !cd_not_available(fc$reader_status) &
    !cd_not_available(tc$reader_status)
  # A cell a side cannot supply makes its reader pair partial.
  unsupplied <- unique(k[!supplied])
  status[unsupplied[status[unsupplied] == "compared"]] <- "partial"
  groups_known <- !group_na(rp$from_reader[k]) & !group_na(rp$to_reader[k])
  found <- cbind(
    decision = cd_differs(fc$url_decision, tc$url_decision),
    reason = cd_differs(fc$reason, tc$reason) |
      cd_differs(fc$matcher_status, tc$matcher_status),
    deciding_line = cd_differs(fc$matched_line, tc$matched_line),
    selected_group = groups_known &
      cd_differs(fc$group_token, tc$group_token)
  )
  hit <- which(supplied & rowSums(found) > 0L)
  counts <- tabulate(k[hit], nbins = nrow(rp))
  n_changes[comparable] <- counts[comparable]
  pair_readers <- data.frame(
    pair_id = rp$pair_id,
    from_reader = rp$from_reader,
    to_reader = rp$to_reader,
    n_decision_changes = n_changes,
    n_rule_changes = rep(NA_integer_, nrow(rp)),
    status = status,
    stringsAsFactors = FALSE
  )
  kh <- k[hit]
  out <- data.frame(
    pair_id = rp$pair_id[kh],
    from_document_id = docs$document_id[from_doc[kh]],
    to_document_id = docs$document_id[to_doc[kh]],
    from_reader = rp$from_reader[kh],
    to_reader = rp$to_reader[kh],
    token = token[hit],
    probe_id = probe_id[hit],
    stringsAsFactors = FALSE
  )
  out$change <- lapply(hit, function(i) {
    cd_change_vocabulary[found[i, ]]
  })
  out$returning <- cd_decision_returning(
    docs, rows, intake, keys, cells, cell_id, to_doc[kh],
    rp$to_reader[kh], token[hit], probe_id[hit]
  )
  for (col in cd_change_columns) {
    out[[paste0("from_", col)]] <- fc[[col]][hit]
    out[[paste0("to_", col)]] <- tc[[col]][hit]
  }
  list(pair_readers = pair_readers, decision_changes = out)
}

# `returning` of each change row's `to` side: within the `to` document's set
# and scope, in `order`, under its reader, token and probe, the walk
# cd_returning_walk() makes for `body_returning`, over the (decision,
# reason, deciding line) of each version instead of its body label. A
# version of unknown bytes (not `ok`) stays in the walk and is never sure;
# a version that is not `complete` makes a recurrence through it
# "uncertain". A status cell counts as complete (a 3xx, 4xx, 5xx or other
# policy outcome) unless its evidence is incomplete (a 2xx that stored no
# body). NA for a set and scope whose order is missing or
# tied. One walk per distinct (set and scope, reader, token, probe); the
# groups, the combinations and the cell lookups are each built once, so no
# step scans every document or every cell per combination.
cd_decision_returning <- function(docs, rows, intake, keys, cells, cell_id,
                                  doc, reader, token, probe_id) {
  out <- rep(NA_character_, length(doc))
  if (length(doc) == 0L) {
    return(out)
  }
  group <- cd_groups(docs, rows)
  ord <- cd_column(docs, "order", NA_real_)
  walked <- !is.na(keys$key) | intake$status != "ok"
  sure_state <- intake$capture_state
  status_cell <- !is.na(keys$key) & is.na(keys$state)
  sure_state[status_cell] <- "complete"
  sure_state[status_cell & keys$incomplete] <- "incomplete"
  by_group <- split(seq_along(group), group)
  combos <- split(seq_along(doc),
                  paste(group[doc], reader, token, probe_id, sep = "\r"))
  # The ordered, walked members of each combination's set and scope; NULL
  # where the order is missing or tied.
  members <- lapply(combos, function(rows_c) {
    m <- by_group[[as.character(group[doc[[rows_c[[1L]]]]])]]
    if (length(m) > 1L && (anyNA(ord[m]) || anyDuplicated(ord[m]) > 0L)) {
      return(NULL)
    }
    m <- m[order(ord[m])]
    m[walked[m]]
  })
  first <- vapply(combos, `[[`, integer(1L), 1L)
  sizes <- lengths(members)
  lookup <- rep(first, sizes)
  flat <- unlist(members, use.names = FALSE)
  at <- match(paste(keys$key[flat], reader[lookup], token[lookup],
                    probe_id[lookup], sep = "\r"), cell_id)
  # A version without cells (not `ok`) has no triple, so it is never sure.
  triple <- paste(cells$url_decision[at], cells$reason[at],
                  cells$matched_line[at], sep = "\r")
  triple[is.na(keys$key[flat])] <- NA_character_
  triples <- split(triple, rep(seq_along(combos), sizes))
  for (j in which(sizes > 0L)) {
    m <- members[[j]]
    walk <- cd_returning_walk(triples[[as.character(j)]], sure_state[m])
    rows_c <- combos[[j]]
    out[rows_c] <- walk[match(doc[rows_c], m)]
  }
  out
}
