# Where a file names one of Yandex's crawlers by two names.
#
# Google's matcher gives a crawler the groups that name its token. The
# package's Yandex matcher gives YandexBot, Yandex and YandexAdditionalBot the
# groups of other names too, or of one name before another: `YandexBot/3.0`
# and `YandexB` select YandexBot, and `YandexAdditional` and
# `YandexAdditionalBot` both select YandexAdditionalBot. A row that says what
# such a crawler obeys, read from the groups that name its token, is then false
# of the matcher that speaks for it (#102).

# The names in `groups` of each crawler of Yandex's, in a file where one of
# them has two or more (compared in any ASCII case): a data frame of `key`, the
# token as Google reads it, `token`, the crawler Yandex's matcher was asked as,
# and `apart`, whether the groups of that name are not all, and only, those the
# matcher gives the crawler, or whether it leaves one of their User-agent lines
# out. Empty for a file where no such crawler has two names, however the
# matchers group its lines.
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
  named <- lapply(seq_along(tokens), function(k) {
    agents$line %in% line[selects[, k]] |
      agents$key == ascii_lower(tokens[[k]])
  })
  names <- vapply(named, function(own) {
    length(unique(ascii_lower(agents$name[own])))
  }, 0L)
  if (all(names < 2L)) {
    return(none)
  }
  found <- lapply(which(names > 0L), function(k) {
    given <- agents$group[agents$line %in% line[selects[, k]] &
                            agents$line %in% read_lines[[k]]]
    keys <- unique(agents$key[named[[k]]])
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

# What a finding says of a URL, for yandex_findings_hold(): that `path` comes
# out allowed (`allowed`) or not, by line `line` where that is not NA.
# `finding` gives the finding each one belongs to. With `added`, a rule line,
# it is said of the file with that line put after line `after`; with `without`,
# a list of line numbers for each, of the file without the rules on those
# lines, but for the one on `line`.
yandex_claims <- function(path, allowed, line = NA_integer_,
                          finding = seq_along(path), added = "", after = 0L,
                          without = list(integer())) {
  n <- length(path)
  data.frame(finding = finding, path = path, allowed = rep_len(allowed, n),
             line = rep_len(line, n), added = rep_len(added, n),
             after = rep_len(after, n), without = I(rep_len(without, n)),
             stringsAsFactors = FALSE)
}

# Whether each of `claims` is said of a changed file.
yandex_claims_change <- function(claims) {
  nzchar(claims$added) | lengths(claims$without) > 0L
}

# Whether each finding of a check that reads its paths as Google's matcher
# does also holds for the crawlers of Yandex's that its group names by a name
# in `names` (yandex_apart_names()), apart or not, on Yandex's matcher:
# `group` is the findings' groups, `claims` what they say (yandex_claims()),
# and `given`, a data frame of `finding` and `line`, the rules they say those
# crawlers have. With `not`, the finding says that such a crawler does not get
# that result. TRUE for a group with no such name. Past a cost of `most` for a
# crawler (yandex_claim_costs()) the rest are not asked, and FALSE. In a file
# with no such name nothing is read, not even `claims`.
yandex_findings_hold <- function(doc, names, group, claims, given = NULL,
                                 not = logical(length(group)), most = 4e6) {
  holds <- rep(TRUE, length(group))
  if (length(group) == 0L || nrow(names) == 0L) {
    return(holds)
  }
  agents <- doc$groups$agents
  each <- numeric(length(group))
  sums <- rowsum(yandex_claim_costs(doc, claims), claims$finding)
  each[as.integer(rownames(sums))] <- sums[, 1L]
  for (token in unique(names$token)) {
    keys <- names$key[names$token == token]
    own <- which(group %in% agents$group[agents$key %in% keys])
    spent <- cumsum(each[own])
    holds[own[spent > most]] <- FALSE
    own <- own[spent <= most]
    asked <- claims[claims$finding %in% own, , drop = FALSE]
    wrong <- asked$finding[!yandex_claims_hold(doc, token, asked)]
    if (!is.null(given)) {
      read <- yandex_rule_lines(doc$bytes, token)[[1L]]
      wrong <- c(wrong, given$finding[!given$line %in% read])
    }
    holds[own] <- holds[own] & (own %in% wrong) == not[own]
  }
  holds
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
# crawler `token`.
yandex_claims_hold <- function(doc, token, claims) {
  if (nrow(claims) == 0L) {
    return(logical())
  }
  bodies <- rep(list(doc$bytes), nrow(claims))
  change <- yandex_claims_change(claims)
  bodies[change] <- yandex_changed_bodies(doc$raw_lines,
                                          claims[change, , drop = FALSE])
  found <- match_yandex_v1(bodies, paste0("https://example.com", claims$path),
                           rep(token, nrow(claims)))
  by_line <- found$matched_line == claims$line
  !is.na(found$url_decision) &
    (found$url_decision == "allow") == claims$allowed &
    (is.na(claims$line) | (!is.na(by_line) & by_line))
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

# Whether the matcher that speaks for each crawler `key` blocks `path`: Bing's
# for its two crawlers, Yandex's for a name that starts as Yandex's own do.
# FALSE for any other crawler, whose reader is Google's. Past a cost
# of `most` for a reader (matcher_url_cost()) the rest are not asked, and TRUE.
crawler_reader_blocks <- function(doc, key, path, most = 4e6) {
  blocked <- logical(length(path))
  readers <- list(
    list(match_bing_v1, key %in% names(bing_crawler_labels)),
    list(match_yandex_v1, startsWith(key, "yandex"))
  )
  for (reader in readers) {
    own <- which(reader[[2L]])
    asked <- seq_along(own) <= most / matcher_url_cost(doc)
    blocked[own[!asked]] <- TRUE
    own <- own[asked]
    if (length(own) == 0L) {
      next
    }
    found <- reader[[1L]](rep(list(doc$bytes), length(own)),
                          paste0("https://example.com", path[own]), key[own])
    blocked[own] <- !is.na(found$url_decision) &
      found$url_decision == "disallow"
  }
  blocked
}
