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
# rfc9309_figure6_form_v1() holds one point where the engines part from the RFC:
# a raw `*` or `$` in the target compares as `%2A` or `%24` (Figure 6). Live
# probes showed that Bingbot reads neither so and Googlebot not `%24`
# (ROBO-yzkpvkfg, #69; design/crawler-fetch-probes.md). This matcher answers
# for the RFC, so its reading stays.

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
    row("del_octet", "RFC 9309 section 2.2 ABNF UTF8-char-noctl",
        "textual conflict", c("octet", "control", "control_c1"),
        c("octet", "control", "control_c1"), "octet"),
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
        c("assert", "literal", "skip", "ends_pattern"),
        c("assert", "literal", "skip", "ends_pattern"), "assert"),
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
  "robotstxtr-rfc9309-matcher-v1;register=2026-12-31.1"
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

# Figure 6 (3.2): a raw `*` or `$` in the target,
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

# A body with each octet outside a UTF-8 sequence read as Latin-1: two octets
# in UTF-8, the top two bits after C0 and the other six after 80.
rfc9309_read_strays_as_latin1_v1 <- function(b, v) {
  bad <- rfc9309_utf8_invalid_v1(b)
  out <- rep(v, 1L + bad)
  second <- cumsum(1L + bad)[bad]
  out[second] <- 0x80L + v[bad] %% 0x40L
  out[second - 1L] <- 0xC0L + v[bad] %/% 0x40L
  as.raw(out)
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

# Split bytes into lines at CR, LF and CRLF: the `first` and `last` octet of
# each, `last` before `first` for an empty line, and whether the last line had a
# line end.
rfc9309_split_lines_v1 <- function(b) {
  n <- length(b)
  if (n == 0L) {
    return(list(first = integer(), last = integer(), terminated = TRUE))
  }
  lf <- b == as.raw(0x0A)
  cr <- b == as.raw(0x0D)
  next_lf <- c(lf[-1L], FALSE)
  # A line ends at an LF, or at a CR not followed by an LF; a CRLF's CR
  # belongs to the line end that its LF closes.
  end_at <- which(lf | (cr & !next_lf))
  crlf_cr <- cr & next_lf
  first <- c(1L, end_at + 1L)
  last <- c(end_at, n + 1L) - 1L
  # A line closed by a CRLF's LF stops before its CR.
  by_crlf <- c(last[seq_along(end_at)] >= 1L, FALSE)
  by_crlf[by_crlf] <- crlf_cr[last[by_crlf]]
  last[by_crlf] <- last[by_crlf] - 1L
  terminated <- lf[[n]] || cr[[n]]
  lines <- list(first = first, last = last, terminated = terminated)
  if (terminated) rfc9309_drop_last_line_v1(lines) else lines
}

rfc9309_drop_last_line_v1 <- function(lines) {
  lines$first <- lines$first[-length(lines$first)]
  lines$last <- lines$last[-length(lines$last)]
  lines
}

# The first of the octets `at` (positions, in ascending order) in each line that
# holds one: its `line` and where it stands (`at`).
rfc9309_first_in_lines_v1 <- function(at, lines) {
  line <- findInterval(at, lines$first)
  own <- !duplicated(line)
  line <- line[own]
  at <- at[own]
  # An octet of a line end, or of what `nul` cuts off, is in no line.
  held <- line > 0L
  held[held] <- at[held] <= lines$last[line[held]]
  list(line = line[held], at = at[held])
}

# Stage 1 under one reading: the body's `octets`, the `first` and `last` octet
# of each line, a flag for lines the stage already makes malformed, and the
# line-stage triggers.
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
  trig[["bom"]] <- rfc9309_starts_with_v1(as.integer(b[seq_len(
    min(3L, length(b))
  )]), c(0xEFL, 0xBBL, 0xBFL))
  if (trig[["bom"]] && x[["bom"]] == "ignore") {
    b <- b[-(1:3)]
  }
  trig[["nul"]] <- any(b == as.raw(0))
  if (trig[["nul"]] && x[["nul"]] == "strip") {
    b <- b[b != as.raw(0)]
  }
  lines <- rfc9309_split_lines_v1(b)
  trig[["final_line"]] <- rfc9309_unended_content_v1(b, lines)
  if (trig[["final_line"]] && x[["final_line"]] == "drop") {
    lines <- rfc9309_drop_last_line_v1(lines)
  }
  c(list(octets = b), rfc9309_screen_lines_v1(b, lines, x),
    list(triggers = trig))
}

rfc9309_utf16_mark_v1 <- function(v) {
  rfc9309_starts_with_v1(v, c(0xFFL, 0xFEL)) ||
    rfc9309_starts_with_v1(v, c(0xFEL, 0xFFL))
}

# Whether a split body ends in a line with content and no line end: an octet
# before any comment that is no white space.
rfc9309_unended_content_v1 <- function(b, lines) {
  n <- length(lines$first)
  if (lines$terminated || lines$last[[n]] < lines$first[[n]]) {
    return(FALSE)
  }
  line <- b[lines$first[[n]]:lines$last[[n]]]
  line <- line[seq_len(match(as.raw(0x23), line, length(line) + 1L) - 1L)]
  any(line != as.raw(0x20) & line != as.raw(0x09))
}

# The lines under `nul` and `encoding`, and which of them are malformed: one
# that keeps a NUL, or an invalid UTF-8 sequence when the reading of
# `encoding` skips such a line (`skip`, and `transcode` after converting).
rfc9309_screen_lines_v1 <- function(b, lines, x) {
  malformed <- logical(length(lines$first))
  nul <- rfc9309_first_in_lines_v1(which(b == as.raw(0)), lines)
  if (x[["nul"]] == "truncate") {
    lines$last[nul$line] <- nul$at - 1L
  } else {
    malformed[nul$line] <- TRUE
  }
  if (x[["encoding"]] %in% c("skip", "transcode")) {
    # A line end is part of no sequence, so each line is valid by itself.
    invalid <- which(rfc9309_utf8_invalid_v1(b))
    malformed[rfc9309_first_in_lines_v1(invalid, lines)$line] <- TRUE
  }
  list(first = lines$first, last = lines$last, malformed = malformed)
}

# --- Stage 2: lines to groups ------------------------------------------------

rfc9309_defined_keys_v1 <- function() {
  c("user-agent", "allow", "disallow")
}

# The keys one ASCII-letter edit away from a defined key, in lower case (4.2),
# and that key as `of`: one insertion, deletion or substitution of a letter, or
# a swap of two adjacent letters. An edit that adds, drops, replaces or moves
# any other octet (the hyphen of `user-agent`) does not count. No key is one
# edit away from two defined ones. Built once per session.
rfc9309_misspelled_keys_v1 <- function() {
  if (is.null(rfc9309_cache_v1$misspelled)) {
    edits <- lapply(rfc9309_defined_keys_v1(), function(key) {
      n <- nchar(key)
      # The key without the octets from `from` to `to`, `with` in their place.
      edit <- function(from, to, with) {
        paste0(substring(key, 1L, from - 1L), with, substring(key, to + 1L))
      }
      octets <- strsplit(key, "", fixed = TRUE)[[1L]]
      at <- which(octets != "-")
      pairs <- at[(at + 1L) %in% at]
      out <- c(
        edit(at, at, ""),
        outer(at, letters, function(at, letter) edit(at, at, letter)),
        outer(seq_len(n + 1L), letters,
              function(at, letter) edit(at, at - 1L, letter)),
        edit(pairs, pairs + 1L, paste0(octets[pairs + 1L], octets[pairs]))
      )
      setdiff(out, key)
    })
    rfc9309_cache_v1$misspelled <- list(
      key = unlist(edits), of = rep(rfc9309_defined_keys_v1(), lengths(edits))
    )
  }
  rfc9309_cache_v1$misspelled
}

# The reading-free parse of the lines: an entry for each one whose key is a
# defined one or one letter edit from it, with its number (`line`), the key it
# has (`exact`, NA for none) or nearly has (`near`), and its `value`, marked
# "bytes". A line needs a colon before any comment, and white space beside its
# key and value doesn't count.
rfc9309_preparse_v1 <- function(lines) {
  b <- lines$octets
  colon <- rfc9309_first_in_lines_v1(which(b == as.raw(0x3A)), lines)
  hash <- rfc9309_first_in_lines_v1(which(b == as.raw(0x23)), lines)
  end <- lines$last
  end[hash$line] <- hash$at - 1L
  open <- colon$at <= end[colon$line]
  line <- colon$line[open]
  colon <- colon$at[open]
  end <- end[line]
  # A NUL cannot stand in a string. Its line is malformed, whose value is never
  # read, and like any other control octet it makes a key no key.
  b[b == as.raw(0)] <- as.raw(1)
  text <- rawToChar(b)
  Encoding(text) <- "bytes"
  black <- which(b != as.raw(0x20) & b != as.raw(0x09))
  key <- rfc9309_trimmed_v1(text, lines$first[line], colon - 1L, black, 11L)
  own <- rfc9309_has_v1("^[A-Za-z-]+\\z", key)
  key <- ascii_lower(key[own])
  near <- rfc9309_misspelled_keys_v1()
  exact <- rfc9309_defined_keys_v1()[match(key, rfc9309_defined_keys_v1())]
  near <- near$of[match(key, near$key)]
  known <- !is.na(exact) | !is.na(near)
  at <- which(own)[known]
  list(line = line[at], exact = exact[known], near = near[known],
       value = rfc9309_trimmed_v1(text, colon[at] + 1L, end[at], black))
}

# The parts of `text` from the octets `first` to `last` without the white space
# at their ends, or "" for a part longer than `longest`. `black` are the octets
# that are no white space.
rfc9309_trimmed_v1 <- function(text, first, last, black, longest = Inf) {
  from <- c(black, .Machine$integer.max)[findInterval(first - 1L, black) + 1L]
  to <- c(0L, black)[findInterval(last, black) + 1L]
  out <- character(length(first))
  some <- which(from <= to & to - from < longest)
  if (length(some) > 0L) {
    out[some] <- substring(text, from[some], to[some])
  }
  out
}

# What `pattern_ws` reads in a value, as a regular expression: white space and
# control characters, with DEL and U+0080 to U+009F, two octets each, as the
# reading of `del_octet` has it.
rfc9309_ws_octet_v1 <- function(del_octet) {
  switch(del_octet, octet = "[\\x01-\\x20]", control = "[\\x01-\\x20\\x7F]",
         control_c1 = "(?:[\\x01-\\x20\\x7F]|\\xC2[\\x80-\\x9F])")
}

# grepl() on octets.
rfc9309_has_v1 <- function(pattern, text) {
  grepl(paste0("(?s)", pattern), text, perl = TRUE, useBytes = TRUE)
}

# The product tokens of `User-agent` values under `ua_value`: `agent` holds the
# token, or NA for a line that starts a group no token matches; `skipped` marks
# the lines that are skipped, and `invalid` the values that are no token.
rfc9309_agents_v1 <- function(value, reading) {
  invalid <- !rfc9309_has_v1("^(?:[A-Za-z_-]+|[*])\\z", value)
  agent <- value
  agent[invalid] <- NA_character_
  if (reading == "prefix") {
    # The longest prefix that is a product token or `*`.
    long <- invalid & rfc9309_has_v1("^[A-Za-z_*-]", value)
    agent[long] <- sub("(?s)^([*]|[A-Za-z_-]++).*+$", "\\1", value[long],
                       perl = TRUE, useBytes = TRUE)
  }
  list(agent = agent, skipped = invalid & reading == "skip", invalid = invalid)
}

# The rules' patterns under the pattern points, each by its `key`: the pattern
# as written in the file, before `prefix_slash` adds a `/`
# (rfc9309_pattern_text_v1()). NA for a line that is skipped.
rfc9309_rule_keys_v1 <- function(value, x) {
  key <- value
  ws <- rfc9309_ws_octet_v1(x[["del_octet"]])
  if (x[["pattern_ws"]] == "cut") {
    key <- sub(paste0("(?s)", ws, ".*+$"), "", key, perl = TRUE,
               useBytes = TRUE)
  }
  skipped <- c(
    if (x[["pattern_ws"]] == "skip") ws,
    if (x[["slashless_star"]] == "grammar") "^[*]",
    if (x[["slashless_other"]] == "skip") "^[^/*]",
    if (x[["inner_dollar"]] == "skip") "[$]."
  )
  for (pattern in skipped) {
    key[rfc9309_has_v1(pattern, key)] <- NA_character_
  }
  if (x[["inner_dollar"]] == "ends_pattern") {
    key <- sub("(?s)[$].++$", "$", key, perl = TRUE, useBytes = TRUE)
  }
  key
}

# The patterns that keys (rfc9309_rule_keys_v1()) stand for.
rfc9309_pattern_text_v1 <- function(key) {
  bare <- rfc9309_has_v1("^[^/*]", key)
  key[bare] <- paste0("/", key[bare])
  key
}

# The points a line's own value fires, for the values of rules: those whose
# reading can change how the line reads. A list of logical vectors.
rfc9309_value_points_v1 <- function(value) {
  # Where `del_octet` reads a character as a control, `pattern_ws` reads it, so
  # it fires that trigger too (2.4's contract, self-test C).
  patterns <- c(
    pattern_ws = rfc9309_ws_octet_v1("control_c1"),
    del_octet = "\\x7F|\\xC2[\\x80-\\x9F]",
    slashless_star = "^[*]", slashless_other = "^[^/*]",
    # A `$` before the last octet.
    inner_dollar = "[$]."
  )
  lapply(patterns, rfc9309_has_v1, value)
}

# Stage 2 under one reading, for the lines `pre` (rfc9309_preparse_v1()): each
# `User-agent` line's product token and the group it is in, and for each rule
# its `line`, `value` and `key` (rfc9309_rule_keys_v1()), whether it is an
# allow, and its group, 0 outside any. All in file order. `refused` are the
# lines of the rules it skips. `malformed` marks the lines that hold no record
# but can be a refused rule.
rfc9309_group_lines_v1 <- function(pre, malformed, x,
                                   classes = rfc9309_line_classes_v1(malformed,
                                                                     pre),
                                   cache = new.env(parent = emptyenv())) {
  name <- rep(NA_character_, length(pre$line))
  kind <- integer(length(pre$line))
  trig <- c(
    misspelling = FALSE, ua_value = FALSE, pattern_ws = FALSE,
    del_octet = FALSE, slashless_star = FALSE, slashless_other = FALSE,
    inner_dollar = FALSE, refused_rule = FALSE, pre_group_rule = FALSE
  )
  for (k in seq_along(classes)) {
    at <- classes[[k]]
    read <- rfc9309_read_class_v1(pre, at, names(classes)[[k]], x, cache)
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
    agents = name[kept[agent]], agent_line = pre$line[kept[agent]],
    agent_group = group[agent], line = pre$line[rules],
    value = pre$value[rules], key = name[rules], allow = kind[rules] == 2L,
    rule_group = group[!agent], refused = pre$line[kind == 4L], triggers = trig
  )
}

# The entries of `pre` that can hold a record or fire a trigger, by class: the
# points of the group stage that can change how the line reads, whatever the
# other points read. A class is named by its points, "" for a line no reading
# changes, and a malformed line, which is a refused rule or nothing, has
# "malformed" among them.
rfc9309_line_classes_v1 <- function(malformed, pre) {
  malformed <- malformed[pre$line]
  agent <- ifelse(is.na(pre$exact), pre$near, pre$exact) == "user-agent"
  read <- which(!malformed & !agent)
  of_value <- lapply(rfc9309_value_points_v1(pre$value[read]), function(is) {
    replace(logical(length(agent)), read, is)
  })
  ua_value <- agent
  ua_value[agent] <- rfc9309_agents_v1(pre$value[agent], "skip")$invalid
  points <- c(list(misspelling = is.na(pre$exact), malformed = malformed,
                   ua_value = ua_value), of_value)
  code <- as.integer(Reduce(`+`, Map(`*`, points, 2^(seq_along(points) - 1L))))
  # A malformed `User-agent` line is nothing at all.
  code[malformed & agent] <- NA_integer_
  out <- split(seq_along(code), code)
  names(out) <- vapply(as.integer(names(out)), function(code) {
    is <- bitwAnd(code, as.integer(2^(seq_along(points) - 1L))) > 0L
    paste(names(points)[is], collapse = "|")
  }, character(1L))
  out
}

# The entries `at` of `pre`, all of one class, read under `x`: each line's
# `name` (a product token, or a rule's key) and `kind` (0 skipped, 1 a
# `User-agent` line, 2 an allow, 3 a disallow, 4 a refused rule), and the
# triggers they fire.
# `cache` is for one reading of the lines, and keeps what a class reads as per
# reading of its points: a reading of any other point reads no line again.
rfc9309_read_class_v1 <- function(pre, at, class, x, cache) {
  points <- strsplit(class, "|", fixed = TRUE)[[1L]]
  rfc9309_cached_v1(cache, "read", x, intersect(points, names(x)), function() {
    rfc9309_read_lines_v1(
      lapply(pre, `[`, at), "malformed" %in% points, points, x
    )
  }, scope = class)
}

# Parsed lines of one class under the readings of the group stage
# (rfc9309_read_class_v1()); `points` are the class's. A `malformed` line of a
# rule's key is refused whatever its value.
rfc9309_read_lines_v1 <- function(pre, malformed, points, x) {
  type <- pre$exact
  if (x[["misspelling"]] == "one_edit") {
    type[is.na(type)] <- pre$near[is.na(type)]
  }
  kind <- match(type, rfc9309_defined_keys_v1(), 0L)
  name <- rep(NA_character_, length(kind))
  agent <- which(kind == 1L)
  agents <- rfc9309_agents_v1(pre$value[agent], x[["ua_value"]])
  name[agent] <- agents$agent
  kind[agent[agents$skipped]] <- 0L
  rule <- which(kind > 1L)
  if (malformed) {
    kind[rule] <- 4L
  } else {
    name[rule] <- rfc9309_rule_keys_v1(pre$value[rule], x)
    kind[rule[is.na(name[rule])]] <- 4L
  }
  # The class says which points the values fire, but whether `pattern_ws` reads
  # DEL and U+0080 to U+009F is a point itself. A misspelled line that is not
  # read as its near key fires `misspelling` alone.
  fired <- intersect(points, "misspelling")
  if (any(agents$invalid)) fired <- c(fired, "ua_value")
  if (length(rule) > 0L && !malformed) {
    ws <- "pattern_ws" %in% points && any(rfc9309_has_v1(
      rfc9309_ws_octet_v1(x[["del_octet"]]), pre$value[rule]
    ))
    fired <- c(fired, if (ws) "pattern_ws",
               setdiff(points, c("misspelling", "pattern_ws")))
  }
  list(name = name, kind = kind, triggers = fired)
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
  c(lapply(stage[c("line", "value", "key", "allow")], `[`, at),
    list(group_token = group_token, triggers = trig))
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

# The units of several non-empty patterns or targets (raw vectors), one after
# the other, with the number of the one each belongs to (`rule`) and whether it
# ends it (`last`).
rfc9309_pattern_units_v1 <- function(patterns) {
  rfc9309_split_units_v1(
    unlist(lapply(patterns, function(p) c(as.integer(p), 256L)))
  )
}

# The same for octets with 256, a value no octet has, after each pattern. They
# are read in one pass, and an escape never spans two.
rfc9309_split_units_v1 <- function(octets) {
  units <- rfc9309_units_v1(octets)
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
  distinct <- !duplicated(id)
  for (comp in comps) {
    known <- vapply(rest[distinct], function(k) {
      rfc9309_unit_form_v1(kind[[k]], value[[k]], "rule", comp, x)
    }, character(1L))
    forms[rest, comp] <- known[match(id, id[distinct])]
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
# and `size` of each pattern. `key` is a pattern as written in the file
# (rfc9309_rule_keys_v1()), and `written` its length.
# `n_ops` counts its `*` and `$`, and `n_lits` its literal units; `folds` says
# whether folding letter case changes a form of it, and `hex_after_star`
# whether a `*` stands before a hex digit, so that it could stop inside an
# escape. `triggers` has the points its own octets fire. `text` is a literal's
# folded text, NA unless it is one at every component.
rfc9309_patterns_v1 <- function(key, x) {
  # No pattern holds a line end.
  octets <- as.integer(charToRaw(
    paste0(rfc9309_pattern_text_v1(key), "\n", collapse = "")
  ))
  units <- rfc9309_split_units_v1(replace(octets, octets == 0x0AL, 256L))
  tokens <- rfc9309_unit_tokens_v1(units, x)
  n <- length(key)
  per_rule <- function(rule) tabulate(rule, n)
  size <- per_rule(tokens$rule)
  lit <- tokens$op == "lit"
  folded <- rfc9309_fold_v1(tokens$forms)
  text <- folded[, 1L]
  text[!lit | folded[, 1L] != folded[, 2L] | folded[, 1L] != folded[, 3L]] <- NA
  octets <- rfc9309_octet_triggers_v1(units, TRUE)
  list(
    key = key, written = nchar(key, type = "bytes"),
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

# The patterns of the body's cache under `x`, those of `key` among them. A
# pattern is split once per reading, whichever readings of the lines hold it.
# The names in `cache` name no pattern: they are symbols, which R never frees,
# so one per rule would grow the session.
rfc9309_known_patterns_v1 <- function(cache, key, x) {
  scope <- paste(c("patterns", x[rfc9309_pattern_points_v1()]), collapse = "|")
  known <- cache[[scope]]
  new <- !duplicated(key) & !key %in% known$key
  if (any(new)) {
    more <- rfc9309_patterns_v1(key[new], x)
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
# They are NA where the pattern doesn't match so. The work is counted until it
# passes `enough`, a number for each row.
rfc9309_rule_matches_v1 <- function(patterns, at, target, x,
                                    rows = seq_len(target$n),
                                    enough = rep(Inf, length(rows))) {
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
                  query = tokens$forms[, "query"], texts = text),
    rules = list(first = cumsum(tokens$size) - tokens$size + 1L,
                 size = tokens$size, folds = patterns$folds[at]),
    targets = list(
      octets = target$octets, first = target$first, size = target$size,
      path = target$path,
      unit_start = if (x[["star_unit"]] == "unit") {
        rfc9309_unit_starts_v1(target)
      } else {
        logical()
      }
    ),
    rows = list(target = rows, work = work, enough = enough)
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
  if (is.null(known)) {
    known <- matrix(NA_character_, 0L, 2L,
                    dimnames = list(NULL, c("identical", "same_set")))
  }
  if (nrow(known) < size) {
    known <- rbind(known, matrix(NA_character_, size - nrow(known), 2L))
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
  empty <- which(!nzchar(selected$key))
  filled <- which(nzchar(selected$key))
  patterns <- rfc9309_known_patterns_v1(batch$cache, selected$key[filled], x)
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
    # One more than what is left, so that no rounding stops the count early.
    left <- batch$work_limit - batch$work[group$rows] + 1
    found <- rfc9309_rule_matches_v1(patterns, new, target, x, group$rows,
                                     left)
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

# Whether an allow wins the tie in the rows `tied`, under a reading of `tie`
# that asks for more than a tie: of the most specific rules, each disallow has
# an allow with its key. One without such an allow still disallows.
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
  !tied %in% row[top][!allow & !key %in% key[allow]]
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
# alone, and the work of each row's rule matches so far, which nobody reads once
# it has passed `work_limit`.
rfc9309_batch_v1 <- function(shared, targets, token, work_limit) {
  batch <- new.env(parent = emptyenv())
  batch$body <- shared$body
  batch$cache <- shared$cache
  batch$token <- token
  batch$units <- rfc9309_target_units_v1(targets)
  batch$row_cache <- new.env(parent = emptyenv())
  batch$work <- numeric(length(targets))
  batch$work_limit <- work_limit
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
      rfc9309_preparse_v1(lines)
    })
    classes <- rfc9309_cached_v1(cache, "classes", x, keys$lines, function() {
      list(at = rfc9309_line_classes_v1(lines$malformed, pre),
           read = new.env(parent = emptyenv()))
    })
    groups <- rfc9309_cached_v1(cache, "groups", x, keys$groups, function() {
      rfc9309_group_lines_v1(pre, lines$malformed, x, classes$at, classes$read)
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
  same <- c("key", "allow")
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
# allowed, why, the line, type and value of the rule that decides, NA and "none"
# for none, and the token of the group it is in.
rfc9309_answers_v1 <- function(batch, group, x) {
  read <- rfc9309_stages_v1(batch, group, x)
  allow <- rfc9309_evaluate_v1(batch, group, x)$allow
  why <- rfc9309_reasons_v1(read$matches, allow, x)
  type <- ifelse(read$selected$allow[why$place], "allow", "disallow")
  type[is.na(type)] <- "none"
  list(allow = allow, reason = why$reason, line = read$selected$line[why$place],
       type = type, value = read$selected$value[why$place],
       group_token = rep(read$selected$group_token, length(allow)))
}

# The answers under the reading `p` alone, for targets of one body and token.
# No basis is worked out, so no work is counted.
rfc9309_answers_at_p_v1 <- function(shared, targets, token) {
  rfc9309_answers_v1(rfc9309_batch_v1(shared, targets, token, -Inf),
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
# unit was about 100 ns when the limit was chosen, and is 10 to 20 ns now.
rfc9309_work_limit_v1 <- function() {
  1e8
}

# One round of the closure for the rows of `group`: every combination over its
# points `T`, which holds every earlier round's (each new point at `p`), so
# after it the rows have made exactly the product of the readings counts over
# `T` distinct evaluations. `T` only grows: once that product passes `ceiling`
# the closure cannot finish within it, and a row stops before evaluating
# further. A row also stops where its work passes `work_limit` before the last
# combination. A round of `p` alone is already evaluated and always finishes.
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
  batch <- rfc9309_batch_v1(shared, targets, token, work_limit)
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

# The rows `at` of one body and one token, in the sets that are worked out
# together. What a set needs at once grows with its number of `targets` times
# the rules', and with the octets of the targets, so a long file or long URLs
# get smaller ones.
rfc9309_row_sets_v1 <- function(at, body, targets) {
  most <- max(1L, min(5000L, 2000000L %/% (length(body) %/% 10L + 1L)))
  octets <- cumsum(as.numeric(nchar(targets[at], type = "bytes")))
  unname(split(at, paste((seq_along(at) - 1L) %/% most, octets %/% 500000)))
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
  if (n == 0L) {
    return(match_rfc9309_v1(list(raw()), "/", "*")[0L, ])
  }
  urls <- rep(urls, length.out = n)
  product_tokens <- rep(product_tokens, length.out = n)
  groups <- matcher_body_groups_v1(bodies)
  shared <- lapply(groups$distinct_bodies, rfc9309_body_context_v1)
  # URLs of many hosts can share a target. Only targets are compared, by their
  # octets: two URLs that are one text can differ in encoding, and so in octets.
  targets <- rfc9309_request_targets_v1(urls)
  row <- data.frame(body = groups$body_index,
                    token = match(product_tokens, product_tokens),
                    target = match(targets, targets))
  distinct <- which(!duplicated(row))
  of_batch <- paste(row$body, row$token)[distinct]
  parts <- lapply(split(distinct, match(of_batch, of_batch)), function(at) {
    own <- shared[[row$body[[at[[1L]]]]]]
    lapply(rfc9309_row_sets_v1(at, own$body, targets), function(some) {
      c(list(at = some),
        rfc9309_rows_v1(own, targets[some], product_tokens[[at[[1L]]]]))
    })
  })
  parts <- unlist(unname(parts), recursive = FALSE)
  id <- do.call(paste, row)
  answered <- match(id, id[unlist(lapply(parts, `[[`, "at"))])
  field <- function(name) unlist(lapply(parts, `[[`, name))[answered]
  value <- field("value")
  # Under `p` a line with an invalid UTF-8 sequence is skipped, so a deciding
  # value is valid UTF-8.
  text <- value
  Encoding(text) <- "UTF-8"
  body_field <- function(f, type) {
    vapply(shared, f, type, USE.NAMES = FALSE)[groups$body_index]
  }
  out <- data.frame(
    group_token = field("group_token"),
    matcher_status = rep("evaluated", n),
    url_decision = ifelse(field("allow"), "allow", "disallow"),
    reason = field("reason"),
    matched_line = field("line"),
    matched_rule_type = field("type"),
    matched_rule_value = text,
    matcher_input_bytes = body_field(function(s) length(s$body), integer(1L)),
    matcher_body_truncated = body_field(function(s) s$over_limit, logical(1L)),
    error_stage = rep(NA_character_, n),
    error_class = rep(NA_character_, n),
    error_message = rep(NA_character_, n),
    rfc9309_basis = field("basis"),
    rfc9309_basis_points = field("basis_points"),
    stringsAsFactors = FALSE
  )
  out$matched_rule_value_raw <- lapply(value, function(v) {
    if (!is.na(v)) charToRaw(v)
  })
  out
}
