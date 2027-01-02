# Helpers of the validator that its other files call too: the checks in
# R/validate-bing-unicode.R, R/validate-yandex-unicode.R and
# R/validate-rule-length.R, and R/content-type-check.R. Plain functions, no
# entry point of their own (design/test-refactor-spec.md).

# --- Rows -------------------------------------------------------------------

validation_diagnostic <- function(source_id, line, severity, code, directive,
                                  raw_text, message, input_id = NA_integer_) {
  data.frame(
    source_id = as.character(source_id),
    input_id = as.integer(input_id),
    line = as.integer(line),
    severity = as.character(severity),
    code = as.character(code),
    directive = as.character(directive),
    raw_text = as.character(raw_text),
    message = as.character(message),
    stringsAsFactors = FALSE
  )
}

render_validation_line <- function(bytes) {
  if (length(bytes) == 0L) {
    return("")
  }
  paste(vapply(as.integer(bytes), function(byte) {
    if (byte >= 0x20 && byte <= 0x7e) {
      rawToChar(as.raw(byte))
    } else if (byte == 0x09) {
      "\\t"
    } else {
      sprintf("\\x%02X", byte)
    }
  }, character(1L)), collapse = "")
}

# --- Size of the file -------------------------------------------------------

# Whether a file of `size` bytes still fits every reader's size limit once
# `lines` are added to it, so a row may advise them (#226): past the smallest
# limit, a reader refuses the file or leaves its end unread. The limits are
# those of engine_reader_table_v1(). Each line counts with a CRLF, and one
# more for a file that doesn't end in a line end. `bytes`: the lines' lengths,
# where the caller has only those.
lines_fit_size_limits <- function(size, lines,
                                  bytes = nchar(lines, "bytes")) {
  limit <- min(engine_reader_table_v1()$body_limit_bytes, na.rm = TRUE)
  size + 2 + sum(as.numeric(bytes) + 2) <= limit
}

# The Allow and Disallow lines past which Bing's matcher refuses a file.
bing_rule_limit <- 16384L

# Whether the file still fits that limit with `n` more such lines, so a row may
# advise them (#285). A line that one of Bing's crawlers reads as a rule counts
# for all of them, unless the new ones take its place (`gone`). A file that
# Bing's matcher refuses already always fits.
rules_fit_bing_limit <- function(views, n, gone = integer()) {
  lines <- lapply(c("bing", names(bing_crawler_labels)), function(reader) {
    views(reader)$native$rules$line
  })
  length(setdiff(unlist(lines), gone)) + n <= bing_rule_limit
}

# The bytes a line takes that repeats each of `rules`, for
# lines_fit_size_limits(): copied whole, by `line_bytes`, the length of each
# line of the file, or written as the messages show it, whichever is longer.
repeated_rule_bytes <- function(rules, line_bytes) {
  shown <- nchar(rules$value, "bytes")
  # The messages show a control byte as an escape, such as `\x01`.
  odd <- grep("[^ -~]", rules$value, perl = TRUE, useBytes = TRUE)
  shown[odd] <- vapply(rules$value[odd], function(value) {
    nchar(render_validation_line(charToRaw(value)))
  }, 0L)
  pmax(nchar(rules$type) + 2 + shown,
       line_bytes[rules$line], na.rm = TRUE)
}

# --- Bytes of a line --------------------------------------------------------

validation_raw_slice <- function(bytes, first, last) {
  if (first > last) raw() else bytes[first:last]
}

# TRUE when a line's bytes are well-formed UTF-8, NUL bytes included: each
# run of bytes between NULs must be well-formed on its own, since a NUL is a
# character of its own and cannot sit inside a multi-byte sequence
# (ROBO-xuusttbp). `rawToChar()` refuses an embedded NUL, so the runs are
# checked one by one.
validation_utf8_line <- function(line_bytes) {
  nul <- which(line_bytes == as.raw(0x00))
  if (length(nul) == 0L) {
    return(validUTF8(rawToChar(line_bytes)))
  }
  starts <- c(1L, nul + 1L)
  ends <- c(nul - 1L, length(line_bytes))
  all(vapply(seq_along(starts), function(k) {
    validUTF8(rawToChar(validation_raw_slice(line_bytes, starts[[k]],
                                             ends[[k]])))
  }, logical(1L)))
}

# A key as validation_prefix_key_message() quotes it (ROBO-xcmvvlkr): a key
# over 64 bytes cut to its first 60 bytes, back to the start of a UTF-8
# character, and "...", as ai_training_name() shortens a name; then rendered,
# and a backtick written as \x60 (the message's code span ends at one). The
# bytes are cut before they are rendered or escaped, so a cut never splits
# an `\xHH` escape or `\x60` (ROBO-tduiyzhi).
validation_prefix_key_shown <- function(bytes) {
  tail <- ""
  if (length(bytes) > 64L) {
    # While the first byte cut off continues a character, the cut splits
    # it: keep less, at most three bytes less (a UTF-8 character is at most
    # four bytes long).
    keep <- 60L
    continues <- function(byte) bitwAnd(as.integer(byte), 0xC0L) == 0x80L
    while (keep > 57L && continues(bytes[[keep + 1L]])) {
      keep <- keep - 1L
    }
    bytes <- bytes[seq_len(keep)]
    tail <- "..."
  }
  paste0(gsub("`", "\\x60", render_validation_line(bytes), fixed = TRUE),
         tail)
}

# --- Characters in a rule ---------------------------------------------------

# How a message names the non-ASCII characters of a rule's `value`
# (well-formed UTF-8 holding at least one): `listed`, each distinct character
# with its bytes and its place on the line, `offset` bytes before the value,
# ten of them at most and then a count; and `escape`, the first one escaped.
raw_character_listing <- function(value, offset) {
  at <- which(value >= as.raw(0xc0))
  chars <- lapply(at, function(i) {
    width <- 2L + (value[[i]] >= as.raw(0xe0)) + (value[[i]] >= as.raw(0xf0))
    value[seq.int(i, length.out = width)]
  })
  points <- vapply(chars, function(b) utf8ToInt(rawToChar(b)), integer(1L))
  first <- !duplicated(points)
  at <- at[first]
  chars <- chars[first]
  points <- points[first]
  cap <- 10L
  shown <- seq_len(min(length(points), cap))
  hex <- vapply(chars[shown], function(b) {
    paste(sprintf("%02X", as.integer(b)), collapse = " ")
  }, "")
  listed <- toString(sprintf("U+%04X (UTF-8 %s, line byte %d)",
                             points[shown], hex, offset + at[shown]))
  if (length(points) > cap) {
    listed <- sprintf("%s, and %d more distinct characters", listed,
                      length(points) - cap)
  }
  list(
    listed = listed,
    escape = sprintf("%%%s for U+%04X",
                     gsub(" ", "%", hex[[1L]], fixed = TRUE), points[[1L]])
  )
}

# Bing and Yandex read the full rule. Check its NUL-free UTF-8 value before
# recommending escapes, even when the suspect text falls past the list of
# ten distinct characters or the advisory itself is capped.
rule_unicode_caution <- function(value) {
  points <- utf8ToInt(rawToChar(value))
  end <- max(which(!points %in% c(0x09:0x0D, 0x20)))
  if (points[[end]] == 0x24L) {
    end <- end - 1L
  }
  reason <- if (any(points == 0xFFFD)) {
    "A replacement character may stand for lost text."
  } else if (any(points %in% validation_invisible_code_points)) {
    "An invisible or formatting character may have slipped into the rule."
  } else if (points[[end]] %in% validation_trailing_class_points) {
    "The final invisible character, space or separator may be stray."
  } else if (length(mojibake_units(points)) >= 2L) {
    "The text may have been decoded with the wrong encoding."
  } else {
    return(NULL)
  }
  paste(reason, "Check the intended URL before changing the rule.")
}

# Latin-1 mojibake: a UTF-8 sequence whose bytes were each read as a Latin-1
# character and encoded again. Each unit is a code point U+00C2 to U+00F4
# (a lead byte) followed by the one to three code points U+0080 to U+00BF
# (continuation bytes) it needs, whose bytes together are well-formed UTF-8;
# U+00C3 U+00A9 is a mojibake e-acute. Units do not overlap. Returns a list
# of index vectors into `points`.
mojibake_units <- function(points) {
  units <- list()
  n <- length(points)
  next_free <- 1L
  for (i in which(points >= 0xC2 & points <= 0xF4)) {
    if (i < next_free) {
      next
    }
    lead <- points[[i]]
    need <- if (lead <= 0xDF) 1L else if (lead <= 0xEF) 2L else 3L
    if (i + need > n) {
      next
    }
    unit <- i:(i + need)
    tail <- points[unit[-1L]]
    if (all(tail >= 0x80 & tail <= 0xBF) &&
          validUTF8(rawToChar(as.raw(points[unit])))) {
      units[[length(units) + 1L]] <- unit
      next_free <- i + need + 1L
    }
  }
  units
}

validation_invisible_code_points <- c(
  0x0080:0x009F, 0x00AD, 0x200B:0x200F, 0x202A:0x202E, 0x2060:0x2064,
  0x2066:0x2069, 0xFEFF
)

# Look-alike characters (ROBO-wtixhwlo): a closed, hand-written table of
# code points that look like an ASCII `-`, `_` or letter, with the Unicode
# name and the ASCII each resembles. The hyphens and dashes are the
# characters a paste turns `-` into; the letters are a closed subset of
# common Cyrillic and Greek look-alikes, each one that Unicode's
# confusables.txt (UTS #39) maps to one ASCII letter. It is not the whole
# of that file, and the list grows only by hand. U+00AD SOFT HYPHEN is
# invisible (as validation_invisible_code_points has it), so it resembles
# nothing and is dropped from the spelling.
# Latin letters with diacritics are not look-alikes.
# The `kind` column (ROBO-jsecjjyo): "lookalike" for the rows above, U+00AD
# among them; "space", spelled as an ASCII space, and "invisible", dropped
# from the spelling, for the invisible, space and separator class
# (ROBO-uphlyomt): every Zs other than U+0020, Zl and Zp is a space; every
# Cf other than the prepended concatenation marks (U+0600 and the like,
# which show a glyph), Default_Ignorable_Code_Point and C1 control (U+0080
# to U+009F) is invisible. The class comes by Unicode property from the
# generated R/invisible-class-ucd.R (Unicode 17.0.0), not from a hand
# list; U+00AD, in it too, keeps its look-alike row. An unassigned
# default-ignorable point has no name (NA). Google's parser strips ASCII
# whitespace only (AsciiIsSpace(), src/robots.cc), so a value or key
# holding one looks right but is read with it.
validation_lookalike_code_points <- local({
  lookalikes <- data.frame(
    point = c(
      0x2010, 0x2011, 0x2012, 0x2013, 0x2014, 0x2015, 0x2212, 0xFE58,
      0xFE63, 0xFF0D, 0xFF3F, 0x00AD,
      0x0430, 0x0435, 0x043E, 0x0440, 0x0441, 0x0443, 0x0445, 0x0456,
      0x0458, 0x0455, 0x0501,
      0x0410, 0x0412, 0x0415, 0x041A, 0x041C, 0x041D, 0x041E, 0x0420,
      0x0421, 0x0422, 0x0425, 0x0406, 0x0408, 0x0405,
      0x0391, 0x0392, 0x0395, 0x0396, 0x0397, 0x0399, 0x039A, 0x039C,
      0x039D, 0x039F, 0x03A1, 0x03A4, 0x03A5, 0x03A7, 0x03BF
    ),
    name = c(
      "HYPHEN", "NON-BREAKING HYPHEN", "FIGURE DASH", "EN DASH", "EM DASH",
      "HORIZONTAL BAR", "MINUS SIGN", "SMALL EM DASH", "SMALL HYPHEN-MINUS",
      "FULLWIDTH HYPHEN-MINUS", "FULLWIDTH LOW LINE", "SOFT HYPHEN",
      paste("CYRILLIC SMALL LETTER", c(
        "A", "IE", "O", "ER", "ES", "U", "HA", "BYELORUSSIAN-UKRAINIAN I",
        "JE", "DZE", "KOMI DE"
      )),
      paste("CYRILLIC CAPITAL LETTER", c(
        "A", "VE", "IE", "KA", "EM", "EN", "O", "ER", "ES", "TE", "HA",
        "BYELORUSSIAN-UKRAINIAN I", "JE", "DZE"
      )),
      paste("GREEK CAPITAL LETTER", c(
        "ALPHA", "BETA", "EPSILON", "ZETA", "ETA", "IOTA", "KAPPA", "MU",
        "NU", "OMICRON", "RHO", "TAU", "UPSILON", "CHI"
      )),
      "GREEK SMALL LETTER OMICRON"
    ),
    ascii = c(
      rep("-", 10L), "_", "",
      "a", "e", "o", "p", "c", "y", "x", "i", "j", "s", "d",
      "A", "B", "E", "K", "M", "H", "O", "P", "C", "T", "X", "I", "J", "S",
      "A", "B", "E", "Z", "H", "I", "K", "M", "N", "O", "P", "T", "Y", "X",
      "o"
    ),
    kind = "lookalike",
    stringsAsFactors = FALSE
  )
  fields <- strsplit(validation_unicode_class_records, "|", fixed = TRUE)
  kind <- vapply(fields, `[[`, "", 2L)
  unassigned <- validation_unicode_class_unassigned
  class <- data.frame(
    point = c(strtoi(vapply(fields, `[[`, "", 1L), 16L), unassigned),
    name = c(vapply(fields, `[[`, "", 3L),
             rep(NA_character_, length(unassigned))),
    ascii = c(ifelse(kind == "space", " ", ""),
              rep("", length(unassigned))),
    kind = c(kind, rep("invisible", length(unassigned))),
    stringsAsFactors = FALSE
  )
  rbind(lookalikes, class[!class$point %in% lookalikes$point, ],
        make.row.names = FALSE)
})

# The whole class, U+00AD SOFT HYPHEN with it, for the trailing-character
# warning (rule_trailing_invisible_diagnostic()).
validation_trailing_class_points <- c(
  validation_lookalike_code_points$point[
    validation_lookalike_code_points$kind %in% c("space", "invisible")
  ],
  0x00AD
)

# --- Witness paths ----------------------------------------------------------

# Whether Google's matcher allows each path for the witness crawler, path
# `i` read under `bodies[[ids[[i]]]]`; each body is parsed once.
wildcard_witness_eval <- function(bodies, ids, paths) {
  wildcard_witness_decide(bodies, ids, paths)$allowed
}

# wildcard_witness_eval() with the deciding line too: `allowed`, and
# `line`, the body line of the rule that decided (0 when none matched).
# The bodies are marked UTF-8, as decode_matcher_body() marks the file's, so
# cpp11 hands the matcher their bytes: a witness line copies the written
# bytes (slash_written_rules()), and a native string holding a non-ASCII
# byte would otherwise be translated, in a C locale to `<e9>` text.
wildcard_witness_decide <- function(bodies, ids, paths) {
  n <- length(paths)
  if (n == 0L) {
    return(list(allowed = logical(), line = integer()))
  }
  Encoding(bodies) <- "UTF-8"
  found <- robotstxtr_google_eval_batch_(
    bodies = bodies,
    per_row = list(ids = as.integer(ids), agents = rep("witness", n),
                   urls = lapply(paste0("http://example.com", paths),
                                 charToRaw),
                   parents = rep("", n), ignore_global = rep(FALSE, n))
  )
  list(allowed = found$allowed, line = found$matching_line)
}

# Candidate paths for each `*` Disallow in `disallows`, as a list: the
# Disallow's witness paths (wildcard_witness_paths()); the witness paths of
# each Allow that start with the Disallow's literal part (up to its first
# `*`); and, for a Disallow with a `*`, the Disallow read under each Allow's
# literal prefix that starts with that part (`Allow: /creativegroup/` with
# `Disallow: /*_print.html` gives `/creativegroup/*_print.html`).
wildcard_reopen_paths <- function(allows, disallows) {
  prefix <- wildcard_allow_prefix(allows)
  prefix <- unique(prefix[nzchar(prefix) & prefix != "\n"])
  allow_paths <- unique(unlist(lapply(allows, wildcard_witness_paths),
                               use.names = FALSE))
  literal <- wildcard_literal(disallows)
  under <- wildcard_led_by(prefix, literal)
  below <- wildcard_led_by(allow_paths, wildcard_stem(disallows))
  lapply(seq_along(disallows), function(i) {
    if (!grepl("^[/*]", disallows[[i]])) {
      return(character())
    }
    combos <- character()
    if (grepl("*", disallows[[i]], fixed = TRUE)) {
      rest <- substring(disallows[[i]], nchar(literal[[i]], "bytes") + 1L)
      # Base forms only (no `x` or `/x` appended): a third of the paths,
      # which matters with many Allows and `*`-led Disallows.
      combos <- unlist(lapply(paste0(prefix[under(i)], rest),
                              wildcard_witness_paths, suffixes = FALSE),
                       use.names = FALSE)
    }
    unique(c(wildcard_witness_paths(disallows[[i]]), combos,
             allow_paths[below(i)]))
  })
}

# The part of each pattern before its first `*`, and the same without a final
# `$`.
wildcard_literal <- function(values) sub("\\*.*$", "", values)

wildcard_stem <- function(values) sub("\\$$", "", wildcard_literal(values))

# A function of `i` that gives the positions of the `paths` that start with one
# of `prefix[i]`, in order for one `i` (a path can come twice for more). The
# paths are looked up once per distinct length of a prefix, so no prefix is
# compared with every path (#132).
wildcard_led_by <- function(paths, prefix) {
  distinct <- unique(prefix)
  pairs <- wildcard_prefix_pairs(paths, distinct)
  at <- unname(split(pairs$path, factor(pairs$prefix, seq_along(distinct))))
  id <- match(prefix, distinct)
  function(i) unlist(at[unique(id[i])])
}

# Which of the distinct texts `prefix` start which of `paths`, as positions in
# both, in the order of `paths` for each prefix. All are canonical, so ASCII.
wildcard_prefix_pairs <- function(paths, prefix) {
  size <- nchar(prefix, "bytes")
  room <- nchar(paths, "bytes")
  found <- lapply(unname(split(seq_along(prefix), size)), function(own) {
    n <- size[[own[[1L]]]]
    long <- which(room >= n)
    hit <- match(substr(paths[long], 1L, n), prefix[own])
    list(path = long[!is.na(hit)], prefix = own[hit[!is.na(hit)]])
  })
  list(path = as.integer(unlist(lapply(found, `[[`, "path"))),
       prefix = as.integer(unlist(lapply(found, `[[`, "prefix"))))
}

# --- Rows of a table shared by many sets --------------------------------------

# Many named groups beside many `*` rules each miss nearly all of them, so what
# each misses is kept as the rows of a `base` all share, less `drop`, plus
# `add`, and only what a row shows is ever listed (#132). wildcard_base() makes
# a base from a flag by row; two sets on one base with the same rows have the
# same `key`.
wildcard_base <- function(has) list(has = has, at = which(has))

wildcard_set <- function(base, drop = integer(), add = integer()) {
  drop <- sort(unique(as.integer(drop)))
  add <- sort(setdiff(as.integer(add), drop))
  drop <- drop[base$has[drop]]
  add <- add[!base$has[add]]
  list(base = base, drop = drop, add = add,
       n = length(base$at) - length(drop) + length(add),
       key = paste(paste(drop, collapse = ","), paste(add, collapse = ","),
                   sep = "+"))
}

# The rows of `set`, in order, the first `most` only.
wildcard_set_rows <- function(set, most = length(set$base$has)) {
  lead <- utils::head(set$base$at, most + length(set$drop))
  utils::head(sort(c(lead[!lead %in% set$drop], set$add)), most)
}

wildcard_set_has <- function(set, rows) {
  (set$base$has[rows] & !rows %in% set$drop) | rows %in% set$add
}

# The part of each Allow pattern a path must start with: up to the first
# `*`, with a final `$` dropped. Google's matcher also lets an Allow whose
# last segment starts with `index.htm` (`/d/index.html`, `/d/index.htmx`)
# match its directory (src/robots.cc), so that segment is dropped first. A
# pattern led by neither `/` nor `*` never matches and gets a key no path
# starts with. Values are canonical (escapes upper-cased, non-ASCII
# escaped), as the witness paths are, so a prefix compares byte for byte.
wildcard_allow_prefix <- function(values) {
  prefix <- sub("/index\\.htm[^/]*$", "/", values)
  prefix <- sub("\\*.*$", "", prefix)
  prefix <- sub("\\$$", "", prefix)
  led <- startsWith(values, "/") | startsWith(values, "*")
  prefix[!led] <- "\n"
  prefix
}

# Paths a pattern matches, for a witness (ROBO-pbwijkdq): the pattern with
# each `*` as nothing and as `x`, then, unless it ends in `$`, also with `x`
# and `/x` appended (with `suffixes`), so a `$` or a longer rule in the
# named group that covers the bare path still leaves one it does not.
wildcard_witness_paths <- function(value, suffixes = TRUE) {
  dollar <- endsWith(value, "$")
  if (dollar) {
    value <- substr(value, 1L, nchar(value, "bytes") - 1L)
  }
  bases <- unique(c(gsub("*", "", value, fixed = TRUE),
                    gsub("*", "x", value, fixed = TRUE)))
  led <- startsWith(bases, "/")
  bases[!led] <- paste0("/", bases[!led])
  if (!dollar && suffixes) {
    bases <- c(bases, paste0(bases, "x"), sprintf("%s/x", bases))
  }
  unique(bases)
}

# --- Query parameters, slash pairs and URLs ---------------------------------

# ai_training_name()'s elision (the first `cap - 4` bytes and "..." past
# `cap`), backed off one or two bytes where the cut would split a `%XX`
# escape, so an escape shows whole or not at all.
query_parameter_cap <- function(x, cap) {
  k <- cap - 4L
  keep <- rep(k, length(x))
  keep[substr(x, k - 1L, k - 1L) == "%"] <- k - 2L
  keep[substr(x, k, k) == "%"] <- k - 1L
  long <- nchar(x, "bytes") > cap
  x[long] <- paste0(substr(x[long], 1L, keep[long]), "...")
  x
}

# Values as `raw_text` renders a line: printable ASCII as is, other bytes as
# escapes.
query_parameter_render <- function(x) {
  odd <- grepl("[^ -~]", x, useBytes = TRUE)
  x[odd] <- vapply(x[odd], function(v) {
    render_validation_line(charToRaw(v))
  }, "", USE.NAMES = FALSE)
  x
}

# What a check that stopped at its budget reports: `found` candidates (the
# rules at `at`), the first `checked` of them read in line order, the rest
# `skipped`, and `value`, the earliest skipped one. NULL when every
# candidate was read.
slash_stop <- function(rules, at, checked) {
  if (checked >= length(at)) {
    return(NULL)
  }
  list(found = length(at), checked = checked,
       skipped = length(at) - checked,
       value = rules$value[[at[[checked + 1L]]]])
}

# Whether each rule `value`, written as the URL path `path`, gives a path a
# crawler can send as is: `value` holds no space, tab, other control byte
# or DEL (rule_inner_whitespace, rule_control_character), and `path` no `.`
# or `..` segment, written as is or as `%2E` (URL normalization would
# remove it), and no `%` that starts no two-hex-digit escape
# (rule_invalid_percent_escape: no correctly encoded URL carries it).
url_safe_path <- function(value, path) {
  odd <- grepl("[\001-\040\177]", value, useBytes = TRUE)
  dot <- grepl("/([.]|%2E){1,2}(/|$)", path, useBytes = TRUE)
  stray <- grepl("%", gsub("%[0-9A-Fa-f]{2}", "", path, useBytes = TRUE),
                 fixed = TRUE)
  !odd & !dot & !stray
}
