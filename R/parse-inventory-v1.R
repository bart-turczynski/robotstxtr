# The parse inventory of one robots.txt body, per reader (ROBO-itlyjgav).
#
# One shape for every reader's groups, rules, non-access lines and parser
# diagnostics, for the document comparator (ROBO-wkxsizby,
# design/document-comparison.md sections 5 and 7) and the validator to share.
# Google's view is filled from the same parse the validator reads
# (robotstxtr_validation_parse_(), validation_groups()), with each rule's raw
# value bytes beside the canonical value the matcher uses. Bing's view is the
# vendored core's own parse inventory (robotstxtbing's Policy::inventory(),
# BING-wkcgovqr; bound by ROBO-clmquwuo through bing_parse_inventory()),
# grouped by Bing's rules, not Google's, as Bingbot reads the body: it obeys
# misspelled field names other tokens do not (ROBO-tteivedo).
# Yandex's view is its vendored core's own parse inventory (robotstxtyandex
# 0.4.0 Policy::parsed(), YDX-erlregdy; bound by ROBO-yvcpayax through
# yandex_parse_inventory()), grouped by Yandex's rules, not Google's.
# rfc9309's matcher (ROBO-tcgppljp)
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
#   is empty; `not_parsed`, Bing's parser refuses the body at a parse limit,
#   so it has no inventory; `not_available`), `input_bytes` (the bytes the
#   view reads: none for a refused or unparsed view), one cell per capability
#   (`groups`, `rules`, `other_lines`, `diagnostics`: `available`, `refused`
#   or `not_parsed` for a view with no rows, or `not_available: <ticket>`)
#   and `note` (why a view is cut, refused, unparsed, decoded or not
#   available, an unparsed one naming the native ParseStatus; NA for a
#   complete view of the served bytes).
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
#   `groups`: `group_id` (from 1, in file order), `group_agents` (list
#   column: the raw User-agent values of the group in file order, each a raw
#   vector, duplicates kept), `group_key` (the group's agent keys as the
#   reader matches them, unique, sorted bytewise and joined by ","; for
#   Google's view each key is the ASCII-lowercased product token, `*` for a
#   global line, a line naming no token adds none; for Bing's, the sibling
#   core's own key, each whole User-agent value with ASCII A-Z folded to a-z
#   and every other byte kept, written with `%`, `,`, every ASCII control
#   and every byte from 0x80 as an upper-case `%XX`, so the column stays
#   UTF-8 and splits at ","; the raw bytes are in `group_agents`), `line`
#   (the first User-agent line) and `lines` (list column: every User-agent,
#   Allow and Disallow line of the group, for the comparator's
#   `selected_group_lines`).
#   `rules`: `group_id`, `group_agents`, `group_key`, `type` (`allow` or
#   `disallow`), `value_raw` (list column: the value's exact bytes as the
#   parser reads them, for Google's before MaybeEscapePattern),
#   `value_matched` (the value the matcher compares: Google's canonical
#   value; for Bing's, `value_raw` as UTF-8 with the two hex digits of each
#   `%HH` upper-cased, its only rewrite, on a match candidate, NA on an
#   empty, inert or orphan rule and where the bytes are not UTF-8 or hold a
#   NUL), `line`, `first_byte`, `last_byte` (the line's), `rule_status`
#   (Bing's InventoryRuleStatus: `matchable`, `empty`, `inert_member`,
#   `missing_leading_slash`; NA for Google's view, whose parser has no such
#   vocabulary), `value_first_byte` and `value_last_byte` (the value's own
#   bytes in the body, from 1, an empty value with last one less than first;
#   NA for Google's view). A rule before the first User-agent line is in no
#   group: Google's view does not list it, as validation_groups() drops it;
#   Bing's lists it, its `group_id`, `group_agents` and `group_key` NA.
#   `other_lines`: the non-access lines: `type` (Google's `sitemap` or
#   `unknown`, Crawl-delay, Clean-param, Host and Content-Signal among the
#   unknown; Bing's `user_agent` for an empty-valued User-agent line, which
#   starts no group, `sitemap`, `crawl_delay` or `unknown`), `name_raw` and
#   `value_raw` (list columns, exact bytes), `line`, `first_byte`,
#   `last_byte`.
#   `diagnostics`: the parser's own line facts: `line` and `code`, each
#   reader's own vocabulary: Google's `line_too_long`, `missing_colon`,
#   `accepted_typo`, `no_directive`, and `rule_outside_group` for a dropped
#   rule; Bing's the core's DiagnosticCode names verbatim.
# Readers whose views are byte-for-byte the same on the body share a
# `reader_view`: google, chatgpt and gemini always read Google's 512,000-byte
# window
# (`google`); claude reads it too, unless the body is over its refusal limit
# (claude_refusal_limit_v1()), where its view is `claude` and empty, or is
# not valid UTF-8, where its view is `claude` and parses the body after its
# replacement decoding (reader_body_v1(), ROBO-gjhhpmaf: each invalid
# sequence as U+FFFD), with each line's byte range the served body's and
# `input_bytes` the decoded bytes read. The refusal counts the served bytes.
# bing's view is `bing`, the whole body, which its core has no window over, in
# Bingbot's reading, the crawler the `bing` reader stands for (its misspelled
# field names include AdIdxBot's).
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

  # Claude-User reads each invalid UTF-8 sequence as U+FFFD (reader_body_v1(),
  # ROBO-gjhhpmaf): on a body that is not valid UTF-8 its view is its own.
  # The refusal counts the served bytes, so it is decided first.
  decoded <- NULL
  if ("claude" %in% readers && !refused) {
    decoded <- reader_body_v1(body, "claude")
    if (identical(decoded, body)) {
      decoded <- NULL
    }
  }

  view <- readers
  view[readers %in% c("google", "chatgpt", "gemini")] <- "google"
  view[readers == "claude"] <- if (refused || !is.null(decoded)) {
    "claude"
  } else {
    "google"
  }

  google <- if ("google" %in% view) {
    parse_inventory_google_v1(body, google_limit)
  }
  bing <- if ("bing" %in% view) parse_inventory_bing_v1(body)
  yandex <- if ("yandex" %in% view) parse_inventory_yandex_v1(body)
  claude <- if (!is.null(decoded)) {
    parse_inventory_decoded_v1(decoded, body, google_limit)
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
  if (refused) {
    view_status[on_claude] <- "refused"
    input_bytes[on_claude] <- 0L
    capability[on_claude] <- "refused"
    note[on_claude] <- paste0(
      "The body is over Claude's refusal limit of ",
      format(claude_refusal_limit_v1(), big.mark = ","),
      " bytes: the whole host is refused, so no rule applies."
    )
  } else if (!is.null(claude)) {
    claude_cut <- length(decoded) > google_limit
    view_status[on_claude] <- if (claude_cut) "window_cut" else "complete"
    input_bytes[on_claude] <- claude$input_bytes
    note[on_claude] <- paste0(
      "The body is not valid UTF-8: Claude-User reads each invalid ",
      "sequence as U+FFFD, so this view parses the decoded bytes; byte ",
      "ranges are the served body's.",
      if (claude_cut) {
        paste0(" The decoded body is over Google's window of ",
               format(google_limit, big.mark = ","),
               " bytes: lines past the window are not read.")
      }
    )
  }
  on_bing <- view == "bing"
  if (any(on_bing)) {
    if (bing$parsed) {
      view_status[on_bing] <- "complete"
      input_bytes[on_bing] <- bing$input_bytes
    } else {
      view_status[on_bing] <- "not_parsed"
      input_bytes[on_bing] <- 0L
      capability[on_bing] <- "not_parsed"
      note[on_bing] <- paste0(
        "Bing's parser refuses the body (", bing$parse_status,
        "), so it has no inventory; Google's view is not a substitute."
      )
    }
  }
  on_yandex <- view == "yandex"
  if (any(on_yandex)) {
    view_status[on_yandex] <- "complete"
    input_bytes[on_yandex] <- yandex$input_bytes
  }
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
  views <- list(google = google)
  if (isTRUE(bing$parsed)) {
    views$bing <- bing
  }
  if (!is.null(yandex)) {
    views$yandex <- yandex
  }
  views$claude <- claude
  out <- list(
    readers = reader_rows,
    lines = parse_inventory_lines_v1(body)
  )
  for (name in c("groups", "rules", "other_lines", "diagnostics")) {
    out[[name]] <- parse_inventory_table_v1(
      lapply(views, `[[`, name), placeholders, waiting[placeholders], name
    )
  }
  out
}

# Bing's view of `body`: the vendored core's own parse inventory
# (Policy::inventory(), parsed once by bing_parse_inventory()), with the
# shared line convention's byte ranges beside each row. `parsed` is FALSE,
# with the native `parse_status`, where the core refuses the body at a parse
# limit, which leaves no inventory. With `tokens`, `selected` holds per token
# the start lines of the groups Policy::EvaluateToken selects (the
# comparator's `selected_group_lines`), and the view is in the tokens' own
# reading (bing_token_reading(); tokens of two readings are an error); with
# none it is Bingbot's.
parse_inventory_bing_v1 <- function(body, tokens = character()) {
  native <- bing_parse_inventory(list(body), tokens)[[1L]]
  if (is.null(native$groups)) {
    return(list(parsed = FALSE, parse_status = native$parse_status))
  }
  ranges <- parse_inventory_lines_v1(body)
  g <- native$groups
  r <- native$rules
  o <- native$other_lines
  grouped <- !is.na(r$group_id)
  group_lines <- lapply(seq_along(g$group_id), function(k) {
    sort(c(g$agent_lines[[k]], r$line[grouped & r$group_id == g$group_id[[k]]]))
  })
  at <- match(r$group_id, g$group_id)
  list(
    parsed = TRUE,
    parse_status = native$parse_status,
    input_bytes = length(body),
    groups = list(
      group_id = g$group_id,
      group_agents = g$group_agents,
      group_key = g$group_key,
      line = g$line,
      lines = group_lines
    ),
    rules = list(
      group_id = r$group_id,
      group_agents = g$group_agents[at],
      group_key = g$group_key[at],
      type = r$type,
      value_raw = r$value_raw,
      value_matched = parse_inventory_bing_matched_v1(
        r$value_raw, r$rule_status, grouped
      ),
      line = r$line,
      first_byte = ranges$first_byte[r$line],
      last_byte = ranges$last_byte[r$line],
      rule_status = r$rule_status,
      value_first_byte = r$value_offset + 1L,
      value_last_byte = r$value_offset + r$value_length
    ),
    other_lines = list(
      type = o$type,
      name_raw = o$name_raw,
      value_raw = o$value_raw,
      line = o$line,
      first_byte = ranges$first_byte[o$line],
      last_byte = ranges$last_byte[o$line]
    ),
    diagnostics = native$diagnostics,
    selected = native$selected
  )
}

# Yandex's view of `body`: the vendored core's own parse inventory
# (Policy::parsed(), robotstxtyandex 0.4.0, ROBO-yvcpayax), parsed once by
# yandex_parse_inventory(), with the shared line convention's byte ranges
# beside each row. With `tokens`, `selected` holds per token the start lines
# of the groups Policy::EvaluateToken selects (the comparator's
# `selected_group_lines`).
parse_inventory_yandex_v1 <- function(body, tokens = character()) {
  native <- yandex_parse_inventory(list(body), tokens)[[1L]]
  ranges <- parse_inventory_lines_v1(body)
  g <- native$groups
  r <- native$rules
  o <- native$other_lines
  group_lines <- lapply(seq_along(g$group_id), function(k) {
    sort(c(g$agent_lines[[k]], r$line[r$group_id == g$group_id[[k]]]))
  })
  at <- match(r$group_id, g$group_id)
  n_rules <- length(r$line)
  list(
    parsed = TRUE,
    input_bytes = length(body),
    groups = list(
      group_id = g$group_id,
      group_agents = g$group_agents,
      group_key = g$group_key,
      line = g$line,
      lines = group_lines
    ),
    rules = list(
      group_id = r$group_id,
      group_agents = g$group_agents[at],
      group_key = g$group_key[at],
      type = r$type,
      value_raw = r$value_raw,
      value_matched = r$value_matched,
      line = r$line,
      first_byte = ranges$first_byte[r$line],
      last_byte = ranges$last_byte[r$line],
      rule_status = rep(NA_character_, n_rules),
      value_first_byte = rep(NA_integer_, n_rules),
      value_last_byte = rep(NA_integer_, n_rules)
    ),
    other_lines = list(
      type = o$type,
      name_raw = o$name_raw,
      value_raw = o$value_raw,
      line = o$line,
      first_byte = ranges$first_byte[o$line],
      last_byte = ranges$last_byte[o$line]
    ),
    diagnostics = native$diagnostics,
    selected = native$selected
  )
}

# The value Bing's matcher compares for each rule (robotstxtbing
# inventory.h): `value_raw` with the two hex digits of each `%HH` upper-cased,
# nothing decoded, as UTF-8 text, on a match candidate (`matchable` or
# `missing_leading_slash`, in a group); NA on any other rule, and where the
# bytes are not valid UTF-8 or hold a NUL, which a character value cannot
# carry.
parse_inventory_bing_matched_v1 <- function(value_raw, rule_status, grouped) {
  out <- rep(NA_character_, length(value_raw))
  candidate <- grouped &
    rule_status %in% c("matchable", "missing_leading_slash")
  hex <- as.raw(c(0x30:0x39, 0x41:0x46, 0x61:0x66))
  lower <- as.raw(0x61:0x66)
  for (k in which(candidate)) {
    v <- value_raw[[k]]
    if (any(v == as.raw(0x00))) {
      next
    }
    for (i in which(v == as.raw(0x25))) {
      pair <- i + 1:2
      if (i + 2L <= length(v) && all(v[pair] %in% hex)) {
        low <- v[pair] %in% lower
        v[pair][low] <- as.raw(as.integer(v[pair][low]) - 0x20L)
      }
    }
    text <- rawToChar(v)
    if (validUTF8(text)) {
      Encoding(text) <- "UTF-8"
      out[[k]] <- text
    }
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

# Claude's view of a body that is not valid UTF-8: Google's view of the
# replacement-decoded bytes `decoded` (reader_body_v1()), its values and
# keys read from them. Decoding neither adds nor removes a line ending, so
# each line keeps its number, and the byte ranges are those of the same
# line in the served `body`, as the shared line convention counts them.
parse_inventory_decoded_v1 <- function(decoded, body, limit) {
  view <- parse_inventory_google_v1(decoded, limit)
  ranges <- parse_inventory_lines_v1(body)
  for (table in c("rules", "other_lines")) {
    line <- view[[table]]$line
    view[[table]]$first_byte <- ranges$first_byte[line]
    view[[table]]$last_byte <- ranges$last_byte[line]
  }
  view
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
                 last_byte = NA_integer_, rule_status = NA_character_,
                 value_first_byte = NA_integer_,
                 value_last_byte = NA_integer_),
    other_lines = list(type = NA_character_, name_raw = list(NULL),
                       value_raw = list(NULL), line = NA_integer_,
                       first_byte = NA_integer_, last_byte = NA_integer_),
    diagnostics = list(line = NA_integer_, code = NA_character_)
  )
}

# One table: each view's rows (`views`, a list named by reader view of lists
# of columns, an element NULL when no reader reads that view), in `views`
# order, then one placeholder row per waiting reader. A column a view does
# not report (Google's `rule_status` and value ranges) is NA on its rows.
parse_inventory_table_v1 <- function(views, placeholders, cells, name) {
  empty <- parse_inventory_columns_v1(name)
  views <- views[!vapply(views, is.null, logical(1L))]
  n_view <- vapply(views, function(v) length(v[[1L]]), integer(1L))
  n_wait <- length(placeholders)
  cols <- list(
    reader_view = c(rep(names(views), n_view), placeholders),
    status = c(rep("available", sum(n_view)), unname(cells))
  )
  for (col in names(empty)) {
    parts <- lapply(seq_along(views), function(k) {
      if (is.null(views[[k]][[col]])) {
        rep(empty[[col]], n_view[[k]])
      } else {
        views[[k]][[col]]
      }
    })
    cols[[col]] <- do.call(c, c(list(empty[[col]][0L]), parts,
                                list(rep(empty[[col]], n_wait))))
  }
  structure(cols, class = "data.frame",
            row.names = seq_len(sum(n_view) + n_wait))
}
