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
# same groups; and `apart`, whether the groups of that key are not all, and
# only, those the matcher gives the crawler, or whether it gives it one without
# a User-agent line that it reads elsewhere. Past a cost of `most`, a User-agent
# line read for a crawler costing one, the rest are not asked: `reads` is 0, and
# `apart` TRUE.
yandex_named_crawlers <- function(bytes, groups, most = 4e6) {
  every <- groups$agents
  key <- unique(every$key[!every$global & startsWith(every$key, "yandex")])
  if (length(key) == 0L) {
    return(data.frame(key = character(), token = character(),
                      reads = integer(), apart = logical()))
  }
  token <- yandex_asked_as(key)
  asked <- utils::head(unique(token), max(1, most %/% nrow(every)))
  read <- yandex_parse_inventory(list(bytes), asked)[[1L]]
  line <- as.integer(unlist(read$groups$agent_lines))
  start <- rep(read$groups$line, lengths(read$groups$agent_lines))
  given <- lapply(read$selected, function(own) line[start %in% own])
  at <- match(token, asked)
  seen <- every$line %in% line
  apart <- vapply(seq_along(key), function(k) {
    if (is.na(at[[k]])) {
      return(TRUE)
    }
    named <- every$key == key[[k]]
    held <- every$group %in% every$group[named]
    !identical(named | held & seen, every$line %in% given[[at[[k]]]])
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
# read, not even `claims`. Past a cost of `most` (yandex_claim_costs()) the
# rest are not asked, and FALSE.
yandex_findings_hold <- function(doc, crawlers, group, claims, given = NULL,
                                 not = logical(length(group)), most = 4e6) {
  readers <- yandex_group_readers(doc$groups$agents, crawlers, group)
  times <- unname(lengths(readers))[match(group, names(readers))]
  times[is.na(times)] <- 0L
  if (all(times == 0L)) {
    return(rep(TRUE, length(group)))
  }
  each <- numeric(length(group))
  sums <- rowsum(yandex_claim_costs(doc, claims), claims$finding)
  each[as.integer(rownames(sums))] <- sums[, 1L]
  within <- cumsum(each * times) <= most
  asked <- which(times > 0L & within)
  # A row per finding and set of groups the matcher gives its crawlers.
  pair <- data.frame(finding = rep(asked, times[asked]))
  own <- readers[match(group[asked], names(readers))]
  pair$reads <- as.integer(unlist(lapply(own, names)))
  pair$keys <- unlist(own, recursive = FALSE, use.names = FALSE)
  pair$token <- crawlers$token[match(pair$reads, crawlers$reads)]
  wrong <- yandex_pairs_wrong(doc, pair, claims) |
    yandex_pairs_lack(doc$bytes, pair, given)
  held <- wrong == not[pair$finding] & pair$reads > 0L
  times == 0L | (within & !seq_along(group) %in% pair$finding[!held])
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

# What asking Yandex's matcher each of `claims` costs, in lines read. It reads
# every User-agent and rule line for each URL, and a changed file whole: about
# five times as much for each of those lines (rule_length_costs()), and any
# other line and long lines count too.
yandex_claim_costs <- function(doc, claims) {
  read <- matcher_url_cost(doc)
  file <- 5 * read + length(doc$raw_lines) + length(doc$bytes) / 20
  read + ifelse(yandex_claims_change(claims), file, 0)
}

# What asking a matcher about one URL costs, in lines read: the file's
# User-agent and rule lines, and one more for each 20 bytes of its longest
# rule, as the answer holds a copy of the rule that decides.
matcher_url_cost <- function(doc) {
  rules <- doc$groups$rules$line
  nrow(doc$groups$agents) + length(rules) +
    max(0L, lengths(doc$raw_lines[rules])) / 20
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
  read <- yandex_parse_inventory(list(bytes), tokens)[[1L]]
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

# The line of the rule by which `reader`'s matcher ("bing" or "yandex",
# crawler_reader()) allows each crawler `key` the `path` that it blocks for a
# crawler no group names; NA where it does not. Past a cost of `most`
# (matcher_url_cost()) the rest are not asked, and NA.
reader_reopens <- function(doc, reader, key, path, most = 4e6) {
  line <- rep(NA_integer_, length(path))
  asked <- which(seq_along(path) <= most / matcher_url_cost(doc))
  if (length(asked) == 0L) {
    return(line)
  }
  ask <- list(bing = match_bing_v1, yandex = match_yandex_v1)[[reader]]
  star <- list(bing = "bingbot", yandex = "YandexBot")[[reader]]
  answer <- function(body, path, token) {
    ask(rep(list(body), length(path)), paste0("https://example.com", path),
        token)
  }
  own <- answer(doc$bytes, path[asked], key[asked])
  open <- which(own$url_decision == "allow" & own$matched_rule_type == "allow")
  if (length(open) > 0L) {
    unnamed <- answer(reader_unnamed_body(doc, reader), path[asked[open]],
                      star)
    open <- open[unnamed$url_decision == "disallow"]
  }
  line[asked[open]] <- own$matched_line[open]
  line
}

# The file with every User-agent value that `reader` reads but `*` made `x`: a
# crawler asked about it gets what one gets that no group names.
reader_unnamed_body <- function(doc, reader) {
  parse <- list(bing = bing_parse_inventory,
                yandex = yandex_parse_inventory)[[reader]]
  groups <- parse(list(doc$bytes))[[1L]]$groups
  value <- unlist(groups$group_agents, recursive = FALSE)
  named <- !vapply(value, identical, NA, charToRaw("*"))
  lines <- doc$raw_lines
  lines[unlist(groups$agent_lines)[named]] <- list(charToRaw("User-agent: x"))
  unlist(lapply(lines, c, as.raw(0x0a)))
}
