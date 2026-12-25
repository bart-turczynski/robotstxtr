# Replacement decoding of a robots.txt body for the `claude` reader
# (ROBO-gjhhpmaf, design/claude-reader-malformed-utf8.md).
#
# Claude-User behaved as if each invalid UTF-8 sequence in robots.txt had
# become U+FFFD before matching: agent-view's AGEN-jigjrqep, Claude API
# `web_fetch_20250910` (claude-haiku-5-5), 2026-12-07 and 2026-12-08 UTC,
# 4 of 4 files. Google's C++ parser reads the same bytes as they are, and
# every other reader still does. Only `EF`, `EF BB`, `FF` and a truncated
# `C3` were measured; how many U+FFFD a longer invalid run becomes is this
# package's choice: one per maximal subpart, as the WHATWG Encoding
# Standard's UTF-8 decoder (`TextDecoder`) and Unicode section 3.9 count
# them.

# `bytes` (a raw vector) with each invalid UTF-8 sequence replaced by
# EF BF BD, one per maximal subpart. A valid body is returned unchanged,
# byte for byte: a leading byte-order mark is kept (Google's parser skips
# it), and so is a NUL, which is valid UTF-8. No line feed or carriage
# return is ever consumed, so lines keep their numbers.
utf8_replacement_decode_v1 <- function(bytes) {
  if (length(bytes) == 0L || utf8_body_valid_v1(bytes)) {
    return(bytes)
  }
  b <- as.integer(bytes)
  invalid <- utf8_invalid_runs_v1(b)
  drop <- logical(length(b))
  drop[sequence(invalid$ends - invalid$starts + 1L,
                from = invalid$starts)] <- TRUE
  kept <- which(!drop)
  fffd <- c(0xefL, 0xbfL, 0xbdL)
  value <- c(b[kept], rep(fffd, length(invalid$starts)))
  key <- c(kept, rep(invalid$starts, each = 3L) +
             rep(c(0, 0.25, 0.5), length(invalid$starts)))
  as.raw(value[order(key)])
}

# The invalid sequences of `b` (a body's octets as integers), each a maximal
# subpart: its first and last position.
utf8_invalid_runs_v1 <- function(b) {
  sequences <- utf8_sequences_v1(b)
  # An octet no sequence reaches is a run of its own; a sequence cut short is
  # one run, up to the octet that broke it, which is read afresh.
  lone <- b >= 0x80L
  lone[sequence(sequences$taken + 1L, from = sequences$at)] <- FALSE
  lone <- which(lone)
  cut <- sequences$taken < sequences$need
  starts <- sequences$at[cut]
  list(starts = c(starts, lone),
       ends = c(starts + sequences$taken[cut], lone))
}

# Whether `bytes` is valid UTF-8; a NUL is valid, so it is read as any
# other ASCII byte.
utf8_body_valid_v1 <- function(bytes) {
  nul <- bytes == as.raw(0L)
  if (any(nul)) {
    bytes[nul] <- as.raw(1L)
  }
  validUTF8(rawToChar(bytes))
}

# The body the `claude` reader matches: the replacement-decoded bytes of
# `body`; any other reader, or none, reads `body` as it is.
reader_body_v1 <- function(body, reader) {
  if (identical(reader, "claude")) utf8_replacement_decode_v1(body) else body
}
