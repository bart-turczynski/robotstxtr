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
# the stages that read the body and the token alone, and a cache per row for
# the stages that read the target, dropped when the row finishes. Entries are
# keyed by the exact readings each stage depends on (the line stage by
# `encoding`, `bom`, `nul` and `final_line`, and so on) and by the token and
# target of the stages that read them, so a stage is computed once per
# distinct input and never reused for an input that differs in anything that
# stage reads.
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

# The path and query of `url` as bytes: from the first `/` after the
# authority, or the first `/` with no authority; the fragment dropped; an
# empty path read as `/`.
rfc9309_request_target_v1 <- function(url) {
  b <- charToRaw(url_native_as_utf8_v1(url))
  v <- as.integer(b)
  n <- length(v)
  start <- 1L
  scheme <- regexpr("^[A-Za-z][A-Za-z0-9+.-]*://", rawToChar(b[v < 0x80L]),
                    useBytes = TRUE)
  rest <- if (n > 0L) {
    authority <- 0L
    if (scheme > 0L) {
      authority <- attr(scheme, "match.length") + 1L
      ends <- which(v %in% c(0x2FL, 0x3FL, 0x23L))
      ends <- ends[ends >= authority]
      start <- if (length(ends) > 0L) ends[[1L]] else n + 1L
    } else {
      slash <- which(v == 0x2FL)
      start <- if (length(slash) > 0L) slash[[1L]] else n + 1L
    }
    if (start <= n) b[start:n] else raw(0)
  } else {
    raw(0)
  }
  hash <- which(rest == as.raw(0x23))
  if (length(hash) > 0L) {
    rest <- rest[seq_len(hash[[1L]] - 1L)]
  }
  if (length(rest) == 0L || rest[[1L]] != as.raw(0x2F)) {
    rest <- c(as.raw(0x2F), rest)
  }
  rest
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

# The canonical target under one reading: its text, its octets as written and
# folded, whether folding changes any, the component and unit start of each,
# and its trigger-relevant facts.
rfc9309_canonical_target_v1 <- function(target_units, x) {
  kind <- target_units$kind
  value <- target_units$value
  n <- length(kind)
  sep <- which(kind == 1L & value == 0x3FL)
  sep <- if (length(sep) > 0L) sep[[1L]] else n + 1L
  comps <- rep("query", n)
  comps[seq_len(n) == sep] <- "sep"
  comps[seq_len(n) < sep] <- "path"
  forms <- character(n)
  # A raw unreserved octet is itself under every reading; only the others
  # go through the class rules one by one.
  plain <- kind == 1L & rfc9309_octet_class_v1(value) == "unreserved"
  forms[plain] <- intToUtf8(value[plain], multiple = TRUE)
  for (k in which(!plain)) {
    forms[[k]] <- rfc9309_unit_form_v1(kind[[k]], value[[k]], "target",
                                       comps[[k]], x)
  }
  widths <- nchar(forms, type = "bytes")
  string <- paste(forms, collapse = "")
  folded <- rfc9309_fold_v1(string)
  list(
    string = string,
    octets = charToRaw(string),
    folded = charToRaw(folded),
    folds = folded != string,
    comp = rep(comps, widths),
    bound = c(rep(rep(c(TRUE, FALSE), length(widths)),
                  as.vector(rbind(rep(1L, length(widths)), widths - 1L))),
              TRUE),
    has_query = sep <= n
  )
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

# Match one rule's tokens against the canonical target from its first
# octet (3.2, step 4). Returns NULL when it does not match, else the largest
# literal-octet count over its matches and the largest number of target
# octets a match consumed.
#
# One pass over the pattern keeps every position a match can have reached:
# `at`, the octets a next literal could start at, in ascending order, and
# `count`, the largest literal-octet count that ends before each. An octet of
# the pattern costs a few vector operations over the target at most, so the
# cost grows with the rule's length times the target's, however its `*` are
# placed.
#
# Each step adds what it costs to `tally$work`, in the work limit's unit
# (rfc9309_work_limit_v1()): a fixed part, and one for each position it
# handles. The parts are measured. Counting here, where the work is done,
# leaves out nothing a rule can make the matcher do.
rfc9309_match_v1 <- function(tokens, target, x, fold, tally) {
  octets <- if (fold) target$folded else target$octets
  end <- length(octets) + 1L
  unit <- x[["star_unit"]] == "unit"
  op <- tokens$op
  forms <- tokens$forms
  if (fold) forms[] <- rfc9309_fold_v1(forms)
  at <- 1L
  count <- 0
  # A `*` right after another adds nothing.
  for (k in which(op != "star" | c("", op[-length(op)]) != "star")) {
    tally$work <- tally$work + 50
    if (op[[k]] == "star") {
      # Every position from the first one on, with the largest count before it.
      first <- at[[1L]]
      tally$work <- tally$work + 100 + (end - first + 1L) / 5
      reached <- rep(-Inf, end - first + 1L)
      reached[at - first + 1L] <- count
      at <- first:end
      count <- cummax(reached)
      if (unit) {
        whole <- target$bound[at]
        at <- at[whole]
        count <- count[whole]
      }
    } else if (op[[k]] == "end") {
      count <- count[at == end]
      at <- at[at == end]
    } else {
      reached <- rfc9309_step_literal_v1(at, count, forms[k, ], octets,
                                         target, tally)
      at <- reached$at
      count <- reached$count
    }
    if (length(at) == 0L) {
      return(NULL)
    }
  }
  list(literal = max(count), consumed = max(at) - 1L)
}

# The positions and counts of rfc9309_match_v1() after one more literal
# token. `forms` is the token's form at each component; a form is compared
# where the target's octet at that position is of its component.
rfc9309_step_literal_v1 <- function(at, count, forms, octets, target, tally) {
  comps <- "path"
  if (forms[[1L]] != forms[[2L]] || forms[[1L]] != forms[[3L]]) {
    tally$work <- tally$work + 50 + length(at) / 5
    comps <- unique(target$comp[at[at <= length(octets)]])
  }
  if (length(comps) == 0L) {
    return(list(at = integer(), count = numeric()))
  }
  if (length(comps) == 1L) {
    form <- charToRaw(forms[[comps]])
    width <- length(form)
    hit <- rfc9309_literal_hits_v1(at, form, width, octets, tally)
    return(list(at = at[hit] + width, count = count[hit] + width))
  }
  # A form here is one octet or one escape, and the raw `?` between the path
  # and the query is part of no escape. So no match spans two components, and
  # the positions stay in order without sorting.
  ends <- integer()
  counts <- numeric()
  for (comp in comps) {
    form <- charToRaw(forms[[comp]])
    width <- length(form)
    tally$work <- tally$work + 100 + length(at) / 5
    here <- which(at <= length(octets) & target$comp[at] == comp)
    hit <- here[rfc9309_literal_hits_v1(at[here], form, width, octets, tally)]
    ends <- c(ends, at[hit] + width)
    counts <- c(counts, count[hit] + width)
  }
  list(at = ends, count = counts)
}

# Which of the positions `at` the octets `form`, `width` of them, start at.
# As in Google's matcher, each octet of the form is compared at the positions
# still left; the last position left, the only one in a rule with no `*`
# before the literal, is compared in one step.
rfc9309_literal_hits_v1 <- function(at, form, width, octets, tally) {
  tally$work <- tally$work + 50 + length(at) / 5
  hit <- which(at + width - 1L <= length(octets))
  k <- 1L
  while (length(hit) > 1L && k <= width) {
    tally$work <- tally$work + 10 + length(hit) / 5
    hit <- hit[octets[at[hit] + k - 1L] == form[[k]]]
    k <- k + 1L
  }
  if (length(hit) == 1L && k <= width) {
    from <- at[[hit]] - 1L
    if (any(octets[from + k:width] != form[k:width])) hit <- integer()
  }
  hit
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

# Stage 3 under one reading: the selected rules that match the target under
# either `path_case` reading, with their counts per `specificity` reading and
# their tie keys (rfc9309_match_table_v1()), and the match-stage triggers.
# `cache` is an environment of one row (one target): it keeps the target and
# each rule's match per reading of the points they read, so that each is
# computed once.
rfc9309_stage_matches_v1 <- function(selected, target_units, x,
                                     cache = new.env(parent = emptyenv())) {
  target <- rfc9309_memo_v1(
    cache,
    paste(c("target",
            x[c("reserved_class", "other_ascii", "lone_percent")]),
          collapse = "|"),
    function() rfc9309_canonical_target_v1(target_units, x)
  )
  trig <- rfc9309_target_triggers_v1(target_units, target$has_query)
  # An empty pattern's key says so: no length as written, and no octets.
  empty <- selected$key == "0"
  trig[["empty_pattern"]] <- any(empty)
  from <- which(!empty)
  table <- rfc9309_match_table_v1(list())
  if (length(from) > 0L) {
    found <- rfc9309_known_matches_v1(selected$rules[from],
                                      selected$key[from], target, x, cache)
    fired <- names(which(colSums(found$triggers) > 0))
    trig[fired] <- TRUE
    table <- found$table
  }
  if (any(empty) && x[["empty_pattern"]] == "all") {
    from <- c(from, which(empty))
    table <- rfc9309_bind_tables_v1(
      table, rfc9309_match_table_v1(rep(list(rfc9309_empty_match_v1()),
                                        sum(empty)))
    )
  }
  hit <- !is.na(table$sensitive[, 1L]) | !is.na(table$insensitive[, 1L])
  # In file order, so that the first of equal rules decides.
  hit <- which(hit)[order(from[hit])]
  table <- rfc9309_table_rows_v1(table, hit)
  allow <- selected$allow[from[hit]]
  if (rfc9309_fold_moves_ties_v1(table, allow)) trig[["path_case"]] <- TRUE
  list(rules = selected$rules[from[hit]], allow = allow, table = table,
       target = target$string, triggers = trig)
}

# Matches as four matrices with a row for each: the counts under each
# `path_case` reading, NA where the rule does not match, and the tie keys.
rfc9309_match_table_v1 <- function(match) {
  counts <- c("canonical_literal", "canonical_all", "represented",
              "as_written", "matched")
  keys <- c("identical", "same_set")
  rows <- function(field, columns, none) {
    out <- matrix(none, length(match), length(columns),
                  dimnames = list(NULL, columns))
    has <- !vapply(match, function(m) is.null(m[[field]]), logical(1L))
    for (column in columns) {
      out[has, column] <- vapply(match[has], function(m) m[[field]][[column]],
                                 none)
    }
    out
  }
  list(sensitive = rows("sensitive", counts, NA_real_),
       insensitive = rows("insensitive", counts, NA_real_),
       keys_sensitive = rows("keys_sensitive", keys, NA_character_),
       keys_insensitive = rows("keys_insensitive", keys, NA_character_))
}

rfc9309_table_rows_v1 <- function(table, at) {
  lapply(table, function(m) m[at, , drop = FALSE])
}

rfc9309_bind_tables_v1 <- function(a, b) {
  Map(rbind, a, b)
}

# The matches of `rules`, whose patterns are not empty, as a table, and a row
# of triggers for each. A rule's match is computed once per pattern (its
# `key`) and reading of the points it reads. The names in `cache` name no
# target and no pattern: they are symbols, which R never frees, so one per URL
# or rule would grow the session.
rfc9309_known_matches_v1 <- function(rules, key, target, x, cache) {
  scope <- paste(c("rules",
                   x[c("inner_dollar", "other_ascii", "lone_percent",
                       "rule_decoding", "reserved_class", "star_unit")]),
                 collapse = "|")
  known <- cache[[scope]]
  new <- !duplicated(key) & !key %in% known$key
  if (any(new)) {
    found <- rfc9309_rule_matches_v1(rules[new], target, x)
    table <- rfc9309_match_table_v1(found$match)
    known <- list(
      key = c(known$key, key[new]),
      table = if (is.null(known)) table else
        rfc9309_bind_tables_v1(known$table, table),
      triggers = rbind(known$triggers, found$triggers)
    )
    assign(scope, known, envir = cache)
    assign("work", rfc9309_row_work_v1(cache) + found$work, envir = cache)
  }
  at <- match(key, known$key)
  list(table = rfc9309_table_rows_v1(known$table, at),
       triggers = known$triggers[at, , drop = FALSE])
}

# The work of the rule matches a row has made so far, by its own cache.
rfc9309_row_work_v1 <- function(row_cache) {
  if (is.null(row_cache[["work"]])) 0 else row_cache[["work"]]
}

# The match-stage triggers before any rule is read: those the target's own
# octets fire.
rfc9309_target_triggers_v1 <- function(target_units, has_query) {
  kind <- target_units$kind
  sep <- which(kind == 1L & target_units$value == 0x3FL)
  in_path <- if (length(sep) > 0L) seq_along(kind) < sep[[1L]] else
    rep(TRUE, length(kind))
  octets <- rfc9309_octet_triggers_v1(target_units, in_path)
  c(empty_pattern = FALSE, rule_decoding = FALSE,
    reserved_class = has_query || any(octets$reserved_class),
    other_ascii = any(octets$other_ascii),
    lone_percent = any(octets$lone_percent), star_unit = FALSE,
    path_case = FALSE)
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

# The match of a rule with an empty pattern under `empty_pattern = all`: it
# matches every target and counts nothing.
rfc9309_empty_match_v1 <- function() {
  counts <- c(canonical_literal = 0, canonical_all = 0,
              represented = 0, as_written = 0, matched = 0)
  keys <- list(identical = "", same_set = "")
  list(sensitive = counts, insensitive = counts,
       keys_sensitive = keys, keys_insensitive = keys)
}

# The rest of the `path_case` trigger (2.4's contract): whether folding
# changes the tie keys as the decision reads them. A rule matched under one
# `path_case` reading only has already fired the trigger by its counts; for
# the rules matched under both, the decision reads the keys only by asking
# whether an allow's key equals a disallow's, so the trigger fires when
# folding changes any such equality.
rfc9309_fold_moves_ties_v1 <- function(table, allow) {
  both <- !is.na(table$sensitive[, 1L]) & !is.na(table$insensitive[, 1L])
  allow <- allow[both]
  if (!any(allow) || all(allow)) {
    return(FALSE)
  }
  # How many allow-disallow pairs share an id. Counting them, instead of
  # comparing every allow with every disallow, keeps a file of many rules
  # from costing the product of the two.
  pairs <- function(id) {
    sum(as.numeric(tabulate(id[!allow], length(id))[id[allow]]))
  }
  for (kind in c("identical", "same_set")) {
    ids <- lapply(c("keys_sensitive", "keys_insensitive"), function(case) {
      keys <- table[[case]][both, kind]
      match(keys, keys)
    })
    same <- paste(ids[[1L]], ids[[2L]])
    if (any(vapply(ids, pairs, 1) != pairs(match(same, same)))) {
      return(TRUE)
    }
  }
  FALSE
}

# The matches of `rules`, whose patterns are not empty, against the canonical
# target: for each its counts under each `path_case` reading (NULL where it
# does not match) and its tie keys, or NULL where it matches under neither;
# a row of the triggers it fires; and the `work` of all of them. It reads the
# patterns, their lengths as written, the target and the points
# `inner_dollar`, `other_ascii`, `lone_percent`, `rule_decoding`,
# `reserved_class` and `star_unit`, and nothing else.
#
# A file can hold tens of thousands of rules, and a row can read it under
# dozens of readings. So all patterns are split into tokens together, and only
# a rule that could match is matched by itself.
rfc9309_rule_matches_v1 <- function(rules, target, x) {
  units <- rfc9309_pattern_units_v1(lapply(rules, `[[`, "pattern"))
  tokens <- rfc9309_unit_tokens_v1(units, x)
  n <- length(rules)
  per_rule <- function(rule) tabulate(rule, n)
  octets <- rfc9309_octet_triggers_v1(units, TRUE)
  size <- per_rule(tokens$rule)
  first <- cumsum(size) - size + 1L
  lit <- tokens$op == "lit"
  folds <- rowSums(rfc9309_fold_v1(tokens$forms) != tokens$forms) > 0
  facts <- list(
    folds = per_rule(tokens$rule[folds]) > 0L | target$folds,
    n_ops = per_rule(tokens$rule[!lit]),
    n_lits = per_rule(rep(tokens$rule[lit], tokens$n[lit])),
    written = vapply(rules, `[[`, integer(1L), "written")
  )
  match <- vector("list", n)
  path_case <- logical(n)
  filter <- rfc9309_may_match_v1(tokens, size, target)
  tally <- new.env(parent = emptyenv())
  tally$work <- filter$work
  for (k in which(filter$pass)) {
    at <- seq.int(first[[k]], length.out = size[[k]])
    m <- rfc9309_rule_match_v1(
      list(op = tokens$op[at], forms = tokens$forms[at, , drop = FALSE]),
      target, x, lapply(facts, `[[`, k), tally
    )
    if (is.null(m)) next
    match[[k]] <- m
    path_case[[k]] <- !identical(m$sensitive, m$insensitive)
  }
  list(match = match, work = tally$work, triggers = cbind(
    rule_decoding = per_rule(units$rule[octets$rule_decoding]) > 0L,
    reserved_class = per_rule(units$rule[octets$reserved_class]) > 0L,
    other_ascii = per_rule(units$rule[octets$other_ascii]) > 0L,
    lone_percent = per_rule(units$rule[octets$lone_percent]) > 0L,
    star_unit = per_rule(rfc9309_star_before_hex_v1(tokens, target)) > 0L,
    path_case = path_case
  ))
}

# Which rules could match (`pass`), told apart without matching them one by
# one, and the `work` of looking for their literals. Both tests only rule out:
# what they let through is matched in full. They compare folded text, which
# matches wherever the text as written does. `size` is each rule's number of
# tokens.
rfc9309_may_match_v1 <- function(tokens, size, target) {
  n <- length(size)
  forms <- rfc9309_fold_v1(tokens$forms)
  folded <- rawToChar(target$folded)
  lit <- tokens$op == "lit"
  # The literals before a rule's first `*` or `$` must start the target. They
  # are compared up to the end of its path, where the path forms hold.
  others <- cumsum(!lit)
  before <- c(0L, others)[cumsum(size) - size + 1L]
  lead <- lit & others == before[tokens$rule]
  to <- cumsum(tabulate(rep(tokens$rule[lead], nchar(forms[lead, "path"])), n))
  in_path <- sum(target$comp == "path")
  start <- substring(paste(forms[lead, "path"], collapse = ""),
                     c(0L, to[-n]) + 1L, pmin(to, c(0L, to[-n]) + in_path))
  # A literal with one form at every component must occur somewhere.
  fixed <- lit & forms[, 1L] == forms[, 2L] & forms[, 1L] == forms[, 3L]
  text <- unique(forms[fixed, 1L])
  absent <- text[!vapply(text, grepl, logical(1L), x = folded, fixed = TRUE)]
  missing <- tokens$rule[fixed][forms[fixed, 1L] %in% absent]
  # A long literal that nearly occurs at every octet of the target takes long
  # to rule out, so its length counts too.
  list(pass = startsWith(folded, start) & tabulate(missing, n) == 0L,
       work = length(target$octets) *
         (length(text) / 10 + sum(nchar(text, type = "bytes")) / 1000))
}

# One rule's match, or NULL where it matches under neither reading of
# `path_case`: `tokens` are its own, and `facts` whether folding changes it or
# the target, its `*` and `$`, its literal units and its length as written.
rfc9309_rule_match_v1 <- function(tokens, target, x, facts, tally) {
  # What a rule takes however short it is.
  tally$work <- tally$work + 1500
  counts_for <- function(m) {
    if (is.null(m)) {
      return(NULL)
    }
    c(canonical_literal = m$literal,
      canonical_all = m$literal + facts$n_ops, represented = facts$n_lits,
      as_written = facts$written, matched = m$consumed)
  }
  sensitive <- counts_for(rfc9309_match_v1(tokens, target, x, FALSE, tally))
  # Where folding changes neither side, it changes no count and no key.
  insensitive <- if (facts$folds) {
    counts_for(rfc9309_match_v1(tokens, target, x, TRUE, tally))
  } else {
    sensitive
  }
  if (is.null(sensitive) && is.null(insensitive)) {
    return(NULL)
  }
  keys <- rfc9309_pattern_keys_v1(tokens, FALSE)
  list(sensitive = sensitive, insensitive = insensitive,
       keys_sensitive = keys,
       keys_insensitive = if (facts$folds) {
         rfc9309_pattern_keys_v1(tokens, TRUE)
       } else {
         keys
       })
}

# The `star_unit` trigger: the patterns in which a `*` could stop inside one
# of the target's escapes, since the literal after it starts with a hex digit.
rfc9309_star_before_hex_v1 <- function(tokens, target) {
  if (!any(target$octets == 0x25)) {
    return(integer())
  }
  hex_chars <- c(as.character(0:9), LETTERS[1:6], letters[1:6])
  n <- length(tokens$op)
  after <- which(tokens$op == "lit" & c("", tokens$op[-n]) == "star" &
                   tokens$rule == c(0L, tokens$rule[-n]))
  hex <- substr(tokens$forms[after, , drop = FALSE], 1L, 1L) %in% hex_chars
  rep(tokens$rule[after], 3L)[hex]
}

# --- Stage 4: the decision (4.6) ---------------------------------------------

# The answer under the decision points, from the matches of one reading.
# Returns the decision, the deciding match (NULL for none) and the
# decision-stage triggers.
rfc9309_decide_v1 <- function(stage, x) {
  counts <- stage$table[[x[["path_case"]]]]
  matched <- !is.na(counts[, 1L])
  allows <- which(matched & stage$allow)
  disallows <- which(matched & !stage$allow)
  query <- startsWith(stage$target, "/robots.txt?")
  contested <- length(allows) > 0L && length(disallows) > 0L
  trig <- c(
    specificity = contested,
    tie = contested && rfc9309_tie_possible_v1(counts, allows, disallows),
    robots_txt_query = query && length(disallows) > 0L
  )
  # The rule that decides, of equally specific ones: the first in the file.
  answer <- function(decision, reason, row = NULL) {
    rule <- if (!is.null(row)) stage$rules[[row[[1L]]]]
    list(decision = decision, reason = reason, triggers = trig,
         match = if (!is.null(rule)) {
           list(type = rule$type, line = rule$line, rule = rule)
         })
  }
  if (identical(stage$target, "/robots.txt") ||
        (query && x[["robots_txt_query"]] == "any_query")) {
    return(answer("allow", "robots_txt_implicit_allow"))
  }
  if (!any(matched)) {
    return(answer("allow", "default_allow"))
  }
  score <- counts[, x[["specificity"]]]
  top_a <- rfc9309_most_specific_v1(allows, score)
  top_d <- rfc9309_most_specific_v1(disallows, score)
  keys <- stage$table[[paste0("keys_", x[["path_case"]])]]
  if (rfc9309_allow_wins_v1(top_a, top_d, keys, x[["tie"]])) {
    answer("allow", "rule_allow", top_a$rows)
  } else {
    answer("disallow", "rule_disallow", top_d$rows)
  }
}

# The `tie` trigger: whether the best allow and the best disallow count the
# same under any reading of `specificity`.
rfc9309_tie_possible_v1 <- function(counts, allows, disallows) {
  for (s in rfc9309_variant_points_v1()$specificity$readings) {
    if (max(counts[allows, s]) == max(counts[disallows, s])) {
      return(TRUE)
    }
  }
  FALSE
}

# The most specific of the matched rules `rows`, in their order, with their
# score: below any other for an empty set.
rfc9309_most_specific_v1 <- function(rows, score) {
  if (length(rows) == 0L) {
    return(list(rows = rows, score = -Inf))
  }
  best <- max(score[rows])
  list(rows = rows[score[rows] == best], score = best)
}

# Whether the most specific allows win over the most specific disallows.
rfc9309_allow_wins_v1 <- function(top_a, top_d, keys, tie) {
  if (top_a$score != top_d$score) {
    return(top_a$score > top_d$score)
  }
  rfc9309_tie_allows_v1(keys, top_a$rows, top_d$rows, tie)
}

# Whether an allow wins a tie with a disallow, under one reading of `tie`.
rfc9309_tie_allows_v1 <- function(keys, allows, disallows, tie) {
  pair_equal <- function(key) any(keys[allows, key] %in% keys[disallows, key])
  switch(
    tie,
    allow_all = TRUE,
    allow_identical = pair_equal("identical"),
    allow_same_set = pair_equal("same_set"),
    disallow_all = FALSE
  )
}

# --- One evaluation, and the basis (2.4) -------------------------------------

# A body's context: the body read under `p`'s limit and the stage cache
# every row of that body shares. The line and group stages read the body
# alone, and the select stage the body and the token, so a body's rows
# compute each once per reading of the points they read (and per token).
# Only these body-scoped stages live here: a stage that reads the target is
# never reused by another row, so it lives in the row's own cache.
rfc9309_body_context_v1 <- function(body) {
  shared <- new.env(parent = emptyenv())
  shared$body <- rfc9309_window_v1(body)
  shared$over_limit <- length(body) > rfc9309_parse_limit_v1()
  shared$cache <- new.env(parent = emptyenv())
  shared
}

# A per-row context: the body, the target, the token, the body's stage
# cache (`cache`, shared with the other rows of the same body when `shared`
# is given) and the row's own (`row_cache`: the whole evaluations, the
# canonical target, the rule matches and the match stage), dropped with the
# context when the row finishes. The select stage keys its body-cache
# entries by the token; the row's cache holds one token and one target, so
# its keys name neither (rfc9309_known_matches_v1() says why they must not).
rfc9309_context_v1 <- function(body, url, token,
                               shared = rfc9309_body_context_v1(body)) {
  ctx <- new.env(parent = emptyenv())
  ctx$body <- shared$body
  ctx$over_limit <- shared$over_limit
  target <- rfc9309_request_target_v1(url)
  ctx$target_units <- rfc9309_units_v1(target)
  ctx$token <- token
  ctx$cache <- shared$cache
  ctx$row_cache <- new.env(parent = emptyenv())
  ctx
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
# enumerated points) from the body bytes up. Returns the decision, the
# deciding match, the group token and every point's trigger.
rfc9309_evaluate_v1 <- function(ctx, x) {
  points <- rfc9309_enumerated_points_v1()
  # The whole evaluation is memoized too: the closure, and the self-tests,
  # evaluate one combination many times. It reads the target, so it is the
  # row's, as are the match stage and its target and rule memos; the line,
  # group and select stages are the body's.
  body_cache <- ctx$cache
  row_cache <- ctx$row_cache
  full <- rfc9309_cache_key_v1(
    row_cache, paste0("eval:", paste(x[points], collapse = "|"))
  )
  done <- row_cache[[full]]
  if (!is.null(done)) {
    return(done)
  }
  keys <- rfc9309_stage_keys_v1()
  lines <- rfc9309_cached_v1(body_cache, "lines", x, keys$lines, function() {
    rfc9309_stage_lines_v1(ctx$body, x)
  })
  # The reading-free parse of the lines, once per line-stage reading.
  pre <- rfc9309_cached_v1(body_cache, "pre", x, keys$lines, function() {
    rfc9309_preparse_v1(lines$lines)
  })
  classes <- rfc9309_cached_v1(body_cache, "classes", x, keys$lines,
                               function() {
    list(at = rfc9309_line_classes_v1(lines$malformed, pre),
         read = new.env(parent = emptyenv()))
  })
  groups <- rfc9309_cached_v1(body_cache, "groups", x, keys$groups,
                              function() {
    rfc9309_group_lines_v1(pre, lines$malformed, classes$at, x, classes$read)
  })
  selected <- rfc9309_cached_v1(body_cache, "select", x, keys$select,
                                function() {
    rfc9309_select_v1(groups, ctx$token, x)
  }, scope = ctx$token)
  matches <- rfc9309_cached_v1(row_cache, "matches", x, keys$matches,
                               function() {
    rfc9309_stage_matches_v1(selected, ctx$target_units, x, row_cache)
  }, scope = rfc9309_rule_set_v1(row_cache, selected))
  decided <- rfc9309_decide_v1(matches, x)
  triggers <- c(lines$triggers, groups$triggers, selected$triggers,
                matches$triggers, decided$triggers)
  out <- list(
    decision = decided$decision, reason = decided$reason,
    match = decided$match, group_token = selected$group_token,
    triggers = triggers[points]
  )
  assign(full, out, envir = row_cache)
  out
}

# The number of a set of selected rules among those the row has seen. Most
# readings of the first stages select the same rules, which then match alike.
rfc9309_rule_set_v1 <- function(row_cache, selected) {
  same <- c("key", "allow", "rules")
  known <- row_cache[[".rules"]]
  for (k in seq_along(known)) {
    if (identical(known[[k]], selected[same])) {
      return(k)
    }
  }
  assign(".rules", c(known, list(selected[same])), envir = row_cache)
  length(known) + 1L
}

# Every combination of the readings of `points`, every other point at `p`,
# as a list of named character vectors.
rfc9309_combinations_v1 <- function(points, base = rfc9309_reading_p_v1()) {
  register <- rfc9309_variant_points_v1()
  if (length(points) == 0L) {
    return(list(base))
  }
  grid <- as.matrix(expand.grid(lapply(register[points], `[[`, "readings"),
                                stringsAsFactors = FALSE,
                                KEEP.OUT.ATTRS = FALSE))
  lapply(seq_len(nrow(grid)), function(k) {
    x <- base
    x[points] <- grid[k, ]
    x
  })
}

# Whether a combination is in R: every point at a reading in its R.
rfc9309_in_r_v1 <- function(x) {
  register <- rfc9309_variant_points_v1()
  all(vapply(names(x), function(id) x[[id]] %in% register[[id]]$in_r,
             logical(1L)))
}

# The basis (2.1) from the decisions of a set of combinations, `d` being
# `p`'s answer.
rfc9309_basis_from_v1 <- function(d, decisions, in_r) {
  if (all(decisions == d)) {
    return("required")
  }
  if (all(decisions[in_r] == d)) {
    return("recommended")
  }
  "choice"
}

# The points that changed the answer: a point is listed when two evaluated
# combinations that differ at that point alone give different answers.
rfc9309_basis_points_v1 <- function(points, combos, decisions) {
  if (length(points) == 0L) {
    return(character())
  }
  mat <- do.call(rbind, lapply(combos, function(x) x[points]))
  if (is.null(dim(mat))) mat <- matrix(mat, ncol = length(points))
  colnames(mat) <- points
  moved <- vapply(points, function(pt) {
    others <- setdiff(points, pt)
    group <- if (length(others) == 0L) {
      rep("", nrow(mat))
    } else {
      apply(mat[, others, drop = FALSE], 1L, paste, collapse = "|")
    }
    any(tapply(decisions, group, function(d) length(unique(d)) > 1L))
  }, logical(1L))
  register_order <- names(rfc9309_variant_points_v1())
  points[moved][order(match(points[moved], register_order))]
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

# The evaluations of one round of the closure, or NULL where the row passes
# the work limit before the last of them. A round of `p` alone is already
# evaluated and always finishes.
rfc9309_closure_round_v1 <- function(ctx, combos, work_limit) {
  out <- vector("list", length(combos))
  for (k in seq_along(combos)) {
    if (length(combos) > 1L &&
          rfc9309_row_work_v1(ctx$row_cache) > work_limit) {
      return(NULL)
    }
    out[[k]] <- rfc9309_evaluate_v1(ctx, combos[[k]])
  }
  out
}

# The closure of 2.4 for one row: `p`'s evaluation, the closed trigger set,
# and the basis with its points. `ceiling` is `C` and `work_limit` is `W`.
rfc9309_row_v1 <- function(body, url, token,
                           shared = rfc9309_body_context_v1(body),
                           ceiling = rfc9309_closure_ceiling_v1(),
                           work_limit = rfc9309_work_limit_v1()) {
  ctx <- rfc9309_context_v1(body, url, token, shared)
  p <- rfc9309_reading_p_v1()
  at_p <- rfc9309_evaluate_v1(ctx, p)
  closed <- names(at_p$triggers)[at_p$triggers]
  sizes <- lengths(lapply(rfc9309_variant_points_v1(), `[[`, "readings"))
  limited <- FALSE
  repeat {
    # A round evaluates every combination over `T`, which holds every
    # earlier round's (each new point at `p`), so after it the row has made
    # exactly the product of the readings counts over `T` distinct
    # evaluations. `T` only grows: once that product passes the ceiling the
    # closure cannot finish within it, so stop before evaluating further.
    if (prod(sizes[closed]) > ceiling) {
      limited <- TRUE
      break
    }
    combos <- rfc9309_combinations_v1(closed)
    evaluated <- rfc9309_closure_round_v1(ctx, combos, work_limit)
    if (is.null(evaluated)) {
      limited <- TRUE
      break
    }
    fired <- Reduce(`|`, lapply(evaluated, `[[`, "triggers"))
    grown <- union(closed, names(fired)[fired])
    if (length(grown) == length(closed)) break
    closed <- grown
  }
  closed <- closed[order(match(closed, names(sizes)))]
  if (limited) {
    # The stronger basis was not established: `choice`, with the points
    # found so far and the marker, always last.
    basis <- "choice"
    points <- paste(c(closed, "closure_limit"), collapse = "; ")
  } else {
    decisions <- vapply(evaluated, `[[`, character(1L), "decision")
    in_r <- vapply(combos, rfc9309_in_r_v1, logical(1L))
    basis <- rfc9309_basis_from_v1(at_p$decision, decisions, in_r)
    points <- paste(rfc9309_basis_points_v1(closed, combos, decisions),
                    collapse = "; ")
    if (identical(basis, "required")) points <- NA_character_
  }
  if (ctx$over_limit) {
    # Conservative parse_limit (4.3): a body past the limit is `choice`.
    basis <- "choice"
    points <- rfc9309_with_parse_limit_v1(points)
  }
  list(
    p = at_p, closed = closed, basis = basis, basis_points = points,
    input_bytes = length(ctx$body), truncated = ctx$over_limit
  )
}

# --- The adapter -------------------------------------------------------------

# One body context per distinct body, as a list parallel to `bodies`: rows
# whose bodies are identical share one.
rfc9309_shared_contexts_v1 <- function(bodies) {
  out <- vector("list", length(bodies))
  sizes <- lengths(bodies)
  for (k in seq_along(bodies)) {
    same <- which(sizes[seq_len(k - 1L)] == sizes[[k]])
    for (j in same) {
      if (identical(bodies[[j]], bodies[[k]])) {
        out[[k]] <- out[[j]]
        break
      }
    }
    if (is.null(out[[k]])) out[[k]] <- rfc9309_body_context_v1(bodies[[k]])
  }
  out
}

# A rule value's bytes as text, marked UTF-8 (under `p` a line with an
# invalid UTF-8 sequence is skipped, so a deciding value is valid UTF-8).
rfc9309_value_text_v1 <- function(value) {
  text <- rawToChar(value)
  Encoding(text) <- "UTF-8"
  text
}

# The rfc9309 matcher adapter, registered in engine_matcher_registry_v1().
# One batch interface, `callable(bodies, urls, product_tokens)`, as every
# adapter. Each row's basis is computed on its own (section 2.4), but the
# rows of one body share its context (rfc9309_body_context_v1()), so its
# lines and groups are parsed once per reading, not once per row. Every row
# is `evaluated`: the reader always decides (section 7). The frame carries
# `group_token`, `rfc9309_basis` and `rfc9309_basis_points`, which the
# evaluator copies into the results.
match_rfc9309_v1 <- function(bodies, urls, product_tokens) {
  n <- length(bodies)
  urls <- rep(urls, length.out = n)
  product_tokens <- rep(product_tokens, length.out = n)
  shared <- rfc9309_shared_contexts_v1(bodies)
  rows <- lapply(seq_len(n), function(k) {
    rfc9309_row_v1(bodies[[k]], urls[[k]], product_tokens[[k]], shared[[k]])
  })
  field <- function(f, type) vapply(rows, f, type)
  decided_by <- function(r) r$p$match
  out <- data.frame(
    group_token = field(function(r) r$p$group_token, character(1L)),
    matcher_status = rep("evaluated", n),
    url_decision = field(function(r) r$p$decision, character(1L)),
    reason = field(function(r) r$p$reason, character(1L)),
    matched_line = field(function(r) {
      m <- decided_by(r)
      if (is.null(m)) NA_integer_ else m$line
    }, integer(1L)),
    matched_rule_type = field(function(r) {
      m <- decided_by(r)
      if (is.null(m)) "none" else m$type
    }, character(1L)),
    matched_rule_value = field(function(r) {
      m <- decided_by(r)
      if (is.null(m)) NA_character_ else rfc9309_value_text_v1(m$rule$value)
    }, character(1L)),
    matcher_input_bytes = field(function(r) r$input_bytes, integer(1L)),
    matcher_body_truncated = field(function(r) r$truncated, logical(1L)),
    error_stage = rep(NA_character_, n),
    error_class = rep(NA_character_, n),
    error_message = rep(NA_character_, n),
    rfc9309_basis = field(function(r) r$basis, character(1L)),
    rfc9309_basis_points = field(function(r) r$basis_points, character(1L)),
    stringsAsFactors = FALSE
  )
  out$matched_rule_value_raw <- lapply(rows, function(r) {
    m <- decided_by(r)
    if (is.null(m)) NULL else m$rule$value
  })
  out
}
