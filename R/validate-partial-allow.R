# disallow_tied_for_some and allow_opens_for_some: an Allow line that only some
# readers apply as written, such as `Allow /x` with no colon, so that they
# allow a path which a Disallow blocks for the others. The first is about a
# Disallow with the Allow's own pattern, on the Disallow's line; the second
# about a Disallow with another one, on the Allow's, where the first has
# nothing to say of that Allow.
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

# The characters of a pattern that every reader takes as they stand. An escape
# of a character that needs none (`%7E`) is not among them: Yandex's matcher
# compares it with the character.
partial_allow_plain <- paste0(
  "^(?:[]!&-;=?-Z\\[_a-z~]|%(?!2[DE]|3[0-9]|[46][1-9A-F]|5[0-9AF]|7[0-9AE])",
  "[0-9A-F]{2})*[$]?$"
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
# with a pattern that can match, in a file with a Disallow that some path may
# match too (partial_allow_meets()). One per group and canonical value, the
# first: a later one adds nothing to it for a reader that applies both.
partial_allow_candidates <- function(groups, raw_lines, inside) {
  rules <- groups$rules
  live <- grepl("^[/*]", rules$value)
  at <- which(live & rules$type == "allow")
  line <- rules$line[at]
  at <- at[!inside[line] | !partial_allow_standard(raw_lines[line], "allow")]
  at <- at[order(rules$line[at])]
  at <- at[!duplicated(paste(rules$group[at], rules$value[at], sep = "\n"))]
  head <- partial_allow_head(rules$value)
  at[partial_allow_meets_any(head[at],
                             head[live & rules$type == "disallow"])]
}

# What every path a pattern matches starts with: up to its first `*`, without a
# final `$`.
partial_allow_head <- function(value) {
  sub("[$]$", "", sub("[*].*$", "", value))
}

# Whether a path may start with `head` and with each of `others`.
partial_allow_meets <- function(head, others) {
  startsWith(others, head) | startsWith(rep(head, length(others)), others)
}

# Whether a path may start with each of `heads` and with one of `others`: what
# partial_allow_meets() says of every pair, looked up by length, as a file can
# hold thousands of both.
partial_allow_meets_any <- function(heads, others) {
  others <- unique(others)
  long <- nchar(heads, "bytes")
  other_long <- nchar(others, "bytes")
  out <- logical(length(heads))
  for (size in unique(other_long)) {
    own <- !out & long >= size
    out[own] <- substr(heads[own], 1L, size) %in% others[other_long == size]
  }
  for (size in unique(long[!out])) {
    own <- !out & long == size
    out[own] <- heads[own] %in% substr(others[other_long >= size], 1L, size)
  }
  out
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
  partial_allow_sendable(partial_allow_sent(wildcard_witness_paths(value)))
}

# The distinct `paths` a crawler sends as they are. url_safe_path() passes a dot
# segment that a query ends (`/.?x`), which a crawler resolves away.
partial_allow_sendable <- function(paths) {
  paths <- unique(paths)
  dots <- grepl("^[^?]*/([.]|%2[Ee]){1,2}[?]", paths, useBytes = TRUE)
  paths[!dots & url_safe_path("", paths)]
}

# The Disallows of its group that may block a path the own paths of the
# candidate `a` miss, as rows of `rules`: another pattern, a `*` in one of the
# two, and the Allow not the shorter one, with its `*` and `$` counted or not,
# as no reader then takes it. Read from `shape` (rule_length_shape()), with
# `star`, the rules that hold a `*`, added to it.
partial_allow_partners <- function(rules, a, shape) {
  d <- which(shape$live & rules$type == "disallow" &
               rules$group == rules$group[[a]] & (shape$star | shape$star[[a]]))
  d[rules$value[d] != rules$value[[a]] &
      (shape$full[d] <= shape$full[[a]] | shape$bare[d] <= shape$bare[[a]]) &
      partial_allow_meets(shape$head[[a]], shape$head[d])]
}

# `own`, the paths of each candidate of `at`, with those it and each of its
# `partners` (partial_allow_partners()) both match added, up to four a pair
# (rule_length_paths(), which builds them from the second rule; asked both ways
# round).
partial_allow_shared_paths <- function(rules, own, at, partners) {
  of <- rep(seq_along(at), lengths(partners))
  if (length(of) == 0L) {
    return(own)
  }
  pairs <- data.frame(allow = at[of],
                      disallow = unlist(partners, use.names = FALSE))
  swapped <- data.frame(disallow = pairs$allow, allow = pairs$disallow)
  more <- Map(c, rule_length_paths(rules, pairs),
              rule_length_paths(rules, swapped))
  by <- split(more, factor(of, seq_along(own)))
  Map(function(a, b) {
    b <- unique(as.character(unlist(b, use.names = FALSE)))
    unique(c(a, partial_allow_sendable(partial_allow_sent(b))))
  }, own, unname(by))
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
  if (reader == "rfc9309") {
    # Its adapter also weighs every other reading of RFC 9309 for each row,
    # which these answers do not need.
    shared <- lapply(bodies, rfc9309_body_context_v1)
    url <- paste0("https://example.com", path)
    target <- rfc9309_request_targets_v1(url)
    allowed <- logical(length(url))
    line <- integer(length(url))
    sets <- lapply(split(seq_along(url), paste(k, token)), function(at) {
      rfc9309_row_sets_v1(at, bodies[[k[[at[[1L]]]]]], target)
    })
    for (at in unlist(unname(sets), recursive = FALSE)) {
      found <- rfc9309_answers_at_p_v1(shared[[k[[at[[1L]]]]]], target[at],
                                       token[[at[[1L]]]])
      allowed[at] <- found$allow
      line[at] <- found$line
    }
    return(list(allowed = allowed, line = line))
  }
  validation_path_answers(reader, bodies[k], path, token)
}

# The two columns a check needs from run_batch_matcher_v1(), before the
# decision is turned into text and the report assembled. Keep its grouping
# and each reader's own batch, including body limits and line numbering.
validation_path_answers <- function(reader, bodies, path, token) {
  groups <- matcher_body_groups_v1(bodies)
  read <- switch(reader, google = google_evaluate_batch_v1,
                 bing = bing_evaluate_batch,
                 yandex = yandex_evaluate_checked_batch)
  found <- read(groups$distinct_bodies, groups$body_index, token,
                validation_path_targets(reader, path))
  list(allowed = found$url_decision, line = found$matched_line)
}

# These are paths we put after a fixed origin. For ASCII paths without a
# fragment, Bing and Yandex get exactly those bytes and Google the whole URL.
# Let the adapter's extractor handle anything else, including encoding marks.
validation_path_targets <- function(reader, path) {
  if (!anyNA(path) && all(startsWith(path, "/")) &&
      !any(grepl("[#\\x80-\\xff]", path, perl = TRUE, useBytes = TRUE))) {
    if (reader == "google") path <- paste0("https://example.com", path)
    return(lapply(path, charToRaw))
  }
  extract <- switch(reader, google = google_request_target_v1,
                    bing = bing_extract_request_target,
                    yandex = yandex_extract_request_target)
  lapply(paste0("https://example.com", path), matcher_target_bytes_v1, extract)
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
# Disallow line, one of `blocks`. The path that names the most crawlers wins,
# the first on a tie.
partial_allow_best <- function(rows, asks, side, applied, blocks) {
  best <- NULL
  for (own in split(rows, factor(asks$path[rows], unique(asks$path[rows])))) {
    for (line in intersect(blocks, asks$line[own][side[own] == "block"])) {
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

# A path or pattern in quotes, one over 60 bytes cut there and said to be.
partial_allow_shown <- function(x) {
  size <- nchar(x, "bytes")
  sprintf("'%s'%s", query_parameter_render(query_parameter_cap(x, 60L)),
          if (size > 60L) sprintf(" (%d bytes, cut here)", size) else "")
}

# The text of a disallow_tied_for_some row. `found`: partial_allow_best();
# `fix`: the sentence on what to write (partial_allow_fixes()), or "".
partial_allow_message <- function(asks, found, fix) {
  allow <- partial_allow_who(asks, found$allow)
  block <- partial_allow_who(asks, found$block)
  one <- length(found$lines) == 1L
  that <- if (one) "that Allow" else "those Allows"
  sprintf(
    paste0(
      "Readers disagree on the path %s: to some, the %s on %s %s the ",
      "pattern of this Disallow, and Allow wins ties (RFC 9309 section ",
      "2.2.2). %s %s the path by %s; %s %s not apply %s to it and %s it by ",
      "this Disallow.%s"
    ),
    partial_allow_shown(found$path),
    if (one) "Allow" else "Allows", joined_rule_lines(found$lines),
    if (one) "has" else "have",
    sub("^the", "The", allow$text), if (allow$many) "allow" else "allows",
    that, block$text, if (block$many) "do" else "does", that,
    if (block$many) "block" else "blocks", fix
  )
}

# The same for allow_opens_for_some. `value`: the pattern of the Disallow.
partial_opens_message <- function(asks, found, fix, value) {
  allow <- partial_allow_who(asks, found$allow)
  block <- partial_allow_who(asks, found$block)
  sprintf(
    paste0(
      "Readers disagree on the path %s: %s %s it by this Allow; %s %s not ",
      "apply this Allow to it and %s it by the Disallow on line %d (%s).%s"
    ),
    partial_allow_shown(found$path), allow$text,
    if (allow$many) "allow" else "allows",
    block$text, if (block$many) "do" else "does",
    if (block$many) "block" else "blocks", found$blocked,
    partial_allow_shown(value), fix
  )
}

# How to make the readers of each row of `hits` (partial_allow_best(), `of`
# their candidates) agree, "" where no edit is known to. The Allow as every
# reader reads one is offered only where:
# - `advise`: the file fits the window of 512,000 bytes read as Google and
#   Bing, and still does with the line rewritten, so no edit moves what they
#   read;
# - the Allow and the Disallow are in one group, and every reader puts the
#   User-agent lines in Google's groups, so the edit moves no line to another
#   group;
# - both the Allow's bytes and the Disallow say one thing to every reader: no
#   NUL, invalid UTF-8 or cut line, and a standard Disallow;
# - every matcher the row names then allows the path, asked of the two lines.
#   The Disallow, or the Allow where that wins, already outranks every other
#   rule there.
# The other way out, to delete the Allow, is offered where the readers that go
# by it then block the path too (partial_allow_dropped()).
# `this`: the row is on the Allow's own line.
partial_allow_fixes <- function(doc, at, asks, of, hits, advise,
                                this = FALSE) {
  rules <- doc$groups$rules
  n <- length(hits)
  out <- character(n)
  if (isTRUE(doc$groups$bing_bare)) {
    return(rep(paste0(" ", bing_bare_note), n))
  }
  line <- rules$line[at[of]]
  blocked <- vapply(hits, `[[`, 0L, "blocked")
  value <- partial_allow_sent(rules$value[at[of]])
  whole <- vapply(doc$raw_lines[line], function(bytes) {
    length(bytes) < google_body_line_bytes && !any(bytes == as.raw(0L)) &&
      validation_utf8_line(bytes)
  }, NA)
  grows <- nchar("Allow: ") + nchar(value, "bytes") -
    lengths(doc$raw_lines[line])
  index <- grepl("index.htm", value, fixed = TRUE)
  out[index] <- paste0(" ", index_edit_note)
  fits <- advise & !index & length(doc$bytes) + grows <= google_body_limit() &
    whole & nchar(value, "bytes") <= 60L &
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
  which <- if (this) "this line" else paste("line", line[k])
  lines <- if (this) "it" else
    vapply(hits[k], function(x) joined_rule_lines(x$lines), "")
  out[k] <- sprintf(
    " To open it for all of them, write %s as `Allow: %s`%s.", which, value[k],
    ifelse(partial_allow_dropped(doc, asks, hits[k]),
           sprintf("; if not, delete %s", lines), "")
  )
  out
}

# Whether, for each of `hits`, the crawlers its row names as allowing the path
# are blocked once its Allow lines are gone from the file. Only the lines that
# make groups and rules, and the blank ones, are read again: a file can hold
# any number of others.
partial_allow_dropped <- function(doc, asks, hits) {
  kept <- sort(c(doc$groups$agents$line, doc$groups$rules$line,
                 which(lengths(doc$raw_lines) == 0L)))
  bodies <- lapply(hits, function(x) {
    as.raw(unlist(lapply(doc$raw_lines[setdiff(kept, x$lines)], c,
                         charToRaw("\n"))))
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

# The rows of both codes, a data frame of `line`, `code`, `directive` and
# `message`: one per Disallow, then one per Allow, each in the order of the
# Allows. `readings`: a function returning rule_readings(), called only where a
# file has a candidate. `skip`: Disallow lines whose tie another row already
# speaks for; `regular`: Allow lines that are no plain pattern (#282).
# `budget` (1.5e9 by default, about three seconds) bounds the matchers' work,
# partial_allow_cost() per candidate, taken in line order; the first that does
# not fit ends the check, and the "stopped" attribute then holds slash_stop()'s
# counts.
partial_allow_diagnostics <- function(doc, readings, skip = integer(),
                                      regular = integer(), budget = NULL) {
  groups <- doc$groups
  rules <- groups$rules
  at <- partial_allow_candidates(groups, doc$raw_lines, doc$inside)
  at <- at[!rules$line[at] %in% regular]
  tokens <- partial_allow_tokens(groups, at)
  at <- at[lengths(tokens) > 0L]
  if (length(at) == 0L) {
    return(NULL)
  }
  tokens <- tokens[lengths(tokens) > 0L]
  if (is.null(budget)) {
    budget <- 1.5e9
  }
  taken <- partial_allow_take(rules, at, tokens, budget)
  fits <- seq_along(taken$paths)
  paths <- partial_allow_shared_paths(rules, taken$paths, at[fits],
                                      taken$partners)
  # A pattern can have no path a crawler sends: a stray `%`, a dot segment.
  out <- if (any(lengths(paths) > 0L)) {
    partial_allow_rows(doc, at[fits], tokens[fits], paths, readings, skip)
  } else {
    data.frame(line = integer(), message = character())
  }
  attr(out, "stopped") <- slash_stop(rules, at, length(fits))
  out
}

# The candidates of `at` that fit `budget`, in order: `paths`
# (partial_allow_paths()) and `partners` (partial_allow_partners()) of each.
# Nothing is worked out for those after the first that does not fit.
partial_allow_take <- function(rules, at, tokens, budget) {
  shape <- rule_length_shape(rules)
  shape$star <- grepl("*", rules$value, fixed = TRUE)
  cost <- partial_allow_cost(rules$value)
  out <- list(paths = list(), partners = list())
  for (i in seq_along(at)) {
    paths <- partial_allow_paths(rules$value[[at[[i]]]])
    partners <- partial_allow_partners(rules, at[[i]], shape)
    budget <- budget - cost(paths, length(partners), length(tokens[[i]]))
    if (budget < 0) {
      break
    }
    out$paths[[i]] <- paths
    out$partners[[i]] <- partners
  }
  out
}

# The names the crawlers of each candidate's group are asked as.
partial_allow_tokens <- function(groups, at) {
  group <- groups$rules$group[at]
  ids <- unique(group)
  lapply(ids, rule_length_tokens, agents = groups$agents)[match(group, ids)]
}

# What the check costs for one candidate, in the units of
# user_agent_near_miss_rule_cost(), as a function of its `paths`, how many
# `partners` it has, which give it four paths each and cost 1e6 to build, and
# how many `crawlers` its group names. Every rule of the file (`value`) is read
# for each path, reader and crawler; the RFC 9309 matcher, which matches in R,
# reads three paths, and the file once more for the advice, at 1.5e5 a rule and
# 3.5e4 for each `*` and escape in one (measured 2026-12-25 on 10 to 1,000
# rules, and on one rule of 1,500 escapes or 4,500 `*`).
partial_allow_cost <- function(value) {
  charge <- lapply(c(google = "google", bing = "bing", yandex = "yandex"),
                   function(kind) {
                     cost <- user_agent_near_miss_rule_cost(value, kind)
                     c(sum(cost$once), sum(cost$each))
                   })
  longest <- max(nchar(value, "bytes"))
  marks <- sum(nchar(gsub("[^*%]", "", value, useBytes = TRUE), "bytes"))
  slow <- 1.5e5 * length(value) + 3.5e4 * marks
  own <- lengths(rule_length_crawlers)
  function(paths, partners, crawlers) {
    # A path both rules match is about as long as the two of them.
    size <- max(0L, nchar(paths, "bytes")) + (partners > 0L) * longest
    count <- length(paths) + 4 * partners
    ask <- function(kind, crawlers) {
      count * crawlers * (charge[[kind]][[1L]] + charge[[kind]][[2L]] * size)
    }
    ask("google", crawlers) + ask("bing", own[["bing"]]) +
      ask("yandex", own[["yandex"]]) + 1e6 * partners +
      (min(count, 3) + 1) * crawlers * slow
  }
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
  by <- split(seq_len(nrow(asks)), factor(asks$of, seq_along(at)))
  best <- function(blocks, side) {
    unname(Map(partial_allow_best, by, blocks = blocks,
               MoreArgs = list(asks = asks, side = side, applied = applied)))
  }
  blocks <- partial_allow_blocks(doc$groups, at)
  tied <- best(lapply(blocks$tied, setdiff, skip), side)
  # A row on the Allow's line speaks of that line alone.
  other <- side == "allow" & asks$line != rules$line[at[asks$of]]
  opens <- best(blocks$other, replace(side, which(other), ""))
  opens[lengths(tied) > 0L] <- list(NULL)
  rbind(partial_allow_tied_rows(doc, at, asks, tied),
        partial_allow_opens_rows(doc, at, asks, opens))
}

# The rows of disallow_tied_for_some for `hits`, by candidate
# (partial_allow_best(), NULL for none): one per Disallow, its first.
partial_allow_tied_rows <- function(doc, at, asks, hits) {
  of <- which(lengths(hits) > 0L)
  of <- of[!duplicated(vapply(hits[of], `[[`, 0L, "blocked"))]
  hits <- hits[of]
  fixes <- partial_allow_fixes(doc, at, asks, of, hits, !doc$over_window)
  partial_allow_frame(
    vapply(hits, `[[`, 0L, "blocked"), "disallow_tied_for_some", "disallow",
    Map(partial_allow_message, found = hits, fix = fixes,
        MoreArgs = list(asks = asks))
  )
}

# Those of allow_opens_for_some.
partial_allow_opens_rows <- function(doc, at, asks, hits) {
  rules <- doc$groups$rules
  of <- which(lengths(hits) > 0L)
  hits <- hits[of]
  fixes <- partial_allow_fixes(doc, at, asks, of, hits, !doc$over_window,
                               this = TRUE)
  blocked <- vapply(hits, `[[`, 0L, "blocked")
  partial_allow_frame(
    rules$line[at[of]], "allow_opens_for_some", "allow",
    Map(partial_opens_message, found = hits, fix = fixes,
        value = rules$value[match(blocked, rules$line)],
        MoreArgs = list(asks = asks))
  )
}

partial_allow_frame <- function(line, code, directive, message) {
  n <- length(line)
  data.frame(line = line, code = rep(code, n), directive = rep(directive, n),
             message = as.character(message), stringsAsFactors = FALSE)
}

# For each candidate the Disallow lines a row may be about, those with its
# pattern (`tied`) and with another (`other`), in a group that names no crawler
# the Allow's does not. A row speaks for every crawler of the Allow's group,
# and one that follows other groups skips the Allow for that reason, not for
# how it is written.
partial_allow_blocks <- function(groups, at) {
  rules <- groups$rules
  agents <- groups$agents
  name <- ifelse(nzchar(agents$key), agents$key, agents$uncut)
  name[agents$global] <- "*"
  names <- split(name, factor(agents$group, seq_len(max(rules$group))))
  d <- which(rules$type == "disallow")
  ids <- unique(rules$group[d])
  shared <- lapply(at, function(a) {
    own <- names[[rules$group[[a]]]]
    d[rules$group[d] %in% ids[vapply(names[ids], function(x) {
      all(x %in% own)
    }, NA)]]
  })
  pick <- function(tied) {
    Map(function(a, d) {
      rules$line[d[(rules$value[d] == rules$value[[a]]) == tied]]
    }, at, shared)
  }
  list(tied = pick(TRUE), other = pick(FALSE))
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
