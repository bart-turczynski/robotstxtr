# What the crawlers with a reader of their own make of a finding.
#
# A check that reads paths starts from Google's reading of the file, and its
# row then speaks for every crawler the group names, and through `*` for
# others. robots_evaluate_text_v1() answers for some of them with another
# reader, which can give them other rules or another result. So each finding
# is put to these readers before its row is written, and the row speaks only
# for the crawlers they confirm it for (design/validator-own-matchers.md).

# The AI fetchers that obey the groups of another name, or read a URL otherwise
# than Google's matcher: by key, the `reader`, the key of the `group` whose
# rules it obeys, and whether it falls back to `*` (`star`), as
# engine_reader_group_selection_v1() records them.
ai_fetcher_readers <- data.frame(
  key = c("chatgpt-user", "claude-user", "googleagent-urlcontext"),
  reader = c("chatgpt", "claude", "gemini"),
  group = c("oai-searchbot", "claude-user", "google-extended"),
  star = c(FALSE, TRUE, TRUE)
)

# The reader that answers for each crawler `key`, a name as Google reads it:
# "bing" for Bing's two crawlers, "yandex" for a name that starts as Yandex's
# own do, an AI fetcher's `reader`, else "google".
crawler_reader <- function(key) {
  reader <- ifelse(startsWith(key, "yandex"), "yandex", "google")
  reader[key %in% names(bing_crawler_labels)] <- "bing"
  ai <- match(key, ai_fetcher_readers$key)
  ifelse(is.na(ai), reader, ai_fetcher_readers$reader[ai])
}

# --- What each of these crawlers is given ------------------------------------

# The crawlers of `doc` (validation_document()) that have a reader of their
# own, as an environment of two tables (own_table()), each made when first
# read: `named`, those a group names, and `star`, those no group names that
# follow `*`: Bingbot, and Yandex's crawlers as one. `star` is empty in a file
# whose rows say that they are Google's reading (nul_active_lines()). A crawler
# whose reader refuses the file is in neither. Past a cost of 4 million lines
# (or `budget`), a User-agent or rule line read for one of Yandex's crawlers
# costing one, the rest are not asked about. `most`, what the questions of one
# check may cost (own_left_out()).
own_readers <- function(doc, budget = NULL) {
  out <- new.env(parent = emptyenv())
  out$most <- max(budget, 2e7)
  delayedAssign("named", own_table(doc, own_named_parts(doc, max(budget, 4e6))),
                assign.env = out)
  delayedAssign("star", own_table(doc, own_star_parts(doc)), assign.env = out)
  out
}

# A table of own_readers() from its `parts`, one per reader (own_part()):
# - `who`: a data frame of `key`, `*` in `star`; `reader`; `reads`, which
#   element of `given` it gets, 0 for one not asked about; and, of the rules
#   that both this reader and Google's read, `other`, whether it gets one that
#   is not of the groups of that key, or none of theirs, and `withheld`, a list
#   of the lines of those of these groups that it does not get, NA for one not
#   asked about. A rule above the first User-agent line that a reader reads
#   counts as one it gives nobody. `unread`, a list too: the lines of the rules
#   of these groups that only Google's parser reads, as `Disalow: /`.
# - `given`: sets of `rules`, as indexes in file order. Crawlers whose reader
#   gives them the same groups share one.
# - `rules`: a data frame of the rules each reader reads: their `line`, `type`,
#   `value` (a list of raw vectors), whether they are `empty`, and `loose`, a
#   pattern for every path the rule can match (loose_patterns()).
own_table <- function(doc, parts) {
  who <- list(data.frame(key = character(), reader = character(),
                         reads = integer(), other = logical(),
                         withheld = I(list()), unread = I(list())))
  none <- list(line = integer(), type = character(), value = list())
  rules <- list(own_part("", character(), integer(), list(), none, Inf)$rules)
  given <- list()
  for (part in parts) {
    own <- length(given) + part$own
    who <- c(who, list(data.frame(
      key = part$key, reader = rep(part$reader, length(part$key)),
      reads = ifelse(is.na(own), 0L, own), own_apart(doc$groups, part)
    )))
    before <- sum(vapply(rules, nrow, 0L))
    given <- c(given, lapply(part$given, `+`, before))
    rules <- c(rules, list(part$rules))
  }
  list(who = do.call(rbind, who), given = given, rules = do.call(rbind, rules))
}

# One reader's part of own_table(): the crawlers `key` it answers for, `own`,
# which element of `given` each one gets, NA for one not asked about, and
# `given`, sets of `rules`, the rules it reads (their `line`, `type` and
# `value`, raw), as indexes. `first`: the first User-agent line it reads.
own_part <- function(reader, key, own, given, rules, first) {
  out <- data.frame(line = rules$line, type = rules$type,
                    empty = lengths(rules$value) == 0L,
                    loose = loose_patterns(rules$value),
                    stringsAsFactors = FALSE)
  out$value <- rules$value
  list(reader = reader, key = key, own = own, given = given, rules = out,
       first = first)
}

# The `other`, `withheld` and `unread` of own_table() for each crawler of `part`
# (own_part()).
own_apart <- function(groups, part) {
  rules <- groups$rules
  line <- part$rules$line
  both <- c(intersect(rules$line, line), rules$line[rules$line < part$first])
  each <- lapply(seq_along(part$key), function(k) {
    if (is.na(part$own[[k]])) {
      return(list(other = TRUE, withheld = NA_integer_, unread = integer()))
    }
    mine <- groups$agents$group[groups$agents$key == part$key[[k]]]
    mine <- rules$line[rules$group %in% mine]
    held <- intersect(mine, both)
    given <- intersect(line[part$given[[part$own[[k]]]]], both)
    list(other = !all(given %in% held) ||
           (length(given) == 0L && length(held) > 0L),
         withheld = setdiff(held, given), unread = setdiff(mine, both))
  })
  data.frame(other = vapply(each, `[[`, NA, "other"),
             withheld = I(lapply(each, `[[`, "withheld")),
             unread = I(lapply(each, `[[`, "unread")))
}

# Whether each crawler of `who` (own_table()) gets other rules than all those of
# the groups that name it (#107, #111).
own_is_apart <- function(who) {
  who$other | lengths(who$withheld) > 0L
}

# The parts of the crawlers a group of `doc` names.
own_named_parts <- function(doc, most) {
  agents <- doc$groups$agents
  key <- unique(agents$key[!agents$global & !agents$misnamed])
  by <- split(key, crawler_reader(key))
  bing <- lapply(by$bing, function(own) {
    own_native_part("bing", own, doc$views(own)$native, 1L)
  })
  asked <- ai_fetcher_readers$reader
  # Claude's fetcher refuses a long file, whatever its rules.
  asked <- asked[!(asked == "claude" & doc$claude_refuses)]
  fetchers <- lapply(match(unlist(by[asked]), ai_fetcher_readers$key),
                     function(k) own_fetcher_part(doc, ai_fetcher_readers[k, ]))
  c(own_yandex_part(doc, by$yandex, most), bing[lengths(bing) > 0L], fetchers)
}

# The parts of the crawlers that no group of `doc` names and that follow `*`.
own_star_parts <- function(doc) {
  if (!any(doc$groups$agents$global) ||
        length(nul_active_lines(doc$raw_lines, doc$nul_counts)) > 0L) {
    return(NULL)
  }
  yandex <- doc$views("yandex")$native
  bing <- if (!"bingbot" %in% doc$groups$agents$key) {
    own_native_part("bing", "*", doc$views("bingbot")$native, 1L)
  }
  c(list(own_native_part("yandex", "*", yandex, length(yandex$selected))),
    list(bing)[length(bing) > 0L])
}

# The part (own_part()) of a vendored core's parse `native`: the crawlers `key`
# get the groups on the lines `native$selected[own]`. NULL for a body its
# parser refuses.
own_native_part <- function(reader, key, native, own) {
  if (is.null(native$groups)) {
    return(NULL)
  }
  given <- lapply(native$selected, function(lines) {
    held <- native$groups$group_id[native$groups$line %in% lines]
    which(native$rules$group_id %in% held)
  })
  first <- min(Inf, unlist(native$groups$agent_lines))
  own_part(reader, key, own, given,
           list(line = native$rules$line, type = native$rules$type,
                value = native$rules$value_raw), first)
}

# The part of Yandex's crawlers `key`, asked by own_readers()'s `most`.
own_yandex_part <- function(doc, key, most) {
  if (length(key) == 0L) {
    return(NULL)
  }
  token <- yandex_asked_as(key)
  asked <- unique(token)
  size <- nrow(doc$groups$agents) + nrow(doc$groups$rules)
  asked <- asked[seq_along(asked) <= max(1, most / size)]
  native <- yandex_parse_inventory(list(doc$bytes), asked)[[1L]]
  # Names that select the same groups share one element.
  selected <- unique(native$selected)
  own <- match(native$selected, selected)[match(token, asked)]
  native$selected <- selected
  list(own_native_part("yandex", key, native, own))
}

# The part of the AI fetcher `own`, a row of ai_fetcher_readers: Google's
# groups that name `own$group`, or else, where it falls back, the `*` ones.
own_fetcher_part <- function(doc, own) {
  agents <- doc$groups$agents
  rules <- doc$groups$rules
  held <- agents$group[agents$key == own$group]
  if (length(held) == 0L && own$star) {
    held <- agents$group[agents$global]
  }
  own_part(own$reader, own$key, 1L, list(which(rules$group %in% held)),
           list(line = rules$line, type = rules$type,
                value = lapply(rules$value, charToRaw)), -Inf)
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

# What a wildcard row says of each of Bing's crawlers that a group of `doc`
# names, by key: the lines of the rules it obeys on Bing (`bing`,
# html_bing_crawler_lines()), and whether Yandex's matcher gives its name other
# rules than its groups' (`yandex_apart`, own_apart()). NULL for none.
own_bing_lines <- function(doc, own) {
  key <- own$named$who$key[own$named$who$reader == "bing"]
  if (length(key) == 0L) {
    return(NULL)
  }
  native <- yandex_parse_inventory(list(doc$bytes), key)[[1L]]
  apart <- own_is_apart(own_apart(
    doc$groups, own_native_part("yandex", key, native, seq_along(key))
  ))
  Map(function(crawler, apart) {
    kinds <- html_bing_crawler_lines(doc$views(crawler)$native)
    list(bing = as.integer(names(kinds)[kinds %in% c("allow", "disallow")]),
         yandex_apart = apart)
  }, stats::setNames(nm = key), apart)
}

# A pattern for each raw rule value that matches every path the rule does,
# whichever reader compares it: an escape, and any byte but letters, digits and
# `/ _ . -`, becomes `*`, as readers differ on those only. A value that starts
# with neither `/` nor `*` may match anywhere.
loose_patterns <- function(values) {
  out <- vapply(values, function(value) {
    value[value == as.raw(0L)] <- charToRaw("*")
    rawToChar(value)
  }, "")
  out <- gsub("%.?.?|[^A-Za-z0-9/_.-]+", "*", out, useBytes = TRUE)
  ifelse(startsWith(out, "/"), out, paste0("*", out))
}

# --- Asking them -------------------------------------------------------------

# What a finding says of a URL or a rule, for own_left_out(), one claim per
# element of `path`; `finding` gives the finding each one belongs to:
# - with `line` NA, that `path` comes out allowed (`allowed`) or not;
# - with `line`, that the rule on it does that: the crawler has the rule, and
#   gets that result by it with every other rule of its type left out. Two
#   matchers can name different rules as the one that decides and still agree
#   on this (#120);
# - with `alone` too, that the crawler has that rule and it matches `path`;
# - with `path` NA, that the crawler has the rule on `line`.
# `added`, a rule line, is said to be put in the group. With `keys`, a list of
# crawler keys for each, the claim is about those crawlers of the group only;
# NULL is all of them.
own_claims <- function(path, allowed = NA, line = NA_integer_,
                       finding = seq_along(path), added = "", alone = FALSE,
                       keys = list(NULL)) {
  n <- length(path)
  data.frame(finding = finding, path = path, allowed = rep_len(allowed, n),
             line = rep_len(line, n), added = rep_len(added, n),
             alone = rep_len(alone, n), keys = I(rep_len(keys, n)),
             stringsAsFactors = FALSE)
}

# Each literal rule `value` as a path to ask about the rule itself with: one
# below a value that ends in `/`, as Claude-User's reader takes that `/` off the
# path and the rule still matches the rest.
own_path_below <- function(value) {
  paste0(value, ifelse(endsWith(value, "/"), "x", ""))
}

# The one step between the findings of a check, its candidates `at[hit]`
# (indexes of `groups$rules`), and their rows: `hit`, the findings that hold
# for some crawler once those whose reader does not confirm the `claims`
# (own_claims()) are left out; `out`, whom each of them leaves out
# (own_left_out()); and `checked`, how many leading candidates were read: of
# `checked`, none from the first finding not asked about on, as a row past it
# would contradict the check's stop row (slash_stop()). `but`: keys of crawlers
# not to ask, as the row speaks of them itself. `row`: the row each finding goes
# in, where one that does not hold all of its findings would say too little
# (render_resource_whole()).
own_step <- function(own, groups, at, hit, checked, claims, but = NULL,
                     row = NULL) {
  group <- groups$rules$group[at[hit]]
  out <- own_left_out(own, groups$agents, group, claims, but)
  if (!is.null(row)) {
    whole <- render_resource_whole(row, sum(!is.na(out)))
    out[seq_along(out) > whole] <- NA
  }
  kept <- which(!is.na(out) & own_some_left(own, groups$agents, group, out))
  list(hit = hit[kept], out = out[kept],
       checked = min(checked, hit[is.na(out)] - 1L))
}

# For each finding of a check, on a rule of `group`, the crawlers its row must
# leave out: those with a reader of their own (`own`, own_readers()) that does
# not confirm all of its `claims` (own_claims()), as one string that
# own_out() reads, "" for none. In a file where no such crawler gets the
# rules of these groups nothing is read, not even `claims`. NA from the first
# finding past a cost of `own$most`, in lines read, on.
own_left_out <- function(own, agents, group, claims, but = NULL) {
  out <- character(length(group))
  if (length(group) == 0L || is.null(own)) {
    return(out)
  }
  tables <- c("named", if (any(agents$global[agents$group %in% group])) "star")
  left <- lapply(tables, function(table) {
    asked <- own[[table]]
    asked$who <- asked$who[!asked$who$key %in% but, , drop = FALSE]
    own_table_left(asked, agents, group, claims, own$most)
  })
  id <- unlist(Map(function(lead, x) paste0(rep(lead, length(x$id)), x$id),
                   c(named = "", star = "*")[tables], left))
  by <- split(id, unlist(lapply(left, `[[`, "finding")))
  out[as.integer(names(by))] <- vapply(by, paste, "", collapse = " ")
  out[seq_along(out) >= min(vapply(left, `[[`, 0, "past"))] <- NA
  out
}

# own_left_out() of each claim by itself, on a rule of `group`, one for each of
# `claims`, with "" for one past the cost.
own_each_left_out <- function(own, agents, group, claims) {
  claims$finding <- seq_len(nrow(claims))
  out <- own_left_out(own, agents, group, claims)
  ifelse(is.na(out), "", out)
}

# own_left_out() for one table of own_readers(): each `finding` and the `id` of
# the crawlers it is not confirmed for (own_wrong_ids()), and `past`, the first
# finding not asked about, or Inf. Every question costs 20 lines before any is
# made.
own_table_left <- function(table, agents, group, claims, most) {
  sets <- own_sets(table$who, agents, group)
  by <- split(seq_len(nrow(sets)), sets$group)
  own <- by[match(group, names(by))]
  times <- unname(lengths(own))
  if (all(times == 0L)) {
    return(list(finding = integer(), id = character(), past = Inf))
  }
  unread <- group %in% sets$group[sets$reads == 0L]
  cost <- cumsum(20 * times * tabulate(claims$finding, length(group)))
  past <- min(Inf, which(times > 0L & (unread | cost > most)))
  at <- order(claims$finding)
  at <- at[claims$finding[at] < past]
  each <- own[claims$finding[at]]
  asked <- claims[rep(at, lengths(each)), , drop = FALSE]
  asked$set <- as.integer(unlist(each))
  asked$reads <- sets$reads[asked$set]
  said <- as.logical(Map(function(some, keys) {
    is.null(some) || any(some %in% keys)
  }, asked$keys, sets$keys[asked$set]))
  asked <- asked[said, , drop = FALSE]
  confirmed <- own_confirmed(table, asked, most)
  wrong <- own_wrong_ids(asked[which(!confirmed), , drop = FALSE], sets)
  c(wrong, list(past = min(past, asked$finding[is.na(confirmed)])))
}

# The crawlers that the questions `wrong` are not confirmed for, those of a
# `set` of `sets` (own_sets()) or, of them, those of its `keys` alone: each
# `finding` with an `id`, their `reads` where it is all of the set, or else `=`
# and a key.
own_wrong_ids <- function(wrong, sets) {
  every <- vapply(wrong$keys, is.null, NA)
  place <- paste(wrong$finding, wrong$set)
  every <- which(every)
  # One by one only where no question about all of them failed.
  some <- which(!place %in% place[every])
  keys <- Map(intersect, sets$keys[wrong$set[some]], unclass(wrong$keys)[some])
  part <- unique(data.frame(at = rep(match(place[some], place), lengths(keys)),
                            key = as.character(unlist(keys))))
  whole <- tabulate(part$at, length(place)) == lengths(sets$keys)[wrong$set]
  part <- part[!whole[part$at], , drop = FALSE]
  every <- c(every, which(whole))
  every <- every[!duplicated(place[every])]
  list(finding = wrong$finding[c(every, part$at)],
       id = c(as.character(wrong$reads[every]),
              paste0(rep("=", nrow(part)), part$key)))
}

# The key of each User-agent line: the name as Google reads it, or `*`.
own_agent_keys <- function(agents) {
  ifelse(agents$global, "*", agents$key)
}

# The crawlers of `who` (own_table()) that each group in `group` names, or
# reaches through `*`: a data frame of `group` and `reads`, with the `keys` of
# those that share it.
own_sets <- function(who, agents, group) {
  key <- own_agent_keys(agents)
  held <- unique(data.frame(group = agents$group, key = key)[
    key %in% who$key & agents$group %in% group & !agents$misnamed, ,
    drop = FALSE
  ])
  at <- split(seq_len(nrow(who)), who$key)[held$key]
  held <- data.frame(group = rep(held$group, lengths(at)),
                     key = rep(held$key, lengths(at)),
                     reads = who$reads[as.integer(unlist(at))])
  id <- paste(held$group, held$reads)
  first <- !duplicated(id)
  out <- held[first, c("group", "reads"), drop = FALSE]
  out$keys <- unname(split(held$key, factor(id, id[first])))
  out
}

# Whether the reader of each question `asked` (own_claims(), with the `reads` of
# the crawlers it is put for) confirms it. A question that gets no answer is
# confirmed: it takes no crawler out. NA from the first one past a cost of
# `most` on.
own_confirmed <- function(table, asked, most) {
  rule <- own_rule_on(table, asked$reads, asked$line)
  out <- is.na(asked$line) | !is.na(rule)
  put <- which(out & !is.na(asked$path))
  if (length(put) == 0L) {
    return(out)
  }
  rule <- rule[put]
  asked <- asked[put, , drop = FALSE]
  found <- own_decided(table, asked, rule, most)
  by_rule <- !is.na(found$rule) & found$rule == rule
  out[put] <- is.na(found$allowed) | ifelse(
    asked$alone, by_rule,
    found$allowed == asked$allowed & (is.na(rule) | by_rule)
  )
  if (found$n < length(put)) {
    out[seq_along(out) >= put[[found$n + 1L]]] <- NA
  }
  out
}

# What the reader of each question `asked`, a claim of the rule `rule` (an index
# of `table$rules`, NA for one about a path alone), answers: `allowed`, NA where
# it gives no answer, and `rule`, the one that decides, NA for none. Each is put
# of a file of one group with only the crawler's rules that can match the path
# (own_question_rules()), as `*` groups are in nearly every file, and reading it
# whole for each question would cost the square of its size. `n`: the leading
# questions within a cost of `most`; the rest are not put.
own_decided <- function(table, asked, rule, most) {
  reader <- table$who$reader[match(asked$reads, table$who$reads)]
  # A question asked twice is charged for both from the start, so that the
  # second asking fits.
  twice <- own_written_costs(table, reader, asked, rule, most)
  own_both_forms(reader, asked, function(asked, k, again) {
    own_decided_once(table, reader[k], asked, rule[k], most,
                     extra = if (again) 0 else twice)
  })
}

# What asking the questions `asked` a second time costs each, with the escapes
# in the path as written (own_both_forms()): 0 where that is the same path.
own_written_costs <- function(table, reader, asked, rule, most) {
  out <- numeric(nrow(asked))
  read <- own_read_paths(reader, asked$path)
  asked$read <- own_read_paths(reader, asked$path, written = TRUE)
  again <- which(asked$read != read)
  if (length(again) > 0L) {
    out[again] <- own_question_rules(table, asked[again, , drop = FALSE],
                                     rule[again], most)$cost
  }
  out
}

# What `ask` answers about the questions `asked`, one for each `reader`, by
# their `read` paths: `allowed`, `rule` and `n`, as own_decided() gives them.
# Claude-User refuses a URL if either form of it is blocked (#246), so what is
# allowed for it is asked again with the escapes in the path as written, and
# where that form is blocked, its answer counts. `ask` takes some questions,
# their positions and whether they are asked `again`, and may stop at a cost
# each time.
own_both_forms <- function(reader, asked, ask) {
  asked$read <- own_read_paths(reader, asked$path)
  found <- ask(asked, seq_along(reader), FALSE)
  written <- own_read_paths(reader, asked$path, written = TRUE)
  again <- which(written != asked$read & found$allowed &
                   seq_along(reader) <= found$n)
  if (length(again) == 0L) {
    return(found)
  }
  asked$read <- written
  second <- ask(asked[again, , drop = FALSE], again, TRUE)
  if (second$n < length(again)) {
    found$n <- again[[second$n + 1L]] - 1L
  }
  blocked <- which(!second$allowed)
  found$allowed[again[blocked]] <- FALSE
  found$rule[again[blocked]] <- second$rule[blocked]
  found
}

# own_decided() for the one form of each path in `asked$read`. `extra`: what
# each question costs beside this asking.
own_decided_once <- function(table, reader, asked, rule, most, extra = 0) {
  held <- own_question_rules(table, asked, rule, most, extra)
  out <- list(allowed = rep(NA, nrow(asked)),
              rule = rep(NA_integer_, nrow(asked)), n = held$n)
  put <- seq_len(nrow(asked)) <= held$n
  for (own in unique(reader[put])) {
    k <- which(put & reader == own)
    found <- own_answers(own, table$rules, asked[k, , drop = FALSE],
                         held$rules[k])
    out$allowed[k] <- found$allowed
    out$rule[k] <- found$rule
  }
  out
}

# The rule, an index of `table$rules`, on each `line` among those the crawlers
# `reads` get; NA where they do not get it.
own_rule_on <- function(table, reads, line) {
  out <- rep(NA_integer_, length(line))
  for (own in unique(reads[!is.na(line)])) {
    given <- table$given[[own]]
    k <- which(reads == own & !is.na(line))
    out[k] <- as.integer(given[match(line[k], table$rules$line[given])])
  }
  out
}

# The rules each question `asked` is put with (`read`, own_read_paths()), as a
# list of indexes of `table$rules` in file order: those its crawlers get that
# can match the path, without what the claim leaves out (own_claims(); an empty
# Disallow goes with the Allows, as it can count as one).
# `cost`: what each question costs, a rule what matching it does
# (own_rule_costs()), Inf past the rules that were looked for. `n`: the leading
# questions that fit `most`, with the `extra` cost of each.
own_question_rules <- function(table, asked, rule, most, extra = 0) {
  rules <- table$rules
  used <- unique(asked$reads)
  given <- table$given[used]
  held <- list(rule = as.integer(unlist(given)),
               class = rep(used, lengths(given)))
  # One asked about alone needs no other: no crawler reads class 0.
  near <- slash_near_rules(rules$type, rules$loose, held, asked$read,
                           ifelse(asked$alone, 0L, asked$reads),
                           asked$finding, most)
  alone <- which(asked$alone)
  row <- c(near$row, alone)
  other <- c(near$rule, rule[alone])
  own <- rule[row]
  allow <- rules$type == "allow" | rules$empty
  drop <- !is.na(own) & other != own & allow[other] == allow[own]
  row <- row[!drop]
  other <- other[!drop]
  cost <- 20 + own_rule_costs(rules, other, row, nchar(asked$read, "bytes"))
  cost[seq_along(rule) > near$rows] <- Inf
  n <- sum(cumsum(cost + extra) <= most)
  by <- order(row, other)
  list(rules = unname(split(other[by], factor(row[by], seq_along(rule)))),
       cost = cost, n = n)
}

# What reading the rules `rule` costs each question `row`, in lines read, each
# some 20 ns: one a rule, one for each two of its bytes, eight more for each run
# of `*` in it, and one for each 25 pairs of a byte of the path, `size` bytes,
# and one of a rule with a `*`, whose parts are looked for along the path.
own_rule_costs <- function(rules, rule, row, size) {
  used <- unique(rule)
  value <- rules$value[used]
  bytes <- lengths(value)
  star <- as.raw(unlist(value)) == charToRaw("*")
  of <- rep(seq_along(used), bytes)
  # A run ends with its value: the next one's `*` starts another (#255).
  runs <- star & !(c(FALSE, star[-length(star)]) & duplicated(of))
  runs <- tabulate(of[runs], length(used))
  each <- 1 + bytes / 2 + 8 * runs
  sought <- ifelse(runs > 0L, bytes, 0)
  at <- match(rule, used)
  sums <- rowsum(each[at] + sought[at] * size[row] / 25, row)
  out <- numeric(length(size))
  out[as.integer(rownames(sums))] <- sums[, 1L]
  out
}

# Each of `paths` as its `reader` compares it with a rule. An AI fetcher's is
# rewritten by the URL steps it takes first, and goes to Google's matcher so.
# With `written`, Claude-User's is the other form it checks, with the escapes in
# the path as written (own_both_forms()). In Yandex's an escape of a letter, a
# digit or one of `- . _ ~` is that character, and any other is in upper case:
# that one only picks the rules to ask with (own_question_rules()).
own_read_paths <- function(reader, paths, written = FALSE) {
  for (own in intersect(reader, ai_fetcher_readers$reader)) {
    k <- which(reader == own)
    path <- unique(paths[k])
    steps <- agent_preset_url_steps_v1(own)
    if (written && agent_checks_written_v1(own)) {
      steps <- agent_written_steps_v1(steps)
    }
    url <- vapply(paste0("http://x", path), function(url) {
      url_byte_steps_v1(url, steps)$url
    }, "", USE.NAMES = FALSE)
    paths[k] <- substring(url, nchar("http://x") + 1L)[match(paths[k], path)]
  }
  escaped <- which(reader == "yandex" & grepl("%", paths, fixed = TRUE))
  found <- gregexpr("%[0-9A-Fa-f]{2}", paths[escaped], useBytes = TRUE)
  regmatches(paths[escaped], found) <- lapply(
    regmatches(paths[escaped], found), function(escape) {
      byte <- vapply(strtoi(substring(escape, 2L), 16L), function(code) {
        rawToChar(as.raw(max(code, 1L)))
      }, "")
      ifelse(grepl("[A-Za-z0-9._~-]", byte, useBytes = TRUE), byte,
             chartr("abcdef", "ABCDEF", escape))
    }
  )
  paths
}

# What `reader` answers about each question `asked`, put of a file of one group
# with the rules `held`, a list of indexes of `rules`, and the line `added`:
# `allowed` and `rule`, as own_decided() gives them.
own_answers <- function(reader, rules, asked, held) {
  used <- unique(unlist(held))
  text <- vector("list", nrow(rules))
  text[used] <- Map(function(type, value) {
    c(charToRaw(if (type == "allow") "Allow:" else "Disallow:"), value,
      as.raw(0x0a))
  }, rules$type[used], rules$value[used])
  added <- lapply(ifelse(nzchar(asked$added), paste0(asked$added, "\n"), ""),
                  charToRaw)
  size <- vapply(held, function(own) sum(lengths(text[own])), 0)
  found <- own_decisions(reader, size, asked, function(token, k) {
    lead <- charToRaw(paste0("User-agent: ", token, "\n"))
    Map(function(own, more) c(lead, unlist(text[own]), more), held[k],
        added[k])
  })
  # The User-agent line is the first, and no rule is on line 0.
  at <- as.integer(found$line) - 1L
  at[at < 1L] <- NA_integer_
  list(allowed = found$allowed,
       rule = as.integer(Map(function(own, at) own[at], held, at)))
}

# What `reader` answers about each question `asked`, put of the files that
# `bodies(token, k)` makes for the questions `k` and a crawler `token` of its
# own: `allowed`, NA where it gives no answer, and `line`, the deciding rule's.
# The files, `size` bytes each, are made in batches (in_batches()).
own_decisions <- function(reader, size, asked, bodies) {
  ask <- switch(
    reader,
    bing = function(k) {
      match_bing_v1(bodies("bingbot", k),
                    paste0("https://example.com", asked$path[k]), "bingbot")
    },
    yandex = function(k) {
      match_yandex_v1(bodies("YandexBot", k),
                      paste0("https://example.com", asked$path[k]),
                      "YandexBot")
    },
    rfc9309 = function(k) {
      got <- partial_allow_read("rfc9309", bodies("witness", k), seq_along(k),
                                asked$path[k], rep("witness", length(k)))
      list(url_decision = ifelse(got$allowed, "allow", "disallow"),
           matched_line = got$line)
    },
    function(k) {
      got <- wildcard_witness_decide(vapply(bodies("witness", k), rawToChar,
                                            ""), seq_along(k), asked$read[k])
      list(url_decision = ifelse(got$allowed, "allow", "disallow"),
           matched_line = got$line)
    }
  )
  found <- in_batches(size, function(k) {
    got <- ask(k)
    list(list(allowed = got$url_decision == "allow",
              line = as.integer(got$matched_line)))
  })
  list(allowed = unlist(lapply(found, `[[`, "allowed")),
       line = unlist(lapply(found, `[[`, "line")))
}

# What `ask` gives the positions of `size`, as one vector or list: some at a
# time, so that the files one call holds, `size` bytes for each position, come
# to no more than `most` bytes and one file.
in_batches <- function(size, ask, most = 32e6) {
  batch <- cumsum(as.numeric(size)) %/% most
  unlist(lapply(split(seq_along(size), batch), ask), recursive = FALSE,
         use.names = FALSE)
}

# --- Saying whom a row leaves out --------------------------------------------

# For each crawler `key` and `group` that names it, in file order, the crawler's
# reader where that withholds a rule of `rules` in this group or an earlier one
# of its groups from it (`withheld`, own_table()), else NA.
own_short_reader <- function(own, key, group, rules) {
  out <- rep(NA_character_, length(key))
  who <- own$named$who
  lines <- split(rules$line, rules$group)
  for (k in which(lengths(who$withheld) > 0L)) {
    at <- which(key == who$key[[k]])
    held <- lines[as.character(group[at])]
    gone <- who$withheld[[k]]
    # NA is for a crawler not asked about.
    short <- anyNA(gone) | unlist(held) %in% gone
    of <- rep(seq_along(at), lengths(held))
    short <- cumsum(tabulate(of[short], length(at))) > 0L
    out[at[short]] <- who$reader[[k]]
  }
  out
}

# Whom one string of own_left_out() names: the `key` of each crawler a group
# names, the `label` of those that follow `*`, and all their `reader`s.
own_out <- function(own, out) {
  id <- strsplit(out, " ", fixed = TRUE)[[1L]]
  star <- startsWith(id, "*")
  who <- own$named$who
  named <- who[who$reads %in% id | paste0("=", who$key) %in% id, , drop = FALSE]
  covered <- if (any(star)) {
    # Bingbot first: "that follow `*`" is said of Yandex's crawlers alone.
    sort(own$star$who$reader[own$star$who$reads %in% substring(id[star], 2L)])
  }
  list(key = named$key, reader = unique(c(named$reader, covered)),
       label = c(bing = "Bingbot",
                 yandex = "Yandex's crawlers that follow `*`")[covered])
}

# Whether each finding on a rule of `group` holds for some crawler that the
# group names (group_named_agents()), or for `*`, once those of `out`
# (own_left_out()) are left out, and those of the keys `but` with them.
own_some_left <- function(own, agents, group, out, but = character()) {
  some <- rep(TRUE, length(group))
  alone <- which(!nzchar(out) & group %in% agents$group[agents$key %in% but])
  at <- which(!is.na(out) & nzchar(out))
  named <- if (length(c(alone, at)) > 0L) group_named_agents(agents)
  if (length(alone) > 0L) {
    # Nobody but those of `but` is left out: all groups at once.
    held <- unlist(named)
    held <- held[agents$global[held] | !agents$key[held] %in% but]
    some[alone] <- group[alone] %in% agents$group[held]
  }
  id <- paste(group, out, sep = "\n")
  for (k in at[!duplicated(id[at])]) {
    held <- named[[as.character(group[[k]])]]
    some[id == id[[k]]] <- any(agents$global[held]) ||
      !all(agents$key[held] %in% c(own_out(own, out[[k]])$key, but))
  }
  some
}

# By group of `doc`, for a sentence that says that its crawlers obey the groups
# that name them and no other: the sentence of own_out_note() where some of them
# do not (own_is_apart()), and "" where none does or one was not asked about.
own_group_notes <- function(doc) {
  agents <- doc$groups$agents
  who <- doc$own$named$who
  who <- who[own_is_apart(who), , drop = FALSE]
  named <- if (nrow(who) > 0L) group_named_agents(agents)
  held <- agents$group[agents$key %in% who$key]
  lapply(named[names(named) %in% held], function(at) {
    gone <- agents$key[at] %in% who$key
    left <- who[who$key %in% agents$key[at], , drop = FALSE]
    if (all(gone) || any(left$reads == 0L)) {
      return("")
    }
    own_out_note(agents, at[!gone], at[gone],
                 list(reader = unique(left$reader)))
  })
}

# By group, the User-agent lines that name its crawlers, as indexes of
# `agents`, the first line of each. A line whose token runs on into a hidden
# directive key names no crawler anyone meant, and one hiding a spaced key is
# named by its token (ROBO-bkzqgvai). Values the whole-value merge reads as one
# class key (`Googlebot`, `googlebot`) are one crawler, as first written.
group_named_agents <- function(agents) {
  at <- which((agents$global | nzchar(agents$uncut)) & !agents$misnamed)
  name <- ifelse(agents$global, "*", agents$uncut)
  at <- at[!duplicated(paste(agents$group, name, sep = "\n")[at])]
  at <- at[!duplicated(paste(agents$group, agents$crawler, sep = "\n")[at])]
  split(at, agents$group[at])
}

# The sentence of a row that does not hold for all of its crawlers: whom it
# holds for, `kept`, their agent lines, and whom not (`left`, own_out(), with
# `gone`, the agent lines of the named ones).
own_out_note <- function(agents, kept, gone, left) {
  kept <- agents$crawler[kept]
  gone <- agents$crawler[gone]
  matcher <- if (length(left$reader) > 1L) {
    "the package's matchers for them give"
  } else if (length(gone) > 1L || "yandex" %in% names(left$label)) {
    "the package's matcher for them gives"
  } else {
    "the package's matcher for it gives"
  }
  lead <- if (length(kept) == 0L || identical(kept, "*")) {
    " This does not hold for "
  } else {
    paste0(" This holds for ", quoted_names(kept), ", but not for ")
  }
  paste0(lead, quoted_names(gone, left$label), ": ", matcher,
         " another result.")
}

# The crawler names `names`, each in quotes, and the words `more`, joined for a
# sentence: five at most, all of `more` among them, then a count of the names.
quoted_names <- function(names, more = NULL) {
  shown <- utils::head(names, 5L - length(more))
  joined_and(c(sprintf("'%s'", ai_training_name(shown)), more),
             length(names) - length(shown))
}

# --- A path a `*` Disallow blocks --------------------------------------------

# What asking a matcher about each URL `path` costs, in lines read: the file's
# User-agent and rule lines; eight more for each run of `*` in a rule; one for
# each 25 pairs of a byte of the path and one of a rule with a `*`, whose parts
# are looked for along the path; and one for each two bytes of the longest rule,
# as the answer holds a copy of the rule that decides.
matcher_url_cost <- function(doc, path) {
  rules <- doc$raw_lines[doc$groups$rules$line]
  size <- lengths(rules)
  star <- as.raw(unlist(rules)) == charToRaw("*")
  runs <- sum(star & !c(FALSE, star[-length(star)]))
  # The value alone: some ten bytes of the line are the directive's.
  sought <- pmax(1, size - 10)[unique(rep(seq_along(rules), size)[star])]
  nrow(doc$groups$agents) + length(rules) + max(0L, size) / 2 + 8 * runs +
    sum(sought) * nchar(path, "bytes") / 25
}

# The paths that `reader`'s matcher (crawler_reader(), not "google") lets
# a crawler reopen. For each crawler `key`, its candidate `paths` (a list of
# character vectors) and the line `star` of the `*` Disallow they are said to
# reopen, a data frame of `at`, which of them it is; `path`; `star`, the line of
# that `*` Disallow as the matcher reads it (reader_star_lines()); and `line`,
# the Allow that lets that crawler in. No row for a path the matcher blocks for
# it, or does not block by that Disallow for a crawler no group names
# (reader_star_blocks()). A question it gives no answer to, as Bing's does in a
# file it refuses, takes no row away: `line` is NA where that is the first one.
# Crawlers of `own` (own_readers()) that get the same groups are
# asked about once. Past a cost of `most` (matcher_url_cost()) the rest are not
# asked: the attribute "asked" is how many leading candidates were, with all
# their paths, and there are rows for those only.
reader_reopens <- function(doc, own, reader, key, paths, star,
                           most = own$most) {
  size <- as.numeric(lengths(paths))
  # Many crawlers can share one long vector, so not all are laid out.
  asked <- sum(cumsum(size) <= if (is.finite(most)) 1e6 else Inf)
  each <- seq_len(asked)
  found <- data.frame(at = rep(each, size[each]),
                      path = as.character(unlist(paths[each])),
                      stringsAsFactors = FALSE)
  answer <- reader_own_answers(own, key[found$at], found$path, most)
  asked <- min(asked, c(found$at, Inf)[[nrow(answer) + 1L]] - 1)
  found <- cbind(found[seq_len(nrow(answer)), , drop = FALSE], answer)
  found <- found[found$at <= asked & (is.na(found$allowed) | found$by_allow), ,
                 drop = FALSE]
  read <- reader_star_rules(doc, reader)
  found$star <- reader_star_lines(doc, read, star)[found$at]
  blocks <- reader_star_blocks(doc, reader, read, found$path, found$star, most)
  asked <- min(asked, c(found$at, Inf)[[length(blocks) + 1L]] - 1)
  found <- found[seq_along(blocks), , drop = FALSE]
  found <- found[found$at <= asked & (is.na(blocks) | blocks),
                 c("at", "path", "star", "line"), drop = FALSE]
  attr(found, "asked") <- asked
  found
}

# What `ask` gives each question, a row of a data frame for each, in their
# order. `ask` takes the positions of the questions to put; those with one `id`
# are the same and are put once. The questions past a `cost`, one for each, of
# `most` in all are not put, and get no row.
asked_once <- function(id, cost, most, ask) {
  new <- !duplicated(id)
  within <- which(cumsum(ifelse(new, cost, 0)) <= most)
  put <- within[new[within]]
  at <- match(id[within], id[put])
  data.frame(lapply(ask(put), `[`, at))
}

# A number for each pair of `a` and `b`, the same for the same pair.
pair_number <- function(a, b) {
  match(a, unique(a)) * 1e9 + match(b, unique(b))
}

# What each crawler `key`'s own reader (`own`, own_readers()) answers about
# `path`: a data frame of `allowed`, NA where it gives no answer, `by_allow`,
# whether by an Allow, and `line`, the rule's. The rest as in reader_reopens().
reader_own_answers <- function(own, key, path, most) {
  table <- own$named
  reads <- table$who$reads[match(key, table$who$key)]
  reads[is.na(reads)] <- 0L
  id <- pair_number(reads, path)
  new <- which(!duplicated(id))
  put <- new[reads[new] > 0L]
  found <- own_decided(table, data.frame(
    finding = seq_along(put), path = path[put], reads = reads[put],
    alone = rep(FALSE, length(put)), added = rep("", length(put))
  ), rep(NA_integer_, length(put)), most)
  # A crawler whose reader refuses the file gets no answer.
  at <- match(id, id[put])
  n <- match(TRUE, at > found$n, nomatch = length(at) + 1L) - 1L
  at <- at[seq_len(n)]
  rule <- found$rule[at]
  data.frame(allowed = found$allowed[at],
             by_allow = !is.na(rule) & table$rules$type[rule] == "allow",
             line = table$rules$line[rule])
}

# The line of the `*` Disallow on each line `star` as a matcher reads it
# (`read`, reader_star_rules()): that line, or, where the matcher does not read
# it as a `*` Disallow, the first other one of the same value that it does, or
# NA. A file it refuses changes nothing.
reader_star_lines <- function(doc, read, star) {
  if (is.null(read)) {
    return(star)
  }
  rules <- doc$groups$rules
  held <- rules[rules$line %in% read$line, , drop = FALSE]
  other <- held$line[match(rules$key[match(star, rules$line)], held$key)]
  own <- star %in% read$line
  other[own] <- star[own]
  other
}

# Whether `reader`'s matcher blocks each `path`, for a crawler that no group
# names, by the Disallow on line `star` of a `*` group (`read`,
# reader_star_rules()): the `*` Allows do not outweigh it. Another `*` Disallow
# can only make the match longer. FALSE where `star` is NA, and NA where the
# matcher refuses the file. Past a cost of `most`, in lines read
# (matcher_url_cost()), the rest are not asked, and the result ends there.
reader_star_blocks <- function(doc, reader, read, path, star, most) {
  if (is.null(read)) {
    return(rep(NA, length(path)))
  }
  rule <- match(star, read$line)
  cost <- matcher_url_cost(doc, path)
  cost <- cost + ifelse(duplicated(rule), 0, 10 * read$allows +
                          length(read$text) / 20)
  cost[is.na(rule)] <- 0
  ask <- list(bing = match_bing_v1, yandex = match_yandex_v1)[[reader]]
  token <- list(bing = "bingbot", yandex = "YandexBot")[[reader]]
  asked_once(pair_number(rule, path), cost, most, function(at) {
    blocks <- !is.na(rule[at])
    at <- at[blocks]
    size <- ifelse(duplicated(rule[at]), 0, length(read$text))
    blocks[blocks] <- in_batches(size, function(some) {
      own <- rule[at[some]]
      used <- unique(own)
      bodies <- lapply(read$value[used], function(value) {
        c(read$text, charToRaw("Disallow:"), value, as.raw(0x0a))
      })
      ask(bodies[match(own, used)],
          paste0("https://example.com", path[at[some]]),
          token)$url_decision == "disallow"
    })
    data.frame(blocks = blocks)
  })$blocks
}

# The rules `reader` reads in the `*` groups: the `line` and `value` (raw) of
# each Disallow, how many `allows` there are, an empty Disallow among them, as
# Yandex's matcher reads it as one, and `text`, a file of one `*` group with
# just those, each written without a blank, so that it fits the matcher's window
# as the file does. NULL for a file it refuses, and for an AI fetcher's reader,
# where `*` is Google's reading.
reader_star_rules <- function(doc, reader) {
  parse <- list(bing = bing_parse_inventory,
                yandex = yandex_parse_inventory)[[reader]]
  read <- if (!is.null(parse)) parse(list(doc$bytes))[[1L]]
  if (is.null(read$groups)) {
    return(NULL)
  }
  star <- vapply(read$groups$group_agents, function(values) {
    any(vapply(values, identical, NA, charToRaw("*")))
  }, NA)
  own <- read$rules$group_id %in% read$groups$group_id[star]
  allow <- own & (read$rules$type == "allow" |
                    lengths(read$rules$value_raw) == 0L)
  block <- own & !allow
  list(
    line = read$rules$line[block], value = read$rules$value_raw[block],
    allows = sum(allow),
    text = c(charToRaw("User-agent:*\n"),
             unlist(Map(function(type, value) {
               c(charToRaw(if (type == "allow") "Allow:" else "Disallow:"),
                 value, as.raw(0x0a))
             }, read$rules$type[allow], read$rules$value_raw[allow]),
             use.names = FALSE))
  )
}
