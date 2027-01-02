# The package's Yandex backend (robotstxtyandex 0.3.0 and later) writes every
# target byte at or above 0x80 as an upper-case escape and compares the rule
# as written, so a rule holding any such raw byte matches no target. Yandex's
# robots.txt analyzer showed that for the characters the message names, in
# Disallow rules; the rest is inferred (design/yandex-unicode-warning.md).
# Reads the line as the backend's lexer does: it ends at the first `#`, only
# spaces and tabs are trimmed, and neither a NUL nor Google's line buffer
# cuts it. `first_line`: a leading byte-order mark is skipped there only.
yandex_unicode_rule_diagnostic <- function(line_bytes, first_line = FALSE,
                                           bare = FALSE) {
  high <- as.raw(0x80)
  if (!any(line_bytes >= high)) {
    return(NULL)
  }
  hash <- match(as.raw(0x23), line_bytes, nomatch = length(line_bytes) + 1L)
  bytes <- line_bytes[seq_len(hash - 1L)]
  colon <- match(as.raw(0x3a), bytes, nomatch = 0L)
  directive <- yandex_rule_directive(bytes, colon, first_line)
  if (is.null(directive)) {
    return(NULL)
  }
  # The backend drops a value that opens with neither `/` nor `*`, whatever
  # its other bytes; rule_missing_leading_slash covers it.
  kept <- which(!bytes %in% as.raw(c(0x20, 0x09)))
  kept <- kept[kept > colon]
  if (length(kept) == 0L || !bytes[[kept[[1L]]]] %in% charToRaw("/*")) {
    return(NULL)
  }
  offset <- kept[[1L]] - 1L
  value <- bytes[kept[[1L]]:length(bytes)]
  if (!any(value >= high) || !validation_utf8_line(value)) {
    return(NULL)
  }
  chars <- raw_character_listing(value, offset)
  note <- rule_edit_note(bare, directive, rawToChar(value[value != as.raw(0)]))
  list(
    directive = directive,
    message = paste0(
      "The package's Yandex backend matches this rule to no URL because its ",
      "value contains raw ", chars$listed, ".",
      if (is.null(note)) yandex_raw_rule_repair(value, chars$escape) else
        paste0(" ", note), " In Yandex's ",
      "robots.txt analyzer, Disallow rules holding raw Cyrillic letters ",
      "(seven tested), U+00E9, U+0301 or U+1F600 matched nothing and their ",
      "upper-case escapes matched, on two dates each; other characters, ",
      "Allow rules and wildcards are inferred. Live crawler behavior is not ",
      "established."
    )
  )
}

# The rule the backend's lexer reads before the colon at `colon` (0 for no
# colon): "allow", "disallow", or NULL for any other line.
yandex_rule_directive <- function(bytes, colon, first_line) {
  bom <- first_line &&
    identical(bytes[seq_len(min(3L, length(bytes)))], utf8_bom)
  key <- validation_raw_slice(bytes, if (bom) 4L else 1L, colon - 1L)
  named <- which(!key %in% as.raw(c(0x20, 0x09)))
  if (length(named) == 0L) {
    return(NULL)
  }
  key <- ascii_lower_raw_v1(key[named[[1L]]:named[[length(named)]]])
  if (identical(key, charToRaw("allow"))) {
    "allow"
  } else if (identical(key, charToRaw("disallow"))) {
    "disallow"
  }
}

# What a raw rule's author can do: `escape` spells the escapes of its raw
# characters.
yandex_raw_rule_repair <- function(value, escape) {
  if (any(value == as.raw(0))) {
    return(paste0(" NUL handling here is package behavior, unmeasured in the ",
                  "analyzer."))
  }
  escaped <- sprintf("upper-case escapes (%s)", escape)
  caution <- rule_unicode_caution(value)
  dead <- yandex_dead_escape(value)
  if (!is.null(caution)) {
    paste0(" ", caution, if (dead) {
      paste0(" The value also holds a lower-case escape or an escaped ",
             "unreserved character, which matches no URL either.")
    })
  } else if (dead) {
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
