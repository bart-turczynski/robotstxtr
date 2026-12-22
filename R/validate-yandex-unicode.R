# The package's Yandex backend (robotstxtyandex 0.3.0 and later) writes every
# target byte at or above 0x80 as an upper-case escape and compares the rule
# as written, so a rule holding any such raw byte matches no target. Yandex's
# robots.txt analyzer showed that for the characters the message names, in
# Disallow rules; the rest is inferred (design/yandex-unicode-warning.md).
# Reads the line as the backend's lexer does: it ends at the first `#`, only
# spaces and tabs are trimmed, and neither a NUL nor Google's line buffer
# cuts it. `first_line`: a leading byte-order mark is skipped there only.
yandex_unicode_rule_diagnostic <- function(line_bytes, first_line = FALSE) {
  high <- as.raw(0x80)
  if (!any(line_bytes >= high)) {
    return(NULL)
  }
  ows <- as.raw(c(0x20, 0x09))
  hash <- match(as.raw(0x23), line_bytes, nomatch = length(line_bytes) + 1L)
  bytes <- line_bytes[seq_len(hash - 1L)]
  skip <- if (first_line && identical(bytes[seq_len(min(3L, length(bytes)))],
                                      validation_bom)) 3L else 0L
  colon <- match(as.raw(0x3a), bytes, nomatch = 0L)
  key <- validation_raw_slice(bytes, skip + 1L, colon - 1L)
  named <- which(!key %in% ows)
  if (length(named) == 0L) {
    return(NULL)
  }
  key <- ascii_lower_raw_v1(key[named[[1L]]:named[[length(named)]]])
  directive <- if (identical(key, charToRaw("allow"))) {
    "allow"
  } else if (identical(key, charToRaw("disallow"))) {
    "disallow"
  } else {
    return(NULL)
  }
  # The backend drops a value that opens with neither `/` nor `*`, whatever
  # its other bytes; rule_missing_leading_slash covers it.
  kept <- which(!bytes %in% ows)
  kept <- kept[kept > colon]
  if (length(kept) == 0L || !bytes[[kept[[1L]]]] %in% charToRaw("/*")) {
    return(NULL)
  }
  offset <- kept[[1L]] - 1L
  value <- bytes[kept[[1L]]:length(bytes)]
  if (!any(value >= high) || !validation_utf8_line(value)) {
    return(NULL)
  }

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
  escaped <- sprintf("upper-case escapes (%s for U+%04X)",
                     paste0("%", gsub(" ", "%", hex[[1L]], fixed = TRUE)),
                     points[[1L]])
  nul <- any(value == as.raw(0))
  caution <- if (!nul) rule_unicode_caution(value)
  repair <- if (nul) {
    " NUL handling here is package behavior, unmeasured in the analyzer."
  } else if (!is.null(caution)) {
    paste0(" ", caution, if (yandex_dead_escape(value)) {
      paste0(" The value also holds a lower-case escape or an escaped ",
             "unreserved character, which matches no URL either.")
    })
  } else if (yandex_dead_escape(value)) {
    paste0(
      " Writing their UTF-8 bytes as ", escaped, " is not enough here: the ",
      "value also holds a lower-case escape or an escaped unreserved ",
      "character, which matches no URL either."
    )
  } else {
    paste0(
      " To match URLs holding these characters, write their UTF-8 bytes as ",
      escaped, ", and any other character URLs carry escaped, such as a ",
      "space, the same way; a lower-case escape matches no URL either."
    )
  }
  list(
    directive = directive,
    message = paste0(
      "The package's Yandex backend matches this rule to no URL because its ",
      "value contains raw ", listed, ".", repair, " In Yandex's robots.txt ",
      "analyzer, Disallow rules holding raw Cyrillic letters (seven tested), ",
      "U+00E9, U+0301 or U+1F600 matched nothing and their upper-case ",
      "escapes matched, on two dates each; other characters, Allow rules ",
      "and wildcards are inferred. Live crawler behavior is not established."
    )
  )
}

# TRUE when a rule value holds an escape no normalized target can: one of an
# unreserved character (RFC 3986 section 2.3), which the Yandex backend
# decodes in the target, or one with lower-case digits.
yandex_dead_escape <- function(value) {
  at <- which(value == as.raw(0x25))
  digits <- charToRaw("0123456789ABCDEFabcdef")
  high <- match(value[at + 1L], digits)
  low <- match(value[at + 2L], digits)
  real <- !is.na(high) & !is.na(low)
  high <- high[real]
  low <- low[real]
  unreserved <- as.integer(charToRaw(paste0(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
  )))
  # Past 16 a digit is lower-case; otherwise its place less one is its value.
  any(high > 16L | low > 16L |
        (16L * (high - 1L) + low - 1L) %in% unreserved)
}
