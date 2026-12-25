# What Yandex's matcher gives the crawlers of Yandex's that a file names.
#
# Google's matcher gives a crawler the groups that name its token. The
# package's Yandex matcher gives YandexBot, Yandex and YandexAdditionalBot the
# groups of other names too, or of one name before another: `YandexBot/3.0`
# and `YandexB` select YandexBot, and `YandexAdditional` and
# `YandexAdditionalBot` both select YandexAdditionalBot. It also ends a group at
# a blank line, where Google's reads on. A row that says what such a crawler
# obeys, read from the groups that name its token, is then false of the matcher
# that speaks for it (#102, #107).

# The crawlers of Yandex's that `groups` name, as the matcher reads `bytes`: a
# data frame of `key`, the token as Google reads it; `token`, the crawler the
# matcher is asked as; `reads`, a number that keys share when it gives them the
# same groups; and `apart`, whether, of the rules both read, those of that key's
# groups are not all, and only, those the matcher gives the crawler (#107,
# #111). A rule above the first User-agent line that the matcher reads counts as
# one it gives nobody. Past a cost of `most`, a User-agent or rule line read for
# a crawler costing one, the rest are not asked: `reads` is 0, and `apart` TRUE.
yandex_named_crawlers <- function(bytes, groups, most = 4e6) {
  every <- groups$agents
  rules <- groups$rules
  key <- unique(every$key[!every$global & startsWith(every$key, "yandex")])
  if (length(key) == 0L) {
    return(data.frame(key = character(), token = character(),
                      reads = integer(), apart = logical()))
  }
  token <- yandex_asked_as(key)
  asked <- unique(token)
  asked <- asked[seq_along(asked) <=
                   max(1, most / (nrow(every) + nrow(rules)))]
  read <- yandex_parse_inventory(list(bytes), asked)[[1L]]
  given <- yandex_given_lines(read)
  both <- c(intersect(rules$line, read$rules$line),
            rules$line[rules$line < min(read$groups$line, Inf)])
  at <- match(token, asked)
  apart <- vapply(seq_along(key), function(k) {
    if (is.na(at[[k]])) {
      return(TRUE)
    }
    own <- rules$line[rules$group %in% every$group[every$key == key[[k]]]]
    !setequal(intersect(own, both), intersect(given[[at[[k]]]], both))
  }, NA)
  reads <- match(read$selected, unique(read$selected))[at]
  data.frame(key = key, token = token,
             reads = ifelse(is.na(reads), 0L, reads), apart = apart)
}

# The crawler Yandex's matcher is asked as for each `key`, a name as Google
# reads it: the one of its own crawlers that the name selects, or else the name
# itself, which the matcher then reads as that of any other crawler.
yandex_asked_as <- function(key) {
  profiles <- yandex_supported_profiles_v1()
  own <- profiles$accepted_token[!duplicated(profiles$profile_id)]
  selects <- yandex_names_selecting(lapply(key, charToRaw), own)
  for (k in seq_along(own)) {
    key[selects[, k]] <- own[[k]]
  }
  key
}

# Whether each raw User-agent value, alone in a file, makes Yandex's matcher
# select its group for each of `tokens`: a logical matrix, a row per value.
# `*` names no crawler.
yandex_names_selecting <- function(values, tokens) {
  read <- yandex_parse_inventory(lapply(values, function(value) {
    c(charToRaw("User-agent: "), value)
  }), tokens)
  out <- vapply(read, function(x) lengths(x$selected),
                integer(length(tokens))) > 0L
  star <- vapply(values, identical, NA, charToRaw("*"))
  t(out) & !star
}

# What a finding says of a URL, for yandex_findings_hold(): that `path` comes
# out allowed (`allowed`) or not, by line `line` where that is not NA.
# `finding` gives the finding each one belongs to. With `added`, a rule line,
# it is said of the file with that line put after line `after`; with `without`,
# a list of line numbers for each, of the file without the rules on those
# lines, but for the one on `line`. With `keys`, a list of crawler keys for
# each, it is said of those crawlers of the group only; NULL is all of them.
yandex_claims <- function(path, allowed, line = NA_integer_,
                          finding = seq_along(path), added = "", after = 0L,
                          without = list(integer()), keys = list(NULL)) {
  n <- length(path)
  data.frame(finding = finding, path = path, allowed = rep_len(allowed, n),
             line = rep_len(line, n), added = rep_len(added, n),
             after = rep_len(after, n), without = I(rep_len(without, n)),
             keys = I(rep_len(keys, n)), stringsAsFactors = FALSE)
}

# Whether each of `claims` is said of a changed file.
yandex_claims_change <- function(claims) {
  nzchar(claims$added) | lengths(claims$without) > 0L
}

# Whether each finding of a check that reads its paths as Google's matcher
# does also holds for the crawlers of Yandex's that its group names
# (`crawlers`, yandex_named_crawlers()), on Yandex's matcher: `group` is the
# findings' groups, `claims` what they say (yandex_claims()), and `given`, a
# data frame of `finding` and `line`, the rules they say those crawlers have.
# With `not`, the finding says that such a crawler does not get that result.
# TRUE for a group that names none, and in a file with no such group nothing is
# read, not even `claims`. From the first finding past a cost of `most`
# (yandex_claim_costs()) on, NA: the check ends there (yandex_checked()).
yandex_findings_hold <- function(doc, crawlers, group, claims, given = NULL,
                                 not = logical(length(group)), most = 2e7) {
  readers <- yandex_group_readers(doc$groups$agents, crawlers, group)
  own <- match(group, names(readers))
  times <- unname(lengths(readers))[own]
  times[is.na(times)] <- 0L
  if (all(times == 0L)) {
    return(rep(TRUE, length(group)))
  }
  each <- numeric(length(group))
  sums <- rowsum(yandex_claim_costs(doc, claims), claims$finding)
  each[as.integer(rownames(sums))] <- sums[, 1L]
  unread <- vapply(readers, function(x) "0" %in% names(x), NA)[own]
  past <- cumsum(times > 0L & (unread | cumsum(each * times) > most)) > 0L
  asked <- which(times > 0L & !past)
  # A row per finding and set of groups the matcher gives its crawlers.
  pair <- data.frame(finding = rep(asked, times[asked]))
  own <- readers[own[asked]]
  pair$reads <- as.integer(unlist(lapply(own, names)))
  pair$keys <- unlist(own, recursive = FALSE, use.names = FALSE)
  pair$token <- crawlers$token[match(pair$reads, crawlers$reads)]
  wrong <- yandex_pairs_wrong(doc, pair, claims) |
    yandex_pairs_lack(doc$bytes, pair, given)
  holds <- !seq_along(group) %in% pair$finding[wrong != not[pair$finding]]
  holds[past] <- NA
  holds
}

# How many of its leading candidates a check has read, `checked` of them, when
# yandex_findings_hold() gives `held` for its findings, the candidates `hit`:
# none from the first finding not asked about on, as a row past it would
# contradict the check's stop row (slash_stop()).
yandex_checked <- function(checked, hit, held) {
  min(checked, hit[is.na(held)] - 1L)
}

# The crawlers of Yandex's that each group in `group` names: by group, their
# keys in a list by `reads` of `crawlers` (yandex_named_crawlers()). No element
# for a group that names none.
yandex_group_readers <- function(agents, crawlers, group) {
  own <- agents$key %in% crawlers$key & agents$group %in% group
  named <- unique(agents[own, c("group", "key")])
  reads <- crawlers$reads[match(named$key, crawlers$key)]
  lapply(split(seq_along(reads), named$group), function(at) {
    split(named$key[at], reads[at])
  })
}

# Whether Yandex's matcher contradicts one of the `claims` of each `pair`
# (yandex_findings_hold()): those of its finding that are said of one of its
# crawlers.
yandex_pairs_wrong <- function(doc, pair, claims) {
  finding <- unique(pair$finding)
  by <- split(seq_len(nrow(claims)), factor(claims$finding, finding))
  own <- by[match(pair$finding, finding)]
  at <- rep(seq_len(nrow(pair)), lengths(own))
  own <- unlist(own, use.names = FALSE)
  said <- as.logical(Map(function(some, keys) {
    is.null(some) || any(some %in% keys)
  }, claims$keys[own], pair$keys[at]))
  at <- at[said]
  asked <- claims[own[said], , drop = FALSE]
  seq_len(nrow(pair)) %in% at[!yandex_claims_hold(doc, pair$token[at], asked)]
}

# Whether Yandex's matcher does not give the crawler of each `pair` one of the
# rules that its finding says it has (`given`; yandex_findings_hold()).
yandex_pairs_lack <- function(bytes, pair, given) {
  lack <- logical(nrow(pair))
  if (is.null(given)) {
    return(lack)
  }
  tokens <- unique(pair$token)
  read <- yandex_rule_lines(bytes, tokens)
  for (k in seq_along(tokens)) {
    own <- pair$token == tokens[[k]]
    without <- given$finding[!given$line %in% read[[k]]]
    lack[own] <- pair$finding[own] %in% without
  }
  lack
}

# What asking Yandex's matcher each of `claims` costs, in lines read, each some
# 20 ns. It reads a changed file whole: ten times as much for each User-agent
# and rule line, and any other line and long lines count too.
yandex_claim_costs <- function(doc, claims) {
  lines <- nrow(doc$groups$agents) + nrow(doc$groups$rules)
  file <- 10 * lines + length(doc$raw_lines) + length(doc$bytes) / 20
  matcher_url_cost(doc, claims$path) +
    ifelse(yandex_claims_change(claims), file, 0)
}

# What asking a matcher about each URL `path` costs, in lines read: the file's
# User-agent and rule lines; eight more for each run of `*` in a rule; one for
# each 25 pairs of a byte of the path and one of a rule with a `*`, whose parts
# are looked for along the path; and one for each two bytes of the longest rule,
# as the answer holds a copy of the rule that decides.
matcher_url_cost <- function(doc, path) {
  rules <- doc$raw_lines[doc$groups$rules$line]
  size <- lengths(rules)
  star <- as.raw(unlist(rules)) == charToRaw("*")
  runs <- sum(star & !c(FALSE, star[-length(star)]))
  # The value alone: some ten bytes of the line are the directive's.
  sought <- pmax(1, size - 10)[unique(rep(seq_along(rules), size)[star])]
  nrow(doc$groups$agents) + length(rules) + max(0L, size) / 2 + 8 * runs +
    sum(sought) * nchar(path, "bytes") / 25
}

# Whether Yandex's matcher answers each of `claims` (yandex_claims()) for the
# crawler `token`, one for each or for all. A changed file is a copy of the
# whole one, so they are asked in batches (in_batches()).
yandex_claims_hold <- function(doc, token, claims, most = 32e6) {
  if (nrow(claims) == 0L) {
    return(logical())
  }
  token <- rep_len(token, nrow(claims))
  size <- yandex_claims_change(claims) * length(doc$bytes)
  in_batches(size, function(at) {
    yandex_batch_holds(doc, token[at], claims[at, , drop = FALSE])
  }, most)
}

# What `ask` gives the positions of `size`, as one vector: some at a time, so
# that the files one call holds, `size` bytes for each position, come to no more
# than `most` bytes and one file.
in_batches <- function(size, ask, most = 32e6) {
  batch <- cumsum(as.numeric(size)) %/% most
  unlist(lapply(split(seq_along(size), batch), ask), use.names = FALSE)
}

# yandex_claims_hold() for a few claims, `token` one for each.
yandex_batch_holds <- function(doc, token, claims) {
  bodies <- rep(list(doc$bytes), nrow(claims))
  change <- yandex_claims_change(claims)
  bodies[change] <- yandex_changed_bodies(doc$raw_lines,
                                          claims[change, , drop = FALSE])
  found <- match_yandex_v1(bodies, paste0("https://example.com", claims$path),
                           token)
  # A line put in moves the ones below it down by one.
  line <- claims$line + (nzchar(claims$added) & claims$line > claims$after)
  by_line <- found$matched_line == line
  !is.na(found$url_decision) &
    (found$url_decision == "allow") == claims$allowed &
    (is.na(line) | (!is.na(by_line) & by_line))
}

# The file of `raw_lines` as each of `claims` changes it (yandex_claims()), as
# a list; each line ends in a line feed. A rule left out becomes one that
# matches no path asked about, so the groups stay as they are.
yandex_changed_bodies <- function(raw_lines, claims) {
  file <- lapply(raw_lines, c, as.raw(0x0a))
  unmatched <- charToRaw("Disallow: /%00\n")
  Map(function(added, after, without, line) {
    file[setdiff(without, line)] <- list(unmatched)
    if (nzchar(added)) {
      file <- append(file, list(charToRaw(paste0(added, "\n"))), after)
    }
    unlist(file)
  }, claims$added, claims$after, claims$without, claims$line,
     USE.NAMES = FALSE)
}

# The lines of the rules Yandex's matcher gives each crawler of `tokens`, as a
# list in their order.
yandex_rule_lines <- function(bytes, tokens) {
  yandex_given_lines(yandex_parse_inventory(list(bytes), tokens)[[1L]])
}

# yandex_rule_lines() from the matcher's inventory `read` for its crawlers.
yandex_given_lines <- function(read) {
  lapply(read$selected, function(own) {
    held <- read$groups$group_id[read$groups$line %in% own]
    read$rules$line[read$rules$group_id %in% held]
  })
}

# In place of yandex_findings_hold() for a check that is given no file to ask
# about.
yandex_not_asked <- function(group, ...) rep(TRUE, length(group))

# The matcher that speaks for each crawler `key`: "bing" for Bing's two,
# "yandex" for a name that starts as Yandex's own do, else "google".
crawler_reader <- function(key) {
  reader <- ifelse(startsWith(key, "yandex"), "yandex", "google")
  reader[key %in% names(bing_crawler_labels)] <- "bing"
  reader
}

# The paths that `reader`'s matcher ("bing" or "yandex", crawler_reader()) lets
# a crawler reopen. For each crawler `key`, its candidate `paths` (a list of
# character vectors) and the line `star` of the `*` Disallow they are said to
# reopen, a data frame of `at`, which of them it is; `path`; `star`, the line of
# that `*` Disallow as the matcher reads it (reader_star_lines()); and `line`,
# the Allow that lets that crawler in. No row for a path the matcher blocks for
# it, or does not block by that Disallow for a crawler no group names
# (reader_star_blocks()). A question it gives no answer to, as Bing's does in a
# file it refuses, takes no row away: `line` is NA where that is the first one.
# Crawlers of `crawlers` (yandex_named_crawlers()) that read the same groups are
# asked about once. Past a cost of `most` (matcher_url_cost()) the rest are not
# asked: the attribute "asked" is how many leading candidates were, with all
# their paths, and there are rows for those only.
reader_reopens <- function(doc, crawlers, reader, key, paths, star,
                           most = 2e7) {
  size <- as.numeric(lengths(paths))
  # Many crawlers can share one long vector, so not all are laid out.
  asked <- sum(cumsum(size) <= if (is.finite(most)) 1e6 else Inf)
  each <- seq_len(asked)
  found <- data.frame(at = rep(each, size[each]),
                      path = as.character(unlist(paths[each])),
                      stringsAsFactors = FALSE)
  own <- reader_own_answers(doc, crawlers, reader, key[found$at], found$path,
                            most)
  asked <- min(asked, c(found$at, Inf)[[nrow(own) + 1L]] - 1)
  found <- cbind(found[seq_len(nrow(own)), , drop = FALSE], own)
  found <- found[found$at <= asked & (is.na(found$allowed) | found$by_allow), ,
                 drop = FALSE]
  read <- reader_star_rules(doc, reader)
  found$star <- reader_star_lines(doc, read, star)[found$at]
  blocks <- reader_star_blocks(doc, reader, read, found$path, found$star, most)
  asked <- min(asked, c(found$at, Inf)[[length(blocks) + 1L]] - 1)
  found <- found[seq_along(blocks), , drop = FALSE]
  found <- found[found$at <= asked & (is.na(blocks) | blocks),
                 c("at", "path", "star", "line"), drop = FALSE]
  attr(found, "asked") <- asked
  found
}

# What `ask` gives each question, a row of a data frame for each, in their
# order. `ask` takes the positions of the questions to put; those with one `id`
# are the same and are put once. The questions past a `cost`, one for each, of
# `most` in all are not put, and get no row.
asked_once <- function(id, cost, most, ask) {
  new <- !duplicated(id)
  within <- which(cumsum(ifelse(new, cost, 0)) <= most)
  put <- within[new[within]]
  at <- match(id[within], id[put])
  data.frame(lapply(ask(put), `[`, at))
}

# A number for each pair of `a` and `b`, the same for the same pair.
pair_number <- function(a, b) {
  match(a, unique(a)) * 1e9 + match(b, unique(b))
}

# What `reader`'s matcher answers each crawler `key` about `path`: a data frame
# of `allowed`, NA where it gives no answer, `by_allow`, whether by an Allow,
# and `line`, the rule's. The rest as in reader_reopens().
reader_own_answers <- function(doc, crawlers, reader, key, path, most) {
  who <- unique(key)
  token <- if (reader == "yandex") yandex_asked_as(who) else who
  reads <- crawlers$reads[match(who, crawlers$key)]
  reads <- ifelse(is.na(reads) | reads == 0L, who, reads)
  own <- match(key, who)
  asked_once(
    pair_number(reads[own], path),
    matcher_url_cost(doc, path), most,
    function(at) {
      ask <- list(bing = match_bing_v1, yandex = match_yandex_v1)[[reader]]
      answer <- ask(rep(list(doc$bytes), length(at)),
                    paste0("https://example.com", path[at]), token[own[at]])
      data.frame(allowed = answer$url_decision == "allow",
                 by_allow = !is.na(answer$matched_rule_type) &
                   answer$matched_rule_type == "allow",
                 line = answer$matched_line)
    }
  )
}

# The line of the `*` Disallow on each line `star` as a matcher reads it
# (`read`, reader_star_rules()): that line, or, where the matcher does not read
# it as a `*` Disallow, the first other one of the same value that it does, or
# NA. A file it refuses changes nothing.
reader_star_lines <- function(doc, read, star) {
  if (is.null(read)) {
    return(star)
  }
  rules <- doc$groups$rules
  held <- rules[rules$line %in% read$line, , drop = FALSE]
  other <- held$line[match(rules$key[match(star, rules$line)], held$key)]
  own <- star %in% read$line
  other[own] <- star[own]
  other
}

# Whether `reader`'s matcher blocks each `path`, for a crawler that no group
# names, by the Disallow on line `star` of a `*` group (`read`,
# reader_star_rules()): the `*` Allows do not outweigh it. Another `*` Disallow
# can only make the match longer. FALSE where `star` is NA, and NA where the
# matcher refuses the file. Past a cost of `most`, in lines read
# (yandex_claim_costs()), the rest are not asked, and the result ends there.
reader_star_blocks <- function(doc, reader, read, path, star, most) {
  if (is.null(read)) {
    return(rep(NA, length(path)))
  }
  rule <- match(star, read$line)
  cost <- matcher_url_cost(doc, path)
  cost <- cost + ifelse(duplicated(rule), 0, 10 * read$allows +
                          length(read$text) / 20)
  cost[is.na(rule)] <- 0
  ask <- list(bing = match_bing_v1, yandex = match_yandex_v1)[[reader]]
  token <- list(bing = "bingbot", yandex = "YandexBot")[[reader]]
  asked_once(pair_number(rule, path), cost, most, function(at) {
    blocks <- !is.na(rule[at])
    at <- at[blocks]
    size <- ifelse(duplicated(rule[at]), 0, length(read$text))
    blocks[blocks] <- in_batches(size, function(some) {
      own <- rule[at[some]]
      used <- unique(own)
      bodies <- lapply(read$value[used], function(value) {
        c(read$text, charToRaw("Disallow: "), value, as.raw(0x0a))
      })
      ask(bodies[match(own, used)],
          paste0("https://example.com", path[at[some]]),
          token)$url_decision == "disallow"
    })
    data.frame(blocks = blocks)
  })$blocks
}

# The rules `reader` reads in the `*` groups: the `line` and `value` (raw) of
# each Disallow, how many `allows` there are, and `text`, a file of one `*`
# group with just those. NULL for a file it refuses.
reader_star_rules <- function(doc, reader) {
  parse <- list(bing = bing_parse_inventory,
                yandex = yandex_parse_inventory)[[reader]]
  read <- parse(list(doc$bytes))[[1L]]
  if (is.null(read$groups)) {
    return(NULL)
  }
  star <- vapply(read$groups$group_agents, function(values) {
    any(vapply(values, identical, NA, charToRaw("*")))
  }, NA)
  own <- read$rules$group_id %in% read$groups$group_id[star]
  allow <- own & read$rules$type == "allow"
  block <- own & read$rules$type == "disallow"
  list(
    line = read$rules$line[block], value = read$rules$value_raw[block],
    allows = sum(allow),
    text = c(charToRaw("User-agent: *\n"),
             unlist(lapply(read$rules$value_raw[allow], function(value) {
               c(charToRaw("Allow: "), value, as.raw(0x0a))
             })))
  )
}
