# How robots_parse_text() is checked against the parse inventory, for the test
# file and for dev/library-comparison/generated/parse.R.

# A shown value back to bytes: `\xE9` is one byte. Only for a file whose own
# text holds no such four characters.
parse_text_bytes <- function(text) {
  at <- gregexpr("\\\\x[0-9A-F]{2}", text, useBytes = TRUE)[[1L]]
  bytes <- charToRaw(text)
  if (at[[1L]] < 0L) {
    return(bytes)
  }
  hex <- vapply(at, function(k) rawToChar(bytes[k + 2:3]), "")
  bytes[at] <- as.raw(strtoi(hex, 16L))
  bytes[-(rep(at, each = 3L) + 1:3)]
}

# The group a rule at `line` of `body` joins, by the reader's own parser: the
# line is replaced by a rule and read again. NA when the rule joins none.
parse_text_rule_group <- function(body, reader, line, inventory) {
  at <- inventory(body, reader)$lines[line, ]
  before <- body[seq_len(at$first_byte - 1L)]
  after <- body[seq_along(body) > at$last_byte]
  rules <- inventory(c(before, charToRaw("Disallow: /x"), after), reader)$rules
  rules$group_id[match(line, rules$line)]
}

# What robots_parse_text() says of `body` that the inventory does not, or the
# other way round: the names of the tables and columns that differ.
parse_text_faults <- function(body, reader, inventory = parse_inventory_v1) {
  got <- robots_parse_text(body, reader)
  want <- inventory(body, reader)
  bytes <- function(text) lapply(text, parse_text_bytes)
  sitemap <- want$other_lines$type == "sitemap"
  known <- if (reader == "google") {
    vapply(want$other_lines$name_raw, function(name) {
      grepl("^crawl-delay$", rawToChar(name), ignore.case = TRUE,
            useBytes = TRUE)
    }, NA)
  } else {
    want$other_lines$type == "crawl_delay"
  }
  other <- function(keep, column) want$other_lines[[column]][keep]
  delay_groups <- vapply(got$crawl_delays$line, function(line) {
    parse_text_rule_group(body, reader, line, inventory)
  }, 1L)
  same <- c(
    groups = identical(got$groups$group_id, want$groups$group_id) &&
      identical(got$groups$line, want$groups$line),
    group_agents = identical(lapply(got$groups$group_agents, bytes),
                             want$groups$group_agents),
    rules = identical(as.list(got$rules[c("group_id", "type", "value_matched",
                                          "line")]),
                      as.list(want$rules[c("group_id", "type", "value_matched",
                                           "line")])),
    rule_value = identical(bytes(got$rules$value), want$rules$value_raw),
    sitemaps = identical(got$sitemaps$line, other(sitemap, "line")) &&
      identical(bytes(got$sitemaps$value), other(sitemap, "value_raw")),
    crawl_delays = identical(got$crawl_delays$line, other(known, "line")) &&
      identical(bytes(got$crawl_delays$value), other(known, "value_raw")),
    crawl_delay_groups = identical(got$crawl_delays$group_id, delay_groups),
    other_lines = identical(got$other_lines$line,
                            other(!sitemap & !known, "line")) &&
      identical(bytes(got$other_lines$name),
                other(!sitemap & !known, "name_raw")) &&
      identical(bytes(got$other_lines$value),
                other(!sitemap & !known, "value_raw")),
    readers = identical(got$readers,
                        want$readers[c("reader", "view_status", "input_bytes",
                                       "note")])
  )
  names(same)[!same]
}
