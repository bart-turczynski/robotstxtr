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
# Two points are pending live probes (ROBO-yzkpvkfg) and each lives in one
# helper, so that an amendment is a one-function change:
# rfc9309_figure6_form_v1() (a raw `*` or `$` in the target compares as
# `%2A` or `%24`, Figure 6) and rfc9309_lone_percent_form_v1() (a `%` not
# followed by two hex digits is an other-ASCII octet, `%25` under `p`).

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
# `p` changes, since each such change moves basis values (section 7).
rfc9309_matcher_revision_v1 <- function() {
  "robotstxtr-rfc9309-matcher-v1;register=2026-12-04.1"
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

# Pending ROBO-yzkpvkfg (`other_ascii`, 4.5): a `%` not followed by two hex
# digits is an other-ASCII octet. Under `equal` (p) it is `%25`; under
# `distinct` it stays a raw `%`.
rfc9309_lone_percent_form_v1 <- function(other_ascii) {
  if (identical(other_ascii, "equal")) "%25" else "%"
}

# Units of a byte string: a `%HH` escape (kind "esc"), a `%` with no two hex
# digits after it (kind "lone"), or any other octet (kind "raw"). Returns
# parallel integer vectors `kind` (1 raw, 2 esc, 3 lone) and `value`, and
# `width`, the octets each unit spans in the input.
rfc9309_units_v1 <- function(bytes) {
  v <- as.integer(bytes)
  n <- length(v)
  kind <- integer(0)
  value <- integer(0)
  width <- integer(0)
  pct <- which(v == 0x25L)
  if (length(pct) == 0L) {
    return(list(kind = rep(1L, n), value = v, width = rep(1L, n)))
  }
  i <- 1L
  # Walk escapes only; runs between them are raw units.
  for (p in pct) {
    if (p < i) next
    if (p > i) {
      run <- v[i:(p - 1L)]
      kind <- c(kind, rep(1L, length(run)))
      value <- c(value, run)
      width <- c(width, rep(1L, length(run)))
    }
    if (p + 2L <= n && rfc9309_is_hex_v1(v[p + 1L]) &&
          rfc9309_is_hex_v1(v[p + 2L])) {
      kind <- c(kind, 2L)
      value <- c(value, 16L * rfc9309_hex_value_v1(v[p + 1L]) +
                   rfc9309_hex_value_v1(v[p + 2L]))
      width <- c(width, 3L)
      i <- p + 3L
    } else {
      kind <- c(kind, 3L)
      value <- c(value, 0x25L)
      width <- c(width, 1L)
      i <- p + 1L
    }
  }
  if (i <= n) {
    run <- v[i:n]
    kind <- c(kind, rep(1L, length(run)))
    value <- c(value, run)
    width <- c(width, rep(1L, length(run)))
  }
  list(kind = kind, value = value, width = width)
}

# The octets of `b` that are not part of a well-formed UTF-8 sequence
# (RFC 3629 section 4), as a logical vector.
rfc9309_utf8_invalid_v1 <- function(b) {
  v <- as.integer(b)
  n <- length(v)
  bad <- logical(n)
  high <- which(v >= 0x80L)
  skip_to <- 0L
  for (pos in high) {
    if (pos <= skip_to) next
    lead <- v[[pos]]
    need <- if (lead >= 0xC2L && lead <= 0xDFL) {
      1L
    } else if (lead >= 0xE0L && lead <= 0xEFL) {
      2L
    } else if (lead >= 0xF0L && lead <= 0xF4L) {
      3L
    } else {
      0L
    }
    if (need == 0L || pos + need > n) {
      bad[[pos]] <- TRUE
      next
    }
    cont <- v[pos + seq_len(need)]
    lo <- 0x80L
    hi <- 0xBFL
    if (lead == 0xE0L) lo <- 0xA0L
    if (lead == 0xEDL) hi <- 0x9FL
    if (lead == 0xF0L) lo <- 0x90L
    if (lead == 0xF4L) hi <- 0x8FL
    ok <- cont[[1L]] >= lo && cont[[1L]] <= hi &&
      all(cont >= 0x80L & cont <= 0xBFL)
    if (ok) {
      skip_to <- pos + need
    } else {
      bad[[pos]] <- TRUE
    }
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
  n <- length(v)
  starts <- function(x) n >= length(x) && identical(v[seq_along(x)], x)
  from <- NULL
  skip <- 0L
  if (starts(c(0x00L, 0x00L, 0xFEL, 0xFFL))) {
    from <- "UTF-32BE"
    skip <- 4L
  } else if (starts(c(0xFFL, 0xFEL, 0x00L, 0x00L))) {
    from <- "UTF-32LE"
    skip <- 4L
  } else if (starts(c(0xFEL, 0xFFL))) {
    from <- "UTF-16BE"
    skip <- 2L
  } else if (starts(c(0xFFL, 0xFEL))) {
    from <- "UTF-16LE"
    skip <- 2L
  } else if (rfc9309_nul_by_letter_v1(v)) {
    from <- if (n >= 2L && v[[1L]] != 0L && v[[2L]] == 0L) {
      "UTF-16LE"
    } else {
      "UTF-16BE"
    }
  }
  if (!is.null(from)) {
    payload <- if (n > skip) b[(skip + 1L):n] else raw(0)
    converted <- iconv(list(payload), from, "UTF-8", toRaw = TRUE)[[1L]]
    if (!is.null(converted)) {
      return(converted)
    }
    return(b)
  }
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
  wide_bom <- length(v) >= 2L &&
    (identical(v[1:2], c(0xFFL, 0xFEL)) || identical(v[1:2], c(0xFEL, 0xFFL)))
  trig <- c(
    encoding = any(invalid) || wide_bom || rfc9309_nul_by_letter_v1(v),
    bom = FALSE, nul = FALSE, final_line = FALSE
  )
  check_invalid <- FALSE
  if (x[["encoding"]] == "skip") {
    check_invalid <- TRUE
  } else if (x[["encoding"]] == "drop") {
    b <- b[!invalid]
  } else if (x[["encoding"]] == "transcode") {
    b <- rfc9309_transcode_v1(b)
    check_invalid <- TRUE
  }
  v <- as.integer(b)
  sig <- length(v) >= 3L && identical(v[1:3], c(0xEFL, 0xBBL, 0xBFL))
  trig[["bom"]] <- sig
  if (sig && x[["bom"]] == "ignore") {
    b <- b[-(1:3)]
  }
  has_nul <- any(b == as.raw(0))
  trig[["nul"]] <- has_nul
  if (has_nul && x[["nul"]] == "strip") {
    b <- b[b != as.raw(0)]
  }
  split <- rfc9309_split_lines_v1(b)
  lines <- split$lines
  malformed <- logical(length(lines))
  if (!split$terminated && length(lines) > 0L) {
    last <- lines[[length(lines)]]
    content <- rfc9309_strip_comment_ws_v1(last)
    trig[["final_line"]] <- length(content) > 0L
    if (trig[["final_line"]] && x[["final_line"]] == "drop") {
      lines <- lines[-length(lines)]
      malformed <- malformed[-length(malformed)]
    }
  }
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
    if (check_invalid && any(rfc9309_utf8_invalid_v1(lines[[k]]))) {
      malformed[[k]] <- TRUE
    }
  }
  list(lines = lines, malformed = malformed, triggers = trig)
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
  nx <- length(x)
  ny <- length(y)
  if (abs(nx - ny) > 1L || identical(x, y)) {
    return(FALSE)
  }
  letter <- function(ch) grepl("^[A-Za-z]$", ch)
  if (nx == ny) {
    diff <- which(x != y)
    edited <- c(x[diff], y[diff])
    if (length(diff) == 1L) {
      return(all(letter(edited)))
    }
    return(length(diff) == 2L && diff[[2L]] == diff[[1L]] + 1L &&
             x[[diff[[1L]]]] == y[[diff[[2L]]]] &&
             x[[diff[[2L]]]] == y[[diff[[1L]]]] &&
             all(letter(edited)))
  }
  if (nx > ny) {
    tmp <- x
    x <- y
    y <- tmp
  }
  # y is one longer: deleting one of its letters gives x.
  for (k in seq_along(y)) {
    if (letter(y[[k]]) && identical(y[-k], x)) {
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
  text <- if (any(v >= 0x80L) || any(v == 0L)) NA_character_ else
    rawToChar(value)
  if (!is.na(text) && grepl("^([A-Za-z_-]+|\\*)$", text)) {
    return(list(agent = text, invalid = FALSE))
  }
  if (reading == "skip") {
    return(list(agent = NULL, invalid = TRUE))
  }
  if (reading == "opaque") {
    return(list(agent = NA_character_, invalid = TRUE))
  }
  # prefix: the longest prefix that is a product-token.
  if (length(v) > 0L && v[[1L]] == 0x2AL) {
    return(list(agent = "*", invalid = TRUE))
  }
  ok <- rfc9309_ascii_letter_v1(v) | v == 0x2DL | v == 0x5FL
  run <- if (all(ok)) length(v) else which(!ok)[[1L]] - 1L
  agent <- if (run > 0L) rawToChar(value[seq_len(run)]) else NA_character_
  list(agent = agent, invalid = TRUE)
}

# A rule's pattern under the pattern points, or NULL when the line is
# skipped. Also returns the rule-level triggers its raw value fires.
rfc9309_rule_pattern_v1 <- function(value, x) {
  v <- as.integer(value)
  ws <- rfc9309_ws_octet_v1(v, x[["del_octet"]] == "control")
  trig <- c(
    # Under `del_octet = control` a DEL is one of the octets `pattern_ws`
    # reads, so it fires that trigger too (2.4's contract, self-test C).
    pattern_ws = any(ws),
    del_octet = any(v == 0x7FL),
    slashless_star = length(v) > 0L && v[[1L]] == 0x2AL,
    slashless_other = length(v) > 0L && !v[[1L]] %in% c(0x2FL, 0x2AL),
    inner_dollar = sum(v == 0x24L) > 1L ||
      (any(v == 0x24L) && v[[length(v)]] != 0x24L)
  )
  pattern <- value
  if (any(ws)) {
    if (x[["pattern_ws"]] == "skip") {
      return(list(pattern = NULL, triggers = trig))
    }
    if (x[["pattern_ws"]] == "cut") {
      pattern <- value[seq_len(which(ws)[[1L]] - 1L)]
    }
  }
  pv <- as.integer(pattern)
  # The pattern's octets as written in the file, before `prefix_slash`
  # adds a `/` (`specificity = as_written`, 4.6).
  written <- length(pv)
  if (length(pv) > 0L) {
    if (pv[[1L]] == 0x2AL && x[["slashless_star"]] == "grammar") {
      return(list(pattern = NULL, triggers = trig))
    }
    if (!pv[[1L]] %in% c(0x2FL, 0x2AL)) {
      if (x[["slashless_other"]] == "skip") {
        return(list(pattern = NULL, triggers = trig))
      }
      pattern <- c(as.raw(0x2F), pattern)
      pv <- as.integer(pattern)
    }
    dollars <- which(pv == 0x24L)
    inner <- length(dollars) > 1L ||
      (length(dollars) == 1L && dollars[[1L]] != length(pv))
    if (inner && x[["inner_dollar"]] == "skip") {
      return(list(pattern = NULL, triggers = trig))
    }
  }
  list(pattern = pattern, written = written, triggers = trig)
}

# Stage 2 under one reading: the groups, the rules outside any group, and
# the group-stage triggers.
rfc9309_stage_groups_v1 <- function(lines, malformed, x,
                                    pre = rfc9309_preparse_v1(lines)) {
  trig <- c(
    misspelling = FALSE, ua_value = FALSE, pattern_ws = FALSE,
    del_octet = FALSE, slashless_star = FALSE, slashless_other = FALSE,
    inner_dollar = FALSE, pre_group_rule = FALSE
  )
  groups <- list()
  outside <- list()
  current <- 0L
  has_rule <- FALSE
  for (k in seq_along(pre)) {
    p <- pre[[k]]
    if (malformed[[k]] || is.null(p)) next
    if (p$any_near) trig[["misspelling"]] <- TRUE
    key <- p$exact
    if (is.na(key) && x[["misspelling"]] == "one_edit") key <- p$near
    if (is.na(key)) next
    if (key == "user-agent") {
      agent <- rfc9309_agent_v1(p$value, x[["ua_value"]])
      if (agent$invalid) trig[["ua_value"]] <- TRUE
      if (is.null(agent$agent)) next
      if (current == 0L || has_rule) {
        groups[[length(groups) + 1L]] <- list(agents = character(),
                                               rules = list())
        current <- length(groups)
        has_rule <- FALSE
      }
      groups[[current]]$agents <- c(groups[[current]]$agents, agent$agent)
      next
    }
    rule <- rfc9309_rule_pattern_v1(p$value, x)
    for (t in names(rule$triggers)) {
      if (rule$triggers[[t]]) trig[[t]] <- TRUE
    }
    if (is.null(rule$pattern)) next
    # `key` names the pattern, and its length as written, for the per-rule
    # match cache.
    record <- list(type = key, line = k, value = p$value,
                   pattern = rule$pattern, written = rule$written,
                   key = paste(c(rule$written, as.integer(rule$pattern)),
                               collapse = " "))
    if (current == 0L) {
      outside[[length(outside) + 1L]] <- record
      trig[["pre_group_rule"]] <- TRUE
    } else {
      groups[[current]]$rules[[length(groups[[current]]$rules) + 1L]] <-
        record
      has_rule <- TRUE
    }
  }
  list(groups = groups, outside = outside, triggers = trig)
}

# The rules for the token (section 5): its own groups merged, else the `*`
# groups under `wildcard_groups`; rules outside any group join as a `*`
# group under `pre_group_rule = global`.
rfc9309_select_v1 <- function(stage, token, x) {
  groups <- stage$groups
  if (x[["pre_group_rule"]] == "global" && length(stage$outside) > 0L) {
    groups <- c(list(list(agents = "*", rules = stage$outside)), groups)
  }
  lower <- ascii_lower(token)
  own <- vapply(groups, function(g) {
    any(!is.na(g$agents) & ascii_lower(g$agents) == lower)
  }, logical(1L))
  star <- vapply(groups, function(g) any(!is.na(g$agents) & g$agents == "*"),
                 logical(1L))
  trig <- c(wildcard_groups = !any(own) && sum(star) >= 2L)
  if (any(own)) {
    picked <- groups[own]
    group_token <- token
  } else if (any(star)) {
    picked <- groups[star]
    if (x[["wildcard_groups"]] == "first") picked <- picked[1L]
    if (x[["wildcard_groups"]] == "last") picked <- picked[length(picked)]
    group_token <- "*"
  } else {
    picked <- list()
    group_token <- NA_character_
  }
  rules <- unlist(lapply(picked, `[[`, "rules"), recursive = FALSE)
  if (length(rules) > 0L) {
    rules <- rules[order(vapply(rules, `[[`, integer(1L), "line"))]
  }
  list(rules = rules, group_token = group_token, triggers = trig)
}

# --- Stage 3: canonical forms and matching -----------------------------------

# The canonical form of a reserved octet (`reserved_class`, 4.5) at a
# component of the target: "path", "sep" (the target's first raw `?`) or
# "query".
rfc9309_reserved_form_v1 <- function(v, raw, comp, reading) {
  ch <- intToUtf8(v)
  if (reading == "as_written") {
    return(if (raw) ch else rfc9309_pct_v1(v))
  }
  if (comp == "sep") {
    if (raw && v == 0x3FL) {
      return("?")
    }
    comp <- "path"
  }
  data <- if (comp == "path") {
    if (v == 0x2FL) {
      FALSE
    } else if (reading == "figure4_data") {
      TRUE
    } else {
      v %in% c(0x3FL, 0x3DL)
    }
  } else {
    if (v == 0x3DL) {
      FALSE
    } else if (reading == "figure4_data") {
      TRUE
    } else {
      v %in% c(0x2FL, 0x3FL, 0x3AL)
    }
  }
  if (data) {
    return(rfc9309_pct_v1(v))
  }
  if (raw) ch else rfc9309_pct_v1(v)
}

# The canonical form of one unit (3.2, step 3) on `side` ("target" or
# "rule") at component `comp`. `kind` is 1 raw, 2 escape, 3 lone `%`, 4 a
# rule's data `$` (`inner_dollar = literal`).
rfc9309_unit_form_v1 <- function(kind, v, side, comp, x) {
  if (kind == 3L) {
    return(rfc9309_lone_percent_form_v1(x[["other_ascii"]]))
  }
  if (kind == 4L || (kind == 1L && side == "target")) {
    fig6 <- if (kind == 4L || v %in% c(0x2AL, 0x24L)) {
      rfc9309_figure6_form_v1(v)
    }
    if (!is.null(fig6)) {
      return(fig6)
    }
  }
  raw <- kind == 1L
  cls <- rfc9309_octet_class_v1(v)
  if (cls == "unreserved") {
    if (raw || side == "target" || x[["rule_decoding"]] == "decode") {
      return(intToUtf8(v))
    }
    return(rfc9309_pct_v1(v))
  }
  if (cls == "nonascii") {
    return(rfc9309_pct_v1(v))
  }
  if (cls == "reserved") {
    return(rfc9309_reserved_form_v1(v, raw, comp, x[["reserved_class"]]))
  }
  if (raw && x[["other_ascii"]] == "distinct") {
    return(rawToChar(as.raw(v)))
  }
  rfc9309_pct_v1(v)
}

# The canonical target under one reading: its octets as a character vector,
# the component and unit start of each, and its trigger-relevant facts.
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
  chars <- strsplit(paste(forms, collapse = ""), "", fixed = TRUE)[[1L]]
  list(
    chars = chars,
    string = paste(forms, collapse = ""),
    comp = rep(comps, widths),
    bound = c(rep(rep(c(TRUE, FALSE), length(widths)),
                  as.vector(rbind(rep(1L, length(widths)), widths - 1L))),
              TRUE),
    has_query = sep <= n
  )
}

# A rule's pattern as tokens: "star", "end", or a literal with its form at
# each component and `n`, the units it holds. Consecutive literal units whose
# form does not depend on the component are joined into one literal, which
# compares the same octets in one step.
rfc9309_rule_tokens_v1 <- function(pattern, x) {
  units <- rfc9309_units_v1(pattern)
  kind <- units$kind
  value <- units$value
  n <- length(kind)
  dollars <- which(kind == 1L & value == 0x24L)
  last_dollar <- if (length(dollars) > 0L) dollars[[length(dollars)]] else 0L
  is_last <- last_dollar == n
  op <- rep("lit", n)
  op[kind == 1L & value == 0x2AL] <- "star"
  dollar_end <- kind == 1L & value == 0x24L &
    (x[["inner_dollar"]] != "literal" | (seq_len(n) == last_dollar & is_last))
  op[dollar_end] <- "end"
  kd <- kind
  kd[op == "lit" & kind == 1L & value == 0x24L] <- 4L
  comps <- c("path", "sep", "query")
  forms <- matrix("", n, 3L, dimnames = list(NULL, comps))
  plain <- op == "lit" & kd == 1L &
    rfc9309_octet_class_v1(value) == "unreserved"
  forms[plain, ] <- intToUtf8(value[plain], multiple = TRUE)
  for (k in which(op == "lit" & !plain)) {
    for (comp in comps) {
      forms[k, comp] <- rfc9309_unit_form_v1(kd[[k]], value[[k]], "rule",
                                             comp, x)
    }
  }
  fixed <- forms[, 1L] == forms[, 2L] & forms[, 1L] == forms[, 3L]
  tokens <- list()
  k <- 1L
  while (k <= n) {
    if (op[[k]] != "lit") {
      tokens[[length(tokens) + 1L]] <- list(op = op[[k]])
      k <- k + 1L
      next
    }
    j <- k
    if (fixed[[k]]) {
      while (j < n && op[[j + 1L]] == "lit" && fixed[[j + 1L]]) j <- j + 1L
    }
    run <- vapply(comps, function(comp) paste(forms[k:j, comp], collapse = ""),
                  character(1L))
    tokens[[length(tokens) + 1L]] <- list(op = "lit", forms = run,
                                          n = j - k + 1L)
    k <- j + 1L
  }
  tokens
}

rfc9309_fold_v1 <- function(x) {
  chartr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", "abcdefghijklmnopqrstuvwxyz", x)
}

# Match one rule's tokens against the canonical target from its first
# octet (3.2, step 4). Returns NULL when it does not match, else the largest
# literal-octet count over its matches and the largest number of target
# octets a match consumed.
rfc9309_match_v1 <- function(tokens, target, x, fold) {
  chars <- target$chars
  if (fold) chars <- rfc9309_fold_v1(chars)
  len <- length(chars)
  string <- paste(chars, collapse = "")
  reach <- c(0, rep(-Inf, len))
  unit <- x[["star_unit"]] == "unit"
  comp_index <- c(match(target$comp, c("path", "sep", "query")), NA_integer_)
  for (tok in tokens) {
    if (tok$op == "star") {
      reach <- cummax(reach)
      if (unit) reach[!target$bound] <- -Inf
    } else if (tok$op == "end") {
      keep <- reach[[len + 1L]]
      reach <- rep(-Inf, len + 1L)
      reach[[len + 1L]] <- keep
    } else {
      at <- which(is.finite(reach))
      at <- at[at <= len]
      nxt <- rep(-Inf, len + 1L)
      if (length(at) > 0L) {
        forms <- tok$forms
        if (fold) forms <- rfc9309_fold_v1(forms)
        form_at <- forms[comp_index[at]]
        width <- nchar(form_at, type = "bytes")
        ok <- at + width - 1L <= len
        hit <- ok & substring(string, at, at + width - 1L) == form_at
        dest <- at[hit] + width[hit]
        val <- reach[at[hit]] + width[hit]
        for (j in seq_along(dest)) {
          if (val[[j]] > nxt[[dest[[j]]]]) nxt[[dest[[j]]]] <- val[[j]]
        }
      }
      reach <- nxt
    }
    if (!any(is.finite(reach))) {
      return(NULL)
    }
  }
  ends <- which(is.finite(reach))
  list(literal = max(reach[ends]), consumed = max(ends) - 1L)
}

# Two keys of a canonical pattern for the tie readings: `identical`, the
# pattern's canonical spelling at path forms, and `same_set`, a normal form
# of the set of targets it matches (runs of `*` joined, a final `*` without
# `$` dropped, everything after a `$` cut, a final `*$` dropped).
rfc9309_pattern_keys_v1 <- function(tokens, fold) {
  spell <- vapply(tokens, function(tok) {
    switch(tok$op, star = "\001", end = "\002", tok$forms[["path"]])
  }, character(1L))
  if (fold) spell <- rfc9309_fold_v1(spell)
  identical_key <- paste(spell, collapse = "")
  set <- spell
  end <- which(set == "\002")
  if (length(end) > 0L) {
    after <- set[seq_along(set) > end[[1L]]]
    set <- if (any(after != "\001")) "\003" else set[seq_len(end[[1L]])]
  } else {
    while (length(set) > 0L && set[[length(set)]] == "\001") {
      set <- set[-length(set)]
    }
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

# Stage 3 under one reading: every selected rule's match against the
# target, under both `path_case` readings, with its counts per
# `specificity` reading, and the match-stage triggers. `memo(key, compute)`
# caches a value under `key` in a cache of one row (one target), so a rule's
# match is computed once per row and reading of the points it reads
# (rfc9309_rule_match_v1()). The keys name no target: an environment's
# names are symbols, which R never frees, so a key per target would grow
# the session with every distinct URL.
rfc9309_stage_matches_v1 <- function(rules, target_units, x,
                                     memo = function(key, compute) compute()) {
  target <- memo(
    paste("target", x[["reserved_class"]], x[["other_ascii"]], sep = "|"),
    function() rfc9309_canonical_target_v1(target_units, x)
  )
  trig <- c(empty_pattern = FALSE, rule_decoding = FALSE,
            reserved_class = target$has_query, other_ascii = FALSE,
            star_unit = FALSE, path_case = FALSE)
  # The target's own octets: an escaped reserved octet, a raw reserved octet
  # in the path other than `/`, `*` and `$`, or an other-ASCII octet.
  tk <- target_units$kind
  tv <- target_units$value
  tcls <- rfc9309_octet_class_v1(tv)
  sep <- which(tk == 1L & tv == 0x3FL)
  in_path <- if (length(sep) > 0L) seq_along(tk) < sep[[1L]] else
    rep(TRUE, length(tk))
  if (any(tk == 2L & tcls == "reserved") ||
        any(tk == 1L & tcls == "reserved" & in_path &
              !tv %in% c(0x2FL, 0x2AL, 0x24L))) {
    trig[["reserved_class"]] <- TRUE
  }
  if (any(tcls == "other" | tk == 3L)) trig[["other_ascii"]] <- TRUE
  rule_scope <- paste(c("rule",
                        x[c("inner_dollar", "other_ascii", "rule_decoding",
                            "reserved_class", "star_unit")], ""),
                      collapse = "|")
  out <- vector("list", length(rules))
  for (k in seq_along(rules)) {
    rule <- rules[[k]]
    if (length(rule$pattern) == 0L) {
      trig[["empty_pattern"]] <- TRUE
      if (x[["empty_pattern"]] == "all") {
        counts <- c(canonical_literal = 0, canonical_all = 0,
                    represented = 0, as_written = 0, matched = 0)
        keys <- list(identical = "", same_set = "")
        out[[k]] <- list(type = rule$type, line = rule$line, rule = rule,
                         sensitive = counts, insensitive = counts,
                         keys_sensitive = keys, keys_insensitive = keys)
      }
      next
    }
    m <- memo(paste0(rule_scope, rule$key), function() {
      rfc9309_rule_match_v1(rule$pattern, rule$written, target, x)
    })
    trig <- trig | m$triggers[names(trig)]
    if (is.null(m$sensitive) && is.null(m$insensitive)) next
    out[[k]] <- list(
      type = rule$type, line = rule$line, rule = rule,
      sensitive = m$sensitive, insensitive = m$insensitive,
      keys_sensitive = m$keys_sensitive, keys_insensitive = m$keys_insensitive
    )
  }
  out <- out[!vapply(out, is.null, logical(1L))]
  if (rfc9309_fold_moves_ties_v1(out)) trig[["path_case"]] <- TRUE
  list(matches = out, target = target$string, triggers = trig)
}

# The rest of the `path_case` trigger (2.4's contract): whether folding
# changes the tie keys as the decision reads them. A rule matched under one
# `path_case` reading only has already fired the trigger by its counts; for
# the rules matched under both, the decision reads the keys only by asking
# whether an allow's key equals a disallow's, so the trigger fires when
# folding changes any such equality.
rfc9309_fold_moves_ties_v1 <- function(matches) {
  both <- Filter(function(m) {
    !is.null(m$sensitive) && !is.null(m$insensitive)
  }, matches)
  type <- vapply(both, `[[`, character(1L), "type")
  if (!any(type == "allow") || !any(type == "disallow")) {
    return(FALSE)
  }
  keys <- function(set, case, kind) {
    vapply(set, function(m) m[[case]][[kind]], character(1L))
  }
  for (kind in c("identical", "same_set")) {
    equal <- function(case) {
      outer(keys(both[type == "allow"], case, kind),
            keys(both[type == "disallow"], case, kind), `==`)
    }
    if (!identical(equal("keys_sensitive"), equal("keys_insensitive"))) {
      return(TRUE)
    }
  }
  FALSE
}

# One non-empty rule's match against the canonical target: its counts under
# each `path_case` reading (NULL where it does not match), its tie keys, and
# the triggers it fires. It reads the pattern, its length as written, the
# target and the points `inner_dollar`, `other_ascii`, `rule_decoding`,
# `reserved_class` and `star_unit`, and nothing else.
rfc9309_rule_match_v1 <- function(pattern, written, target, x) {
  trig <- c(empty_pattern = FALSE, rule_decoding = FALSE,
            reserved_class = FALSE, other_ascii = FALSE, star_unit = FALSE,
            path_case = FALSE)
  units <- rfc9309_units_v1(pattern)
  ucls <- rfc9309_octet_class_v1(units$value)
  if (any(units$kind == 2L & ucls == "unreserved")) {
    trig[["rule_decoding"]] <- TRUE
  }
  if (any(units$kind == 2L & ucls == "reserved") ||
        any(units$kind == 1L & ucls == "reserved" &
              !units$value %in% c(0x2FL, 0x2AL, 0x24L))) {
    trig[["reserved_class"]] <- TRUE
  }
  if (any(ucls == "other" | units$kind == 3L)) {
    trig[["other_ascii"]] <- TRUE
  }
  tokens <- rfc9309_rule_tokens_v1(pattern, x)
  ops <- vapply(tokens, `[[`, character(1L), "op")
  if (any(target$chars == "%")) {
    hex_chars <- c(as.character(0:9), LETTERS[1:6], letters[1:6])
    for (s in which(ops == "star")) {
      nxt <- s + 1L
      while (nxt <= length(tokens) && ops[[nxt]] == "star") nxt <- nxt + 1L
      if (nxt <= length(tokens) && ops[[nxt]] == "lit") {
        first <- substr(tokens[[nxt]]$forms, 1L, 1L)
        if (any(first %in% hex_chars)) trig[["star_unit"]] <- TRUE
      }
    }
  }
  n_ops <- sum(ops != "lit")
  n_lits <- sum(vapply(tokens[ops == "lit"], `[[`, integer(1L), "n"))
  counts_for <- function(m) {
    if (is.null(m)) {
      return(NULL)
    }
    c(canonical_literal = m$literal, canonical_all = m$literal + n_ops,
      represented = n_lits, as_written = written,
      matched = m$consumed)
  }
  sensitive <- counts_for(rfc9309_match_v1(tokens, target, x, FALSE))
  insensitive <- counts_for(rfc9309_match_v1(tokens, target, x, TRUE))
  if (!identical(sensitive, insensitive)) trig[["path_case"]] <- TRUE
  list(
    sensitive = sensitive, insensitive = insensitive,
    keys_sensitive = rfc9309_pattern_keys_v1(tokens, FALSE),
    keys_insensitive = rfc9309_pattern_keys_v1(tokens, TRUE),
    triggers = trig
  )
}

# --- Stage 4: the decision (4.6) ---------------------------------------------

# The answer under the decision points, from the matches of one reading.
# Returns the decision, the deciding match (NULL for none) and the
# decision-stage triggers.
rfc9309_decide_v1 <- function(stage, x) {
  case <- x[["path_case"]]
  counts_name <- if (case == "sensitive") "sensitive" else "insensitive"
  keys_name <- if (case == "sensitive") "keys_sensitive" else
    "keys_insensitive"
  matches <- Filter(function(m) !is.null(m[[counts_name]]), stage$matches)
  type <- vapply(matches, `[[`, character(1L), "type")
  allows <- matches[type == "allow"]
  disallows <- matches[type == "disallow"]
  target <- stage$target
  query <- startsWith(target, "/robots.txt?")
  trig <- c(specificity = length(allows) > 0L && length(disallows) > 0L,
            tie = FALSE, robots_txt_query = query && length(disallows) > 0L)
  if (trig[["specificity"]]) {
    for (s in rfc9309_variant_points_v1()$specificity$readings) {
      best_a <- max(vapply(allows, function(m) m[[counts_name]][[s]], 1))
      best_d <- max(vapply(disallows, function(m) m[[counts_name]][[s]], 1))
      if (best_a == best_d) trig[["tie"]] <- TRUE
    }
  }
  implicit <- function() {
    list(decision = "allow", reason = "robots_txt_implicit_allow",
         match = NULL, triggers = trig)
  }
  if (identical(target, "/robots.txt")) {
    return(implicit())
  }
  if (query && x[["robots_txt_query"]] == "any_query") {
    return(implicit())
  }
  if (length(matches) == 0L) {
    return(list(decision = "allow", reason = "default_allow", match = NULL,
                triggers = trig))
  }
  spec <- x[["specificity"]]
  score <- function(set) vapply(set, function(m) m[[counts_name]][[spec]], 1)
  best <- function(set) {
    sc <- score(set)
    top <- set[sc == max(sc)]
    top[[which.min(vapply(top, `[[`, integer(1L), "line"))]]
  }
  if (length(disallows) == 0L) {
    return(list(decision = "allow", reason = "rule_allow",
                match = best(allows), triggers = trig))
  }
  if (length(allows) == 0L) {
    return(list(decision = "disallow", reason = "rule_disallow",
                match = best(disallows), triggers = trig))
  }
  sa <- score(allows)
  sd <- score(disallows)
  if (max(sa) > max(sd)) {
    return(list(decision = "allow", reason = "rule_allow",
                match = best(allows), triggers = trig))
  }
  if (max(sd) > max(sa)) {
    return(list(decision = "disallow", reason = "rule_disallow",
                match = best(disallows), triggers = trig))
  }
  top_a <- allows[sa == max(sa)]
  top_d <- disallows[sd == max(sd)]
  pair_equal <- function(key) {
    ka <- vapply(top_a, function(m) m[[keys_name]][[key]], character(1L))
    kd <- vapply(top_d, function(m) m[[keys_name]][[key]], character(1L))
    any(ka %in% kd)
  }
  allow <- switch(
    x[["tie"]],
    allow_all = TRUE,
    allow_identical = pair_equal("identical"),
    allow_same_set = pair_equal("same_set"),
    disallow_all = FALSE
  )
  if (allow) {
    return(list(decision = "allow", reason = "rule_allow",
                match = best(allows), triggers = trig))
  }
  list(decision = "disallow", reason = "rule_disallow",
       match = best(disallows), triggers = trig)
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
# its keys name neither (rfc9309_stage_matches_v1() says why they must not).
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
              "slashless_star", "slashless_other", "inner_dollar")
  select <- c(groups, "pre_group_rule", "wildcard_groups")
  matches <- c(select, "empty_pattern", "rule_decoding", "reserved_class",
               "other_ascii", "star_unit")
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
  groups <- rfc9309_cached_v1(body_cache, "groups", x, keys$groups,
                              function() {
    rfc9309_stage_groups_v1(lines$lines, lines$malformed, x, pre)
  })
  selected <- rfc9309_cached_v1(body_cache, "select", x, keys$select,
                                function() {
    rfc9309_select_v1(groups, ctx$token, x)
  }, scope = ctx$token)
  matches <- rfc9309_cached_v1(row_cache, "matches", x, keys$matches,
                               function() {
    rfc9309_stage_matches_v1(
      selected$rules, ctx$target_units, x,
      memo = function(key, compute) rfc9309_memo_v1(row_cache, key, compute)
    )
  })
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

# The closure of 2.4 for one row: `p`'s evaluation, the closed trigger set,
# and the basis with its points. `ceiling` is `C`.
rfc9309_row_v1 <- function(body, url, token,
                           shared = rfc9309_body_context_v1(body),
                           ceiling = rfc9309_closure_ceiling_v1()) {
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
    evaluated <- lapply(combos, function(x) rfc9309_evaluate_v1(ctx, x))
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
