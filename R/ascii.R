# Locale-independent ASCII lowercase (SEOR-tldlaxgq; modeled on pslr's
# R/ascii.R, the same code as sitemapr's R/ascii.R).
#
# Base R's tolower() follows the session's LC_CTYPE. Under a Turkish or Azeri
# locale on glibc, "I" lowercases to the dotless "ı", so a comparison on a
# protocol string fails silently: "METADATA.GOOGLE.INTERNAL" stopped matching
# the blocked name (ROBO-dxrljrde), "BINGBOT" stops resolving to the bingbot
# profile, "NOINDEX" stops being a known directive. Every string robotstxtr
# folds (URL schemes and hosts, product tokens, robots.txt directive names,
# hex digests) is ASCII by definition or compared against ASCII constants, so
# only A-Z are mapped and anything else passes through unchanged. .lintr bans
# tolower(), toupper() and casefold() so a new call site cannot reintroduce
# the locale dependence.
ascii_lower <- function(x) {
  ascii_case(x, LETTERS, letters)
}

# chartr(), in time in line with the length of the text. Its own time grows with
# the square of the length of an element that has the UTF-8 mark, so the long
# ones of these go by their bytes, in ascii_case_bytes().
ascii_case <- function(x, from, to) {
  chars <- function(x) {
    chartr(paste(from, collapse = ""), paste(to, collapse = ""), x)
  }
  # As chartr() does with a factor.
  if (!is.character(x)) {
    x <- as.character(x)
  }
  long <- long_utf8(x)
  if (length(long) == 0L) {
    return(chars(x))
  }
  # Without its attributes, `x` can't have a class with a `[<-` of its own.
  kept <- attributes(x)
  attributes(x) <- NULL
  text <- x[long]
  # Any text with the UTF-8 mark decides how chartr() reads the other elements.
  x[long] <- "\u00fc"
  x <- chars(x)
  x[long] <- ascii_case_bytes(text, from[[1L]])
  attributes(x) <- kept
  x
}

# The places of the elements over 1,000 bytes that have the UTF-8 mark and that
# chartr() reads. It refuses invalid UTF-8, and also U+FFFE and U+FFFF, which
# validUTF8() accepts.
long_utf8 <- function(x) {
  # attributes() doesn't bring back what makes an S4 object one.
  if (isS4(x)) {
    return(integer())
  }
  long <- which(Encoding(x) == "UTF-8" & nchar(x, type = "bytes") > 1000L)
  text <- as.vector(unclass(x))[long]
  refused <- grepl("\\xef\\xbf[\\xbe\\xbf]", text, perl = TRUE, useBytes = TRUE)
  long[validUTF8(text) & !refused]
}

# UTF-8 text with the 26 ASCII letters from `first` on in the other case. No
# byte of a character outside ASCII is an ASCII letter.
ascii_case_bytes <- function(x, first) {
  first <- charToRaw(first)
  last <- as.raw(as.integer(first) + 25L)
  x <- vapply(
    x,
    function(s) {
      bytes <- charToRaw(s)
      letter <- bytes >= first & bytes <= last
      bytes[letter] <- xor(bytes[letter], as.raw(0x20))
      rawToChar(bytes)
    },
    "",
    USE.NAMES = FALSE
  )
  Encoding(x) <- "UTF-8"
  x
}
