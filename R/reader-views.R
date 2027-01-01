# Reader views: how each reader reads a robots.txt body, from its own parse.
#
# The validator has one source for it, engine_views(): a function of the reader,
# made once per body, that parses the body once per reader and only when asked.
# One question about other bytes gets views of its own: a document whose empty
# User-agent lines have a value (orphan_rule_messages()). Two tokens' selection
# from one Yandex parse is asked of the parser itself (own_bing_lines()). A
# reader is "bing" (any token but Bing's crawlers'), "bingbot", "adidxbot",
# "yandex" or "rfc9309". Google's reading is not here: it is the Google body
# reading (R/google-body.R), which the validator's groups start from, and a view
# says how another reader puts Google's rule lines in groups.
# robots_compare_documents() does not use the views: it keeps
# parse_inventory_v1(), whose rows hold every raw value.

# The views of `bytes`, as a function of the reader; engine_view() says what
# each holds. `rule_lines`: the lines Google reads as a rule in a group.
# `raw_lines`: the bytes of each line, split only if a caller needs them.
engine_views <- function(bytes, rule_lines,
                         raw_lines = google_body_split(bytes)) {
  seen <- new.env(parent = emptyenv())
  function(reader) {
    if (is.null(seen[[reader]])) {
      assign(reader, engine_view(bytes, reader, rule_lines, raw_lines),
             envir = seen)
    }
    seen[[reader]]
  }
}

# One reader's view, an environment whose parts are each worked out once, when
# first read, so that a caller of one part pays for no other:
# - `native`: its parse (native_read()).
# - `kinds`: by line, how Bing's matcher reads it (bing_inventory_kinds());
#   NULL for a body its parser refuses and for a reader that is not Bing's.
# - `agent_line`, `agent_group`: the lines it reads as User-agent and the
#   group it puts each in.
# - `rule_group`: for each of `rule_lines`, the group it puts the line in; NA
#   where it reads no rule there or the rule belongs to no group.
# - `bare`: bing_bare_lines(), for a reader that is Bing's.
# - `grouping`: the group parts as the parse gives them, which the ones above
#   and below are taken from.
# - `ends`: by line, whether a line ends a run of User-agent lines there.
# - `crawlers`: a data frame of `key`, a crawler's name in ASCII lower case
#   or `*` for one no group names, and `group`, a group its rules come from,
#   in group order, as validation_token_expander() needs.
#   Bing's and Yandex's own crawlers are selected by their matcher. A value no
#   crawler has as its name (`Foo web`) is left out.
# - `known`: the names that never fall back to `*`.
engine_view <- function(bytes, reader, rule_lines, raw_lines) {
  view <- new.env(parent = emptyenv())
  add <- function(part, value) delayedAssign(part, value, assign.env = view)
  add("native", native_read(bytes, reader))
  add("kinds", if (reader %in% c("bing", names(bing_crawler_labels))) {
    bing_inventory_kinds(view$native, raw_lines)
  })
  add("bare", bing_bare_lines(view$native, raw_lines))
  add("grouping", if (identical(reader, "rfc9309")) {
    rfc9309_view_groups(view$native)
  } else {
    native_view_groups(view$native, reader)
  })
  lapply(c("agent_line", "agent_group", "crawlers", "known"), function(part) {
    add(part, view$grouping[[part]])
  })
  add("rule_group",
      view$grouping$rule_group[match(rule_lines, view$grouping$rule_line)])
  add("ends", if (identical(reader, "rfc9309")) {
    # A rule it can't read has no effect of its own, but ends a run (#136).
    seq_along(raw_lines) %in% c(view$grouping$rule_line, view$native$refused)
  } else if (identical(reader, "yandex")) {
    # Every other line ends a run, a blank one among them.
    !seq_along(raw_lines) %in% view$agent_line
  } else {
    view$kinds %in% c("rule", "end")
  })
  view
}

# The groups of the RFC 9309 matcher's reading `native`
# (rfc9309_matcher_lines()), as the parts of engine_view() they give, with
# `rule_line` and `rule_group`, its rule lines and the group of each.
rfc9309_view_groups <- function(native) {
  names <- lapply(native$groups, `[[`, "agents")
  agent_group <- rep(seq_along(names), lengths(names))
  key <- ascii_lower(as.character(unlist(names)))
  held <- lapply(native$groups, function(group) {
    vapply(group$rules, `[[`, 0L, "line")
  })
  list(
    agent_line = native$agents, agent_group = agent_group,
    rule_line = as.integer(unlist(held)),
    rule_group = rep(seq_along(held), lengths(held)),
    crawlers = view_crawlers(key, agent_group), known = unique(key[key != "*"])
  )
}

# The same for a vendored core's parse `native` for `reader`.
native_view_groups <- function(native, reader) {
  own <- ascii_lower(if (reader == "yandex") {
    yandex_supported_profiles_v1()$accepted_token
  } else {
    names(bing_crawler_labels)
  })
  agent_line <- as.integer(unlist(native$groups$agent_lines))
  agent_group <- rep(as.integer(native$groups$group_id),
                     lengths(native$groups$agent_lines))
  # A body its parser refuses holds no group.
  selected <- native$selected
  tokens <- native_tokens(reader)[seq_along(selected)]
  key <- rep(ifelse(tokens == engine_no_crawler, "*", ascii_lower(tokens)),
             lengths(selected))
  group <- as.integer(native$groups$group_id[
    match(unlist(selected), native$groups$line)
  ])
  if (reader %in% c("bing", "yandex")) {
    names <- engine_names(unlist(native$groups$group_agents,
                                 recursive = FALSE))
    named <- !is.na(names) & !names %in% own
    key <- c(key, names[named])
    group <- c(group, agent_group[named])
  }
  if (reader == "yandex") {
    # A User-agent line with no name that joins no run takes the rules after
    # it from every group: a run of its own, group 0.
    empty <- setdiff(yandex_agent_lines(native), agent_line)
    by_line <- order(c(agent_line, empty))
    agent_group <- c(agent_group, integer(length(empty)))[by_line]
    agent_line <- c(agent_line, empty)[by_line]
  }
  list(
    agent_line = agent_line, agent_group = agent_group,
    rule_line = native$rules$line, rule_group = native$rules$group_id,
    crawlers = view_crawlers(key, group),
    known = unique(c(key[key != "*"], own))
  )
}

# The `crawlers` of a view: each name of `key` with its `group`, once, in
# group order.
view_crawlers <- function(key, group) {
  unique(data.frame(key = key, group = group)[order(group), , drop = FALSE])
}

# One reader's parse of `bytes`: a vendored core's, with the groups it selects
# for native_tokens() and, from Bing's, the `reading` it is of, or the RFC 9309
# matcher's (rfc9309_matcher_lines()).
native_read <- function(bytes, reader) {
  if (identical(reader, "rfc9309")) {
    return(rfc9309_matcher_lines(bytes))
  }
  tokens <- native_tokens(reader)
  if (identical(reader, "yandex")) {
    return(yandex_parse_inventory(list(bytes), tokens)[[1L]])
  }
  c(bing_parse_inventory(list(bytes), tokens)[[1L]],
    reading = bing_token_reading(tokens))
}

# The tokens each native_read() selects groups for. A name no file holds
# selects what every unnamed crawler follows.
native_tokens <- function(reader) {
  switch(reader,
         yandex = c(yandex_supported_profiles_v1()$accepted_token,
                    engine_no_crawler),
         bing = engine_no_crawler, reader)
}

engine_no_crawler <- "robotstxtr-no-such-crawler"

# Each raw User-agent value as a crawler's name in ASCII lower case; NA for one
# that is none (`*`, `Foo web`, `bingbot/2.0`).
engine_names <- function(values) {
  out <- rep(NA_character_, length(values))
  text <- !vapply(values, function(x) any(x == as.raw(0L)), NA)
  out[text] <- vapply(values[text], rawToChar, "")
  out[!grepl("^[A-Za-z_-]+$", out, perl = TRUE, useBytes = TRUE)] <- NA
  ascii_lower(out)
}

# The readers whose groups a claim about every reader is checked against.
engine_readers <- function(groups) {
  c("bing", names(groups$bing_crawlers), "yandex", "rfc9309")
}

# How Bing's crawlers read the body where they differ from any other token: a
# list of their own parses in `views` (engine_views()), `bingbot` and
# `adidxbot`; NULL where both hold the groups and rules every token gets, or
# where Bing's parser refuses the body.
bing_crawler_inventories <- function(views) {
  out <- bing_crawler_reads(views)
  parts <- c("groups", "rules")
  canonical <- views("bing")$native[parts]
  same <- vapply(out, function(own) identical(own[parts], canonical), NA)
  if (all(same)) NULL else out
}

# The parses of Bingbot and AdIdxBot, the two Bing crawlers the package
# records, whether or not they differ.
bing_crawler_reads <- function(views) {
  lapply(stats::setNames(nm = names(bing_crawler_labels)), function(reader) {
    views(reader)$native
  })
}

# The bytes that may follow the name of each of Bing's crawlers in a User-agent
# value that still names it, whatever comes after them: a dot or a digit for
# both (`bingbot2`, `adidxbot.x`; robotstxtbing 0.5.0, #127), and for Bingbot
# also `/`, a space or `*` (`bingbot/2.0`; rule B2, robotstxtbing 0.2.0,
# ROBO-mtjcdmjm). By reading (bing_token_reading()).
bing_name_suffixes <- list(bingbot = charToRaw("/ *.0123456789"),
                           adidxbot = charToRaw(".0123456789"))

# Which of Bing's crawlers the User-agent value `value` (raw) names, as its
# reading (bing_token_reading()): a name in any ASCII case, alone or followed
# by one of its bing_name_suffixes. "canonical" for any other value, `*` among
# them.
bing_agent_reading <- function(value) {
  low <- ascii_lower_raw_v1(value)
  for (reading in names(bing_name_suffixes)) {
    if (bing_value_names(low, reading)) {
      return(reading)
    }
  }
  "canonical"
}

# Whether the lower-case User-agent value `low` (raw) is the name `reading`,
# alone or followed by one of its bing_name_suffixes.
bing_value_names <- function(low, reading) {
  name <- charToRaw(reading)
  n <- length(name)
  if (length(low) < n || !identical(low[seq_len(n)], name)) {
    return(FALSE)
  }
  length(low) == n || low[[n + 1L]] %in% bing_name_suffixes[[reading]]
}

# How the package's Bing matcher reads each line of `raw_lines` (Google's
# lines; since robotstxtbing 0.2.0 a lone CR ends a line there too,
# ROBO-gwmdrbrv), from its own parse of them, `native` (an element of
# bing_parse_inventory(), in that crawler's reading): "agent" (User-agent),
# "rule" (Allow or Disallow), "end" (any other name: Sitemap, Crawl-delay or
# an unknown field, which ends a stacked run), "malformed" (an empty name, or
# a byte outside ASCII in the name; a byte-order mark is never stripped, so
# one leading line 1 makes it malformed), one of bing_colonless_kinds() for a
# line with no colon, and "blank" for a line the parse does not list (nothing
# but spaces and tabs before the first `#`). NULL where the parser refuses
# the body at a limit.
bing_inventory_kinds <- function(native, raw_lines) {
  if (is.null(native$groups)) {
    return(NULL)
  }
  kinds <- rep("blank", length(raw_lines))
  kinds[unlist(native$groups$agent_lines)] <- "agent"
  kinds[native$rules$line] <- "rule"
  other <- native$other_lines
  # A User-agent line with no value opens no group. A bare one can end
  # Bingbot's star group. The rule group records that distinction.
  kinds[other$line] <- ifelse(other$type == "user_agent", "agent", "end")
  diagnosed <- function(codes) {
    native$diagnostics$line[native$diagnostics$code %in% codes]
  }
  # The diagnostics are the same in every reading, so a line that Bing's
  # crawlers obey (`Allow\u00ba: /x`) keeps the kind above.
  read <- c(unlist(native$groups$agent_lines), native$rules$line)
  kinds[setdiff(diagnosed(c("empty_field_name", "non_ascii_field_name")),
                read)] <- "malformed"
  bare <- other$line %in% diagnosed("missing_colon")
  kinds[other$line[bare]] <- bing_colonless_kinds(other$name_raw[bare])
  kinds
}

# The empty User-agent lines at which a change of the line above can end a `*`
# group for Bingbot, or no longer end it: nothing follows the colon, not even a
# space or a comment, the group above names only `*`, and a rule follows. Such a
# line ends the group where the line above it, blank and comment lines aside, is
# a rule of the group with a value (access_grouping.cpp). As `line`; `record`,
# every line that is not blank, in order; and `rule`, by line, whether it is
# such a rule. `native` is Bingbot's own parse of `raw_lines`. With `all`, also
# those that no rule follows.
bing_bare_lines <- function(native, raw_lines, all = FALSE) {
  groups <- native$groups
  rules <- native$rules
  other <- native$other_lines
  none <- list(line = integer(), record = integer(), rule = logical())
  at <- other$line[other$type == "user_agent"]
  at <- at[vapply(raw_lines[at], bing_bare_agent, NA)]
  if (is.null(groups) || length(at) == 0L) {
    return(none)
  }
  star <- vapply(groups$group_agents, function(names) {
    all(vapply(names, identical, NA, as.raw(0x2a)))
  }, NA)
  agent_line <- as.integer(unlist(groups$agent_lines))
  above <- rep(star, lengths(groups$agent_lines))[order(agent_line)]
  agent_line <- sort(agent_line)
  i <- findInterval(at, agent_line)
  reach <- c(agent_line, Inf)[i + 1L]
  after <- c(sort(rules$line), Inf)[findInterval(at, sort(rules$line)) + 1L]
  rule <- logical(length(raw_lines))
  rule[rules$line[lengths(rules$value_raw) > 0L &
                    rules$group_id %in% groups$group_id[star]]] <- TRUE
  list(line = at[c(FALSE, above)[i + 1L] & (all | after < reach)],
       record = sort(c(agent_line, rules$line, other$line)), rule = rule)
}

# Whether a line has the field name User-agent, spelled as it should be, and
# nothing after its colon.
bing_bare_agent <- function(bytes) {
  n <- length(bytes)
  n > 0L && !any(bytes == as.raw(0)) &&
    grepl("^[ \t]*user-agent[ \t]*:$", rawToChar(bytes), ignore.case = TRUE,
          perl = TRUE, useBytes = TRUE)
}

# The line directly above each of `bare` (bing_bare_lines()), or 0; with `n`,
# the one that many lines further up. Blank and comment lines aside.
bing_bare_above <- function(bare, record = bare$record, n = 0L) {
  i <- findInterval(bare$line - 1L, record) - n
  c(0L, record)[pmax(i, 0L) + 1L]
}

# The lines of `bare` (bing_bare_lines()) that end a group.
bing_bare_ends <- function(bare) {
  bare$line[c(FALSE, bare$rule)[bing_bare_above(bare) + 1L]]
}

# Whether the line `at` is what makes an empty User-agent line below it end a
# `*` group for Bingbot, or keeps it from that (bing_bare_lines()), so that
# without the line the rules further down would be in another group. With
# `kept`, whether an empty `Allow:` in its place would change that; with
# `together`, whether deleting all of `at` would.
bing_bare_moves <- function(views, at, kept = FALSE, together = FALSE) {
  bare <- views("bingbot")$bare
  if (length(bare$line) == 0L || length(at) == 0L) {
    return(logical(length(at)))
  }
  ends <- function(line) c(FALSE, bare$rule)[line + 1L]
  above <- bing_bare_above(bare)
  if (!together) {
    left <- if (kept) FALSE else ends(bing_bare_above(bare, n = 1L))
    return(at %in% above[ends(above) != left])
  }
  left <- bing_bare_above(bare, bare$record[!bare$record %in% at])
  i <- findInterval(at, bare$line) + 1L
  moved <- c(ends(above) != ends(left), FALSE)[i]
  moved & at > c(left, Inf)[i]
}

# What a line with no colon does to a stacked run on Bing (rule 2a,
# design/robotstxtbing-integration-v6-spec.md section 4); its parser reports the
# missing colon, not that effect. By its first word, up to a space or tab, in
# any ASCII case:
# - `Crawl-delay` or no field name: the line ends the run when another word
#   follows ("end": `Crawl-delay 5`, `Foo bar`). Alone, the line is read
#   through: "word" for no field name, as Bing's tester read `Foobar` in two
#   captures, "malformed" for `Crawl-delay`, which no capture covers.
# - Another field name: read through as malformed, with or without more words,
#   "no_colon_disallow" for Disallow, for which stack_break_lines() names the
#   similar line Bing's tester was seen to end a stacked run at, and
#   "malformed" for the others. The captured Disallow shape
#   (`Disallow /sn-disallow-own`: the name, one space, one path) has no kind of
#   its own: Google reads it as a rule, which ends the run there, so no stack
#   warning reaches it.
# `text` is each line as the parser names it (trimmed, no comment).
bing_colonless_kinds <- function(text) {
  known <- c("user-agent" = "malformed", allow = "malformed",
             sitemap = "malformed", disallow = "no_colon_disallow")
  end <- vapply(text, function(b) {
    match(TRUE, b %in% as.raw(c(0x20, 0x09)), nomatch = 0L)
  }, 0L, USE.NAMES = FALSE)
  word <- vapply(seq_along(text), function(k) {
    b <- text[[k]]
    if (end[[k]] > 0L) b <- b[seq_len(end[[k]] - 1L)]
    # A NUL or non-ASCII byte is in no field name.
    if (any(b == as.raw(0L) | b >= as.raw(0x80))) "" else rawToChar(b)
  }, "")
  # Folded in one call, as one for each line is slow (#218).
  word <- ascii_lower(word)
  kinds <- ifelse(word == "crawl-delay", "malformed", "word")
  kinds[end > 0L] <- "end"
  is_known <- word %in% names(known)
  kinds[is_known] <- known[word[is_known]]
  kinds
}

# The lines Yandex reads as User-agent, from its own parse `native`: those of
# its groups, and those with no value, which it only diagnoses. A Google typo
# (`Useragent`), a longer key (`User-agent foo:`) and a line with no colon
# are no User-agent lines to Yandex (ROBO-qezwufjc).
yandex_agent_lines <- function(native) {
  found <- native$diagnostics
  c(as.integer(unlist(native$groups$agent_lines)),
    found$line[found$code == "empty_user_agent"])
}

# The lines Yandex reads as malformed, from its own parse `native` of
# `raw_lines`, and which of them it `skips`, as if they were not there: those
# with no colon (ydx-parser-missing-colon, 2026-07-17). The others start with a
# colon, or have their only one in a comment; no capture shows them between two
# User-agent lines (stack_break_lines()).
yandex_malformed_lines <- function(native, raw_lines) {
  found <- native$diagnostics
  at <- found$line[found$code == "malformed_line"]
  colon <- vapply(raw_lines[at], function(bytes) {
    any(bytes == as.raw(0x3a))
  }, NA)
  data.frame(line = at, skips = !colon)
}

# The RFC 9309 matcher's lines under its reading `p`, from its own line and
# group stages, as it holds them: the numbers of the User-agent lines (exact
# keys with a colon; such a line opens or joins a group unless its value is
# skipped), the records of the rules, which carry their line, its groups with
# every rule, the rules before any group (`outside`), and the numbers of the
# rules it can't read (`refused`). `p` reads every `$` as the end of the URL,
# so a pattern with literal text after one matches nothing and is left out of
# the rules.
rfc9309_matcher_lines <- function(bytes) {
  p <- rfc9309_reading_p_v1()
  lines <- rfc9309_stage_lines_v1(rfc9309_window_v1(bytes), p)
  found <- rfc9309_group_lines_v1(rfc9309_preparse_v1(lines), lines$malformed,
                                  p)
  records <- Map(
    function(type, line, pattern) {
      list(type = type, line = line, pattern = charToRaw(pattern))
    },
    ifelse(found$allow, "allow", "disallow"), found$line,
    rfc9309_pattern_text_v1(found$key), USE.NAMES = FALSE
  )
  group <- seq_len(max(found$agent_group, 0L))
  by_group <- function(what, of) unname(split(what, factor(of, group)))
  groups <- Map(
    function(agents, rules) list(agents = agents, rules = rules),
    by_group(found$agents, found$agent_group),
    by_group(records, found$rule_group)
  )
  # A literal after the first `$`, found in one pass.
  used <- found$rule_group > 0L & nzchar(found$key) &
    !rfc9309_has_v1("^[^$]*+[$][*$]*+[^*$]", found$key)
  list(agents = found$agent_line, rules = records[used], groups = groups,
       outside = records[found$rule_group == 0L], refused = found$refused)
}

# Whether deleting each line `at` would join two groups for a reader other
# than Google: the line is the only one that ends the run of User-agent lines
# before it there. With `kept`, whether an empty `Allow:` in its place would
# part a group there, where the line ends none. Also, for either, whether an
# empty User-agent line below would end a group then and not now, or the other
# way around (bing_bare_moves()).
engine_joins <- function(groups, views, at, kept = FALSE) {
  joins <- logical(length(at))
  for (reader in engine_readers(groups)) {
    view <- views(reader)
    before <- findInterval(at, view$agent_line)
    i <- which((kept | view$ends[at]) & before > 0L &
                 before < length(view$agent_line))
    a <- before[i]
    same <- view$agent_group[a] == view$agent_group[a + 1L]
    count <- cumsum(view$ends)
    joins[i] <- joins[i] | if (kept) same else {
      !same &
        count[view$agent_line[a + 1L]] - count[view$agent_line[a]] == 1L
    }
  }
  joins | bing_bare_moves(views, at, kept)
}

# A function of `gone`, some lines, that gives whether the User-agent lines
# around each of them would share a group, for Google or another reader, once
# all of them are deleted: no other line between them ends their run (#131).
engine_joins_without <- function(groups, views) {
  joins <- function(agent_line, agent_group, ends) {
    agent_line <- as.numeric(agent_line)
    left <- cumsum(ends)
    function(gone) {
      before <- find_sorted_interval(gone, agent_line)
      own <- before[ends[gone] & !duplicated(gone)]
      runs <- unique(before)
      taken <- tabulate(match(own, runs), length(runs))[match(before, runs)]
      before[before == 0L | before == length(agent_line)] <- NA
      ended <- left[agent_line[before + 1L]] - left[agent_line[before]]
      joined <- agent_group[before] != agent_group[before + 1L] &
        ended == taken
      !is.na(joined) & joined
    }
  }
  agents <- groups$agents
  google <- logical(max(agents$line, groups$rules$line, 0L))
  google[groups$rules$line] <- TRUE
  each <- c(
    list(joins(agents$line, agents$group, google)),
    lapply(engine_readers(groups), function(reader) {
      view <- views(reader)
      joins(view$agent_line, view$agent_group, view$ends)
    })
  )
  function(gone) {
    Reduce(`|`, lapply(each, function(one) one(gone)), logical(length(gone)))
  }
}

# What the row of each idle rule, on the lines `at`, adds where a reader who
# deletes all of them, and the lines `others` that their own rows say to
# delete, would join two groups, or where it would change what an empty
# User-agent line does for Bingbot; "" elsewhere, also where both groups name
# the same crawlers, which get the rules of both either way.
idle_rule_keep_note <- function(groups, views, at, others = integer()) {
  joins <- engine_joins_without(groups, views)(c(at, others))[seq_along(at)]
  joins[joins] <- !groups_named_alike(groups, views, at[joins])
  swap <- !engine_joins(groups, views, at, kept = TRUE)
  bare <- bing_bare_moves(views, c(at, others), together = TRUE)[seq_along(at)]
  note <- ifelse(joins, paste0(
    " Keep the line", ifelse(swap, ", or put an empty `Allow:` in its place",
                             ""),
    ": without a rule here, the User-agent lines of its group would join the ",
    "next group (RFC 9309 section 2.2.1)."
  ), "")
  note[bare] <- paste0(
    " Keep the line: for Bingbot, the empty User-agent line below ends this ",
    "group only if a rule with a value stands directly above it."
  )
  note
}

# Whether the groups before and after each line `at` name the same crawlers,
# for every reader.
groups_named_alike <- function(groups, views, at) {
  if (length(at) == 0L) {
    return(logical())
  }
  agents <- groups$agents
  # By their bytes: a value that is not valid UTF-8 is no text to chartr().
  value <- ascii_case_bytes(agents$value, "A")
  names <- vapply(split(value, agents$group), function(x) {
    paste(sort(unique(x), method = "radix"), collapse = "\n")
  }, "")
  before <- findInterval(at, agents$line)
  side <- function(i) names[as.character(agents$group[i])]
  inside <- before > 0L & before < nrow(agents)
  inside[inside] <- side(before[inside]) == side(before[inside] + 1L)
  inside & engine_parts_alike(groups, views, at)
}

# Whether every reader has, around each line `at`, the same two User-agent
# lines as Google, in two groups.
engine_parts_alike <- function(groups, views, at) {
  around <- function(line, group) {
    i <- findInterval(at, line) + 1L
    paste(c(NA, line)[i], c(line, NA)[i], c(NA, group)[i] != c(group, NA)[i])
  }
  google <- around(groups$agents$line, groups$agents$group)
  alike <- vapply(engine_readers(groups), function(reader) {
    view <- views(reader)
    around(view$agent_line, view$agent_group) == google
  }, logical(length(at)))
  rowSums(!matrix(alike, nrow = length(at))) == 0L
}

# Which of Google's groups a User-agent line follows elsewhere: for each row
# of `groups$agents`, whether the crawler it names for Google follows, there,
# the rules of that group a reader reads ("all", "some", "none"; NA where it
# reads none), as a list: `bing`, `bingbot` (the same, but for a `*` line
# what Bingbot follows where no line names it) and `yandex`; and `bing_reads`
# and `yandex_reads`, whether they read the line as User-agent. A value no
# crawler has as its name (`Foo web`) goes by the group of its own lines.
engine_reach <- function(groups, views) {
  agents <- groups$agents
  key <- ifelse(agents$global, "*", agents$key)
  reach <- function(reader, at, named = key[at]) {
    view <- views(reader)
    # A refused Bing parse has no rule_group vector, even when Google
    # has rules. Keep NULL in the view for callers distinguishing refusal.
    if (is.null(view$rule_group)) {
      return(data.frame(rules = rep(NA_character_, length(at)),
                        reads = logical(length(at))))
    }
    followed <- engine_followed(groups, view, named)
    pairs <- unique(data.frame(google = groups$rules$group,
                               own = view$rule_group))
    pairs <- pairs[!is.na(pairs$own), , drop = FALSE]
    by_group <- split(pairs$own, factor(pairs$google,
                                        seq_len(max(agents$group))))
    held <- by_group[agents$group[at]]
    owner <- rep(seq_along(at), lengths(held))
    hit <- paste(followed$of[owner], unlist(held)) %in%
      paste(followed$key, followed$group)
    hits <- tabulate(owner[hit], length(at))
    out <- rep("some", length(at))
    out[hits == lengths(held)] <- "all"
    out[hits == 0L] <- "none"
    out[lengths(held) == 0L] <- NA
    data.frame(rules = out, reads = agents$line[at] %in% view$agent_line)
  }
  every <- seq_along(key)
  reader <- ifelse(key %in% names(bing_crawler_labels), key, "bing")
  bing <- data.frame(rules = rep(NA_character_, length(key)),
                     reads = logical(length(key)))
  for (r in unique(reader)) {
    bing[reader == r, ] <- reach(r, every[reader == r])
  }
  bingbot <- bing
  if (any(agents$global) && !is.null(groups$bing_crawlers) &&
        bing_star_is_bingbot(agents, groups$bing_crawlers)) {
    bingbot[agents$global, ] <- reach("bingbot", every[agents$global],
                                      rep("bingbot", sum(agents$global)))
  }
  yandex <- reach("yandex", every)
  list(bing = bing$rules, bingbot = bingbot$rules, yandex = yandex$rules,
       bing_reads = bing$reads & bingbot$reads, yandex_reads = yandex$reads)
}

# The groups of `view` (engine_view()) that each crawler Google reads as `keys`
# follows there: `of`, the name each key goes by, and the pairs `key`, `group`
# of those names.
engine_followed <- function(groups, view, keys) {
  agents <- groups$agents
  cut <- agents[!agents$global & !agents$key %in% view$known, , drop = FALSE]
  group <- view$agent_group[match(cut$line, view$agent_line)]
  named <- data.frame(key = cut$key, group = group)[!is.na(group), ]
  pairs <- rbind(view$crawlers, named)
  of <- ifelse(keys %in% c(view$known, named$key), keys, "*")
  pairs <- unique(pairs[pairs$key %in% of, , drop = FALSE])
  list(of = of, key = pairs$key, group = pairs$group)
}
