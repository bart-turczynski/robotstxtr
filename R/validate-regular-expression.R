# A rule that reads like a regular expression (rule_regular_expression, #282).
# Check the rule on its own. Even a straightforward rewrite can change which
# URLs the file allows, so the warning explains the syntax without an edit.

# One row for each rule of `groups` that reads like a regular expression, in
# line order: `line`, `directive`, `message`. Not for a rule in `nul_cut`, as
# what the file meant past the NUL is unknown, and not for the AI-training
# token's (slash_groups()). The attribute "lines" holds the lines of every rule
# with such a shape, with a row or not: no other check advises on one of those
# as if it were a plain pattern.
regex_rule_diagnostics <- function(groups, nul_cut = integer()) {
  agents <- slash_groups(groups)$agents
  rules <- groups$rules
  named <- agents$group[agents$global | nzchar(agents$uncut)]
  value <- unique(rules$value[rules$group %in% named])
  piece <- regex_rule_shapes(value)
  value <- value[!is.na(piece)]
  piece <- piece[!is.na(piece)]
  if (length(value) == 0L) {
    return(structure(slash_rows(character()), lines = integer()))
  }
  at <- which(rules$value %in% value & rules$group %in% named)
  lines <- rules$line[at]
  matched <- regex_rule_readers(value, regex_rule_sample(value))
  of <- match(rules$value[at], value)
  keep <- !is.na(matched[of]) & matched[of] == 0L & !lines %in% nul_cut
  at <- at[keep]
  of <- of[keep]
  out <- slash_rows(rules$type[at], rules$line[at], regex_rule_message(
    rules$type[at], value[of], piece[of]
  ))
  out <- out[order(out$line), , drop = FALSE]
  rownames(out) <- NULL
  attr(out, "lines") <- lines
  out
}

# Look only in the path. Query parameters can hold literal brackets and
# choices. A dot before a star can mean a literal dot even after a slash.
regex_rule_range <- "\\[[_-]?((0-9|1-9|a-z|A-Z|a-f|A-F)[_-]?)+\\]"
regex_rule_word <- "[A-Za-z0-9_.%/-]+"

regex_rule_shapes <- function(value) {
  out <- rep(NA_character_, length(value))
  read <- which(nchar(value, "bytes") <= 500L)
  short <- value[read]
  read <- read[grepl("[\\[(]", short, useBytes = TRUE) &
                 grepl("^[/*][!-~]*$", short, useBytes = TRUE) &
                 !grepl("\\\\[A-Za-z]|\\\\\\\\|[)][*]|[(][?]", short,
                        useBytes = TRUE)]
  path <- sub("[?=].*$", "", value[read], useBytes = TRUE)
  choice <- sprintf("\\(%s([|]%s)+\\)", regex_rule_word, regex_rule_word)
  for (shape in c("\\\\[.]", regex_rule_range, choice)) {
    at <- which(is.na(out[read]))
    hit <- regexpr(shape, path[at], perl = TRUE, useBytes = TRUE)
    out[read[at[hit > 0L]]] <- regmatches(path[at], hit)
  }
  out
}

# Pick a member of each range. Read a short exact count only on the range
# itself, before taking any parentheses away. Never run a rule as a regex.
regex_rule_sample <- function(value) {
  ranges <- gregexpr(paste0(regex_rule_range, "([+*]|[{][1-9][}])?"),
                     value, perl = TRUE, useBytes = TRUE)
  regmatches(value, ranges) <- lapply(regmatches(value, ranges), function(x) {
    member <- sub("^\\[[_-]?(.).*", "\\1", x, useBytes = TRUE)
    n <- ifelse(endsWith(x, "}"), substr(x, nchar(x) - 1L, nchar(x) - 1L), "1")
    strrep(member, as.integer(n))
  })
  # Keep an escaped question mark. An unescaped one could introduce a
  # query or mark an optional part. Leave it and unsupported syntax out.
  choice <- sprintf("\\((%s)([|]%s)*\\)[+]?", regex_rule_word, regex_rule_word)
  steps <- list(
    c("[$]$", ""),
    c("\\\\[?]", "\001"),
    c("\\\\[.]", "\002"),
    c("[.][*+]", "x"),
    c(choice, "\\1"),
    c("[*]", ""),
    c("\002", ".")
  )
  for (step in steps) {
    value <- gsub(step[[1L]], step[[2L]], value, useBytes = TRUE)
  }
  value <- ifelse(startsWith(value, "/"), value, paste0("/", value))
  fine <- grepl("^/[A-Za-z0-9._~/=&%,:;@!\001-]*$", value, useBytes = TRUE)
  value <- gsub("\001", "?", value, fixed = TRUE)
  fine <- fine & url_safe_path(value, sub("[?].*", "", value, useBytes = TRUE))
  ifelse(fine, value, NA_character_)
}

# How many of the Google, Bing, Yandex and RFC 9309 matchers match each
# of `pattern`, as the only rule of a file, to the URL path `path` beside it; NA
# where one of the two is NA or a matcher does not answer.
regex_rule_readers <- function(pattern, path) {
  out <- rep(NA_integer_, length(pattern))
  at <- which(!is.na(pattern) & !is.na(path))
  if (length(at) == 0L) {
    return(out)
  }
  bodies <- lapply(paste0("User-agent: *\nDisallow: ", pattern[at], "\n"),
                   charToRaw)
  found <- lapply(c("google", "bing", "yandex"), function(reader) {
    !partial_allow_read(reader, bodies, seq_along(at), path[at],
                        rep("witness", length(at)))$allowed
  })
  out[at] <- Reduce(`+`, found) + regex_rule_rfc(pattern[at], path[at])
  out
}

# Run the RFC 9309 matcher in groups of at most 100. Parsing a separate
# file for each pattern dominates the time on a long list. As in
# rfc9309_answers_at_p_v1(), but before the decision keep only matches of
# each path against its own pattern. Compare values, since the reader
# drops duplicate lines. Even a rule matching every path in its group
# cannot decide another rule's answer or force a second read.
regex_rule_rfc <- function(pattern, path) {
  target <- rfc9309_request_targets_v1(paste0("https://example.test", path))
  x <- rfc9309_reading_p_v1()
  i <- seq_along(pattern)
  unlist(lapply(split(i, (i - 1L) %/% 100L), function(at) {
    body <- paste0("User-agent: *\n",
                   paste0("Disallow: ", pattern[at], "\n", collapse = ""))
    shared <- rfc9309_body_context_v1(charToRaw(body))
    batch <- rfc9309_batch_v1(shared, target[at], "witness", -Inf)
    read <- rfc9309_stages_v1(batch, rfc9309_group_v1(seq_along(at)), x)
    stage <- read$matches
    hits <- stage$hits
    own <- read$selected$value[hits$place] == pattern[at[hits$row]]
    stage$hits <- lapply(hits, "[", own)
    !rfc9309_decide_v1(stage, x)$allow
  }), use.names = FALSE)
}

regex_rule_message <- function(type, value, piece) {
  effect <- ifelse(type == "allow", "Allow may fail to open",
                   "Disallow may fail to block")
  sprintf(paste0(
    "'%s' reads like a regular expression. In robots.txt only '*' and a ",
    "final '$' are special. Crawlers take '%s' literally, so this %s ",
    "the URLs you intended."
  ), query_parameter_cap(value, 60L), piece, effect)
}
