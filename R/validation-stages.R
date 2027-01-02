# The stages of validate_document_bytes(), in the order they add rows: the
# document as the readers read it, the rows about its bytes, the loop over each
# directive, the group and rule checks (R/validation-checks.R) and the rows
# about the whole file. The stages share one log, which keeps the rows in the
# order they were added.

# The rows of one document whose lines are `raw_lines`, as functions:
# - `add()`: adds rows, one per element of `line`; each other column is one
#   value per row or one for all of them. The rows quote their line, where it
#   is one of the document's.
# - `size()`: how many times rows were added, and `amend()`: writes `text`
#   behind the messages added at one of those times.
# - `frame()`: all rows, as validation_diagnostic() makes them.
# The rows are kept as chunks of column vectors, in emission order: one chunk
# per call. The frame is built once, at the end (ROBO-dbvmxcfw), so the cost
# stays linear in the number of rows. Each chunk is bound under its index:
# appending to a list held in the environment would copy the whole list on
# every append.
validation_log <- function(raw_lines) {
  held <- new.env(parent = emptyenv())
  held$n_chunks <- 0L
  add <- function(line, severity, code, directive, message) {
    n <- length(line)
    # rep_len() would silently cut or pad any other length.
    stopifnot(all(lengths(list(severity, code, directive, message)) %in%
                    c(1L, n)))
    raw_text <- rep(NA_character_, n)
    quoted <- !is.na(line) & line <= length(raw_lines)
    raw_text[quoted] <- vapply(raw_lines[line[quoted]],
                               render_validation_line, "", USE.NAMES = FALSE)
    held$n_chunks <- held$n_chunks + 1L
    assign(as.character(held$n_chunks), list(
      line = as.integer(line),
      severity = rep_len(as.character(severity), n),
      code = rep_len(as.character(code), n),
      directive = rep_len(as.character(directive), n),
      raw_text = raw_text,
      message = rep_len(as.character(message), n)
    ), envir = held)
  }
  amend <- function(at, text) {
    chunk <- held[[as.character(at)]]
    chunk$message <- paste0(chunk$message, text)
    assign(as.character(at), chunk, envir = held)
  }
  frame <- function(source_id) {
    if (held$n_chunks == 0L) {
      return(empty_validation_diagnostics())
    }
    chunks <- mget(as.character(seq_len(held$n_chunks)), envir = held)
    column <- function(name) {
      unlist(lapply(chunks, `[[`, name), use.names = FALSE)
    }
    validation_diagnostic(
      source_id, column("line"), column("severity"), column("code"),
      column("directive"), column("raw_text"), column("message")
    )
  }
  list(add = add, size = function() held$n_chunks, amend = amend,
       frame = frame)
}

# --- The document ------------------------------------------------------------

# The document every stage reads: `bytes` (what is validated; a cut body's
# partial last line is dropped) and `stored_bytes`, `raw_lines` (the bytes of
# each line, also those past Google's window), `lines` (where each line is,
# google_body_line_ranges(), and whether Google reads it), `inside` (the
# latter alone), `parsed` (Google's parse), `views` (how each other reader reads
# the file, engine_views()), `groups` (validation_groups()), `hidden` (the
# values holding a second directive key), `has_bom`, `bom_lines` (those with a
# mark out of place, misplaced_bom_lines()), `nul_counts` (by line),
# `bad_utf8` (the lines that are not well-formed UTF-8), `body_truncated`,
# `over_window` (the stored body is longer than Google's window),
# `claude_refuses` (it is longer than Claude's fetcher takes), `marked`, the
# lines around the text marked as Cloudflare's (cloudflare_block(), groups in
# `groups$marked`), `folding`, which rows on it one row stands for
# (cloudflare_folding(); `per_line` as in validate_document_bytes()), `budget`
# and `own`, the crawlers with a reader of their own (own_readers(), within
# `budget`).
validation_document <- function(bytes, stored_bytes, body_truncated,
                                budget = NULL, per_line = TRUE) {
  reading <- google_body_reading(bytes, all = TRUE)
  raw_lines <- google_body_split(bytes, reading$lines)
  views <- engine_views(bytes, reading$groups$rules$line, raw_lines)
  hidden <- directive_in_value_rows(reading$parsed, raw_lines)
  has_bom <- length(bytes) >= 3L && identical(bytes[1:3], utf8_bom)
  groups <- hidden_directive_groups(
    validation_groups(reading, raw_lines, views), hidden, reading$lines$inside
  )
  marked <- cloudflare_block(raw_lines)
  groups$markers <- marked
  groups$marked <- unique(
    groups$agents$group[cloudflare_holds(marked, groups$agents$line)]
  )
  doc <- list(
    bytes = bytes, stored_bytes = stored_bytes, raw_lines = raw_lines,
    lines = reading$lines, inside = reading$lines$inside,
    parsed = reading$parsed, views = views,
    groups = groups, hidden = hidden,
    has_bom = has_bom, bom_lines = misplaced_bom_lines(raw_lines, has_bom),
    nul_counts = vapply(raw_lines, function(line) sum(line == as.raw(0)),
                        integer(1L)),
    # RFC 9309 section 2.3: the file MUST be UTF-8. LF and CR are ASCII, so
    # the document is well-formed exactly when every line is. NUL is a
    # one-byte UTF-8 character (nul_byte reports it), so a line is checked as
    # it is written: each run of bytes between NULs must be well-formed, and a
    # sequence a NUL splits (`\xC3\0\xA9`) is not (ROBO-xuusttbp).
    bad_utf8 = which(!vapply(raw_lines, validation_utf8_line, logical(1L))),
    body_truncated = body_truncated,
    over_window = length(stored_bytes) > google_body_limit(),
    claude_refuses = file_over_size(length(stored_bytes), body_truncated,
                                    claude_refusal_limit_v1()),
    marked = marked, budget = budget
  )
  doc$folding <- cloudflare_folding(doc, per_line)
  doc$own <- own_readers(doc, budget)
  doc
}

# `groups` (validation_groups()) with the User-agent lines whose value holds a
# second directive key (`hidden`, directive_in_value_rows(); ROBO-bkzqgvai)
# marked, for the rows that name a User-agent line's agent: `hidden`,
# `misnamed` (the token Google reads runs into the key, so the rows that name
# crawlers leave the line out) and `crawler` (the token Google reads, for a
# crawler named by such a line). They hold for a line past Google's window
# too, so no other row takes its value for a crawler's name.
hidden_directive_groups <- function(groups, hidden, inside) {
  agents <- groups$agents
  agents$hidden <- agents$line %in% hidden$line
  agents$misnamed <- agents$line %in% hidden$line[hidden$misnamed]
  by_token <- agents$hidden & nzchar(agents$token)
  agents$crawler[by_token] <- agents$token[by_token]
  # A line past the window has no row on its cut, so none points to it.
  agents$noted <- agents$cut & inside[agents$line]
  groups$agents <- agents
  groups
}

# Editing an Allow for an index page can also change access to its directory.
# The same caution applies to a suggested split or a missing leading slash.
index_edit_note <- paste(
  "An Allow for an index page can also apply to its directory.",
  "Check both paths before editing."
)

rule_edit_note <- function(bare, type, value) {
  if (bare) return(bing_bare_note)
  if (type == "allow" && grepl("index.htm", value, fixed = TRUE,
                                useBytes = TRUE)) {
    index_edit_note
  }
}

# --- Bytes and encoding ------------------------------------------------------

# The rows about the bytes of `doc` (validation_document()) and what each
# reader makes of them, whatever the directives say.
report_bytes <- function(doc, log) {
  report_byte_order_marks(doc, log)
  for (line in which(doc$nul_counts > 0L)) {
    log$add(
      line, "error", "nul_byte", NA_character_,
      sprintf("Line contains %d NUL byte(s), which can truncate parsing.",
              doc$nul_counts[[line]])
    )
  }
  report_invalid_utf8(doc, log)
  report_bing_unicode(doc, log)
  # Yandex's lexer knows its own field names, so it reads every line itself.
  for (line in seq_along(doc$raw_lines)) {
    found <- yandex_unicode_rule_diagnostic(doc$raw_lines[[line]], line == 1L,
                                            doc$groups$bing_bare)
    if (!is.null(found)) {
      log$add(line, "warning", "yandex_rule_inert_unicode", found$directive,
              found$message)
    }
  }
  parsed <- doc$parsed
  for (i in which(validation_malformed(parsed))) {
    log$add(
      parsed$line[[i]], "error", "malformed_line", NA_character_,
      "Active line is not a parseable key-value directive."
    )
  }
  for (i in which(parsed$line_too_long)) {
    log$add(
      parsed$line[[i]], "error", "line_too_long", parsed$type[[i]],
      "Line exceeds the parser's 16,663-byte buffer and is truncated."
    )
  }
}

# Which rows of Google's parse `parsed` hold more than a comment, and which of
# those the parser reads no directive from.
validation_active <- function(parsed) {
  !parsed$is_empty & !parsed$is_comment
}

validation_malformed <- function(parsed) {
  validation_active(parsed) & !parsed$has_directive
}

report_byte_order_marks <- function(doc, log) {
  raw_lines <- doc$raw_lines
  groups <- doc$groups
  if (doc$has_bom) {
    size <- length(utf8_bom)
    log$add(
      1L, "warning", "byte_order_mark", NA_character_,
      byte_order_mark_message(
        raw_lines, groups$bing, groups$bing_crawlers,
        length(raw_lines) > 0L &&
          misplaced_bom_offset(raw_lines[[1L]], TRUE) > 0L,
        doc$body_truncated,
        moves = google_body_edit_moves(doc$lines, 1L, -size),
        # A line that a cut left unfinished can end where it comes in.
        unseen = doc$body_truncated &&
          length(doc$stored_bytes) <= google_body_limit() + size,
        caution = groups$bing_bare
      )
    )
  }
  for (line in doc$bom_lines) {
    hidden <- misplaced_bom_hidden(raw_lines[[line]],
                                   line == 1L && doc$has_bom)
    log$add(line, "warning", "misplaced_byte_order_mark", hidden$directive,
            hidden$message)
  }
}

# The parser cuts a line at its first `#` (GetKeyAndValueFrom), and `#` is
# never part of a multi-byte sequence, so bad bytes only after it change no
# rule (ROBO-sniltuap). Google's parser and matcher end a line at its first
# NUL (ROBO-pvqrfvol) and never read bytes after it; the package's Bing and
# Yandex matchers read past the NUL and cut at `#` too (no source says how
# Bing or Yandex read a NUL, ROBO-bejtpxhh). So the code follows the line
# as written, as the package's Bing and Yandex matchers read it, and the
# message says when every bad byte lies after the first NUL, where Google
# reads nothing.
# Its rows go in as one chunk: a file can hold thousands of bad lines.
report_invalid_utf8 <- function(doc, log) {
  lines <- doc$bad_utf8
  if (length(lines) == 0L) {
    return(invisible())
  }
  # Whether the bytes of each line before its first `stop` are well-formed;
  # FALSE where `stop` is not on the line or, with `before`, comes after it.
  good_until <- function(stop, before = NULL) {
    vapply(doc$raw_lines[lines], function(line_bytes) {
      end <- match(stop, line_bytes)
      other <- if (!is.null(before)) match(before, line_bytes) else NA
      !is.na(end) && (is.na(other) || end < other) &&
        validation_utf8_line(validation_raw_slice(line_bytes, 1L, end - 1L))
    }, logical(1L))
  }
  hash <- as.raw(0x23)
  in_comment <- good_until(hash)
  # A `#` before the first NUL is a comment Google reads too, so only a
  # NUL before any `#` makes the message name the engines.
  past_nul <- good_until(as.raw(0x00), before = hash)
  # Indexed by 1 + in_comment + 2 * past_nul.
  utf8_messages <- c(
    "Line bytes are not well-formed UTF-8.",
    paste0("Only a comment holds bytes that are not well-formed UTF-8; ",
           "no rule changes."),
    paste0("Bytes after the line's first NUL are not well-formed ",
           "UTF-8: Google's matcher ends the line at the NUL and never ",
           "reads them; the package's Bing and Yandex matchers read past ",
           "it."),
    paste0("Only bytes after the line's first NUL are not well-formed ",
           "UTF-8, in a comment as the package's Bing and Yandex matchers ",
           "read the line; ",
           "Google's matcher ends the line at the NUL and never reads ",
           "them; no rule changes.")
  )
  messages <- utf8_messages[1L + in_comment + 2L * past_nul]
  # The package's RFC 9309 reader skips a line with such a byte anywhere, so a
  # rule or a name on it is lost there (#241).
  held <- lines %in% doc$parsed$line[doc$parsed$type %in%
                                       c("user-agent", "allow", "disallow")]
  messages[in_comment & held] <- sub(
    "no rule changes.",
    paste("no rule changes for Google, Bing or Yandex. The package's RFC 9309",
          "matcher skips the line."),
    messages[in_comment & held], fixed = TRUE
  )
  # A rule whose value holds the bad bytes says which matchers still match
  # it: only Google's, on the escaped URL.
  rule_messages <- invalid_utf8_rule_messages(
    lines, doc$raw_lines, doc$parsed, doc$groups$rules, doc$groups$bing_bare
  )
  messages[!is.na(rule_messages)] <- rule_messages[!is.na(rule_messages)]
  log$add(
    lines, ifelse(in_comment, "warning", "error"),
    ifelse(in_comment, "invalid_utf8_comment", "invalid_utf8"),
    NA_character_, messages
  )
}

# The bing_rule_inert_unicode and bing_rule_raw_non_ascii rows. Bing has its
# own field grammar and no Google line-buffer or NUL cut. A prefix key, typo
# or missing colon Google accepts is no rule to the package's Bing matcher,
# but for the lines its own crawlers obey, each in its own groups
# (ROBO-tteivedo).
# Both rows cover only a rule Bingbot or AdIdxBot, the two Bing crawlers
# the package records, applies: a line only they obey is one already, an exact
# one when a group either crawler selects holds it. Other Bing tokens
# (msnbot, BingPreview) are not recorded, so a rule only they read, or no
# crawler does (before any User-agent line), gets no row.
# No row says to add the escaped form where the file could pass a reader's size
# limit, or Bing's matcher its limit of rules, with those of all rows added
# (lines_fit_size_limits(), #229; rules_fit_bing_limit(), #285).
report_bing_unicode <- function(doc, log) {
  raw_lines <- doc$raw_lines
  apart <- bing_rule_crawlers(doc$views)
  exact <- which(doc$groups$bing == "rule")
  lines <- c(exact, apart$line)
  whose <- c(vector("list", length(exact)), apart$crawlers)
  # The two crawlers' parses, asked only for a line that has a finding.
  delayedAssign("reads", bing_crawler_reads(doc$views))
  delayedAssign("selected", bing_rule_selection(reads, length(raw_lines)))
  delayedAssign("twins", bing_escaped_twins(reads, length(raw_lines)))
  rows <- list()
  for (k in order(lines)) {
    line <- lines[[k]]
    inert <- bing_unicode_rule_diagnostic(raw_lines[[line]], whose[[k]])
    # Only when no character from the inert set already drops the rule.
    raw <- if (is.null(inert)) bing_raw_rule(raw_lines[[line]])
    if (is.null(inert) && is.null(raw)) {
      next
    }
    readers <- whose[[k]]
    if (is.null(readers)) readers <- bing_rule_readers(selected, line)
    if (length(readers) == 0L) {
      next
    }
    found <- if (is.null(inert)) {
      c(code = "bing_rule_raw_non_ascii",
        bing_raw_rule_diagnostic(raw, whose[[k]], readers,
                                 bing_twin_for_all(twins, readers, line),
                                 doc$views, line, doc$groups$bing_bare))
    } else {
      c(code = "bing_rule_inert_unicode", inert, added = 0)
    }
    rows[[length(rows) + 1L]] <- c(line = line, found)
  }
  added <- vapply(rows, `[[`, 0, "added")
  fits <- lines_fit_size_limits(length(doc$stored_bytes),
                                bytes = added[added > 0]) &&
    rules_fit_bing_limit(doc$views, sum(added > 0))
  for (row in rows) {
    advice <- if (fits || row$added == 0) row$advice
    log$add(row$line, "warning", row$code, row$directive,
            paste(c(row$message, advice), collapse = " "))
  }
}

# --- What the directive loop and the checks both read ------------------------

# Findings about the groups and rules of `doc` that the loop over each
# directive needs before the checks report them, and what else it looks up by
# line or by row of `doc$parsed`. The names are listed where the checks take
# them (run_group_rule_checks()); besides those:
# - `prefix_keys`: by row, the keys Google reads by prefix (ROBO-xdzgtkmm).
# - `prefix_states`, `prefix_effects`: by line, what a Disallow written with
#   such a key does (ROBO-xekipkgh).
# - `rule_escapes`: by line, the lower-case escapes of an Allow or Disallow
#   (ROBO-kormmfyg).
validation_known_findings <- function(doc) {
  parsed <- doc$parsed
  groups <- doc$groups
  views <- doc$views
  n_lines <- max(c(0L, parsed$line))
  rule_escapes <- validation_rule_escapes(doc, n_lines)
  prefix_keys <- validation_prefix_keys(doc)
  is_prefix <- logical(n_lines)
  is_prefix[parsed$line[parsed$type == "disallow" &
                          lengths(prefix_keys) > 0L]] <- TRUE
  # For a line holding a lower-case escape, the first line of its group with
  # the same rule written without one: Google and Bing upper-case the
  # escape, so the line repeats that twin (ROBO-nvzzjubl). A prefix-key line's
  # own row names the line it repeats, so it is no twin.
  escape_twin <- rule_lowercase_escape_twins(
    groups$rules[!is_prefix[groups$rules$line], ], rule_escapes, doc$raw_lines,
    doc$nul_counts
  )
  # The prefix-key state is Google's reading and the query-slash check
  # Claude-User's, so both read the ties by canonical value alone; the rows
  # also need each reader that applies the later rule to apply the earlier.
  limit <- repeat_limit(doc)
  tied_canonical <- tied_disallow_diagnostics(groups, skip = limit$lines)
  prefix_effects <- prefix_rule_effects(
    groups, is_prefix, doc$body_truncated, doc$over_window,
    if (any(is_prefix)) bing_crawler_readings(groups, views), views
  )
  c(
    list(
      hidden = doc$hidden,
      # The User-agent lines Google joins to the open group (ROBO-xepnhfgs):
      # the loop reads them for the near-miss sentence (ROBO-klmjfsvd).
      joined = joined_user_agent_diagnostics(groups, parsed, views),
      rule_escapes = rule_escapes, escape_twin = escape_twin,
      prefix_keys = prefix_keys, prefix_effects = prefix_effects,
      prefix_stated = lengths(prefix_effects) > 0L,
      prefix_states = prefix_rule_states(groups, tied_canonical, n_lines,
                                         limit$lines),
      tied_canonical = tied_canonical, repeat_limit = limit
    ),
    validation_repeats(doc, tied_canonical, escape_twin, is_prefix,
                       limit$lines)
  )
}

validation_rule_escapes <- function(doc, n_lines) {
  parsed <- doc$parsed
  out <- vector("list", n_lines)
  for (i in which(parsed$has_directive &
                    parsed$type %in% c("allow", "disallow"))) {
    line <- parsed$line[[i]]
    out[line] <- list(rule_lowercase_escapes(
      doc$raw_lines[[line]], line == 1L, parsed$missing_colon[[i]]
    ))
  }
  out
}

validation_prefix_keys <- function(doc) {
  parsed <- doc$parsed
  out <- vector("list", nrow(parsed))
  for (i in which(parsed$has_directive & !parsed$is_typo &
                    parsed$type %in% c("allow", "disallow", "user-agent"))) {
    line <- parsed$line[[i]]
    out[i] <- list(validation_prefix_key(
      doc$raw_lines[[line]], line, parsed$type[[i]], parsed$missing_colon[[i]]
    ))
  }
  out
}

# The Disallows an identical Allow ties (`tied`, ROBO-fdhmlvwm) and the rules
# an earlier identical rule repeats (`duplicates`, ROBO-xexjgecr), for their
# rows. No other rule is said to repeat a prefix-key line (`is_prefix`). Such a
# line has a repeat row itself only in a file past Google's window, where its
# own row does not say it. A lower-case-escape twin's own row reports it
# (ROBO-nvzzjubl), so it is left out, as a duplicate and as the earlier line
# one names. The rules on the lines `unread` are not read (repeat_limit()).
validation_repeats <- function(doc, tied, escape_twin, is_prefix, unread) {
  groups <- doc$groups
  views <- doc$views
  twins <- which(!is.na(escape_twin))
  find_duplicates <- function(...) {
    found <- duplicate_rule_diagnostics(
      groups, skip = c(which(!is.na(escape_twin) | is_prefix), unread), ...
    )
    if (doc$over_window && any(is_prefix)) {
      own <- duplicate_rule_diagnostics(groups, skip = c(twins, unread), ...)
      found <- rbind(found, own[is_prefix[own$line], ])
      found <- found[order(found$line), ]
    }
    found
  }
  duplicates <- find_duplicates()
  # The readers' own parses can only drop rows, so a file with none needs
  # no other parse.
  if (length(tied) + nrow(duplicates) > 0L) {
    readings <- rule_readings(doc$bytes, groups, views)
    if (anyNA(readings) || any(readings != 1L)) {
      tied <- tied_disallow_diagnostics(groups, readings, unread)
      duplicates <- find_duplicates(readings = readings)
    }
    tied <- tied[tied_everywhere(groups, views, readings, tied)]
    duplicates <- duplicates[
      repeated_everywhere(groups, views, readings, duplicates, twins),
    ]
  }
  idle_rules_kept(list(tied = tied, duplicates = duplicates), groups, views,
                  which(is_prefix), doc$marked)
}

# The rows `found` of validation_repeats(), each with what it adds where
# deleting the rules they call idle would join two groups (#131). A repeat only
# through a cut is idle for Google alone, so nobody is told to delete it, and
# nobody is told to change a line between the markers `marked`.
idle_rules_kept <- function(found, groups, views, prefix_lines, marked) {
  tied <- vapply(found$tied, `[[`, integer(1L), "line")
  repeats <- which(!found$duplicates$cut_only)
  at <- c(tied, found$duplicates$line[repeats])
  if (length(at) == 0L) {
    return(found)
  }
  note <- idle_rule_keep_note(groups, views, at, prefix_lines)
  in_text <- cloudflare_holds(marked, at)
  allow <- vapply(found$tied, `[[`, integer(1L), "allow_line")
  in_text[seq_along(tied)] <- in_text[seq_along(tied)] |
    cloudflare_holds(marked, allow)
  if (!isTRUE(groups$bing_bare)) {
    note[in_text] <- ""
  }
  found$tied <- Map(function(row, note) {
    row$message <- paste0(row$message, note)
    row
  }, found$tied, note[seq_along(tied)])
  found$duplicates$message[repeats] <- paste0(
    found$duplicates$message[repeats], note[length(tied) + seq_along(repeats)]
  )
  found
}

# --- The loop over each directive --------------------------------------------

# The rows about each directive line, in file order. `known`:
# validation_known_findings(). `robots_url`: the address as requested. Returns
# what the whole-file stage needs of the loop:
# - `unsupported`: how many lines hold a known directive no reader here uses.
# - `sitemap_found`: by row, the finding of a Sitemap value.
# - `named_agents`: how many User-agent lines have a value.
# - `advisory_found`, `advisory_note`: the Unicode advisories found, by code,
#   and the sentence on those the cap left out (summarize_bulk_rows()).
report_directives <- function(doc, known, log, robots_url) {
  parsed <- doc$parsed
  loop <- validation_loop(doc, known, log, robots_url)
  for (i in which(parsed$has_directive)) {
    type <- parsed$type[[i]]
    at <- list(
      i = i, line = parsed$line[[i]], type = type,
      value = parsed$value[[i]],
      action = validation_ascii_action(parsed$action[[i]], type)
    )
    report_accepted_spelling(loop, at)
    report_prefix_key(loop, at)
    switch(
      type,
      unknown = report_other_directive(loop, at),
      "user-agent" = report_agent_line(loop, at),
      allow = , disallow = report_rule_line(loop, at),
      sitemap = report_sitemap_line(loop, at)
    )
  }
  c(list(unsupported = loop$unsupported, sitemap_found = loop$sitemap_found,
         named_agents = loop$named_agents),
    close_unicode_advisories(loop))
}

# What the loop carries from line to line, as an environment its functions
# change, beside `doc`, `known` and `log`:
# - `group_open`, `group_has_rule`: Google's group.
# - for the rule_without_user_agent rows, the first and last empty User-agent
#   line since the last rule or shared named agent (`empty_run`), those to
#   delete to keep the rule in `group_start` (the first four in `empty_cut`,
#   `cut_count` of them up to `cut_last`), and whether the last User-agent or
#   rule line was a rule (`after_rule`). Kept bounded, so that a file of
#   thousands of them takes linear time.
# - `advisory_count`, `advisory_found`, `advisory_chunk`: the Unicode
#   advisories so far, those by code, and where the last row went in.
# - what report_directives() returns.
# and what it looks up, each made once and, as a promise, only when a line
# needs it.
validation_loop <- function(doc, known, log, robots_url) {
  parsed <- doc$parsed
  groups <- doc$groups
  loop <- list2env(list(
    doc = doc, known = known, log = log,
    group_open = FALSE, group_has_rule = FALSE, empty_run = integer(),
    empty_cut = integer(), cut_count = 0L, cut_last = NA_integer_,
    group_start = NA_integer_, after_rule = FALSE, named_agents = 0L,
    unsupported = 0L, advisory_count = 0L,
    advisory_chunk = 0L, advisory_found = integer(),
    orphan_message = orphan_rule_messages(
      doc$bytes, groups, doc$views,
      parsed$line[parsed$type == "user-agent" & !nzchar(parsed$value)]
    ),
    near_cache = new.env(hash = TRUE, parent = emptyenv()),
    # By ASCII key: the directive a key led by a space or invisible character
    # hides (ROBO-jsecjjyo), parsed once per key.
    hidden_key_cache = new.env(hash = TRUE, parent = emptyenv()),
    # The origins of the rules written as full URLs (rule_full_url_site()).
    origin_cache = list2env(list(site = character(), origin = character()),
                            parent = emptyenv()),
    has_global_group = any(groups$groups$global)
  ), parent = emptyenv())
  later <- function(name, value) delayedAssign(name, value, assign.env = loop)
  later("near_neighbors", near_miss_neighbors(
    parsed, groups,
    known$joined$line[known$joined$code ==
                        "user_agent_joined_across_directive"]
  ))
  # By row, whether every reader reads the line as naming a crawler.
  later("shared_agent", parsed$line %in% Reduce(
    intersect, lapply(engine_readers(groups), function(reader) {
      view <- doc$views(reader)
      view$agent_line[view$agent_group > 0L]
    })
  ))
  # By line (lookups, not scans, so the loop stays linear): a rule in a group
  # that names no `*` and at least one crawler, a token Google reads; and a
  # line whose first character is a byte-order mark out of place.
  later("rule_in_named_group", {
    named <- setdiff(groups$agents$group[nzchar(groups$agents$key)],
                     groups$groups$group[groups$groups$global])
    out <- logical(max(c(0L, parsed$line)))
    out[groups$rules$line] <- groups$rules$group %in% named
    out
  })
  later("own_notes", own_group_notes(doc))
  later("yandex_empty", yandex_empty_wins_note(groups$rules))
  later("twin_on_bing", rule_escape_twin_on_bing(
    known$escape_twin, doc$views, c("bing", names(groups$bing_crawlers))
  ))
  later("bom_line", seq_along(doc$raw_lines) %in% doc$bom_lines)
  later("spelling", spelling_readings(doc))
  later("rsl", validation_rsl_rows(doc))
  later("rsl_row", {
    out <- integer(max(c(0L, parsed$line)))
    out[loop$rsl$line] <- seq_along(loop$rsl$line)
    out
  })
  later("sitemap_found", validation_sitemap_findings(parsed, robots_url))
  later("served_origin", destination_origin(robots_url))
  later("crawl_delay", crawl_delay_names(groups, doc$views))
  # Whether the file has room for the lines the rules that list paths ask for.
  later("several_fit", {
    lists <- which(parsed$type %in% c("allow", "disallow") &
                     grepl("[\t\v\f ]", parsed$value, useBytes = TRUE))
    paths <- lapply(parsed$value[lists], rule_several_paths)
    # The lines they take the place of, where Bing counts those.
    gone <- parsed$line[lists[lengths(paths) > 0L]]
    lines_fit_size_limits(length(doc$stored_bytes), bytes = 10 +
                            nchar(as.character(unlist(paths)), "bytes")) &&
      rules_fit_bing_limit(doc$views, sum(lengths(paths)), gone)
  })
  later("ordinary_rule", validation_ordinary_rules(doc))
  loop
}

# By line, whether it holds a rule whose value report_rule_value() and
# report_rule_characters() have nothing to say about, seen in one step for all
# lines (#221). TRUE is a promise, FALSE only means "check it": the line has a
# colon, no NUL and at most 2,000 bytes, far within the line buffer. Its value
# starts with "/" and holds only letters, digits, the characters listed, a "$"
# at its end and upper-case escapes of a character that isn't unreserved, but
# no "." or ".." segment. A comment comes after a space or tab.
validation_ordinary_rules <- function(doc) {
  parsed <- doc$parsed
  out <- logical(length(doc$raw_lines))
  line <- parsed$line[parsed$has_directive & !parsed$missing_colon &
                        parsed$type %in% c("allow", "disallow")]
  line <- line[doc$nul_counts[line] == 0L &
                 lengths(doc$raw_lines[line]) <= 2000L]
  text <- vapply(doc$raw_lines[line], rawToChar, "")
  out[line] <- grepl(
    paste0(
      "^[^:#]*+:[\t ]*+(?!\\S*/[.][.]?[/?$])",
      "/(?:[A-Za-z0-9_~!&'()*+,;=:@/?.-]",
      "|%(?!2[DE]|3[0-9]|[46][1-9A-F]|[57][0-9A]|5F|7E)[0-9A-F]{2})*+",
      "[$]?[\t ]*+(?:(?<=[\t ])#.*)?\\z"
    ),
    text, perl = TRUE, useBytes = TRUE
  )
  out
}

# RSL License lines (ROBO-ahqpndzq): their scope needs every License line
# and the groups, so the rows are built at once and looked up by line.
# A known key's action is its type, never "license".
validation_rsl_rows <- function(doc) {
  parsed <- doc$parsed
  is_license <- which(parsed$has_directive & vapply(
    seq_len(nrow(parsed)), function(i) {
      identical(validation_ascii_action(parsed$action[[i]], "unknown"),
                "license")
    }, logical(1L)
  ))
  rsl_license_rows(
    parsed$line[is_license], parsed$value[is_license],
    lapply(is_license, function(i) {
      line <- parsed$line[[i]]
      google_body_raw(doc$raw_lines[[line]], line == 1L,
                      parsed$missing_colon[[i]])
    }),
    doc$groups
  )
}

# The finding of each non-empty Sitemap value, by row of `parsed`: one URL
# parse for the document, not one per line (ROBO-qjynmmzw). Its host is
# compared with the robots.txt URL as requested, before any redirect
# (ROBO-xhoqzawz); supplied text has none.
validation_sitemap_findings <- function(parsed, robots_url) {
  out <- vector("list", nrow(parsed))
  at <- validation_sitemap_rows(parsed)
  out[at] <- sitemap_value_diagnostics(parsed$value[at], robots_url)
  out
}

validation_sitemap_rows <- function(parsed) {
  which(parsed$has_directive & parsed$type == "sitemap" & nzchar(parsed$value))
}

report_accepted_spelling <- function(loop, at) {
  parsed <- loop$doc$parsed
  missing <- parsed$missing_colon[[at$i]]
  typo <- parsed$is_typo[[at$i]]
  if (!missing && !typo) {
    return(invisible())
  }
  # The validator also reports lines beyond the readers' size limits.
  compare <- !loop$doc$over_window && at$type %in% names(spelling_kinds)
  if (compare) {
    message <- spelling_message(loop$spelling, at$line, at$type)
  }
  if (missing) {
    loop$log$add(
      at$line, "warning", "accepted_missing_colon", at$action,
      if (compare) message else
        "Missing colon was accepted by the Google-compatible parser."
    )
  }
  if (typo) {
    loop$log$add(
      at$line, "warning", "accepted_directive_typo", at$action,
      if (!compare) {
        "Directive spelling is an accepted Google-parser typo variant."
      } else if (missing) {
        "Google's parser also accepts this spelling."
      } else {
        message
      }
    )
  }
}

report_prefix_key <- function(loop, at) {
  known <- loop$known
  prefix_key <- known$prefix_keys[[at$i]]
  if (is.null(prefix_key)) {
    return(invisible())
  }
  # The key as the parser holds it, so a look-alike, space or invisible
  # character in it is named (ROBO-xcmvvlkr). No NUL lies in the key:
  # the parser ends a line at one, after the separator.
  key_note <- lookalike_note(rawToChar(prefix_key$bytes), "key")
  is_disallow <- identical(at$type, "disallow")
  effect <- if (is_disallow) known$prefix_effects[[at$line]]
  if (!is.null(effect)) {
    marked <- cloudflare_holds(loop$doc$marked, effect$allow)
    advise <- !any(marked) && !cloudflare_holds(loop$doc$marked, at$line)
    loop$log$add(
      at$line, effect$severity, effect$code, at$action,
      paste0(
        prefix_rule_effect_message(prefix_key$shown, at$value, effect,
                                   key_note, advise),
        if (any(marked)) {
          sprintf(" Line %d is in text marked as Cloudflare's.", effect$allow)
        }
      )
    )
    return(invisible())
  }
  # What a Disallow-type key's line does on Google now (ROBO-xekipkgh).
  state <- if (is_disallow) {
    prefix_rule_state_sentence(
      at$line, at$i, known$prefix_states, loop$near_neighbors,
      loop$doc$body_truncated, loop$doc$over_window,
      bare = loop$doc$groups$bing_bare
    )
  }
  loop$log$add(
    at$line, "warning", "accepted_directive_prefix", at$action,
    validation_prefix_key_message(prefix_key$shown, at$type, key_note, state,
                                  loop$doc$groups$bing_bare)
  )
}

# A line whose key is none of the four Google reads.
report_other_directive <- function(loop, at) {
  add <- function(severity, code, message) {
    loop$log$add(at$line, severity, code, at$action, message)
  }
  unsupported <- !is.na(at$action) && at$action %in% validation_unsupported
  # A count: a flag set by row here would copy the vector on every line.
  loop$unsupported <- loop$unsupported + unsupported
  if (identical(at$action, "content-signal")) {
    # Cloudflare's own text has one row for all its lines (#281).
    if (!cloudflare_folds(loop$doc$folding$lines, at$line)) {
      add("warning", "content_signal_directive", paste0(
        content_signal_note,
        if (isTRUE(loop$doc$groups$bing_bare)) paste0(" ", bing_bare_note)
      ))
    }
  } else if (identical(at$action, "license")) {
    k <- loop$rsl_row[[at$line]]
    add(loop$rsl$severity[[k]], "rsl_license_directive",
        loop$rsl$message[[k]])
  } else if (unsupported) {
    row <- known_directive_row(at$action, at$value,
                               function() loop$crawl_delay(at$line))
    add(row$severity, "unsupported_directive", row$message)
  } else {
    add("warning", "unknown_directive", unknown_directive_message(loop, at))
  }
}

# A key holding a look-alike (`Dis<U+0430>llow`) names it and the ASCII
# spelling (ROBO-wtixhwlo). A U+FEFF that starts the line is
# misplaced_byte_order_mark's, and is read as written here. A key near
# User-agent, Allow or Disallow names it and what the line does
# (ROBO-klmjfsvd).
unknown_directive_message <- function(loop, at) {
  doc <- loop$doc
  bom_owned <- at$line <= length(doc$raw_lines) && loop$bom_line[[at$line]]
  key_note <- lookalike_note(doc$parsed$action[[at$i]], "key",
                             skip = if (bom_owned) 0xFEFF)
  hidden_note <- if (!is.null(key_note) && key_note$unseen) {
    hidden_key_sentence(loop, at, bom_owned)
  }
  near <- near_miss_key(loop, at)
  near_note <- if (nzchar(near)) {
    near_miss_sentence(near, at$i, doc$parsed, loop$near_neighbors,
                       doc$body_truncated, doc$over_window)
  }
  paste0(
    "Directive is not recognized by this validation profile.",
    if (!is.null(key_note)) paste0(" ", key_note$sentence, "."),
    if (!is.null(near_note)) paste0(" ", near_note),
    if (!is.null(hidden_note)) paste0(" ", hidden_note)
  )
}

# A space or invisible character before the key or before its colon
# (ROBO-jsecjjyo): the directive the line would be without it, and what Google
# then does with it, or NULL for none. On a line that starts with a misplaced
# U+FEFF (`bom_owned`), the key is read past it too, and the sentence names it
# as the byte-order mark its own row reports.
hidden_key_sentence <- function(loop, at, bom_owned) {
  doc <- loop$doc
  found <- validation_hidden_key(doc$parsed$action[[at$i]],
                                 loop$hidden_key_cache,
                                 skip = if (bom_owned) 0xFEFF)
  if (is.null(found)) {
    return(NULL)
  }
  lead <- sprintf(
    "Without %s%s, this is %s %s line; Google does not read it as %s",
    if (found$count == 1L) "it" else "them",
    if (bom_owned) " and the byte-order mark" else "",
    if (identical(found$label, "Allow")) "an" else "a",
    found$label, found$label
  )
  if (identical(found$type, "user-agent")) {
    near_miss_sentence("user-agent", at$i, doc$parsed, loop$near_neighbors,
                       doc$body_truncated, doc$over_window, lead = lead)
  } else if (found$type %in% c("allow", "disallow")) {
    paste0(lead, ", so Google does not apply this rule.")
  } else {
    paste0(lead, ".")
  }
}

# The directive the key of an unknown line is a near miss of
# (validation_near_miss_key()), "" for none.
# Looked up once per folded ASCII key: a file can repeat one
# thousands of times. A non-ASCII key is no near miss, and is kept
# out of the cache, whose names R translates to the native encoding.
# A key not valid UTF-8 folds to "unknown", no near miss either.
# A key over validation_key_cache_bytes is checked uncached, well
# below R's 10,000-byte limit on a name (ROBO-bdtxmqct).
near_miss_key <- function(loop, at) {
  cacheable <- nzchar(at$action) &&
    !any(charToRaw(at$action) > as.raw(0x7f)) &&
    nchar(at$action, "bytes") <= validation_key_cache_bytes
  near <- if (cacheable) loop$near_cache[[at$action]]
  if (is.null(near)) {
    near <- validation_near_miss_key(loop$doc$parsed$action[[at$i]])
    near <- if (is.null(near)) "" else near
    if (cacheable) {
      assign(at$action, near, envir = loop$near_cache)
    }
  }
  near
}

report_agent_line <- function(loop, at) {
  named <- nzchar(at$value)
  if (loop$group_has_rule) {
    loop$group_open <- FALSE
    loop$group_has_rule <- FALSE
    if (!named) {
      # Only this new empty line closes Google's previous group.
      loop$empty_cut <- integer()
      loop$cut_count <- 0L
    }
  }
  if (named) {
    # A name Google accepts (e.g. Useragent: Foo) need not restore a
    # group for every reader. Only a shared name ends the check early.
    if (length(loop$empty_run) > 0L && loop$shared_agent[[at$i]]) {
      loop$empty_run <- integer()
      loop$empty_cut <- integer()
      loop$cut_count <- 0L
    }
    if (!loop$group_open) {
      loop$group_start <- at$line
    }
    loop$group_open <- TRUE
    loop$named_agents <- loop$named_agents + 1L
  } else {
    report_empty_agent(loop, at)
  }
  loop$after_rule <- FALSE
}

report_empty_agent <- function(loop, at) {
  line <- at$line
  first <- if (loop$after_rule) line else c(loop$empty_run, line)[[1L]]
  loop$empty_run <- c(first, line)
  loop$cut_count <- loop$cut_count + 1L
  if (loop$cut_count <= 4L) {
    loop$empty_cut <- c(loop$empty_cut, line)
  }
  loop$cut_last <- line
  loop$log$add(line, "error", "empty_user_agent", at$type,
               "User-agent directive has an empty value.")
}

# An Allow or Disallow line: its place in a group, then its value.
report_rule_line <- function(loop, at) {
  if (loop$group_open) {
    loop$group_has_rule <- TRUE
  }
  # A non-rule line can end Yandex's stack while Google keeps its
  # group open. Check each rule against the readers' own groups.
  if (!loop$group_open || length(loop$empty_run) > 0L) {
    message <- loop$orphan_message(
      at$line, loop$empty_run, loop$empty_cut, loop$cut_count, loop$cut_last,
      loop$group_start, loop$group_open
    )
    if (!is.null(message)) {
      loop$log$add(at$line, "error", "rule_without_user_agent", at$type,
                   message)
    }
  }
  loop$after_rule <- TRUE
  if (loop$ordinary_rule[[at$line]]) {
    return(invisible())
  }
  at$raw <- loop$doc$raw_lines[[at$line]]
  at$has_nul <- loop$doc$nul_counts[[at$line]] > 0L
  if (!nzchar(at$value)) {
    report_empty_rule(loop, at)
  }
  at$note <- rule_edit_note(loop$doc$groups$bing_bare, at$type, at$value)
  report_rule_value(loop, at)
  if (nzchar(at$value)) {
    report_rule_characters(loop, at)
  }
}

report_empty_rule <- function(loop, at) {
  if (identical(at$type, "disallow") && loop$group_open && !at$has_nul) {
    # An empty Disallow is the allow-all idiom (robotstxt.org's original
    # standard; RFC 9309 section 2.2 admits an empty pattern), so it is
    # info, not a warning (ROBO-vyystald). It still ends the User-agent
    # run, so a named group's crawlers leave `*` for it (section 2.2.1), but
    # for one whose own reader gives it other rules (own_group_notes()).
    # A line holding a NUL, and one outside any group, keep
    # empty_rule_value below.
    rules <- loop$doc$groups$rules
    note <- loop$own_notes[[as.character(
      rules$group[match(at$line, rules$line)]
    )]]
    loop$log$add(at$line, "info", "allow_all_disallow", at$type, paste0(
      "An empty Disallow value adds no restriction; the group's other ",
      "rules still apply.",
      loop$yandex_empty,
      if (loop$rule_in_named_group[[at$line]] && !identical(note, "")) {
        paste0(" The crawlers this group names follow it, merged with ",
               "any other group naming them",
               if (loop$has_global_group) ", and not the `User-agent: *` group",
               ".", note)
      }
    ))
    return(invisible())
  }
  # A NUL right after the colon empties the value: the parser and
  # Google's matcher both end the line at its first NUL (ROBO-pvqrfvol),
  # so the path after it is never read. The message says so, quotes no
  # value and names no decision; raw_text keeps the line.
  loop$log$add(
    at$line, "warning", "empty_rule_value", at$type,
    if (at$has_nul && nul_hidden_rule(nul_free_bytes(at$raw), at$type)) {
      paste0("The first NUL ends this line, so the value is empty and ",
             "the directive imposes no restriction; the text after the ",
             "NUL is ignored.")
    } else {
      "Empty Allow or Disallow value is ignored by the matcher."
    }
  )
}

# The rows about a rule's value: where a `#` or a NUL cuts it, its form, a
# stray `%` and its lower-case escapes.
report_rule_value <- function(loop, at) {
  add <- function(code, message, severity = "warning") {
    loop$log$add(at$line, severity, code, at$type, message)
  }
  missing_colon <- loop$doc$parsed$missing_colon[[at$i]]
  # The parser cuts the line at its first `#` (ROBO-gjhpykcj), so
  # `Disallow: /a#b` is the wider rule `/a`. Gated on has_comment: the
  # parser, like Google's matcher, never sees a `#` after a NUL
  # (ROBO-pvqrfvol) or past its line buffer.
  comment_cut <- loop$doc$parsed$has_comment[[at$i]] && nzchar(at$value) &&
    rule_cut_by_comment(at$raw)
  if (comment_cut) {
    add("rule_cut_by_comment", paste0(
      "A '#' with no space or tab before it starts a comment, ",
      "so the rule is cut at the '#'."
    ))
  }
  # A NUL inside the value cuts it the same way, on Google's reading
  # only: the package's Bing and Yandex matchers read the NUL as a byte
  # of the rule (ROBO-xuusttbp), which is said as the package's
  # behavior, as no source says how Bing or Yandex read a NUL
  # (ROBO-bejtpxhh).
  nul_cut <- at$has_nul && rule_cut_by_nul(at$raw)
  if (nul_cut && nzchar(at$value)) {
    add("rule_cut_by_nul", paste0(
      "Google's matcher ends this line at its first NUL, so the ",
      "rule is cut at the NUL; the package's Bing and Yandex ",
      "matchers read the NUL as a byte of the rule. ",
      if (is.null(at$note)) "Remove the NUL." else at$note
    ))
  }
  # A rule value written as a full URL names the path to write
  # (ROBO-jdnluzbb). One read of the value as written serves this and the
  # stray-% check below. A value cut at the line buffer keeps the plain
  # message; one a `#` cut inside the buffer, on a longer line, does not.
  # Where a NUL or a glued `#` cut the value, its own row explains the cut.
  written <- rule_written_value(at$raw, at$line == 1L, missing_colon)
  full_url <- if (!isTRUE(attr(written, "buffer_cut"))) {
    rule_full_url_message(written, loop$served_origin, nul_cut || comment_cut,
                          loop$origin_cache)
  }
  missing_slash <- if (is.null(full_url) && !nul_cut && !comment_cut &&
                         !startsWith(at$value, "/") &&
                         !isTRUE(attr(written, "buffer_cut"))) {
    rule_missing_slash_advice(at$value, written)
  }
  report_value_findings(
    loop, at, directive_value_diagnostics(at$type, at$value, NULL, written),
    full_url, missing_slash
  )
  # A `%` that starts no escape (ROBO-rswdwrnp), after the value's other
  # warnings; the placeholder is read on the value as written.
  percent <- rule_invalid_percent_escape_diagnostic(written, nul_cut)
  if (!is.null(percent)) {
    if (!is.null(at$note)) {
      percent$message <- paste("A percent sign starts no escape.", at$note)
    }
    add(percent$code, paste0(percent$message,
                             index_allow_note_at(loop, at)))
  }
  report_lowercase_escapes(loop, at)
}

# rule_index_allow_note() of the rule `at`.
index_allow_note_at <- function(loop, at) {
  folder <- sub("[^/]*$", "", at$value, useBytes = TRUE)
  rule_index_allow_note(at$type, at$value,
                        index_allow_bing(loop$doc$views, at$line, folder))
}

# The findings of directive_value_diagnostics(). A value finding is a warning
# unless it says otherwise, as the sitemap_cross_site note does
# (ROBO-xhoqzawz). `full_url`: the message for a rule written as a full URL,
# in place of the plain one. `missing_slash`: what the plain one adds
# (rule_missing_slash_advice()). A rule that lists paths, such as `/a/, /b/`,
# has a message of its own (rule_several_paths()).
report_value_findings <- function(loop, at, findings, full_url = NULL,
                                  missing_slash = NULL) {
  for (found in findings) {
    message <- found$message
    if (identical(found$code, "rule_missing_leading_slash")) {
      message <- if (!is.null(at$note)) {
        paste(message, at$note)
      } else if (is.null(full_url)) paste0(message, missing_slash) else full_url
    }
    if (identical(found$code, "rule_inner_whitespace")) {
      several <- rule_several_paths(at$value)
      if (length(several) > 0L) {
        message <- if (!is.null(at$note)) {
          paste("The rule lists several paths.", at$note)
        } else rule_several_paths_message(
          at$type, several, !rule_paths_unclear(at$value), loop$several_fit
        )
      }
    }
    if (found$code %in% rule_index_allow_codes) {
      message <- paste0(message, index_allow_note_at(loop, at))
    }
    severity <- if (is.null(found$severity)) "warning" else found$severity
    loop$log$add(at$line, severity, found$code, at$type, message)
  }
}

# Google upper-cases a rule's escapes but never the URL's, so a
# lower-case one misses the path written (ROBO-kormmfyg). The parser's
# value is already upper-cased, so the check reads the raw line. When
# the group already has the rule in upper case, the line is that rule's
# twin: info naming it, not advice to write it (ROBO-nvzzjubl).
report_lowercase_escapes <- function(loop, at) {
  known <- loop$known
  escapes <- known$rule_escapes[[at$line]]
  if (length(escapes) == 0L) {
    return(invisible())
  }
  twin <- known$escape_twin[[at$line]]
  if (!is.na(twin)) {
    loop$log$add(
      at$line, "info", "rule_lowercase_escape_twin", at$type,
      rule_lowercase_escape_twin_message(escapes, twin,
                                         loop$twin_on_bing[[at$line]])
    )
  } else if (!identical(known$prefix_effects[[at$line]]$code,
                        "accepted_directive_prefix_redundant")) {
    # No advice to rewrite a line whose own row says to delete it.
    loop$log$add(at$line, "warning", "rule_lowercase_escape", at$type,
                 if (is.null(at$note)) rule_lowercase_escape_message(escapes)
                 else paste("The rule has a lower-case escape.", at$note))
  }
}

# Info advisories on the raw value (ROBO-qxcwxtbm), capped per document;
# the last row kept is noted with the count left out. A class character
# that ends the value first gets its own warning (ROBO-uphlyomt), which
# the cap does not count, and the advisory leaves it out.
report_rule_characters <- function(loop, at) {
  raw_value <- google_body_raw(at$raw, at$line == 1L,
                               loop$doc$parsed$missing_colon[[at$i]])
  trailing <- rule_trailing_invisible_diagnostic(raw_value, at$type)
  if (!is.null(trailing)) {
    loop$log$add(at$line, "warning", trailing$code, at$type,
                 paste0(trailing$message,
                        index_allow_note_at(loop, at)))
  }
  for (found in rule_unicode_advisories(raw_value, trailing$from)) {
    loop$advisory_count <- loop$advisory_count + 1L
    loop$advisory_found[found$code] <- sum(loop$advisory_found[found$code], 1L,
                                           na.rm = TRUE)
    if (loop$advisory_count <= validation_unicode_advisory_cap) {
      loop$log$add(at$line, "info", found$code, at$type, found$message)
      loop$advisory_chunk <- loop$log$size()
    }
  }
}

# The end of the last Unicode advisory row, where the cap left some out.
close_unicode_advisories <- function(loop) {
  left_out <- loop$advisory_count - validation_unicode_advisory_cap
  note <- if (left_out > 0L) {
    paste0(
      " Unicode advisories stop at ", validation_unicode_advisory_cap,
      " rows per document; ", left_out, " more were not reported."
    )
  }
  if (!is.null(note)) {
    loop$log$amend(loop$advisory_chunk, note)
  }
  list(advisory_found = loop$advisory_found, advisory_note = note)
}

report_sitemap_line <- function(loop, at) {
  if (nzchar(at$value)) {
    report_value_findings(loop, at, directive_value_diagnostics(
      at$type, at$value, loop$sitemap_found[[at$i]]
    ))
  } else {
    loop$log$add(at$line, "warning", "empty_sitemap_value", at$type,
                 "Sitemap directive has an empty value.")
  }
}

# --- The whole file ----------------------------------------------------------

# The rows about the file as a whole, after those on its lines. `directives`:
# what report_directives() returned. Returns `html`, what
# trim_validation_rows() needs of a page's rows (NULL for a body that is none),
# and `wide`, the UTF-16 or UTF-32 signature (NULL for none).
report_whole_file <- function(doc, directives, log, raw_input, http_status) {
  # A file with no Allow or Disallow line restricts nothing (RFC 9309
  # section 2.2.1), so a missing User-agent is an error only when rules need
  # one (ROBO-vxrzcqpe). An empty or typo'd rule line still counts.
  rule_count <- sum(doc$parsed$type %in% c("allow", "disallow"))
  if (directives$named_agents == 0L && rule_count > 0L) {
    log$add(
      NA_integer_, "error", "missing_user_agent", "user-agent",
      "Document has no non-empty User-agent directive."
    )
  }
  html <- report_body_kind(doc, directives, log, http_status)
  # A UTF-16 or UTF-32 body (ROBO-cvpkzckn) gets one document-level warning,
  # from a byte-order mark or, without one, from the byte pattern of ASCII
  # text in that encoding; the stored bytes are read, so a body cut mid
  # code unit keeps its mark. The signature describes a raw or fetched body;
  # character input is text the caller already decoded, so it is not
  # identified.
  wide <- if (raw_input) {
    validation_encoding_signature(doc$stored_bytes, cut = doc$body_truncated)
  }
  if (!is.null(wide)) {
    log$add(
      NA_integer_, "warning", "utf16_or_utf32_encoding", NA_character_,
      validation_encoding_signature_message(wide)
    )
  }
  report_missing_rules(doc, rule_count, log)
  report_size_limits(doc, log)
  list(html = html, wide = wide)
}

# A body that is HTML, XML or JSON in place of a robots.txt gets one
# document-level warning (ROBO-ccfsanhq, ROBO-mgtngbpm), chosen by
# body_kind_advisory() from the fetch row's sniffer (ROBO-nhuirvrd), read on
# the stored bytes, so a page cut mid-line is still seen, and on the
# validated bytes, so a NUL or invalid UTF-8 in the partial line a cut drops
# does not hide it (ROBO-qquftxcx). Where the validated bytes hold the NUL
# or mostly invalid UTF-8, the flag is "binary", and nul_byte or
# invalid_utf8 reports it instead. An XML or JSON body keeps its per-line
# rows. An HTML body gets a row for each line a reader acts on, since a real
# rule inside it is still enforced, and, unless `per_line`, loses the rows
# of the lines that set no rule for any reader (ROBO-xwldycai,
# trim_validation_rows()). Returns, for an HTML body, the lines a reader acts
# on (`lines`) and the others that hold more than a comment (`other`).
report_body_kind <- function(doc, directives, log, http_status) {
  kind <- body_kind_advisory(body_read_kind(doc$stored_bytes),
                             body_read_kind(doc$bytes))
  if (is.na(kind)) {
    return(NULL)
  }
  if (!identical(kind, "html")) {
    log$add(NA_integer_, "warning", paste0(kind, "_body"), NA_character_,
            body_kind_messages[[kind]])
    return(NULL)
  }
  parsed <- doc$parsed
  sitemap_bad <- vapply(directives$sitemap_found, function(found) {
    any(found$code %in% c("invalid_sitemap_url",
                          "unsupported_sitemap_scheme"))
  }, logical(1L))
  active <- html_active_lines(
    doc$bytes, doc$groups,
    parsed$line[setdiff(validation_sitemap_rows(parsed), which(sitemap_bad))],
    length(doc$stored_bytes), cut = doc$body_truncated,
    http_status = http_status, views = doc$views
  )
  lines <- as.integer(rownames(active))
  other <- setdiff(parsed$line[validation_active(parsed)], lines)
  log$add(NA_integer_, "warning", "html_body", NA_character_,
          html_body_message(length(lines), length(other)))
  if (length(lines) > 0L) {
    log$add(
      lines, "warning", "html_body_active_line",
      apply(active, 1L, function(read) read[!is.na(read)][[1L]]),
      html_active_messages(active)
    )
  }
  list(lines = lines, other = other)
}

# The rules_after_nul_removal row or, in a file with no rules, no_rules. A cut
# body is not called rule-free: its rules may lie past the cut, which the
# body_truncated row says too (cut_skips_sentence()).
report_missing_rules <- function(doc, rule_count, log) {
  hidden <- nul_hidden_rules(doc, rule_count)
  if (hidden > 0L) {
    log$add(
      NA_integer_, "warning", "rules_after_nul_removal", NA_character_,
      sprintf(if (rule_count > 0L) {
        paste0(
          "The NUL bytes hide %d Allow or Disallow rule(s) or move them to ",
          "another group: Google's matcher ends each line at its first NUL",
          if (doc$groups$bing_bare) paste0(". ", bing_bare_note) else
            "; remove the NUL bytes."
        )
      } else {
        paste0(
          "The NUL bytes hide %d Allow or Disallow rule(s): Google's matcher ",
          "ends each line at its first NUL and never reads them; if this is ",
          "a UTF-16 file, re-save it as UTF-8 (RFC 9309 section 2.3)."
        )
      }, hidden)
    )
  } else if (rule_count == 0L && !doc$body_truncated) {
    log$add(
      NA_integer_, "info", "no_rules", NA_character_,
      paste0("Document has no Allow or Disallow rules, so it places no ",
             "restrictions on crawling.")
    )
  }
}

# Whether a file of which `stored` bytes were kept is longer than `limit`: a
# body `cut` at max_bytes has at least one byte more.
file_over_size <- function(stored, cut, limit) {
  stored > limit || (cut && stored >= limit)
}

# The file_over_size_limit row (#134): what Google, Bing, Yandex and Claude's
# fetcher make of a file longer than they take, and what the other rows then
# speak of. A crawler that refuses the file is in none of them.
report_size_limits <- function(doc, log) {
  if (!doc$claude_refuses) {
    return(invisible())
  }
  size <- function(n) formatC(n, format = "d", big.mark = ",")
  unread <- which(!doc$inside)
  log$add(NA_integer_, "warning", "file_over_size_limit", NA_character_, paste0(
    "The file is ", if (doc$body_truncated) "more than ",
    size(length(doc$stored_bytes)), " bytes long.",
    if (length(unread) > 0L) {
      sprintf(paste(
        " Google reads the first %s bytes only, up to line %d. The package's",
        "Bing matcher stops there too: Bing documents no limit, but Bingbot",
        "was observed to stop somewhere from 500,100 to 512,000 bytes. The",
        "rows about groups and rules speak of the lines up to there, for every",
        "crawler; a row on a later line says how that line is written, or what",
        "a matcher that reads it does, not what Google or Bing does with it."
      ), size(google_body_limit()), unread[[1L]] - 1L)
    },
    if (doc$over_window) {
      paste(" Yandex documents that it takes a file over 500 KB as one that",
            "allows everything.")
    },
    sprintf(paste(
      " Claude-User, Anthropic's fetcher, was observed to fetch no page of a",
      "site whose file is over %s bytes, whatever its rules say, so no row",
      "speaks for it."
    ), size(claude_refusal_limit_v1()))
  ))
}

# How many Allow and Disallow rules appear only once the NULs are removed.
# The parser and Google's matcher both end a line at its first NUL
# (ROBO-pvqrfvol), so such rules, as in UTF-16 text, are hidden from both; they
# are reported instead of no_rules (ROBO-igrkabdb), since the file's author
# most likely meant them. Rules read before a cut are real, so a cut body is
# checked too. When the parser reads rules of its own (`rule_count`), the
# NUL-free read counts only the grouped rules it adds: a grouped rule on a
# line the parser does not read as one, or in a group the NUL changes
# (ROBO-ctdkqawi). A rule before the first User-agent is in no group and is
# not counted; nor is a value the NUL only shortens, which keeps its rule and
# group. That read is built line by line, each line NUL-free and ended by LF,
# so its line N is raw line N: a NUL dropped from the whole body would turn
# `\r\0\n` into one CRLF and move every later line up by one.
nul_hidden_rules <- function(doc, rule_count) {
  if (!any(doc$nul_counts > 0L)) {
    return(0L)
  }
  if (rule_count == 0L) {
    parsed <- robotstxtr_validation_parse_(nul_free_bytes(doc$bytes))
    return(sum(parsed$type %in% c("allow", "disallow")))
  }
  text <- unlist(lapply(doc$raw_lines, function(line_bytes) {
    c(nul_free_bytes(line_bytes), as.raw(0x0a))
  }), use.names = FALSE)
  parsed <- as.data.frame(robotstxtr_validation_parse_(text),
                          stringsAsFactors = FALSE)
  parsed <- parsed[parsed$line <= length(doc$raw_lines), , drop = FALSE]
  sum(!validation_rule_keys(parsed) %in% validation_rule_keys(doc$parsed))
}

# --- The result --------------------------------------------------------------

# The default report's rows, of all `rows`: on an HTML body (`html`,
# report_body_kind()) html_body_kept()'s only, the html_body row then saying
# what is left out, and one row for many of a code (summarize_bulk_rows()).
trim_validation_rows <- function(rows, html, directives) {
  if (!is.null(html)) {
    kept <- html_body_kept(rows, html$lines)
    if (!all(kept)) {
      left_out <- sum(!rows$line[!kept] %in% html$other)
      rows$message[rows$code == "html_body"] <-
        html_body_message(length(html$lines), length(html$other), left_out)
    }
    rows <- rows[kept, , drop = FALSE]
    rownames(rows) <- NULL
  }
  summarize_bulk_rows(rows, directives$advisory_found,
                      directives$advisory_note)
}

# What `documents` counts of the lines and bytes of `doc`, as a list of its
# columns. `unsupported`: report_directives()'.
validation_counts <- function(doc, unsupported) {
  parsed <- doc$parsed
  is_unknown <- parsed$has_directive & parsed$type == "unknown"
  of_type <- function(type) sum(parsed$type == type)
  counts <- list(
    byte_size = length(doc$stored_bytes),
    line_count = length(doc$raw_lines),
    active_line_count = sum(validation_active(parsed)),
    recognized_directives = sum(parsed$has_directive & !is_unknown) +
      unsupported,
    unknown_directives = sum(is_unknown) - unsupported,
    malformed_lines = sum(validation_malformed(parsed)),
    user_agent_directives = of_type("user-agent"),
    allow_directives = of_type("allow"),
    disallow_directives = of_type("disallow"),
    sitemap_directives = of_type("sitemap"),
    unsupported_directives = unsupported
  )
  lapply(counts, as.integer)
}

# The encoding columns of `documents`. `encoding` says only whether the bytes
# are valid UTF-8; the signature is the one `wide` holds
# (validation_encoding_signature()) or, on raw input, a UTF-8 byte-order mark,
# read on the stored bytes too, so a cut before the first LF keeps it, while
# has_bom describes the validated lines.
validation_encoding <- function(doc, wide, raw_input) {
  stored <- doc$stored_bytes
  if (is.null(wide)) {
    marked <- raw_input && length(stored) >= 3L &&
      identical(stored[1:3], utf8_bom)
    wide <- if (marked) list(signature = "utf-8-bom", basis = "bom") else
      list(signature = NA_character_, basis = NA_character_)
  }
  list(
    encoding = if (length(doc$bad_utf8) == 0L) "utf-8" else "invalid-utf-8",
    encoding_signature = wide$signature,
    encoding_signature_basis = wide$basis,
    has_bom = doc$has_bom,
    nul_byte_count = as.integer(sum(doc$nul_counts)),
    # The end of a cut body's file was never read.
    final_newline = if (doc$body_truncated) NA else {
      n <- length(doc$bytes)
      n > 0L && doc$bytes[[n]] %in% as.raw(c(0x0a, 0x0d))
    }
  )
}
