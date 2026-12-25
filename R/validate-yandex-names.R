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
# #111). Past a cost of `most`, a User-agent or rule line read for a crawler
# costing one, the rest are not asked: `reads` is 0, and `apart` TRUE.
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
  both <- intersect(rules$line, read$rules$line)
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
  if (is.infinite(most) && any(crawlers$reads == 0L)) {
    crawlers <- yandex_named_crawlers(doc$bytes, doc$groups, most)
  }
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
# User-agent and rule lines; for each run of `*` in a rule, ten more, and one
# for each seven bytes of the path, which it is tried along; and one for each
# two bytes of the longest rule, as the answer holds a copy of the rule that
# decides.
matcher_url_cost <- function(doc, path) {
  rules <- doc$raw_lines[doc$groups$rules$line]
  star <- as.raw(unlist(rules)) == charToRaw("*")
  runs <- sum(star & !c(FALSE, star[-length(star)]))
  nrow(doc$groups$agents) + length(rules) + max(0L, lengths(rules)) / 2 +
    runs * (10 + nchar(path, "bytes") / 7)
}

# Whether Yandex's matcher answers each of `claims` (yandex_claims()) for the
# crawler `token`, one for each or for all.
yandex_claims_hold <- function(doc, token, claims) {
  if (nrow(claims) == 0L) {
    return(logical())
  }
  bodies <- rep(list(doc$bytes), nrow(claims))
  change <- yandex_claims_change(claims)
  bodies[change] <- yandex_changed_bodies(doc$raw_lines,
                                          claims[change, , drop = FALSE])
  found <- match_yandex_v1(bodies, paste0("https://example.com", claims$path),
                           rep_len(token, nrow(claims)))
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
  ifelse(key %in% names(bing_crawler_labels), "bing",
         ifelse(startsWith(key, "yandex"), "yandex", "google"))
}

# The paths that `reader`'s matcher ("bing" or "yandex", crawler_reader()) lets
# a crawler reopen. For each crawler `key`, its candidate `paths` (a list of
# character vectors) and the line `star` of the `*` Disallow they are said to
# reopen, a data frame of `at`, which of them it is, `path`, and `line`, the
# Allow that lets that crawler in; no row for a path the matcher blocks for it,
# or does not block by that Disallow for a crawler no group names
# (reader_star_blocks()). A question it gives no answer to, as Bing's does in a
# file it refuses, takes no row away: `line` is NA where that is the first one.
# Past a cost of `most` (matcher_url_cost()) the rest are not asked, and get no
# row.
reader_reopens <- function(doc, reader, key, paths, star, most = 2e7) {
  found <- reader_questions(paths, most / matcher_url_cost(doc, "/"))
  found <- found[cumsum(matcher_url_cost(doc, found$path)) <= most, ,
                 drop = FALSE]
  found$line <- rep(NA_integer_, nrow(found))
  if (nrow(found) == 0L) {
    return(found)
  }
  if (reader == "yandex") {
    key <- yandex_asked_as(unique(key))[match(key, unique(key))]
  }
  ask <- list(bing = match_bing_v1, yandex = match_yandex_v1)[[reader]]
  own <- ask(rep(list(doc$bytes), nrow(found)),
             paste0("https://example.com", found$path), key[found$at])
  found$line <- own$matched_line
  found <- found[is.na(own$url_decision) |
                   own$matched_rule_type %in% "allow", , drop = FALSE]
  blocks <- reader_star_blocks(doc, reader, found$path, star[found$at], most)
  found[is.na(blocks) | blocks, , drop = FALSE]
}

# The first `most` of `paths`, a list of character vectors, as a data frame of
# `at`, the vector each is from, and `path`. The rest are never laid out: many
# crawlers can share one long vector.
reader_questions <- function(paths, most) {
  size <- as.numeric(lengths(paths))
  before <- cumsum(size) - size
  most <- floor(most)
  some <- which(size > 0 & before < most)
  take <- pmin(size[some], most - before[some])
  data.frame(at = rep(some, take),
             path = as.character(unlist(Map(utils::head, paths[some], take))),
             stringsAsFactors = FALSE)
}

# Whether `reader`'s matcher blocks each `path`, for a crawler that no group
# names, by the Disallow on line `star` of a `*` group: it reads that line as
# one, and the `*` Allows do not outweigh it. Another `*` Disallow can only
# make the match longer. NA where it gives no answer, as in a file it refuses.
# Past a cost of `most`, in lines read (yandex_claim_costs()), the rest are not
# asked, and FALSE.
reader_star_blocks <- function(doc, reader, path, star, most) {
  rules <- reader_star_rules(doc, reader)
  if (is.null(rules)) {
    return(rep(NA, length(path)))
  }
  rule <- match(star, rules$line)
  cost <- matcher_url_cost(doc, path)
  cost <- cost + ifelse(duplicated(rule), 0, 10 * rules$allows +
                          length(rules$text) / 20)
  cost[is.na(rule)] <- 0
  asked <- which(!is.na(rule) & cumsum(cost) <= most)
  used <- unique(rule[asked])
  bodies <- lapply(rules$value[used], function(value) {
    c(rules$text, charToRaw("Disallow: "), value, as.raw(0x0a))
  })
  ask <- list(bing = match_bing_v1, yandex = match_yandex_v1)[[reader]]
  answer <- ask(bodies[match(rule[asked], used)],
                paste0("https://example.com", path[asked]),
                list(bing = "bingbot", yandex = "YandexBot")[[reader]])
  blocks <- logical(length(path))
  blocks[asked] <- answer$url_decision == "disallow"
  blocks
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
