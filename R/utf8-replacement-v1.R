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
  n <- length(b)
  high <- which(b >= 0x80L)
  # Preallocated: at most one replacement per byte at or above 0x80.
  starts <- integer(length(high))
  ends <- integer(length(high))
  k <- 0L
  h <- 1L
  while (h <= length(high)) {
    i <- high[[h]]
    x <- b[[i]]
    need <- if (x >= 0xc2L && x <= 0xdfL) {
      1L
    } else if (x >= 0xe0L && x <= 0xefL) {
      2L
    } else if (x >= 0xf0L && x <= 0xf4L) {
      3L
    } else {
      0L
    }
    j <- 0L
    if (need > 0L) {
      lo <- if (x == 0xe0L) 0xa0L else if (x == 0xf0L) 0x90L else 0x80L
      hi <- if (x == 0xedL) 0x9fL else if (x == 0xf4L) 0x8fL else 0xbfL
      while (j < need && i + j + 1L <= n &&
               b[[i + j + 1L]] >= lo && b[[i + j + 1L]] <= hi) {
        j <- j + 1L
        lo <- 0x80L
        hi <- 0xbfL
      }
    }
    if (need == 0L || j < need) {
      # An invalid lead byte, a lone continuation byte, or a sequence cut
      # short: lead and the continuation bytes taken so far are one
      # replacement; the byte that broke it is read afresh.
      k <- k + 1L
      starts[[k]] <- i
      ends[[k]] <- i + j
    }
    next_i <- i + j + 1L
    while (h <= length(high) && high[[h]] < next_i) {
      h <- h + 1L
    }
  }
  starts <- starts[seq_len(k)]
  ends <- ends[seq_len(k)]
  drop <- logical(n)
  drop[sequence(ends - starts + 1L, from = starts)] <- TRUE
  kept <- which(!drop)
  fffd <- c(0xefL, 0xbfL, 0xbdL)
  value <- c(b[kept], rep(fffd, length(starts)))
  key <- c(kept, rep(starts, each = 3L) + rep(c(0, 0.25, 0.5),
                                               length(starts)))
  as.raw(value[order(key)])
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
