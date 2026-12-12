#!/usr/bin/env Rscript
# Count the User-agent names written in a set of robots.txt bodies: the
# candidates for inst/extdata/crawler-tokens.csv (design/crawler-token-list.md).
#
#   Rscript data-raw/crawler-name-counts.R <ua.rds> [min_bodies]
#
# <ua.rds> is a data frame with one row per distinct User-agent value of a
# body: `body_id`, `value`, and `star` (TRUE for `*`). It is private and stays
# outside the repository. Prints tab-separated rows, most bodies first:
# `folded`, the name with ASCII case folded and `-`, `_`, `.` and spaces
# dropped, `bodies`, the distinct bodies naming it, and `spelling`, the
# spelling found in the most bodies. Only names in at least `min_bodies`
# bodies (default 200) are printed. No body id is ever printed.

args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% 1:2) {
  stop("usage: crawler-name-counts.R <ua.rds> [min_bodies]", call. = FALSE)
}
min_bodies <- if (length(args) == 2L) as.integer(args[[2L]]) else 200L

ua <- readRDS(args[[1L]])
ua <- ua[!ua$star, c("body_id", "value")]
# A value with a byte outside ASCII is left to the look-alike notes, as in
# validation_near_miss().
ascii <- !grepl("[^\\x01-\\x7F]", ua$value, perl = TRUE, useBytes = TRUE)
ua <- ua[ascii, ]
ua$folded <- gsub(
  "[-_. ]", "",
  chartr(paste(LETTERS, collapse = ""), paste(letters, collapse = ""),
         ua$value)
)
ua <- ua[nzchar(ua$folded), ]

named <- unique(ua[c("body_id", "folded")])
bodies <- table(named$folded)
bodies <- bodies[bodies >= min_bodies]
ua <- unique(ua[ua$folded %in% names(bodies), ])
# Ties between spellings go to the first in byte order.
spelling <- vapply(split(ua$value, ua$folded), function(v) {
  n <- table(v)
  sort(names(n)[n == max(n)], method = "radix")[[1L]]
}, character(1L))
out <- data.frame(
  folded = names(bodies),
  bodies = as.integer(bodies),
  spelling = unname(spelling[names(bodies)]),
  stringsAsFactors = FALSE
)
out <- out[order(-out$bodies, out$folded, method = "radix"), ]
write.table(out, stdout(), sep = "\t", quote = FALSE, row.names = FALSE)
