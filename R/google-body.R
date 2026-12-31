# Google body reading (CONTEXT.md): what Google's parser and matcher take from
# a robots.txt body, for the matcher, the parse inventory, agent inspection
# and the validator. How Bing, Yandex and RFC 9309 read a body is not here,
# nor is Claude's decoding: the module reads the bytes it is given.

# The size of Google's window, from the one table of what each reader reads.
# Kept after the first call: a batch asks once per body.
google_body_limit <- local({
  kept <- new.env(parent = emptyenv())
  function() {
    if (is.null(kept$limit)) {
      table <- engine_reader_table_v1()
      kept$limit <- table$body_limit_bytes[table$reader == "google"]
    }
    kept$limit
  }
})

# The bytes of `body` Google's matcher reads. It parses a robots.txt's first
# 500 KiB (512,000 bytes) and ignores the rest. A line the window cuts is not
# the site's rule, so, as for a body cut at `max_bytes` (ROBO-ldpahknv),
# reading stops at the last complete line inside the window. A body over the
# window always gives fewer bytes than it holds.
google_body_window <- function(body) {
  complete_lines_window(body, google_body_limit())
}

# The lines of `body`, one row each: `line`, and `first_byte` and `last_byte`
# (counted from 1, the line ending left out; an empty line has `last_byte` one
# less than `first_byte`). LF, CR LF and a lone CR each end a line, as in
# Google's parser, and bytes after the last ending are a line. Every reader's
# rows are mapped onto these.
google_body_line_ranges <- function(body) {
  n <- length(body)
  cr <- body == as.raw(0x0d)
  lf <- body == as.raw(0x0a)
  ending <- which(cr | (lf & !c(FALSE, cr[-n])))
  width <- 1L + (cr[ending] & c(lf[-1L], FALSE)[ending])
  first <- c(1L, ending + width)
  last <- c(ending - 1L, n)
  m <- length(ending) + as.integer(first[[length(first)]] <= n)
  data.frame(line = seq_len(m), first_byte = as.integer(first[seq_len(m)]),
             last_byte = as.integer(last[seq_len(m)]))
}

# The bytes of each line of `body`, by its `ranges`
# (google_body_line_ranges()).
google_body_split <- function(body, ranges = google_body_line_ranges(body)) {
  .mapply(function(first, last) {
    if (first > last) raw() else body[first:last]
  }, list(ranges$first_byte, ranges$last_byte), NULL)
}

# The parser keeps 16,663 bytes of a line: its read buffer holds
# kMaxLineLen - 1 bytes (src/robots.cc, RobotsTxtParser::Parse). A byte-order
# mark on line 1 is skipped before that count.
google_body_line_bytes <- 16663L

# What the parser keeps of a line, `bytes`: the byte-order mark of line 1, or
# the part of one it starts with, skipped (`skip` bytes), then cut at the
# first NUL, at google_body_line_bytes and at the first `#`. `buffer_cut`:
# whether the line buffer ended it, which can split a character.
google_body_kept <- function(line_bytes, first_line) {
  skip <- 0L
  if (first_line) {
    lead <- seq_len(min(3L, length(line_bytes)))
    skip <- as.integer(sum(cumprod(line_bytes[lead] == utf8_bom[lead])))
  }
  bytes <- line_bytes[seq_along(line_bytes) > skip]
  nul <- match(as.raw(0x00), bytes, nomatch = length(bytes) + 1L)
  bytes <- bytes[seq_len(nul - 1L)]
  buffer_cut <- length(bytes) > google_body_line_bytes
  bytes <- bytes[seq_len(min(length(bytes), google_body_line_bytes))]
  hash <- match(as.raw(0x23), bytes)
  if (!is.na(hash)) {
    bytes <- bytes[seq_len(hash - 1L)]
    buffer_cut <- FALSE
  }
  list(bytes = bytes, skip = skip, buffer_cut = buffer_cut)
}

# The raw bytes of a directive line's value, as the parser reads them, before
# it escapes non-ASCII bytes (MaybeEscapePattern, src/robots.cc), from what
# google_body_kept() keeps of the line. The key ends at the first `:`, or,
# when the colon is missing, at the first space or tab after the leading
# blanks. The blanks after the key are kept. The attribute "buffer_cut" is
# TRUE where the line buffer ended the value. With `start`, the value of a
# line holding its colon carries the position in `line_bytes` of its first
# byte as attribute "start", for a message giving a byte column
# (ROBO-bkzqgvai).
google_body_raw <- function(line_bytes, first_line, missing_colon,
                            start = FALSE) {
  kept <- google_body_kept(line_bytes, first_line)
  bytes <- kept$bytes
  if (missing_colon) {
    bytes <- google_body_strip(bytes, trailing = FALSE)
  }
  end <- google_body_key_end(bytes, missing_colon)
  value <- bytes[-seq_len(end)]
  if (kept$buffer_cut) {
    attr(value, "buffer_cut") <- TRUE
  }
  if (start) {
    attr(value, "start") <- kept$skip + end + 1L
  }
  value
}

# The same value with the blanks the parser strips on both sides removed
# (StripWhitespaceSlowly(), src/robots.cc).
google_body_value <- function(line_bytes, first_line, missing_colon) {
  google_body_strip(as.vector(
    google_body_raw(line_bytes, first_line, missing_colon)
  ))
}

# A directive's key bytes as written, blanks around it stripped.
google_body_name <- function(line_bytes, first_line, missing_colon) {
  bytes <- google_body_strip(google_body_kept(line_bytes, first_line)$bytes)
  end <- google_body_key_end(bytes, isTRUE(missing_colon))
  google_body_strip(bytes[seq_len(end - 1L)])
}

# Where the key of `bytes` ends: at its first `:` or, with no colon, at its
# first space or tab.
google_body_key_end <- function(bytes, missing_colon) {
  stops <- as.raw(if (missing_colon) c(0x20, 0x09) else 0x3a)
  which(bytes %in% stops)[[1L]]
}

# `bytes` without the leading and trailing ASCII blanks Google's parser
# strips (AsciiIsSpace(): space, tab, LF, VT, FF, CR).
google_body_strip <- function(bytes, trailing = TRUE) {
  keep <- which(!bytes %in% as.raw(c(0x20, 0x09, 0x0a, 0x0b, 0x0c, 0x0d)))
  if (length(keep) == 0L) {
    return(raw(0L))
  }
  bytes[keep[[1L]]:(if (trailing) keep[[length(keep)]] else length(bytes))]
}

# What Google's matcher reads from each User-agent value, a string or raw
# vector each (src/robots.cc, ExtractUserAgent and the `*` test of
# HandleUserAgent): "*" for a value that is `*` alone or followed by
# whitespace, else the leading run of [A-Za-z_-] as spelled, "" when there
# is none.
google_body_agent_tokens <- function(values) {
  if (is.list(values)) {
    values <- vapply(values, function(bytes) {
      # A string holds no NUL; any other byte outside the token reads alike.
      bytes[bytes == as.raw(0x00)] <- as.raw(0x01)
      rawToChar(bytes)
    }, "")
  }
  global <- grepl("^\\*([ \t\n\v\f\r]|$)", values, perl = TRUE,
                  useBytes = TRUE)
  tokens <- sub("^([A-Za-z_-]*)[\\s\\S]*$", "\\1", values, perl = TRUE,
                useBytes = TRUE)
  tokens[global] <- "*"
  tokens
}

# The User-agent group each directive of `type` belongs to, as the Google
# matcher forms them (src/robots.cc, RobotsMatcher::HandleUserAgent): `type`
# holds only "user-agent", "allow" and "disallow", in file order. A User-agent
# line opens a new group when it is the first one or follows an Allow or
# Disallow; consecutive User-agent lines share a group, and the Sitemap and
# unknown lines left out never close one. 0 for a rule before the first
# User-agent line, which belongs to none.
google_body_group_ids <- function(type) {
  agent <- type == "user-agent"
  cumsum(agent & c(TRUE, !agent[-length(agent)]))
}

# The User-agent groups of a parsed document, `parsed` (from
# robotstxtr_validation_parse_()), as three data frames:
# - `groups`: one row per group, in file order: `group` (integer id),
#   `first_line` (the group's first User-agent line) and `global` (any of
#   its User-agent lines is `*`, alone or followed by whitespace).
# - `agents`: one row per User-agent line: `group`, `line`, `global`,
#   `token` (the ExtractUserAgent run of [A-Za-z_-] as spelled, ASCII; ""
#   for a global line or one led by any other byte), `key`
#   (`ascii_lower(token)`, the merge key) and `cut` (a non-empty, non-global
#   value the token does not spell whole: the matcher reads less than was
#   written, or nothing; ROBO-zvhrayhx).
# - `rules`: one row per Allow or Disallow inside a group (rules before the
#   first User-agent are dropped): `group`, `line`, `type` ("allow" or
#   "disallow"), `value` (canonical, as parsed), `empty` and `key` (type and
#   value with a trailing `*` run removed, `/` for a value of only `*` or
#   `/` then only `*`, NA when `empty`).
google_body_groups <- function(parsed) {
  kept <- parsed[parsed$type %in% c("user-agent", "allow", "disallow"),
                 c("line", "type", "value"), drop = FALSE]
  kept$group <- google_body_group_ids(kept$type)
  kept <- kept[kept$group > 0L, , drop = FALSE]
  is_agent <- kept$type == "user-agent"

  agent_rows <- kept[is_agent, , drop = FALSE]
  reading <- google_body_agent_tokens(agent_rows$value)
  global <- reading == "*"
  token <- ifelse(global, "", reading)
  agents <- data.frame(
    group = as.integer(agent_rows$group),
    line = as.integer(agent_rows$line),
    global = global,
    token = token,
    key = ascii_lower(token),
    cut = !global & nchar(agent_rows$value, "bytes") > nchar(token, "bytes"),
    stringsAsFactors = FALSE
  )

  group_ids <- unique(agents$group)
  groups <- data.frame(
    group = group_ids,
    first_line = agents$line[match(group_ids, agents$group)],
    global = group_ids %in% agents$group[agents$global],
    stringsAsFactors = FALSE
  )

  rule_rows <- kept[!is_agent, , drop = FALSE]
  empty <- !nzchar(rule_rows$value)
  # `/x` and `/x*` match the same paths, and `*`, `**` and `/*` match every
  # path as `/` does; the empty no-op value stays apart (NA). `$` is
  # significant and kept.
  stripped <- sub("\\*+$", "", rule_rows$value, useBytes = TRUE)
  stripped[!nzchar(stripped)] <- "/"
  key <- paste(rule_rows$type, stripped)
  key[empty] <- NA_character_
  rules <- data.frame(
    group = as.integer(rule_rows$group),
    line = as.integer(rule_rows$line),
    type = as.character(rule_rows$type),
    value = as.character(rule_rows$value),
    empty = empty,
    key = key,
    stringsAsFactors = FALSE
  )
  list(groups = groups, agents = agents, rules = rules)
}

# Whether Google reads each line of `ranges` (google_body_line_ranges()): it
# starts and ends inside the window, its line ending left out. These are the
# lines google_body_window() keeps.
google_body_inside <- function(ranges) {
  limit <- google_body_limit()
  ranges$first_byte <= limit & ranges$last_byte <= limit
}

# Whether an edit that makes line `line` of a file `shift` bytes longer
# (negative: shorter) changes which lines are read as Google and as Bing, whose
# window is the same (bing_body_window()); one answer per edit. `lines`: the
# file's, of google_body_reading() with `all`. The lines read are the first
# ones, up to one that does not end inside the window. So where any go out, the
# last of them does, and where any come in, the one after it does: those two
# lines tell.
google_body_edit_moves <- function(lines, line, shift) {
  read <- sum(lines$inside)
  inside <- function(at) {
    google_body_inside(list(
      first_byte = lines$first_byte[[at]] + shift * (line < at),
      last_byte = lines$last_byte[[at]] + shift * (line <= at)
    ))
  }
  out <- if (read > 0L) !inside(read) else FALSE
  out | if (read < nrow(lines)) inside(read + 1L) else FALSE
}

# The Google body reading of `body` (raw), for a caller that needs more than
# the window: a list of
# - `bytes`: the bytes read;
# - `lines`: their lines (google_body_line_ranges()), with `inside`, whether
#   Google reads the line; google_body_split(bytes, lines) gives each line's
#   bytes, which not every caller needs;
# - `parsed`: Google's parse, one row per line;
# - `groups`: google_body_groups() of it.
# By default only the lines Google reads. With `all`, the whole body: the
# validator reports on every line, and says where Google stops.
google_body_reading <- function(body, all = FALSE) {
  bytes <- if (all) body else google_body_window(body)
  lines <- google_body_line_ranges(bytes)
  lines$inside <- google_body_inside(lines)
  parsed <- as.data.frame(robotstxtr_validation_parse_(bytes),
                          stringsAsFactors = FALSE)
  # The parser reports an empty line after a final line ending.
  parsed <- parsed[parsed$line <= nrow(lines), , drop = FALSE]
  list(bytes = bytes, lines = lines, parsed = parsed,
       groups = google_body_groups(parsed))
}

# The `User-agent` lines of a body as the google matcher reads them: its
# 512,000-byte window, each line cut at its first NUL, through Google's own
# parser. `global` is TRUE when a `*` line sits in a group that names none
# of `own` (lowercased tokens): a `*` stacked with one of them opens no `*`
# group of its own, since the matcher files that group's rules under the
# specific agent. `tokens` are the lowercased product tokens the other lines
# name, and `groups` holds the lowercased tokens of each group that names
# one, so a group naming one token and not another can be told apart. The
# values are read as google_body_agent_tokens() reads them, and an Allow or
# Disallow line after a group's agents ends that group's agent list.
google_body_agents_v1 <- function(body, own = character()) {
  parsed <- robotstxtr_validation_parse_(
    nul_line_end_bytes(google_body_window(body))
  )
  kept <- parsed$type %in% c("user-agent", "allow", "disallow")
  type <- parsed$type[kept]
  agent <- type == "user-agent"
  group <- google_body_group_ids(type)[agent]
  tokens <- ascii_lower(google_body_agent_tokens(parsed$value[kept][agent]))
  global <- tokens == "*"
  named <- !global & nzchar(tokens)
  stacked <- unique(group[named & tokens %in% own])
  list(
    global = any(global & !group %in% stacked),
    tokens = unique(tokens[named]),
    groups = unname(lapply(split(tokens[named], group[named]), unique))
  )
}
