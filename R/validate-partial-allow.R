# disallow_tied_for_some: an Allow line that only some readers apply as
# written, such as `Allow /x` with no colon, so that they allow a path which a
# Disallow blocks for the others.
#
# The check reasons about nothing it can ask. For each such Allow it builds
# paths, puts them to the package's four matchers over the whole file, and
# says of a reader only what its matcher answered: that it allows the path by
# the Allow, or that it blocks it by the Disallow and does not apply the Allow
# to the path. A path on which no two readers differ that way gives no row.
#
# Google's and the RFC 9309 matcher are asked as every crawler the Allow's
# group names, and named only where all of them get one answer. Bing's and
# Yandex's are asked as their own crawlers (rule_length_crawlers), and only
# those whose group holds one of the two lines count, so a group for other
# crawlers says nothing of them. Bing's are always listed by name: its matcher
# reads a line with no colon, or a misspelled field name, as a rule for them
# and for no other name.

# --- Which Allow lines ------------------------------------------------------

# The characters of a pattern that every reader takes as they stand.
partial_allow_plain <- paste0(
  "^(?:[]!&-;=?-Z\\[_a-z~]|%(?:[0-9][0-9A-F]|[A-F][0-9A-F]))*[$]?$"
)

# Whether each line of `raw_lines` is an Allow or Disallow (`type`) as every
# reader takes one: the field name in any ASCII case, a colon, and a pattern
# of plain characters (partial_allow_plain), shorter than Google cuts a line.
partial_allow_standard <- function(raw_lines, type) {
  lead <- sprintf("^[ \t]*%s[ \t]*:[ \t]*", type)
  vapply(raw_lines, function(line) {
    if (length(line) >= google_body_line_bytes || any(line == as.raw(0L))) {
      return(FALSE)
    }
    text <- sub("[ \t]*(#.*)?$", "", rawToChar(line), useBytes = TRUE)
    value <- sub(lead, "", text, ignore.case = TRUE, useBytes = TRUE)
    nchar(value, "bytes") < nchar(text, "bytes") &&
      grepl(partial_allow_plain, value, perl = TRUE, useBytes = TRUE)
  }, NA)
}

# The Allows some reader may not apply as written, as rows of `groups$rules`
# in line order: not standard, or past Google's window (`inside`, by line),
# with a pattern that can match, in a file with a Disallow that can. One per
# group and canonical value, the first: a later one adds nothing to it for a
# reader that applies both.
partial_allow_candidates <- function(groups, raw_lines, inside) {
  rules <- groups$rules
  live <- grepl("^[/*]", rules$value)
  at <- which(live & rules$type == "allow")
  if (length(at) == 0L || !any(live & rules$type == "disallow")) {
    return(integer())
  }
  line <- rules$line[at]
  at <- at[!inside[line] | !partial_allow_standard(raw_lines[line], "allow")]
  at <- at[order(rules$line[at])]
  at[!duplicated(paste(rules$group[at], rules$value[at], sep = "\n"))]
}

# --- Which paths ------------------------------------------------------------

# `value` as a crawler sends it: the bytes no URL holds as `%XX`, every escape
# it has kept.
partial_allow_sent <- function(value) {
  odd <- as.raw(c(0x00:0x20, 0x22, 0x3c, 0x3e, 0x5c, 0x5e, 0x60, 0x7b:0x7d,
                  0x7f))
  vapply(value, function(x) rule_full_url_escape(charToRaw(x), odd), "",
         USE.NAMES = FALSE)
}

# The paths to try for the pattern `value`: its own witness paths, the bare
# one first. Those a crawler cannot send as they are left out.
partial_allow_paths <- function(value) {
  paths <- unique(partial_allow_sent(wildcard_witness_paths(value)))
  paths[url_safe_path("", paths)]
}

# --- What the readers answer ------------------------------------------------

# The questions about the candidates `at`, one per row: `of`, the candidate
# (an index into `at`), `path`, `reader` and `token`, the crawler asked as.
partial_allow_asks <- function(paths, tokens) {
  parts <- lapply(seq_along(paths), function(i) {
    readers <- c(list(google = tokens[[i]]), rule_length_crawlers,
                 list(rfc9309 = tokens[[i]]))
    reader <- rep(names(readers), lengths(readers))
    token <- unlist(readers, use.names = FALSE)
    n <- length(paths[[i]])
    data.frame(
      of = rep(i, n * length(token)),
      path = rep(as.character(paths[[i]]), each = length(token)),
      reader = rep(reader, n), token = rep(token, n),
      stringsAsFactors = FALSE
    )
  })
  do.call(rbind, parts)
}

# What `reader`'s matcher answers for each `path` read as `token` in the body
# `bodies[[k]]`, as robots_evaluate_text_v1() gives it: `allowed`, and `line`,
# the line that decides; NA where none does or the matcher refuses the body.
# The paths hold no dot segment, so there is nothing to normalize.
partial_allow_read <- function(reader, bodies, k, path, token) {
  if (length(path) == 0L) {
    return(list(allowed = logical(), line = integer()))
  }
  url <- paste0("https://example.com", path)
  if (reader == "rfc9309") {
    # Its adapter also weighs every other reading of RFC 9309 for each row,
    # which these answers do not need.
    p <- rfc9309_reading_p_v1()
    shared <- lapply(bodies, rfc9309_body_context_v1)
    found <- lapply(seq_along(url), function(i) {
      own <- shared[[k[[i]]]]
      rfc9309_evaluate_v1(
        rfc9309_context_v1(own$body, url[[i]], token[[i]], own), p
      )
    })
    return(list(
      allowed = vapply(found, function(x) x$decision == "allow", NA),
      line = vapply(found, function(x) {
        if (is.null(x$match)) NA_integer_ else as.integer(x$match$line)
      }, 0L)
    ))
  }
  read <- switch(reader, google = match_google_batch_v1,
                 bing = match_bing_v1, yandex = match_yandex_v1)
  found <- read(bodies[k], url, token)
  list(allowed = found$url_decision == "allow", line = found$matched_line)
}

# `asks` (partial_allow_asks()) with the answers of the readers in `which`
# filled in, over the whole file.
partial_allow_answer <- function(asks, bytes, which) {
  for (reader in unique(asks$reader[which])) {
    rows <- which[asks$reader[which] == reader]
    found <- partial_allow_read(reader, list(bytes), rep(1L, length(rows)),
                                asks$path[rows], asks$token[rows])
    asks$allowed[rows] <- found$allowed
    asks$line[rows] <- found$line
  }
  asks
}

# --- What one path shows ----------------------------------------------------

# How each row of `asks` decides its path: "allow" by one of the candidate's
# Allow lines (`own`, by candidate: its own and any other Allow of the same
# group and canonical value), "block" by a Disallow line of `rules`, and ""
# any other way.
partial_allow_sides <- function(asks, rules, own) {
  type <- rules$type[match(asks$line, rules$line)]
  by_own <- mapply(function(line, of) line %in% own[[of]], asks$line, asks$of)
  side <- character(nrow(asks))
  side[which(asks$allowed & by_own)] <- "allow"
  side[which(!asks$allowed & type == "disallow")] <- "block"
  side
}

# The rows of `asks` for the RFC 9309 matcher, the slowest, that can matter:
# for each candidate the first `keep` paths some other matcher decides by one
# of the two lines, those that already show both sides first.
partial_allow_last_asks <- function(asks, side, keep = 3L) {
  path <- paste(asks$of, asks$path)
  shows <- function(which) path %in% path[side %in% which]
  rank <- 2L - (shows("allow") & shows("block"))
  open <- !duplicated(path) & shows(c("allow", "block"))
  by <- which(open)[order(asks$of[open], rank[open])]
  first <- by[stats::ave(by, asks$of[by], FUN = seq_along) <= keep]
  which(asks$reader == "rfc9309" & path %in% path[first])
}

# Whether the reader of each row of `asks` applies the candidate's Allow to the
# path, asked only of the rows `which`. It does not where it reads no rule on
# the line (`readings`, rule_readings()). Where it reads one, its matcher is
# put that line alone; one with no colon, or whose field name is not `Allow`,
# is taken as applied, as the few crawlers that read it cannot be asked so.
# FALSE in the other rows.
partial_allow_applied <- function(asks, which, line, readings, raw_lines) {
  out <- logical(nrow(asks))
  column <- ifelse(asks$reader == "bing" & asks$token %in% colnames(readings),
                   asks$token, asks$reader)
  number <- readings[cbind(asks$of, match(column, colnames(readings)))]
  colon <- vapply(raw_lines[line], function(bytes) {
    grepl("^[ \t]*allow[ \t]*:", rawToChar(bytes[bytes != as.raw(0L)]),
          ignore.case = TRUE, useBytes = TRUE)
  }, NA)
  out[which] <- !is.na(number[which])
  test <- which[out[which] & colon[asks$of[which]]]
  used <- unique(asks$of[test])
  bodies <- lapply(raw_lines[line[used]], function(bytes) {
    c(charToRaw("User-agent: witness\n"), bytes, charToRaw("\n"))
  })
  for (reader in unique(asks$reader[test])) {
    rows <- test[asks$reader[test] == reader]
    found <- partial_allow_read(reader, bodies, match(asks$of[rows], used),
                                asks$path[rows], rep("witness", length(rows)))
    out[rows] <- !is.na(found$line) & found$line == 2L
  }
  out
}

# Which rows of `asks`, those of one path, a row may name on the side they
# take, for the Disallow on line `blocked`: Google's and the RFC 9309 matcher
# only where all its rows take one side, and Bing's and Yandex's crawlers
# whose group holds one of the two lines, all of Yandex's on one side. A
# blocking reader must take that Disallow and not apply the Allow (`applied`).
partial_allow_named <- function(asks, side, applied, blocked) {
  by_blocked <- !is.na(asks$line) & asks$line == blocked
  counts <- side == "allow" | (side == "block" & by_blocked & !applied)
  follows <- side == "allow" | by_blocked
  for (reader in unique(asks$reader)) {
    own <- asks$reader == reader
    if (reader != "bing") {
      need <- own & (follows | reader != "yandex")
      if (!all(counts[need]) || length(unique(side[need])) != 1L) {
        counts[own] <- FALSE
      }
    }
  }
  which(counts)
}

# The best path of one candidate, from its rows of `asks`, or NULL where no
# path has a reader on each side: a list of `path`, `allow` and `block` (the
# rows named on each side), `lines` (the Allows they go by) and `blocked`, the
# Disallow line. The path that names the most crawlers wins, the first on a
# tie. `ties`: the Disallow lines whose pattern is the candidate's.
partial_allow_best <- function(rows, asks, side, applied, ties) {
  best <- NULL
  for (own in split(rows, factor(asks$path[rows], unique(asks$path[rows])))) {
    for (line in intersect(ties, asks$line[own][side[own] == "block"])) {
      named <- own[partial_allow_named(asks[own, ], side[own], applied[own],
                                       line)]
      new <- split(named, factor(side[named], c("allow", "block")))
      if (all(lengths(new) > 0L) &&
            length(named) > length(c(best$allow, best$block))) {
        best <- c(new, list(path = asks$path[[own[[1L]]]], blocked = line,
                            lines = sort(unique(asks$line[new$allow]))))
      }
    }
  }
  best
}

# --- The row ----------------------------------------------------------------

# The matchers of `rows` of `asks` in words, as list(text, many): Bing's
# always with the crawlers it is asked as.
partial_allow_who <- function(asks, rows) {
  reader <- unique(asks$reader[rows])
  bing <- unique(asks$token[rows][asks$reader[rows] == "bing"])
  bing <- sprintf("(for %s)", paste(bing_crawler_labels[bing],
                                    collapse = " and "))
  ours <- c(bing = "Bing", yandex = "Yandex", rfc9309 = "RFC 9309")
  ours <- ours[names(ours) %in% reader]
  package <- if (length(ours) > 1L) {
    ours <- sub("^Bing$", paste("Bing", bing), ours)
    sprintf("the package's %s matchers", joined_and(unname(ours), 0L))
  } else if (length(ours) == 1L) {
    paste("the package's", ours, "matcher", if (names(ours) == "bing") bing)
  }
  google <- if ("google" %in% reader) "Google's matcher"
  list(text = trimws(joined_and(c(google, package), 0L)),
       many = length(reader) > 1L)
}

# The row's text. `found`: partial_allow_best(); `fix`: the sentence on what to
# write (partial_allow_fixes()), or "".
partial_allow_message <- function(asks, found, fix) {
  allow <- partial_allow_who(asks, found$allow)
  block <- partial_allow_who(asks, found$block)
  one <- length(found$lines) == 1L
  that <- if (one) "that Allow" else "those Allows"
  sprintf(
    paste0(
      "Readers disagree on the path '%s': to some, the %s on %s %s the ",
      "pattern of this Disallow, and Allow wins ties (RFC 9309 section ",
      "2.2.2). %s %s the path by %s; %s %s not apply %s to it and %s it by ",
      "this Disallow.%s"
    ),
    query_parameter_render(query_parameter_cap(found$path, 60L)),
    if (one) "Allow" else "Allows", joined_rule_lines(found$lines),
    if (one) "has" else "have",
    sub("^the", "The", allow$text), if (allow$many) "allow" else "allows",
    that, block$text, if (block$many) "do" else "does", that,
    if (block$many) "block" else "blocks", fix
  )
}

# How to make the readers of each row of `hits` (partial_allow_best(), `of`
# their candidates) agree, "" where no edit is known to. The Allow as every
# reader reads one is offered only where:
# - `advise`: the file fits Google's window, so no edit moves what it reads;
# - the Allow and the Disallow are in one group, and every reader puts the
#   User-agent lines in Google's groups, so the edit moves no line to another
#   group;
# - both the Allow's bytes and the Disallow say one thing to every reader: no
#   NUL, invalid UTF-8 or cut line, and a standard Disallow;
# - every matcher the row names then allows the path, asked of the two lines.
#   The Disallow, or the Allow it ties, already outranks every other rule
#   there.
# The other way out, to delete the Allow, is offered where the readers that go
# by it then block the path too (partial_allow_dropped()).
partial_allow_fixes <- function(doc, at, asks, of, hits, advise) {
  rules <- doc$groups$rules
  n <- length(hits)
  out <- character(n)
  line <- rules$line[at[of]]
  blocked <- vapply(hits, `[[`, 0L, "blocked")
  value <- partial_allow_sent(rules$value[at[of]])
  whole <- vapply(doc$raw_lines[line], function(bytes) {
    length(bytes) < google_body_line_bytes && !any(bytes == as.raw(0L)) &&
      validation_utf8_line(bytes)
  }, NA)
  fits <- advise & whole & nchar(value, "bytes") <= 60L &
    rules$group[at[of]] == rules$group[match(blocked, rules$line)] &
    partial_allow_standard(doc$raw_lines[blocked], "disallow")
  if (!any(fits) ||
        !all(engine_parts_alike(doc$groups, doc$views,
                                doc$groups$agents$line))) {
    return(out)
  }
  k <- which(fits)
  bodies <- lapply(k, function(i) {
    c(charToRaw(sprintf("User-agent: witness\nAllow: %s\n", value[[i]])),
      doc$raw_lines[[blocked[[i]]]], charToRaw("\n"))
  })
  named <- lapply(hits[k], function(x) unique(asks$reader[c(x$allow, x$block)]))
  owner <- rep(seq_along(k), lengths(named))
  reader <- unlist(named)
  path <- vapply(hits[k], `[[`, "", "path")[owner]
  agree <- rep(TRUE, length(k))
  for (own in unique(reader)) {
    rows <- which(reader == own)
    found <- partial_allow_read(own, bodies, owner[rows], path[rows],
                                rep("witness", length(rows)))
    agree[owner[rows][is.na(found$allowed) | !found$allowed]] <- FALSE
  }
  k <- k[agree]
  lines <- vapply(hits[k], function(x) joined_rule_lines(x$lines), "")
  out[k] <- sprintf(
    " To open it for all of them, write line %d as `Allow: %s`%s.",
    line[k], value[k],
    ifelse(partial_allow_dropped(doc, asks, hits[k]),
           sprintf("; if not, delete %s", lines), "")
  )
  out
}

# Whether, for each of `hits`, the crawlers its row names as allowing the path
# are blocked once its Allow lines are gone from the file.
partial_allow_dropped <- function(doc, asks, hits) {
  bodies <- lapply(hits, function(x) {
    as.raw(unlist(lapply(doc$raw_lines[-x$lines], c, charToRaw("\n"))))
  })
  rows <- lapply(hits, `[[`, "allow")
  k <- rep(seq_along(hits), lengths(rows))
  rows <- as.integer(unlist(rows))
  blocked <- logical(length(rows))
  for (reader in unique(asks$reader[rows])) {
    own <- which(asks$reader[rows] == reader)
    found <- partial_allow_read(reader, bodies, k[own], asks$path[rows[own]],
                                asks$token[rows[own]])
    blocked[own] <- !is.na(found$allowed) & !found$allowed
  }
  vapply(seq_along(hits), function(i) all(blocked[k == i]), NA)
}

# --- The check --------------------------------------------------------------

# The rows of disallow_tied_for_some, a data frame of `line` (the Disallow) and
# `message`, one per Disallow, in the order of the Allows. `readings`: a
# function returning rule_readings(), called only where a file has a
# candidate. `skip`: Disallow lines another row already speaks for.
# `budget` (1.5e9 by default, about three seconds) bounds the matchers' work,
# partial_allow_cost() per candidate, taken in line order; the first that does
# not fit ends the check, and the "stopped" attribute then holds slash_stop()'s
# counts.
partial_allow_diagnostics <- function(doc, readings, skip = integer(),
                                      budget = NULL) {
  groups <- doc$groups
  rules <- groups$rules
  at <- partial_allow_candidates(groups, doc$raw_lines, doc$inside)
  at <- at[rules$value[at] %in% rules$value[rules$type == "disallow"]]
  tokens <- partial_allow_tokens(groups, at)
  paths <- lapply(rules$value[at], partial_allow_paths)
  live <- lengths(tokens) > 0L & lengths(paths) > 0L
  at <- at[live]
  if (length(at) == 0L) {
    return(NULL)
  }
  tokens <- tokens[live]
  paths <- paths[live]
  if (is.null(budget)) {
    budget <- 1.5e9
  }
  checked <- sum(slash_within(partial_allow_cost(groups, at, tokens, paths),
                              budget))
  stopped <- slash_stop(rules, at, checked)
  at <- at[seq_len(checked)]
  out <- if (checked > 0L) {
    partial_allow_rows(doc, at, tokens[seq_len(checked)],
                       paths[seq_len(checked)], readings, skip)
  } else {
    data.frame(line = integer(), message = character())
  }
  attr(out, "stopped") <- stopped
  out
}

# The names the crawlers of each candidate's group are asked as.
partial_allow_tokens <- function(groups, at) {
  group <- groups$rules$group[at]
  ids <- unique(group)
  lapply(ids, rule_length_tokens, agents = groups$agents)[match(group, ids)]
}

# What reading the paths of each candidate costs, in the units of
# user_agent_near_miss_rule_cost(): every rule of the file for each path,
# reader and crawler, and for the RFC 9309 matcher, which matches in R and is
# asked on three paths and once more for the advice, 1.5e5 per rule
# (measured 2026-12-25 on 10 to 1,000 rules).
partial_allow_cost <- function(groups, at, tokens, paths) {
  value <- groups$rules$value
  charge <- function(kind) {
    cost <- user_agent_near_miss_rule_cost(value, kind)
    c(sum(cost$once), sum(cost$each))
  }
  size <- vapply(paths, function(x) max(nchar(x, "bytes")), 0L)
  count <- lengths(paths)
  ask <- function(kind, crawlers) {
    by <- charge(kind)
    count * crawlers * (by[[1L]] + by[[2L]] * size)
  }
  own <- lengths(rule_length_crawlers)
  ask("google", lengths(tokens)) + ask("bing", own[["bing"]]) +
    ask("yandex", own[["yandex"]]) +
    (pmin(count, 3L) + 1) * lengths(tokens) * 1.5e5 * length(value)
}

partial_allow_rows <- function(doc, at, tokens, paths, readings, skip) {
  rules <- doc$groups$rules
  asks <- partial_allow_asks(paths, tokens)
  asks$allowed <- NA
  asks$line <- NA_integer_
  key <- paste(rules$group, rules$value, sep = "\n")
  allows <- rules$type == "allow"
  own <- split(rules$line[allows], key[allows])[key[at]]
  asks <- partial_allow_answer(asks, doc$bytes, which(asks$reader != "rfc9309"))
  asks <- partial_allow_answer(
    asks, doc$bytes,
    partial_allow_last_asks(asks, partial_allow_sides(asks, rules, own))
  )
  side <- partial_allow_sides(asks, rules, own)
  applied <- partial_allow_applied(asks, which(side == "block"), rules$line[at],
                                   readings()[at, , drop = FALSE],
                                   doc$raw_lines)
  ties <- partial_allow_ties(doc$groups, at, tokens, skip)
  by <- split(seq_len(nrow(asks)), factor(asks$of, seq_along(at)))
  hits <- Map(partial_allow_best, by, ties = ties,
              MoreArgs = list(asks = asks, side = side, applied = applied))
  of <- which(lengths(hits) > 0L)
  of <- of[!duplicated(vapply(hits[of], `[[`, 0L, "blocked"))]
  hits <- unname(hits[of])
  fixes <- partial_allow_fixes(doc, at, asks, of, hits, !doc$over_window)
  data.frame(
    line = vapply(hits, `[[`, 0L, "blocked"),
    message = as.character(Map(partial_allow_message, found = hits, fix = fixes,
                               MoreArgs = list(asks = asks))),
    stringsAsFactors = FALSE
  )
}

# For each candidate the Disallow lines with its pattern that a row may be
# about: those whose group names no crawler the Allow's does not, as the row
# speaks for all of them, and not those in `skip`.
partial_allow_ties <- function(groups, at, tokens, skip) {
  rules <- groups$rules
  d <- which(rules$type == "disallow" & rules$value %in% rules$value[at] &
               !rules$line %in% skip)
  named <- partial_allow_tokens(groups, d)
  lapply(seq_along(at), function(i) {
    same <- which(rules$value[d] == rules$value[[at[[i]]]])
    rules$line[d[same[vapply(named[same], function(x) {
      all(x %in% tokens[[i]])
    }, NA)]]]
  })
}

# The opening of a stopped check's rule_check_stopped row.
partial_allow_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) "1 Allow rule" else
    sprintf("%d Allow rules", stop$found)
  sprintf(paste0(
    "This file has %s that not every reader may apply as written, such as ",
    "'%s'. For each one, the validator checks whether some readers allow a ",
    "path that others block."
  ), rules, query_parameter_render(query_parameter_cap(stop$value, 40L)))
}
