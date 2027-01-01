# Bing's adopted inert set, robotstxtbing 0.5.0 spec section 10 (amended
# 2026-12-03 and 2026-12-26), as the characters' code points. The Disallow
# sweep is Tester evidence for Bingbot and AdIdxBot; Allow, wildcard forms and
# generic tokens are inferred.
bing_inert_points <- c(0x81L, 0x8DL, 0x8FL, 0x90L, 0x9DL, 0xA0L:0xFFL,
                       0x110L, 0x301L, 0x304L, 0x305L, 0x308L, 0x30AL,
                       0x327L, 0x2019L, 0x20ACL)

# Read Bing's own field names and full physical lines, not Google's
# prefix/typo grammar, NUL cut or 16,663-byte line buffer. `crawlers` names
# the only Bing crawlers that read the line as a rule, where its field name is
# a misspelled one they obey or it has no colon (bing_rule_crawlers()); NULL
# for an exact name with a colon.
bing_unicode_rule_diagnostic <- function(line_bytes, crawlers = NULL) {
  # Every character of the set is outside ASCII.
  if (!any(line_bytes >= as.raw(0x80))) {
    return(NULL)
  }
  hash <- match(as.raw(0x23), line_bytes, nomatch = length(line_bytes) + 1L)
  bytes <- line_bytes[seq_len(hash - 1L)]
  colon <- bing_rule_separator(bytes)
  value <- validation_raw_slice(bytes, colon + 1L, length(bytes))
  if (length(value) < 2L || !validation_utf8_line(value)) {
    return(NULL)
  }
  # The value is well-formed, so its characters and their first bytes pair up.
  start <- which(!(value >= as.raw(0x80) & value < as.raw(0xC0)))
  points <- bing_value_points(value)
  hit <- which(points %in% bing_inert_points & !duplicated(points))
  if (length(hit) == 0L) {
    return(NULL)
  }
  cap <- 10L
  shown <- hit[seq_len(min(length(hit), cap))]
  utf8 <- vapply(points[shown], function(point) {
    paste(sprintf("%02X", as.integer(charToRaw(intToUtf8(point)))),
          collapse = " ")
  }, "")
  items <- sprintf("U+%04X (UTF-8 %s, line byte %d)", points[shown], utf8,
                   colon + start[shown])
  listed <- toString(items)
  if (length(hit) > cap) {
    listed <- sprintf("%s, and %d more distinct characters", listed,
                      length(hit) - cap)
  }
  key <- bing_rule_key(bytes, colon)
  list(
    directive = bing_rule_directive(key, crawlers),
    message = paste0(
      bing_crawlers_prefix(key, crawlers, bytes[[colon]]),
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

# The code points of a well-formed UTF-8 value. No R string holds a NUL, so
# one counts as a space; neither is inert.
bing_value_points <- function(value) {
  value[value == as.raw(0)] <- as.raw(0x20)
  utf8ToInt(rawToChar(value))
}

# Where the key of a line Bing reads as a rule ends: at its colon or, in one
# its crawlers obey without a colon (`Disallow /x`), at the first space or tab
# after the name.
bing_rule_separator <- function(bytes) {
  colon <- match(as.raw(0x3a), bytes)
  if (!is.na(colon)) {
    return(colon)
  }
  blank <- bytes %in% as.raw(c(0x20, 0x09))
  which(blank & cumsum(!blank) > 0L)[[1L]]
}

# A Bing rule line's key, without the spaces and tabs around it, and its
# directive: the key's lower case, or the one a name only its crawlers obey
# stands for. Every
# such name for Allow starts with `Allow` in some capitalization.
bing_rule_key <- function(bytes, colon) {
  key <- bytes[seq_len(colon - 1L)]
  kept <- which(!key %in% as.raw(c(0x20, 0x09)))
  # A line with no colon has its name before the blank, so there is always one.
  key[kept[[1L]]:kept[[length(kept)]]]
}

bing_rule_directive <- function(key, crawlers) {
  folded <- ascii_lower_raw_v1(key)
  if (is.null(crawlers)) {
    rawToChar(folded)
  } else if (identical(folded[1L], charToRaw("a"))) {
    "allow"
  } else {
    "disallow"
  }
}

# The sentence naming the only Bing crawlers that read a misspelled key, or
# one with no colon (`separator` is the byte that ends the key), as a rule; ""
# for an exact name (`crawlers` NULL).
bing_crawlers_prefix <- function(key, crawlers, separator = as.raw(0x3a)) {
  if (is.null(crawlers)) {
    return("")
  }
  as <- if (bing_rule_directive(key, crawlers) == "allow") "Allow" else
    "Disallow"
  sprintf(
    if (length(crawlers) == 1L) {
      paste0("Of Bing's crawlers, only %s has this line as a rule: it ",
             "reads `%s`%s as `%s`. ")
    } else {
      paste0("%s have this line as a rule: they read `%s`%s as `%s`. ")
    },
    paste(crawlers, collapse = " and "), validation_prefix_key_shown(key),
    if (separator == as.raw(0x3a)) "" else ", with no colon,", as
  )
}

# A rule whose value holds raw non-ASCII characters outside the inert set
# (bing_unicode_rule_diagnostic() finds none): the package's Bing matcher
# compares it byte for byte, so it matches the raw URL and not the escaped
# one, as Bing's tester did for a raw Cyrillic rule; an escaped rule matched
# only the identically escaped URL there (design/bing-unicode-warning.md,
# "Raw characters outside the set"). `raw` is the line's bing_raw_rule(), and
# `crawlers` as in bing_unicode_rule_diagnostic(). `readers` names the recorded
# Bing crawlers that apply the rule (bing_rule_readers()). `twin`: each of
# them also reads the rule's escaped form in its group (bing_escaped_twins()),
# which changes the advice from adding it to keeping both. The row's text is
# `message`, then `advice`; `added` is the length of the line the advice adds, 0
# for none (report_bing_unicode()).
bing_raw_rule_diagnostic <- function(raw, crawlers, readers, twin, views,
                                     line, bare) {
  chars <- raw_character_listing(raw$value, raw$offset)
  key <- bing_rule_key(raw$bytes, raw$colon)
  directive <- bing_rule_directive(key, crawlers)
  note <- rule_edit_note(bare, directive, rawToChar(raw$value))
  advice <- if (is.null(note)) bing_raw_rule_advice(raw$value, twin,
                                                    chars$escape) else
    list(text = note, adds = FALSE)
  folder <- if (directive == "allow") bing_raw_rule_folder(raw$value)
  if (!is.null(folder) &&
        !all(readers %in% index_allow_bing(views, line, folder))) {
    folder <- NULL
  }
  list(
    directive = directive,
    message = paste0(
      bing_crawlers_prefix(key, crawlers, raw$bytes[[raw$colon]]),
      "For ", paste(readers, collapse = " and "), ", the package's Bing ",
      "matcher compares this rule byte for byte, so it matches URLs that ",
      "carry its non-ASCII characters raw, not percent-encoded: raw ",
      chars$listed, ". Bing's tester did the same for a raw Cyrillic ",
      "rule, and matched an escaped rule only to the identically escaped ",
      "URL.",
      if (!is.null(folder)) {
        sprintf(paste0(
          " As an Allow of an 'index.htm' page it also applies to the folder ",
          "'%s', and so would its escaped form."
        ), query_parameter_cap(folder, 40L))
      }
    ),
    advice = advice$text,
    added = if (advice$adds) {
      # Each octet outside ASCII takes three as an escape.
      max(raw$size, nchar(directive) + 2 + length(raw$value)) +
        2 * sum(raw$value >= as.raw(0x80))
    } else {
      0
    }
  )
}

# The folder that Bing's own crawlers try an Allow of `value` as too, whatever
# follows `/index.htm`; NULL for none, or for one that is not plain, such as one
# with a raw character of its own.
bing_raw_rule_folder <- function(value) {
  text <- rawToChar(value)
  folder <- sub("[^/]*$", "", text, useBytes = TRUE)
  if (grepl("/index[.]htm[^/]*$", text, useBytes = TRUE) &&
        grepl("^/[A-Za-z0-9._~/-]*$", folder, useBytes = TRUE)) {
    folder
  }
}

# The rule on a line, for bing_raw_rule_diagnostic(): its `bytes` up to a `#`,
# where its key ends (`colon`), its `value`, trimmed, and the bytes before that
# (`offset`), and the `size` of the whole line. NULL for one that gets no row:
# only a well-formed UTF-8 value led by `/` or `*`, without a NUL, as
# yandex_unicode_rule_diagnostic() reads it, does, since a rule that matches no
# URL for another reason gets none. Same line grammar as
# bing_unicode_rule_diagnostic().
bing_raw_rule <- function(line_bytes) {
  hash <- match(as.raw(0x23), line_bytes, nomatch = length(line_bytes) + 1L)
  bytes <- line_bytes[seq_len(hash - 1L)]
  if (!any(bytes >= as.raw(0x80))) {
    return(NULL)
  }
  colon <- bing_rule_separator(bytes)
  kept <- which(!bytes %in% as.raw(c(0x20, 0x09)))
  kept <- kept[kept > colon]
  if (length(kept) == 0L || !bytes[[kept[[1L]]]] %in% charToRaw("/*")) {
    return(NULL)
  }
  value <- bytes[kept[[1L]]:kept[[length(kept)]]]
  if (!any(value >= as.raw(0x80)) || any(value == as.raw(0)) ||
        !validation_utf8_line(value)) {
    return(NULL)
  }
  list(bytes = bytes, colon = colon, value = value, offset = kept[[1L]] - 1L,
       size = length(line_bytes))
}

# The advice for a raw rule: `escape` spells its escaped form, and `twin`
# says the group holds that form already. As `text`, and `adds`, whether it says
# to add a line.
bing_raw_rule_advice <- function(value, twin, escape) {
  caution <- rule_unicode_caution(value)
  text <- if (!is.null(caution)) {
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
  list(text = text, adds = is.null(caution) && !twin)
}

# The lines only Bing's own crawlers apply as rules, for a misspelled field
# name or no colon, as `line`, in order, and `crawlers`, a list of the names of
# those that do (ROBO-tteivedo): each only in a group it selects,
# so `Disalow` under `User-agent: Foo` is no crawler's. `views` is
# engine_views(). Linear in the lines.
bing_rule_crawlers <- function(views) {
  crawlers <- bing_crawler_inventories(views)
  if (is.null(crawlers)) {
    return(list(line = integer(), crawlers = list()))
  }
  shared <- views("bing")$native$rules$line
  lines <- lapply(crawlers, function(own) {
    setdiff(bing_selected_rule_lines(own), shared)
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

# For each crawler in `reads`, the parses of Bingbot and AdIdxBot
# (bing_crawler_reads()), whether each of lines 1
# to `n` is a rule it applies, by the selection bing_rule_crawlers() uses.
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

# For each crawler in `reads` (as bing_rule_selection() takes them), whether,
# for each of lines 1 to `n`, a rule it reads in the same group, of the same
# directive, holds the escaped form of the raw rule on that line. The case of an
# escape makes no difference, as Bing's matcher upper-cases those of a rule
# (#287). Each value is spelled once and all are looked up together, so the work
# grows with the file and not with the square of a group's rules (#132). A rule
# with a NUL is no escaped form: bing_escaped_form() writes the NUL as `%00`.
bing_escaped_twins <- function(reads, n) {
  lapply(reads, function(own) {
    rules <- own$rules
    raw <- vapply(rules$value_raw, function(value) {
      any(value >= as.raw(0x80))
    }, NA)
    nul <- vapply(rules$value_raw, function(value) any(value == 0), NA)
    escaped <- vapply(rules$value_raw, bing_escaped_form, "")
    escaped <- gsub("(%[0-9A-Fa-f]{2})", "\\U\\1", escaped, perl = TRUE)
    key <- paste(rules$group_id, rules$type, escaped)
    seq_len(n) %in% rules$line[raw & key %in% key[!raw & !nul]]
  })
}

# Whether each of the crawlers labeled `readers` has a twin of the rule on
# `line` (`twins`, bing_escaped_twins()).
bing_twin_for_all <- function(twins, readers, line) {
  own <- twins[bing_crawler_labels[names(twins)] %in% readers]
  all(vapply(own, `[[`, NA, line))
}

# A rule value with each byte outside ASCII as an upper-case percent-escape. A
# NUL, which no raw rule with a row holds, becomes `%00`.
bing_escaped_form <- function(value) {
  paste(bing_escaped_bytes[as.integer(value) + 1L], collapse = "")
}

bing_escaped_bytes <- c(
  "%00", vapply(1:127, intToUtf8, ""), sprintf("%%%02X", 128:255)
)
