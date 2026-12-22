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
  key <- bing_rule_key(bytes, colon)
  list(
    directive = bing_rule_directive(key, crawlers),
    message = paste0(
      bing_crawlers_prefix(key, crawlers),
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

# A Bing rule line's key, spaces and tabs dropped, and its directive: the
# key's lower case, or `disallow` for a misspelled name a crawler obeys.
bing_rule_key <- function(bytes, colon) {
  key <- bytes[seq_len(colon - 1L)]
  key[!key %in% as.raw(c(0x20, 0x09))]
}

bing_rule_directive <- function(key, crawlers) {
  if (is.null(crawlers)) rawToChar(ascii_lower_raw_v1(key)) else "disallow"
}

# The sentence naming the only Bing crawlers that read a misspelled key as
# `Disallow`; "" for an exact name (`crawlers` NULL).
bing_crawlers_prefix <- function(key, crawlers) {
  if (is.null(crawlers)) {
    return("")
  }
  sprintf(
    if (length(crawlers) == 1L) {
      paste0("Of Bing's crawlers, only %s has this line as a rule: it ",
             "reads `%s` as `Disallow`. ")
    } else {
      paste0("%s have this line as a rule: they read `%s` as `Disallow`. ")
    },
    paste(crawlers, collapse = " and "), rawToChar(key)
  )
}

# A rule whose value holds raw non-ASCII characters outside the inert set
# (bing_unicode_rule_diagnostic() finds none): the package's Bing matcher
# compares it byte for byte, so it matches the raw URL and not the escaped
# one, as Bing's tester did for a raw Cyrillic rule; an escaped rule matched
# only the identically escaped URL there (design/bing-unicode-warning.md,
# "Raw characters outside the set"). Only a well-formed UTF-8 value led by `/`
# or `*`, without a NUL, as yandex_unicode_rule_diagnostic() reads it: a rule
# that matches no URL for another reason gets no row. Same line grammar and
# `crawlers` as bing_unicode_rule_diagnostic(). `readers` names the recorded
# Bing crawlers that apply the rule (bing_rule_readers(); NULL for both), and
# `siblings` the values of the other rules of its group and directive
# (bing_rule_siblings()): one equal to the rule's upper-case escaped form
# changes the advice from adding it to keeping both.
bing_raw_rule_diagnostic <- function(line_bytes, crawlers = NULL,
                                     readers = crawlers, siblings = list()) {
  high <- as.raw(0x80)
  hash <- match(as.raw(0x23), line_bytes, nomatch = length(line_bytes) + 1L)
  bytes <- line_bytes[seq_len(hash - 1L)]
  colon <- match(as.raw(0x3a), bytes)
  kept <- which(!bytes %in% as.raw(c(0x20, 0x09)))
  kept <- kept[kept > colon]
  if (length(kept) == 0L || !bytes[[kept[[1L]]]] %in% charToRaw("/*")) {
    return(NULL)
  }
  offset <- kept[[1L]] - 1L
  value <- bytes[kept[[1L]]:kept[[length(kept)]]]
  if (!any(value >= high) || any(value == as.raw(0)) ||
        !validation_utf8_line(value)) {
    return(NULL)
  }
  at <- which(value >= as.raw(0xc0))
  chars <- lapply(at, function(i) {
    width <- 2L + (value[[i]] >= as.raw(0xe0)) + (value[[i]] >= as.raw(0xf0))
    value[seq.int(i, length.out = width)]
  })
  points <- vapply(chars, function(b) utf8ToInt(rawToChar(b)), integer(1L))
  first <- !duplicated(points)
  at <- at[first]
  chars <- chars[first]
  points <- points[first]
  cap <- 10L
  shown <- seq_len(min(length(points), cap))
  hex <- vapply(chars[shown], function(b) {
    paste(sprintf("%02X", as.integer(b)), collapse = " ")
  }, "")
  listed <- toString(sprintf("U+%04X (UTF-8 %s, line byte %d)",
                             points[shown], hex, offset + at[shown]))
  if (length(points) > cap) {
    listed <- sprintf("%s, and %d more distinct characters", listed,
                      length(points) - cap)
  }
  escape <- sprintf("%%%s for U+%04X", gsub(" ", "%", hex[[1L]], fixed = TRUE),
                    points[[1L]])
  escaped <- unlist(lapply(as.list(value), function(b) {
    if (b >= high) charToRaw(sprintf("%%%02X", as.integer(b))) else b
  }))
  twin <- any(vapply(siblings, identical, NA, escaped))
  caution <- rule_unicode_caution(value)
  if (is.null(readers)) {
    readers <- unname(bing_crawler_labels)
  }
  key <- bing_rule_key(bytes, colon)
  list(
    directive = bing_rule_directive(key, crawlers),
    message = paste0(
      bing_crawlers_prefix(key, crawlers),
      "For ", paste(readers, collapse = " and "), ", the package's Bing ",
      "matcher compares this rule byte for byte, so it matches URLs that ",
      "carry its non-ASCII characters raw, not percent-encoded: raw ",
      listed, ". Bing's tester did the same for a raw rule above U+00FF, ",
      "and matched an escaped rule only to the identically escaped URL. ",
      if (!is.null(caution)) {
        paste0(if (twin) "The group also holds the escaped form. ", caution)
      } else if (twin) {
        sprintf(paste0("The group also holds the escaped form (%s): keep ",
                       "both rules, since each form matches only its own ",
                       "spelling."), escape)
      } else {
        sprintf(paste0("Add the escaped form as a second rule (%s) and keep ",
                       "the raw one: each form matches only its own ",
                       "spelling."), escape)
      }
    )
  )
}

# The misspelled Disallow lines that one of Bing's crawlers applies as rules
# (bing_misspelled_fields()), as `line`, in order, and `crawlers`, a list of
# the names of those that do (ROBO-tteivedo): each only in a group it selects,
# so `Disalow` under `User-agent: Foo` is no crawler's. `views` is
# bing_crawler_views(). Linear in the lines.
bing_rule_crawlers <- function(views) {
  if (is.null(views)) {
    return(list(line = integer(), crawlers = list()))
  }
  lines <- lapply(views$crawlers, function(own) {
    setdiff(bing_selected_rule_lines(own), views$canonical$rules$line)
  })
  line <- unlist(lines, use.names = FALSE)
  crawler <- rep(bing_crawler_labels[names(lines)], lengths(lines))
  by_line <- split(unname(crawler), line)
  list(line = as.integer(names(by_line)), crawlers = unname(by_line))
}

# The rule lines of the groups one Bing crawler selects, in its own inventory
# `own` (an element of bing_crawler_inventories(), or bing_parse_inventory()
# for its token).
bing_selected_rule_lines <- function(own) {
  held <- own$groups$group_id[own$groups$line %in% own$selected[[1L]]]
  own$rules$line[own$rules$group_id %in% held]
}

# The inventories of `bytes` by Bingbot and AdIdxBot, the two Bing crawlers
# the package records (bing_crawler_labels), named by token: those of
# `views` (bing_crawler_views()), or, where that is NULL and the two read
# the body as any token does, each one's own parse.
bing_crawler_reads <- function(bytes, views) {
  if (!is.null(views)) {
    return(views$crawlers)
  }
  lapply(c(bingbot = "bingbot", adidxbot = "adidxbot"), function(token) {
    bing_parse_inventory(list(bytes), token)[[1L]]
  })
}

# For each crawler in `reads` (bing_crawler_reads()), whether each of lines
# 1 to `n` is a rule it applies, by the selection bing_rule_crawlers() uses.
# Built once per document, so each lookup in bing_rule_readers() is constant.
bing_rule_selection <- function(reads, n) {
  lapply(reads, function(own) seq_len(n) %in% bing_selected_rule_lines(own))
}

# The labels of the crawlers in `selected` (bing_rule_selection()) that apply
# rule `line`; none for a rule in a group neither selects, or in no group.
bing_rule_readers <- function(selected, line) {
  applies <- vapply(selected, `[[`, NA, line)
  unname(bing_crawler_labels[names(selected)[applies]])
}

# The values (raw) of the other rules of rule `line`'s group and directive,
# in any of `reads` (bing_crawler_reads()) that holds the line as a rule.
bing_rule_siblings <- function(reads, line) {
  unlist(lapply(reads, function(own) {
    rules <- own$rules
    at <- match(line, rules$line)
    if (is.na(at)) {
      return(list())
    }
    same <- rules$group_id == rules$group_id[[at]] &
      rules$type == rules$type[[at]] & rules$line != line
    rules$value_raw[same]
  }), recursive = FALSE, use.names = FALSE)
}
