# The parse inventory of one robots.txt body, per reader (ROBO-itlyjgav).
#
# One shape for every reader's groups, rules, non-access lines and parser
# diagnostics, for the document comparator (ROBO-wkxsizby,
# design/document-comparison.md sections 5 and 7) and the validator to share.
# Google's view is filled now, from the same parse the validator reads
# (robotstxtr_validation_parse_(), validation_groups()), with each rule's raw
# value bytes beside the canonical value the matcher uses. Bing and Yandex
# wait on their cores' own inventories: Bing's (BING-wkcgovqr) is vendored
# but not yet bound, and Yandex's (YDX-erlregdy) is not vendored yet; both
# are bound by ROBO-clmquwuo, and until then their rows read
# `not_available: ROBO-clmquwuo`. rfc9309's matcher (ROBO-tcgppljp)
# reports no groups, and no open ticket would add them, so its rows read
# `not_available: reserved`. They are never filled from Google's view, nor
# from the validator's own R readings of Bing and Yandex (bing_line_kinds(),
# yandex_user_agent_lines()), which are approximations, not the cores'.
#
# Nothing here changes an evaluation result: the evaluator's
# `matched_rule_value_raw` stays empty, and the comparator joins its
# `matched_line` to this inventory's `line` instead.

# The capability cell of a reader whose inventory is not in the package yet.
parse_inventory_waiting_v1 <- function() {
  c(
    bing = "not_available: ROBO-clmquwuo",
    yandex = "not_available: ROBO-clmquwuo",
    rfc9309 = "not_available: reserved"
  )
}

# The parse inventory of `body` (a raw vector) under each of `readers`
# (engine_readers_ids_v1() ids). Returns a list of data frames:
# - `readers`: one row per reader: `reader`, `reader_view`,
#   `matcher_backend`, `body_limit_bytes`, `view_status` (`complete`;
#   `window_cut`, the body is over the reader's window and only its complete
#   lines inside the window are read, as the matcher reads them; `refused`,
#   the body is over Claude's refusal limit, so no rule applies and the view
#   is empty; `not_available`), `input_bytes` (the bytes the view reads), one
#   cell per capability (`groups`, `rules`, `other_lines`, `diagnostics`:
#   `available`, `refused` for a refused view, which has no rows, or
#   `not_available: <ticket>`) and `note` (why a view is cut, refused or
#   not available; NA for a complete view).
# `body` is the body the matchers read: for a stored body cut at the fetch
# limit, the caller passes readable_body() (its complete_lines_prefix()).
# This function takes no capture state, so it does not know a body was cut,
# and the refusal claude_size_refused_v1() finds from a ceiling cut's stored
# size is not computed here: Claude's view is refused only when `body`
# itself is over its limit.
# - `lines`: the shared line convention, one row per line of the whole body:
#   `line`, `first_byte`, `last_byte` (counted from 1, the line ending left
#   out; an empty line has `last_byte` one less than `first_byte`). Lines are
#   split as split_validation_lines() and Google's parser split them: LF, CR
#   LF and a lone CR each end a line. A BOM belongs to line 1's bytes. A
#   reader that numbers lines otherwise maps onto these through the bytes.
# - `groups`, `rules`, `other_lines`, `diagnostics`: one row per item per
#   reader view, each with `reader_view` and `status` (`available`, or the
#   reader's `not_available: <ticket>` on the one placeholder row a waiting
#   reader gets in every table, all its other cells NA or NULL).
#   `groups`: `group_id`, `group_agents` (list column: the raw User-agent
#   values of the group in file order, each a raw vector), `group_key` (the
#   group's agent keys as the reader matches them, unique, sorted bytewise and
#   joined by ","; for Google's view each key is the ASCII-lowercased product
#   token, `*` for a global line, a line naming no token adds none), `line`
#   (the first User-agent line) and `lines` (list column: every User-agent,
#   Allow and Disallow line of the group, for the comparator's
#   `selected_group_lines`).
#   `rules`: `group_id`, `group_agents`, `group_key`, `type` (`allow` or
#   `disallow`), `value_raw` (list column: the value's exact bytes as the
#   parser reads them before MaybeEscapePattern), `value_matched` (the
#   canonical value the matcher uses), `line`, `first_byte`, `last_byte`. A
#   rule before the first User-agent line is in no group and not listed, as
#   validation_groups() drops it.
#   `other_lines`: Sitemap and unknown-key lines, Crawl-delay, Clean-param,
#   Host and Content-Signal among them: `type` (`sitemap` or `unknown`),
#   `name_raw` and `value_raw` (list columns, exact bytes), `line`,
#   `first_byte`, `last_byte`.
#   `diagnostics`: the parser's own line facts: `line` and `code`
#   (`line_too_long`, `missing_colon`, `accepted_typo`, `no_directive`, and
#   `rule_outside_group` for a dropped rule).
# Readers whose views are byte-for-byte the same on the body share a
# `reader_view`: google and chatgpt always read Google's 512,000-byte window
# (`google`); claude reads it too, unless the body is over its refusal limit
# (claude_refusal_limit_v1()), where its view is `claude` and empty.
parse_inventory_v1 <- function(body, readers = engine_readers_ids_v1()) {
  if (!is.raw(body)) {
    robots_abort("`body` must be a raw vector.",
                 "robotstxtr_invalid_inventory_body")
  }
  table <- engine_reader_table_v1()
  if (!is.character(readers) || length(readers) == 0L || anyNA(readers) ||
        !all(readers %in% table$reader)) {
    robots_abort(
      paste0("`readers` must hold reader ids: ",
             toString(table$reader), "."),
      "robotstxtr_invalid_reader"
    )
  }
  readers <- unique(readers)
  waiting <- parse_inventory_waiting_v1()
  size <- length(body)
  google_limit <- table$body_limit_bytes[table$reader == "google"]
  refused <- size > claude_refusal_limit_v1()

  view <- readers
  view[readers %in% c("google", "chatgpt")] <- "google"
  view[readers == "claude"] <- if (refused) "claude" else "google"

  google <- if ("google" %in% view) {
    parse_inventory_google_v1(body, google_limit)
  }

  row <- match(readers, table$reader)
  n <- length(readers)
  view_status <- rep("not_available", n)
  input_bytes <- rep(NA_integer_, n)
  capability <- rep("available", n)
  note <- rep(NA_character_, n)
  on_google <- view == "google"
  cut <- size > google_limit
  if (any(on_google)) {
    view_status[on_google] <- if (cut) "window_cut" else "complete"
    input_bytes[on_google] <- google$input_bytes
  }
  note[on_google & cut] <- paste0(
    "The body is over Google's window of ",
    format(google_limit, big.mark = ","),
    " bytes: lines past the window are not read."
  )
  on_claude <- view == "claude"
  view_status[on_claude] <- "refused"
  input_bytes[on_claude] <- 0L
  capability[on_claude] <- "refused"
  note[on_claude] <- paste0(
    "The body is over Claude's refusal limit of ",
    format(claude_refusal_limit_v1(), big.mark = ","),
    " bytes: the whole host is refused, so no rule applies."
  )
  on_wait <- readers %in% names(waiting)
  capability[on_wait] <- waiting[readers[on_wait]]
  note[on_wait] <- paste0(
    "The reader's own inventory is not in the package yet; ",
    "Google's view is not a substitute."
  )

  reader_rows <- data.frame(
    reader = readers,
    reader_view = view,
    matcher_backend = table$matcher_backend[row],
    body_limit_bytes = table$body_limit_bytes[row],
    view_status = view_status,
    input_bytes = input_bytes,
    groups = capability,
    rules = capability,
    other_lines = capability,
    diagnostics = capability,
    note = note,
    stringsAsFactors = FALSE
  )

  placeholders <- readers[on_wait]
  out <- list(
    readers = reader_rows,
    lines = parse_inventory_lines_v1(body)
  )
  for (name in c("groups", "rules", "other_lines", "diagnostics")) {
    out[[name]] <- parse_inventory_table_v1(
      google[[name]], placeholders, waiting[placeholders], name
    )
  }
  out
}

# The shared line convention over `bytes`: one row per line as
# split_validation_lines() splits them, with its byte range.
parse_inventory_lines_v1 <- function(bytes) {
  n <- length(bytes)
  cr <-bytes == as.raw(0x0d)
  lf <- bytes == as.raw(0x0a)
  ending <- which(cr | (lf & !c(FALSE, cr[-n])))
  width <- 1L + (cr[ending] & c(lf[-1L], FALSE)[ending])
  first <- c(1L, ending + width)
  last <- c(ending - 1L, n)
  m <- length(ending) + as.integer(first[[length(first)]] <= n)
  data.frame(line = seq_len(m), first_byte = as.integer(first[seq_len(m)]),
             last_byte = as.integer(last[seq_len(m)]))
}

# Google's view of `body`: the matcher's window (match_google_v1(): over
# `limit` bytes, the complete lines inside the window), parsed once by
# Google's parser as the validator parses it.
parse_inventory_google_v1 <- function(body, limit) {
  window <- body
  if (length(body) > limit) {
    lines <- complete_lines_prefix(body[seq_len(limit + 1L)])
    window <- lines[seq_len(min(length(lines), limit))]
  }
  raw_lines <- split_validation_lines(window)
  parsed <- as.data.frame(robotstxtr_validation_parse_(window),
                          stringsAsFactors = FALSE)
  ranges <- parse_inventory_lines_v1(window)
  missing_colon <- function(line) parsed$missing_colon[match(line, parsed$line)]
  value_bytes <- function(line) {
    lapply(line, function(k) {
      parse_inventory_value_bytes_v1(raw_lines[[k]], k == 1L, missing_colon(k))
    })
  }

  groups <- validation_groups(parsed)
  agents <- groups$agents
  agent_values <- value_bytes(agents$line)
  agent_keys <- ifelse(agents$global, "*", agents$key)
  group_ids <- groups$groups$group
  group_agents <- lapply(group_ids, function(g) agent_values[agents$group == g])
  group_key <- vapply(group_ids, function(g) {
    keys <- unique(agent_keys[agents$group == g & nzchar(agent_keys)])
    paste(sort(keys, method = "radix"), collapse = ",")
  }, character(1L))
  rules <- groups$rules
  # In file order already: a User-agent line after a rule opens a new group.
  group_lines <- lapply(group_ids, function(g) {
    c(agents$line[agents$group == g], rules$line[rules$group == g])
  })
  at <- match(rules$group, group_ids)

  other <- parsed[parsed$type %in% c("sitemap", "unknown"), , drop = FALSE]
  dropped <- parsed$type %in% c("allow", "disallow") &
    !parsed$line %in% rules$line

  list(
    input_bytes = length(window),
    groups = list(
      group_id = as.integer(group_ids),
      group_agents = group_agents,
      group_key = unname(group_key),
      line = as.integer(groups$groups$first_line),
      lines = lapply(group_lines, as.integer)
    ),
    rules = list(
      group_id = as.integer(rules$group),
      group_agents = group_agents[at],
      group_key = unname(group_key[at]),
      type = rules$type,
      value_raw = value_bytes(rules$line),
      value_matched = as.character(rules$value),
      line = rules$line,
      first_byte = ranges$first_byte[rules$line],
      last_byte = ranges$last_byte[rules$line]
    ),
    other_lines = list(
      type = other$type,
      name_raw = lapply(other$line, function(k) {
        parse_inventory_name_bytes_v1(raw_lines[[k]], k == 1L,
                                      missing_colon(k))
      }),
      value_raw = value_bytes(other$line),
      line = as.integer(other$line),
      first_byte = ranges$first_byte[other$line],
      last_byte = ranges$last_byte[other$line]
    ),
    diagnostics = parse_inventory_diagnostics_v1(parsed, dropped)
  )
}

# The parser's own facts about each line, one row per (line, code).
parse_inventory_diagnostics_v1 <- function(parsed, dropped) {
  no_directive <- !parsed$has_directive & !parsed$is_empty &
    !parsed$is_comment
  codes <- list(
    line_too_long = parsed$line_too_long,
    missing_colon = parsed$missing_colon,
    accepted_typo = parsed$is_typo,
    no_directive = no_directive,
    rule_outside_group = dropped
  )
  line <- unlist(lapply(codes, function(hit) parsed$line[hit]),
                 use.names = FALSE)
  code <- rep(names(codes), vapply(codes, sum, integer(1L)))
  keep <- order(line, match(code, names(codes)))
  list(line = as.integer(line[keep]), code = code[keep])
}

# A directive's value bytes as Google's parser reads them before
# MaybeEscapePattern: rule_raw_value() (the line cut at its first NUL, its
# first `#` and the 16,663-byte line buffer, a BOM on line 1 skipped) with
# the blanks the parser strips on both sides removed (StripWhitespaceSlowly(),
# src/robots.cc).
parse_inventory_value_bytes_v1 <- function(line_bytes, first_line,
                                           missing_colon) {
  parse_inventory_strip_v1(
    as.vector(rule_raw_value(line_bytes, first_line, missing_colon))
  )
}

# A directive's key bytes as written, read the way rule_raw_value() reads the
# line: a BOM on line 1 skipped, the line cut at its first NUL, at the
# 16,663-byte line buffer and at its first `#`; the key ends at the first
# `:`, or, without a colon, at the first space or tab after the leading
# blanks; blanks around it are stripped.
parse_inventory_name_bytes_v1 <- function(line_bytes, first_line,
                                          missing_colon) {
  bytes <- line_bytes
  if (first_line) {
    skip <- 0L
    while (skip < min(3L, length(bytes)) &&
             bytes[[skip + 1L]] == validation_bom[[skip + 1L]]) {
      skip <- skip + 1L
    }
    bytes <- validation_raw_slice(bytes, skip + 1L, length(bytes))
  }
  nul <- match(as.raw(0x00), bytes)
  if (!is.na(nul)) {
    bytes <- bytes[seq_len(nul - 1L)]
  }
  bytes <- bytes[seq_len(min(length(bytes), validation_line_bytes))]
  hash <- match(as.raw(0x23), bytes)
  if (!is.na(hash)) {
    bytes <- bytes[seq_len(hash - 1L)]
  }
  bytes <- parse_inventory_strip_v1(bytes)
  stop_at <- if (isTRUE(missing_colon)) {
    which(bytes %in% as.raw(c(0x20, 0x09)))
  } else {
    which(bytes == as.raw(0x3a))
  }
  parse_inventory_strip_v1(bytes[seq_len(stop_at[[1L]] - 1L)])
}

# `bytes` without the leading and trailing ASCII blanks Google's parser
# strips (AsciiIsSpace(): space, tab, LF, VT, FF, CR).
parse_inventory_strip_v1 <- function(bytes) {
  keep <- which(!bytes %in% as.raw(c(0x20, 0x09, 0x0a, 0x0b, 0x0c, 0x0d)))
  if (length(keep) == 0L) {
    return(raw(0L))
  }
  bytes[keep[[1L]]:keep[[length(keep)]]]
}

# The columns of each table, with the empty value a placeholder row takes.
parse_inventory_columns_v1 <- function(name) {
  switch(
    name,
    groups = list(group_id = NA_integer_, group_agents = list(NULL),
                  group_key = NA_character_, line = NA_integer_,
                  lines = list(NULL)),
    rules = list(group_id = NA_integer_, group_agents = list(NULL),
                 group_key = NA_character_, type = NA_character_,
                 value_raw = list(NULL), value_matched = NA_character_,
                 line = NA_integer_, first_byte = NA_integer_,
                 last_byte = NA_integer_),
    other_lines = list(type = NA_character_, name_raw = list(NULL),
                       value_raw = list(NULL), line = NA_integer_,
                       first_byte = NA_integer_, last_byte = NA_integer_),
    diagnostics = list(line = NA_integer_, code = NA_character_)
  )
}

# One table: Google's rows (`google`, a list of columns, or NULL when no
# reader reads Google's view), then one placeholder row per waiting reader.
parse_inventory_table_v1 <- function(google, placeholders, cells, name) {
  empty <- parse_inventory_columns_v1(name)
  n_google <- if (is.null(google)) 0L else length(google[[1L]])
  n_wait <- length(placeholders)
  cols <- list(
    reader_view = c(rep("google", n_google), placeholders),
    status = c(rep("available", n_google), unname(cells))
  )
  for (col in names(empty)) {
    head <- if (n_google > 0L) google[[col]] else empty[[col]][0L]
    cols[[col]] <- c(head, rep(empty[[col]], n_wait))
  }
  structure(cols, class = "data.frame",
            row.names = seq_len(n_google + n_wait))
}
