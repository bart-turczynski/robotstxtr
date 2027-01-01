# Does a crawler get a Disallow of every path, and can another rule lift
# it? Use the groups selected by the reader, including rules on lines only
# that reader sees. Work by group, so even a long list of User-agent lines
# above a long list of rules costs no more than the two lists together.
#
# For each of keys: block is a definite block, covers counts the Disallow
# even beside an exception, empty is an empty Disallow, longer is another
# Disallow that can still block on Yandex, and any says it gets rules at all.
crawler_blocks <- function(groups, views, reader, keys) {
  if (reader == "google") {
    followed <- list(of = keys, key = own_agent_keys(groups$agents),
                     group = groups$agents$group)
    rules <- groups$rules
    group <- rules$group
    value <- rules$value
    empty <- rules$empty
  } else {
    view <- views(reader)
    if (reader == "yandex" && any(startsWith(keys, "yandex"))) {
      at <- startsWith(keys, "yandex")
      names <- unique(keys[at])
      keys[at] <- ascii_lower(yandex_asked_as(names))[match(keys[at], names)]
    }
    # The reader selects its own crawlers. Other names must match the
    # whole value, even where Google takes only its first word. A crawler
    # with no such name follows the wildcard groups.
    followed <- list(of = ifelse(keys %in% view$known, keys, "*"),
                     key = view$crawlers$key, group = view$crawlers$group)
    rules <- view$native$rules
    group <- rules$group_id
    value <- rules$value_raw
    empty <- lengths(value) == 0L
  }
  gets <- function(flag) {
    followed$of %in% followed$key[followed$group %in% group[flag]]
  }
  disallow <- rules$type == "disallow"
  whole <- whole_site_disallow(list(type = rules$type, value = value))
  covers <- gets(whole)
  blank <- gets(disallow & empty)
  allow <- !disallow & !empty
  every <- allow
  every[allow] <- whole_site_value(value[allow])
  list(block = covers & !gets(allow) & !(reader == "yandex" & blank),
       covers = covers & !gets(every), empty = blank,
       longer = gets(disallow & !empty & !whole),
       any = gets(rep(TRUE, length(group))))
}

# A joined row can speak of Google alone or of several readers. For a
# crawler with its own reader, check that reading even in the former case.
# Leave out the phrase for fetchers that can obey another name.
joined_blocks <- function(groups, views) {
  agents <- groups$agents
  keys <- own_agent_keys(agents)
  google <- crawler_blocks(groups, views, "google", keys)$block
  yandex <- crawler_blocks(groups, views, "yandex", keys)
  bing <- crawler_blocks(groups, views, "bing", keys)$block
  for (reader in names(bing_crawler_labels)) {
    at <- keys == reader
    if (any(at)) {
      bing[at] <- crawler_blocks(groups, views, reader, reader)$block
    }
  }
  if (any(agents$global) && !any(keys == "bingbot")) {
    bing[agents$global] <- bing[agents$global] &
      crawler_blocks(groups, views, "bingbot", "bingbot")$block
  }
  own <- google & !keys %in% ai_fetcher_readers$key &
    (!startsWith(keys, "yandex") | yandex$block) &
    (!keys %in% names(bing_crawler_labels) | bing)
  # Check the whole group, including names a long row leaves out.
  holds <- function(ok) !seq_len(max(agents$group)) %in% agents$group[!ok]
  list(google = holds(own), bing = holds(bing), yandex = holds(yandex$block),
       yandex_rules = yandex$any)
}

# A full block only where every reader named in the sentence agrees.
joined_block_text <- function(known, group, bing = FALSE, yandex = FALSE) {
  blocks <- known$blocks
  if (blocks$google[[group]] && (!bing || blocks$bing[[group]]) &&
      (!yandex || blocks$yandex[[group]])) {
    known$group_rules$block[[group]]
  } else {
    ""
  }
}
