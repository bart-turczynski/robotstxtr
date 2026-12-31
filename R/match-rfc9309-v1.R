# The RFC 9309 matcher and its decision basis (ROBO-tcgppljp).
#
# design/rfc9309-matcher.md is the specification; section numbers below are
# its own. The matcher answers one question: given a robots.txt body, a URL
# and a product token, does RFC 9309 allow or disallow the URL? It decides
# under one reading `p` (section 4, each point's `p`), and computes
# `rfc9309_basis` (section 2.1) by evaluating the row under the other
# permitted readings of the variant points whose triggers fire (section 2.4).
#
# Every reading reruns the whole chain from the body bytes up (2.2). The
# evaluation below keeps a cache per body, shared by that body's rows, for
# the stages that read the body and the token alone. Entries are keyed by the
# exact readings each stage depends on (the line stage by `encoding`, `bom`,
# `nul` and `final_line`, and so on) and by the token where a stage reads it,
# so a stage is computed once per distinct input and never reused for an input
# that differs in anything that stage reads.
#
# The stages that read the target take all targets of one body and token at
# once (#202): a "batch" holds those rows, and a "group" the rows of a batch
# that have been evaluated under the same readings so far. The closure of 2.4
# splits a group when its rows fire different points. So a row's readings, their
# order and its work are what they are when it is evaluated alone.
#
# One point is pending live probes (ROBO-yzkpvkfg) and lives in one helper, so
# that an amendment is a one-function change: rfc9309_figure6_form_v1() (a raw
# `*` or `$` in the target compares as `%2A` or `%24`, Figure 6).

# --- The register (section 4) -----------------------------------------------

# One row per variant point, in register order: its id, clause, keyword, the
# readings in C, the readings in R and the reader's choice `p`. Published as
# engine_backend_capability_v1()$rfc9309$variant_points.
rfc9309_variant_points_v1 <- function() {
  if (is.null(rfc9309_cache_v1$points)) {
    rfc9309_cache_v1$points <- rfc9309_build_variant_points_v1()
  }
  rfc9309_cache_v1$points
}

# Built once per session: the basis reads it on every evaluation.
rfc9309_cache_v1 <- new.env(parent = emptyenv())

rfc9309_build_variant_points_v1 <- function() {
  row <- function(id, clause, keyword, readings, in_r, p) {
    list(id = id, clause = clause, keyword = keyword, readings = readings,
         in_r = in_r, p = p)
  }
  points <- list(
    row("encoding", "RFC 9309 sections 2.2.2 and 2.3", "MAY",
        c("skip", "transcode", "keep", "drop"),
        c("skip", "transcode", "keep", "drop"), "skip"),
    row("bom", "RFC 3629 section 6, through RFC 9309 section 2.3",
        "SHOULD and MAY", c("ignore", "keep"), c("ignore", "keep"), "ignore"),
    row("nul", "RFC 9309 section 2.2 ABNF; section 2.3.1.5", "silent",
        c("malformed", "truncate", "strip"),
        c("malformed", "truncate", "strip"), "malformed"),
    row("final_line", "RFC 9309 section 2.2 ABNF EOL; section 2.1", "silent",
        c("read", "drop"), c("read", "drop"), "read"),
    row("pattern_ws", "RFC 9309 section 2.2 ABNF path-pattern", "silent",
        c("skip", "cut", "keep"), c("skip", "cut", "keep"), "skip"),
    row("del_octet", "RFC 9309 section 2.2 ABNF UTF8-1-noctl",
        "textual conflict", c("octet", "control"), c("octet", "control"),
        "octet"),
    row("misspelling", "RFC 9309 section 2.2.4", "MAY",
        c("none", "one_edit"), c("none", "one_edit"), "none"),
    row("ua_value", "RFC 9309 section 2.2 ABNF product-token; section 2.2.1",
        "silent", c("skip", "prefix", "opaque"),
        c("skip", "prefix", "opaque"), "skip"),
    row("refused_rule", "RFC 9309 section 2.1; section 2.2 ABNF group",
        "silent", c("ends_agents", "ignored"), c("ends_agents", "ignored"),
        "ends_agents"),
    row("pre_group_rule", "RFC 9309 section 2.2.2", "SHOULD",
        c("ignore", "global"), "ignore", "ignore"),
    row("wildcard_groups", "RFC 9309 section 2.2.1", "silent",
        c("merge", "first", "last"), c("merge", "first", "last"), "merge"),
    row("parse_limit", "RFC 9309 section 2.5", "SHOULD and MUST",
        c("limit_512000_drop_cut_line", "limit_k_drop_or_keep_cut_line",
          "none"),
        c("limit_512000_drop_cut_line", "limit_k_drop_or_keep_cut_line"),
        "limit_512000_drop_cut_line"),
    row("slashless_star", "RFC 9309 section 2.2 ABNF; section 5.1",
        "textual conflict", c("accept", "grammar"), c("accept", "grammar"),
        "accept"),
    row("slashless_other", "RFC 9309 section 2.2 ABNF path-pattern", "silent",
        c("skip", "prefix_slash"), c("skip", "prefix_slash"), "skip"),
    row("inner_dollar", "RFC 9309 section 2.2.3, Figure 5", "silent",
        c("assert", "literal", "skip"), c("assert", "literal", "skip"),
        "assert"),
    row("empty_pattern", "RFC 9309 section 2.2 ABNF empty-pattern; 2.2.2",
        "silent", c("none", "all"), c("none", "all"), "none"),
    row("rule_decoding", "RFC 9309 section 2.2.2, Figure 4", "silent",
        c("decode", "as_written"), c("decode", "as_written"), "decode"),
    row("reserved_class", "RFC 9309 section 2.2.2, Figure 4; RFC 3986 2.2",
        "textual conflict",
        c("as_written", "figure4_data", "figure4_delimiter"),
        c("as_written", "figure4_data", "figure4_delimiter"), "as_written"),
    row("other_ascii", "RFC 9309 section 2.2.2", "silent",
        c("equal", "distinct"), c("equal", "distinct"), "equal"),
    row("lone_percent", "RFC 9309 section 2.2.2; RFC 3986 2.4", "silent",
        c("as_written", "escaped"), c("as_written", "escaped"),
        "as_written"),
    row("star_unit", "RFC 9309 section 2.2.3, Figure 5", "silent",
        c("octet", "unit"), c("octet", "unit"), "octet"),
    row("path_case", "RFC 9309 section 2.2.2", "SHOULD",
        c("sensitive", "insensitive"), "sensitive", "sensitive"),
    row("specificity", "RFC 9309 section 2.2.2", "silent",
        c("canonical_literal", "canonical_all", "represented", "as_written",
          "matched"),
        c("canonical_literal", "canonical_all", "represented", "as_written",
          "matched"), "canonical_literal"),
    row("tie", "RFC 9309 section 2.2.2", "SHOULD",
        c("allow_all", "allow_identical", "allow_same_set", "disallow_all"),
        c("allow_all", "allow_identical", "allow_same_set"), "allow_all"),
    row("robots_txt_query", "RFC 9309 section 2.2.2", "silent",
        c("exact", "any_query"), c("exact", "any_query"), "exact")
  )
  names(points) <- vapply(points, `[[`, character(1L), "id")
  points
}

# The register as the published table: one row per point, the readings
# joined by "; ".
rfc9309_variant_points_table_v1 <- function() {
  points <- rfc9309_variant_points_v1()
  field <- function(name) {
    vapply(points, function(x) paste(x[[name]], collapse = "; "),
           character(1L), USE.NAMES = FALSE)
  }
  data.frame(
    id = field("id"), clause = field("clause"), keyword = field("keyword"),
    readings = field("readings"), readings_in_r = field("in_r"),
    p = field("p"), stringsAsFactors = FALSE
  )
}

# The points the basis enumerates: every point but `parse_limit`, which is
# computed conservatively (4.3): a body past the limit is `choice`.
rfc9309_enumerated_points_v1 <- function() {
  if (is.null(rfc9309_cache_v1$enumerated)) {
    rfc9309_cache_v1$enumerated <-
      setdiff(names(rfc9309_variant_points_v1()), "parse_limit")
  }
  rfc9309_cache_v1$enumerated
}

# The reading `p`: one value per enumerated point.
rfc9309_reading_p_v1 <- function() {
  if (is.null(rfc9309_cache_v1$p)) {
    points <- rfc9309_variant_points_v1()[rfc9309_enumerated_points_v1()]
    rfc9309_cache_v1$p <- vapply(points, `[[`, character(1L), "p")
  }
  rfc9309_cache_v1$p
}

# The matcher revision engine_matcher_registry_v1() publishes. It names the
# matcher and the reading model, and moves whenever a point, a reading or
# `p` changes, since each such change moves basis values (section 7). The two
# limits of the closure are not part of the model: a row they stop says so.
rfc9309_matcher_revision_v1 <- function() {
  "robotstxtr-rfc9309-matcher-v1;register=2026-12-26.1"
}

# The parse limit under `p` (4.3): 500 KiB, the smallest the MUST allows.
rfc9309_parse_limit_v1 <- function() {
  512000L
}

# --- Bytes and octet classes -------------------------------------------------

rfc9309_unreserved_v1 <- function() {
  c(utf8ToInt("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"),
    utf8ToInt("-._~"))
}

rfc9309_reserved_v1 <- function() {
  utf8ToInt(":/?#[]@!$&'()*+,;=")
}

rfc9309_is_hex_v1 <- function(v) {
  (v >= 0x30L & v <= 0x39L) | (v >= 0x41L & v <= 0x46L) |
    (v >= 0x61L & v <= 0x66L)
}

rfc9309_hex_value_v1 <- function(v) {
  out <- v - 0x57L
  out[v <= 0x46L] <- v[v <= 0x46L] - 0x37L
  out[v <= 0x39L] <- v[v <= 0x39L] - 0x30L
  out
}

rfc9309_pct_v1 <- function(v) {
  sprintf("%%%02X", v)
}

# The class of each octet value: "unreserved", "reserved", "nonascii" or
# "other" (3.2, step 3). Vectorized, through a table of the 256 octets built
# once per session.
rfc9309_octet_class_v1 <- function(v) {
  if (is.null(rfc9309_cache_v1$classes)) {
    classes <- rep("other", 256L)
    classes[rfc9309_reserved_v1() + 1L] <- "reserved"
    classes[rfc9309_unreserved_v1() + 1L] <- "unreserved"
    classes[0x81:0x100] <- "nonascii"
    rfc9309_cache_v1$classes <- classes
  }
  rfc9309_cache_v1$classes[v + 1L]
}

# Pending ROBO-yzkpvkfg (Figure 6, 3.2): a raw `*` or `$` in the target,
# and a `$` a rule holds as data (`inner_dollar = literal`), compare as
# `%2A` or `%24` under every reading in C. Returns NULL for any other octet.
rfc9309_figure6_form_v1 <- function(v) {
  if (v == 0x2AL) {
    return("%2A")
  }
  if (v == 0x24L) {
    return("%24")
  }
  NULL
}

# Units of a byte string: a `%HH` escape (kind "esc"), a `%` with no two hex
# digits after it (kind "lone"), or any other octet (kind "raw"). Returns
# parallel integer vectors `kind` (1 raw, 2 esc, 3 lone) and `value`, and
# `width`, the octets each unit spans in the input.
rfc9309_units_v1 <- function(bytes) {
  v <- as.integer(bytes)
  n <- length(v)
  kind <- rep(1L, n)
  value <- v
  width <- rep(1L, n)
  pct <- which(v == 0x25L)
  if (length(pct) == 0L) {
    return(list(kind = kind, value = value, width = width))
  }
  esc <- pct[pct + 2L <= n]
  esc <- esc[rfc9309_is_hex_v1(v[esc + 1L]) & rfc9309_is_hex_v1(v[esc + 2L])]
  kind[pct] <- 3L
  kind[esc] <- 2L
  value[esc] <- 16L * rfc9309_hex_value_v1(v[esc + 1L]) +
    rfc9309_hex_value_v1(v[esc + 2L])
  width[esc] <- 3L
  # An escape's two digits belong to its `%`. A digit is never a `%`, so no
  # two escapes overlap.
  starts <- rep(TRUE, n)
  starts[c(esc + 1L, esc + 2L)] <- FALSE
  list(kind = kind[starts], value = value[starts], width = width[starts])
}

# The octets of `b` that are not part of a well-formed UTF-8 sequence
# (RFC 3629 section 4), as a logical vector.
rfc9309_utf8_invalid_v1 <- function(b) {
  v <- as.integer(b)
  bad <- v >= 0x80L
  if (any(bad)) {
    sequences <- utf8_sequences_v1(v)
    whole <- sequences$taken == sequences$need
    bad[sequence(sequences$need[whole] + 1L,
                 from = sequences$at[whole])] <- FALSE
  }
  bad
}

# --- The request target (3.2, step 1) ----------------------------------------

# The path and query of `url` as bytes, split as every other part of the
# package splits a URL (url_target_parts_v1()): the path from the first `/`
# after the authority, or the first `/` before the query with no authority; an
# empty path read as `/`; the fragment dropped.
rfc9309_request_target_v1 <- function(url) {
  parts <- url_target_parts_v1(charToRaw(url_native_as_utf8_v1(url)))
  path <- if (length(parts$path) == 0L) as.raw(0x2F) else parts$path
  c(path, parts$query)
}

# The request targets of several URLs, each marked "bytes". A URL with a scheme
# and an authority, which RFC 3986 lets one expression tell apart, needs no pass
# of its own.
rfc9309_request_targets_v1 <- function(urls) {
  bytes <- url_native_as_utf8_v1(urls)
  # As charToRaw() reads it.
  bytes[is.na(bytes)] <- "NA"
  Encoding(bytes) <- "bytes"
  cut <- function(pattern, x) sub(pattern, "", x, perl = TRUE, useBytes = TRUE)
  whole <- grepl("^[^:/?#]++://", bytes, perl = TRUE, useBytes = TRUE)
  target <- cut("(?s)#.*+", cut("^[^:/?#]++://[^/?#]*+", bytes[whole]))
  bare <- !grepl("^/", target, useBytes = TRUE)
  target[bare] <- paste0("/", target[bare])
  out <- character(length(bytes))
  out[whole] <- target
  out[!whole] <- vapply(urls[!whole], function(url) {
    rawToChar(rfc9309_request_target_v1(url))
  }, character(1L))
  Encoding(out) <- "bytes"
  out
}

# --- Stage 1: the body to lines ----------------------------------------------

# The body read under `p`'s limit (4.3): a line is read when its line end
# lies within the first 512,000 bytes, or the body ends within them.
rfc9309_window_v1 <- function(body) {
  limit <- rfc9309_parse_limit_v1()
  if (length(body) <= limit) {
    return(body)
  }
  complete_lines_prefix(body[seq_len(limit)])
}

rfc9309_utf8_encode_v1 <- function(cp) {
  out <- vector("list", length(cp))
  for (k in seq_along(cp)) {
    out[[k]] <- charToRaw(intToUtf8(cp[[k]]))
  }
  unlist(out, use.names = FALSE)
}

# `transcode` (4.2): detect a legacy encoding and convert to UTF-8 first. A
# UTF-32 or UTF-16 byte-order mark, or NULs between ASCII letters, names a
# wide encoding and the mark is consumed; otherwise each stray high octet is
# read as Latin-1.
rfc9309_transcode_v1 <- function(b) {
  v <- as.integer(b)
  wide <- rfc9309_wide_encoding_v1(v)
  if (is.null(wide)) {
    return(rfc9309_read_strays_as_latin1_v1(b, v))
  }
  payload <- b[seq_along(b) > wide$skip]
  converted <- iconv(list(payload), wide$from, "UTF-8", toRaw = TRUE)[[1L]]
  if (is.null(converted)) b else converted
}

# The wide encoding a body names: `from`, for iconv(), and `skip`, the octets
# of its byte-order mark. NULL when it names none. The UTF-32LE mark starts
# with the UTF-16LE one, so UTF-32 is asked first.
rfc9309_wide_encoding_v1 <- function(v) {
  marks <- list(
    `UTF-32BE` = c(0x00L, 0x00L, 0xFEL, 0xFFL),
    `UTF-32LE` = c(0xFFL, 0xFEL, 0x00L, 0x00L),
    `UTF-16BE` = c(0xFEL, 0xFFL),
    `UTF-16LE` = c(0xFFL, 0xFEL)
  )
  for (from in names(marks)) {
    if (rfc9309_starts_with_v1(v, marks[[from]])) {
      return(list(from = from, skip = length(marks[[from]])))
    }
  }
  if (!rfc9309_nul_by_letter_v1(v)) {
    return(NULL)
  }
  little <- v[[1L]] != 0L && v[[2L]] == 0L
  list(from = if (little) "UTF-16LE" else "UTF-16BE", skip = 0L)
}

rfc9309_starts_with_v1 <- function(v, mark) {
  length(v) >= length(mark) && identical(v[seq_along(mark)], mark)
}

# A body with each octet outside a UTF-8 sequence read as Latin-1.
rfc9309_read_strays_as_latin1_v1 <- function(b, v) {
  bad <- rfc9309_utf8_invalid_v1(b)
  if (!any(bad)) {
    return(b)
  }
  pieces <- as.list(b)
  for (k in which(bad)) {
    pieces[[k]] <- rfc9309_utf8_encode_v1(v[[k]])
  }
  unlist(lapply(pieces, as.raw), use.names = FALSE)
}

rfc9309_ascii_letter_v1 <- function(v) {
  (v >= 0x41L & v <= 0x5AL) | (v >= 0x61L & v <= 0x7AL)
}

# A NUL next to an ASCII letter (the `encoding` trigger's wide-encoding
# sign).
rfc9309_nul_by_letter_v1 <- function(v) {
  n <- length(v)
  if (n < 2L) {
    return(FALSE)
  }
  nul <- v == 0L
  letter <- rfc9309_ascii_letter_v1(v)
  any(nul[-1L] & letter[-n]) || any(nul[-n] & letter[-1L])
}

# Split bytes into lines at CR, LF and CRLF. Returns the lines (a list of
# raw vectors) and whether the last line had a line end.
rfc9309_split_lines_v1 <- function(b) {
  n <- length(b)
  if (n == 0L) {
    return(list(lines = list(), terminated = TRUE))
  }
  v <- as.integer(b)
  lf <- v == 0x0AL
  cr <- v == 0x0DL
  next_lf <- c(lf[-1L], FALSE)
  # A line ends at an LF, or at a CR not followed by an LF; a CRLF's CR
  # belongs to the line end that its LF closes.
  end_at <- which(lf | (cr & !next_lf))
  crlf_cr <- cr & next_lf
  starts <- c(1L, end_at + 1L)
  ends <- c(end_at, n + 1L)
  # A line closed by a CRLF's LF stops before its CR.
  lasts <- ends - 1L
  closed_by_crlf <- c(lasts[seq_along(end_at)] >= 1L, FALSE)
  closed_by_crlf[closed_by_crlf] <- crlf_cr[lasts[closed_by_crlf]]
  lasts[closed_by_crlf] <- lasts[closed_by_crlf] - 1L
  lines <- vector("list", length(starts))
  for (k in seq_along(starts)) {
    lines[[k]] <- if (lasts[[k]] >= starts[[k]]) {
      b[starts[[k]]:lasts[[k]]]
    } else {
      raw(0)
    }
  }
  terminated <- lf[[n]] || cr[[n]]
  if (terminated) {
    lines <- lines[-length(lines)]
  }
  list(lines = lines, terminated = terminated)
}

# Stage 1 under one reading: the lines, a per-line flag for lines the stage
# already makes malformed, and the line-stage triggers.
rfc9309_stage_lines_v1 <- function(body, x) {
  b <- body
  v <- as.integer(b)
  invalid <- rfc9309_utf8_invalid_v1(b)
  trig <- c(
    encoding = any(invalid) || rfc9309_utf16_mark_v1(v) ||
      rfc9309_nul_by_letter_v1(v),
    bom = FALSE, nul = FALSE, final_line = FALSE
  )
  if (x[["encoding"]] == "drop") {
    b <- b[!invalid]
  } else if (x[["encoding"]] == "transcode") {
    b <- rfc9309_transcode_v1(b)
  }
  trig[["bom"]] <- rfc9309_starts_with_v1(as.integer(b),
                                          c(0xEFL, 0xBBL, 0xBFL))
  if (trig[["bom"]] && x[["bom"]] == "ignore") {
    b <- b[-(1:3)]
  }
  trig[["nul"]] <- any(b == as.raw(0))
  if (trig[["nul"]] && x[["nul"]] == "strip") {
    b <- b[b != as.raw(0)]
  }
  split <- rfc9309_split_lines_v1(b)
  lines <- split$lines
  trig[["final_line"]] <- rfc9309_unended_content_v1(split)
  if (trig[["final_line"]] && x[["final_line"]] == "drop") {
    lines <- lines[-length(lines)]
  }
  c(rfc9309_screen_lines_v1(lines, x), list(triggers = trig))
}

rfc9309_utf16_mark_v1 <- function(v) {
  rfc9309_starts_with_v1(v, c(0xFFL, 0xFEL)) ||
    rfc9309_starts_with_v1(v, c(0xFEL, 0xFFL))
}

# Whether a split body ends in a line with content and no line end.
rfc9309_unended_content_v1 <- function(split) {
  n <- length(split$lines)
  !split$terminated && n > 0L &&
    length(rfc9309_strip_comment_ws_v1(split$lines[[n]])) > 0L
}

# The lines under `nul` and `encoding`, and which of them are malformed: one
# that keeps a NUL, or an invalid UTF-8 sequence when the reading of
# `encoding` skips such a line (`skip`, and `transcode` after converting).
rfc9309_screen_lines_v1 <- function(lines, x) {
  skip_invalid <- x[["encoding"]] %in% c("skip", "transcode")
  malformed <- logical(length(lines))
  for (k in seq_along(lines)) {
    line <- lines[[k]]
    nul <- which(line == as.raw(0))
    if (length(nul) > 0L) {
      if (x[["nul"]] == "truncate") {
        lines[[k]] <- line[seq_len(nul[[1L]] - 1L)]
      } else {
        malformed[[k]] <- TRUE
      }
    }
    if (skip_invalid && !utf8_body_valid_v1(lines[[k]])) {
      malformed[[k]] <- TRUE
    }
  }
  list(lines = lines, malformed = malformed)
}

# A line with its comment cut and its white space trimmed.
rfc9309_strip_comment_ws_v1 <- function(line) {
  hash <- which(line == as.raw(0x23))
  if (length(hash) > 0L) {
    line <- line[seq_len(hash[[1L]] - 1L)]
  }
  rfc9309_trim_ws_v1(line)
}

rfc9309_trim_ws_v1 <- function(x) {
  ws <- x == as.raw(0x20) | x == as.raw(0x09)
  keep <- which(!ws)
  if (length(keep) == 0L) {
    return(raw(0))
  }
  x[keep[[1L]]:keep[[length(keep)]]]
}

# --- Stage 2: lines to groups ------------------------------------------------

rfc9309_defined_keys_v1 <- function() {
  c("user-agent", "allow", "disallow")
}

# Whether two ASCII strings are one ASCII-letter edit apart (4.2): one
# insertion, deletion or substitution of a letter, or a swap of two adjacent
# letters. An edit that adds, drops, replaces or moves any other octet (the
# hyphen of `user-agent`) does not count.
rfc9309_one_edit_v1 <- function(a, b) {
  x <- strsplit(a, "", fixed = TRUE)[[1L]]
  y <- strsplit(b, "", fixed = TRUE)[[1L]]
  if (identical(x, y)) {
    return(FALSE)
  }
  switch(
    as.character(length(x) - length(y)),
    `0` = rfc9309_letters_replaced_v1(x, y),
    `1` = rfc9309_letter_added_v1(y, x),
    `-1` = rfc9309_letter_added_v1(x, y),
    FALSE
  )
}

rfc9309_all_letters_v1 <- function(ch) {
  all(grepl("^[A-Za-z]$", ch))
}

# Two strings of one length: whether one letter differs, or two adjacent
# letters are swapped.
rfc9309_letters_replaced_v1 <- function(x, y) {
  diff <- which(x != y)
  swapped <- length(diff) == 2L && diff[[2L]] == diff[[1L]] + 1L &&
    identical(x[diff], rev(y[diff]))
  (length(diff) == 1L || swapped) &&
    rfc9309_all_letters_v1(c(x[diff], y[diff]))
}

# Whether deleting one letter of `long` gives `short`.
rfc9309_letter_added_v1 <- function(short, long) {
  for (k in seq_along(long)) {
    if (rfc9309_all_letters_v1(long[[k]]) && identical(long[-k], short)) {
      return(TRUE)
    }
  }
  FALSE
}

# The key a line's key names under `misspelling`: the defined key itself, a
# misspelling one ASCII-letter edit from exactly one defined key under
# `one_edit`, or NA. `near` says whether the key is such a misspelling.
rfc9309_key_kind_v1 <- function(key) {
  defined <- rfc9309_defined_keys_v1()
  if (key %in% defined) {
    return(list(exact = key, near = NA_character_))
  }
  if (!grepl("^[a-z-]+$", key)) {
    return(list(exact = NA_character_, near = NA_character_))
  }
  hits <- defined[vapply(defined, function(d) rfc9309_one_edit_v1(key, d),
                         logical(1L))]
  list(exact = NA_character_,
       near = if (length(hits) == 1L) hits else NA_character_,
       any_near = length(hits) > 0L)
}

# The reading-free parse of every line: its key (lowercased ASCII, NA when
# it holds a non-ASCII octet), its value bytes, and whether it has a colon.
rfc9309_preparse_v1 <- function(lines) {
  lapply(lines, function(line) {
    content <- rfc9309_strip_comment_ws_v1(line)
    colon <- which(content == as.raw(0x3A))
    if (length(colon) == 0L) {
      return(NULL)
    }
    key_bytes <- rfc9309_trim_ws_v1(content[seq_len(colon[[1L]] - 1L)])
    value <- if (colon[[1L]] < length(content)) {
      rfc9309_trim_ws_v1(content[(colon[[1L]] + 1L):length(content)])
    } else {
      raw(0)
    }
    key <- if (any(as.integer(key_bytes) >= 0x80L) ||
                 any(key_bytes == as.raw(0))) {
      NA_character_
    } else {
      ascii_lower(rawToChar(key_bytes))
    }
    kind <- if (is.na(key)) {
      list(exact = NA_character_, near = NA_character_, any_near = FALSE)
    } else {
      rfc9309_key_kind_v1(key)
    }
    list(key = key, exact = kind$exact, near = kind$near,
         any_near = isTRUE(kind$any_near), value = value)
  })
}

rfc9309_ws_octet_v1 <- function(v, del_control) {
  ctl <- (v >= 0x01L & v <= 0x1FL & v != 0x0AL & v != 0x0DL) | v == 0x20L
  if (del_control) ctl <- ctl | v == 0x7FL
  ctl
}

# A `User-agent` value's product token under `ua_value`: the token, NA for a
# line that starts a group no token matches, or NULL for a skipped line.
rfc9309_agent_v1 <- function(value, reading) {
  v <- as.integer(value)
  text <- if (any(v >= 0x80L | v == 0L)) NA_character_ else rawToChar(value)
  if (!is.na(text) && grepl("^([A-Za-z_-]+|\\*)$", text)) {
    return(list(agent = text, invalid = FALSE))
  }
  agent <- switch(
    reading,
    skip = NULL,
    opaque = NA_character_,
    prefix = rfc9309_agent_prefix_v1(value, v)
  )
  list(agent = agent, invalid = TRUE)
}

# The longest prefix of a `User-agent` value that is a product token or `*`,
# NA for none.
rfc9309_agent_prefix_v1 <- function(value, v) {
  if (length(v) > 0L && v[[1L]] == 0x2AL) {
    return("*")
  }
  ok <- rfc9309_ascii_letter_v1(v) | v == 0x2DL | v == 0x5FL
  run <- if (all(ok)) length(v) else which(!ok)[[1L]] - 1L
  if (run > 0L) rawToChar(value[seq_len(run)]) else NA_character_
}

# A rule's pattern under the pattern points, or NULL when the line is
# skipped. Also returns the rule-level triggers its raw value fires.
rfc9309_rule_pattern_v1 <- function(value, x) {
  v <- as.integer(value)
  ws <- rfc9309_ws_octet_v1(v, x[["del_octet"]] == "control")
  trig <- rfc9309_pattern_triggers_v1(v, ws)
  skipped <- list(pattern = NULL, triggers = trig)
  pattern <- value
  if (any(ws)) {
    if (x[["pattern_ws"]] == "skip") {
      return(skipped)
    }
    if (x[["pattern_ws"]] == "cut") {
      pattern <- value[seq_len(which(ws)[[1L]] - 1L)]
    }
  }
  # The pattern's octets as written in the file, before `prefix_slash`
  # adds a `/` (`specificity = as_written`, 4.6).
  written <- length(pattern)
  if (written > 0L) {
    pattern <- rfc9309_pattern_start_v1(pattern, x)
    if (is.null(pattern)) {
      return(skipped)
    }
    if (x[["inner_dollar"]] == "skip" &&
          rfc9309_inner_dollar_v1(as.integer(pattern))) {
      return(skipped)
    }
  }
  list(pattern = pattern, written = written, triggers = trig)
}

# The rule-level triggers a raw value fires. `ws` marks the octets
# `pattern_ws` reads.
rfc9309_pattern_triggers_v1 <- function(v, ws) {
  first <- if (length(v) > 0L) v[[1L]] else NA_integer_
  c(
    # Under `del_octet = control` a DEL is one of the octets `pattern_ws`
    # reads, so it fires that trigger too (2.4's contract, self-test C).
    pattern_ws = any(ws),
    del_octet = any(v == 0x7FL),
    slashless_star = identical(first, 0x2AL),
    slashless_other = !first %in% c(0x2FL, 0x2AL, NA_integer_),
    inner_dollar = rfc9309_inner_dollar_v1(v)
  )
}

# Whether a pattern holds a `$` before its last octet.
rfc9309_inner_dollar_v1 <- function(v) {
  any(v[-length(v)] == 0x24L)
}

# A non-empty pattern under the readings of its first octet: as it is, with
# the `/` that `prefix_slash` adds, or NULL when the line is skipped.
rfc9309_pattern_start_v1 <- function(pattern, x) {
  first <- as.integer(pattern[[1L]])
  if (first == 0x2FL) {
    return(pattern)
  }
  if (first == 0x2AL) {
    return(if (x[["slashless_star"]] != "grammar") pattern)
  }
  if (x[["slashless_other"]] != "skip") c(as.raw(0x2F), pattern)
}

# Stage 2 under one reading, as nested lists: the groups with their agents and
# rules, the rules outside any group, the numbers of the refused rules, and the
# group-stage triggers.
rfc9309_stage_groups_v1 <- function(lines, malformed, x,
                                    pre = rfc9309_preparse_v1(lines)) {
  found <- rfc9309_group_lines_v1(
    pre, malformed, rfc9309_line_classes_v1(malformed, pre), x
  )
  by_group <- function(what, group) {
    unname(split(what, factor(group, seq_len(found$n_groups))))
  }
  list(
    groups = Map(
      function(agents, rules) list(agents = agents, rules = rules),
      by_group(found$agents, found$agent_group),
      by_group(found$rules, found$rule_group)
    ),
    outside = found$rules[found$rule_group == 0L], refused = found$refused,
    triggers = found$triggers
  )
}

# Stage 2 under one reading, one entry per line: each `User-agent` line's
# product token and the group it is in, each rule's record, `key`, whether it
# is an allow, and its group, 0 outside any. All in file order. `malformed`
# marks the lines that hold no record but can be a refused rule.
rfc9309_group_lines_v1 <- function(pre, malformed, classes, x,
                                   cache = new.env(parent = emptyenv())) {
  record <- vector("list", length(pre))
  name <- rep(NA_character_, length(pre))
  kind <- integer(length(pre))
  trig <- c(
    misspelling = FALSE, ua_value = FALSE, pattern_ws = FALSE,
    del_octet = FALSE, slashless_star = FALSE, slashless_other = FALSE,
    inner_dollar = FALSE, refused_rule = FALSE, pre_group_rule = FALSE
  )
  for (k in seq_along(classes)) {
    at <- classes[[k]]
    read <- rfc9309_read_class_v1(pre, malformed, at, names(classes)[[k]], x,
                                  cache)
    record[at] <- read$record
    name[at] <- read$name
    kind[at] <- read$kind
    trig[read$triggers] <- TRUE
  }
  # A `User-agent` line starts a group unless the line before it, of those
  # that count, is one too. Whether a refused rule counts there is a point.
  after_agent <- function(at) c(FALSE, kind[at] == 1L)[seq_along(at)]
  seen <- which(kind > 0L)
  kept <- seen[kind[seen] < 4L]
  apart <- after_agent(kept) & !after_agent(seen)[kind[seen] < 4L]
  agent <- kind[kept] == 1L
  trig[["refused_rule"]] <- any(apart & agent)
  joins <- after_agent(kept) &
    !(apart & x[["refused_rule"]] == "ends_agents")
  group <- cumsum(agent & !joins)
  rules <- kept[!agent]
  trig[["pre_group_rule"]] <- any(group[!agent] == 0L)
  list(
    agents = name[kept[agent]], agent_group = group[agent],
    rules = record[rules], rule_group = group[!agent], key = name[rules],
    allow = kind[rules] == 2L, n_groups = max(group, 0L),
    refused = which(kind == 4L), triggers = trig
  )
}

# The lines that can hold a record or fire a trigger, by class: the points of
# the group stage that can change how the line reads, whatever the other
# points read. A class is named by its points, "" for a line no reading
# changes, and a malformed line, which is a refused rule or nothing, has
# "malformed" among them.
rfc9309_line_classes_v1 <- function(malformed, pre) {
  class <- vapply(seq_along(pre), function(k) {
    p <- pre[[k]]
    if (is.null(p) || (is.na(p$exact) && !p$any_near)) {
      return(NA_character_)
    }
    type <- if (is.na(p$exact)) p$near else p$exact
    if (malformed[[k]] && !type %in% c("allow", "disallow")) {
      return(NA_character_)
    }
    paste(c(if (p$any_near) "misspelling",
            if (malformed[[k]]) "malformed" else if (!is.na(type)) {
              rfc9309_value_points_v1(type, p$value)
            }), collapse = "|")
  }, character(1L))
  split(seq_along(pre), class)
}

# The points that can change how a `User-agent` value or a rule's reads.
rfc9309_value_points_v1 <- function(type, value) {
  if (type == "user-agent") {
    return(if (rfc9309_agent_v1(value, "skip")$invalid) "ua_value")
  }
  v <- as.integer(value)
  trig <- rfc9309_pattern_triggers_v1(v, rfc9309_ws_octet_v1(v, TRUE))
  names(trig)[trig]
}

# The lines `at`, all of one class, read under `x`: each line's record, its
# `name` (a product token, or a rule's key) and `kind` (0 skipped, 1 a
# `User-agent` line, 2 an allow, 3 a disallow, 4 a refused rule), and the
# triggers they fire.
# `cache` is for one reading of the lines, and keeps what a class reads as per
# reading of its points: a reading of any other point reads no line again.
rfc9309_read_class_v1 <- function(pre, malformed, at, class, x, cache) {
  points <- intersect(strsplit(class, "|", fixed = TRUE)[[1L]], names(x))
  rfc9309_cached_v1(cache, "read", x, points, function() {
    read <- lapply(at, function(k) {
      rfc9309_read_line_v1(pre[[k]], k, x, malformed[[k]])
    })
    record <- lapply(read, `[[`, "record")
    type <- vapply(read, function(r) {
      if (isTRUE(r$refused)) "refused" else if (is.null(r$record)) "" else
        r$record$type
    }, character(1L))
    name <- vapply(record, function(r) {
      if (is.null(r)) NA_character_ else if (is.null(r$key)) r$agent else r$key
    }, character(1L))
    list(record = record, name = name,
         kind = match(type, c("user-agent", "allow", "disallow", "refused"),
                      0L),
         triggers = unique(unlist(lapply(read, `[[`, "triggers"))))
  }, scope = class)
}

# One parsed line under the readings of the group stage: its `record`, NULL
# for a line that is skipped, whether it is a `refused` rule, one with a rule's
# key that the reading skips, and the names of the triggers it fires. An
# agent's record holds the product token, a rule's its value and pattern. A
# `malformed` line of a rule's key is refused whatever its value.
rfc9309_read_line_v1 <- function(p, line, x, malformed = FALSE) {
  near <- if (p$any_near) "misspelling"
  type <- if (is.na(p$exact) && x[["misspelling"]] == "one_edit") p$near else
    p$exact
  if (is.na(type)) {
    return(list(triggers = near))
  }
  if (type == "user-agent") {
    agent <- rfc9309_agent_v1(p$value, x[["ua_value"]])
    return(list(
      record = if (!is.null(agent$agent)) {
        list(type = type, agent = agent$agent)
      },
      triggers = c(near, if (agent$invalid) "ua_value")
    ))
  }
  if (malformed) {
    return(list(refused = TRUE, triggers = near))
  }
  rule <- rfc9309_rule_pattern_v1(p$value, x)
  # `key` names the pattern, and its length as written, for the per-rule
  # match cache.
  list(
    record = if (!is.null(rule$pattern)) {
      list(type = type, line = line, value = p$value,
           pattern = rule$pattern, written = rule$written,
           key = paste(c(rule$written, as.integer(rule$pattern)),
                       collapse = " "))
    },
    refused = is.null(rule$pattern),
    triggers = c(near, names(rule$triggers)[rule$triggers])
  )
}

# The rules for the token (section 5): its own groups merged, else the `*`
# groups under `wildcard_groups`; rules outside any group join as a `*`
# group under `pre_group_rule = global`. Of rules with one type and one `key`
# only the first in the file is kept: they match alike and count alike, and
# the first of equal rules decides.
rfc9309_select_v1 <- function(stage, token, x) {
  groups_of <- function(is) unique(stage$agent_group[which(is)])
  own <- groups_of(ascii_lower(stage$agents) == ascii_lower(token))
  star <- groups_of(stage$agents == "*")
  if (x[["pre_group_rule"]] == "global" && any(stage$rule_group == 0L)) {
    star <- c(0L, star)
    if (identical(token, "*")) own <- star
  }
  trig <- c(wildcard_groups = length(own) == 0L && length(star) >= 2L)
  if (length(own) > 0L) {
    picked <- own
    group_token <- token
  } else {
    picked <- switch(x[["wildcard_groups"]], first = star[1L],
                     last = star[length(star)], star)
    group_token <- if (length(star) > 0L) "*" else NA_character_
  }
  at <- which(stage$rule_group %in% picked)
  allow <- stage$allow[at]
  again <- logical(length(at))
  again[allow] <- duplicated(stage$key[at[allow]])
  again[!allow] <- duplicated(stage$key[at[!allow]])
  at <- at[!again]
  list(rules = stage$rules[at], key = stage$key[at], allow = stage$allow[at],
       group_token = group_token, triggers = trig)
}

# --- Stage 3: canonical forms and matching -----------------------------------

# The canonical form of a reserved octet (`reserved_class`, 4.5) at a
# component of the target: "path", "sep" (the target's first raw `?`) or
# "query".
rfc9309_reserved_form_v1 <- function(v, raw, comp, reading) {
  if (reading != "as_written") {
    if (comp == "sep") {
      if (raw && v == 0x3FL) {
        return("?")
      }
      comp <- "path"
    }
    if (rfc9309_reserved_is_data_v1(v, comp, reading)) {
      return(rfc9309_pct_v1(v))
    }
  }
  if (raw) intToUtf8(v) else rfc9309_pct_v1(v)
}

# Whether Figure 4 reads a reserved octet as data in the target's `comp`,
# "path" or "query". What separates the component's own parts, `/` or `=`,
# never is.
rfc9309_reserved_is_data_v1 <- function(v, comp, reading) {
  in_path <- comp == "path"
  if (v == (if (in_path) 0x2FL else 0x3DL)) {
    return(FALSE)
  }
  reading == "figure4_data" ||
    v %in% (if (in_path) c(0x3FL, 0x3DL) else c(0x2FL, 0x3FL, 0x3AL))
}

# The canonical form of one unit (3.2, step 3) on `side` ("target" or
# "rule") at component `comp`. `kind` is 1 raw, 2 escape, 3 lone `%`, 4 a
# rule's data `$` (`inner_dollar = literal`).
rfc9309_unit_form_v1 <- function(kind, v, side, comp, x) {
  if (kind == 3L) {
    return(if (x[["lone_percent"]] == "escaped") "%25" else "%")
  }
  raw <- kind == 1L
  if (kind == 4L || (raw && side == "target")) {
    figure6 <- rfc9309_figure6_form_v1(v)
    if (!is.null(figure6)) {
      return(figure6)
    }
  }
  decoded <- raw || side == "target" || x[["rule_decoding"]] == "decode"
  rfc9309_octet_form_v1(v, raw, decoded, comp, x)
}

# The canonical form of an octet by its class. `raw` says whether it is
# written as itself, and `decoded` whether an unreserved one is read so.
rfc9309_octet_form_v1 <- function(v, raw, decoded, comp, x) {
  switch(
    rfc9309_octet_class_v1(v),
    unreserved = if (decoded) intToUtf8(v) else rfc9309_pct_v1(v),
    nonascii = rfc9309_pct_v1(v),
    reserved = rfc9309_reserved_form_v1(v, raw, comp, x[["reserved_class"]]),
    other = if (raw && x[["other_ascii"]] == "distinct") {
      rawToChar(as.raw(v))
    } else {
      rfc9309_pct_v1(v)
    }
  )
}

# The units of several targets, one target after the other: as
# rfc9309_pattern_units_v1() gives them, with the target (`rule`) and the
# component (`comp`: 1 the path, 2 the first raw `?`, 3 the query) of each, and
# the `triggers` that each target's own octets fire, whatever the reading.
rfc9309_target_units_v1 <- function(targets) {
  n <- length(targets)
  units <- rfc9309_pattern_units_v1(lapply(targets, charToRaw))
  at <- seq_along(units$rule)
  marks <- at[units$kind == 1L & units$value == 0x3FL]
  marks <- marks[!duplicated(units$rule[marks])]
  sep <- rep(length(at) + 1L, n)
  sep[units$rule[marks]] <- marks
  sep <- sep[units$rule]
  units$comp <- 1L + (at >= sep) + (at > sep)
  fired <- rfc9309_octet_triggers_v1(units, units$comp == 1L)
  fired$reserved_class <- fired$reserved_class | units$comp == 2L
  c(units, list(n = n, triggers = lapply(
    fired[c("reserved_class", "other_ascii", "lone_percent")],
    function(is) tabulate(units$rule[is], n) > 0L
  )))
}

# The canonical targets under one reading, one after the other in `octets`: the
# `first` octet and `size` of each, the size of its `path`, whether it holds a
# `%` (`escapes`), and whether it is the robots.txt file's own (`robots_txt`) or
# that with a query (`robots_txt_query`). Unit k is of target `unit_target[k]`
# and starts at octet `unit_first[k]`.
rfc9309_canonical_targets_v1 <- function(units, x) {
  forms <- rfc9309_target_forms_v1(units, x)
  before <- c(0L, cumsum(nchar(forms, type = "bytes")))
  # The first unit of each target, and of one after the last.
  unit <- cumsum(c(1L, tabulate(units$rule, units$n)))
  in_path <- tabulate(units$rule[units$comp == 1L], units$n)
  first <- before[unit[-length(unit)]] + 1L
  size <- before[unit[-1L]] - first + 1L
  text <- paste(forms, collapse = "")
  start <- substring(text, first, first + pmin(size, 12L) - 1L)
  list(
    n = units$n, octets = charToRaw(text), first = first, size = size,
    path = before[unit[-length(unit)] + in_path] - first + 1L,
    escapes = tabulate(units$rule[startsWith(forms, "%")], units$n) > 0L,
    robots_txt = start == "/robots.txt",
    robots_txt_query = start == "/robots.txt?",
    unit_target = units$rule, unit_first = before[-length(before)] + 1L
  )
}

# The form of each unit of the targets.
rfc9309_target_forms_v1 <- function(units, x) {
  kind <- units$kind
  value <- units$value
  forms <- character(length(kind))
  # A raw unreserved octet is itself under every reading; the others go
  # through the class rules, each distinct one once.
  plain <- kind == 1L & rfc9309_octet_class_v1(value) == "unreserved"
  forms[plain] <- intToUtf8(value[plain], multiple = TRUE)
  rest <- which(!plain)
  id <- (kind[rest] * 256L + value[rest]) * 4L + units$comp[rest]
  distinct <- !duplicated(id)
  known <- vapply(rest[distinct], function(k) {
    rfc9309_unit_form_v1(kind[[k]], value[[k]], "target",
                         c("path", "sep", "query")[[units$comp[[k]]]], x)
  }, character(1L))
  forms[rest] <- known[match(id, id[distinct])]
  forms
}

# Of each octet of the canonical targets, and of the end of each target, whether
# a unit starts there. The ends of the targets before it move a target on.
rfc9309_unit_starts_v1 <- function(target) {
  out <- logical(length(target$octets) + target$n)
  out[target$unit_first + target$unit_target - 1L] <- TRUE
  out[target$first + target$size + seq_len(target$n) - 1L] <- TRUE
  out
}

# The units of several non-empty patterns, one pattern after the other, with
# the number of the pattern each belongs to (`rule`) and whether it ends it
# (`last`). They are read in one pass: a value no octet has stands after each
# pattern, so that an escape never spans two.
rfc9309_pattern_units_v1 <- function(patterns) {
  units <- rfc9309_units_v1(
    unlist(lapply(patterns, function(p) c(as.integer(p), 256L)))
  )
  gap <- units$value == 256L
  list(kind = units$kind[!gap], value = units$value[!gap],
       rule = (cumsum(gap) + 1L)[!gap], last = c(gap[-1L], FALSE)[!gap])
}

# One pattern's tokens (rfc9309_join_tokens_v1()).
rfc9309_rule_tokens_v1 <- function(pattern, x) {
  rfc9309_unit_tokens_v1(rfc9309_pattern_units_v1(list(pattern)), x)
}

# The tokens of the patterns `units` holds.
rfc9309_unit_tokens_v1 <- function(units, x) {
  op <- rfc9309_unit_ops_v1(units, x[["inner_dollar"]])
  rfc9309_join_tokens_v1(op, rfc9309_rule_forms_v1(units, op, x), units$rule)
}

# What each unit of a pattern does: "star", "end" or "lit". Under
# `inner_dollar = literal` only a `$` that ends the pattern is an "end".
rfc9309_unit_ops_v1 <- function(units, inner_dollar) {
  raw <- units$kind == 1L
  op <- rep("lit", length(raw))
  op[raw & units$value == 0x2AL] <- "star"
  dollar <- raw & units$value == 0x24L
  if (inner_dollar == "literal") dollar <- dollar & units$last
  op[dollar] <- "end"
  op
}

# The form of each literal unit of a pattern at each component of the
# target, one row per unit; the other units' rows stay empty.
rfc9309_rule_forms_v1 <- function(units, op, x) {
  value <- units$value
  lit <- op == "lit"
  kind <- units$kind
  kind[lit & kind == 1L & value == 0x24L] <- 4L
  comps <- c("path", "sep", "query")
  forms <- matrix("", length(op), 3L, dimnames = list(NULL, comps))
  plain <- lit & kind == 1L & rfc9309_octet_class_v1(value) == "unreserved"
  forms[plain, ] <- intToUtf8(value[plain], multiple = TRUE)
  # The other units go through the class rules, each distinct one once.
  rest <- which(lit & !plain)
  id <- kind[rest] * 256L + value[rest]
  for (k in rest[!duplicated(id)]) {
    same <- rest[id == kind[[k]] * 256L + value[[k]]]
    for (comp in comps) {
      forms[same, comp] <- rfc9309_unit_form_v1(kind[[k]], value[[k]], "rule",
                                                comp, x)
    }
  }
  forms
}

# Patterns as tokens, one per element or row: `op` ("star", "end" or "lit"),
# `forms`, a literal's form at each component, `n`, the units it holds, and
# `rule`, the number of its pattern. Consecutive literal units whose form does
# not depend on the component are joined into one literal, which compares the
# same octets in one step.
rfc9309_join_tokens_v1 <- function(op, forms, rule) {
  n <- length(op)
  fixed <- op == "lit" & forms[, 1L] == forms[, 2L] &
    forms[, 1L] == forms[, 3L]
  # A unit starts a token unless it continues its pattern's run of fixed
  # literals.
  first <- which(!(fixed & c(FALSE, fixed[-n])) |
                   rule != c(0L, rule[-n]))
  last <- c(first[-1L] - 1L, n)[seq_along(first)]
  joined <- forms[first, , drop = FALSE]
  run <- last > first
  if (any(run)) {
    # Every form is ASCII, so octets and characters are the same here.
    to <- cumsum(nchar(forms[, 1L], type = "bytes"))
    from <- c(0L, to)[first[run]] + 1L
    joined[run, ] <- substring(paste(forms[, 1L], collapse = ""), from,
                               to[last[run]])
  }
  list(op = op[first], forms = joined, n = last - first + 1L,
       rule = rule[first])
}

rfc9309_fold_v1 <- function(x) {
  chartr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", "abcdefghijklmnopqrstuvwxyz", x)
}

# The patterns of a body's rules under one reading of the points they read,
# split into tokens: parallel vectors with an entry per pattern, the `op`,
# `forms` and `text` of all tokens one after the other, and the `first` token
# and `size` of each pattern. `key` names a pattern and its length as `written`.
# `n_ops` counts its `*` and `$`, and `n_lits` its literal units; `folds` says
# whether folding letter case changes a form of it, and `hex_after_star`
# whether a `*` stands before a hex digit, so that it could stop inside an
# escape. `triggers` has the points its own octets fire. `text` is a literal's
# folded text, NA unless it is one at every component.
rfc9309_patterns_v1 <- function(rules, key, x) {
  units <- rfc9309_pattern_units_v1(lapply(rules, `[[`, "pattern"))
  tokens <- rfc9309_unit_tokens_v1(units, x)
  n <- length(rules)
  per_rule <- function(rule) tabulate(rule, n)
  size <- per_rule(tokens$rule)
  lit <- tokens$op == "lit"
  folded <- rfc9309_fold_v1(tokens$forms)
  text <- folded[, 1L]
  text[!lit | folded[, 1L] != folded[, 2L] | folded[, 1L] != folded[, 3L]] <- NA
  octets <- rfc9309_octet_triggers_v1(units, TRUE)
  list(
    key = key, written = vapply(rules, `[[`, integer(1L), "written"),
    n_ops = per_rule(tokens$rule[!lit]),
    n_lits = per_rule(rep(tokens$rule[lit], tokens$n[lit])),
    folds = per_rule(tokens$rule[rowSums(folded != tokens$forms) > 0]) > 0L,
    hex_after_star = per_rule(rfc9309_star_before_hex_v1(tokens)) > 0L,
    triggers = do.call(cbind, lapply(octets, function(is) {
      per_rule(units$rule[is]) > 0L
    })),
    first = cumsum(size) - size + 1L, size = size,
    op = tokens$op, forms = tokens$forms, text = text
  )
}

# The points whose reading changes a pattern's tokens.
rfc9309_pattern_points_v1 <- function() {
  c("inner_dollar", "other_ascii", "lone_percent", "rule_decoding",
    "reserved_class")
}

# The patterns of the body's cache under `x`, `rules` among them. A pattern is
# split once per reading, whichever readings of the lines hold it. The names in
# `cache` name no pattern: they are symbols, which R never frees, so one per
# rule would grow the session.
rfc9309_known_patterns_v1 <- function(cache, rules, key, x) {
  scope <- paste(c("patterns", x[rfc9309_pattern_points_v1()]), collapse = "|")
  known <- cache[[scope]]
  new <- !duplicated(key) & !key %in% known$key
  if (any(new)) {
    more <- rfc9309_patterns_v1(rules[new], key[new], x)
    if (!is.null(known)) {
      more$first <- more$first + length(known$op)
      tables <- c("triggers", "forms")
      flat <- setdiff(names(more), tables)
      more[flat] <- Map(c, known[flat], more[flat])
      more[tables] <- Map(rbind, known[tables], more[tables])
    }
    known <- more
    assign(scope, known, envir = cache)
  }
  known
}

# The tokens of the patterns `at`, one pattern after the other.
rfc9309_tokens_of_v1 <- function(patterns, at) {
  token <- sequence(patterns$size[at], patterns$first[at])
  list(op = patterns$op[token], forms = patterns$forms[token, , drop = FALSE],
       text = patterns$text[token], size = patterns$size[at])
}

# The matches of the patterns `at` with the canonical targets `rows` (3.2, step
# 4), each with each, by src/rfc9309_binding.cpp: `hits`, with an entry per
# match that names its row and its pattern, and the `work` for each row, in the
# work limit's unit (rfc9309_work_limit_v1()). `literal` is the largest number
# of octets the pattern's literals can take up in a match, and `consumed` the
# most octets of the target a match can; `_folded` with letter case folded.
# They are NA where the pattern doesn't match so.
rfc9309_rule_matches_v1 <- function(patterns, at, target, x,
                                    rows = seq_len(target$n)) {
  tokens <- rfc9309_tokens_of_v1(patterns, at)
  text <- unique(tokens$text[!is.na(tokens$text)])
  # Before any is matched, a rule is ruled out if the target lacks one of its
  # literals. A long literal that nearly occurs at every octet of the target
  # takes long to rule out, so its length counts too.
  work <- target$size[rows] *
    (length(text) / 10 + sum(nchar(text, type = "bytes")) / 1000)
  found <- robotstxtr_rfc9309_match_(
    tokens = list(op = match(tokens$op, c("lit", "star", "end")) - 1L,
                  text = match(tokens$text, text, 0L),
                  path = tokens$forms[, "path"],
                  separator = tokens$forms[, "sep"],
                  query = tokens$forms[, "query"]),
    rules = list(first = cumsum(tokens$size) - tokens$size + 1L,
                 size = tokens$size, folds = patterns$folds[at]),
    texts = text,
    targets = list(
      octets = target$octets, first = target$first, size = target$size,
      path = target$path,
      unit_start = if (x[["star_unit"]] == "unit") {
        rfc9309_unit_starts_v1(target)
      } else {
        logical()
      }
    ),
    rows = rows, work = work
  )
  list(
    hits = c(list(row = rows[found$row], pattern = at[found$rule]),
             found[c("literal", "consumed", "literal_folded",
                     "consumed_folded")]),
    work = found$work
  )
}

# The `star_unit` trigger's part of the patterns: those in which a `*` could
# stop inside an escape of the target, since the literal after it starts with a
# hex digit.
rfc9309_star_before_hex_v1 <- function(tokens) {
  hex_chars <- c(as.character(0:9), LETTERS[1:6], letters[1:6])
  n <- length(tokens$op)
  after <- which(tokens$op == "lit" & c("", tokens$op[-n]) == "star" &
                   tokens$rule == c(0L, tokens$rule[-n]))
  hex <- substr(tokens$forms[after, , drop = FALSE], 1L, 1L) %in% hex_chars
  rep(tokens$rule[after], 3L)[hex]
}

# Two keys of a canonical pattern for the tie readings: `identical`, the
# pattern's canonical spelling at path forms, and `same_set`, a normal form
# of the set of targets it matches (runs of `*` joined, a final `*` without
# `$` dropped, everything after a `$` cut, a final `*$` dropped).
rfc9309_pattern_keys_v1 <- function(tokens, fold) {
  spell <- unname(tokens$forms[, "path"])
  spell[tokens$op == "star"] <- "\001"
  spell[tokens$op == "end"] <- "\002"
  if (fold) spell <- rfc9309_fold_v1(spell)
  identical_key <- paste(spell, collapse = "")
  set <- spell
  end <- which(set == "\002")
  if (length(end) > 0L) {
    after <- set[seq_along(set) > end[[1L]]]
    set <- if (any(after != "\001")) "\003" else set[seq_len(end[[1L]])]
  } else {
    set <- set[seq_len(max(0L, which(set != "\001")))]
  }
  if (length(set) > 1L) {
    dup <- set[-1L] == "\001" & set[-length(set)] == "\001"
    set <- set[c(TRUE, !dup)]
  }
  # `X*$` matches what `X` matches.
  last <- length(set)
  if (last >= 2L && set[[last]] == "\002" && set[[last - 1L]] == "\001") {
    set <- set[seq_len(last - 2L)]
  }
  list(identical = identical_key, same_set = paste(set, collapse = ""))
}

# The keys of the patterns `at` for a tie. `kind` names the key, and `folded`
# says whether its letter case is folded. Only a tie reads them, so they are
# made when asked for and kept in the body's cache.
rfc9309_tie_keys_v1 <- function(cache, patterns, at, x, kind, folded) {
  scope <- paste(c("ties", folded, x[rfc9309_pattern_points_v1()]),
                 collapse = "|")
  known <- cache[[scope]]
  size <- length(patterns$key)
  if (is.null(known)) known <- matrix(NA_character_, 0L, 2L)
  if (nrow(known) < size) {
    known <- rbind(known, matrix(NA_character_, size - nrow(known), 2L))
    colnames(known) <- c("identical", "same_set")
  }
  new <- unique(at[is.na(known[at, 1L])])
  for (k in new) {
    keys <- rfc9309_pattern_keys_v1(rfc9309_tokens_of_v1(patterns, k), folded)
    known[k, ] <- c(keys$identical, keys$same_set)
  }
  if (length(new) > 0L) assign(scope, known, envir = cache)
  known[at, kind]
}

# Stage 3 under one reading, for the rows of `group`: their matches (`hits`, in
# file order; `row` counts within the group and `place` among the selected
# rules), the match-stage triggers of each row (`fired`, a set of points), and
# what the decision reads of the target. `hits` holds, beside what
# rfc9309_rule_matches_v1() says, the counts of the pattern that no target
# changes.
rfc9309_stage_matches_v1 <- function(selected, batch, group, x) {
  target <- rfc9309_memo_v1(
    batch$row_cache,
    paste(c("target",
            x[c("reserved_class", "other_ascii", "lone_percent")]),
          collapse = "|"),
    function() rfc9309_canonical_targets_v1(batch$units, x)
  )
  rows <- group$rows
  # An empty pattern's key says so: no length as written, and no octets.
  empty <- which(selected$key == "0")
  filled <- which(selected$key != "0")
  patterns <- rfc9309_known_patterns_v1(batch$cache, selected$rules[filled],
                                        selected$key[filled], x)
  at <- match(selected$key[filled], patterns$key)
  hits <- rfc9309_hits_of_v1(
    rfc9309_known_matches_v1(batch, group, patterns, at, target, x),
    patterns, at, filled
  )
  hits$row <- match(hits$row, rows)
  if (x[["empty_pattern"]] == "all") {
    hits <- rfc9309_add_empty_hits_v1(hits, empty, length(rows))
  }
  hits$allow <- selected$allow[hits$place]
  from_rules <- if (length(at) > 0L) {
    colSums(patterns$triggers[at, , drop = FALSE]) > 0
  } else {
    logical()
  }
  of_target <- lapply(batch$units$triggers, `[`, rows)
  stage <- list(
    n = length(rows), hits = hits,
    robots_txt = target$robots_txt[rows],
    robots_txt_query = target$robots_txt_query[rows],
    # The keys of the patterns of some hits.
    tie_keys = function(hit, kind, folded) {
      out <- character(length(hit))
      own <- !is.na(hits$pattern[hit])
      out[own] <- rfc9309_tie_keys_v1(
        batch$cache, patterns, hits$pattern[hit][own], x, kind, folded
      )
      out
    },
    sides = new.env(parent = emptyenv())
  )
  stage$fired <- bitwOr(
    rfc9309_point_set_v1(c(if (length(empty) > 0L) "empty_pattern",
                           names(which(from_rules)))),
    rfc9309_point_sets_v1(c(of_target, list(
      star_unit = target$escapes[rows] & any(patterns$hex_after_star[at]),
      path_case = rfc9309_folding_matters_v1(stage, patterns)
    )))
  )
  stage
}

# The matches of the patterns `at` with the rows of `group`, and maybe those of
# others the group has asked for. A pattern's match is worked out once per
# reading of the points it reads, and counts once towards the work of its rows.
rfc9309_known_matches_v1 <- function(batch, group, patterns, at, target, x) {
  scope <- paste(x[c(rfc9309_pattern_points_v1(), "star_unit")],
                 collapse = "|")
  known <- group$known[[scope]]
  new <- unique(at[!at %in% known$pattern])
  if (length(new) > 0L) {
    found <- rfc9309_rule_matches_v1(patterns, new, target, x, group$rows)
    batch$work[group$rows] <- batch$work[group$rows] + found$work
    known <- list(
      pattern = c(known$pattern, new),
      hits = if (is.null(known)) found$hits else
        Map(c, known$hits, found$hits)
    )
    group$known[[scope]] <- known
  }
  known$hits
}

# The matches `found` (rfc9309_rule_matches_v1()) of the selected rules at
# `place`, whose patterns are `at`: a pattern can be that of an allow and a
# disallow. In file order, so that the first of equal rules decides.
rfc9309_hits_of_v1 <- function(found, patterns, at, place) {
  if (length(found$row) == 0L) {
    found <- rep(list(integer()), 6L)
    names(found) <- c("row", "pattern", "literal", "consumed",
                      "literal_folded", "consumed_folded")
  }
  count <- tabulate(found$pattern, length(patterns$key))
  hit <- order(found$pattern)[
    sequence(count[at], (cumsum(count) - count + 1L)[at])
  ]
  pattern <- found$pattern[hit]
  # A body without a filled pattern has no patterns: then all are empty.
  of_pattern <- function(name) as.integer(patterns[[name]][pattern])
  c(lapply(found, `[`, hit), list(
    place = rep(place, count[at]), n_ops = of_pattern("n_ops"),
    n_lits = of_pattern("n_lits"), written = of_pattern("written")
  ))
}

# `hits` with the rules of an empty pattern at the places `empty`, under
# `empty_pattern = all`: each matches each of `n` rows and counts nothing.
rfc9309_add_empty_hits_v1 <- function(hits, empty, n) {
  more <- lapply(hits, function(of_hit) integer(length(empty) * n))
  more$row <- rep(seq_len(n), length(empty))
  more$place <- rep(empty, each = n)
  more$pattern <- rep(NA_integer_, length(empty) * n)
  hits <- Map(c, hits, more)
  lapply(hits, `[`, order(hits$place))
}

# Which units of a target or of patterns fire `rule_decoding` (an escape of
# an octet that needs none; read for patterns only), `reserved_class` (an
# escaped reserved octet, or a raw one other than `/`, `*` and `$` where
# `counted` is TRUE), `other_ascii` and `lone_percent`.
rfc9309_octet_triggers_v1 <- function(units, counted) {
  cls <- rfc9309_octet_class_v1(units$value)
  delimiter <- units$value %in% c(0x2FL, 0x2AL, 0x24L)
  list(
    rule_decoding = units$kind == 2L & cls == "unreserved",
    reserved_class = cls == "reserved" &
      (units$kind == 2L | (units$kind == 1L & counted & !delimiter)),
    other_ascii = cls == "other" & units$kind != 3L,
    lone_percent = units$kind == 3L
  )
}

# The `path_case` trigger (2.4's contract), for each row: whether folding letter
# case changes a match or its counts, or the tie keys as the decision reads
# them. The decision reads the keys only by asking whether an allow's key equals
# a disallow's, so the trigger fires when folding changes any such equality
# between two rules matched under both readings of `path_case`.
rfc9309_folding_matters_v1 <- function(stage, patterns) {
  hits <- stage$hits
  sensitive <- !is.na(hits$literal)
  insensitive <- !is.na(hits$literal_folded)
  both <- sensitive & insensitive
  moved <- !both
  moved[both] <- hits$literal[both] != hits$literal_folded[both] |
    hits$consumed[both] != hits$consumed_folded[both]
  out <- tabulate(hits$row[moved], stage$n) > 0L
  # Only a pattern that folding changes has two spellings of its keys.
  has <- function(is) tabulate(hits$row[is], stage$n) > 0L
  folds <- !is.na(hits$pattern)
  folds[folds] <- patterns$folds[hits$pattern[folds]]
  ask <- !out & has(both & hits$allow) & has(both & !hits$allow) &
    has(both & folds)
  hit <- which(both & ask[hits$row])
  if (length(hit) == 0L) {
    return(out)
  }
  row <- hits$row[hit]
  allow <- hits$allow[hit]
  # How many allow-disallow pairs of a row share an id. Counting them, instead
  # of comparing every allow with every disallow, keeps a file of many rules
  # from costing the product of the two.
  pairs <- function(...) {
    id <- paste(row, ..., sep = "\r")
    id <- match(id, id)
    disallows <- tabulate(id[!allow], length(id))[id]
    as.vector(rowsum(c(disallows * allow, numeric(stage$n)),
                     c(row, seq_len(stage$n))))
  }
  for (kind in c("identical", "same_set")) {
    as_written <- stage$tie_keys(hit, kind, FALSE)
    folded <- stage$tie_keys(hit, kind, TRUE)
    in_both <- pairs(as_written, folded)
    out <- out | pairs(as_written) != in_both | pairs(folded) != in_both
  }
  out
}

# --- Stage 4: the decision (4.6) ---------------------------------------------

# What the decision reads of a stage under one reading of `path_case`: the
# matches that count (`hit`) with their score under each reading of
# `specificity`, the best score of each row's allows and of its disallows, -Inf
# for none, and the triggers that follow from them.
rfc9309_sides_v1 <- function(stage, case) {
  rfc9309_memo_v1(stage$sides, case, function() {
    hits <- stage$hits
    counted <- if (case == "sensitive") c("literal", "consumed") else
      c("literal_folded", "consumed_folded")
    hit <- which(!is.na(hits[[counted[[1L]]]]))
    literal <- hits[[counted[[1L]]]][hit]
    score <- list(
      canonical_literal = literal, canonical_all = literal + hits$n_ops[hit],
      represented = hits$n_lits[hit], as_written = hits$written[hit],
      matched = hits[[counted[[2L]]]][hit]
    )
    allow <- hits$allow[hit]
    best <- function(is) {
      row <- hits$row[hit[is]]
      lapply(score, function(s) {
        out <- rep(-Inf, stage$n)
        # In ascending order, so the largest is written last.
        up <- order(s[is])
        out[row[up]] <- s[is][up]
        out
      })
    }
    allows <- best(allow)
    disallows <- best(!allow)
    contested <- allows[[1L]] > -Inf & disallows[[1L]] > -Inf
    # Whether the best allow and the best disallow count the same under any
    # reading of `specificity`.
    level <- Reduce(`|`, Map(`==`, allows, disallows))
    list(hit = hit, score = score, allows = allows, disallows = disallows,
         contested = contested, tie = contested & level)
  })
}

# The answers under the decision points, from the matches of one reading:
# whether each row is allowed, and the decision-stage triggers it fires.
rfc9309_decide_v1 <- function(stage, x) {
  side <- rfc9309_sides_v1(stage, x[["path_case"]])
  allows <- side$allows[[x[["specificity"]]]]
  disallows <- side$disallows[[x[["specificity"]]]]
  # A row that nothing matches has the same score twice, and is allowed.
  allow <- allows >= disallows
  tied <- which(side$contested & allows == disallows)
  if (length(tied) > 0L && x[["tie"]] != "allow_all") {
    allow[tied] <- rfc9309_tie_allows_v1(stage, side, tied, x)
  }
  allow[rfc9309_implicit_allow_v1(stage, x)] <- TRUE
  list(allow = allow, fired = rfc9309_point_sets_v1(list(
    specificity = side$contested, tie = side$tie,
    robots_txt_query = stage$robots_txt_query & side$disallows[[1L]] > -Inf
  )))
}

# The rows allowed whatever the rules say: the robots.txt file's own URL.
rfc9309_implicit_allow_v1 <- function(stage, x) {
  stage$robots_txt |
    (stage$robots_txt_query & x[["robots_txt_query"]] == "any_query")
}

# Whether an allow wins the tie with a disallow in the rows `tied`, under a
# reading of `tie` that asks for more than a tie: an allow and a disallow, both
# the most specific, with one key.
rfc9309_tie_allows_v1 <- function(stage, side, tied, x) {
  if (x[["tie"]] == "disallow_all") {
    return(rep(FALSE, length(tied)))
  }
  row <- stage$hits$row[side$hit]
  best <- side$allows[[x[["specificity"]]]]
  top <- which(row %in% tied &
                 side$score[[x[["specificity"]]]] == best[row])
  key <- stage$tie_keys(side$hit[top], sub("^allow_", "", x[["tie"]]),
                        x[["path_case"]] == "insensitive")
  key <- paste(row[top], key, sep = "\r")
  allow <- stage$hits$allow[side$hit[top]]
  tied %in% row[top][allow & key %in% key[!allow]]
}

# The reason of each row's answer (`allow`), and the place of the rule that
# decides, NA for none: of equally specific ones, the first in the file.
rfc9309_reasons_v1 <- function(stage, allow, x) {
  side <- rfc9309_sides_v1(stage, x[["path_case"]])
  best <- pmax(side$allows[[x[["specificity"]]]],
               side$disallows[[x[["specificity"]]]])
  implicit <- rfc9309_implicit_allow_v1(stage, x)
  reason <- ifelse(allow, "rule_allow", "rule_disallow")
  reason[best == -Inf] <- "default_allow"
  reason[implicit] <- "robots_txt_implicit_allow"
  row <- stage$hits$row[side$hit]
  top <- which(side$score[[x[["specificity"]]]] == best[row] &
                 stage$hits$allow[side$hit] == allow[row] & !implicit[row])
  list(reason = reason,
       place = stage$hits$place[side$hit[top]][
         match(seq_len(stage$n), row[top])
       ])
}

# --- One evaluation, and the basis (2.4) -------------------------------------

# A set of points as one number, a bit for each in register order, so that the
# sets of many rows are a vector of integers.
rfc9309_point_set_v1 <- function(points) {
  as.integer(sum(2^(match(points, rfc9309_enumerated_points_v1()) - 1)))
}

# The set of each row: `is` has a logical vector over the rows for each point.
rfc9309_point_sets_v1 <- function(is) {
  Reduce(`+`, Map(function(rows, point) rows * rfc9309_point_set_v1(point),
                  is, names(is)))
}

# The points of one set, in register order.
rfc9309_points_in_v1 <- function(set) {
  points <- rfc9309_enumerated_points_v1()
  points[bitwAnd(set, as.integer(2^(seq_along(points) - 1))) > 0L]
}

# A body's context: the body read under `p`'s limit and the stage cache
# every row of that body shares. The line and group stages read the body
# alone, and the select stage the body and the token, so a body's rows
# compute each once per reading of the points they read (and per token).
# Only what reads no target lives here.
rfc9309_body_context_v1 <- function(body) {
  shared <- new.env(parent = emptyenv())
  shared$body <- rfc9309_window_v1(body)
  shared$over_limit <- length(body) > rfc9309_parse_limit_v1()
  shared$cache <- new.env(parent = emptyenv())
  shared
}

# The rows of one body and one token, each with a request target of its own:
# the body's context, the targets' units, a cache for what reads the targets
# alone, and the work of each row's rule matches so far.
rfc9309_batch_v1 <- function(shared, targets, token) {
  batch <- new.env(parent = emptyenv())
  batch$body <- shared$body
  batch$cache <- shared$cache
  batch$token <- token
  batch$units <- rfc9309_target_units_v1(targets)
  batch$row_cache <- new.env(parent = emptyenv())
  batch$work <- numeric(length(targets))
  batch
}

# Rows of a batch that have been evaluated under the same readings, in the same
# order, and what is known of them: the points of the closure so far, in the
# order they fired, the evaluations, the match stages, and the matches of each
# pattern (rfc9309_known_matches_v1()).
rfc9309_group_v1 <- function(rows, points = character(), known = list(),
                             evaluations = list()) {
  group <- new.env(parent = emptyenv())
  group$rows <- rows
  group$points <- points
  group$known <- known
  group$evaluations <- evaluations
  group$stages <- new.env(parent = emptyenv())
  group
}

# The rows of `group` where `keep` is TRUE, as a group of their own.
rfc9309_pick_rows_v1 <- function(group, keep, points = group$points) {
  if (all(keep)) {
    group$points <- points
    return(group)
  }
  rows <- group$rows[keep]
  rfc9309_group_v1(
    rows, points,
    lapply(group$known, function(known) {
      own <- known$hits$row %in% rows
      known$hits <- lapply(known$hits, `[`, own)
      known
    }),
    lapply(group$evaluations, lapply, `[`, keep)
  )
}

rfc9309_stage_keys_v1 <- function() {
  lines <- c("encoding", "bom", "nul", "final_line")
  groups <- c(lines, "misspelling", "ua_value", "pattern_ws", "del_octet",
              "slashless_star", "slashless_other", "inner_dollar",
              "refused_rule")
  select <- c(groups, "pre_group_rule", "wildcard_groups")
  # And the rules themselves, by rfc9309_rule_set_v1().
  matches <- c("empty_pattern", "inner_dollar", "rule_decoding",
               "reserved_class", "other_ascii", "lone_percent", "star_unit")
  list(lines = lines, groups = groups, select = select, matches = matches)
}

# A cache key short enough for an environment, whose names are limited to
# 10,000 bytes: a longer key (a long target or pattern) is replaced by its
# index in the cache's table of long keys. `cache` is the environment the
# key is for (a body's cache or a row's).
rfc9309_cache_key_v1 <- function(cache, key) {
  if (nchar(key, type = "bytes") <= 1000L) {
    return(key)
  }
  long <- cache[[".long"]]
  id <- match(key, long)
  if (is.na(id)) {
    long <- c(long, key)
    id <- length(long)
    assign(".long", long, envir = cache)
  }
  paste0("long:", id)
}

# A value of the cache environment `cache` under `key`, computed once.
rfc9309_memo_v1 <- function(cache, key, compute) {
  key <- rfc9309_cache_key_v1(cache, key)
  hit <- cache[[key]]
  if (!is.null(hit)) {
    return(hit)
  }
  value <- compute()
  assign(key, value, envir = cache)
  value
}

# A stage's value under the readings `x[keys]`, in the cache environment
# `cache`; `scope` names the row input beyond the body that a body-cache
# stage reads (the token).
rfc9309_cached_v1 <- function(cache, stage, x, keys, compute, scope = "") {
  key <- paste0(stage, ":", scope, ":", paste(x[keys], collapse = "|"))
  rfc9309_memo_v1(cache, key, compute)
}

# Evaluate one complete reading `x` (a named character vector over the
# enumerated points) for the rows of `group`, from the body bytes up. Returns
# whether each row is allowed, and the points it fires (a set of points).
rfc9309_evaluate_v1 <- function(batch, group, x) {
  # The whole evaluation is kept too: a later round of the closure asks for it
  # again.
  full <- paste(x, collapse = "|")
  done <- group$evaluations[[full]]
  if (is.null(done)) {
    read <- rfc9309_stages_v1(batch, group, x)
    done <- rfc9309_decide_v1(read$matches, x)
    done$fired <- bitwOr(bitwOr(read$fired, read$matches$fired), done$fired)
    group$evaluations[[full]] <- done
  }
  done
}

# The stages before the decision under `x`, for the rows of `group`: the
# `selected` rules, their `matches`, and the points the body fires. The line,
# group and select stages are the body's.
rfc9309_stages_v1 <- function(batch, group, x) {
  cache <- batch$cache
  keys <- rfc9309_stage_keys_v1()
  selected <- rfc9309_cached_v1(cache, "select", x, keys$select, function() {
    lines <- rfc9309_cached_v1(cache, "lines", x, keys$lines, function() {
      rfc9309_stage_lines_v1(batch$body, x)
    })
    # The reading-free parse of the lines, once per line-stage reading.
    pre <- rfc9309_cached_v1(cache, "pre", x, keys$lines, function() {
      rfc9309_preparse_v1(lines$lines)
    })
    classes <- rfc9309_cached_v1(cache, "classes", x, keys$lines, function() {
      list(at = rfc9309_line_classes_v1(lines$malformed, pre),
           read = new.env(parent = emptyenv()))
    })
    groups <- rfc9309_cached_v1(cache, "groups", x, keys$groups, function() {
      rfc9309_group_lines_v1(pre, lines$malformed, classes$at, x, classes$read)
    })
    out <- rfc9309_select_v1(groups, batch$token, x)
    fired <- c(lines$triggers, groups$triggers, out$triggers)
    out$fired <- rfc9309_point_set_v1(names(fired)[fired])
    out$set <- rfc9309_rule_set_v1(cache, out)
    out
  }, scope = batch$token)
  matches <- rfc9309_cached_v1(group$stages, "matches", x, keys$matches,
                               function() {
    rfc9309_stage_matches_v1(selected, batch, group, x)
  }, scope = selected$set)
  list(selected = selected, matches = matches, fired = selected$fired)
}

# The number of a set of selected rules among those the body has given. Most
# readings of the first stages select the same rules, which then match alike.
rfc9309_rule_set_v1 <- function(cache, selected) {
  same <- c("key", "allow", "rules")
  known <- cache[[".rules"]]
  for (k in seq_along(known)) {
    if (identical(known[[k]], selected[same])) {
      return(k)
    }
  }
  assign(".rules", c(known, list(selected[same])), envir = cache)
  length(known) + 1L
}

# The answers under one reading for the rows of `group`: whether each is
# allowed, why, the record of the rule that decides, NULL for none, and the
# token of the group it is in.
rfc9309_answers_v1 <- function(batch, group, x) {
  read <- rfc9309_stages_v1(batch, group, x)
  allow <- rfc9309_evaluate_v1(batch, group, x)$allow
  why <- rfc9309_reasons_v1(read$matches, allow, x)
  rule <- vector("list", length(allow))
  decided <- !is.na(why$place)
  rule[decided] <- read$selected$rules[why$place[decided]]
  list(allow = allow, reason = why$reason, rule = rule,
       group_token = rep(read$selected$group_token, length(allow)))
}

# The answers under the reading `p` alone, for targets of one body and token.
rfc9309_answers_at_p_v1 <- function(shared, targets, token) {
  rfc9309_answers_v1(rfc9309_batch_v1(shared, targets, token),
                     rfc9309_group_v1(seq_along(targets)),
                     rfc9309_reading_p_v1())
}

# Every combination of the readings of `points`, every other point at `p`: the
# readings themselves (`x`, a list of named character vectors), whether each is
# in R, every point at a reading in its R (`in_r`), and for each point the
# combination that differs from it at that point alone, which has the point's
# first reading (`base`, a list of numbers).
rfc9309_combinations_v1 <- function(points) {
  base <- rfc9309_reading_p_v1()
  if (length(points) == 0L) {
    return(list(x = list(base), in_r = TRUE, base = list()))
  }
  register <- rfc9309_variant_points_v1()[points]
  readings <- lapply(register, `[[`, "readings")
  grid <- expand.grid(readings, stringsAsFactors = FALSE,
                      KEEP.OUT.ATTRS = FALSE)
  number <- seq_len(nrow(grid))
  step <- cumprod(c(1L, lengths(readings)))[seq_along(points)]
  text <- as.matrix(grid)
  list(
    x = lapply(number, function(k) {
      base[points] <- text[k, ]
      base
    }),
    in_r = Reduce(`&`, Map(function(reading, point) reading %in% point$in_r,
                           grid, register)),
    base = Map(function(reading, all, step) {
      number - (match(reading, all) - 1L) * step
    }, grid, readings, step)
  )
}

# The basis (2.1) of each row from its answers under a set of combinations, a
# column each, `d` being `p`'s answers; and the points that changed the answer,
# NA for `required`. A point is listed when two combinations that differ at that
# point alone give different answers.
rfc9309_basis_v1 <- function(d, answers, combinations) {
  same <- answers == d
  in_r <- rowSums(!same[, combinations$in_r, drop = FALSE]) == 0
  required <- rowSums(!same) == 0
  basis <- ifelse(in_r, "recommended", "choice")
  basis[required] <- "required"
  moved <- lapply(combinations$base, function(base) {
    rowSums(answers != answers[, base, drop = FALSE]) > 0
  })
  points <- rep(NA_character_, length(d))
  points[!required] <- rfc9309_points_text_v1(
    if (length(moved) > 0L) rfc9309_point_sets_v1(moved)[!required]
  )
  list(basis = basis, points = points)
}

# Sets of points as `rfc9309_basis_points` lists them, in register order, with
# the marker `more` last.
rfc9309_points_text_v1 <- function(sets, more = NULL) {
  known <- unique(sets)
  text <- vapply(known, function(set) {
    paste(c(rfc9309_points_in_v1(set), more), collapse = "; ")
  }, character(1L))
  text[match(sets, known)]
}

# `rfc9309_basis_points` with `parse_limit` added, in register order (a cut
# body, 4.3), the marker `closure_limit` kept last. Vectorized; NA reads as
# no points.
rfc9309_with_parse_limit_v1 <- function(points) {
  order <- names(rfc9309_variant_points_v1())
  vapply(points, function(p) {
    ids <- if (is.na(p)) character() else strsplit(p, "; ", fixed = TRUE)[[1L]]
    ids <- union(ids, "parse_limit")
    paste(ids[order(match(ids, order))], collapse = "; ")
  }, character(1L), USE.NAMES = FALSE)
}

# The evaluation ceiling `C` (2.4, amendment of 2026-12-05): the most
# distinct combinations one row's closure may evaluate, `p`'s among them.
# Chosen by measurement within 512 to 4,096: a full grid of combinations
# costs about 1.6 ms an evaluation on a 110-line body and 5 to 7 ms on a
# 420-line one when line-stage points vary, so 512 (0.8 s on the first) is
# the only power of two in the range near a second; the 420-line worst case
# takes about 3 s at it.
rfc9309_closure_ceiling_v1 <- function() {
  512L
}

# The work limit `W` (2.4, amendment of 2026-12-25): once a row's rule
# matches have cost more than this, its closure evaluates no further
# combination. The ceiling bounds the number of evaluations, this what they
# cost, which a hostile file sets. It counts work and not time
# (rfc9309_rule_matches_v1()), so a row's answer depends on no machine. A
# unit is about 100 ns.
rfc9309_work_limit_v1 <- function() {
  1e8
}

# One round of the closure for the rows of `group`: every combination over its
# points `T`, which holds every earlier round's (each new point at `p`), so
# after it the rows have made exactly the product of the readings counts over
# `T` distinct evaluations. `T` only grows: once that product passes `ceiling` the
# closure cannot finish within it, and a row stops before evaluating further. A
# row also stops where its work passes `work_limit` before the last combination.
# A round of `p` alone is already evaluated and always finishes.
#
# Returns the rows that stopped (`limited`), those whose points grew no more
# (`done`) with their basis, and groups of the others, by the points that fired.
rfc9309_closure_round_v1 <- function(batch, group, d, ceiling, work_limit) {
  points <- rfc9309_variant_points_v1()[group$points]
  if (prod(lengths(lapply(points, `[[`, "readings"))) > ceiling) {
    return(list(limited = group$rows))
  }
  combinations <- rfc9309_combinations_v1(group$points)
  size <- length(combinations$x)
  answers <- matrix(FALSE, length(group$rows), size)
  fired <- integer(length(group$rows))
  limited <- integer()
  for (k in seq_len(size)) {
    on <- size == 1L | batch$work[group$rows] <= work_limit
    if (!all(on)) {
      limited <- c(limited, group$rows[!on])
      group <- rfc9309_pick_rows_v1(group, on)
      answers <- answers[on, , drop = FALSE]
      fired <- fired[on]
      if (!any(on)) break
    }
    found <- rfc9309_evaluate_v1(batch, group, combinations$x[[k]])
    answers[, k] <- found$allow
    fired <- bitwOr(fired, found$fired)
  }
  before <- rfc9309_point_set_v1(group$points)
  done <- bitwOr(fired, before) == before
  list(
    limited = limited, done = group$rows[done],
    basis = rfc9309_basis_v1(d[group$rows[done]],
                             answers[done, , drop = FALSE], combinations),
    open = rfc9309_split_group_v1(group, fired, !done)
  )
}

# The rows of `group` where `keep` is TRUE, a group for each set of points they
# fired. New points join the group's in register order.
rfc9309_split_group_v1 <- function(group, fired, keep = TRUE) {
  sets <- unique(fired[keep])
  lapply(sets, function(set) {
    rfc9309_pick_rows_v1(group, keep & fired == set,
                         union(group$points, rfc9309_points_in_v1(set)))
  })
}

# The answers of several request targets for one body and token: the answer
# under `p` (rfc9309_answers_v1()), the basis with its points, and the closed
# set of points (2.4). Every row gets what it gets alone. `ceiling` is `C` and
# `work_limit` is `W`.
rfc9309_rows_v1 <- function(shared, targets, token,
                            ceiling = rfc9309_closure_ceiling_v1(),
                            work_limit = rfc9309_work_limit_v1()) {
  batch <- rfc9309_batch_v1(shared, targets, token)
  all_rows <- rfc9309_group_v1(seq_along(targets))
  p <- rfc9309_reading_p_v1()
  out <- rfc9309_answers_v1(batch, all_rows, p)
  out$basis <- out$basis_points <- character(length(targets))
  out$closed <- integer(length(targets))
  open <- rfc9309_split_group_v1(
    all_rows, rfc9309_evaluate_v1(batch, all_rows, p)$fired
  )
  while (length(open) > 0L) {
    group <- open[[1L]]
    round <- rfc9309_closure_round_v1(batch, group, out$allow, ceiling,
                                      work_limit)
    closed <- rfc9309_point_set_v1(group$points)
    out$closed[c(round$limited, round$done)] <- closed
    # The stronger basis was not established: `choice`, with the points found so
    # far and the marker, always last.
    out$basis[round$limited] <- "choice"
    out$basis_points[round$limited] <- rfc9309_points_text_v1(closed,
                                                              "closure_limit")
    out$basis[round$done] <- round$basis$basis
    out$basis_points[round$done] <- round$basis$points
    open <- c(open[-1L], round$open)
  }
  if (shared$over_limit) {
    # Conservative parse_limit (4.3): a body past the limit is `choice`.
    out$basis[] <- "choice"
    out$basis_points <- rfc9309_with_parse_limit_v1(out$basis_points)
  }
  out
}

# --- The adapter -------------------------------------------------------------

# A rule value's bytes as text, marked UTF-8 (under `p` a line with an
# invalid UTF-8 sequence is skipped, so a deciding value is valid UTF-8).
rfc9309_value_text_v1 <- function(value) {
  text <- rawToChar(value)
  Encoding(text) <- "UTF-8"
  text
}

# How many targets of one body are worked out together. What they need at once
# grows with their number times the rules', so a long file gets fewer.
rfc9309_batch_size_v1 <- function(body) {
  max(1L, min(5000L, 2000000L %/% (length(body) %/% 10L + 1L)))
}

# The rfc9309 matcher adapter, registered in engine_matcher_registry_v1().
# One batch interface, `callable(bodies, urls, product_tokens)`, as every
# adapter. A row's answer and basis follow from its body, its token and its
# request target (section 2.4), so each different combination of the three is
# worked out once, and those of one body and token together. Every row is
# `evaluated`: the reader always decides (section 7). The frame carries
# `group_token`, `rfc9309_basis` and `rfc9309_basis_points`, which the
# evaluator copies into the results.
match_rfc9309_v1 <- function(bodies, urls, product_tokens) {
  n <- length(bodies)
  urls <- rep(urls, length.out = n)
  product_tokens <- rep(product_tokens, length.out = n)
  groups <- matcher_body_groups_v1(bodies)
  shared <- lapply(groups$distinct_bodies, rfc9309_body_context_v1)
  # URLs of many hosts can share a target.
  own_urls <- unique(urls)
  targets <- rfc9309_request_targets_v1(own_urls)[match(urls, own_urls)]
  row <- data.frame(body = groups$body_index,
                    token = match(product_tokens, product_tokens),
                    target = match(targets, targets))
  distinct <- which(!duplicated(row))
  of_batch <- paste(row$body, row$token)[distinct]
  parts <- lapply(split(distinct, match(of_batch, of_batch)), function(at) {
    own <- shared[[row$body[[at[[1L]]]]]]
    size <- rfc9309_batch_size_v1(own$body)
    lapply(split(at, (seq_along(at) - 1L) %/% size), function(some) {
      c(list(at = some),
        rfc9309_rows_v1(own, targets[some], product_tokens[[at[[1L]]]]))
    })
  })
  parts <- unname(unlist(parts, recursive = FALSE))
  id <- do.call(paste, row)
  answered <- match(id, id[unlist(lapply(parts, `[[`, "at"))])
  field <- function(name) unlist(lapply(parts, `[[`, name))[answered]
  rule <- do.call(c, lapply(parts, `[[`, "rule"))
  of_rule <- function(name, none) {
    values <- vapply(rule, function(r) {
      if (is.null(r)) none else r[[name]]
    }, none)
    values[answered]
  }
  value <- lapply(rule, `[[`, "value")
  text <- vapply(value, function(v) {
    if (is.null(v)) NA_character_ else rfc9309_value_text_v1(v)
  }, character(1L))
  body_field <- function(f, type) vapply(shared, f, type)[groups$body_index]
  out <- data.frame(
    group_token = field("group_token"),
    matcher_status = rep("evaluated", n),
    url_decision = ifelse(field("allow"), "allow", "disallow"),
    reason = field("reason"),
    matched_line = of_rule("line", NA_integer_),
    matched_rule_type = of_rule("type", "none"),
    matched_rule_value = text[answered],
    matcher_input_bytes = body_field(function(s) length(s$body), integer(1L)),
    matcher_body_truncated = body_field(function(s) s$over_limit, logical(1L)),
    error_stage = rep(NA_character_, n),
    error_class = rep(NA_character_, n),
    error_message = rep(NA_character_, n),
    rfc9309_basis = field("basis"),
    rfc9309_basis_points = field("basis_points"),
    stringsAsFactors = FALSE
  )
  out$matched_rule_value_raw <- value[answered]
  out
}
