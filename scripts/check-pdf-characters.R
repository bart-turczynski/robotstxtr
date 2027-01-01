#!/usr/bin/env Rscript
# check-pdf-characters v1
#
# The PDF manual that CRAN builds fails on a character its fonts lack, and
# neither the servers nor the gate have LaTeX to show that. So the help pages
# may hold ASCII, Latin-1 and the dashes, curved quotes and ellipsis only; name
# any other character by its code point, such as U+03C2. Exit 1 lists the rest.
#
#   Rscript scripts/check-pdf-characters.R
allowed <- c(0x09, 0x20:0x7e, 0xa0:0xff, 0x2013, 0x2014, 0x2018, 0x2019,
             0x201c, 0x201d, 0x2026)
bad <- 0L
for (file in list.files("man", "[.]Rd$", full.names = TRUE)) {
  lines <- readLines(file, encoding = "UTF-8")
  for (i in seq_along(lines)) {
    odd <- setdiff(utf8ToInt(enc2utf8(lines[[i]])), allowed)
    if (length(odd) > 0L) {
      cat(sprintf("%s:%d: %s\n", file, i, toString(sprintf("U+%04X", odd))))
      bad <- bad + 1L
    }
  }
}
if (bad > 0L) quit(status = 1L)
cat("check-pdf-characters: man/ holds only characters the PDF manual can set\n")
