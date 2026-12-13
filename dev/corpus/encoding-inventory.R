#!/usr/bin/env Rscript
#
# Encoding-variant candidate inventory (ROBO-orajbfhj). Usage:
# dev/corpus/README.md, "Encoding-variant candidate inventory".
#
#   Rscript dev/corpus/encoding-inventory.R --snapshot <dir> \
#     [--snapshot <truncated dir>] --out <dir>
#   Rscript dev/corpus/encoding-inventory.R --source <source-list.rds> \
#     --bodies <bodies.rds> --out <dir>
#
# Finds, within each group of each body, Allow and Disallow values that spell
# the same bytes differently (percent escapes, hex case, NFC and NFD, double
# encoding, dot segments) or that look alike (ASCII transliteration,
# confusable letters). Each candidate keeps its value bytes, its directive,
# its source span in the body, its group and that group's agent values, and
# its chronological occurrences with their capture state. Discovery only:
# nothing is evaluated, decoded into a body, or claimed equivalent.
#
# Reads an import-cc.R snapshot unchanged (occurrences.csv and
# <sha256>/robots.rds), or the ROBO-bwjxlnud source list with its bodies,
# which carries no dates and no truncation: there every state is unknown.
# Grouping is by exact key and is not backend-faithful; see "Grouping" in
# dev/corpus/README.md for where to read Google's groups.
# Nothing is written inside a git work tree; every output is private.

# The relationship kinds, a closed set: a pair gets one or more of these.
EI_KINDS <- c(
  "utf8_escape", "hex_case", "unreserved_escape", "reserved_escape",
  "unsafe_escape", "double_encoding", "mixed_escape", "dot_segment",
  "nfc_nfd", "malformed_escape", "transliteration", "confusable"
)
EI_UNCERTAIN_KINDS <- c("mixed_escape", "malformed_escape")

# ASCII bytes RFC 3986 calls unreserved, and the reserved delimiters. `*` and
# `$` are robots.txt pattern characters: written raw they keep a key of their
# own, so a wildcard never pairs with its escape.
EI_UNRESERVED <- c(0x30:0x39, 0x41:0x5a, 0x61:0x7a, 0x2d, 0x2e, 0x5f, 0x7e)
EI_RESERVED <- as.integer(charToRaw(":/?#[]@!&'()+,;=*$"))
EI_PATTERN <- c(0x2aL, 0x24L)

# Canonical decompositions (NFD) of U+00C0..U+017F, Latin-1 Supplement and
# Latin Extended-A, from Unicode's UnicodeData. A precomposed letter outside
# this range is not decomposed, so its NFC/NFD pair is not found. Combining
# marks are not reordered.
EI_NFD_TABLE <- paste0(
  "00C0:0041 0300;00C1:0041 0301;00C2:0041 0302;00C3:0041 0303;",
  "00C4:0041 0308;00C5:0041 030A;00C7:0043 0327;00C8:0045 0300;",
  "00C9:0045 0301;00CA:0045 0302;00CB:0045 0308;00CC:0049 0300;",
  "00CD:0049 0301;00CE:0049 0302;00CF:0049 0308;00D1:004E 0303;",
  "00D2:004F 0300;00D3:004F 0301;00D4:004F 0302;00D5:004F 0303;",
  "00D6:004F 0308;00D9:0055 0300;00DA:0055 0301;00DB:0055 0302;",
  "00DC:0055 0308;00DD:0059 0301;00E0:0061 0300;00E1:0061 0301;",
  "00E2:0061 0302;00E3:0061 0303;00E4:0061 0308;00E5:0061 030A;",
  "00E7:0063 0327;00E8:0065 0300;00E9:0065 0301;00EA:0065 0302;",
  "00EB:0065 0308;00EC:0069 0300;00ED:0069 0301;00EE:0069 0302;",
  "00EF:0069 0308;00F1:006E 0303;00F2:006F 0300;00F3:006F 0301;",
  "00F4:006F 0302;00F5:006F 0303;00F6:006F 0308;00F9:0075 0300;",
  "00FA:0075 0301;00FB:0075 0302;00FC:0075 0308;00FD:0079 0301;",
  "00FF:0079 0308;0100:0041 0304;0101:0061 0304;0102:0041 0306;",
  "0103:0061 0306;0104:0041 0328;0105:0061 0328;0106:0043 0301;",
  "0107:0063 0301;0108:0043 0302;0109:0063 0302;010A:0043 0307;",
  "010B:0063 0307;010C:0043 030C;010D:0063 030C;010E:0044 030C;",
  "010F:0064 030C;0112:0045 0304;0113:0065 0304;0114:0045 0306;",
  "0115:0065 0306;0116:0045 0307;0117:0065 0307;0118:0045 0328;",
  "0119:0065 0328;011A:0045 030C;011B:0065 030C;011C:0047 0302;",
  "011D:0067 0302;011E:0047 0306;011F:0067 0306;0120:0047 0307;",
  "0121:0067 0307;0122:0047 0327;0123:0067 0327;0124:0048 0302;",
  "0125:0068 0302;0128:0049 0303;0129:0069 0303;012A:0049 0304;",
  "012B:0069 0304;012C:0049 0306;012D:0069 0306;012E:0049 0328;",
  "012F:0069 0328;0130:0049 0307;0134:004A 0302;0135:006A 0302;",
  "0136:004B 0327;0137:006B 0327;0139:004C 0301;013A:006C 0301;",
  "013B:004C 0327;013C:006C 0327;013D:004C 030C;013E:006C 030C;",
  "0143:004E 0301;0144:006E 0301;0145:004E 0327;0146:006E 0327;",
  "0147:004E 030C;0148:006E 030C;014C:004F 0304;014D:006F 0304;",
  "014E:004F 0306;014F:006F 0306;0150:004F 030B;0151:006F 030B;",
  "0154:0052 0301;0155:0072 0301;0156:0052 0327;0157:0072 0327;",
  "0158:0052 030C;0159:0072 030C;015A:0053 0301;015B:0073 0301;",
  "015C:0053 0302;015D:0073 0302;015E:0053 0327;015F:0073 0327;",
  "0160:0053 030C;0161:0073 030C;0162:0054 0327;0163:0074 0327;",
  "0164:0054 030C;0165:0074 030C;0168:0055 0303;0169:0075 0303;",
  "016A:0055 0304;016B:0075 0304;016C:0055 0306;016D:0075 0306;",
  "016E:0055 030A;016F:0075 030A;0170:0055 030B;0171:0075 030B;",
  "0172:0055 0328;0173:0075 0328;0174:0057 0302;0175:0077 0302;",
  "0176:0059 0302;0177:0079 0302;0178:0059 0308;0179:005A 0301;",
  "017A:007A 0301;017B:005A 0307;017C:007A 0307;017D:005A 030C;",
  "017E:007A 030C"
)

# Letters an ASCII transliteration writes as other ASCII letters (beyond
# dropping combining marks): German, Nordic, Polish and Croatian.
EI_TRANSLIT_TABLE <- paste0(
  "00DF:0073 0073;00C6:0041 0045;00E6:0061 0065;00D8:004F;00F8:006F;",
  "0152:004F 0045;0153:006F 0065;0141:004C;0142:006C;0110:0044;0111:0064"
)

# Cyrillic and Greek letters that look like a Latin letter, a small subset of
# Unicode's confusables.txt. Anything outside it is not found.
EI_CONFUSABLE_TABLE <- paste0(
  "0430:0061;0435:0065;043E:006F;0440:0070;0441:0063;0443:0079;0445:0078;",
  "0456:0069;0458:006A;0455:0073;0410:0041;0412:0042;0415:0045;041A:004B;",
  "041C:004D;041D:0048;041E:004F;0420:0050;0421:0043;0422:0054;0425:0058;",
  "03BF:006F;039F:004F;03B1:0061;03BD:0076;03C1:0070;0391:0041;0392:0042;",
  "0395:0045;0396:005A;0397:0048;0399:0049;039A:004B;039C:004D;039D:004E;",
  "03A1:0050;03A4:0054;03A7:0058;03A5:0059"
)

EI_CACHE <- new.env(parent = emptyenv())

# A table string as a list of code-point vectors named by decimal code point,
# parsed once.
ei_table <- function(name) {
  if (is.null(EI_CACHE[[name]])) {
    entries <- strsplit(strsplit(get(name), ";", fixed = TRUE)[[1L]],
                        ":", fixed = TRUE)
    EI_CACHE[[name]] <- stats::setNames(
      lapply(entries, function(e) {
        strtoi(strsplit(e[[2L]], " ", fixed = TRUE)[[1L]], 16L)
      }),
      vapply(entries, function(e) {
        as.character(strtoi(e[[1L]], 16L))
      }, character(1))
    )
  }
  EI_CACHE[[name]]
}

# A key's bytes with ASCII A-Z lowered, as a string; NA when a byte is not
# ASCII (no key the inventory reads has one). Folding the integers, not a
# string, keeps a non-UTF-8 key from reaching chartr() in a UTF-8 locale.
ei_key <- function(bytes) {
  b <- as.integer(bytes)
  if (any(b >= 0x80L)) {
    return(NA_character_)
  }
  up <- b >= 0x41L & b <= 0x5aL
  b[up] <- b[up] + 0x20L
  rawToChar(as.raw(b))
}

# Bytes as printable ASCII, every other byte (and `<`, `|`) as <HH>.
ei_show <- function(bytes) {
  b <- as.integer(bytes)
  if (!length(b)) {
    return("")
  }
  out <- sprintf("<%02X>", b)
  plain <- b > 0x20L & b < 0x7fL & b != 0x7cL & b != 0x3cL
  out[plain] <- strsplit(rawToChar(as.raw(b[plain])), "", fixed = TRUE)[[1L]]
  paste(out, collapse = "")
}

ei_hex <- function(bytes) {
  paste(sprintf("%02x", as.integer(bytes)), collapse = "")
}

# ---------------------------------------------------------------------------
# Lines and records

# The lines of a body as byte spans: `start` and `end` are 1-based offsets of
# the line's first and last byte in the body, terminator excluded (`end` is
# `start - 1` for an empty line). CR LF, a lone CR and a lone LF each end a
# line; a final terminator opens no empty line. Lines are split as the
# harness splits them, after every NUL is removed: CR NUL LF is one CR LF,
# so line numbers count the lines rule_values() sees. A NUL is no
# terminator; one between a line's last byte and its terminator stays in
# the line's span, one inside a CR NUL LF in none.
ei_lines <- function(body) {
  n <- length(body)
  if (!n) {
    return(data.frame(line = integer(), start = integer(), end = integer()))
  }
  nz <- which(body != as.raw(0L))
  b <- as.integer(body[nz])
  m <- length(b)
  lf <- b == 0x0aL
  cr <- b == 0x0dL
  next_lf <- c(lf[-1L], FALSE)
  term <- which(lf | (cr & !next_lf))
  first <- ifelse(lf[term] & c(FALSE, cr)[term], term - 1L, term)
  starts <- c(1L, nz[term] + 1L)
  ends <- c(nz[first] - 1L, n)
  if (length(term) && term[[length(term)]] == m) {
    starts <- starts[-length(starts)]
    ends <- ends[-length(ends)]
  }
  data.frame(line = seq_along(starts), start = starts, end = ends)
}

# One line as the harness evaluates it (harness.R, rule_values()): every NUL
# removed first, then the comment cut, then key and value split at the first
# `:` and trimmed of spaces and tabs. Returns the lower-cased key (ei_key()),
# the value bytes and their first and last offsets in the body (NA for an
# empty value), or NULL for a line with no `:`. `from` skips a leading BOM.
EI_LINE_RE <- "^[ \t]*([^:]*?)[ \t]*:[ \t]*(.*?)[ \t]*$"

ei_record <- function(body, from, to) {
  if (to < from) {
    return(NULL)
  }
  idx <- from:to
  keep <- idx[body[idx] != as.raw(0L)]
  hash <- which(body[keep] == as.raw(0x23L))
  if (length(hash)) {
    keep <- keep[seq_len(hash[[1L]] - 1L)]
  }
  if (!length(keep)) {
    return(NULL)
  }
  txt <- rawToChar(body[keep])
  Encoding(txt) <- "bytes"
  m <- regexpr(EI_LINE_RE, txt, perl = TRUE, useBytes = TRUE)
  if (m < 0L) {
    return(NULL)
  }
  cs <- attr(m, "capture.start")
  cl <- attr(m, "capture.length")
  key_at <- cs[[1L]] + seq_len(cl[[1L]]) - 1L
  key <- ei_key(body[keep[key_at]])
  if (cl[[2L]] > 0L) {
    at <- keep[cs[[2L]] + seq_len(cl[[2L]]) - 1L]
    value <- body[at]
    span <- c(at[[1L]], at[[length(at)]])
  } else {
    value <- raw()
    span <- c(NA_integer_, NA_integer_)
  }
  list(key = key, value = value, value_start = span[[1L]],
       value_end = span[[2L]])
}

# RFC 9309 product token: a leading run of letters, `-` and `_`.
ei_agent_kind <- function(value) {
  if (identical(value, charToRaw("*"))) {
    return("wildcard")
  }
  b <- as.integer(value)
  if (length(b) && (b[[1L]] %in% c(0x41:0x5a, 0x61:0x7a, 0x2d, 0x5f))) {
    "token"
  } else {
    "no_token"
  }
}

# The rules and groups of one body. A run of User-agent lines opens a group,
# and an Allow or Disallow line closes the run; other keys and lines without
# a `:` are skipped. Rules before any User-agent line are in group 0, which
# has no agents. Keys match ASCII-case-insensitively and exactly: no typo
# tolerance, no backend's agent reading. That is a kept limit, not a gap to
# close: the package's parse_inventory_v1(body, "google") has Google's groups.
ei_parse <- function(body) {
  lines <- ei_lines(body)
  bom <- length(body) >= 3L &&
    identical(body[1:3], as.raw(c(0xef, 0xbb, 0xbf)))
  rules <- list()
  groups <- list(list(group = 0L, line = NA_integer_, agents = list()))
  in_agents <- FALSE
  for (k in seq_len(nrow(lines))) {
    from <- lines$start[[k]]
    if (k == 1L && bom) {
      from <- from + 3L
    }
    rec <- ei_record(body, from, lines$end[[k]])
    if (is.null(rec)) {
      next
    }
    if (identical(rec$key, "user-agent")) {
      if (!in_agents) {
        groups[[length(groups) + 1L]] <- list(
          group = length(groups), line = lines$line[[k]], agents = list()
        )
        in_agents <- TRUE
      }
      g <- length(groups)
      groups[[g]]$agents[[length(groups[[g]]$agents) + 1L]] <- rec$value
    } else if (rec$key %in% c("allow", "disallow")) {
      in_agents <- FALSE
      rules[[length(rules) + 1L]] <- list(
        line = lines$line[[k]], line_start = lines$start[[k]],
        line_end = lines$end[[k]], value_start = rec$value_start,
        value_end = rec$value_end, directive = rec$key, value = rec$value,
        group = length(groups) - 1L
      )
    }
  }
  list(rules = ei_rule_frame(rules), groups = ei_group_frame(groups),
       bom = bom)
}

ei_rule_frame <- function(rules) {
  pick <- function(name, type) {
    vapply(rules, function(r) r[[name]], type)
  }
  values <- lapply(rules, `[[`, "value")
  data.frame(
    rule = seq_along(rules),
    line = pick("line", integer(1)),
    line_start = pick("line_start", integer(1)),
    line_end = pick("line_end", integer(1)),
    value_start = pick("value_start", integer(1)),
    value_end = pick("value_end", integer(1)),
    directive = pick("directive", character(1)),
    value = I(values),
    value_hex = vapply(values, ei_hex, character(1)),
    value_show = vapply(values, ei_show, character(1)),
    group = pick("group", integer(1)),
    stringsAsFactors = FALSE
  )
}

ei_group_frame <- function(groups) {
  kinds <- lapply(groups, function(g) {
    vapply(g$agents, ei_agent_kind, character(1))
  })
  data.frame(
    group = vapply(groups, `[[`, integer(1), "group"),
    group_line = vapply(groups, `[[`, integer(1), "line"),
    agents = I(lapply(groups, `[[`, "agents")),
    agents_hex = vapply(groups, function(g) {
      paste(vapply(g$agents, ei_hex, character(1)), collapse = "|")
    }, character(1)),
    agents_show = vapply(groups, function(g) {
      paste(vapply(g$agents, ei_show, character(1)), collapse = "|")
    }, character(1)),
    agent_kinds = vapply(kinds, paste, character(1), collapse = "|"),
    group_tokenless = vapply(kinds, function(k) "no_token" %in% k,
                             logical(1)),
    stringsAsFactors = FALSE
  )
}

# ---------------------------------------------------------------------------
# Spellings

ei_is_hex <- function(b) {
  (b >= 0x30L & b <= 0x39L) | (b >= 0x41L & b <= 0x46L) |
    (b >= 0x61L & b <= 0x66L)
}

# The case of each hex digit: `u` (A-F), `l` (a-f) or `-` (0-9).
ei_hex_case <- function(digits) {
  paste(c("-", "u", "l")[1L + (digits >= 0x41L) + (digits >= 0x61L)],
        collapse = "")
}

# The atoms of a value: each decoded byte with its escape level (0 raw, 1
# `%HH`, 2 `%25HH`) and digit case. A `%` that starts no escape (`%zz`, a
# trailing `%`) is a raw atom flagged `bad`: it is never decoded.
ei_atoms <- function(value) {
  v <- as.integer(value)
  n <- length(v)
  byte <- integer(n)
  level <- integer(n)
  case <- character(n)
  bad <- logical(n)
  out <- 0L
  i <- 1L
  while (i <= n) {
    out <- out + 1L
    b <- v[[i]]
    if (b == 0x25L && i + 2L <= n && all(ei_is_hex(v[i + 1:2]))) {
      digits <- v[i + 1:2]
      hb <- strtoi(rawToChar(as.raw(digits)), 16L)
      step <- 3L
      if (hb == 0x25L && i + 4L <= n && all(ei_is_hex(v[i + 3:4]))) {
        digits <- c(digits, v[i + 3:4])
        hb <- strtoi(rawToChar(as.raw(v[i + 3:4])), 16L)
        step <- 5L
      }
      byte[[out]] <- hb
      level[[out]] <- if (step == 5L) 2L else 1L
      case[[out]] <- ei_hex_case(digits)
      i <- i + step
    } else {
      byte[[out]] <- b
      bad[[out]] <- b == 0x25L
      i <- i + 1L
    }
  }
  keep <- seq_len(out)
  list(byte = byte[keep], level = level[keep], case = case[keep],
       bad = bad[keep])
}

ei_utf8_len <- function(b) {
  if (b >= 0xf0L) 4L else if (b >= 0xe0L) 3L else if (b >= 0xc0L) 2L else 1L
}

# The units of a value: decoded code points where the decoded bytes form
# valid UTF-8, else single bytes. Each unit has a comparison key, the escape
# levels and digit case of the atoms it came from (`sig`, `case`), its source
# code point and whether it is malformed. Keys: `HH` an ASCII byte (raw `*`
# and `$` as themselves), `U+XXXX` a code point, `BHH` a byte of no valid
# UTF-8 sequence (raw or escaped), `M%` a `%` that starts no escape. Then
# NFD: a precomposed letter becomes its parts, flagged `decomposed`.
ei_units <- function(value) {
  a <- ei_atoms(value)
  n <- length(a$byte)
  key <- character(n)
  cp <- integer(n)
  sig <- character(n)
  case <- character(n)
  bad <- logical(n)
  out <- 0L
  i <- 1L
  while (i <= n) {
    out <- out + 1L
    b <- a$byte[[i]]
    len <- 1L
    if (a$bad[[i]]) {
      key[[out]] <- "M%"
      bad[[out]] <- TRUE
    } else if (b < 0x80L) {
      raw_pattern <- a$level[[i]] == 0L && b %in% EI_PATTERN
      key[[out]] <- if (raw_pattern) intToUtf8(b) else sprintf("%02X", b)
    } else {
      len <- ei_utf8_len(b)
      idx <- i + seq_len(len) - 1L
      ok <- len > 1L && idx[[len]] <= n && !any(a$bad[idx]) &&
        all(a$byte[idx[-1L]] >= 0x80L & a$byte[idx[-1L]] <= 0xbfL) &&
        validUTF8(rawToChar(as.raw(a$byte[idx])))
      if (ok) {
        b <- utf8ToInt(rawToChar(as.raw(a$byte[idx])))
        key[[out]] <- sprintf("U+%04X", b)
      } else {
        len <- 1L
        key[[out]] <- sprintf("B%02X", b)
        bad[[out]] <- a$level[[i]] > 0L
      }
    }
    idx <- i + seq_len(len) - 1L
    cp[[out]] <- b
    sig[[out]] <- paste(a$level[idx], collapse = ",")
    case[[out]] <- paste(a$case[idx], collapse = ",")
    i <- i + len
  }
  keep <- seq_len(out)
  ei_decompose(list(key = key[keep], cp = cp[keep], sig = sig[keep],
                    case = case[keep], bad = bad[keep]))
}

ei_cp_key <- function(cp) {
  ifelse(cp < 0x80L, sprintf("%02X", cp), sprintf("U+%04X", cp))
}

# NFD over the units (EI_NFD_TABLE): each part keeps its source's spelling and
# source code point (`src`). Then the dot-segment flag.
ei_decompose <- function(u) {
  map <- ei_table("EI_NFD_TABLE")
  parts <- lapply(seq_along(u$key), function(j) {
    d <- if (startsWith(u$key[[j]], "U+")) map[[as.character(u$cp[[j]])]]
    if (is.null(d)) {
      list(key = u$key[[j]], cp = u$cp[[j]], dec = FALSE)
    } else {
      list(key = ei_cp_key(d), cp = d, dec = TRUE)
    }
  })
  reps <- vapply(parts, function(p) length(p$cp), integer(1))
  out <- list(
    key = as.character(unlist(lapply(parts, `[[`, "key"))),
    cp = as.integer(unlist(lapply(parts, `[[`, "cp"))),
    decomposed = rep(vapply(parts, `[[`, logical(1), "dec"), reps),
    src = rep(u$cp, reps),
    sig = rep(u$sig, reps),
    case = rep(u$case, reps),
    bad = rep(u$bad, reps)
  )
  out$dot <- ei_dot_units(out$key, out$sig)
  out
}

# Units that form a whole `.` or `..` path segment, raw or escaped: segments
# end at a raw `/`, and nothing after a raw `?` is a path segment.
ei_dot_units <- function(key, sig) {
  n <- length(key)
  dot <- rep(FALSE, n)
  if (!n) {
    return(dot)
  }
  query <- which(key == "3F" & sig == "0")
  limit <- if (length(query)) query[[1L]] - 1L else n
  slash <- which(key == "2F" & sig == "0")
  slash <- slash[slash <= limit]
  bounds <- c(0L, slash, limit + 1L)
  for (k in seq_len(length(bounds) - 1L)) {
    from <- bounds[[k]] + 1L
    to <- bounds[[k + 1L]] - 1L
    if (to >= from && to - from <= 1L && all(key[from:to] == "2E")) {
      dot[from:to] <- TRUE
    }
  }
  dot
}

ei_marks <- function(cp) {
  cp >= 0x300L & cp <= 0x36fL
}

# The keys with combining marks dropped and EI_TRANSLIT_TABLE letters
# written as ASCII. Only code-point units (`U+XXXX`) fold: a byte of no valid
# UTF-8 (`BHH`) is never read as the letter of the same number.
ei_fold <- function(u) {
  map <- ei_table("EI_TRANSLIT_TABLE")
  cp_unit <- startsWith(u$key, "U+")
  keep <- !(cp_unit & ei_marks(u$cp))
  keys <- lapply(which(keep), function(j) {
    d <- if (cp_unit[[j]]) map[[as.character(u$cp[[j]])]]
    if (is.null(d)) u$key[[j]] else ei_cp_key(d)
  })
  as.character(unlist(keys))
}

# Keys with EI_CONFUSABLE_TABLE letters written as their Latin lookalike.
ei_skeleton <- function(keys) {
  map <- ei_table("EI_CONFUSABLE_TABLE")
  vapply(keys, function(k) {
    if (!startsWith(k, "U+")) {
      return(k)
    }
    d <- map[[as.character(strtoi(substring(k, 3L), 16L))]]
    if (is.null(d)) k else ei_cp_key(d)
  }, character(1), USE.NAMES = FALSE)
}

# The spelling kind of unit i, which has the same key in both values and is
# spelled with different escape levels.
ei_escape_kind <- function(ua, ub, i) {
  la <- as.integer(strsplit(ua$sig[[i]], ",", fixed = TRUE)[[1L]])
  lb <- as.integer(strsplit(ub$sig[[i]], ",", fixed = TRUE)[[1L]])
  if (length(unique(la)) > 1L || length(unique(lb)) > 1L) {
    return("mixed_escape")
  }
  if (max(la, lb) == 2L) {
    return("double_encoding")
  }
  if (ua$dot[[i]] || ub$dot[[i]]) {
    return("dot_segment")
  }
  key <- ua$key[[i]]
  if (startsWith(key, "B")) {
    return("malformed_escape")
  }
  src <- ua$src[[i]]
  if (src >= 0x80L) {
    "utf8_escape"
  } else if (src %in% EI_UNRESERVED) {
    "unreserved_escape"
  } else if (src %in% EI_RESERVED) {
    "reserved_escape"
  } else {
    "unsafe_escape"
  }
}

# The kinds that separate two values whose keys are equal: one per unit
# spelled differently. Equal keys and different bytes always differ in some
# unit's decomposition, escape levels or digit case, so a pair always gets a
# kind; the stop() guards that invariant.
ei_spelling_kinds <- function(ua, ub) {
  kinds <- character()
  for (i in seq_along(ua$key)) {
    if (ua$decomposed[[i]] != ub$decomposed[[i]]) {
      kinds <- c(kinds, "nfc_nfd")
    } else if (ua$sig[[i]] != ub$sig[[i]]) {
      kinds <- c(kinds, ei_escape_kind(ua, ub, i))
    } else if (ua$case[[i]] != ub$case[[i]]) {
      kinds <- c(kinds, "hex_case")
    }
  }
  if (!length(kinds)) {
    stop("two spellings of one key differ in no unit")
  }
  kinds
}

# The relationship of two values of one group, or NULL when they are not
# candidates: "spelling" (the same key, spelled differently) or "lookalike"
# (an ASCII transliteration or a confusable letter, never merged with a
# spelling). A pair with a malformed escape on either side also gets
# malformed_escape.
ei_relate <- function(ua, ub) {
  ka <- ua$key
  kb <- ub$key
  if (identical(ka, kb)) {
    relation <- "spelling"
    kinds <- ei_spelling_kinds(ua, ub)
  } else {
    fa <- ei_fold(ua)
    fb <- ei_fold(ub)
    plain_a <- identical(fa, ka)
    plain_b <- identical(fb, kb)
    relation <- "lookalike"
    if (identical(fa, fb)) {
      # Two marked spellings of one base (an accent swap) are no candidate.
      if (!(plain_a || plain_b)) {
        return(NULL)
      }
      kinds <- "transliteration"
    } else if (identical(ei_skeleton(fa), ei_skeleton(fb))) {
      kinds <- "confusable"
      if (!identical(ei_skeleton(ka), ei_skeleton(kb))) {
        kinds <- c(kinds, "transliteration")
      }
    } else {
      return(NULL)
    }
  }
  if (any(ua$bad) || any(ub$bad)) {
    kinds <- c(kinds, "malformed_escape")
  }
  kinds <- EI_KINDS[EI_KINDS %in% kinds]
  list(relation = relation, kinds = kinds,
       uncertain = length(kinds) > 1L || any(kinds %in% EI_UNCERTAIN_KINDS))
}

# ---------------------------------------------------------------------------
# One body

ei_empty_pairs <- function() {
  data.frame(group = integer(), rule_a = integer(), rule_b = integer(),
             relation = character(), kinds = character(),
             uncertain = logical(), same_directive = logical(),
             stringsAsFactors = FALSE)
}

# Candidate pairs within each group: rules whose values differ as bytes and
# share a key, a folded key or a confusable skeleton. Empty values are no
# candidates.
ei_pairs <- function(rules, units) {
  out <- list()
  for (g in unique(rules$group)) {
    idx <- which(rules$group == g & lengths(rules$value) > 0L)
    if (length(idx) < 2L) {
      next
    }
    skel <- vapply(idx, function(j) {
      paste(ei_skeleton(ei_fold(units[[j]])), collapse = " ")
    }, character(1))
    for (bucket in split(idx, skel)) {
      if (length(bucket) < 2L) {
        next
      }
      for (x in seq_len(length(bucket) - 1L)) {
        for (y in (x + 1L):length(bucket)) {
          a <- bucket[[x]]
          b <- bucket[[y]]
          if (identical(rules$value[[a]], rules$value[[b]])) {
            next
          }
          rel <- ei_relate(units[[a]], units[[b]])
          if (is.null(rel)) {
            next
          }
          out[[length(out) + 1L]] <- data.frame(
            group = g, rule_a = a, rule_b = b, relation = rel$relation,
            kinds = paste(rel$kinds, collapse = ";"),
            uncertain = rel$uncertain,
            same_directive = rules$directive[[a]] == rules$directive[[b]],
            stringsAsFactors = FALSE
          )
        }
      }
    }
  }
  if (!length(out)) {
    return(ei_empty_pairs())
  }
  pairs <- do.call(rbind, out)
  pairs[order(pairs$rule_a, pairs$rule_b, method = "radix"), , drop = FALSE]
}

# Every rule of one body with its group provenance, its malformed flag and
# whether it is a candidate (in some pair), and the body's pairs. Spelling
# families: the rules of one group whose values share a key, numbered in
# body order.
ei_scan_body <- function(body) {
  parsed <- ei_parse(body)
  rules <- parsed$rules
  units <- lapply(rules$value, ei_units)
  pairs <- if (nrow(rules)) ei_pairs(rules, units) else ei_empty_pairs()
  rules$malformed <- vapply(units, function(u) any(u$bad), logical(1))
  rules$candidate <- rules$rule %in% c(pairs$rule_a, pairs$rule_b)
  spelled <- pairs[pairs$relation == "spelling", , drop = FALSE]
  in_family <- rules$rule %in% c(spelled$rule_a, spelled$rule_b)
  family_key <- paste(rules$group, vapply(units, function(u) {
    paste(u$key, collapse = " ")
  }, character(1)), sep = "\t")
  rules$family <- rep(NA_integer_, nrow(rules))
  rules$family[in_family] <- match(family_key[in_family],
                                   unique(family_key[in_family]))
  groups <- parsed$groups
  rules <- cbind(rules, groups[match(rules$group, groups$group),
                               setdiff(names(groups), "group")])
  rownames(rules) <- NULL
  list(rules = rules, pairs = pairs, bom = parsed$bom)
}

# ---------------------------------------------------------------------------
# Capture states

# The capture state of one occurrence, from its own occurrences.csv
# `truncated` flag: TRUE is truncated, NA is unknown, and FALSE is complete
# only when some robots.rds holding the bytes says body_truncated FALSE
# (`confirmed`), else unknown. The robots.rds flags of other snapshots are
# never ORed in: a complete capture of bytes also seen truncated elsewhere
# stays complete.
ei_occ_state <- function(flag, confirmed) {
  if (isTRUE(flag)) {
    "truncated"
  } else if (identical(flag, FALSE) && confirmed) {
    "complete"
  } else {
    "unknown"
  }
}

# The state of a set of occurrences (a body's, a scope's): any truncated is
# truncated, else any unknown (or no occurrence at all) is unknown, else
# complete. Missing metadata is never read as complete.
ei_state <- function(states) {
  if ("truncated" %in% states) {
    "truncated"
  } else if (!length(states) || "unknown" %in% states) {
    "unknown"
  } else {
    "complete"
  }
}

# A robots.rds truncation flag as the harness reads it (file_row()): NA when
# absent or not of length one.
ei_rds_flag <- function(record) {
  as.logical(scalar_or_na(record$body_truncated, NA))
}

# ---------------------------------------------------------------------------
# Inputs

EI_OCC_COLUMNS <- c(seq = "integer", scope = "character",
                    capture_time = "character", crawl = "character",
                    kind = "character", sha256 = "character",
                    truncated = "logical",
                    same_second_sha256 = "character")

# occurrences.csv as import-cc.R writes it. A column it lacks reads as NA (a
# missing `truncated` is unknown); only `sha256` is required.
ei_read_occurrences <- function(path) {
  header <- names(utils::read.csv(path, nrows = 1L, check.names = FALSE))
  if (!"sha256" %in% header) {
    harness_refuse(paste0("occurrences without a sha256 column: ", path))
  }
  have <- names(EI_OCC_COLUMNS) %in% header
  occ <- utils::read.csv(path, stringsAsFactors = FALSE,
                         colClasses = EI_OCC_COLUMNS[have])
  ei_occ_frame(occ)
}

# The occurrence columns the inventory uses, NA where absent.
ei_occ_frame <- function(occ) {
  n <- nrow(occ)
  out <- data.frame(row.names = seq_len(n))
  for (col in names(EI_OCC_COLUMNS)) {
    na <- switch(EI_OCC_COLUMNS[[col]], integer = NA_integer_,
                 logical = NA, NA_character_)
    out[[col]] <- if (col %in% names(occ)) occ[[col]] else rep(na, n)
  }
  # A missing seq is numbered after the highest one given; the rest keep
  # theirs.
  na_seq <- is.na(out$seq)
  out$seq[na_seq] <- max(c(0L, out$seq[!na_seq])) + seq_len(sum(na_seq))
  out$sha256[!nzchar(out$sha256)] <- NA_character_
  out
}

# A body as the inventory reads it: a bare raw vector, no attributes. Anything
# else is unread, and counted as such.
ei_bare_raw <- function(x) {
  is.raw(x) && is.null(attributes(x))
}

# A sha256 digest as import-cc.R names a body: 64 lowercase hex digits.
EI_DIGEST_RE <- "^[0-9a-f]{64}$"

# Bodies of the snapshot directories, by digest: the body bytes and the
# truncation flag of each robots.rds that holds them (one per snapshot). A
# subdirectory not named by a digest is listed as an unread body, and nothing
# under it is read.
ei_snapshot_bodies <- function(snapshots, digests) {
  dirs <- unlist(lapply(snapshots, list.dirs, full.names = FALSE,
                        recursive = FALSE))
  digests <- sort(unique(c(digests, dirs)), method = "radix")
  stats::setNames(lapply(digests, function(sha) {
    body <- NULL
    flags <- logical()
    if (!grepl(EI_DIGEST_RE, sha)) {
      return(list(body = body, flags = flags))
    }
    for (s in snapshots) {
      path <- file.path(s, sha, "robots.rds")
      if (!file.exists(path)) {
        next
      }
      rec <- read_corpus_record(path)$record
      if (is.list(rec) && ei_bare_raw(rec$body)) {
        body <- rec$body
        flags <- c(flags, ei_rds_flag(rec))
      }
    }
    list(body = body, flags = flags)
  }), digests)
}

# An import-cc.R snapshot (the default one first, then any --out-truncated
# one): occurrences.csv from the first, bodies from all.
ei_read_snapshot <- function(snapshots) {
  for (s in snapshots) {
    if (!dir.exists(s)) {
      harness_refuse(paste0("--snapshot is not a directory: ", s))
    }
  }
  if (!file.exists(file.path(snapshots[[1L]], "occurrences.csv"))) {
    harness_refuse(paste0("no occurrences.csv in ", snapshots[[1L]]))
  }
  occ <- ei_read_occurrences(file.path(snapshots[[1L]], "occurrences.csv"))
  shas <- occ$sha256[!is.na(occ$sha256)]
  # A sha256 names a directory to read: anything but a digest is refused, so
  # no path outside the snapshot is ever read.
  bad <- shas[!grepl(EI_DIGEST_RE, shas)]
  if (length(bad)) {
    harness_refuse(paste0("occurrences.csv holds a sha256 that is not a ",
                          "digest: ", bad[[1L]]))
  }
  list(occurrences = occ, bodies = ei_snapshot_bodies(snapshots, shas))
}

# The ROBO-bwjxlnud source list: a data frame with a sha256 column (and a host
# column, used as the scope when present), and bodies.rds, a named list of
# raw bodies by digest. It carries no dates and no truncation: capture times
# stay NA and every state is unknown.
ei_read_source <- function(source, bodies_path) {
  src <- readRDS(source)
  if (!is.data.frame(src) || !"sha256" %in% names(src)) {
    harness_refuse("the source list is not a data frame with a sha256 column")
  }
  raw_bodies <- readRDS(bodies_path)
  if (!is.list(raw_bodies) || is.null(names(raw_bodies))) {
    harness_refuse("bodies.rds is not a named list of raw bodies")
  }
  occ <- data.frame(sha256 = as.character(src$sha256),
                    stringsAsFactors = FALSE)
  if ("host" %in% names(src)) {
    occ$scope <- as.character(src$host)
  }
  occ <- ei_occ_frame(occ)
  # A body no source-list row names is listed too, with no occurrence, as
  # snapshot mode lists a body directory that occurrences.csv lacks.
  named <- names(raw_bodies)
  named <- named[!is.na(named) & nzchar(named)]
  shas <- sort(unique(c(occ$sha256[!is.na(occ$sha256)], named)),
               method = "radix")
  bodies <- stats::setNames(lapply(shas, function(sha) {
    b <- raw_bodies[[sha]]
    list(body = if (ei_bare_raw(b)) b, flags = logical())
  }), shas)
  list(occurrences = occ, bodies = bodies)
}

# ---------------------------------------------------------------------------
# The inventory

ei_order_occ <- function(occ) {
  occ[order(occ$scope, occ$capture_time, occ$seq, method = "radix",
            na.last = TRUE), , drop = FALSE]
}

# The candidate rows of one body: one per candidate rule and scope it was seen
# in (a body with no occurrence has one scope, NA), each with the scope's
# first and last capture time and the state of its occurrences (ei_state()).
ei_body_candidates <- function(sha, scan, occ) {
  cand <- scan$rules[scan$rules$candidate, , drop = FALSE]
  if (!nrow(cand)) {
    return(NULL)
  }
  scopes <- if (nrow(occ)) unique(occ$scope) else NA_character_
  rows <- lapply(scopes, function(sc) {
    in_scope <- if (is.na(sc)) is.na(occ$scope) else occ$scope %in% sc
    o <- occ[in_scope, , drop = FALSE]
    times <- o$capture_time[!is.na(o$capture_time)]
    data.frame(
      sha256 = sha, scope = sc,
      first_capture = if (length(times)) min(times) else NA_character_,
      last_capture = if (length(times)) max(times) else NA_character_,
      occurrences = nrow(o),
      state = ei_state(o$state),
      stringsAsFactors = FALSE
    )
  })
  per_scope <- do.call(rbind, rows)
  out <- cbind(
    per_scope[rep(seq_len(nrow(per_scope)), each = nrow(cand)), ,
              drop = FALSE],
    cand[rep(seq_len(nrow(cand)), times = nrow(per_scope)), , drop = FALSE]
  )
  rownames(out) <- NULL
  out
}

# The inventory of `input` (ei_read_snapshot() or ei_read_source()):
# - bodies: one row per digest, whether its bytes were read, its state, BOM,
#   rule and candidate counts.
# - candidates: one row per candidate rule and scope (ei_body_candidates()).
# - pairs: one row per candidate pair, with its relation and kinds.
# - occurrences: every occurrence of a body with candidates, in chronological
#   order within each scope, with its own state. Captures of one scope in the
#   same second are separate occurrences.
ei_inventory <- function(input) {
  occ <- ei_order_occ(input$occurrences)
  confirmed <- vapply(input$bodies, function(b) {
    any(!b$flags & !is.na(b$flags))
  }, logical(1))
  occ$state <- vapply(seq_len(nrow(occ)), function(k) {
    ei_occ_state(occ$truncated[[k]], isTRUE(confirmed[occ$sha256[[k]]]))
  }, character(1))
  body_rows <- list()
  cands <- list()
  pairs <- list()
  keep_occ <- character()
  for (sha in names(input$bodies)) {
    entry <- input$bodies[[sha]]
    o <- occ[occ$sha256 %in% sha, , drop = FALSE]
    state <- ei_state(o$state)
    scan <- if (is.raw(entry$body)) ei_scan_body(entry$body)
    n_cand <- if (is.null(scan)) NA_integer_ else sum(scan$rules$candidate)
    body_rows[[sha]] <- data.frame(
      sha256 = sha, read = !is.null(scan),
      rds_truncated = paste(entry$flags, collapse = ";"),
      state = state, bom = if (is.null(scan)) NA else scan$bom,
      rules = if (is.null(scan)) NA_integer_ else nrow(scan$rules),
      candidates = n_cand, occurrences = nrow(o),
      stringsAsFactors = FALSE
    )
    if (is.null(scan) || n_cand == 0L) {
      next
    }
    cands[[sha]] <- ei_body_candidates(sha, scan, o)
    pairs[[sha]] <- cbind(sha256 = sha, scan$pairs,
                          stringsAsFactors = FALSE)
    keep_occ <- c(keep_occ, sha)
  }
  occ_out <- occ[occ$sha256 %in% keep_occ, , drop = FALSE]
  rownames(occ_out) <- NULL
  bind <- function(x, empty) {
    if (length(x)) {
      out <- do.call(rbind, unname(x))
      rownames(out) <- NULL
      out
    } else {
      empty
    }
  }
  list(
    bodies = bind(body_rows, data.frame()),
    candidates = bind(cands, data.frame()),
    pairs = bind(pairs, cbind(sha256 = character(), ei_empty_pairs())),
    occurrences = occ_out
  )
}

# ---------------------------------------------------------------------------
# Command line

ei_parse_args <- function(args) {
  opts <- list(snapshots = character(), source = NA_character_,
               bodies = NA_character_, out = NA_character_)
  i <- 1L
  while (i <= length(args)) {
    flag <- args[[i]]
    if (i == length(args) ||
          !flag %in% c("--snapshot", "--source", "--bodies", "--out")) {
      harness_refuse(paste0("unknown or incomplete argument: ", flag))
    }
    value <- args[[i + 1L]]
    if (flag == "--snapshot") {
      opts$snapshots <- c(opts$snapshots, value)
    } else {
      opts[[sub("^--", "", flag)]] <- value
    }
    i <- i + 2L
  }
  from_snapshot <- length(opts$snapshots) > 0L
  from_source <- !is.na(opts$source) || !is.na(opts$bodies)
  if (from_snapshot == from_source || is.na(opts$out) ||
        (from_source && (is.na(opts$source) || is.na(opts$bodies)))) {
    harness_refuse(paste(
      "give --out and either --snapshot <dir>... or --source <rds>",
      "--bodies <rds>"
    ))
  }
  opts
}

# `path` made absolute, with its `.` and `..` segments removed lexically: a
# `..` in a tail that does not exist yet would otherwise hide where the path
# lands from the refusals below.
ei_lexical <- function(path) {
  p <- path.expand(path)
  if (!startsWith(p, "/")) {
    p <- file.path(getwd(), p)
  }
  keep <- character()
  for (part in strsplit(p, "/", fixed = TRUE)[[1L]]) {
    if (part == "..") {
      keep <- keep[-length(keep)]
    } else if (!part %in% c("", ".")) {
      keep <- c(keep, part)
    }
  }
  paste0("/", paste(keep, collapse = "/"))
}

# A path made absolute with its existing part resolved and its missing tail
# kept as written, as import-cc.R's cc_resolved() does: the output does not
# exist yet.
ei_resolved <- function(path) {
  p <- normalizePath(path, winslash = "/", mustWork = FALSE)
  tail <- character()
  while (!file.exists(p) && !identical(dirname(p), p)) {
    tail <- c(basename(p), tail)
    p <- dirname(p)
  }
  sub("^//", "/", paste(c(existing_ancestor(p), tail), collapse = "/"))
}

# Whether `path` is `root` or lies under it.
ei_inside <- function(path, root) {
  a <- ei_resolved(path)
  b <- ei_resolved(root)
  identical(a, b) || startsWith(a, paste0(sub("/$", "", b), "/"))
}

# Refusals on --out: never inside a git work tree, never over an existing
# path, never inside an input directory (a --snapshot, or the directory of
# --source or --bodies).
ei_check_out <- function(out, inputs) {
  root <- git_work_tree_root(out)
  if (!is.null(root)) {
    harness_refuse(paste0("output directory lies inside the git work tree ",
                          root))
  }
  if (file.exists(out)) {
    harness_refuse(paste0("output directory already exists: ", out))
  }
  for (d in inputs) {
    if (ei_inside(out, d)) {
      harness_refuse(paste0("output directory lies inside an input: ", d))
    }
  }
}

# Creates --out, then checks its real path again, as harness.R's
# create_run_dir() and import-cc.R's cc_create_outputs() do (ROBO-eppzsfql):
# on a refusal, every directory just created is removed.
ei_create_out <- function(out, inputs) {
  top <- out
  while (!file.exists(dirname(top)) && !identical(dirname(top), top)) {
    top <- dirname(top)
  }
  if (!suppressWarnings(dir.create(out, recursive = TRUE, mode = "0700"))) {
    harness_refuse(paste0("could not create the output directory: ", out))
  }
  real <- normalizePath(out, winslash = "/", mustWork = TRUE)
  root <- git_work_tree_root(real)
  inside <- inputs[vapply(inputs, function(d) ei_inside(real, d), logical(1))]
  if (!is.null(root) || length(inside)) {
    unlink(top, recursive = TRUE)
    harness_refuse(if (is.null(root)) {
      paste0("output directory resolved into an input: ", inside[[1L]])
    } else {
      paste0("output directory resolved into the git work tree ", root)
    })
  }
}

# CSV copies drop the raw list columns; inventory.rds keeps them.
ei_write <- function(out, inv, inputs = character()) {
  ei_create_out(out, inputs)
  saveRDS(inv, file.path(out, "inventory.rds"))
  for (name in names(inv)) {
    tbl <- inv[[name]]
    flat <- !vapply(tbl, is.list, logical(1))
    utils::write.csv(tbl[, flat, drop = FALSE],
                     file.path(out, paste0(name, ".csv")), row.names = FALSE)
  }
}

ei_main <- function(args) {
  opts <- ei_parse_args(args)
  opts$out <- ei_lexical(opts$out)
  inputs <- if (length(opts$snapshots)) {
    opts$snapshots
  } else {
    dirname(c(opts$source, opts$bodies))
  }
  ei_check_out(opts$out, inputs)
  input <- if (length(opts$snapshots)) {
    ei_read_snapshot(opts$snapshots)
  } else {
    ei_read_source(opts$source, opts$bodies)
  }
  inv <- ei_inventory(input)
  ei_write(opts$out, inv, inputs)
  # Nothing is skipped silently: bodies whose bytes were not read and
  # occurrences with no sha256 (which name no body) are counted.
  message(sprintf(
    paste0("%d bodies (%d unread), %d candidate rows, %d pairs ",
           "(%d uncertain); %d occurrences without a sha256 dropped"),
    nrow(inv$bodies), sum(!inv$bodies$read), nrow(inv$candidates),
    nrow(inv$pairs), sum(inv$pairs$uncertain),
    sum(is.na(input$occurrences$sha256))
  ))
  invisible(inv)
}

if (sys.nframe() == 0L) {
  script_dir <- local({
    file_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
    if (!length(file_arg)) {
      stop("Run this script with Rscript.")
    }
    dirname(normalizePath(sub("^--file=", "", file_arg[[1L]])))
  })
  source(file.path(script_dir, "harness.R"))
  status <- tryCatch({
    ei_main(commandArgs(TRUE))
    0L
  }, corpus_harness_refusal = function(e) {
    message("refused: ", conditionMessage(e))
    2L
  })
  quit(status = status)
}
