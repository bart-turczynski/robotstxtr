# The text that Cloudflare puts above a site's own robots.txt, between two
# comment lines of its own (#279). The owner can't edit it in the site's file,
# so the rows that name one of its lines say whose it is. Someone can also
# have pasted it, so they say "marked as Cloudflare's".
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
  !is.na(line) & line > block[["first"]] & line < block[["last"]]
}

# Where the setting is, as the page gives it.
cloudflare_setting <- paste(
  "In Cloudflare's Security Settings, see \"Enable Bot Preference Sync\"",
  "under \"AI Crawler and Agent access policies\"."
)

# The user_agent_repeated_group message (repeated_group_message(), whose
# arguments these are) where one of the groups stands in the marked text: whose
# it is, what the groups do together, and the effect on the site's own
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

# Describe a single pair of groups only. For a longer chain the row lists
# earlier groups, so a rule in a later group would be out of place. Require
# plain, literal paths and the recognized block. Anything else still gets the
# group and tie rows, with the marked lines identified.
cloudflare_effect <- function(doc) {
  rules <- doc$groups$rules
  agents <- doc$groups$agents
  by_group <- split(seq_len(nrow(rules)), rules$group)
  plain <- doc$folding$one_row && !doc$body_truncated && !doc$has_bom &&
    !doc$groups$bing_unavailable && !any(agents$hidden | agents$cut) &&
    !any(doc$nul_counts > 0L) && !any(lengths(doc$raw_lines) > 1024L) &&
    all(grepl("^([*]|[A-Za-z_-]+)$", agents$value, useBytes = TRUE)) &&
    all(same_rules_line_kind(doc$raw_lines[agents$line]) == "agent") &&
    all(same_rules_line_kind(doc$raw_lines[rules$line]) == "rule")
  function(of) {
    if (!plain || length(of) != 2L || of[[2L]] %in% doc$groups$marked) {
      return(NULL)
    }
    marked <- by_group[[as.character(of[[1L]])]]
    own <- by_group[[as.character(of[[2L]])]]
    if (length(marked) != 1L ||
          !cloudflare_holds(doc$marked, rules$line[marked]) ||
          !all(grepl("^/[A-Za-z0-9_/-]*$", rules$value[own],
                     useBytes = TRUE))) {
      return(NULL)
    }
    cloudflare_pair(rules[marked, ], rules[own, ])
  }
}

# The one marked rule applies to every path. A longer literal path wins
# wherever it matches. Only an identical slash can tie.
cloudflare_pair <- function(marked, own) {
  root <- own$value == "/"
  if (marked$type == "allow") {
    blocked <- own$line[root & own$type == "disallow"]
    if (length(blocked) > 0L) {
      return(sprintf(
        paste("`Allow: /` on line %d cancels the site's own",
              "`Disallow: /` on line %d."),
        marked$line, blocked[[1L]]
      ))
    }
    return(sprintf(paste(
      "Nothing needs to change here: `Allow: /` on line %d cancels none of the",
      "site's own rules."
    ), marked$line))
  }
  opened <- own$line[root & own$type == "allow"]
  if (length(opened) > 0L) {
    return(sprintf(
      paste("The site's own `Allow: /` on line %d wins over",
            "`Disallow: /` on line %d."),
      opened[[1L]], marked$line
    ))
  }
  if (all(own$type == "disallow")) {
    if (any(root)) {
      return("Both groups have `Disallow: /`. Nothing needs to change here.")
    }
    sprintf(paste(
      "`Disallow: /` on line %d also blocks paths outside the site's own",
      "Disallow rules."
    ), marked$line)
  }
}

# The disallow_tied_by_allow rows (tied_disallow_diagnostics()), with the
# source of either line identified where the markers cover it.
cloudflare_tied <- function(tied, doc) {
  if (is.null(doc$marked) || length(tied) == 0L) {
    return(tied)
  }
  lapply(tied, function(row) {
    marked <- cloudflare_holds(doc$marked, c(row$allow_line, row$line))
    note <- if (all(marked)) {
      "Both lines are in text marked as Cloudflare's."
    } else if (marked[[1L]]) {
      c(sprintf("Line %d is in text marked as Cloudflare's.", row$allow_line),
        if (length(tied) == 1L) cloudflare_edit(doc, row))
    } else if (marked[[2L]]) {
      "The Disallow is in text marked as Cloudflare's."
    }
    row$message <- paste(c(row$message, note), collapse = " ")
    row
  })
}

# Only the recognized block and one plain group of the site's own. Checking
# every other line rules out a shared group, an extra Allow (including one in
# another group), and directives a matcher might read differently. Limit the
# names to the example's distinct tokens to bound the number of trials.
cloudflare_edit <- function(doc, row) {
  if (!doc$folding$one_row || doc$body_truncated ||
        doc$groups$bing_unavailable || any(doc$nul_counts > 0L) ||
        !lines_fit_size_limits(length(doc$stored_bytes), bytes = 1L)) {
    return(NULL)
  }
  agents <- doc$groups$agents
  named <- agents$key[!agents$global]
  if (any(agents$cut) || anyDuplicated(named) ||
        !all(named %in% cloudflare_example)) {
    return(NULL)
  }
  raw <- doc$raw_lines
  outside <- which(!cloudflare_holds(doc$marked, seq_along(raw)))
  site <- outside[same_rules_line_kind(raw[outside]) != "blank"]
  if (length(site) != 2L || site[[1L]] <= doc$marked[["last"]] ||
        site[[2L]] != row$line ||
        !identical(raw[[site[[1L]]]], charToRaw("User-agent: *")) ||
        !identical(raw[[row$line]], charToRaw("Disallow: /"))) {
    return(NULL)
  }
  after <- append(doc$bytes, charToRaw("*"), doc$lines$last_byte[[row$line]])
  if (cloudflare_edit_works(list(doc$bytes, after), named, row)) {
    sprintf(paste(
      "To block crawlers that follow `User-agent: *`, write `Disallow: /*`",
      "on line %d. It beats `Allow: /` in the package's Google and Bing",
      "matchers. In its Yandex and RFC 9309 matchers, `Allow: /` still wins."
    ), row$line)
  }
}

# All patterns here are / or /* and match every path. Ask each matcher about
# the root and a longer path in the two complete files, for a token the file
# doesn't name and every token it does. Verify the winning lines as well.
cloudflare_edit_works <- function(bodies, named, row) {
  token <- rep(c(unnamed_token_v1(bodies[[1L]]), named), each = 2L)
  path <- rep(c("/", "/a"), length(named) + 1L)
  before <- seq_along(token)
  after <- before + length(token)
  same <- before > 2L
  for (reader in c("google", "bing", "yandex", "rfc9309")) {
    found <- partial_allow_read(reader, bodies, rep(1:2, each = length(token)),
                                rep(path, 2L), rep(token, 2L))
    wins <- reader %in% c("google", "bing")
    line <- if (wins) row$line else row$allow_line
    if (!isTRUE(all(
      found$allowed[1:2], found$line[1:2] == row$allow_line,
      found$allowed[after[1:2]] == !wins, found$line[after[1:2]] == line,
      found$allowed[before[same]] == found$allowed[after[same]],
      found$line[before[same]] == found$line[after[same]]
    ))) {
      return(FALSE)
    }
  }
  TRUE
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
    return(!anyDuplicated(ascii_lower(text[kind == "h"])) &&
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
