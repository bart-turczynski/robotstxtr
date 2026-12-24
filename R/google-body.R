# Google body reading (CONTEXT.md): what Google's parser and matcher take from
# a robots.txt body, for the matcher, the parse inventory, agent inspection
# and the validator. How Bing, Yandex and RFC 9309 read a body is not here,
# nor is Claude's decoding: the module reads the bytes it is given.

# The size of Google's window, from the one table of what each reader reads.
# Kept after the first call: a batch asks once per body.
google_body_limit <- local({
  limit <- NULL
  function() {
    if (is.null(limit)) {
      table <- engine_reader_table_v1()
      limit <<- table$body_limit_bytes[table$reader == "google"]
    }
    limit
  }
})

# The bytes of `body` Google's matcher reads. It parses a robots.txt's first
# 500 KiB (512,000 bytes) and ignores the rest. A line the window cuts is not
# the site's rule, so, as for a body cut at `max_bytes` (ROBO-ldpahknv),
# reading stops at the last complete line inside the window. A body over the
# window always gives fewer bytes than it holds.
google_body_window <- function(body) {
  limit <- google_body_limit()
  if (length(body) <= limit) {
    return(body)
  }
  # One byte past the window says whether the line at its edge is complete.
  lines <- complete_lines_prefix(body[seq_len(limit + 1L)])
  lines[seq_len(min(length(lines), limit))]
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
  type <- parsed$type[parsed$type %in% c("user-agent", "allow", "disallow")]
  value <- parsed$value[parsed$type %in% c("user-agent", "allow", "disallow")]
  # A rule line before the first agent line is ignored, as the matcher does.
  agent <- type == "user-agent"
  group <- cumsum(agent & c(TRUE, !agent[-length(agent)]))[agent]
  tokens <- ascii_lower(google_body_agent_tokens(value[agent]))
  global <- tokens == "*"
  named <- !global & nzchar(tokens)
  stacked <- unique(group[named & tokens %in% own])
  list(
    global = any(global & !group %in% stacked),
    tokens = unique(tokens[named]),
    groups = unname(lapply(split(tokens[named], group[named]), unique))
  )
}
