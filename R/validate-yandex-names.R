# Where a file names one of Yandex's crawlers by two names in separate groups.
#
# Google's matcher gives a crawler the groups that name its token. The
# package's Yandex matcher gives YandexBot, Yandex and YandexAdditionalBot the
# groups of other names too, or of one name before another: `YandexBot/3.0`
# and `YandexB` select YandexBot, and `YandexAdditional` and
# `YandexAdditionalBot` both select YandexAdditionalBot. A row that says what
# such a crawler obeys, read from the groups that name its token, is then false
# of the matcher that speaks for it (#102).

# The names in `groups` of each crawler of Yandex's that has two or more there
# (compared in any ASCII case): a data frame of `key`, the token as Google reads
# it, `token`, the crawler Yandex's matcher was asked as, and `apart`, whether
# the groups of that name are not all, and only, those the matcher gives the
# crawler, or whether it leaves one of their User-agent lines out. Empty for a
# file where no such crawler has two names, however the matchers group its
# lines.
yandex_apart_names <- function(bytes, groups) {
  tokens <- yandex_supported_profiles_v1()$accepted_token
  every <- groups$agents
  agents <- every[!every$global, , drop = FALSE]
  none <- data.frame(key = character(), token = character(),
                     apart = logical())
  if (length(unique(agents$uncut[startsWith(agents$key, "yandex")])) < 2L) {
    return(none)
  }
  read <- yandex_parse_inventory(list(bytes), tokens)[[1L]]
  line <- as.integer(unlist(read$groups$agent_lines))
  value <- unlist(read$groups$group_agents, recursive = FALSE)
  start <- rep(read$groups$line, lengths(read$groups$agent_lines))
  selects <- yandex_names_selecting(value, tokens)
  read_lines <- lapply(read$selected, function(own) line[start %in% own])
  found <- lapply(seq_along(tokens), function(k) {
    named <- agents$line %in% line[selects[, k]] |
      agents$key == ascii_lower(tokens[[k]])
    if (length(unique(ascii_lower(agents$name[named]))) < 2L) {
      return(none)
    }
    given <- agents$group[agents$line %in% line[selects[, k]] &
                            agents$line %in% read_lines[[k]]]
    keys <- unique(agents$key[named])
    apart <- vapply(keys, function(key) {
      held <- agents$group[agents$key == key]
      !setequal(held, given) ||
        !all(every$line[every$group %in% held] %in% read_lines[[k]])
    }, NA)
    data.frame(key = keys, token = rep(tokens[[k]], length(keys)),
               apart = unname(apart))
  })
  do.call(rbind, found)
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

# Whether what rule_slash_split says of the rules `at` is also what Yandex's
# matcher answers for each crawler of Yandex's their group names by a name in
# `names` (yandex_apart_names()), apart or not: the rule decides its URL, and
# `bare_line`, or nothing that blocks, the URL without the final `/`. TRUE for
# a group with no such name. The matcher reads every rule for each URL, so past
# `most` rules read for a crawler the rest are not asked, and FALSE.
yandex_slash_split_holds <- function(bytes, groups, names, at, bare_line,
                                     most = 2e6) {
  holds <- rep(TRUE, length(at))
  rules <- groups$rules
  for (token in unique(names$token)) {
    keys <- names$key[names$token == token]
    own <- which(rules$group[at] %in%
                   groups$agents$group[groups$agents$key %in% keys])
    asked <- seq_along(own) <= most / nrow(rules)
    holds[own[!asked]] <- FALSE
    own <- own[asked]
    slash <- rules$value[at[own]]
    ask <- function(path) {
      n <- length(path)
      match_yandex_v1(rep(list(bytes), n), paste0("https://example.com", path),
                      rep(token, n))
    }
    long <- ask(slash)
    short <- ask(slash_partner(slash))
    allow <- rules$type[at[own]] == "allow"
    same <- function(found, line) !is.na(found) & found == line
    holds[own] <- holds[own] & same(long$matched_line, rules$line[at[own]]) &
      ifelse(allow, same(short$matched_line, bare_line[own]),
             same(short$url_decision, "allow"))
  }
  holds
}
