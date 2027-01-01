# What crawlers may do, as opposed to what is wrong with a file: a note on the
# search crawlers that a file keeps out of the whole site
# (search_crawlers_blocked, #278).
# Each crawler is judged by the rules that its own reader gives it, whatever
# names the file holds, and only a crawler with such a reader is judged. In
# doubt there is no row: for a file with a NUL in a line, which readers end
# apart, and for one of over 500,000 bytes, which some refuse or read in part.

# --- A block of the whole site -----------------------------------------------

# Which values of rules (raw vectors) match every path. Each path starts with
# `/`, so `*/` and `*/*` do as well as `/`, `*`, `/*` and `*$`.
whole_site_value <- function(value) {
  text <- vapply(value, function(bytes) {
    if (all(bytes %in% charToRaw("/*$"))) rawToChar(bytes) else ""
  }, "")
  grepl("^(\\**/|\\**/?\\*+\\$?)$", text)
}

# Which of one crawler's `rules` (a list of `line`, `type` and `value`, raw
# vectors) keeps it out of every page: the index of its first Disallow of every
# path, or NA where it may fetch some page or where that is not sure. An Allow
# of `/robots.txt$` opens only that file. Without the anchor it opens paths
# like `/robots.txt-guide` too. A rule starting with neither `/` nor `*`
# matches nothing. Any other Allow may open one, or tie with the Disallow.
# Google's and Bing's matchers take the longest rule, so there `Allow: /` loses
# to `Disallow: /*`. With `yandex`, the rules of Yandex's, it does not, and an
# empty Disallow opens the site.
whole_site_block <- function(rules, yandex = FALSE) {
  disallow <- rules$type == "disallow"
  if (yandex && any(disallow & lengths(rules$value) == 0L)) {
    return(NA_integer_)
  }
  block <- which(disallow & whole_site_value(rules$value))
  read <- vapply(rules$value, function(bytes) {
    length(bytes) > 0L && bytes[[1L]] %in% charToRaw("/*")
  }, NA)
  own <- rules$value %in% list(charToRaw("/robots.txt$"))
  allow <- which(rules$type == "allow" & read & !own)
  if (length(allow) > 0L) {
    if (yandex || any(lengths(rules$value[allow]) > 1L)) {
      return(NA_integer_)
    }
    block <- block[lengths(rules$value[block]) > 1L]
  }
  block[1L]
}

# The rules that Google's parser (`groups`, validation_groups()) gives a
# crawler: those of the groups that name `key` or, with `star`, where none
# does, those of the `*` groups.
google_crawler_rules <- function(groups, key, star = TRUE) {
  agents <- groups$agents
  held <- agents$group[!agents$global & agents$key == key]
  if (length(held) == 0L && star) {
    held <- agents$group[agents$global]
  }
  rules <- groups$rules[groups$rules$group %in% held, , drop = FALSE]
  list(line = rules$line, type = rules$type,
       value = lapply(rules$value, charToRaw))
}

# The same for `token` of Bing's or Yandex's own parser, from its view `reader`
# (engine_views()); NULL for a body that it refuses.
native_crawler_rules <- function(views, reader, token) {
  native <- views(reader)$native
  if (is.null(native$groups)) {
    return(NULL)
  }
  lines <- native$selected[[match(token, native_tokens(reader))]]
  held <- native$groups$group_id[native$groups$line %in% lines]
  at <- native$rules$group_id %in% held
  list(line = native$rules$line[at], type = native$rules$type[at],
       value = native$rules$value_raw[at])
}

# The `line` of the rule of `rules` that keeps a crawler out of the whole site
# (whole_site_block()) and the rule `shown` as a message writes it; NULL for
# none.
whole_site_rule <- function(rules, yandex = FALSE) {
  at <- if (!is.null(rules)) whole_site_block(rules, yandex)
  if (is.null(at) || is.na(at)) {
    return(NULL)
  }
  value <- query_parameter_cap(rawToChar(rules$value[[at]]), 40L)
  list(line = rules$line[[at]], shown = paste0("`Disallow: ", value, "`"))
}

# --- Search crawlers ---------------------------------------------------------

# search_crawlers_blocked: one info row for the file, on the first line that
# keeps one of the three search crawlers out of the whole site. `doc`:
# validation_document(). NULL for none.
search_blocked_diagnostics <- function(doc) {
  found <- list(
    Googlebot = whole_site_rule(google_crawler_rules(doc$groups, "googlebot")),
    Bingbot = whole_site_rule(
      native_crawler_rules(doc$views, "bingbot", "bingbot")
    ),
    YandexBot = whole_site_rule(
      native_crawler_rules(doc$views, "yandex", "YandexBot"),
      yandex = TRUE
    )
  )
  found <- found[lengths(found) > 0L]
  if (length(found) == 0L) {
    return(NULL)
  }
  line <- vapply(found, `[[`, 0L, "line")
  data.frame(line = min(line),
             message = search_blocked_message(line, vapply(found, `[[`, "",
                                                           "shown")))
}

# The text of that row for the crawlers that `line` is named by: each one's
# blocking line, and that rule as `shown`. What a search engine does with a
# page it may not crawl is said only of those whose documentation says it:
# Google (Introduction to robots.txt) and Yandex (Webmaster help, robots.txt),
# both read 2027-01-01.
search_blocked_message <- function(line, shown) {
  who <- names(line)
  engine <- c(Googlebot = "Google", Bingbot = "Bing", YandexBot = "Yandex")[who]
  first <- which(!duplicated(line))
  first <- first[order(line[first])]
  blocks <- if (length(first) == 1L) {
    sprintf("%s on line %d blocks every page for %s", shown[[1L]], line[[1L]],
            if (length(who) == 1L) "it" else "them")
  } else {
    paste("Every page is blocked", joined_and(vapply(first, function(k) {
      sprintf("for %s by %s on line %d", joined_and(who[line == line[[k]]], 0L),
              shown[[k]], line[[k]])
    }, ""), 0L))
  }
  paste(c(
    sprintf("%s cannot crawl any page on this site. %s.", joined_and(who, 0L),
            blocks),
    sprintf(paste("This can make sense for a test site, but it can cost you",
                  "visitors from %s."), joined_or(engine)),
    if (all(c("Google", "Yandex") %in% engine)) {
      paste("Google and Yandex can still list a blocked URL in search results,",
            "Google without a description.")
    } else if ("Google" %in% engine) {
      paste("Google can still list a blocked URL in search results, without a",
            "description.")
    } else if ("Yandex" %in% engine) {
      "Yandex can still list a blocked URL in search results."
    }
  ), collapse = " ")
}
