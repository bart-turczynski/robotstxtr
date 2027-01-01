# rule_wildcard_length_split: an Allow and a Disallow of one group that every
# reader applies, where Google's and Bing's matchers take one as the longest
# match of a URL and Yandex's and the RFC 9309 matcher the other. Google
# counts each `*` and a final `$` in a rule's length (src/robots.cc, the
# priority is `pattern.length()`); the Bing Tester agrees on `*`
# (tests/spec/compliance.jsonl, `wildcard-length-bingbot`). The Yandex Tester
# counts neither (`wildcard-length-yandex`, `final-dollar-length-yandex`,
# design/engine-disagreements.md class 10), and the package's RFC 9309
# matcher counts literal octets only by default
# (`specificity = "canonical_literal"`), a choice of this package, not RFC
# 9309's, which is silent on it.
#
# The work is bounded in three steps. First a pair must change winner once
# `*` and a final `$` are left out of both lengths, and the two literal
# prefixes must allow a common path: numbers and prefixes only. Then Google's
# matcher reads each candidate path under each rule alone, so a path both
# rules match is known before the file is read. Last the four readers read
# the whole file for each crawler of the group: each reader must decide the
# path by one of the two lines, Google's and Bing's matchers by one and
# Yandex's by the other. Those whole-file reads are what `budget` counts.

# What the pair filter reads of each rule of `rules`: `live` (a non-empty
# rule led by `/` or `*`), `full`, its length as Google counts it, `bare`,
# without its `*` and a final `$`, `wild` (they differ) and `head`, its literal
# prefix up to the first `*`, a final `$` dropped. `allows`: the live Allows
# of each group, in line order, by group id.
rule_length_shape <- function(rules) {
  value <- rules$value
  plain <- sub("[$]$", "", value)
  live <- !rules$empty & grepl("^[/*]", value)
  out <- list(
    live = live, full = nchar(value, "bytes"),
    bare = nchar(gsub("*", "", plain, fixed = TRUE), "bytes"),
    head = sub("[*].*$", "", plain)
  )
  out$wild <- out$full != out$bare
  allow <- which(live & rules$type == "allow")
  allow <- allow[order(rules$line[allow])]
  out$allows <- split(allow, factor(rules$group[allow]))
  out
}

# The Disallows that may have a candidate pair, in line order: live, in a
# group with a live Allow, and either holding a `*` or a final `$` or in a
# group with an Allow that does.
rule_length_disallows <- function(rules, shape) {
  d <- which(shape$live & rules$type == "disallow")
  d <- d[order(rules$line[d])]
  wild_group <- vapply(shape$allows, function(a) any(shape$wild[a]), NA)
  key <- as.character(rules$group[d])
  has <- key %in% names(shape$allows)
  d[has & (shape$wild[d] | wild_group[key])]
}

# The Allows that make a candidate pair with the Disallow `d` (row indices of
# `rules`, in line order): of its group, one of the two holds a `*` or a final
# `$`, the winner on full length (Allow on a tie) differs from the winner on
# length without them, and one literal prefix starts with the other.
rule_length_allows <- function(rules, shape, d) {
  a <- shape$allows[[as.character(rules$group[[d]])]]
  full <- shape$full
  bare <- shape$bare
  head <- shape$head
  if (!shape$wild[[d]]) {
    a <- a[shape$wild[a]]
  }
  a <- a[(full[[d]] > full[a]) != (bare[[d]] > bare[a])]
  a[startsWith(head[a], head[[d]]) | startsWith(head[[d]], head[a])]
}

# The candidate paths of each pair, a list parallel to the rows of `pairs`:
# the paths wildcard_reopen_paths() builds for the two and the page of
# rule_length_folder_page(), those that Google's matcher finds both rules
# match, each read under the rule alone, as a crawler can send them
# (url_safe_path(), a lone `%` as `%25`), without `//` first, then the
# shortest, then in byte order, `keep` at most. The page comes last, so that
# it takes no other path's place.
rule_length_paths <- function(rules, pairs, keep = 2L) {
  value <- rules$value
  safe <- !grepl("[\001-\040\177]", value, useBytes = TRUE)
  paths <- lapply(seq_len(nrow(pairs)), function(i) {
    d <- pairs$disallow[[i]]
    a <- pairs$allow[[i]]
    if (!safe[[d]] || !safe[[a]]) {
      return(character())
    }
    old <- wildcard_reopen_paths(value[[a]], value[[d]])[[1L]]
    out <- c(old, rule_length_folder_page(value[[a]], value[[d]]))
    # A `%` that starts no escape matches the `%` of an escape a crawler
    # sends for it: `*%*` matches `/%25`.
    out <- gsub("%(?![0-9A-Fa-f]{2})", "%25", out, perl = TRUE)
    out <- unique(out[order(seq_along(out) > length(old),
                            grepl("//", out, fixed = TRUE),
                            nchar(out, "bytes"), out, method = "radix")])
    out[url_safe_path("", out)]
  })
  flat <- unlist(paths, use.names = FALSE)
  if (length(flat) == 0L) {
    return(paths)
  }
  owner <- rep(seq_along(paths), lengths(paths))
  used <- unique(c(pairs$disallow, pairs$allow))
  bodies <- paste0("User-agent: witness\nDisallow: ", value[used], "\n")
  hit <- !wildcard_witness_eval(
    bodies, match(pairs$disallow[owner], used), flat
  ) & !wildcard_witness_eval(bodies, match(pairs$allow[owner], used), flat)
  lapply(split(flat[hit], factor(owner[hit], seq_along(paths))), utils::head,
         keep)
}

# A page in the folder the Disallow names, with the ending the Allow asks for:
# `/shop/x.pdf` for `Disallow: /shop/` and `Allow: /*.pdf$`. Only for a
# Disallow that is a plain folder, written with its last `/` or without one
# (`/cgi-bin`), a final `*` aside. A Disallow with another `*`, a `$` or a `?`,
# or whose last part looks like a file (`/xmlrpc.php`) or a cut name (`/wp-`),
# gets none: the only URLs that `/*/media/oembed` shares with
# `/profiles/*.js$` are ones like `/profiles/media/oembed.js`, which no reader
# would expect on a site (#211). Nor does an Allow whose `*` runs into a word
# (`/*gclid`), as it was written for a longer URL.
rule_length_folder_page <- function(allow, disallow) {
  folder <- sub("[*]+$", "", disallow)
  plain <- grepl("^/([^*?$]*/)?([A-Za-z0-9_%~-]*[A-Za-z0-9])?$", folder)
  if (!plain || !grepl("*", allow, fixed = TRUE)) {
    return(character())
  }
  folder <- sub("([^/])$", "\\1/", folder)
  start <- wildcard_literal(allow)
  # An Allow that names the folder itself has its paths already.
  if (!startsWith(folder, start) || start == folder) {
    return(character())
  }
  rest <- sub("[*]*[$]?$", "", substring(allow, nchar(start, "bytes") + 1L))
  rest <- gsub("[?][*]+", "?", rest)
  if (!nzchar(rest) || grepl("[*][A-Za-z0-9%]", rest)) {
    return(character())
  }
  # None that a crawler resolves to another path, as `/shop/x/.?x`.
  partial_allow_sendable(paste0(folder, gsub("[*]+", "x", rest)))
}

# The names each group's crawlers are read under: `*` as a name no group
# holds, each other name only where it is a product token
# (`[A-Za-z_-]+`), as robots_evaluate_text_v1() takes one.
rule_length_tokens <- function(agents, group) {
  own <- agents[agents$group == group, , drop = FALSE]
  token <- ifelse(own$global, engine_no_crawler, own$key)
  # A group that names no crawler the readers can be asked about gets none.
  unique(grep("^[A-Za-z_-]+$", token, perl = TRUE, value = TRUE))
}

# What `reader` decides for each `path` read as `token` under the whole file:
# `allowed` and `line`, the line that decided (NA where none did). A path has
# no dot segment (url_safe_path()), so it is read as given.
rule_length_read <- function(bytes, reader, token, path) {
  if (length(path) == 0L) {
    return(list(allowed = logical(), line = integer()))
  }
  # Supplied bytes, valid tokens and no URL normalization: only Google's
  # crawler profiles distinguish this from the other checks' path questions.
  # Keep the parent token and the crawlers that ignore the global group.
  k <- rep(1L, length(path))
  if (reader == "google") {
    found <- google_evaluate_batch_v1(
      list(bytes), k, token, validation_path_targets(reader, path),
      google_crawler_profiles_v1(token, TRUE)
    )
    return(list(allowed = found$url_decision, line = found$matched_line))
  }
  partial_allow_read(reader, list(bytes), k, path, token)
}

# The rows of rule_wildcard_length_split, a data frame of `line` (the
# Disallow) and `message`, one per Disallow, naming the first Allow, in line
# order, that shows a split on a path. `readings`: a function returning
# rule_readings(), called only when a pair is a candidate.
# `budget` (rule_length_budget() by default) bounds the work, in units of
# about 2 microseconds (rule_length_costs()). The Disallows that may have a
# pair (rule_length_disallows()) are read in rounds, in line order, while
# their work fits what is left. In its first round a Disallow's pairs are
# found; one with none is settled, and one with some is charged the RFC 9309
# read of the path its row would show, the first also rule_readings() and the
# RFC 9309 call. Each round pays the three Google, Bing and Yandex calls, each
# a parse of the whole file, and reads each open Disallow's next pairs, one in
# the first round and twice as many in each next. A Disallow is settled by a
# hit or when its pairs run out; the check ends when the first open one does
# not fit. Those from it on get no row, and the "stopped" attribute then holds
# slash_stop()'s counts over the Disallows with pairs or not yet looked at.
rule_length_split_diagnostics <- function(bytes, groups, readings,
                                          budget = NULL) {
  none <- data.frame(line = integer(), message = character(),
                     stringsAsFactors = FALSE)
  rules <- groups$rules
  shape <- rule_length_shape(rules)
  at <- rule_length_disallows(rules, shape)
  if (length(at) == 0L) {
    return(none)
  }
  group <- rules$group[at]
  ids <- unique(group)
  tokens <- lapply(ids, rule_length_tokens, agents = groups$agents)[
    match(group, ids)
  ]
  charges <- rule_length_charges(rules, shape, group, tokens)
  allows_of <- rule_length_finder(rules, shape, at, tokens, readings)
  n <- length(at)
  state <- list(cand = vector("list", n), known = logical(n),
                paid = logical(n), done = integer(n), open = rep(TRUE, n),
                left = if (is.null(budget)) rule_length_budget(rules) else
                  budget)
  found <- vector("list", n)
  take <- 1L
  repeat {
    state <- rule_length_round(state, charges, allows_of, take)
    picked <- state$picked
    if (length(picked) == 0L) {
      break
    }
    rows <- lapply(picked, function(i) {
      own <- state$cand[[i]]
      utils::head(own[seq_along(own) > state$done[[i]]], take)
    })
    pairs <- data.frame(disallow = rep(at[picked], lengths(rows)),
                        allow = as.integer(unlist(rows, use.names = FALSE)))
    hit <- rule_length_hits(bytes, rules, pairs,
                            rule_length_paths(rules, pairs),
                            tokens[rep(picked, lengths(rows))])
    owner <- picked[match(hit$disallow, at[picked])]
    found[owner] <- split(hit, seq_len(nrow(hit)))
    state$done[picked] <- state$done[picked] + lengths(rows)
    state$open[picked] <- !picked %in% owner &
      state$done[picked] < lengths(state$cand[picked])
    take <- take * 2L
  }
  # The Disallows that count: with pairs, or not looked at.
  counted <- which(!state$known | lengths(state$cand) > 0L)
  checked <- sum(cumsum(state$open[counted]) == 0L)
  hit <- do.call(rbind, found[counted[seq_len(checked)]])
  out <- if (is.null(hit)) none else {
    rule_length_rows(bytes, rules, hit, tokens[match(hit$disallow, at)])
  }
  attr(out, "stopped") <- slash_stop(rules, at[counted], checked)
  out
}

# What rule_length_split_diagnostics() charges, from rule_length_costs(), for
# Disallows of the groups `group` whose crawlers are `tokens`. By Disallow:
# `find`, finding its pairs; `each`, reading one; `rfc`, the RFC 9309 read of
# the path its row would show. For the file: `round`, a round's reader calls,
# and `once`, rule_readings() and the RFC 9309 call.
rule_length_charges <- function(rules, shape, group, tokens) {
  costs <- rule_length_costs()
  counts <- tabulate(match(rules$group, unique(rules$group)))
  size <- counts[match(group, unique(rules$group))]
  # Bing's and Yandex's crawlers may select another group, so their reads are
  # charged the largest one; each reads a pair's two paths.
  asks <- length(unlist(rule_length_crawlers))
  list(
    find = costs$disallow +
      costs$find * lengths(shape$allows[as.character(group)]),
    each = costs$paths + 2 * (lengths(tokens) * size + asks * max(counts)),
    rfc = costs$rfc * lengths(tokens) * size,
    # Each reader call parses the whole file.
    round = 3 * (costs$call + costs$parse * nrow(rules)),
    once = costs$rfc_call + costs$rfc_parse * nrow(rules) +
      costs$readings * nrow(rules)
  )
}

# A function of `i`: the Allows that may split from the Disallow `at[[i]]`.
# Every reader applies both lines: where one skips a line (no colon, a raw
# non-ASCII byte), the readers differ for that reason, which other rows name,
# not by how they count a rule's length. `read`, the rules every reader
# applies, is a default so that readings() is called once, for the first
# Disallow with an Allow to read.
rule_length_finder <- function(rules, shape, at, tokens, readings,
                               read = rule_length_applied(readings())) {
  function(i) {
    if (length(tokens[[i]]) == 0L) {
      return(integer())
    }
    allows <- rule_length_allows(rules, shape, at[[i]])
    if (length(allows) == 0L || !read[[at[[i]]]]) {
      return(integer())
    }
    allows[read[allows]]
  }
}

# Whether every reader applies each rule, by rule_readings(). Bing's own
# crawlers' columns are left out: they hold no number for a rule of a group
# those crawlers do not select, and rule_length_hits() asks Bing anyway.
rule_length_applied <- function(own) {
  own <- own[, c("google", "bing", "yandex", "rfc9309"), drop = FALSE]
  rowSums(is.na(own)) == 0L
}

# The Disallows a round of rule_length_split_diagnostics() reads, up to
# `take` pairs of each: `state` with them in `picked`, and what they cost
# taken off `left`. `cand` holds each Disallow's Allows once it is `known`,
# `done` how many were read, `paid` whether its RFC 9309 read is charged, and
# `open` whether it is unsettled. The vectors are changed outside the list,
# which would copy them on every Disallow.
rule_length_round <- function(state, charges, allows_of, take) {
  cand <- state$cand
  known <- state$known
  paid <- state$paid
  open <- state$open
  left <- state$left
  picked <- integer()
  # The one RFC 9309 call and rule_readings(), charged with the first pair.
  once <- if (any(paid)) 0 else charges$once
  for (i in which(open)) {
    if (!known[[i]]) {
      if (charges$find[[i]] > left) {
        break
      }
      left <- left - charges$find[[i]]
      known[[i]] <- TRUE
      cand[[i]] <- allows_of(i)
      if (length(cand[[i]]) == 0L) {
        open[[i]] <- FALSE
        next
      }
    }
    cost <- min(take, length(cand[[i]]) - state$done[[i]]) *
      charges$each[[i]] +
      if (paid[[i]]) 0 else charges$rfc[[i]]
    if (length(picked) == 0L) {
      cost <- cost + once + charges$round
    }
    if (cost > left) {
      break
    }
    left <- left - cost
    paid[[i]] <- TRUE
    picked <- c(picked, i)
  }
  list(cand = cand, known = known, paid = paid, done = state$done,
       open = open, left = left, picked = picked)
}

# The work rule_length_split_diagnostics() may do by default: a million and a
# half units, about three seconds on the machine they were measured on.
rule_length_budget <- function(rules) {
  1.5e6
}

# What each step costs, in units of about 2 microseconds, measured on files of
# 800 to 10,400 rules (2026-12-19), the RFC 9309 reads on wildcard rules:
# - a Google, Bing or Yandex call parses the whole file, `call` plus `parse`
#   per rule of the file, and a round makes three; reading one path for one
#   crawler costs a unit per rule of the group it selects;
# - the one RFC 9309 call costs `rfc_call` plus `rfc_parse` per rule of the
#   file, and reading one path `rfc` per rule of the group, as it matches in R;
# - `readings` per rule of the file for rule_readings(), once;
# - `disallow` and `find` per Allow of its group to find a Disallow's pairs,
#   and `paths` to build and test one pair's paths.
rule_length_costs <- function() {
  list(call = 25000, parse = 5, rfc_call = 12500, rfc_parse = 30, rfc = 400,
       readings = 50, disallow = 10, find = 0.05, paths = 50)
}

# The crawlers Bing's and Yandex's matchers are asked as: each models one
# search engine's crawlers, so what it says is about the groups those
# crawlers select, not the group's own names. Google's and the RFC 9309
# matchers are asked as the group's own crawlers.
rule_length_crawlers <- list(
  bing = names(bing_crawler_labels),
  yandex = c("YandexBot", "Yandex", "YandexAdditionalBot")
)

# Google's, Bing's and Yandex's answers for `pairs`, as a data frame of the
# rows to show: `disallow` and `allow` (rows of `rules`), `path`, `allowed`
# (Google's answer) and `bing` (whether a Bing crawler selects the group).
# `tokens`: the crawlers of each pair's group. A path shows a split where
# Google's matcher, for every crawler of the group, decides it by one line of
# the pair, Yandex's crawlers that decide it by a line of the pair (at least
# one: one that selects another group decides it by neither) all do so by the
# other, the other way, and Bing's that do side with Google. Each Disallow
# keeps its first Allow, in line order, that has such a path, and that
# Allow's first one.
rule_length_hits <- function(bytes, rules, pairs, paths, tokens) {
  pair <- rep(seq_len(nrow(pairs)), lengths(paths))
  path <- as.character(unlist(paths, use.names = FALSE))
  d <- rules$line[pairs$disallow[pair]]
  a <- rules$line[pairs$allow[pair]]
  ask <- function(reader, token, every) {
    at <- rep(seq_along(path), lengths(token))
    found <- rule_length_read(bytes, reader, unlist(token, use.names = FALSE),
                              path[at])
    rule_length_side(found, d[at], a[at], at, length(path), every)
  }
  own <- lapply(rule_length_crawlers, function(token) {
    rep(list(token), length(path))
  })
  google <- ask("google", tokens[pair], TRUE)
  bing <- ask("bing", own$bing, FALSE)
  yandex <- ask("yandex", own$yandex, FALSE)
  ok <- !is.na(google) & !is.na(yandex) & yandex != "mixed" &
    yandex != google & (is.na(bing) | bing == google)
  hit <- data.frame(disallow = pairs$disallow[pair[ok]],
                    allow = pairs$allow[pair[ok]], path = path[ok],
                    allowed = google[ok] == "allow", bing = !is.na(bing[ok]),
                    stringsAsFactors = FALSE)
  hit[!duplicated(hit$disallow), , drop = FALSE]
}

# The side `found` (rule_length_read()) takes on each of `n` paths, its rows
# `at`: "block" where the Disallow on line `d` decides, "allow" where the Allow
# on line `a` does. Where `every`, every row of the path must take that side,
# else NA. Otherwise the rows that take neither are left out (their crawler
# selects another group, or another rule decides): NA where none is left,
# "mixed" where the rest differ.
rule_length_side <- function(found, d, a, at, n, every = TRUE) {
  side <- rep(NA_character_, length(at))
  by <- !is.na(found$line) & !is.na(found$allowed)
  side[by & found$line == d & !found$allowed] <- "block"
  side[by & found$line == a & found$allowed] <- "allow"
  vapply(split(side, factor(at, seq_len(n))), function(x) {
    if (every && anyNA(x)) {
      return(NA_character_)
    }
    x <- unique(x[!is.na(x)])
    if (length(x) == 0L) NA_character_ else
      if (length(x) == 1L) x else "mixed"
  }, "", USE.NAMES = FALSE)
}

# The rows for `hit` (rule_length_hits()), `tokens` the crawlers of each
# one's group, with the RFC 9309 matcher's answer on each path, for those
# crawlers: the side it takes where it decides the path by one line of the
# pair alike for every crawler, else none.
rule_length_rows <- function(bytes, rules, hit, tokens) {
  at <- rep(seq_len(nrow(hit)), lengths(tokens))
  d <- rules$line[hit$disallow]
  a <- rules$line[hit$allow]
  rfc <- rule_length_read(bytes, "rfc9309", unlist(tokens, use.names = FALSE),
                          hit$path[at])
  side <- rule_length_side(rfc, d[at], a[at], at, nrow(hit))
  data.frame(
    line = d,
    message = rule_length_message(
      hit$path, d, rules$value[hit$disallow], a, rules$value[hit$allow],
      hit$allowed, side, hit$bing
    ),
    stringsAsFactors = FALSE
  )
}

# The row's text: the path, which readers allow it and by which line, which
# block it, and why. A reader may try the path, so it is shown whole up to 100
# bytes, a rule up to 40. `google_allows`: whether Google's (and Bing's) matcher
# allows the path; `rfc`: the RFC 9309 matcher's side, "allow", "block" or NA
# where it decides the path by another line or not alike for every crawler;
# `bing`: whether Bing's crawlers select the group, to name its matcher.
rule_length_message <- function(path, d, d_value, a, a_value, google_allows,
                                rfc, bing = TRUE) {
  shown <- function(x, cap = 40L) {
    query_parameter_render(query_parameter_cap(x, cap))
  }
  allow_by <- sprintf("by the Allow on line %d ('%s')", a, shown(a_value))
  block_by <- sprintf("by this Disallow (line %d, '%s')", d, shown(d_value))
  # Where the RFC 9309 matcher sides with Yandex, as it does by its default
  # reading, it is named there; where with Google, there.
  with_yandex <- !is.na(rfc) & rfc == ifelse(google_allows, "block", "allow")
  with_google <- !is.na(rfc) & !with_yandex
  beside <- c("", " and the package's RFC 9309 matcher",
              " and the package's Bing matcher",
              " and the package's Bing and RFC 9309 matchers")[
    1L + with_google + 2L * bing
  ]
  google_who <- paste0("Google's matcher", beside)
  yandex_who <- ifelse(with_yandex,
                       "the package's Yandex and RFC 9309 matchers",
                       "the package's Yandex matcher")
  clause <- function(who, several, allows) {
    paste0(who, " ", ifelse(allows, "allow", "block"),
           ifelse(several, "", "s"), " it ", ifelse(allows, allow_by, block_by))
  }
  paste0(
    "Readers disagree on the path '", shown(path, 100L), "': ",
    clause(google_who, nzchar(beside), google_allows), ", and ",
    clause(yandex_who, with_yandex, !google_allows), ". ",
    "Google and Bing count each '*' and a final '$' in a rule's length and ",
    "Yandex does not",
    ifelse(with_yandex, ", nor does the package's RFC 9309 matcher", ""),
    ", so they take a different rule as the longest match."
  )
}

# The opening of a stopped check's rule_check_stopped row.
rule_length_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) "1 Disallow rule" else
    sprintf("%d Disallow rules", stop$found)
  sprintf(paste0(
    "This file has %s that readers may rank apart from an Allow of the same ",
    "group, by how they count '*' and a final '$', such as '%s'. For each ",
    "one, the validator checks whether the readers decide a path differently."
  ), rules, query_parameter_render(query_parameter_cap(stop$value, 40L)))
}
