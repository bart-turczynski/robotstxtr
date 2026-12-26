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
# ASCII, that escapes each non-ASCII byte as "<xx>", or on Windows drops its
# top bit (#119). In any other native encoding (an 8-bit locale such as
# ISO-8859-1 or ISO-8859-15) an unmarked string is native text, so it is
# converted. A string marked "latin1" is converted. A raw vector is the body's
# bytes and is returned unchanged, NULs included, so a supplied body reaches
# each reader as a fetched one does (ROBO-fgapczut).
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
# locale reports its codeset under several names. Windows reports no codeset,
# and there the fault itself is asked for (native_drops_top_bit(), #119); any
# other session that names none is not assumed to be ASCII. `info` is
# l10n_info()'s shape; tests pass their own, and their own `drops_top_bit`,
# since the fleet image installs no 8-bit locale and is not Windows.
native_text_as_written <- function(info = l10n_info(),
                                   drops_top_bit = native_drops_top_bit()) {
  if (isTRUE(info[["UTF-8"]])) {
    return(TRUE)
  }
  codeset <- info[["codeset"]]
  if (is.character(codeset) && length(codeset) == 1L) {
    return(codeset %in% c("US-ASCII", "ANSI_X3.4-1968", "ASCII"))
  }
  drops_top_bit
}

# Strings that the matchers and rurl read, one per row. One marked "bytes" is
# the bytes it holds, marked UTF-8 whatever they are, as a robots.txt with that
# mark is read (text_body_bytes_v1()): R refuses to translate it, with an
# error that would end the call for every other row (#143).
bytes_as_utf8_v1 <- function(x) {
  marked <- Encoding(x) == "bytes"
  Encoding(x[marked]) <- "UTF-8"
  x
}

# Does R drop the top bit of an unmarked byte above 0x7f in this session?
#
# In a C session, Windows neither refuses nor escapes such a byte: enc2utf8(),
# iconv() from "" and the cpp11 boundary drop its top bit, so the rule
# "/caf\xc3\xa9" became "/cafC)" and a blocked page counted as allowed (#119).
# The US-ASCII code page 20127 does the same under another locale name, so one
# byte is tried, not the name: 0xb1 becomes "1" there, and in every other
# session a character that is not ASCII, or `NA`. (0x80 would stop iconv() with
# an error.)
native_drops_top_bit <- function() {
  probe <- iconv(rawToChar(as.raw(0xb1)), from = "", to = "UTF-8")
  identical(probe, "1")
}

# A URL, user agent or document id whose bytes no later step reads through the
# session's encoding (ROBO-eaeawkwc, #119). An unmarked ("unknown") string is
# marked UTF-8 when native_text_as_written() holds, so its bytes stay as
# written, as an unmarked robots.txt body's do (text_body_bytes_v1()): at the
# cpp11 boundary, which translates its strings to UTF-8, in rurl, ssrfr and
# curl, and beside a marked string. Under LC_CTYPE C the translation would
# otherwise escape each non-ASCII byte as "<xx>", or on Windows turn it into
# another ASCII character. Any other string is returned unchanged: one marked
# latin1, or unmarked in an 8-bit native locale, is still converted by the
# boundary, and one marked "bytes" would raise its translation error there
# (bytes_as_utf8_v1() comes first). Names stay.
url_native_as_utf8_v1 <- function(url, info = l10n_info()) {
  if (!is.character(url)) {
    url <- as.character(url)
  }
  unmarked <- Encoding(url) == "unknown"
  if (!any(unmarked) || !native_text_as_written(info)) {
    return(url)
  }
  Encoding(url[unmarked]) <- "UTF-8"
  url
}

# `x` to compare with, or paste to, text of another mark: marked as
# url_native_as_utf8_v1() marks it, and in UTF-8 where it was latin1, which
# paste() in a C session writes as "<xx>" (#119).
text_as_utf8_v1 <- function(x) {
  latin1_as_utf8_v1(url_native_as_utf8_v1(x))
}

latin1_as_utf8_v1 <- function(x) {
  latin1 <- Encoding(x) == "latin1"
  x[latin1] <- enc2utf8(x[latin1])
  x
}

# URLs in UTF-8, as the cpp11 boundary hands them to a matcher: a latin1 one
# is converted, and so is an unmarked one in a session whose own encoding is
# neither UTF-8 nor ASCII. One marked "bytes" stays, for the boundary to refuse.
url_as_boundary_v1 <- function(url, as_written = native_text_as_written()) {
  mark <- Encoding(url)
  convert <- mark == "latin1" | (mark == "unknown" & !as_written)
  url[convert] <- enc2utf8(url[convert])
  url
}

# `x`, made of the caller's text `given`, without the mark this package set on
# it: in a C session the caller's own strings are found in a result only while
# both are unmarked.
marked_as_given_v1 <- function(x, given) {
  if (!native_text_as_written() || !is.character(given)) {
    return(x)
  }
  own <- Encoding(given) == "unknown" & Encoding(x) == "UTF-8"
  Encoding(x[own]) <- "unknown"
  x
}

# A path to hand to the file functions, or NA for one that names no file in
# this session. Where R drops the top bit of an unmarked byte, Windows would
# open "list1.txt" for "list\xb1.txt" (#119): a path in valid UTF-8 is marked,
# so it opens the file it names, and any other one is refused.
file_path_v1 <- function(path, drops_top_bit = native_drops_top_bit()) {
  if (Encoding(path) != "unknown" || !drops_top_bit) {
    return(path)
  }
  if (!validUTF8(path)) {
    return(NA_character_)
  }
  Encoding(path) <- "UTF-8"
  path
}

matcher_string_v1 <- function(body) {
  decode_matcher_body(body)
}
