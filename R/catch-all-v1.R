# The catch-all mode of the v1 facades (#50): what may a crawler do when
# no group of the file names it? `catch_all = TRUE` asks that, and names no
# crawler.
#
# Every matcher takes a token, so each body is matched with a word that stands
# nowhere in it (unnamed_token_v1()). No group of that body can name the word,
# whatever name a caller could think of the file does hold, so the matcher
# reads the `*` groups, or no group at all. What counts as a group stays the
# matcher's: under rfc9309 a `User-agent: MJ12bot` is none, and its rules
# join the group above, as for every crawler.

# `catch_all` as one flag. It names no crawler, so a token beside it is an
# error, and so is a reader whose crawler reads no `*` group.
validate_catch_all_v1 <- function(catch_all, token_given, reader) {
  if (isFALSE(catch_all)) {
    return(FALSE)
  }
  if (!isTRUE(catch_all)) {
    robots_abort(
      "`catch_all` must be one TRUE or FALSE for the whole call.",
      "robotstxtr_invalid_catch_all"
    )
  }
  if (token_given) {
    robots_abort(
      paste0(
        "`catch_all = TRUE` asks what a crawler that no group names may do; ",
        "leave `robots_product_token` out."
      ),
      "robotstxtr_catch_all_conflict"
    )
  }
  if (!is.null(reader) && !reader_has_catch_all_v1(reader)) {
    robots_abort(
      sprintf(
        paste0(
          "Reader \"%s\" has no catch-all mode: its crawler never reads the ",
          "`*` group."
        ),
        reader
      ),
      "robotstxtr_catch_all_conflict"
    )
  }
  TRUE
}

# Whether the crawler a reader is for reads the `*` groups when no group names
# it. An engine reader is for no single crawler. Vectorized over `reader`.
reader_has_catch_all_v1 <- function(reader) {
  table <- engine_reader_group_selection_v1()
  ignores <- table$group_selection %in% star_ignoring_selection_modes_v1()
  !vapply(reader, function(id) {
    id %in% agent_preset_ids_v1() && any(
      ignores[table$reader == id & table$robots_product_token %in%
                agent_preset_measured_token_v1(id)]
    )
  }, logical(1L), USE.NAMES = FALSE)
}

# The word each matcher row is matched with, one per source in `sources`,
# which index `bodies`.
catch_all_tokens_v1 <- function(bodies, sources) {
  distinct <- unique(sources)
  words <- vapply(bodies[distinct], unnamed_token_v1, character(1L))
  words[match(sources, distinct)]
}

# The first word, in alphabetical order, of five letters (more in a body of
# millions of bytes) that `body` does not hold in any case. Every other byte
# is left out first, so no reading that drops a byte can find the word either.
# A body of n letters holds at most n words of one length, so one is always
# free, and a file cannot make the search long.
unnamed_token_v1 <- function(body) {
  code <- as.integer(body)
  code <- code[code >= 0x41L & code <= 0x7aL]
  letter <- bitwAnd(code, 0x1fL)
  letter <- letter[letter >= 1L & letter <= 26L] - 1L
  size <- 5L
  while (26^size <= length(letter)) {
    size <- size + 1L
  }
  number <- numeric(max(0L, length(letter) - size + 1L))
  for (k in seq_len(size)) {
    number <- number * 26 + letter[k - 1L + seq_along(number)]
  }
  held <- sort(unique(number))
  free <- match(FALSE, held == seq_along(held) - 1, length(held) + 1L) - 1L
  digits <- free %/% 26^((size - 1L):0) %% 26
  paste(letters[digits + 1], collapse = "")
}
