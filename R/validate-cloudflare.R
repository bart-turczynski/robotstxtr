# The text that Cloudflare puts above a site's own robots.txt, between two
# comment lines of its own (#279). The owner can't edit it in the site's file,
# so the rows that name one of its lines say whose it is and give advice for the
# lines outside it. Someone can also have pasted it, so they say "marked as
# Cloudflare's".
#
# Source on developers.cloudflare.com, dated 2026-11-02, read on 2027-01-01:
# /bots/additional-configurations/managed-robots-txt/
# The page doesn't say what turning the setting off does.

# The two lines, byte for byte ("content" and "Content").
cloudflare_markers <- c(first = "# BEGIN Cloudflare Managed content",
                        last = "# END Cloudflare Managed Content")

# The lines of the first and the last marker in `raw_lines`, NULL for a file
# that hasn't got each of them once, in that order.
cloudflare_block <- function(raw_lines) {
  size <- lengths(raw_lines)
  at <- lapply(cloudflare_markers, function(marker) {
    bytes <- charToRaw(marker)
    near <- which(size == length(bytes))
    near[vapply(raw_lines[near], identical, NA, bytes)]
  })
  if (any(lengths(at) != 1L) || at$first > at$last) {
    return(NULL)
  }
  unlist(at)
}

# Whether each of `line` stands between the markers `block`
# (cloudflare_block()).
cloudflare_holds <- function(block, line) {
  if (is.null(block)) {
    return(logical(length(line)))
  }
  line > block[["first"]] & line < block[["last"]]
}

# Where the setting is, as the page gives it.
cloudflare_setting <- paste(
  "In Cloudflare's Security Settings, see \"Enable Bot Preference Sync\"",
  "under \"AI Crawler and Agent access policies\"."
)

# The user_agent_repeated_group message (repeated_group_message(), whose
# arguments these are) where one of the groups stands in the marked text: whose
# it is, what the groups do together, and what that asks of the site's own
# lines. `marked`: the first line there that names the crawler. `effect`: the
# sentences on it (cloudflare_effect()), or NULL.
cloudflare_group_message <- function(token, at, crawler, shown, n, splits,
                                     bing_apart, claude_user, tie, marked,
                                     effect) {
  text <- "text marked as Cloudflare's"
  merging <- c("Google", names(splits)[!splits])
  paste(c(
    sprintf(
      "`User-agent: %s` (line %d)%s names %s as %s%s %s%s.", token, at,
      if (marked == at) paste0(", in ", text, ",") else "",
      if (is.null(crawler)) {
        paste0("the same crawlers", if (!claude_user) ", except Claude-User,")
      } else {
        paste0(crawler, ",")
      },
      if (is.null(crawler)) "" else if (n > 1L) "do " else "does ",
      if (n > 1L) "lines" else "line",
      joined_and(as.character(shown), n - length(shown)),
      if (marked == at) "" else if (n > 1L) {
        sprintf("; line %d is in %s", marked, text)
      } else {
        paste0(", which is in ", text)
      }
    ),
    sprintf("%s %s %s.", joined_and(merging, 0L),
            if (length(merging) > 1L) "merge" else "merges",
            if (n > 1L) "these groups" else "the two groups"),
    if (!is.null(bing_apart)) {
      sprintf("On Bing, %s does not follow every one of them.", bing_apart)
    },
    if (nzchar(tie)) tie else effect
  ), collapse = " ")
}

# A function of groups: whether every engine reads them as Google does, so that
# what Google's rules show holds for all. It asks for a file whose User-agent,
# Allow and Disallow lines all have their plain spelling
# (same_rules_line_kind()), and names with nothing but letters, `-` and `_`.
# Nothing is read before the first question.
cloudflare_agree <- function(doc) {
  agents <- doc$groups$agents
  rules <- doc$groups$rules
  delayedAssign("plain", {
    raw <- doc$raw_lines
    !any(agents$hidden) && !doc$has_bom &&
      all(grepl("^([*]|[A-Za-z_-]+)$", agents$value, useBytes = TRUE)) &&
      all(grepl("^[!-~]*$", rules$value, perl = TRUE, useBytes = TRUE)) &&
      all(same_rules_line_kind(raw[agents$line]) == "agent") &&
      all(same_rules_line_kind(raw[rules$line]) == "rule")
  })
  delayedAssign("apart", {
    reach <- engine_reach(doc$groups, doc$views)
    same <- reach$bing_reads & reach$yandex_reads
    for (rule in reach[c("bing", "bingbot", "yandex")]) {
      same <- same & rule %in% c(NA, "all")
    }
    unique(agents$group[!same])
  })
  function(of) plain && !any(of %in% apart)
}

# A function of the groups `of` a crawler, its name or NULL for a `*` line, and
# its token: what the one rule for every path in the marked text does to the
# site's own rules, and what to change. NULL where that isn't sure: in a file
# with lines nobody read or that is near a size limit, where the readers differ
# on the groups (cloudflare_agree(), own_short_reader()), or where a rule of the
# site's own follows the marked text at once and so belongs to its last group.
cloudflare_effect <- function(doc) {
  rules <- doc$groups$rules
  agents <- doc$groups$agents
  there <- cloudflare_holds(doc$marked, rules$line)
  again <- cloudflare_block_again(doc, brief = TRUE)
  agree <- cloudflare_agree(doc)
  # What is left of a pattern without `*` and `$`. One of two bytes or more is
  # longer than `/` in every matcher.
  long <- nchar(gsub("[*$]", "", rules$value), "bytes") > 1L
  # The longest line that the advice adds.
  sure <- !doc$body_truncated && !doc$over_window &&
    lines_fit_size_limits(length(doc$stored_bytes), "Allow: /")
  by_group <- split(seq_along(there), rules$group)
  named <- split(agents$line, agents$group)
  said <- function(of, crawler, id) {
    at <- sort(unlist(by_group[as.character(of)], use.names = FALSE))
    mine <- at[!there[at]]
    theirs <- at[there[at]]
    if (length(theirs) != 1L || rules$value[[theirs]] != "/" ||
          any(rules$group[mine] %in% doc$groups$marked) || !agree(of) ||
          !all(is.na(own_short_reader(doc$own, rep(id, length(of)), of,
                                      rules)))) {
      return(NULL)
    }
    who <- if (is.null(crawler)) "these crawlers" else crawler
    line <- rules$line[[theirs]]
    short <- mine[!long[mine] & !rules$empty[mine]]
    if (rules$type[[theirs]] == "allow") {
      return(cloudflare_allow_effect(
        rules[short[rules$type[short] == "disallow"], ], line, who, again
      ))
    }
    if (!all(rules$value[short] == "/") ||
          any(rules$empty[mine] & rules$type[mine] == "allow")) {
      return(NULL)
    }
    group <- setdiff(of, doc$groups$marked)
    alone <- unlist(named[as.character(group)], use.names = FALSE)
    cloudflare_block_effect(rules[mine, ], line, who,
                            if (length(alone) == 1L) alone)
  }
  # The rows on one crawler share the answer.
  known <- new.env(parent = emptyenv())
  function(of, crawler, id) {
    if (sure && is.null(known[[id]])) {
      known[[id]] <- list(said(of, crawler, id))
    }
    if (sure) known[[id]][[1L]]
  }
}

# cloudflare_effect() of an `Allow: /` on `line`. `short`: the site's own
# Disallows that it can beat in some matcher.
cloudflare_allow_effect <- function(short, line, who, again) {
  if (nrow(short) == 0L) {
    return(sprintf(paste(
      "Nothing needs to change here: `Allow: /` on line %d cancels none of the",
      "site's own rules."
    ), line))
  }
  root <- short$line[short$value == "/"]
  longer <- short$line[short$value == "/*"]
  if (length(root) + length(longer) < nrow(short)) {
    return(NULL)
  }
  if (length(longer) > 0L) {
    return(sprintf(paste(
      "Nothing needs to change here for Google and Bing: `Disallow: /*` on",
      "line %d wins over `Allow: /` on line %d. In the package's Yandex",
      "matcher it does not."
    ), longer[[1L]], line))
  }
  c(sprintf(
    "`Allow: /` on line %d cancels the site's own `Disallow: /` on line %d.",
    line, root[[1L]]
  ), again(line, root[[1L]], "/", who))
}

# cloudflare_effect() of a `Disallow: /` on `line`. `mine`: the site's own rules
# for the crawler `who`. `alone`: the User-agent line of its own group, NULL
# where that group has other crawlers too, or there are several.
cloudflare_block_effect <- function(mine, line, who, alone) {
  root <- mine$value == "/"
  opens <- mine$line[root & mine$type == "allow"]
  empty <- mine$line[mine$empty]
  if (length(opens) > 0L) {
    return(c(sprintf(paste(
      "`Allow: /` on line %d wins over `Disallow: /` on line %d. If %s should",
      "be let in, nothing needs to change."
    ), opens[[1L]], line, who), if (!is.null(alone) &&
                                      sum(mine$type == "allow") == 1L &&
                                      length(empty) == 0L) {
      sprintf("To block %s, change line %d to `Disallow: /`.", who, opens)
    }))
  }
  if (length(empty) > 0L) {
    return(if (!is.null(alone) && nrow(mine) == 1L) sprintf(paste(
      "The empty Disallow on line %d does not cancel `Disallow: /` on line %d",
      "for Google and Bing. To let %s in, change line %d to `Allow: /`."
    ), empty, line, who, empty))
  }
  if (any(root)) {
    return("Both have `Disallow: /`, so nothing needs to change here.")
  }
  c(sprintf(paste(
    "`Disallow: /` on line %d blocks %s from every path that the site's own",
    "rules do not allow. If that is meant, nothing needs to change."
  ), line, who), if (!is.null(alone)) {
    sprintf("To let %s in, add `Allow: /` to the group at line %d.", who, alone)
  })
}

# A function of an Allow and a Disallow, by line, with the pattern `value`, and
# of the crawlers to name: how to block them again although the Allow, in the
# marked text, wins the tie. NULL where that isn't known. `/*` is longer than
# `/` for Google and Bing. The package's Yandex and RFC 9309 matchers omit
# the `*`. A longer Allow of every path would tie it, and one can follow what
# was read of the file. Nor where Bing or Yandex reads the groups otherwise
# (cloudflare_agree()). `brief`: without the reason and the setting, for the row
# on the groups; the row on the Disallow has them.
cloudflare_block_again <- function(doc, brief = FALSE) {
  rules <- doc$groups$rules
  exceptions <- rules$value[rules$type == "allow" &
                              nchar(rules$value, "bytes") > 1L]
  known <- !doc$body_truncated && !doc$over_window &&
    !any(wildcard_every_path(exceptions)) &&
    lines_fit_size_limits(length(doc$stored_bytes), bytes = 1)
  agree <- cloudflare_agree(doc)
  function(allow, disallow, value, who) {
    if (!known || value != "/" || !cloudflare_holds(doc$marked, allow) ||
          cloudflare_holds(doc$marked, disallow) ||
          !agree(rules$group[match(c(allow, disallow), rules$line)])) {
      return(NULL)
    }
    sprintf(paste(
      "To block %s, write `Disallow: /*` on line %d: %s in the package's",
      "Google and Bing matchers, but not in its Yandex matcher.%s%s"
    ), who, disallow, if (brief) "it wins" else {
      "it is longer than `Allow: /`, so it wins"
    }, if (length(exceptions) > 0L) {
      " Other Allow rules can still open paths."
    } else "", if (brief) "" else paste0(" ", cloudflare_setting))
  }
}

# The disallow_tied_by_allow rows `tied` (tied_disallow_diagnostics()), with
# what they add where one of the two lines stands in the marked text.
cloudflare_tied <- function(tied, doc) {
  if (is.null(doc$marked) || length(tied) == 0L) {
    return(tied)
  }
  rules <- doc$groups$rules
  again <- cloudflare_block_again(doc)
  lines <- vapply(tied, `[[`, integer(1L), "line")
  values <- rules$value[match(lines, rules$line)]
  Map(function(row, value) {
    marked <- cloudflare_holds(doc$marked, c(row$allow_line, row$line))
    note <- if (all(marked)) {
      "Both lines are in text marked as Cloudflare's."
    } else if (marked[[1L]]) {
      c(sprintf("Line %d is in text marked as Cloudflare's.", row$allow_line),
        again(row$allow_line, row$line, value, "these crawlers"))
    } else if (marked[[2L]]) {
      paste("The Disallow is in text marked as Cloudflare's.",
            "For this Disallow to take effect, the site's own Allow has to",
            "change.")
    }
    row$message <- paste(c(row$message, note), collapse = " ")
    row
  }, tied, values)
}

# --- One row for the text (#281) ---------------------------------------------

# One letter per nonblank line. The example on Cloudflare's page gives one
# crawler per group. The form with policy headings can pair two names.
cloudflare_lines <- c(
  s = "^user-agent: [*]$", a = "^allow: /$", d = "^disallow: /$",
  c = "^content-signal: (search=yes, ?)?ai-train=no(, ?use=reference)?$",
  n = "^user-agent: [a-z0-9_.-]+$",
  h = "^# (Training crawlers|AI Search crawlers|AI Agents)$"
)

# The names in the example, including for a shorter copy of it.
cloudflare_example <- c(
  "amazonbot", "applebot-extended", "bytespider", "ccbot", "claudebot",
  "google-extended", "gptbot", "meta-externalagent"
)

# Whether the lines between the markers `block` have that form and no other, so
# that nobody has changed the text by hand as far as the file can tell.
cloudflare_as_written <- function(block, raw_lines, nul_counts) {
  at <- seq_len(block[["last"]] - block[["first"]] - 1L) + block[["first"]]
  at <- at[lengths(raw_lines[at]) > 0L]
  if (length(at) == 0L || any(nul_counts[at] > 0L)) {
    return(FALSE)
  }
  text <- vapply(raw_lines[at], rawToChar, "")
  kind <- rep("-", length(at))
  for (letter in names(cloudflare_lines)) {
    kind[grepl(cloudflare_lines[[letter]], text, ignore.case = TRUE,
               perl = TRUE, useBytes = TRUE)] <- letter
  }
  shape <- paste(kind, collapse = "")
  if ("h" %in% kind) {
    return(!anyDuplicated(text[kind == "h"]) &&
             grepl("^(sc?a)?(h(n{1,2}d)+)+$", shape))
  }
  grepl("^(sc?a)?(nd)*$", shape) &&
    all(ascii_lower(substring(text[kind == "n"], 13L)) %in% cloudflare_example)
}

# The lines whose cleanup advice the one row stands for: `doc$marked` in a
# document with that text, as written, unless every row is asked for
# (`per_line`). NULL for none. `one_row` says whether the file gets the row at
# all. A file longer than Google reads gets neither: its checks see a part.
cloudflare_folding <- function(doc, per_line) {
  one_row <- !is.null(doc$marked) && !doc$over_window &&
    cloudflare_as_written(doc$marked, doc$raw_lines, doc$nul_counts)
  list(one_row = one_row, lines = if (one_row && !per_line) doc$marked)
}

# Whether each line of `line` is one whose rows are folded, and there is one.
cloudflare_folds <- function(folded, line) {
  length(line) > 0L && all(cloudflare_holds(folded, line))
}

# What the content_signal_directive row says.
content_signal_note <- paste(
  "Content-Signal comes from an expired Internet-Draft and no crawler operator",
  "documents honoring it; for an AI-training preference use a separate",
  "`User-agent: __usage_ai-training` group, not stacked under another",
  "User-agent line."
)

# The cloudflare_managed_text row, NULL for a file without one. Where it stands
# for other rows, it keeps what they say about an effect: the signals have none,
# and a group for Google-Extended also applies to another crawler.
cloudflare_row <- function(doc) {
  if (!isTRUE(doc$folding$one_row)) {
    return(NULL)
  }
  block <- doc$marked
  folded <- doc$folding$lines
  parsed <- doc$parsed
  signals <- parsed$has_directive & cloudflare_holds(folded, parsed$line) &
    parsed$type == "unknown"
  agents <- doc$groups$agents
  message <- c(
    sprintf(paste(
      "Lines %d-%d are marked as Cloudflare's. Cloudflare adds this text",
      "above the site's own rules."
    ), block[["first"]], block[["last"]]),
    cloudflare_setting,
    if (any(signals)) content_signal_note,
    if (google_family_folded(agents, folded)) {
      trimws(gemini_fetcher_note(agents), "left")
    },
    if (!is.null(folded)) {
      "Use `per_line = TRUE` for individual notes."
    }
  )
  data.frame(line = block[["first"]], directive = NA_character_,
             message = paste(message, collapse = " "))
}

# Whether the agent_family_partial row on Google's names is folded and would
# have said what a group for Google-Extended binds (gemini_fetcher_note()).
google_family_folded <- function(agents, folded) {
  names <- ai_vendor_tokens()
  google <- ascii_lower(names$token[names$vendor == "Google"])
  "google-extended" %in% agents$key &&
    cloudflare_folds(folded, agents$line[agents$key %in% google])
}
