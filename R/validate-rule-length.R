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

# The pairs to read, as a data frame of `disallow` and `allow` (row indices of
# `rules`), the Disallows in line order and each one's Allows in line order.
# A pair is a candidate where both are rules of one group led by `/` or `*`,
# one holds a `*` or a final `$`, the winner on full length (Allow on a tie)
# differs from the winner on length without them, and one literal prefix (up
# to the first `*`) starts with the other.
rule_length_pairs <- function(rules) {
  none <- data.frame(disallow = integer(), allow = integer())
  value <- rules$value
  live <- !rules$empty & grepl("^[/*]", value)
  full <- nchar(value, "bytes")
  plain <- sub("[$]$", "", value)
  bare <- nchar(gsub("*", "", plain, fixed = TRUE), "bytes")
  wild <- full != bare
  head <- sub("[*].*$", "", plain)
  allow <- which(live & rules$type == "allow")
  disallow <- which(live & rules$type == "disallow")
  disallow <- disallow[order(rules$line[disallow])]
  allow <- allow[order(rules$line[allow])]
  if (length(allow) == 0L || !any(wild[c(allow, disallow)])) {
    return(none)
  }
  by_group <- split(allow, factor(rules$group[allow]))
  found <- lapply(disallow, function(d) {
    a <- by_group[[as.character(rules$group[[d]])]]
    if (is.null(a)) {
      return(integer())
    }
    if (!wild[[d]]) {
      a <- a[wild[a]]
    }
    a <- a[(full[[d]] > full[a]) != (bare[[d]] > bare[a])]
    a[startsWith(head[a], head[[d]]) | startsWith(head[[d]], head[a])]
  })
  if (sum(lengths(found)) == 0L) {
    return(none)
  }
  data.frame(disallow = rep(disallow, lengths(found)),
             allow = unlist(found, use.names = FALSE))
}

# The candidate paths of each pair, a list parallel to the rows of `pairs`:
# the paths wildcard_reopen_paths() builds for the two that Google's matcher
# finds both rules match, each read under the rule alone, as a crawler can
# send them (url_safe_path()), without `//` first, then the shortest, then in
# byte order, `keep` at most.
rule_length_paths <- function(rules, pairs, keep = 2L) {
  value <- rules$value
  safe <- !grepl("[\001-\040\177]", value, useBytes = TRUE)
  paths <- lapply(seq_len(nrow(pairs)), function(i) {
    d <- pairs$disallow[[i]]
    a <- pairs$allow[[i]]
    if (!safe[[d]] || !safe[[a]]) {
      return(character())
    }
    out <- wildcard_reopen_paths(value[[a]], value[[d]])[[1L]]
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
  lapply(split(flat[hit], factor(owner[hit], seq_along(paths))),
         function(p) {
           p <- p[order(grepl("//", p, fixed = TRUE), nchar(p, "bytes"), p,
                        method = "radix")]
           utils::head(p, keep)
         })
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
  found <- robots_evaluate_text_v1(
    bytes, paste0("https://example.com", path), token, reader, reader,
    url_normalization = "none"
  )$results
  list(allowed = found$url_decision == "allow", line = found$matched_line)
}

# The rows of rule_wildcard_length_split, a data frame of `line` (the
# Disallow) and `message`, one per Disallow, naming the first Allow, in line
# order, that shows a split on a path. `readings`: a function returning
# rule_readings(), called only when a pair is a candidate.
# `budget` (rule_length_budget() by default) bounds the work, in units of
# about 2 microseconds, measured on 6,000 rules. A whole-file read matches a
# path against each rule of the group, so it costs the group's rule count,
# times 100 for the RFC 9309 matcher, which matches in R; building a pair's
# paths costs 50. The pairs are read in rounds: each open Disallow's next
# pairs, one in the first round and twice as many in each next, for the
# leading Disallows whose round fits what is left. A Disallow is first charged
# the RFC 9309 read of the path its row would show. A Disallow is settled by a
# hit or when its pairs run out; the check ends when the first open one does
# not fit. Those from it on get no row, and the "stopped" attribute then holds
# slash_stop()'s counts.
rule_length_split_diagnostics <- function(bytes, groups, readings,
                                          budget = NULL) {
  none <- data.frame(line = integer(), message = character(),
                     stringsAsFactors = FALSE)
  rules <- groups$rules
  pairs <- rule_length_pairs(rules)
  if (nrow(pairs) == 0L) {
    return(none)
  }
  # Every reader applies both lines: where one skips a line (no colon, a raw
  # non-ASCII byte), the readers differ for that reason, which other rows
  # name, not by how they count a rule's length.
  read <- readings()
  everywhere <- rowSums(is.na(read)) == 0L
  pairs <- pairs[everywhere[pairs$disallow] & everywhere[pairs$allow], ,
                 drop = FALSE]
  group <- rules$group[pairs$disallow]
  ids <- unique(group)
  tokens <- lapply(ids, rule_length_tokens, agents = groups$agents)[
    match(group, ids)
  ]
  pairs <- pairs[lengths(tokens) > 0L, , drop = FALSE]
  tokens <- tokens[lengths(tokens) > 0L]
  if (nrow(pairs) == 0L) {
    return(none)
  }
  if (is.null(budget)) {
    budget <- rule_length_budget(rules)
  }
  all_ids <- unique(rules$group)
  size <- tabulate(match(rules$group, all_ids), length(all_ids))[
    match(rules$group[pairs$disallow], all_ids)
  ]
  # A pair's reads, with its two paths at most; a Disallow's RFC 9309 read.
  each <- 50 + 3 * 2 * lengths(tokens) * size
  rfc <- 100 * lengths(tokens) * size
  at <- unique(pairs$disallow)
  of <- split(seq_len(nrow(pairs)), factor(pairs$disallow, at))
  done <- integer(length(at))
  open <- rep(TRUE, length(at))
  found <- vector("list", length(at))
  left <- budget
  take <- 1L
  repeat {
    want <- which(open)
    if (length(want) == 0L) {
      break
    }
    rows <- lapply(want, function(i) {
      own <- of[[i]]
      utils::head(own[seq_along(own) > done[[i]]], take)
    })
    cost <- vapply(seq_along(want), function(k) {
      sum(each[rows[[k]]]) + if (done[[want[[k]]]] == 0L) {
        rfc[[rows[[k]][[1L]]]]
      } else {
        0
      }
    }, 0)
    fits <- sum(slash_within(cost, left))
    if (fits == 0L) {
      break
    }
    left <- left - sum(cost[seq_len(fits)])
    want <- want[seq_len(fits)]
    asked <- unlist(rows[seq_len(fits)], use.names = FALSE)
    hit <- rule_length_hits(bytes, rules, pairs[asked, , drop = FALSE],
                            rule_length_paths(rules,
                                              pairs[asked, , drop = FALSE]),
                            tokens[asked])
    hit$pair <- asked[hit$pair]
    owner <- match(pairs$disallow[hit$pair], at)
    found[owner] <- split(hit, seq_len(nrow(hit)))
    done[want] <- done[want] + lengths(rows[seq_len(fits)])
    open[want] <- !want %in% owner & done[want] < lengths(of[want])
    take <- take * 2L
  }
  checked <- if (any(open)) which(open)[[1L]] - 1L else length(at)
  hit <- do.call(rbind, found[seq_len(checked)])
  out <- if (is.null(hit)) none else {
    rule_length_rows(bytes, rules, pairs, tokens, hit)
  }
  attr(out, "stopped") <- slash_stop(rules, at, checked)
  out
}

# The work rule_length_split_diagnostics() may do by default: a million units
# (about two seconds), plus 100 per rule, so a file of a few thousand rules
# still gets its first rows.
rule_length_budget <- function(rules) {
  1e6 + 100 * nrow(rules)
}

# Google's, Bing's and Yandex's answers for `pairs`, as a data frame of the
# rows to show: `pair` (a row of `pairs`), `path` and `allowed` (Google's
# answer). A path shows a split where, for every crawler of the group,
# Google's and Bing's matchers decide it by one line of the pair and Yandex's
# by the other, the other way. Each Disallow keeps its first Allow, in line
# order, that has such a path, and that Allow's first one.
rule_length_hits <- function(bytes, rules, pairs, paths, tokens) {
  # One row per pair, path and crawler.
  pair <- rep(seq_len(nrow(pairs)), lengths(paths) * lengths(tokens))
  path <- unlist(Map(function(p, t) rep(p, each = length(t)), paths, tokens),
                 use.names = FALSE)
  token <- unlist(Map(function(p, t) rep(t, times = length(p)), paths, tokens),
                  use.names = FALSE)
  answers <- lapply(c(google = "google", bing = "bing", yandex = "yandex"),
                    function(reader) {
                      rule_length_read(bytes, reader, token, path)
                    })
  d <- rules$line[pairs$disallow[pair]]
  a <- rules$line[pairs$allow[pair]]
  google <- answers$google
  ok <- (google$line == a | google$line == d) &
    (google$line == d) == !google$allowed &
    answers$bing$line == google$line & answers$bing$allowed == google$allowed &
    answers$yandex$line == ifelse(google$line == d, a, d) &
    answers$yandex$allowed == !google$allowed
  ok[is.na(ok)] <- FALSE
  # A path counts where every crawler of the group gets the same split.
  key <- paste(pair, path)
  good <- as.logical(tapply(ok, factor(key, unique(key)), all))
  first <- !duplicated(key)
  hit <- data.frame(pair = pair[first], path = path[first],
                    allowed = google$allowed[first],
                    stringsAsFactors = FALSE)[good, , drop = FALSE]
  hit[!duplicated(pairs$disallow[hit$pair]), , drop = FALSE]
}

# The rows for `hit` (rule_length_hits()), with the RFC 9309 matcher's
# answer on each path: the side it takes where it decides the path by one
# line of the pair alike for every crawler, else none.
rule_length_rows <- function(bytes, rules, pairs, tokens, hit) {
  rows <- rep(seq_len(nrow(hit)), lengths(tokens[hit$pair]))
  rfc <- rule_length_read(bytes, "rfc9309",
                          unlist(tokens[hit$pair], use.names = FALSE),
                          hit$path[rows])
  d <- rules$line[pairs$disallow[hit$pair]]
  a <- rules$line[pairs$allow[hit$pair]]
  side <- rep(NA_character_, length(rows))
  by <- !is.na(rfc$line) & !is.na(rfc$allowed)
  side[by & rfc$line == d[rows] & !rfc$allowed] <- "block"
  side[by & rfc$line == a[rows] & rfc$allowed] <- "allow"
  side <- vapply(split(side, factor(rows, seq_len(nrow(hit)))), function(x) {
    if (anyNA(x) || length(unique(x)) != 1L) NA_character_ else x[[1L]]
  }, "")
  data.frame(
    line = d,
    message = rule_length_message(
      hit$path, d, rules$value[pairs$disallow[hit$pair]], a,
      rules$value[pairs$allow[hit$pair]], hit$allowed, unname(side)
    ),
    stringsAsFactors = FALSE
  )
}

# The row's text: the path, which readers allow it and by which line, which
# block it, and why. `google_allows`: whether Google's (and Bing's) matcher
# allows the path; `rfc`: the RFC 9309 matcher's side, "allow", "block" or NA
# where it decides the path by another line or not alike for every crawler.
rule_length_message <- function(path, d, d_value, a, a_value, google_allows,
                                rfc) {
  shown <- function(x) query_parameter_render(query_parameter_cap(x, 40L))
  allow_by <- sprintf("by the Allow on line %d ('%s')", a, shown(a_value))
  block_by <- sprintf("by this Disallow (line %d, '%s')", d, shown(d_value))
  # Where the RFC 9309 matcher sides with Yandex, as it does by its default
  # reading, it is named there; where with Google, there.
  with_yandex <- !is.na(rfc) & rfc == ifelse(google_allows, "block", "allow")
  with_google <- !is.na(rfc) & !with_yandex
  google_who <- ifelse(
    with_google,
    "Google's matcher and the package's Bing and RFC 9309 matchers",
    "Google's matcher and the package's Bing matcher"
  )
  yandex_who <- ifelse(with_yandex,
                       "the package's Yandex and RFC 9309 matchers",
                       "the package's Yandex matcher")
  clause <- function(who, several, allows) {
    paste0(who, " ", ifelse(allows, "allow", "block"),
           ifelse(several, "", "s"), " it ", ifelse(allows, allow_by, block_by))
  }
  paste0(
    "Readers disagree on the path '", shown(path), "': ",
    clause(google_who, TRUE, google_allows), ", and ",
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
