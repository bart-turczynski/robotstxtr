# A rule written as a regular expression (rule_regular_expression, #282).
# robots.txt knows only `*` and a final `$`, so `/.*\.pdf$` asks for a backslash
# in the URL and blocks no PDF. A wrong warning is worse than a missing one, so
# a rule is read only where it has one of four clear shapes
# (regex_rule_shapes()), and gets a row only where a URL it was written for can
# be built (regex_rule_sample()) and none of the package's four matchers match
# the rule to that URL. The plain form is offered only where the whole rule
# turns into one (regex_rule_plain()) and all four match that to the URL.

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
  # A group with a rule for dot files may mean just those in a folder too.
  dot <- rules$group[rules$value %in% c("/.*", "/*/.*", "/.*$", "/*/.*$")]
  folder <- startsWith(piece[match(rules$value[at], value)], "/")
  at <- at[!folder | !rules$group[at] %in% dot]
  lines <- rules$line[at]
  sample <- regex_rule_sample(value)
  matched <- regex_rule_readers(value, sample)
  sample[is.na(matched) | matched > 0L] <- NA
  plain <- regex_rule_plain(value)
  plain[is.na(sample)] <- NA
  matched <- regex_rule_readers(plain, sample)
  plain[is.na(matched) | matched < 4L] <- NA
  of <- match(rules$value[at], value)
  keep <- !is.na(sample[of]) & !lines %in% nul_cut
  at <- at[keep]
  of <- of[keep]
  out <- slash_rows(rules$type[at], rules$line[at], regex_rule_message(
    rules$type[at], value[of], piece[of], sample[of], plain[of],
    regex_rule_twin(rules, at, plain[of])
  ))
  out <- out[order(out$line), , drop = FALSE]
  rownames(out) <- NULL
  attr(out, "lines") <- lines
  out
}

# Find clear signs in the path only. Query parameters can hold literal
# brackets and choices. Require a folder name before /.* and a boundary
# after it, so /.*, /*/.*, /index.* and /images/.*.jpg stay quiet.
# Drop long lines before matching. The folder scan starts only at the
# beginning and stops at the first wildcard. No URL is built for a group
# that starts with (?, such as a lookahead.
regex_rule_shapes <- function(value) {
  out <- rep(NA_character_, length(value))
  read <- which(nchar(value, "bytes") <= 500L)
  short <- value[read]
  read <- read[grepl("[.][*]|[\\[(]", short, useBytes = TRUE) &
                 grepl("^[/*][!-~]*$", short, useBytes = TRUE) &
                 !grepl("\\\\[A-Za-z]|\\\\\\\\|[)][*]|[(][?]", short,
                        useBytes = TRUE)]
  path <- sub("[?=].*$", "?", value[read], useBytes = TRUE)
  range <- "(0-9|1-9|a-z|A-Z|a-f|A-F)"
  word <- "[A-Za-z0-9_.%/-]+"
  shapes <- c(
    "\\\\[.]",
    sprintf("\\[[_-]?(%s[_-]?)+\\]", range),
    sprintf("\\(%s([|]%s)+\\)", word, word),
    "^/[._~/-]*[A-Za-z0-9][A-Za-z0-9._~/-]*/[.](?=[*](/|[$]?$))"
  )
  for (shape in shapes) {
    at <- which(is.na(out[read]))
    hit <- regexpr(shape, path[at], perl = TRUE, useBytes = TRUE)
    out[read[at[hit > 0L]]] <- regmatches(path[at], hit)
  }
  out
}

# Build one example, never evaluating a rule as a regular expression.
# Read simple ranges, choices and repetitions. Skip what is left over.
regex_rule_sample <- function(value) {
  steps <- list(
    c("[$]$", ""),
    c("\\\\[.][*]?", "\001"),
    c("\\\\([/_?=&-])", "\\1"),
    c("\\[[_-]?[01]-9[^]]*\\][+*?]?", "1"),
    c("\\[[_-]?a-[zf][^]]*\\][+*?]?", "a"),
    c("\\[[_-]?A-[ZF][^]]*\\][+*?]?", "A"),
    c("[.][*+][?]?", "x"),
    c("\\(([^()|]*)([|][^()]*)?\\)[+?]?", "\\1"),
    c("/[?]$", "/"),
    c("[*]+", "x"),
    c("\001", ".")
  )
  for (step in steps) {
    value <- gsub(step[[1L]], step[[2L]], value, useBytes = TRUE)
  }
  # Only short, exact repeats. Never expand an arbitrary count from a file.
  repeat_at <- grep("{", value, fixed = TRUE)
  if (length(repeat_at) > 0L) {
    part <- value[repeat_at]
    counts <- gregexpr("[aA1][{][1-9][}]", part, useBytes = TRUE)
    found <- regmatches(part, counts)
    regmatches(part, counts) <- lapply(found, function(x) {
      strrep(substr(x, 1L, 1L), as.integer(substr(x, 3L, 3L)))
    })
    value[repeat_at] <- part
  }
  value <- ifelse(startsWith(value, "/"), value, paste0("/", value))
  fine <- grepl("^/[A-Za-z0-9._~/?=&%,:;@!-]*$", value, useBytes = TRUE) &
    url_safe_path(value, value)
  ifelse(fine, value, NA_character_)
}

# The robots.txt pattern that says the same as the regular expression `value`,
# or NA unless every part of it has just one reading: `\.` is a dot, `.*` is
# `*`, at the end nothing, and a `?` is one that a parameter and its `=`
# follow. A `*` after a letter can be a wildcard or a repeat, and brackets,
# choices and `+` have no plain form.
regex_rule_plain <- function(value) {
  sure <- !grepl("[][(){}|^+]|\\\\[^./_?=&-]|\\\\.[*]|[A-Za-z0-9_%~-][*]",
                 value, useBytes = TRUE)
  out <- sub("[.][*][$]?$", "", value, useBytes = TRUE)
  out <- gsub("([^\\])[.][*]", "\\1*", out, useBytes = TRUE)
  left <- gsub("\\\\.", "", out, useBytes = TRUE)
  left <- gsub("[?][A-Za-z0-9_-]+=", "", left, useBytes = TRUE)
  out <- gsub("\\\\(.)", "\\1", out, useBytes = TRUE)
  sure <- sure & !grepl("[?.]", left, useBytes = TRUE) &
    !grepl("[*][*]|[*][$]?$", out, useBytes = TRUE) &
    grepl("[A-Za-z0-9]", out, useBytes = TRUE) & out != value &
    nchar(out, "bytes") <= 100L
  sure[sure] <- vapply(out[sure], rule_value_sendable, NA)
  ifelse(sure, out, NA_character_)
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

# The line of the first rule with each `plain` form that the group of the rule
# `at` already has, with its type; NA for none.
regex_rule_twin <- function(rules, at, plain) {
  key <- function(k, value) paste(rules$group[k], rules$type[k], value)
  every <- seq_len(nrow(rules))
  line <- rules$line[match(key(at, plain), key(every, rules$value))]
  ifelse(is.na(plain), NA_integer_, line)
}

regex_rule_message <- function(type, value, piece, sample, plain, twin) {
  allow <- type == "allow"
  key <- ifelse(allow, "Allow", "Disallow")
  verb <- ifelse(allow, "open", "block")
  advice <- ifelse(
    !is.na(twin),
    sprintf(" Line %d already has the plain form, '%s: %s'.", twin, key, plain),
    sprintf(paste0(" The plain form is '%s: %s'. That line does %s URLs ",
                   "such as '%s', so use it only if you mean that."),
            key, plain, verb, sample)
  )
  advice[is.na(plain)] <- ""
  sprintf(paste0(
    "'%s' reads like a regular expression. In robots.txt only '*' and a ",
    "final '$' are special, so crawlers take '%s' literally, and this %s ",
    "%ss practically nothing. It misses '%s', for example.%s"
  ), query_parameter_cap(value, 60L), piece, key, verb, sample, advice)
}
