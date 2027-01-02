# An Allow of an index page that opens its folder for some readers only
# (allow_index_opens_folder, #207). Google's matcher tries `Allow:
# /d/index.html` as `Allow: /d/$` too, whatever follows `index.htm`
# (RobotsMatcher::HandleAllow(), src/robots.cc). Bingbot and AdIdxBot do
# too (candidate_rules.cpp, winner.cpp). The package's Yandex and
# RFC 9309 matchers do not. So beside `Disallow: /` the folder is open to one
# crawler and closed to another.
#
# The text of a rule only picks the folders to ask about. What the row says of a
# reader is what that reader answered (index_allow_ask()), for the crawlers of
# the Allow's group, and so is its advice, the Allow that opens the folder for
# every reader. It was added and every reader asked again. For a folder that
# is not plain, or in a large file,
# it gives the facts alone (index_allow_advisable()).

# What Bing's matcher confirms in the original file, by line. Ask once per
# distinct folder and crawler, with a bound on the number of rules examined.
# An uncertain answer leaves the crawler out. A star gets the same example as
# index_allow_candidates(); a folder with a percent sign gets no example.
bing_index_folders <- function(bytes, native, token, n) {
  out <- rep(NA_character_, n)
  rules <- native$rules
  at <- which(rules$type == "allow" &
                rules$line %in% bing_selected_rule_lines(native))
  if (length(at) == 0L) return(out)
  value <- vapply(rules$value_raw[at], function(x) {
    if (any(x == as.raw(0))) "" else rawToChar(x)
  }, "")
  folder <- index_allow_folders(list(type = "allow", value = value))
  keep <- grep("^[A-Za-z0-9._~!&'()+,;=:@*/-]+$", folder, useBytes = TRUE)
  if (length(keep) == 0L) return(out)
  line <- rules$line[at[keep]]
  folder <- folder[keep]
  path <- gsub("[*]+", "x", folder)
  path <- ifelse(startsWith(path, "/"), path, paste0("/", path))
  limit <- floor(index_allow_limits()$rows / length(rules$line))
  paths <- utils::head(unique(path), max(1, limit))
  got <- bing_evaluate_batch(
    list(bytes), rep(1L, length(paths)), rep(token, length(paths)),
    lapply(paths, charToRaw)
  )
  won <- which(got$url_decision & got$matched_line > 0L)
  k <- match(got$matched_line[won], line)
  same <- which(!is.na(k) & path[k] == paths[won])
  out[line[k[same]]] <- folder[k[same]]
  out
}

# A line the index row can credit to Bing must decide the folder as shown
# for each of Bing's crawlers that reads it. Their groups can differ.
index_allow_confirmed <- function(views, rules) {
  folder <- index_allow_folders(rules)
  line <- rules$line
  ok <- !is.na(folder) & !grepl("%", folder, fixed = TRUE)
  for (token in names(bing_crawler_labels)) {
    view <- views(token)
    read <- line %in% bing_selected_rule_lines(view$native)
    own <- view$index_folder[line]
    ok <- ok & (!read | (!is.na(own) & own == folder))
  }
  line[ok]
}

# --- Which Allows ------------------------------------------------------------

# The Allows to ask about: a data frame of `at`, a row of `groups$rules`;
# `folder`, its value up to the last `/`; `path`, that folder with each `*` as
# `x`; and `odd`, whether no such rule names the folder's index page alone. One
# for each folder of a group, the first, as Google's matcher goes by the first
# of two equal rules. Only where a Disallow of the file may block the folder,
# and the group has no Allow for it already.
#
# A folder is one that every reader compares as written (partial_allow_plain),
# and the rest of the value holds nothing no URL does: such a rule has a row of
# its own, which says what it does to the folder (rule_index_allow_note()).
index_allow_candidates <- function(groups) {
  rules <- groups$rules
  every <- index_allow_folders(rules)
  at <- which(!is.na(every))
  value <- rules$value[at]
  folder <- every[at]
  page <- substring(value, nchar(folder, "bytes") + 1L)
  path <- gsub("[*]+", "x", folder, useBytes = TRUE)
  path <- ifelse(startsWith(path, "/"), path, paste0("/", path))
  fits <- grepl(partial_allow_plain, folder, perl = TRUE, useBytes = TRUE) &
    !grepl("[][?$]|//", folder) & index_allow_page_plain(value, path, page)
  out <- data.frame(at = at, folder = folder, path = path,
                    odd = !grepl("^index[.]html?[*]*[$]?$", page),
                    stringsAsFactors = FALSE)[fits, , drop = FALSE]
  out <- out[order(rules$line[out$at]), , drop = FALSE]
  id <- paste(rules$group[out$at], out$folder)
  out$odd <- !id %in% id[!out$odd]
  opened <- paste(rules$group, sub("([*]+[$]?|[$])$", "", rules$value,
                                   useBytes = TRUE))[rules$type == "allow"]
  out <- out[!duplicated(id) & !id %in% opened, , drop = FALSE]
  blocks <- rules$type == "disallow" &
    substr(rules$value, 1L, 1L) %in% c("/", "*")
  heads <- partial_allow_head(rules$value[blocks])
  out <- out[index_allow_led(out$path, heads), , drop = FALSE]
  out$key <- match(out$folder, unique(out$folder))
  out
}

# Whether the `page` of a folder `path`, the end of an Allow's `value`, holds
# nothing that no URL does.
index_allow_page_plain <- function(value, path, page) {
  url_safe_path(value, path) & !grepl("[{|}]", page)
}

# The folder that Google's matcher tries each of `rules` as, `/d/` for an Allow
# of `/d/index.htm...`, or NA.
index_allow_folders <- function(rules) {
  index <- rules$type == "allow" &
    grepl("^[/*].*/index[.]htm[^/]*$|^/index[.]htm[^/]*$", rules$value,
          useBytes = TRUE)
  folder <- rep(NA_character_, length(index))
  folder[index] <- sub("index[.]htm[^/]*$", "", rules$value[index],
                       useBytes = TRUE)
  folder
}

# Whether each of `paths` starts with one of `heads`; with `of` "head", whether
# each of `heads` is the start of one of `paths`.
index_allow_led <- function(paths, heads, of = "path") {
  size <- nchar(heads, "bytes")
  out <- logical(length(if (of == "path") paths else heads))
  for (n in unique(size)) {
    if (of == "path") {
      out <- out | substr(paths, 1L, n) %in% heads[size == n]
    } else {
      out[size == n] <- heads[size == n] %in% substr(paths, 1L, n)
    }
  }
  out
}

# --- Who is asked ------------------------------------------------------------

# The readers of the crawlers that the groups `group` name, as list(rules,
# given, who) for index_allow_decided(), with `sets`, a data frame of each
# `group` and the `reads` of the crawlers it reaches (elements of `given`), and
# their `reader`. A crawler counts for a group where its own reader gives it a
# rule of that group.
# - Google's matcher is asked for every name but those whose reader is another
#   one (crawler_reader()), and the RFC 9309 matcher for the same names, except
#   Google's own crawlers, which no other matcher stands for.
# - Yandex's and Bing's are asked as their own crawlers.
# - Claude-User is asked where a group names it, or as one that follows `*`, if
#   `claude`; ChatGPT-User only where a group names OAI-SearchBot, the name it
#   obeys.
index_allow_readers <- function(doc, groups, group, claude, most) {
  agents <- groups$agents[!groups$agents$misnamed, , drop = FALSE]
  agents$key <- own_agent_keys(agents)
  agents <- agents[nzchar(agents$key), , drop = FALSE]
  keys <- unique(agents$key[agents$group %in% group])
  plain <- keys[keys == "*" | crawler_reader(keys) == "google"]
  others <- plain[!grepl("(^|-)google", plain)]
  yandex <- keys[crawler_reader(keys) == "yandex"]
  parts <- c(
    list(index_google_part(groups, agents, plain, claude)),
    index_yandex_part(doc, yandex, most),
    lapply(names(bing_crawler_labels), function(own) {
      own_native_part("bing", own, doc$views(own)$native, 1L)
    }),
    list(index_rfc9309_part(doc, others))
  )
  table <- index_allow_table(parts[lengths(parts) > 0L], groups, group)
  table$bing <- index_allow_confirmed(doc$views, rules = groups$rules)
  table
}

# The parts (own_part()) as one table. `sets` is worked out from the lines of
# the rules, so it holds for a reader that groups them its own way.
index_allow_table <- function(parts, groups, group) {
  rules <- list()
  given <- list()
  reader <- character()
  before <- 0L
  for (part in parts) {
    rules <- c(rules, list(part$rules))
    given <- c(given, lapply(part$given, `+`, before))
    reader <- c(reader, part$reader)
    before <- before + nrow(part$rules)
  }
  rules <- do.call(rbind, rules)
  rules$head <- slash_rule_parts(rules$type, rules$loose)$head
  held <- groups$rules$group[match(rules$line, groups$rules$line)]
  own <- lapply(given, function(at) intersect(unique(held[at]), group))
  reads <- rep(seq_along(given), lengths(own))
  list(
    rules = rules, given = given, who = data.frame(reader = reader),
    sets = data.frame(group = as.integer(unlist(own)), reads = reads,
                      reader = reader[reads])
  )
}

# `table` with only the rules that can match one of `paths`, and one element of
# `given` for the crawlers that these are the same for. The crawlers of a group
# can each have a group of their own too, with rules on other paths.
index_allow_near <- function(table, paths) {
  # Claude-User asks for a folder without its last `/`.
  keep <- index_allow_led(c(paths, sub("(.)/$", "\\1", paths)),
                          table$rules$head, of = "head")
  given <- lapply(table$given, function(at) at[keep[at]])
  id <- paste(table$who$reader,
              vapply(given, paste, "", collapse = " "), sep = "\n")
  new <- !duplicated(id)
  table$given <- given[new]
  table$who <- table$who[new, , drop = FALSE]
  table$sets$reads <- match(id, id[new])[table$sets$reads]
  table$sets <- unique(table$sets)
  table
}

# The part of Google's matcher for the names `plain`, one element of `given` for
# each set of groups, and of the two AI fetchers that read these rules too: the
# `reader` of each element.
index_google_part <- function(groups, agents, plain, claude) {
  rules <- groups$rules
  held <- split(agents$group, agents$key)
  sets <- unique(lapply(unname(held[plain]), unique))
  fetchers <- c(
    chatgpt = if ("oai-searchbot" %in% agents$key) list(held$`oai-searchbot`),
    claude = if (claude) {
      list(if (is.null(held$`claude-user`)) held$`*` else held$`claude-user`)
    }
  )
  sets <- c(sets, unname(fetchers))
  by <- split(seq_len(nrow(rules)), rules$group)
  part <- own_part("", character(), integer(), list(), list(
    line = rules$line, type = rules$type, value = lapply(rules$value, charToRaw)
  ), -Inf)
  part$reader <- c(rep("google", length(sets) - length(fetchers)),
                   names(fetchers))
  part$given <- lapply(sets, function(own) {
    sort(as.integer(unlist(by[as.character(unique(own))])))
  })
  part
}

# The part of Yandex's matcher: the crawlers `key` that a group names, and
# YandexBot. NULL for a file its parser refuses. One that `most` leaves out
# (own_yandex_part()) has no element.
index_yandex_part <- function(doc, key, most) {
  part <- if (length(key) == 0L) {
    own_native_part("yandex", "yandexbot", doc$views("yandex")$native,
                    match("YandexBot", native_tokens("yandex")))
  } else {
    own_yandex_part(doc, unique(c("yandexbot", key)), most)[[1L]]
  }
  if (is.null(part)) {
    return(NULL)
  }
  part$given <- part$given[sort(unique(part$own))]
  part$reader <- rep("yandex", length(part$given))
  list(part)
}

# The part of the RFC 9309 matcher for the names `key`, one element of `given`
# for each set of groups it gives them; a name no group has there gets the `*`
# ones.
index_rfc9309_part <- function(doc, key) {
  view <- doc$views("rfc9309")
  held <- split(view$crawlers$group, view$crawlers$key)
  key[!key %in% view$known] <- "*"
  sets <- unique(unname(held[intersect(key, names(held))]))
  rules <- lapply(view$native$groups, `[[`, "rules")
  of <- rep(seq_along(rules), lengths(rules))
  rules <- unlist(rules, recursive = FALSE)
  part <- own_part("", character(), integer(), list(), list(
    line = vapply(rules, `[[`, 0L, "line"),
    type = vapply(rules, `[[`, "", "type"), value = lapply(rules, `[[`,
                                                           "pattern")
  ), -Inf)
  part$given <- lapply(sets, function(own) which(of %in% own))
  part$reader <- rep("rfc9309", length(sets))
  part
}

# --- What they answer --------------------------------------------------------

# What the questions of one check may still cost, as an environment that
# index_allow_ask() counts down: `fast`, in questions to the matchers written in
# C++, each some 0.3 ms with what is made for it, and `slow`, in those to the
# RFC 9309 matcher, each some 1 ms, as more of it is R (measured 2026-12-31). A
# question about n rules counts as 1 + n / 10 of them. `rows`: what one call may
# cost to find these rules (own_question_rules()). `told`, by the `key`
# of a folder: the crawlers a row told of it (index_allow_once()).
index_allow_limits <- function(budget = NULL) {
  limits <- if (is.null(budget)) c(5000, 300, 2e7) else
    c(budget / 70, budget / 7e4, budget)
  list2env(list(fast = limits[[1L]], slow = limits[[2L]], rows = limits[[3L]],
                told = new.env(parent = emptyenv())),
           parent = emptyenv())
}

# Puts each folder of `found` (index_allow_candidates()) to the crawlers of its
# group whose reader is one of `readers`, with the rules `added`, one string for
# each folder, put in the group: a data frame of `finding`, a row of `found`,
# `reader`, its `reads`, `allowed` and `line`, that of the rule that decides.
# `past`, an attribute: the first finding that did not fit `left`
# (index_allow_limits()), or Inf; those from it on have no rows. With `none`,
# the crawler has no Allow at all.
index_allow_ask <- function(table, groups, found, readers, left, added = "",
                            none = FALSE) {
  sets <- table$sets[table$sets$reader %in% readers, , drop = FALSE]
  by <- split(seq_len(nrow(sets)), sets$group)
  own <- by[match(groups$rules$group[found$at], names(by))]
  # No file is read for more crawlers and folders than this.
  fits <- cumsum(as.numeric(lengths(own))) <= left$rows / 100
  past <- if (all(fits)) Inf else which(!fits)[[1L]]
  own <- own[fits]
  finding <- rep(seq_along(own), lengths(own))
  set <- as.integer(unlist(own))
  asked <- data.frame(
    finding = finding, path = found$path[finding], reads = sets$reads[set],
    alone = rep(FALSE, length(set)),
    added = rep_len(added, nrow(found))[finding], stringsAsFactors = FALSE
  )
  got <- if (length(set) > 0L) {
    index_allow_decided(table, asked, left, none)
  } else {
    list(allowed = logical(), rule = integer(), n = 0L)
  }
  if (got$n < length(set)) {
    past <- finding[[got$n + 1L]]
  }
  out <- data.frame(
    finding = finding, reader = sets$reader[set], reads = sets$reads[set],
    allowed = got$allowed,
    line = table$rules$line[got$rule]
  )
  structure(out[finding < past, , drop = FALSE], past = past)
}

# own_decided() for the questions `asked`, with those about one path and the
# same rules put to a reader once: the crawlers of a group can have thousands
# of rules that part them and nothing to do with the folder. `n`: the leading
# questions that fit `left`, which is counted down. `none`: without the Allows.
index_allow_decided <- function(table, asked, left, none = FALSE) {
  reader <- table$who$reader[asked$reads]
  if (is.null(asked[["read"]])) {
    asked$read <- own_read_paths(reader, asked$path)
  }
  held <- own_question_rules(table, asked, rep(NA_integer_, nrow(asked)),
                             left$rows)
  if (none) {
    # An empty Disallow counts as an Allow for some.
    blocks <- table$rules$type == "disallow" & !table$rules$empty
    held$rules <- lapply(held$rules, function(at) at[blocks[at]])
  }
  # Names of Google's matcher and the two AI fetchers read one body alike.
  as <- ifelse(reader %in% c("yandex", "bing", "rfc9309"), reader, "google")
  id <- paste(as, asked$read, asked$added,
              vapply(held$rules, paste, "", collapse = " "), sep = "\n")
  new <- !duplicated(id)
  cost <- new * (1 + lengths(held$rules) / 10)
  slow <- as == "rfc9309"
  fits <- cumsum(cost * !slow) <= left$fast & cumsum(cost * slow) <= left$slow
  n <- min(held$n, sum(cumsum(!fits) == 0L))
  put <- which(new & seq_along(new) <= n)
  left$fast <- left$fast - sum(cost[put][!slow[put]])
  left$slow <- left$slow - sum(cost[put][slow[put]])
  allowed <- rep(NA, length(id))
  by <- rep(NA_integer_, length(id))
  for (own in unique(as[put])) {
    k <- put[as[put] == own]
    found <- own_answers(own, table$rules, asked[k, , drop = FALSE],
                         held$rules[k])
    allowed[k] <- found$allowed
    by[k] <- found$rule
  }
  at <- match(id, id[put])
  list(allowed = allowed[put][at], rule = by[put][at], n = n)
}

# For each of `n` findings, whether all its rows of `asked` where `which` holds
# pass `test`, and there is one.
index_allow_all <- function(asked, which, test, n) {
  which <- which & asked$finding <= n
  seen <- tabulate(asked$finding[which], n)
  good <- tabulate(asked$finding[which & !is.na(test) & test], n)
  seen > 0L & good == seen
}

# The folders that Google's or Bing's matcher opens by this Allow, for every
# name of the group it is asked for, and would block without any, with `opens`,
# those of index_allow_labels() that do the same, as text (index_allow_named()).
# For Bing only the deciding line in the original file counts. Its crawlers
# can go by a later Allow of the same folder, as they do not all read the
# first one. That one gets its own row for Bing alone. `past` as in
# index_allow_ask().
index_allow_opened <- function(table, groups, found, left) {
  n <- nrow(found)
  own <- lapply(c(FALSE, TRUE), function(none) {
    index_allow_ask(table, groups, found, names(index_allow_labels), left,
                    none = none)
  })
  past <- min(attr(own[[1L]], "past"), attr(own[[2L]], "past"))
  own <- lapply(own, function(x) x[x$finding < past, , drop = FALSE])
  rules <- groups$rules
  folder <- index_allow_folders(rules)[match(own[[1L]]$line, rules$line)]
  by_index <- own[[1L]]$allowed &
    folder %in% found$folder & folder == found$folder[own[[1L]]$finding]
  by_own <- by_index & !own[[2L]]$allowed
  asked <- own[[1L]]
  bing <- which(asked$reader == "bing")
  by_own[bing] <- by_own[bing] & asked$line[bing] %in% table$bing
  asked$by_own <- by_own
  this <- asked$reader != "bing" |
    asked$line == rules$line[found$at[asked$finding]]
  found$opens <- index_allow_named(asked, by_own & this, n,
                                   names(index_allow_labels))
  # A written form can still change either answer for Claude-User. Only
  # where the index Allow decides can the answer without Allows matter.
  found$without <- seq_len(n) %in% asked$finding[which(
    asked$reader == "claude" & by_index & own[[2L]]$allowed
  )]
  found <- rbind(found, index_allow_later(rules, found, asked))
  found <- found[order(found$row, found$at), , drop = FALSE]
  found <- found[grepl("^(google|bing)", found$opens), , drop = FALSE]
  structure(found, past = past)
}

# The rows of `found` for the other Allows of its folders and groups that all
# the crawlers Bing's matcher is asked for go by, from the answers `asked`.
index_allow_later <- function(rules, found, asked) {
  asked <- asked[asked$reader == "bing", , drop = FALSE]
  by <- match(asked$line, rules$line)
  first <- found$at[asked$finding]
  other <- asked$by_own & by != first & rules$group[by] == rules$group[first]
  other <- which(!is.na(other) & other)
  other <- other[!duplicated(asked$finding[other])]
  later <- found[asked$finding[other], , drop = FALSE]
  later$at <- by[other]
  value <- rules$value[later$at]
  plain <- index_allow_page_plain(
    value, later$path, substring(value, nchar(later$folder, "bytes") + 1L)
  )
  # One Allow for each folder: where two crawlers go by two, neither holds for
  # both.
  of <- match(asked$finding, asked$finding[other])
  held <- which(!is.na(of))
  asked <- asked[held, , drop = FALSE]
  asked$finding <- of[held]
  goes <- asked$line == rules$line[later$at[asked$finding]]
  later$opens <- index_allow_named(asked, asked$by_own & goes, nrow(later),
                                   "bing")
  later[plain, , drop = FALSE]
}

# Those of index_allow_opened() that another reader blocks, for all of the names
# it is asked for: `blocks`, these readers as text, and `by`, the line of the
# Disallow that all of them go by, else 0. `past`: the first `row` that did not
# fit, or Inf.
index_allow_split <- function(table, groups, found, left) {
  n <- nrow(found)
  asked <- lapply(list(c("yandex", "claude"), "rfc9309"), function(readers) {
    index_allow_ask(table, groups, found, readers, left)
  })
  past <- index_allow_past(asked, found$row)
  asked <- do.call(rbind, asked)
  found$blocks <- index_allow_named(asked, !asked$allowed, n,
                                    c("yandex", "rfc9309", "claude"))
  found$by <- index_allow_line(asked, found$blocks, n)
  # Keep even a folder that nobody blocks yet. The written path can
  # supply the first block, and then the first row for this folder.
  found$again <- seq_len(n) %in% asked$finding[which(
    asked$reader == "claude" & asked$allowed
  )]
  escaped <- grepl("%", found$path, fixed = TRUE)
  keep <- nzchar(found$blocks) | (found$again & escaped)
  found <- found[keep & found$row < past, , drop = FALSE]
  structure(found, past = past)
}

# After every batch, including advice, ask about the written forms in file
# order. Claude-User has just one set of groups, so one answer per path
# serves both the opening and the split check, even across batches.
index_allow_written <- function(table, found, left) {
  at <- which(found$again)
  if (length(at) == 0L || left$fast < 1) {
    return(found)
  }
  path <- unique(found$path[at])
  asked <- data.frame(finding = seq_along(path), path = path,
                      reads = match("claude", table$who$reader),
                      alone = FALSE, added = "",
                      read = own_read_paths(rep("claude", length(path)), path))
  extra <- own_written(asked, seq_along(path))
  if (is.null(extra)) {
    return(found)
  }
  answer <- index_allow_decided(table, extra, left)
  where <- match(found$path[at], extra$path)
  blocked <- which(!answer$allowed[where])
  k <- at[blocked]
  line <- table$rules$line[answer$rule[where[blocked]]]
  found$opens[k] <- sub(" claude", "", found$opens[k], fixed = TRUE)
  found$by[k] <- ifelse(!nzchar(found$blocks[k]) | found$by[k] == line,
                        line, 0L)
  found$blocks[k] <- trimws(paste(found$blocks[k], "claude"))

  # Without Allows, only an open folder whose index Allow decided the
  # first answer can still change the list of readers it opens for.
  need <- which(answer$allowed & extra$path %in% found$path[found$without])
  if (length(need) > 0L) {
    none <- index_allow_decided(table, extra[need, , drop = FALSE], left,
                                none = TRUE)
    closed <- extra$path[need[which(!none$allowed)]]
    k <- which(found$without & found$path %in% closed)
    found$opens[k] <- sub("google", "google claude", found$opens[k],
                          fixed = TRUE)
  }
  found
}

# The first of `row` that one of the answers `asked` (index_allow_ask()) did not
# get to, or Inf.
index_allow_past <- function(asked, row) {
  past <- min(vapply(asked, attr, 0, "past"))
  if (is.finite(past)) row[[past]] else Inf
}

# The `readers` whose rows of `asked` all pass `test`, by finding, as text.
index_allow_named <- function(asked, test, n, readers) {
  out <- character(n)
  for (reader in readers) {
    hit <- index_allow_all(asked, asked$reader == reader, test, n)
    out[hit] <- trimws(paste(out[hit], reader))
  }
  out
}

# The one line that decides for all the readers of `blocks`, else 0.
index_allow_line <- function(asked, blocks, n) {
  who <- strsplit(blocks, " ", fixed = TRUE)
  named <- vapply(seq_len(nrow(asked)), function(k) {
    asked$reader[[k]] %in% who[[asked$finding[[k]]]]
  }, NA)
  lines <- split(asked$line[named], factor(asked$finding[named], seq_len(n)))
  vapply(lines, function(line) {
    if (length(unique(line)) == 1L && !is.na(line[[1L]])) line[[1L]] else 0L
  }, 0L)
}

# --- What to write -----------------------------------------------------------

# Whether the row gives advice for each `folder` of a file of `size` bytes.
# - The path is plain, so `Allow: /d/$` matches the folder alone, for every
#   reader. One with a `*` or a `%` can match more, or less, and Google's
#   matcher takes `Allow: /index.html/$` for an Allow of `/` too.
# - It has 60 bytes at most, as the message would cut a longer rule.
# - The file has 160,000 bytes at most. The rules for a folder take at most
#   twice the bytes of its Allow, so with all of them added it has some 480,000,
#   and the smallest size limit of a reader is 500,000.
# - `fits`: with two rules for each folder, Bing's matcher still reads the file
#   (rules_fit_bing_limit()).
index_allow_advisable <- function(folder, size, fits = TRUE) {
  fits & size <= 160000 & nchar(folder, "bytes") <= 60L &
    grepl("^/(?!(.*/)?index[.]htm)[A-Za-z0-9_./-]*$", folder, perl = TRUE)
}

# `open` for each folder of `found`: how many rules of index_allow_fix() open it
# for every reader, 0 where none is known to or it is not one to `advise` on.
# Each is tried on the file (index_allow_ask()), first one rule, then two, which
# Claude-User can need. Without the folders from the first `row` on whose rules
# did not fit `left`, `past`.
index_allow_fixes <- function(table, groups, found, left) {
  open <- integer(nrow(found))
  past <- Inf
  for (count in 1:2) {
    at <- which(found$advise & open == 0L &
                  (count == 1L | found$folder != "/"))
    asked <- lapply(list(
      c("google", "bing", "yandex", "claude", "chatgpt"), "rfc9309"
    ), function(readers) {
      index_allow_ask(table, groups, found[at, , drop = FALSE], readers, left,
                      added = index_allow_fix(found$folder[at], count))
    })
    past <- min(past, index_allow_past(asked, found$row[at]))
    asked <- do.call(rbind, asked)
    open[at[index_allow_all(asked, TRUE, asked$allowed, length(at))]] <- count
  }
  found$open <- open
  structure(found[found$row < past, , drop = FALSE], past = past)
}

# The first `count` rules that open each `folder`: `Allow: /d/$`, and, as
# Claude-User asks for `/d/` as `/d`, `Allow: /d$`.
index_allow_fix <- function(folder, count, sep = "\n") {
  first <- paste0("Allow: ", folder, "$")
  if (count == 1L) {
    return(first)
  }
  paste0(first, sep, "Allow: ", sub("/$", "", folder), "$")
}

# --- The row -----------------------------------------------------------------

# The rows, a data frame of `line` (the Allow), `severity` and `message`: one
# for the folders of a group that the same readers open and the same block, by
# the same Disallow, and that the same advice fits. A warning where the Allow
# names another page than the index page, as its author may not know that it
# opens the folder. `claude`: Claude-User reads the file. `budget` bounds the
# work (index_allow_limits()). The folders are read in line order, some at a
# time: twice as many each time, but no more that Google's matcher opens than an
# eighth of the questions the RFC 9309 matcher can still be asked. Past the
# limit the "stopped" attribute holds slash_stop()'s counts.
index_allow_diagnostics <- function(doc, claude = TRUE, budget = NULL) {
  groups <- slash_groups(doc$groups)
  rules <- groups$rules
  found <- index_allow_candidates(groups)
  n <- nrow(found)
  if (n == 0L) {
    return(NULL)
  }
  found$row <- seq_len(n)
  found$advise <- !groups$bing_bare & index_allow_advisable(
    found$folder, length(doc$stored_bytes),
    rules_fit_bing_limit(doc$views, 2 * n)
  )
  left <- index_allow_limits(budget)
  table <- index_allow_readers(doc, groups, unique(rules$group[found$at]),
                               claude, left$rows)
  kept <- list()
  delayed <- list()
  from <- 1
  size <- 50
  past <- Inf
  while (from <= n && is.infinite(past)) {
    some <- index_allow_batch(table, groups, found, from, size, left)
    kept <- c(kept, list(some$found))
    delayed <- c(delayed, list(some$delayed))
    from <- some$from
    past <- some$past
    size <- 2 * size
  }
  kept <- do.call(rbind, kept)
  # Folders with escapes never get advice, nor a mention of Bing's matcher
  # (index_allow_confirmed()). Their first report can wait until the other
  # folders have spent all the work they need.
  delayed <- do.call(rbind, delayed)
  if (nrow(delayed) > 0L) {
    delayed <- delayed[delayed$row < past, , drop = FALSE]
    delayed <- index_allow_written(table, delayed, left)
    delayed <- delayed[nzchar(delayed$blocks), , drop = FALSE]
    delayed <- index_allow_once(table, groups, delayed, left$told)
    delayed$open <- integer(nrow(delayed))
    kept <- rbind(kept, delayed)
  }
  kept <- kept[order(rules$line[kept$at]), , drop = FALSE]
  out <- if (nrow(kept) > 0L) index_allow_rows(rules, kept) else
    data.frame(line = integer(), severity = character(), message = character())
  attr(out, "stopped") <- slash_stop(rules, found$at, min(past - 1, n))
  out
}

# The folders of `found` that get a row, of at most `size` from the one `from`
# on: `found`, those ready to report, `delayed`, those with escapes, `from`,
# where the next batch starts, and `past`, the first folder that did not fit
# `left`, or Inf.
index_allow_batch <- function(table, groups, found, from, size, left) {
  until <- min(nrow(found), from + size - 1)
  some <- found[seq(from, until), , drop = FALSE]
  near <- index_allow_near(table, some$path)
  some <- index_allow_opened(near, groups, some, left)
  past <- from + attr(some, "past") - 1
  most <- max(10, floor(left$slow / 8))
  if (nrow(some) > most) {
    until <- some$row[[most + 1L]] - 1L
    past <- if (past > until) Inf else past
    some <- some[some$row <= until, , drop = FALSE]
  }
  some <- index_allow_split(near, groups, some, left)
  past <- min(past, attr(some, "past"))
  wait <- grepl("%", some$path, fixed = TRUE)
  delayed <- some[wait, , drop = FALSE]
  some <- some[!wait, , drop = FALSE]
  some <- index_allow_once(table, groups, some, left$told)
  some <- index_allow_fixes(near, groups, some, left)
  past <- min(past, attr(some, "past"))
  list(found = some[some$row < past, , drop = FALSE], delayed = delayed,
       from = until + 1L, past = past)
}

# `found` without a folder that an earlier Allow already gave all the crawlers
# Google's or Bing's matcher is asked for. Two groups can name one crawler.
# `told`: as in index_allow_limits().
index_allow_once <- function(table, groups, found, told) {
  sets <- table$sets
  reads <- split(sets$reads, paste(sets$group, sets$reader))
  openers <- strsplit(found$opens, " ", fixed = TRUE)
  group <- as.character(groups$rules$group[found$at])
  new <- vapply(seq_len(nrow(found)), function(k) {
    key <- as.character(found$key[[k]])
    who <- intersect(openers[[k]], c("google", "bing"))
    own <- unlist(reads[paste(group[[k]], who)], use.names = FALSE)
    left <- setdiff(own, told[[key]])
    assign(key, c(told[[key]], left), envir = told)
    length(left) > 0L
  }, NA)
  structure(found[new, , drop = FALSE], past = attr(found, "past"))
}

# The rows for the folders `found`, in the order of their first Allows.
index_allow_rows <- function(rules, found) {
  found$line <- rules$line[found$at]
  found$star <- grepl("*", found$folder, fixed = TRUE)
  id <- paste(rules$group[found$at], found$odd, found$opens, found$blocks,
              found$by, found$star, found$open, sep = "\n")
  by <- split(seq_len(nrow(found)), factor(id, unique(id)))
  data.frame(
    line = found$line[vapply(by, `[[`, 0L, 1L)],
    severity = ifelse(found$odd[vapply(by, `[[`, 0L, 1L)], "warning", "info"),
    message = vapply(by, function(k) {
      index_allow_message(found[k, , drop = FALSE], rules$value[found$at[k]])
    }, ""),
    stringsAsFactors = FALSE, row.names = NULL
  )
}

# The names the row gives the readers that open a folder.
index_allow_labels <- c(google = "Google's matcher",
                        bing = "the package's Bing matcher",
                        claude = "Claude-User",
                        chatgpt = "ChatGPT-User")

# The readers of `text` (index_allow_split()) in words, as list(text, many).
index_allow_who <- function(text) {
  reader <- strsplit(text, " ", fixed = TRUE)[[1L]]
  ours <- c(yandex = "Yandex", rfc9309 = "RFC 9309")
  ours <- unname(ours[names(ours) %in% reader])
  names <- unname(index_allow_labels[names(index_allow_labels) %in% reader])
  if (length(ours) > 0L) {
    names <- c(names, sprintf("the package's %s %s", joined_and(ours, 0L),
                              if (length(ours) > 1L) "matchers" else "matcher"))
  }
  list(text = joined_and(names, 0L), many = length(reader) > 1L)
}

# One row's text for the folders `found` of the Allows `value`: `cap` of them at
# most, then a count.
index_allow_message <- function(found, value, cap = 5L) {
  one <- nrow(found) == 1L
  first <- found[1L, ]
  shown <- partial_allow_shown(first$path)
  opens <- index_allow_who(first$opens)$text
  blocks <- index_allow_who(first$blocks)
  k <- utils::head(seq_len(nrow(found)), cap)
  lead <- if (one && first$star) {
    sprintf("For %s, this Allow also opens folders such as %s.", opens, shown)
  } else if (one) {
    sprintf("For %s, this Allow also opens its folder %s.", opens, shown)
  } else {
    sprintf("For %s, these Allows also open %s: %s.", opens,
            if (first$star) "folders" else "their folders", joined_and(
              sprintf("line %d opens %s", found$line[k],
                      vapply(found$path[k], partial_allow_shown, "")),
              nrow(found) - length(k)
            ))
  }
  paste0(
    lead,
    sprintf(" %s %s %s blocked%s.", sub("^the", "The", blocks$text),
            if (blocks$many) "keep" else "keeps",
            if (!one) "them" else if (first$star) "such a folder" else "it",
            if (first$by > 0L) {
              sprintf(" by the Disallow on line %d", first$by)
            } else ""),
    index_allow_advice(first, one),
    if (first$odd) {
      sprintf(paste0(
        " This also happens whatever follows 'index.htm', here with ",
        "the pattern %s, which is not the index page alone."
      ), partial_allow_shown(value[[1L]]))
    }
  )
}

# The sentence on what to write for the folder of `first`, the first of a row's,
# or of `one`; "" where nothing is known to open it for every reader.
index_allow_advice <- function(first, one) {
  if (first$open == 0L) {
    return("")
  }
  sprintf(
    " To open %s for all of them, add %s`%s` to this group%s.",
    if (one) "it" else "the folders", if (one) "" else "rules such as ",
    index_allow_fix(first$folder, first$open, "` and `"),
    if (first$open == 2L) {
      sprintf(" (Claude-User asks for %s without its last '/')",
              partial_allow_shown(first$path))
    } else ""
  )
}

# The opening of a stopped check's rule_check_stopped row.
index_allow_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) "1 Allow rule" else
    sprintf("%d Allow rules", stop$found)
  sprintf(paste0(
    "This file has %s for an index page, such as '%s', beside a Disallow. For ",
    "each one, the validator checks whether some readers open the folder of ",
    "that page and others block it."
  ), rules, query_parameter_render(query_parameter_cap(stop$value, 40L)))
}
