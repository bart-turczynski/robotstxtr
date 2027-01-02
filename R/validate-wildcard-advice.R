# The advice of the rows on `User-agent: *` rules a named group does not get
# (wildcard_disallows_not_inherited, allow_reopens_wildcard_disallow; #130).
#
# A `*` Disallow repeated in a named group can block a path that `*` leaves open
# through an Allow, and a Disallow no longer than the group's own Allow blocks
# nothing. So the advice is tried before it is given: the group's rules with
# and without the change are put to the matchers, for the paths that the rules
# concerned have in common. It is given only where every matcher then blocks
# what the row promises, blocks nothing that both the crawler and `*` could
# fetch, and opens nothing. Otherwise the row says what it found and stops
# there.

# The matchers asked. The RFC 9309 matcher ranks these rules as Yandex's does,
# by their literal bytes, and is far slower, so it is not asked here.
wildcard_advice_readers <- c("google", "bing", "yandex")

# What every question of one document reads: `rules` and `groups`
# (validation_groups()); `global`, the distinct `*` rules, and `star`, all of
# them; `views`; `sure`, FALSE where the rows are one engine's reading only;
# `most`, the work that wildcard_advice() may do; and the file's `size` and
# `line_bytes`, as for lines_fit_size_limits() and repeated_rule_bytes().
wildcard_advice_known <- function(rules, groups, global, star, views, sure,
                                  most, size = 0L, line_bytes = integer()) {
  sure <- sure && !is.null(views) && !isTRUE(groups$bing_bare)
  agents <- groups$agents
  list(
    rules = rules, groups = groups, global = global, star = star, sure = sure,
    most = most, size = size, views = views,
    repeated = replace(numeric(max(0L, rules$line)), rules$line,
                       repeated_rule_bytes(rules, line_bytes)),
    rule_group = replace(integer(max(0L, rules$line)), rules$line,
                         rules$group),
    agents_of = split(seq_len(nrow(agents)),
                      factor(agents$group, seq_len(max(0L, agents$group)))),
    alike = if (sure) engine_parts_alike(groups, views, agents$line),
    joins = if (sure) engine_joins_without(groups, views)
  )
}

# A question for wildcard_advice(), about the row whose crawlers are `members`
# (wildcard_inheritance_diagnostics()): may they repeat `n` `*` Disallows,
# `rows()` of `global`, and lose their Allows on the lines `drop`? `paths`: what
# has to be blocked then, by default the paths of the Disallows. `id` tells the
# Disallows apart from those of another question; `few` is FALSE for a question
# to leave without an answer.
wildcard_question <- function(members, n, rows, id = rows(), drop = integer(),
                              paths = character(), few = TRUE) {
  list(members = members, n = n, rows = rows, id = id, drop = drop,
       paths = paths, few = few)
}

# The answer to each of `questions` (wildcard_question()), NULL for no advice:
# `disallows` and `allows`, the lines of the `*` rules to repeat; `into`, the
# first line of the group to put them in; `drop`, the lines of the Allows to
# remove; and `keep`, whether an empty `Allow:` has to take their place. The
# group must name no other crawler, and every reader must have its User-agent
# lines in one group as Google does, or the change would reach others too. No
# answer repeats a rule where the file could pass a reader's size limit, or
# Bing's limit of rules, with the lines of all answers added
# (lines_fit_size_limits(), #229; rules_fit_bing_limit(), #285).
wildcard_advice <- function(questions, known) {
  out <- vector("list", length(questions))
  at <- if (known$sure) {
    which(vapply(questions, wildcard_advice_alone, NA, known))
  }
  if (length(at) == 0L) return(out)
  key <- vapply(questions[at], wildcard_question_key, "", known)
  trials <- wildcard_trials(questions[at[!duplicated(key)]], known)
  found <- wildcard_tried(trials, known)[match(key, unique(key))]
  # Copying or dropping an index Allow can change access to its directory,
  # which the trial paths need not include.
  folder <- index_allow_folders(known$rules)
  index <- line_flags(known$rules$line[!is.na(folder)])
  for (i in which(lengths(found) > 0L)) {
    fix <- wildcard_advice_lines(questions[[at[[i]]]], found[[i]], known)
    if (!any(index[c(fix$allows, fix$drop)], na.rm = TRUE)) {
      out[[at[[i]]]] <- fix
    }
  }
  added <- lapply(out, function(fix) c(fix$disallows, fix$allows))
  if (!lines_fit_size_limits(known$size,
                             bytes = known$repeated[unlist(added)]) ||
        !rules_fit_bing_limit(known$views, sum(lengths(added)))) {
    out[lengths(added) > 0L] <- list(NULL)
  }
  out
}

wildcard_question_key <- function(question, known) {
  key <- known$rules$key
  paste(c(key[question$members[[1L]]$rows], "", question$id, "",
          key[match(question$drop, known$rules$line)], "", question$paths),
        collapse = "\n")
}

# Whether the change a question asks about reaches its own crawlers only.
wildcard_advice_alone <- function(question, known) {
  members <- question$members
  if (!question$few || length(unique(lapply(members, `[[`, "rows"))) > 1L) {
    return(FALSE)
  }
  touched <- c(if (question$n > 0L) members[[1L]]$first_group,
               known$rule_group[question$drop])
  here <- unlist(known$agents_of[unique(touched)])
  agents <- known$groups$agents
  names <- vapply(members, `[[`, "", "crawler")
  !any(touched %in% known$groups$marked) && all(known$alike[here]) &&
    all(agents$global[here] | agents$key[here] %in% names) &&
    all(vapply(members, function(x) is.null(x$obeyed), NA))
}

wildcard_advice_lines <- function(question, found, known) {
  line <- known$global$line
  list(
    disallows = if (question$n > 0L) line[question$rows()],
    allows = line[found$allows],
    into = wildcard_group_line(known$groups,
                               question$members[[1L]]$first_group),
    drop = question$drop,
    keep = length(question$drop) > 0L && any(known$joins(question$drop))
  )
}

# The files to ask about for each of `questions`: `own`, the crawler's rules;
# `new`, its rules after the change; and `asked`, wildcard_advice_paths(). NULL
# for a question past the work allowed, in rule lines times paths.
wildcard_trials <- function(questions, known) {
  global <- known$global
  star_allows <- which(global$type == "allow")
  left <- known$most
  trials <- vector("list", length(questions))
  for (k in seq_along(questions)) {
    question <- questions[[k]]
    own <- known$rules[question$members[[1L]]$rows, ]
    lines <- 100 + nrow(known$star) + 3 * (nrow(own) + question$n)
    asked <- if (question$n * lines <= left) {
      wildcard_advice_paths(own, global[question$rows(), ],
                            global[star_allows, ], question$paths,
                            left / lines)
    }
    if (is.null(asked)) {
      next
    }
    left <- left - lines * nrow(asked)
    asked$allow <- star_allows[asked$allow]
    trials[[k]] <- list(own = own, asked = asked,
                        new = rbind(own[!own$line %in% question$drop, ],
                                    global[question$rows(), ]))
  }
  trials
}

# For each of `trials`, a list of `allows`, the rows of `global` to repeat with
# the change so that it blocks what it should and nothing else; NULL where no
# Allows do that.
wildcard_tried <- function(trials, known) {
  out <- vector("list", length(trials))
  used <- which(lengths(trials) > 0L)
  if (length(used) == 0L) {
    return(out)
  }
  asked <- do.call(rbind, lapply(trials[used], `[[`, "asked"))
  of <- rep(used, vapply(trials[used], function(x) nrow(x$asked), 0L))
  read <- function(files, rows = seq_along(of)) {
    ids <- unique(of[rows])
    wildcard_advice_ask(files(ids), match(of[rows], ids), asked$path[rows])
  }
  was <- read(function(ids) lapply(trials[ids], `[[`, "own"))
  star <- wildcard_advice_ask(list(known$star), rep(1L, length(of)),
                              asked$path)
  is <- read(function(ids) lapply(trials[ids], `[[`, "new"))
  # The `*` Allows that keep open what the change alone would block.
  lost <- rowSums(was & star & !is) > 0L & !is.na(asked$allow)
  allows <- split(asked$allow[lost], factor(of[lost], seq_along(trials)))
  allows <- Map(function(allow, trial) {
    allow <- sort(unique(allow))
    allow[!known$global$key[allow] %in% trial$own$key]
  }, unname(allows), trials)
  again <- which(lengths(allows)[of] > 0L)
  is[again, ] <- read(function(ids) {
    Map(function(trial, allow) rbind(trial$new, known$global[allow, ]),
        trials[ids], allows[ids])
  }, again)
  shut <- was & !star & asked$promised
  wrong <- rowSums((shut & is) | (was & star & !is) | (is & !was)) > 0L
  good <- setdiff(of[rowSums(shut) > 0L], of[wrong])
  good <- good[lengths(allows[good]) <= 10L]
  out[good] <- lapply(allows[good], function(x) list(allows = x))
  out
}

# The paths to try, as a data frame: `path`; `promised`, whether it is one of a
# Disallow to repeat, or of `paths`, which the change must block; and `allow`,
# the `*` Allow (a row of `allows`) it is a path of, NA for none. NULL where
# there could be more than `most`.
wildcard_advice_paths <- function(own, disallows, allows, paths, most) {
  others <- nrow(disallows) + nrow(own)
  if (6 * others + 2 * nrow(allows) * others > most) {
    return(NULL)
  }
  part <- function(path, promised, allow = rep(NA_integer_, length(path))) {
    data.frame(path = as.character(path),
               promised = rep(promised, length(path)), allow = allow)
  }
  of <- function(values) unlist(lapply(values, wildcard_witness_paths))
  meet <- function(others) {
    if (nrow(allows) == 0L || nrow(others) == 0L) {
      return(part(character(), FALSE))
    }
    at <- expand.grid(allow = seq_len(nrow(allows)),
                      other = seq_len(nrow(others)))
    found <- pattern_meetings(allows$value[at$allow], others$value[at$other])
    part(found$path, FALSE, at$allow[found$pair])
  }
  live <- own[!own$empty, ]
  out <- rbind(
    part(if (length(paths) > 0L) paths else of(disallows$value), TRUE),
    part(of(live$value), FALSE), meet(disallows), meet(live)
  )
  out[!duplicated(out), ]
}

# Whether each matcher (a column each) allows `paths[i]` under the rules
# `files[[k[i]]]`. The questions of one document share many paths, so each path
# is put to a file once.
wildcard_advice_ask <- function(files, k, paths) {
  bodies <- vapply(files, function(rules) {
    wildcard_witness_body(rules, seq_len(nrow(rules)))
  }, "")
  body <- unique(bodies)
  path <- unique(paths)
  pair <- (match(bodies, body)[k] - 1) * length(path) + match(paths, path)
  once <- unique(pair)
  k <- (once - 1) %/% length(path) + 1
  path <- path[(once - 1) %% length(path) + 1]
  raw <- lapply(body, charToRaw)
  found <- vapply(wildcard_advice_readers, function(reader) {
    allowed <- partial_allow_read(reader, raw, k, path,
                                  rep("witness", length(path)))$allowed
    !is.na(allowed) & allowed
  }, logical(length(once)))
  matrix(found, length(once))[match(pair, once), , drop = FALSE]
}

# Paths that both patterns of each pair (`a[i]`, `b[i]`) match: `path` and
# `pair`, two at most for each. The longer of the two literal parts starts such
# a path, and what follows each pattern's first `*` comes after it, one after
# the other: a `*` matches whatever stands between. Each is then put to
# Google's matcher under both patterns, so a path given is one they share.
pattern_meetings <- function(a, b) {
  parts <- function(x) {
    plain <- sub("[$]$", "", x)
    head <- sub("[*].*$", "", plain)
    list(head = ifelse(startsWith(x, "*"), "/", head),
         rest = gsub("*", "", substring(plain, nchar(head) + 1L),
                     fixed = TRUE))
  }
  x <- parts(a)
  y <- parts(b)
  pair <- which(startsWith(x$head, y$head) | startsWith(y$head, x$head))
  head <- ifelse(nchar(x$head) > nchar(y$head), x$head, y$head)[pair]
  path <- c(paste0(head, x$rest[pair], y$rest[pair]),
            paste0(head, y$rest[pair], x$rest[pair]))
  pair <- rep(pair, 2L)
  new <- !duplicated(data.frame(path, pair))
  path <- path[new]
  pair <- pair[new]
  value <- unique(c(a, b))
  bodies <- paste0("User-agent: witness\nDisallow: ", value, "\n")
  matched <- function(x) {
    !wildcard_witness_eval(bodies, match(x[pair], value), path)
  }
  both <- matched(a) & matched(b)
  list(path = path[both], pair = pair[both])
}

# The question for the paths `found` that Allows of the group reopen: to repeat
# the `*` Disallows where they outrank those Allows, and to remove an Allow no
# Disallow of the file outranks. The row names ten paths at most, so more get no
# advice.
wildcard_reopen_question <- function(members, found) {
  outranks <- nchar(found$star_value, "bytes") >
    nchar(found$allow_value, "bytes")
  repeats <- unique(found$global[outranks])
  wildcard_question(members, length(repeats), function() repeats,
                    drop = sort(unique(found$allow_line[!outranks])),
                    paths = found$path, few = nrow(found) <= 10L)
}

# "this Disallow and the Allow on line 3", for `these` Disallows and `fix`
# (wildcard_advice()).
wildcard_repeat_text <- function(these, fix) {
  paste0(these, if (length(fix$allows) > 0L) {
    paste(" and the", if (length(fix$allows) == 1L) "Allow" else "Allows",
          "on", joined_rule_lines(fix$allows, 10L))
  })
}

# What a reopened path's row tells a reader to do (`fix`, wildcard_advice()).
wildcard_reopen_fix_text <- function(fix, one_group) {
  count <- length(fix$disallows)
  c(
    if (count > 0L) {
      sprintf("repeat %s in %s", wildcard_repeat_text(paste(
        "the", if (count == 1L) "Disallow" else "Disallows", "on",
        joined_rule_lines(sort(fix$disallows), 10L)
      ), fix), if (one_group) "this group" else
        sprintf("the group at line %d", fix$into))
    },
    if (length(fix$drop) > 0L) {
      paste0(
        "remove the ", if (length(fix$drop) == 1L) "Allow" else "Allows",
        " on ", joined_rule_lines(fix$drop, 10L), if (fix$keep) {
          paste(", leaving an empty `Allow:` in its place to keep the next",
                "User-agent line out of the group")
        }
      )
    }
  )
}
