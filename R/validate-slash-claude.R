# Claude-User and rules that end in `/`, where no rule_slash_split row says it
# (#235). Claude-User strips a trailing `/` from a non-root path before matching
# (`claude / strip_trailing_slash`, observed 2026-11-26), so it checks `/a/` as
# `/a`. rule_slash_split speaks of a literal rule that decides `/a` and `/a/`
# otherwise for every crawler of its group; the same holds for Claude-User alone
# with `/a/*`, `/*/a/` or `/caf%C3%A9/`, and with an Allow under
# `User-agent: *`. Where it checks a path in a second form too, with some
# escapes as plain characters (#246), a Disallow counts only if that form is
# open as well.

# The rows `found` of slash_split_diagnostics() with one more sentence for a
# Disallow and one for an Allow that Claude-User reads so, each unless a row
# says it already (`said`, a logical by type), on the row of the first such
# rule, or as a row of its own. Its "stopped" attribute is that of `found`, or
# else holds slash_stop()'s counts where the search ran out of `budget`. `skip`:
# lines left out.
slash_claude_more <- function(groups, found, said, written = NULL,
                              budget = NULL, skip = integer()) {
  named <- any(slash_claude_named(groups, groups$groups$group))
  stopped <- attr(found, "stopped")
  for (type in names(said)[!said]) {
    first <- slash_claude_first(groups, type, written, budget, skip)
    if (is.null(first$line)) {
      stopped <- if (is.null(stopped)) first$stopped else stopped
      next
    }
    message <- slash_claude_message(type, named, first)
    # A Disallow's row is on a User-agent line, so only an Allow has one.
    k <- which(found$type == "allow" & found$line == first$line)
    if (type == "allow" && length(k) == 1L) {
      found$message[[k]] <- paste(found$message[[k]], message)
    } else {
      row <- slash_rows(type, first$line, message)
      row$severity <- if (named && type == "disallow") "warning" else "info"
      found <- rbind(found, row)
    }
  }
  found <- found[order(found$line), , drop = FALSE]
  rownames(found) <- NULL
  attr(found, "stopped") <- stopped
  found
}

slash_claude_message <- function(type, named, first) {
  shown <- query_parameter_cap(first$short, 40L)
  paste0(
    "Claude-User, Anthropic's fetcher, ",
    if (!named) "gets this rule through `User-agent: *` and ",
    "strips a trailing '/' from a path before matching (observed 2026-11-26): ",
    "it checks '", shown, "/' as '", shown, "', ",
    if (type == "allow") {
      paste0("so this Allow does not open '", shown, "/' for it.")
    } else {
      paste0("which this Disallow does not match, so Claude-User may fetch '",
             shown, "/'.")
    }
  )
}

# The first rule of `type` that decides a path ending in `/` for Google's
# matcher, but not for Claude-User, which gets the other answer: its `line` and
# `short`, the path without the `/`; without `line` where there is none, and
# with `stopped` where `budget` (slash_budget()) ended the search. Rules are
# read some at a time, as most files have one near the top.
slash_claude_first <- function(groups, type, written = NULL, budget = NULL,
                               skip = integer()) {
  own <- slash_claude_groups(groups)
  at <- slash_claude_candidates(own$rules, type)
  at <- at[!own$rules$line[at] %in% skip]
  short <- slash_claude_short(own$rules$value[at])
  if (is.null(budget)) {
    budget <- slash_budget(own$rules, at)
  }
  done <- 0L
  while (done < length(at)) {
    k <- seq(done + 1L, min(length(at), 4L * done + 50L))
    read <- slash_claude_read(own, at[k], short[k], written[own$from], budget,
                              both = type == "disallow")
    hit <- which(read$ok)
    if (length(hit) > 0L) {
      hit <- k[[hit[[1L]]]]
      return(list(line = own$rules$line[[at[[hit]]]], short = short[[hit]]))
    }
    if (read$read < length(k)) {
      stopped <- slash_stop(own$rules, at, done + read$read)
      stopped$value <- paste0(short[[done + read$read + 1L]], "/")
      return(list(stopped = stopped))
    }
    budget <- budget - read$spent
    done <- done + length(k)
  }
  list()
}

# witness_pair_reading() of the rules `at` on their paths without and with the
# last `/`. With `both`, a rule is `ok` only if the form of `short` with plain
# characters (slash_claude_plain()) is allowed too.
slash_claude_read <- function(own, at, short, written, budget, both) {
  key <- own$agents$key
  read <- witness_pair_reading(own, at, key, short, paste0(short, "/"), "long",
                               written, budget)
  plain <- slash_claude_plain(short)
  two <- which(read$ok & both & !is.na(plain))
  if (length(two) == 0L) {
    return(read)
  }
  again <- witness_pair_reading(own, at[two], key, plain[two], plain[two],
                                "none", written, budget - read$spent)
  read$ok[two] <- again$ok
  read$spent <- read$spent + again$spent
  if (again$read < length(two)) {
    read$read <- two[[again$read + 1L]] - 1L
    read$ok[seq_along(at) > read$read] <- FALSE
  }
  read
}

# The form of each path in which Claude-User reads some escapes as plain
# characters, NA where it checks the path in one form only
# (agent_matcher_urls_v1()).
slash_claude_plain <- function(path) {
  out <- rep(NA_character_, length(path))
  at <- grep("%", path, fixed = TRUE, useBytes = TRUE)
  site <- "https://example.com"
  read <- agent_matcher_urls_v1(paste0(site, path[at]), "claude")
  two <- !is.na(read$written_url)
  out[at[two]] <- substring(read$url[two], nchar(site) + 1L)
  out
}

# `groups` as one group with the rules Claude-User gets: all those of the groups
# that name it, or else of the `*` groups (slash_claude_applies()), but no rule
# that repeats an earlier one, as it decides nothing. `from`, the index of each
# rule in `groups$rules`.
slash_claude_groups <- function(groups) {
  from <- which(slash_claude_applies(groups, seq_len(nrow(groups$rules))))
  from <- from[!duplicated(groups$rules[from, c("type", "value")])]
  rules <- groups$rules[from, , drop = FALSE]
  rules$group <- rep(1L, nrow(rules))
  list(rules = rules, from = from,
       agents = data.frame(group = 1L, global = FALSE, key = "claude-user"))
}

# The rules of `type` whose pattern matches a path that ends in `/`: it ends in
# one itself, before any `*` or `$`. Not one with a query, as Claude-User keeps
# the `/` there, nor one that no URL holds or that a URL parser would rewrite.
slash_claude_candidates <- function(rules, type) {
  path <- slash_claude_short(rules$value)
  which(
    rules$type == type & grepl("/[*]*[$]?$", rules$value, useBytes = TRUE) &
      nzchar(path) & grepl("^[/*]", rules$value) &
      !grepl("[^A-Za-z0-9._~!&'()+,;=:@%/-]|/$|//", path, useBytes = TRUE) &
      url_safe_path(path, path)
  )
}

# A pattern as a path without its last `/`, each `*` written `x`; "" for one
# that is no more than that `/`.
slash_claude_short <- function(value) {
  path <- sub("/[*]*[$]?$", "", value, useBytes = TRUE)
  path <- gsub("*", "x", path, fixed = TRUE, useBytes = TRUE)
  ifelse(grepl("^[^/]", path, useBytes = TRUE), paste0("/", path), path)
}
