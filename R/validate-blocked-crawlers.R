# What crawlers may do, as opposed to what is wrong with a file: two notes on a
# crawler that a file keeps out of the whole site.
# - search_crawlers_blocked (#278): Googlebot, Bingbot or YandexBot may crawl
#   no page.
# - ai_answers_blocked_training_open (#280): the crawler an AI company opens
#   pages with for its users may fetch none, and its training crawler may.
# Each crawler is judged by the rules that its own reader gives it, whatever
# names the file holds, and only crawlers with such a reader, or with recorded
# evidence of the group they obey (ai_reader_tokens()), are judged at all. In
# doubt there is no row: for a file with a NUL in a line, which readers end
# apart, and for one of over 500,000 bytes, which some refuse or read in part.

# --- A block of the whole site -----------------------------------------------

# Which `value`s of rules (strings, or a list of raw vectors) match every path.
# Each path starts with `/`, so `*/` and `*/*` do as well as `/`, `*`, `/*` and
# `*$`. `/$` does not, nor does `/*$*`, where the `$` is no anchor. Every check
# that asks this asks here. The keys of google_body_groups() don't answer it:
# `*/` and `/*$` keep keys of their own, and `/*$*` gets that of `/*$`.
whole_site_value <- function(value) {
  if (is.list(value)) {
    value <- vapply(value, function(bytes) {
      if (all(bytes %in% charToRaw("/*$"))) rawToChar(bytes) else ""
    }, "")
  }
  grepl("^(\\**/|\\**/?\\*+\\$?)$", value, useBytes = TRUE)
}

# Which `rules` (validation_groups()) are a Disallow of every path.
whole_site_disallow <- function(rules) {
  rules$type == "disallow" & whole_site_value(rules$value)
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
  block <- which(whole_site_disallow(rules))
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

# --- AI companies ------------------------------------------------------------

# The AI companies of which the evidence says for both kinds of crawler which
# group each obeys (ai_reader_tokens()): `vendor`, `training` and `fetcher`,
# its names in the registry (ai_vendor_tokens()), and `product`, what its users
# ask. The group of a fetcher is ai_fetcher_readers'. Google is not one of them:
# Google-Extended decides for its fetcher too. `also`: names no longer in use
# that the training crawler still obeys, says the company (the registry's
# note).
ai_answer_crawlers <- list(
  list(vendor = "OpenAI", training = "GPTBot", fetcher = "ChatGPT-User",
       product = "ChatGPT", also = character()),
  list(vendor = "Anthropic", training = "ClaudeBot", fetcher = "Claude-User",
       product = "Claude", also = c("anthropic-ai", "claude-web"))
)

# ai_answers_blocked_training_open: one finding for each company
# whose fetcher the file keeps out of the whole site while its training crawler
# may fetch pages, on the line that blocks. `claude_user`: whether Claude-User
# reads the file as Google does (run_group_rule_checks()). No finding where the
# fetcher's group is found by a name with other text (ai_names_unsure()): the
# user_agent_cut row says that its reading is unknown (#288). NULL for none.
ai_answers_blocked_diagnostics <- function(doc, claude_user = TRUE) {
  rows <- lapply(ai_answer_crawlers, function(company) {
    reads <- ai_fetcher_readers[
      ai_fetcher_readers$key == ascii_lower(company$fetcher), ]
    if (reads$reader == "claude" && !claude_user) {
      return(NULL)
    }
    agents <- doc$groups$agents
    named <- !agents$global & agents$key == reads$group
    if (ai_names_unsure(doc, if (any(named)) named else
      agents$global & reads$star)) {
      return(NULL)
    }
    rules <- google_crawler_rules(doc$groups, reads$group, reads$star)
    # Claude drops a final slash, so this also lets it open /robots.txt/.
    if (reads$reader == "claude" &&
        any(rules$type == "allow" &
              rules$value %in% list(charToRaw("/robots.txt$")))) {
      return(NULL)
    }
    block <- whole_site_rule(rules)
    if (is.null(block) || !ai_training_open(doc, company)) {
      return(NULL)
    }
    data.frame(line = block$line,
               message = ai_answers_blocked_message(doc$groups, company, block))
  })
  found <- do.call(rbind, rows)
  if (is.null(found)) {
    return(NULL)
  }
  # The same Disallow can apply to both companies.
  if (anyDuplicated(found$line) > 0L) {
    return(data.frame(line = found$line[1L],
                      message = paste(found$message, collapse = " ")))
  }
  found[order(found$line), , drop = FALSE]
}

# Whether one of the User-agent lines `at` (over the agents) holds more than the
# name that Google's parser takes from it: `Claude-User/1.0`, `* foo`. How an AI
# company's crawler reads such a line is unknown. The parser's line limit can
# hide the other text, so a line over it counts too.
ai_names_unsure <- function(doc, at) {
  agents <- doc$groups$agents[at, , drop = FALSE]
  any(agents$cut | (agents$global & agents$name != "*")) ||
    any(lengths(doc$raw_lines[agents$line]) > google_body_line_bytes)
}

# ClaudeBot has been seen to stop at a Crawl-delay between User-agent lines
# (design/ai-reader-validation-rules.md, R3). Don't rely on a group joined
# across one. Compare the number of delays before the selected name and
# before the last name of its group.
ai_training_split <- function(doc, own) {
  agents <- doc$groups$agents
  selected <- if (any(own)) own else agents$global
  action <- doc$parsed$action
  delay <- doc$parsed$line[grepl("^crawl-delay$", action, ignore.case = TRUE,
                                 useBytes = TRUE)]
  last <- agents$line[!duplicated(agents$group, fromLast = TRUE)]
  any(findInterval(agents$line[selected], delay) <
        findInterval(last[agents$group[selected]], delay))
}

# Whether the training crawler of `company` may fetch pages, and is surely given
# the rules that say so. A group of an older name that ClaudeBot may obey must
# not block it.
ai_training_open <- function(doc, company) {
  agents <- doc$groups$agents
  key <- ascii_lower(company$training)
  own <- agents$key == key
  if (ai_names_unsure(doc, own)) {
    return(FALSE)
  }
  if (company$training == "ClaudeBot" && ai_training_split(doc, own)) {
    return(FALSE)
  }
  for (other in company$also) {
    rules <- google_crawler_rules(doc$groups, other, star = FALSE)
    if (any(rules$type == "disallow" & lengths(rules$value) > 0L)) {
      return(FALSE)
    }
  }
  rules <- google_crawler_rules(doc$groups, key)
  ai_training_paths(doc, company$training, rules)
}

# Ask about the original bytes. If a path relies on a narrow Allow, ask again
# without those exceptions. Every nonempty Allow has at least seven bytes:
# the key, a separator and a value. An empty Allow still ends a run of agent
# names. Overwrite just the start to keep every line and file limit intact.
ai_training_paths <- function(doc, token, rules) {
  ask <- function(bytes) {
    partial_allow_read("google", list(bytes), rep(1L, 3L),
                       c("/", "/zqx", "/zqx/zqx"), rep(token, 3L))
  }
  read <- ask(doc$bytes)
  if (!isTRUE(all(read$allowed))) {
    return(FALSE)
  }
  allow <- rules$type == "allow" & lengths(rules$value) > 0L
  narrow <- rules$line[allow][!whole_site_value(rules$value[allow])]
  if (!any(read$line %in% narrow)) {
    return(TRUE)
  }
  bytes <- doc$bytes
  first <- doc$lines$first_byte[narrow]
  empty <- charToRaw("Allow:#")
  bytes[sequence(rep.int(length(empty), length(first)), from = first)] <- empty
  isTRUE(all(ask(bytes)$allowed))
}

# The text of that row: the crawler that `block` (whole_site_rule()) keeps out,
# the one that may come in, and by which rules each, or that no group names it,
# as in most of these files. With several groups it gives a line of each, as the
# first one alone can block that crawler (Cloudflare's text, #279). Then the
# file that does the reverse, as a description, since a rule to add could reach
# other crawlers of a group. A file with a line that can end a group for
# Bingbot gets bing_bare_note in place of that description.
ai_answers_blocked_message <- function(groups, company, block) {
  agents <- groups$agents
  openai <- company$vendor == "OpenAI"
  by <- if (openai) "OAI-SearchBot" else company$fetcher
  own <- which(!agents$global & agents$key == ascii_lower(company$training))
  own <- agents$line[own[!duplicated(agents$group[own])]]
  follows <- if (length(own) > 0L) {
    shown <- as.character(own[seq_len(min(5L, length(own)))])
    sprintf("%s, which collects pages for training, has its own %s %s).",
            company$training,
            if (length(own) > 1L) "groups (lines" else "group (line",
            joined_and(shown, length(own) - length(shown)))
  } else {
    paste0("No group in this file names ", company$training,
           ", which collects pages for training, so it ",
           if (any(agents$global)) {
             sprintf("follows `User-agent: *` (line %d).",
                     agents$line[agents$global][[1L]])
           } else {
             "may crawl everything."
           })
  }
  paste(c(
    sprintf(paste("%s cannot open pages on this site to answer questions,",
                  "but %s can still collect them to train its models.",
                  "%s on line %d blocks %s."), company$product, company$vendor,
            block$shown, block$line, company$fetcher),
    if (openai) {
      paste("In tests, ChatGPT-User followed only the rules for",
            "`OAI-SearchBot`. OpenAI says the site can still appear as a",
            "link in ChatGPT search, but not as a source for answers.")
    },
    follows,
    "If you want it this way, nothing needs to change.",
    if (isTRUE(groups$bing_bare)) bing_bare_note else sprintf(
      paste("For the reverse, `%s` would have its own group with",
            "`Disallow: /` as the only rule, and `%s` one that allows",
            "the pages you want it to open."), company$training, by
    )
  ), collapse = " ")
}
