# Google body reading (CONTEXT.md): what Google's parser and matcher take from
# a robots.txt body, for the matcher, the parse inventory, agent inspection
# and the validator. How Bing, Yandex and RFC 9309 read a body is not here,
# nor is Claude's decoding: the module reads the bytes it is given.

# The bytes of `body` Google's matcher reads. It parses a robots.txt's first
# 500 KiB (512,000 bytes) and ignores the rest. A line the window cuts is not
# the site's rule, so, as for a body cut at `max_bytes` (ROBO-ldpahknv),
# reading stops at the last complete line inside the window. A body over the
# window always gives fewer bytes than it holds.
google_body_window <- function(body) {
  limit <- 512000L
  if (length(body) <= limit) {
    return(body)
  }
  # One byte past the window says whether the line at its edge is complete.
  lines <- complete_lines_prefix(body[seq_len(limit + 1L)])
  lines[seq_len(min(length(lines), limit))]
}
