# Bing's adopted inert set, robotstxtbing 0.2.0 spec section 10 (amended
# 2026-12-03). The Disallow sweep is Tester evidence for Bingbot and
# AdIdxBot; Allow, wildcard forms and generic tokens are inferred.
# Read Bing's own field names and full physical lines, not Google's
# prefix/typo grammar, NUL cut or 16,663-byte line buffer. `crawlers` names
# the only Bing crawlers that read the line as a rule, where its field name is
# a misspelled one they obey (bing_rule_crawlers()); NULL for an exact name.
bing_unicode_rule_diagnostic <- function(line_bytes, crawlers = NULL) {
  hash <- match(as.raw(0x23), line_bytes, nomatch = length(line_bytes) + 1L)
  bytes <- line_bytes[seq_len(hash - 1L)]
  colon <- match(as.raw(0x3a), bytes)
  value <- validation_raw_slice(bytes, colon + 1L, length(bytes))
  if (length(value) < 2L || !validation_utf8_line(value)) {
    return(NULL)
  }
  lead <- as.integer(value[-length(value)])
  tail <- as.integer(value[-1L])
  hit <- which(
    (lead == 0xC2L & tail %in% c(0x81L, 0x8DL, 0x8FL, 0x90L, 0x9DL,
                                0xA0L:0xBFL)) |
      (lead == 0xC3L & tail %in% 0x80L:0xBFL) |
      (lead == 0xCCL & tail %in% c(0x81L, 0x84L, 0x85L, 0x88L, 0x8AL, 0xA7L))
  )
  if (length(hit) == 0L) {
    return(NULL)
  }
  points <- (lead[hit] - 0xC0L) * 64L + tail[hit] - 0x80L
  first <- !duplicated(points)
  points <- points[first]
  hit <- hit[first]
  cap <- 10L
  shown <- seq_len(min(length(hit), cap))
  items <- sprintf("U+%04X (UTF-8 %02X %02X, line byte %d)",
                   points[shown], lead[hit[shown]], tail[hit[shown]],
                   colon + hit[shown])
  listed <- toString(items)
  if (length(hit) > cap) {
    listed <- sprintf("%s, and %d more distinct characters", listed,
                      length(hit) - cap)
  }
  key <- bytes[seq_len(colon - 1L)]
  key <- key[!key %in% as.raw(c(0x20, 0x09))]
  list(
    directive = if (is.null(crawlers)) {
      rawToChar(ascii_lower_raw_v1(key))
    } else {
      "disallow"
    },
    message = paste0(
      if (!is.null(crawlers)) {
        sprintf(
          if (length(crawlers) == 1L) {
            paste0("Of Bing's crawlers, only %s has this line as a rule: it ",
                   "reads `%s` as `Disallow`. ")
          } else {
            paste0("%s have this line as a rule: they read `%s` as ",
                   "`Disallow`. ")
          },
          paste(crawlers, collapse = " and "), rawToChar(key)
        )
      },
      "The package's Bing backend ignores this rule because its value ",
      "contains ", listed, ". The affected set comes from Bing Tester ",
      "Disallow observations for Bingbot and AdIdxBot (one or two dates ",
      "per character); Allow, wildcard forms and generic-token behavior ",
      "are inferred. Live crawler behavior is not established.",
      if (any(value == as.raw(0))) {
        " NUL handling here is package behavior, unmeasured in the Tester."
      }
    )
  )
}

# The misspelled Disallow lines that one of Bing's crawlers applies as rules
# (bing_misspelled_fields()), as a list named by line of the crawlers that do
# (ROBO-tteivedo): each only in a group it selects, so `Disalow` under
# `User-agent: Foo` is no crawler's. `groups` is validation_groups().
bing_rule_crawlers <- function(bytes, groups) {
  out <- list()
  if (is.null(groups$bing_crawlers)) {
    return(out)
  }
  canonical <- bing_parse_inventory(list(bytes), reading = "canonical")[[1L]]
  found <- bing_crawler_inventories(bytes, canonical)
  labels <- c(bingbot = "Bingbot", adidxbot = "AdIdxBot")
  for (crawler in names(found)) {
    own <- found[[crawler]]
    held <- own$groups$group_id[own$groups$line %in% own$selected[[1L]]]
    lines <- own$rules$line[own$rules$group_id %in% held]
    for (line in setdiff(lines, canonical$rules$line)) {
      key <- as.character(line)
      out[[key]] <- c(out[[key]], labels[[crawler]])
    }
  }
  out
}
