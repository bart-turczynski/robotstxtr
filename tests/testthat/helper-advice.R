# Follows the validator's advice and compares what each crawler may fetch
# before and after (#130, #131). A row that says "delete line 5" is applied to
# the file as a reader of the row would apply it, and every matcher of the
# package is asked again. Only what the row promises may change.
#
# adv_cases() turns one row into the edits it tells a reader to make, each with
# its goal: who may change, which way, on which paths, and what must hold
# afterwards. A row whose text has an instruction that no reader here knows
# (adv_tells()) is a fault too, so a new instruction needs a new check. Every
# function here starts with `adv_`, since all helper files share one
# environment.

# --- A file as lines ---------------------------------------------------------

# The lines of `body` as Google splits them, each with the bytes that end it.
adv_file <- function(body) {
  if (is.character(body)) {
    body <- charToRaw(paste(c(body, ""), collapse = "\n"))
  }
  ranges <- google_body_line_ranges(body)
  first <- ranges$first_byte
  last <- pmax(ranges$last_byte, first - 1L)
  until <- c(first[-1L] - 1L, length(body))
  piece <- function(from, to) {
    .mapply(function(a, b) if (a > b) raw() else body[a:b], list(from, to),
            NULL)
  }
  list(text = piece(first, last), end = piece(last + 1L, until))
}

adv_body <- function(file) {
  as.raw(unlist(.mapply(c, list(file$text, file$end), NULL)))
}

adv_text <- function(file) {
  vapply(file$text, function(x) {
    x <- rawToChar(x[x != as.raw(0L)])
    Encoding(x) <- "bytes"
    x
  }, "")
}

# `edits` is a list of lists: `line`, and `text`, the lines that take its
# place: none to delete it, itself and more to add lines after it.
adv_apply <- function(file, edits) {
  for (edit in edits) {
    at <- edit$line
    end <- file$end[[at]]
    if (length(end) == 0L && length(edit$text) > 0L) {
      end <- charToRaw("\n")
    }
    file$text[[at]] <- lapply(edit$text, function(x) {
      if (is.raw(x)) x else charToRaw(x)
    })
    file$end[[at]] <- rep(list(end), length(edit$text))
  }
  whole <- vapply(file$text, is.list, NA)
  file$text[!whole] <- lapply(file$text[!whole], list)
  file$end[!whole] <- lapply(file$end[!whole], list)
  list(text = unlist(file$text, recursive = FALSE),
       end = unlist(file$end, recursive = FALSE))
}

adv_delete <- function(lines) {
  lapply(lines, function(line) list(line = line, text = list()))
}

adv_replace <- function(lines, text) {
  lapply(lines, function(line) list(line = line, text = list(text)))
}

adv_add_after <- function(file, line, text) {
  list(list(line = line, text = c(file$text[line], as.list(text))))
}

# The key and value of each line, as written, and its `type`.
adv_rules <- function(file) {
  text <- sub("^\xef\xbb\xbf", "", adv_text(file), useBytes = TRUE)
  text <- sub("#.*$", "", text, useBytes = TRUE)
  has <- grepl(":", text, fixed = TRUE, useBytes = TRUE)
  key <- ifelse(has, sub(":.*$", "", text, useBytes = TRUE), "")
  key <- ascii_lower(gsub("^[ \t]+|[ \t]+$", "", key, useBytes = TRUE))
  value <- ifelse(has, sub("^[^:]*:", "", text, useBytes = TRUE), "")
  value <- gsub("^[ \t]+|[ \t]+$", "", value, useBytes = TRUE)
  type <- rep("", length(key))
  type[startsWith(key, "disa") | startsWith(key, "dissa")] <- "disallow"
  type[startsWith(key, "allow")] <- "allow"
  type[grepl("^user-?_? ?agent", key)] <- "agent"
  list(key = key, value = value, type = type)
}

# --- Who is asked ------------------------------------------------------------

# The crawlers a file is read as: on each matcher every name the file has and
# one it does not have, the crawlers their matcher treats apart, and the AI
# fetchers on their own readers.
adv_crawlers <- function(files) {
  names <- unlist(lapply(files, function(file) {
    rules <- adv_rules(file)
    value <- rules$value[rules$type == "agent"]
    hit <- regexpr("^[A-Za-z_-]+", value, useBytes = TRUE)
    regmatches(value, hit)
  }))
  names <- unique(ascii_lower(names))
  own <- c(names, "advnobody")
  asked <- list(
    google = c(own, "googlebot", "googlebot-image", "adsbot-google"),
    bing = c(own, "bingbot", "adidxbot"),
    yandex = c(own, "yandex", "yandexbot", "yandexadditional",
               "yandexadditionalbot"),
    rfc9309 = own
  )
  asked <- lapply(asked, unique)
  data.frame(
    reader = c(rep(names(asked), lengths(asked)), "chatgpt", "claude",
               "gemini"),
    token = c(unlist(asked, use.names = FALSE), ai_fetcher_readers$key),
    stringsAsFactors = FALSE
  )
}

# Whether each crawler may fetch each path in each body, as an array of path by
# crawler by body; NA where its matcher refuses the body.
adv_ask <- function(bodies, crawlers, paths) {
  size <- c(length(paths), nrow(crawlers), length(bodies))
  at <- arrayInd(seq_len(prod(size)), size)
  out <- logical(prod(size))
  by <- crawlers$reader[at[, 2L]]
  for (reader in unique(by)) {
    rows <- which(by == reader)
    out[rows] <- adv_read(reader, bodies, at[rows, 3L], paths[at[rows, 1L]],
                          crawlers$token[at[rows, 2L]])
  }
  array(out, size)
}

adv_read <- function(reader, bodies, k, path, token) {
  url <- paste0("https://example.com", path)
  if (reader == "google") {
    found <- match_google_batch_v1(bodies[k], url, token,
                                   google_crawler_profiles_v1(token, TRUE))
    return(found$url_decision == "allow")
  }
  if (reader %in% ai_fetcher_readers$reader) {
    out <- logical(length(k))
    for (body in unique(k)) {
      rows <- which(k == body)
      found <- evaluate_supplied_v1(bodies[[body]], url[rows], reader = reader,
                                    decision_only = TRUE)
      out[rows] <- found$url_decision == "allow"
    }
    return(out)
  }
  partial_allow_read(reader, bodies, k, path, token)$allowed
}

# --- Which paths -------------------------------------------------------------

# Paths that tell the rules `values` apart: each pattern with its `*` filled in
# two ways, at its end and going on; a path no rule names; and `more`.
adv_paths <- function(values, more = character()) {
  values <- unique(values[substr(values, 1L, 1L) %in% c("/", "*")])
  values <- sub("^[*]", "/*", sub("[$]$", "", values))
  stem <- unique(c(gsub("*", "", values, fixed = TRUE),
                   gsub("*", "adv", values, fixed = TRUE)))
  stem <- stem[nchar(stem, "bytes") < 1500L]
  paths <- unique(c(more, "/", "/advneutral", "/?advq=1",
                    outer(stem, c("", "adv", "/", "?advq=1"), paste0)))
  adv_sendable(paths)
}

# The paths a URL can hold, bytes outside ASCII percent-encoded, without the
# dot segments and `#` that a URL parser takes out.
adv_sendable <- function(paths) {
  paths <- vapply(paths, function(path) {
    bytes <- charToRaw(path)
    raw <- bytes > as.raw(0x7e) | bytes <= as.raw(0x20)
    text <- rawToChar(bytes, multiple = TRUE)
    text[raw] <- sprintf("%%%02X", as.integer(bytes[raw]))
    paste(text, collapse = "")
  }, "", USE.NAMES = FALSE)
  keep <- startsWith(paths, "/") & !grepl("/[.]{1,2}(/|$|[?])", paths) &
    !grepl("#", paths, fixed = TRUE) & !startsWith(paths, "//")
  unique(paths[keep])
}

# Which of `paths` the pattern `value` matches, as every matcher has it for
# plain ASCII patterns.
adv_matches <- function(value, paths) {
  if (!substr(value, 1L, 1L) %in% c("/", "*")) {
    return(logical(length(paths)))
  }
  value <- adv_escape(value)
  end <- endsWith(value, "$")
  parts <- strsplit(sub("[$]$", "", value), "*", fixed = TRUE)[[1L]]
  if (endsWith(sub("[$]$", "", value), "*")) {
    parts <- c(parts, "")
  }
  quoted <- gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", parts)
  upper <- function(x) gsub("(%[0-9a-f]{2})", "\\U\\1", x, perl = TRUE,
                            ignore.case = TRUE)
  grepl(paste0("^", paste(upper(quoted), collapse = ".*"), if (end) "$"),
        upper(paths))
}

adv_escape <- function(value) {
  bytes <- charToRaw(value)
  text <- rawToChar(bytes, multiple = TRUE)
  raw <- bytes > as.raw(0x7e)
  text[raw] <- sprintf("%%%02X", as.integer(bytes[raw]))
  paste(text, collapse = "")
}

# --- Who follows a line ------------------------------------------------------

# A path no file names. Its rule is longer than any that could overrule it.
adv_marker <- paste0("/advmarker-", strrep("m", 80L))

# Which crawlers follow the group that holds each of `lines`: those a rule put
# after the line blocks.
adv_follow <- function(file, lines, crawlers) {
  if (length(lines) == 0L) {
    return(logical(nrow(crawlers)))
  }
  rule <- paste("Disallow:", adv_marker)
  bodies <- lapply(lines, function(line) {
    adv_body(adv_apply(file, adv_add_after(file, line, rule)))
  })
  # Asked with nothing after it too, where an Allow of its own opens the path.
  seen <- adv_ask(bodies, crawlers, adv_marker)
  rowSums(matrix(is.na(seen) | !seen, nrow(crawlers))) > 0L
}

# Which crawlers the User-agent line `text` names, each by its own matcher.
adv_named <- function(text, crawlers) {
  body <- c(if (is.raw(text)) text else charToRaw(text),
            charToRaw(paste0("\nDisallow: ", adv_marker, "\n")))
  seen <- as.vector(adv_ask(list(body), crawlers, adv_marker))
  !is.na(seen) & !seen
}

# --- What each row tells a reader to do --------------------------------------

# A goal is a function of the `crawlers` asked, the file `before` and the one
# `after`, giving a list of:
# - `open` and `shut`: which crawlers may gain a path, and which may lose one;
# - `where`: the patterns whose paths may change, NULL for any path;
# - `must`: what has to hold afterwards, a list of lists of `who` (crawlers),
#   `path` and `allowed`;
# - `star`: patterns of `User-agent: *`. No path that a crawler named nowhere
#   may fetch is shut, and each pattern shuts some path.
adv_goal <- function(open = NULL, shut = NULL, where = NULL, must = list(),
                     star = character()) {
  list(open = open, shut = shut, where = where, must = must, star = star)
}

# Cleanup: no crawler may notice.
adv_same <- function(crawlers, before, after) adv_goal()

adv_case <- function(what, edits, goal = adv_same) {
  list(what = what, edits = edits, goal = goal)
}

# The numbers in "line 5", "lines 2, 5 and 7-9". NULL for "lines 3-90 (40
# rules)", which does not say which lines they are.
adv_numbers <- function(text) {
  if (length(text) == 0L || grepl("rules)", text, fixed = TRUE)) {
    return(NULL)
  }
  parts <- regmatches(text, gregexpr("[0-9]+(-[0-9]+)?", text))[[1L]]
  unlist(lapply(strsplit(parts, "-", fixed = TRUE), function(x) {
    seq(as.integer(x[[1L]]), as.integer(x[[length(x)]]))
  }))
}

adv_lines <- "lines? [0-9]+(?:-[0-9]+)?(?:(?:, | and )[0-9]+(?:-[0-9]+)?)*"

# The parts of `message` that `pattern` captures; NULL without a match.
adv_capture <- function(pattern, message) {
  hit <- regmatches(message, regexec(pattern, message, perl = TRUE))[[1L]]
  if (length(hit) == 0L) NULL else hit[-1L]
}

# The User-agent lines of the group that holds rule line `line`, as Google
# groups them.
adv_agents_of <- function(file, line) {
  groups <- adv_groups(file)
  own <- groups$rules$group[match(line, groups$rules$line)]
  groups$agents$line[groups$agents$group %in% own]
}

adv_groups <- function(file) {
  google_body_reading(adv_body(file), all = TRUE)$groups
}

# The value of the rule on `line`, as written.
adv_value <- function(file, line) adv_rules(file)$value[line]

adv_type <- function(file, line) adv_rules(file)$type[line]

# The rule lines, and the User-agent lines, of the group that holds `line`, a
# line of either kind, as Google groups them.
adv_group_rules <- function(file, line) {
  groups <- adv_groups(file)
  groups$rules$line[groups$rules$group %in% adv_group_of(groups, line)]
}

adv_group_of <- function(groups, line) {
  c(groups$agents$group[groups$agents$line %in% line],
    groups$rules$group[groups$rules$line %in% line])[1L]
}

# The goal of a change to the rule on `line`: only crawlers that follow its
# group may notice, those of the file `before` or, for a line put in, of the one
# `after`; only on paths of the patterns `where`; and only as `open` and `shut`
# say.
adv_rule_goal <- function(line, where, open = TRUE, shut = TRUE) {
  function(crawlers, before, after) {
    who <- adv_follow(before, line, crawlers)
    adv_goal(open = who & open, shut = who & shut, where = where)
  }
}

# A rule put in the group of `line`, or in place of it: an Allow may open its
# paths only, a Disallow shut them.
adv_put_goal <- function(line, text) {
  allow <- grepl("^allow", text, ignore.case = TRUE)
  adv_rule_goal(line, sub("^[^:]*: *", "", text), open = any(allow),
                shut = !all(allow))
}

# The goal of a change to who is named: only crawlers that the User-agent lines
# `text` name may notice, or that `lines` of the file name.
adv_agent_goal <- function(text = character(), lines = integer()) {
  function(crawlers, before, after) {
    who <- adv_named_any(before, lines, crawlers)
    for (one in text) {
      named <- adv_named(one, crawlers)
      if (grepl("^User-agent: *[*]", one)) {
        agents <- adv_groups(before)$agents
        named <- named &
          !adv_named_any(before, agents$line[!agents$global], crawlers)
      }
      who <- who | named
    }
    adv_goal(open = who, shut = who)
  }
}

# `line` taken out, or an empty `Allow:` in its place where no other line in
# `rules` is left to end the User-agent lines of its group.
adv_take_out <- function(line, rules) {
  if (length(setdiff(rules, line)) > 0L) adv_delete(line) else
    adv_replace(line, "Allow:")
}

adv_policy_line <- "User-agent: __usage_ai-training"

# "Use a separate `User-agent: __usage_ai-training` group": one at the end of
# the file, unless its last User-agent lines still wait for a rule.
adv_policy_group <- function(message, file) {
  if (!grepl("use a separate `User-agent: __usage_ai-training` group", message,
             fixed = TRUE)) {
    return(list())
  }
  type <- adv_rules(file)$type
  if (utils::tail(c("rule", type[nzchar(type)]), 1L) == "agent") {
    return(list())
  }
  list(adv_case(
    "add a policy group",
    adv_add_after(file, length(file$text), c("", adv_policy_line,
                                             "Disallow: /")),
    adv_agent_goal(adv_policy_line)
  ))
}

# "To open it for all of them, write line 3 as `Allow: /x`; if not, delete it."
adv_open_for_all <- function(message, line, file) {
  said <- adv_capture(paste0(
    "write (this line|line [0-9]+) as `(Allow: [^`]*)`",
    "(?:; if not, delete (it|", adv_lines, "))?"
  ), message)
  if (is.null(said)) {
    return(list())
  }
  at <- if (said[[1L]] == "this line") line else adv_numbers(said[[1L]])
  gone <- if (said[[3L]] == "it") at else adv_numbers(said[[3L]])
  c(list(adv_case("open it for all", adv_replace(at, said[[2L]]),
                  adv_put_goal(at, said[[2L]]))),
    if (length(gone) > 0L) {
      list(adv_case("delete the Allow", adv_delete(gone),
                    adv_rule_goal(gone, adv_value(file, gone), open = FALSE)))
    })
}

# Rules a row says to add to the group of `line`, after its last rule.
adv_add_rules <- function(what, file, line, text) {
  last <- max(adv_group_rules(file, line))
  adv_case(what, adv_add_after(file, last, text), adv_put_goal(last, text))
}

# A rule written in another way, in place.
adv_rewrite <- function(what, file, line, value) {
  key <- if (adv_type(file, line) == "allow") "Allow: " else "Disallow: "
  adv_case(what, adv_replace(line, paste0(key, value)),
           adv_rule_goal(line, c(adv_value(file, line), value)))
}

# The User-agent lines a joined row names besides its own, and what the row
# says to do about them.
adv_joined <- function(message, line, file) {
  agents <- adv_groups(file)$agents
  first <- adv_agents_of_agent(agents, line)
  earlier <- first[first < line]
  at <- function(pattern) {
    adv_numbers(adv_capture(paste0(pattern, "(", adv_lines, ")"), message))
  }
  ends <- at("end (?:its|their) group before ")
  own <- at("own rules before ")
  moved <- at("move ")
  held <- at("delete ")
  between <- setdiff(seq(min(first), line), agents$line)
  blank <- between[adv_rules(file)$key[between] == ""]
  shares <- adv_agent_goal(lines = earlier)
  cases <- list(
    if (grepl("remove the blank or comment lines", message, fixed = TRUE)) {
      adv_case("remove the blank lines", adv_delete(blank), shares)
    },
    if (length(own) > 0L) {
      adv_case("rules of its own", adv_add_after(file, own - 1L,
                                                 "Disallow: /advown"), shares)
    },
    if (length(ends) > 0L) {
      adv_case("end the group", adv_add_after(file, ends - 1L, "Disallow:"),
               shares)
    },
    if (length(moved) > 0L) {
      adv_case("move the lines", c(
        adv_delete(moved),
        adv_add_after(file, length(file$text), file$text[moved])
      ), shares)
    },
    if (length(held) > 0L) {
      adv_case("delete the User-agent line", adv_delete(held),
               adv_agent_goal(lines = held))
    }
  )
  Filter(Negate(is.null), cases)
}

adv_agents_of_agent <- function(agents, line) {
  agents$line[agents$group %in% agents$group[agents$line %in% line]]
}

# "Name a crawler on line 3, or delete line 3 if the rule belongs to the group
# Google starts at line 1."
adv_orphan <- function(message, line, file) {
  name <- adv_numbers(adv_capture(paste0("Name a crawler on (", adv_lines, ")"),
                                  message))
  if (is.null(name)) {
    return(list())
  }
  gone <- adv_numbers(adv_capture(paste0("or delete (", adv_lines, ")"),
                                  message))
  more <- adv_capture("between line ([0-9]+) and line ([0-9]+)", message)
  rules <- adv_rules(file)
  if (!is.null(more)) {
    span <- seq(as.integer(more[[1L]]), as.integer(more[[2L]]))
    gone <- c(gone, span[rules$type[span] == "agent" &
                           !nzchar(rules$value[span])])
  }
  text <- "User-agent: advnew"
  c(list(adv_case("name a crawler", adv_replace(name, text),
                  function(crawlers, before, after) {
      who <- adv_named(text, crawlers) | adv_follow(before, line, crawlers)
      adv_goal(open = who, shut = who)
    })),
    if (length(gone) > 0L) {
      list(adv_case("delete the empty lines", adv_delete(gone),
                    function(crawlers, before, after) {
        who <- adv_follow(before, line, crawlers) |
          adv_follow(after, line - sum(gone < line), crawlers)
        adv_goal(open = who, shut = who)
      }))
    })
}

# "These groups could be one, with nothing between its User-agent lines."
adv_one_group <- function(message, line, file) {
  groups <- adv_groups(file)
  at <- adv_numbers(sub("^([^,]*?) give their crawlers.*$", "\\1", message))
  if (!grepl("these groups could be one", message, fixed = TRUE) ||
        grepl(" more", sub(" give their crawlers.*$", "", message),
              fixed = TRUE)) {
    return(list())
  }
  of <- vapply(at, function(x) adv_group_of(groups, x), 0)
  agents <- lapply(of, function(g) groups$agents$line[groups$agents$group == g])
  rules <- lapply(of, function(g) groups$rules$line[groups$rules$group == g])
  first <- agents[[1L]]
  list(adv_case("one group", c(
    adv_delete(c(first[-1L], unlist(agents[-1L]), unlist(rules))),
    list(list(line = first[[1L]],
              text = file$text[c(unlist(agents), rules[[1L]])]))
  )))
}

# "Put their rules in one group": the later group's rules after the earlier's.
adv_merge_groups <- function(message, line, file) {
  if (!grepl("put their rules in one group", message, fixed = TRUE)) {
    return(list())
  }
  groups <- adv_groups(file)
  earlier <- adv_numbers(adv_capture(
    paste0("as (", adv_lines, ") in (?:an )?earlier group"), message
  ))
  to <- max(adv_group_rules(file, earlier[[1L]]))
  from <- adv_group_rules(file, line)
  own <- groups$agents$line[groups$agents$group %in% adv_group_of(groups, line)]
  list(adv_case(
    "one group", c(adv_delete(c(own, from)),
                   adv_add_after(file, to, file$text[from]))
  ))
}

# "To block these crawlers, write `Disallow: /*` on line 33: ... it wins in the
# package's Google and Bing matchers, but not in its Yandex matcher."
adv_block_again <- function(message, file) {
  said <- adv_capture("To block [^,]*, write `([^`]*)` on line ([0-9]+):",
                      message)
  if (is.null(said)) {
    return(list())
  }
  at <- as.integer(said[[2L]])
  list(adv_case("block again", adv_replace(at, said[[1L]]),
                function(crawlers, before, after) {
    who <- adv_follow(before, at, crawlers)
    sure <- who & crawlers$reader %in% c("google", "bing")
    adv_goal(shut = who, must = lapply(c("/", "/advneutral"), function(path) {
      list(who = sure, path = path, allowed = FALSE)
    }))
  }))
}

# "To let GPTBot in, add `Allow: /` to the group at line 32" or "change line 33
# to `Allow: /`", and "To block GPTBot, change line 33 to `Disallow: /`", beside
# text marked as Cloudflare's. Only the crawlers of that group may notice.
adv_beside_marked <- function(message, file) {
  way <- function(what, pattern, edits, open) {
    said <- adv_capture(pattern, message)
    if (is.null(said)) {
      return(list())
    }
    at <- as.integer(said[[1L]])
    list(adv_case(what, edits(at), function(crawlers, before, after) {
      groups <- adv_groups(before)
      own <- adv_group_of(groups, at)
      who <- adv_named_any(
        before, groups$agents$line[groups$agents$group %in% own], crawlers
      )
      adv_goal(open = if (open) who, shut = if (!open) who, must = list(
        list(who = who, path = "/advneutral", allowed = open)
      ))
    }))
  }
  c(way("let in", "To let [^,]* in, change line ([0-9]+) to `Allow: /`[.]",
        function(at) adv_replace(at, "Allow: /"), TRUE),
    way("let in", "in, add `Allow: /` to the group at line ([0-9]+)[.]",
        function(at) {
          adv_add_after(file, max(adv_group_rules(file, at)), "Allow: /")
        }, TRUE),
    way("block", "To block [^,]*, change line ([0-9]+) to `Disallow: /`[.]",
        function(at) adv_replace(at, "Disallow: /"), FALSE))
}

# "Repeat these Disallows and the Allow on line 3 in it", or "in the group at
# line 4": the `*` rules on those lines, after the group's last rule.
adv_repeat_star <- function(message, line, file) {
  said <- adv_capture(paste0(
    "repeat th(?:is|ese) Disallows?(?: and the Allows? on (", adv_lines,
    "))? in (?:it|the group at line ([0-9]+))[.]"
  ), message)
  if (is.null(said)) {
    return(list())
  }
  listed <- sub(paste0("^.*? apply to (?:it|them): (.*?)[.] ",
                       "(?:A named|This group|These groups).*$"),
                "\\1", message, perl = TRUE)
  lost <- as.integer(unlist(regmatches(listed, gregexpr(
    "(?<=[(]line )[0-9]+(?=[)])", listed, perl = TRUE
  ))))
  more <- adv_capture("and ([0-9]+) more$", listed)
  if (!is.null(more)) {
    # The reader has to look the others up.
    every <- adv_star_disallows(file)
    if (length(every) != length(lost) + as.integer(more)) {
      return(list(adv_case("lines not named", list())))
    }
    lost <- every
  }
  at <- if (nzchar(said[[2L]])) as.integer(said[[2L]]) else line
  allows <- if (nzchar(said[[1L]])) adv_numbers(said[[1L]])
  list(adv_repeat_case(file, at, lost, allows, star = adv_value(file, lost)))
}

# The distinct Disallows of the `*` groups.
adv_star_disallows <- function(file) {
  groups <- adv_groups(file)
  star <- groups$agents$group[groups$agents$global]
  own <- groups$rules[groups$rules$group %in% star &
                        groups$rules$type == "disallow" &
                        !groups$rules$empty, ]
  own$line[!duplicated(own$key)]
}

# `disallows` and `allows`, lines of the file, copied to the end of the group of
# line `at`, and the Allows `drop` taken out of it, with an empty `Allow:` in
# their place if `keep`.
adv_repeat_case <- function(file, at, disallows, allows = integer(),
                            drop = integer(), keep = FALSE, must = NULL,
                            star = character()) {
  last <- max(adv_group_rules(file, at))
  left <- if (keep) list("Allow:") else list()
  own <- if (last %in% drop) left else file$text[last]
  copied <- file$text[c(disallows, allows)]
  edits <- c(
    lapply(setdiff(drop, last), function(line) list(line = line, text = left)),
    list(list(line = last, text = c(own, copied)))
  )
  adv_case("repeat the rules", edits, function(crawlers, before, after) {
    who <- adv_follow(before, unique(c(last, drop)), crawlers)
    adv_goal(shut = who, star = star, must = lapply(must, function(path) {
      list(who = who, path = path, allowed = FALSE)
    }))
  })
}

# "Repeat the Disallow on line 2 and the Allow on line 4 in this group and
# remove the Allow on line 8, leaving an empty `Allow:` in its place."
adv_reopened <- function(message, line, file) {
  said <- sub("^.* meant to stay blocked for (?:it|them), ", "", message,
              perl = TRUE)
  if (said == message) {
    return(list())
  }
  at <- function(pattern) {
    adv_numbers(adv_capture(sprintf(pattern, adv_lines), said))
  }
  into <- adv_capture("in the group at line ([0-9]+)", said)
  paths <- unlist(regmatches(message, gregexpr("/[^ ]*(?= [(]allowed by)",
                                               message, perl = TRUE)))
  list(adv_repeat_case(
    file, if (is.null(into)) line else as.integer(into),
    at("repeat the Disallows? on (%s)"),
    at("repeat the Disallows? on .*? and the Allows? on (%s) in "),
    at("remove the Allows? on (%s)"),
    grepl("leaving an empty `Allow:`", said, fixed = TRUE),
    must = paths[!grepl("...", paths, fixed = TRUE)]
  ))
}

# By code, a function of a row's `message` and `line` and the `file` that gives
# the cases (adv_case()) of its advice: list() where it gives none.
adv_cases <- list(
  # The line never decides anything, so a reader may take it out, unless the
  # row says to keep it or it stands in text marked as Cloudflare's.
  disallow_tied_by_allow = function(message, line, file) {
    if (grepl("(The Disallow is|Both lines are) in text marked", message)) {
      return(list())
    }
    again <- adv_block_again(message, file)
    if (length(again) > 0L) {
      return(again)
    }
    if (grepl("Keep the line", message, fixed = TRUE)) {
      return(list(adv_case("empty Allow in its place",
                           adv_replace(line, "Allow:"))))
    }
    list(adv_case("delete it", adv_delete(line)))
  },
  duplicate_rule = function(message, line, file) {
    if (!startsWith(message, "Rule has no effect")) {
      return(list())
    }
    if (grepl("Keep the line", message, fixed = TRUE)) {
      return(list(adv_case("empty Allow in its place",
                           adv_replace(line, "Allow:"))))
    }
    list(adv_case("delete it", adv_delete(line)))
  },
  user_agent_duplicate_in_group = function(message, line, file) {
    if (!grepl("can be deleted", message, fixed = TRUE)) {
      return(list())
    }
    list(adv_case("delete it", adv_delete(line)))
  },
  # Two ways out, each for all the crawlers the row names: let them in, or keep
  # them out. Another crawler of the same groups may not notice.
  empty_disallow_with_full_block = function(message, line, file) {
    adv_empty_disallow(message, line, file)
  },
  # "Delete the line. If that leaves its group with no rule, write an empty
  # `Allow:` there": the line does nothing now, so nobody may notice.
  accepted_directive_prefix_redundant = function(message, line, file) {
    if (!grepl("Delete the line.", message, fixed = TRUE)) {
      return(adv_policy_group(message, file))
    }
    c(list(adv_case("delete it",
                    adv_take_out(line, adv_group_rules(file, line)))),
      adv_policy_group(message, file))
  },
  accepted_directive_prefix_canceled = function(message, line, file) {
    adv_cases$accepted_directive_prefix_redundant(message, line, file)
  },
  # A line that blocks something by now: take it out, or write it as a rule that
  # every reader takes as one.
  accepted_directive_prefix_live = function(message, line, file) {
    rules <- adv_group_rules(file, line)
    plain <- rules[grepl("^(Allow|Disallow):", adv_text(file)[rules],
                         useBytes = TRUE)]
    value <- adv_value(file, line)
    write <- paste("Disallow:", value)
    c(list(
      adv_case("delete it", adv_take_out(line, plain),
               adv_rule_goal(line, value, shut = FALSE)),
      adv_case("write Disallow", adv_replace(line, write),
               adv_put_goal(line, write))
    ), adv_policy_group(message, file))
  },
  accepted_directive_prefix = function(message, line, file) {
    adv_policy_group(message, file)
  },
  content_signal_directive = function(message, line, file) {
    adv_policy_group(message, file)
  },
  # "Give the policy token a separate group, after a group that ends in an Allow
  # or Disallow line."
  ai_training_token_stacked = function(message, line, file) {
    rules <- adv_group_rules(file, line)
    agents <- adv_agents_of_agent(adv_groups(file)$agents, line)
    own <- agents[ascii_lower(adv_value(file, agents)) == "__usage_ai-training"]
    if (length(rules) == 0L || length(own) == length(agents)) {
      return(list())
    }
    list(adv_case("a group of its own", c(
      adv_delete(own),
      adv_add_after(file, max(rules), c(adv_policy_line, file$text[rules]))
    ), adv_agent_goal(adv_policy_line)))
  },
  wildcard_disallows_not_inherited = adv_repeat_star,
  allow_reopens_wildcard_disallow = adv_reopened,
  allow_opens_for_some = adv_open_for_all,
  disallow_tied_for_some = adv_open_for_all,
  # "To open it for all of them, add `Allow: /d/$` and `Allow: /d$` to this
  # group."
  allow_index_opens_folder = function(message, line, file) {
    said <- regmatches(message, gregexpr(
      "(?<=add |such as )`Allow: [^`]*`( and `[^`]*`)?", message,
      perl = TRUE
    ))[[1L]]
    lapply(said, function(text) {
      text <- gsub("`", "", strsplit(text, "` and `", fixed = TRUE)[[1L]],
                   fixed = TRUE)
      adv_add_rules("make the readers agree", file, line, text)
    })
  },
  # "Add the escaped form as a second rule and keep the raw one."
  bing_rule_raw_non_ascii = function(message, line, file) {
    if (!grepl("Add the escaped form", message, fixed = TRUE)) {
      return(list())
    }
    key <- if (adv_type(file, line) == "allow") "Allow: " else "Disallow: "
    text <- paste0(key, adv_escape(adv_value(file, line)))
    list(adv_case("add the escaped form", adv_add_after(file, line, text),
                  adv_put_goal(line, text)))
  },
  # "To restrict them, name `OAI-SearchBot` in this group."
  named_group_not_obeyed = function(message, line, file) {
    if (!grepl("name `OAI-SearchBot` in this group", message, fixed = TRUE)) {
      return(list())
    }
    text <- "User-agent: OAI-SearchBot"
    list(adv_case("name OAI-SearchBot", adv_add_after(file, line, text),
                  function(crawlers, before, after) {
      named <- adv_named(text, crawlers)
      # It leaves the `*` rules, or follows two groups as one.
      leaves <- grepl("no longer follows|read as one", message)
      adv_goal(open = named & leaves,
               shut = named | crawlers$reader == "chatgpt")
    }))
  },
  rule_cut_by_nul = function(message, line, file) {
    bytes <- file$text[[line]]
    cut <- file
    cut$text[[line]] <- bytes[seq_len(match(as.raw(0L), bytes) - 1L)]
    list(adv_case(
      "remove the NUL", adv_replace(line, bytes[bytes != as.raw(0L)]),
      adv_rule_goal(line, c(adv_value(file, line), adv_value(cut, line)))
    ))
  },
  # "Add 'Disallow: /*.js?' to the group."
  rule_end_anchor_query = function(message, line, file) {
    said <- sub("^.*?, add ", "", message, perl = TRUE)
    text <- regmatches(said, gregexpr("(?<=')Disallow: [^']*(?=')", said,
                                      perl = TRUE))[[1L]]
    if (said == message || length(text) == 0L) {
      return(list())
    }
    list(adv_add_rules("block the query", file, line, text))
  },
  # "One rule holds one path. ... Write one line for each path in its place:
  # `Disallow: /a/` and `Disallow: /b/`."
  rule_inner_whitespace = function(message, line, file) {
    text <- regmatches(message, gregexpr("(?<=`)(Dis)?[Aa]llow: [^`]+", message,
                                         perl = TRUE))[[1L]]
    if (length(text) == 0L) {
      return(list())
    }
    goal <- adv_put_goal(line, text)
    list(adv_case("write one line for each", list(list(line = line,
                                                       text = text)),
                  function(crawlers, before, after) {
      out <- goal(crawlers, before, after)
      # Claude-User drops a last `/`, so ask for what is below the folder.
      paths <- sub("/$", "/x", sub("^[^:]*: ", "", text))
      out$must <- lapply(paths, function(path) {
        list(who = adv_follow(before, line, crawlers), path = path,
             allowed = startsWith(text[[1L]], "Allow"))
      })
      out
    }))
  },
  rule_invalid_percent_escape = function(message, line, file) {
    list(adv_rewrite("write %25", file, line, gsub(
      "%(?![0-9A-Fa-f]{2})", "%25", adv_value(file, line), perl = TRUE,
      useBytes = TRUE
    )))
  },
  rule_lowercase_escape = function(message, line, file) {
    list(adv_rewrite("write upper case", file, line, gsub(
      "(%[0-9A-Fa-f]{2})", "\\U\\1", adv_value(file, line), perl = TRUE,
      useBytes = TRUE
    )))
  },
  rule_missing_leading_slash = function(message, line, file) {
    path <- adv_capture("(?:path and query instead:|meant the path) '([^']*)'",
                        message)
    if (is.null(path)) list() else
      list(adv_rewrite("write the path", file, line, path))
  },
  rule_without_user_agent = adv_orphan,
  user_agent_cut = function(message, line, file) {
    text <- adv_capture("write `(User-agent: [^`]*)` alone", message)
    if (is.null(text)) list() else
      list(adv_case("write the name alone", adv_replace(line, text),
                    adv_agent_goal(c(text, adv_text(file)[line]))))
  },
  user_agent_near_miss = function(message, line, file) {
    name <- adv_capture("Write `([^`]*)` if that crawler is meant", message)
    text <- paste("User-agent:", name)
    if (is.null(name)) list() else
      list(adv_case("correct the name", adv_replace(line, text),
                    adv_agent_goal(c(text, adv_text(file)[line]))))
  },
  user_agent_product_name = function(message, line, file) {
    text <- adv_capture("add a `(User-agent: [^`]*)` line", message)
    if (is.null(text)) list() else
      list(adv_case("add the crawler's name", adv_add_after(file, line, text),
                    adv_agent_goal(text)))
  },
  user_agent_groups_same_rules = adv_one_group,
  user_agent_repeated_group = function(message, line, file) {
    c(adv_merge_groups(message, line, file), adv_block_again(message, file),
      adv_beside_marked(message, file))
  },
  user_agent_joined_across_blank = adv_joined,
  user_agent_joined_across_directive = adv_joined,
  byte_order_mark = function(message, line, file) {
    if (!grepl("without a byte-order mark", message, fixed = TRUE)) {
      return(list())
    }
    first <- adv_text(file)[[1L]]
    list(adv_case("save it without the mark", adv_replace(
      1L, file$text[[1L]][-(1:3)]
    ), function(crawlers, before, after) {
      agents <- adv_groups(after)$agents
      own <- agents$line[agents$group %in% adv_group_of(adv_groups(after), 1L)]
      who <- adv_named_any(after, own, crawlers)
      adv_goal(open = who, shut = who)
    }))
  }
)

# Sentences that tell a reader to do something, one for each of `messages`:
# TRUE where the row's advice has to be read by adv_cases.
adv_tells <- function(messages) {
  verbs <- paste("add", "change", "delete", "drop", "encode", "end", "give",
                 "keep", "leave", "make", "merge", "move", "name", "narrow",
                 "put", "remove", "repeat", "replace", "save", "separate",
                 "split", "swap", "use", "write", sep = "|")
  # Not an edit, or one whose very point is to change how the file is read.
  known <- c(
    "^Whether .*, so keep this line", "or a rule may be lost",
    "if this is a UTF-16 file, re-save it as UTF-8",
    "remove the NUL bytes[.]$"
  )
  asks <- paste0("^(If [^,]*(, [^,]*)?, |To [^,]*, |or |and |for [^;]*; )?",
                 "(", verbs, ") ")
  vapply(strsplit(messages, "(?<=[.;:]) ", perl = TRUE), function(x) {
    x <- x[!grepl(paste(known, collapse = "|"), x, perl = TRUE)]
    any(grepl(asks, x, ignore.case = TRUE, perl = TRUE))
  }, NA)
}

# "If a is meant to be let in, change line 2 to an empty `Disallow:`; if it is
# meant to be kept out, change line 5 to `Disallow: /`." For a line that
# crawlers outside the row share: "give it a group of its own with the same
# rules, but with an empty `Disallow:` instead of line 2".
adv_empty_disallow <- function(message, line, file) {
  if (!grepl("meant to be let in", message, fixed = TRUE)) {
    return(list())
  }
  said <- sub("^.* meant to be let in, ", "", message)
  said <- strsplit(said, paste0("; if (it is|they are) meant to be kept out",
                                "( of all other paths)?, "))[[1L]]
  row <- adv_empty_disallow_names(message, file)
  Map(function(text, rule, allowed) {
    lines <- adv_numbers(adv_capture(paste0("(", adv_lines, ")"), text))
    own <- grepl("of (its|their) own", text)
    if (is.null(lines) || grepl(" more", message, fixed = TRUE)) {
      return(NULL)
    }
    edits <- if (grepl("^delete", text)) {
      adv_delete(lines)
    } else if (own) {
      adv_own_group(file, lines, row, rule)
    } else {
      adv_replace(lines, rule)
    }
    adv_case(if (allowed) "let in" else "keep out", edits,
             function(crawlers, before, after) {
      who <- adv_named_any(before, row, crawlers)
      adv_goal(open = who & allowed, shut = who & !allowed, must = lapply(
        c("/", "/advneutral"), function(path) {
          list(who = who, path = path, allowed = allowed)
        }
      ))
    })
  }, said, c(if (grepl("`Allow: /`", said[[1L]], fixed = TRUE)) "Allow: /" else
    "Disallow:", "Disallow: /"), c(TRUE, FALSE),
  USE.NAMES = FALSE)
}

# The User-agent lines whose crawlers such a row speaks of: those whose merged
# groups hold a full block and an empty `Disallow:`, the full block the row
# stands on among them, and no Allow.
adv_empty_disallow_names <- function(message, file) {
  groups <- adv_groups(file)
  agents <- groups$agents
  rules <- groups$rules
  key <- ifelse(agents$global, "*", agents$key)
  root <- !is.na(rules$key) & rules$key == "disallow /"
  empty <- rules$type == "disallow" & rules$empty
  # An Allow of some paths leaves the row standing (#235).
  allow <- rules$type == "allow" &
    grepl("^(/[*]*|/?[*]+[$]?)$", rules$value)
  at <- as.integer(adv_capture("[(]line ([0-9]+)[)]", message))
  keys <- unique(key[nzchar(key)])
  hit <- vapply(keys, function(k) {
    own <- rules$group %in% agents$group[key == k]
    any(own & empty) && !any(own & allow) &&
      identical(rules$line[own & root][1L], at)
  }, NA)
  agents$line[key %in% keys[hit]]
}

# Which crawlers the User-agent lines `lines` name, each by its own matcher. A
# `*` stands for those that no line of the file names.
adv_named_any <- function(file, lines, crawlers) {
  agents <- adv_groups(file)$agents
  names <- function(lines) {
    text <- unique(file$text[lines])
    Reduce(`|`, lapply(text, adv_named, crawlers), logical(nrow(crawlers)))
  }
  star <- lines[agents$global[match(lines, agents$line)]]
  out <- names(setdiff(lines, star))
  if (length(star) > 0L) {
    out <- out | names(star) & !names(agents$line[!agents$global])
  }
  out
}

# Takes the User-agent lines `names` out of the groups of rule lines `lines`,
# and puts a group of their own after each, with `rule` in place of those lines.
adv_own_group <- function(file, lines, names, rule) {
  groups <- adv_groups(file)
  of <- groups$rules$group[match(lines, groups$rules$line)]
  unlist(lapply(unique(of), function(group) {
    own <- intersect(groups$agents$line[groups$agents$group == group], names)
    rules <- groups$rules$line[groups$rules$group == group]
    text <- file$text[rules]
    text[rules %in% lines] <- list(rule)
    last <- max(rules)
    c(adv_delete(own), adv_add_after(file, last, c(file$text[own], text)))
  }), recursive = FALSE)
}

# --- The comparison ----------------------------------------------------------

# What goes wrong when a reader follows `case` in `file`: a character vector,
# empty where only what its goal names changes. `most` rule values are asked
# about in a long file, those of the lines edited among them.
adv_problems <- function(file, case, most = 40L) {
  after <- adv_apply(file, case$edits)
  crawlers <- adv_crawlers(list(file, after))
  goal <- case$goal(crawlers, file, after)
  must <- vapply(goal$must, `[[`, "", "path")
  paths <- adv_paths(adv_asked_values(file, after, case$edits, most),
                     adv_sendable(as.character(must)))
  answers <- adv_ask(list(adv_body(file), adv_body(after)), crawlers, paths)
  was <- matrix(answers[, , 1L], length(paths))
  is <- matrix(answers[, , 2L], length(paths))
  inside <- if (is.null(goal$where)) rep(TRUE, length(paths)) else {
    Reduce(`|`, lapply(goal$where, adv_matches, paths), logical(length(paths)))
  }
  may <- function(who) {
    outer(inside, if (is.null(who)) logical(nrow(crawlers)) else who, `&`)
  }
  as_star <- if (length(goal$star) > 0L) {
    was[, adv_star_column(crawlers)]
  } else {
    matrix(FALSE, length(paths), nrow(crawlers))
  }
  opened <- which(!was & is & !may(goal$open), arr.ind = TRUE)
  shut <- which(was & !is & (!may(goal$shut) | as_star), arr.ind = TRUE)
  idle <- goal$star[vapply(goal$star, function(value) {
    !any((was & !is)[adv_matches(value, paths), ])
  }, NA)]
  who <- paste(crawlers$reader, crawlers$token)
  broken <- unlist(lapply(goal$must, function(x) {
    got <- is[match(adv_sendable(x$path), paths), x$who]
    who[x$who][!is.na(got) & got != x$allowed]
  }))
  out <- c(
    sprintf("opens %s for %s", paths[opened[, 1L]], who[opened[, 2L]]),
    sprintf("shuts %s for %s", paths[shut[, 1L]], who[shut[, 2L]]),
    if (length(broken) > 0L) {
      paste("does not do what it promises for", broken)
    },
    sprintf("does nothing with %s", idle)
  )
  if (length(out) == 0L) character() else paste0(case$what, ": ", out)
}

# The column of the crawler no file names, for each crawler's matcher; an AI
# fetcher's groups are Google's.
adv_star_column <- function(crawlers) {
  key <- ifelse(crawlers$reader %in% ai_fetcher_readers$reader, "google",
                crawlers$reader)
  match(paste(key, "advnobody"), paste(crawlers$reader, crawlers$token))
}

adv_asked_values <- function(file, after, edits, most) {
  read <- function(file) {
    rules <- adv_rules(file)
    rules$value[rules$type %in% c("allow", "disallow")]
  }
  old <- adv_rules(file)$value[vapply(edits, `[[`, 0, "line")]
  new <- setdiff(read(after), read(file))
  all <- unique(read(file))
  all <- all[unique(round(seq(1, length(all), length.out = most)))]
  unique(c(utils::head(new, most), old, all[!is.na(all)]))
}

# Every fault of the advice in a body's rows, as a data frame of `code`,
# `line` and `problem` (the first of each case). A row that tells a reader to do
# something no function of adv_cases reads is one too.
adv_faults <- function(body, codes = NULL, most = 40L) {
  if (is.character(body)) {
    body <- charToRaw(paste(c(body, ""), collapse = "\n"))
  }
  rows <- robots_validate_text(body, per_line = TRUE)$diagnostics
  if (!is.null(codes)) {
    rows <- rows[rows$code %in% codes, , drop = FALSE]
  }
  file <- adv_file(body)
  tells <- adv_tells(rows$message)
  out <- lapply(seq_len(nrow(rows)), function(i) {
    read <- adv_cases[[rows$code[[i]]]]
    cases <- if (!is.null(read)) {
      read(rows$message[[i]], rows$line[[i]], file)
    }
    found <- vapply(cases, function(case) {
      c(adv_problems(file, case, most), NA)[[1L]]
    }, "")
    found <- found[!is.na(found)]
    if (tells[[i]] && length(cases) == 0L) {
      found <- paste("nobody follows:", rows$message[[i]])
    }
    data.frame(code = rep(rows$code[[i]], length(found)),
               line = rep(rows$line[[i]], length(found)), problem = found,
               stringsAsFactors = FALSE)
  })
  do.call(rbind, c(list(data.frame(code = character(), line = integer(),
                                   problem = character())), out))
}

adv_none <- function(lines, codes = NULL) {
  expect_identical(adv_faults(lines, codes)$problem, character(),
                   info = paste(lines, collapse = " | "))
}
