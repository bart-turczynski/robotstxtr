# The UTF-8 byte-order mark.
utf8_bom <- as.raw(c(0xef, 0xbb, 0xbf))

# The UTF-8 sequences in `octets` (integers), one for each octet that can lead
# one (RFC 3629, section 4): its position (`at`), the continuation octets it
# asks for (`need`) and how many of those follow in range (`taken`). Four
# leads narrow the range of the second octet: after E0 and F0 a lower one is
# overlong, after ED a higher one is a surrogate, and after F4 a higher one is
# above U+10FFFF. No lead is itself a continuation octet, so the sequences
# never overlap.
utf8_sequences_v1 <- function(octets) {
  at <- which(octets >= 0xC2L & octets <= 0xF4L)
  lead <- octets[at]
  need <- 1L + (lead >= 0xE0L) + (lead >= 0xF0L)
  lo <- rep(0x80L, length(at))
  lo[lead == 0xE0L] <- 0xA0L
  lo[lead == 0xF0L] <- 0x90L
  hi <- rep(0xBFL, length(at))
  hi[lead == 0xEDL] <- 0x9FL
  hi[lead == 0xF4L] <- 0x8FL
  follows <- function(k, lo, hi) {
    x <- octets[at + k]
    need >= k & !is.na(x) & x >= lo & x <= hi
  }
  second <- follows(1L, lo, hi)
  third <- second & follows(2L, 0x80L, 0xBFL)
  fourth <- third & follows(3L, 0x80L, 0xBFL)
  list(at = at, need = need, taken = second + third + fourth)
}

# The bytes of a supplied robots.txt string, shared by every text entry point
# (ROBO-tipzbglv). A string marked "bytes" is used verbatim, and one marked
# UTF-8 is already UTF-8. An unmarked ("unknown") string is taken as UTF-8
# bytes as written when native_text_as_written() holds: enc2utf8() would
# re-encode it as native-locale text, and under LC_CTYPE C, whose charset is
# ASCII, that escapes each non-ASCII byte as "<xx>". In any other native
# encoding (an 8-bit locale such as ISO-8859-1 or ISO-8859-15) an unmarked
# string is native text, so it is converted. A string marked "latin1" is
# converted. A raw vector is the body's bytes and is returned unchanged, NULs
# included, so a supplied body reaches each reader as a fetched one does
# (ROBO-fgapczut).
text_body_bytes_v1 <- function(robots_txt) {
  if (is.raw(robots_txt)) {
    # Names, dim or a class are not body bytes; a stored body equals a
    # fetched one.
    return(as.vector(robots_txt))
  }
  encoding <- Encoding(robots_txt)
  if (identical(encoding, "bytes")) {
    return(charToRaw(robots_txt))
  }
  if (identical(encoding, "unknown") && native_text_as_written()) {
    return(charToRaw(robots_txt))
  }
  charToRaw(enc2utf8(robots_txt))
}

# TRUE when the session's native encoding is UTF-8 or ASCII (the C locale), so
# an unmarked string's bytes are already what a UTF-8 reading wants. The C
# locale reports its codeset under several names; a platform that reports none
# is not assumed to be ASCII. `info` is l10n_info()'s shape; tests pass their
# own, since the fleet image installs no 8-bit locale.
native_text_as_written <- function(info = l10n_info()) {
  if (isTRUE(info[["UTF-8"]])) {
    return(TRUE)
  }
  codeset <- info[["codeset"]]
  is.character(codeset) && length(codeset) == 1L &&
    codeset %in% c("US-ASCII", "ANSI_X3.4-1968", "ASCII")
}

# A URL for a cpp11 extractor boundary, which translates its string to UTF-8
# (ROBO-eaeawkwc). An unmarked ("unknown") URL is marked UTF-8 when
# native_text_as_written() holds, so its bytes cross as written, as an
# unmarked robots.txt body's do (text_body_bytes_v1()); under LC_CTYPE C the
# translation would otherwise escape each non-ASCII byte as "<xx>". Any other
# URL is returned unchanged: one marked latin1, or unmarked in an 8-bit native
# locale, is still converted by the boundary, and one marked "bytes" still
# raises its translation error there.
url_native_as_utf8_v1 <- function(url, info = l10n_info()) {
  url <- as.character(url)
  if (!native_text_as_written(info)) {
    return(url)
  }
  unmarked <- Encoding(url) == "unknown"
  Encoding(url[unmarked]) <- "UTF-8"
  url
}

matcher_string_v1 <- function(body) {
  decode_matcher_body(body)
}
