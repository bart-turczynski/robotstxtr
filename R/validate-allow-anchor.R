# An Allow that ends in `$` beside a Disallow for the whole site
# (allow_end_anchor_query, #41): `Allow: /$` under `Disallow: /` opens `/` but
# not `/?utm_source=x`, as the `$` ends the match at the end of the path and
# query together. The control and the witness are those of
# rule_end_anchor_query (end_anchor_fillers()), so an Allow for one query alone
# (`Allow: /?x=1`) does not silence the note, and one for every query
# (`Allow: /?`) does. A candidate (allow_anchor_candidates()) is reported only
# when, for every crawler its group names, it decides the control and a Disallow
# that blocks every path decides the witness: a rule about the query itself
# (`Disallow: /*?`) or about a part of the site (`Disallow: /search` with
# `Allow: /search$`) says on purpose what the note would say. Budget, rows and
# the "stopped" attribute as in end_anchor_diagnostics(); `own` as in
# slash_split_diagnostics(), `skip` as in end_anchor_diagnostics().
allow_anchor_diagnostics <- function(groups, written = NULL, budget = NULL,
                                     own = NULL, skip = integer()) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  whole <- whole_site_disallow(rules)
  at <- if (any(whole)) allow_anchor_candidates(rules)
  at <- at[!rules$line[at] %in% skip]
  if (length(at) == 0L) {
    return(slash_rows(character()))
  }
  # Crawlers can have one each, so all of them count as the first one's line.
  first <- rules$line[whole][[1L]]
  as_one <- groups
  as_one$rules$line[whole] <- first
  as_one$rules$line <- allow_anchor_index_lines(as_one$rules, at)
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  read <- end_anchor_reads(as_one, at, written, budget, by = first)
  filler_pair_rows(groups, at, read, own, allow_anchor_claims,
                   allow_anchor_message,
                   valueless = claude_valueless_ends(rules$value[at], "$"))
}

# The line of each of `rules`, but that of the first candidate of `at` for a
# folder for each Allow of its index page and each other candidate for it:
# Google's matcher reads `Allow: /a/index.html` as `Allow: /a/$` too, and of
# equal rules, of whichever groups, names the first a crawler has.
allow_anchor_index_lines <- function(rules, at) {
  page <- "/index[.]htm[^/]*$"
  hit <- which(rules$type == "allow" &
                 grepl(page, rules$value, useBytes = TRUE))
  folder <- sub(page, "/$", rules$value[hit], useBytes = TRUE)
  equal <- c(hit, at[rules$value[at] %in% folder])
  same <- at[match(c(folder, rules$value[equal[-seq_along(hit)]]),
                   rules$value[at])]
  line <- rules$line
  line[equal[!is.na(same)]] <- line[same[!is.na(same)]]
  line
}

# Indexes of `rules` that are allow_end_anchor_query candidates: an Allow for
# one literal path, with no `*` and no `?`, that ends in its only `$`, and
# whose path a crawler can send as it is (url_safe_path()). The first of its
# group with that value: no other decides anything.
allow_anchor_candidates <- function(rules) {
  hit <- which(rules$type == "allow" &
                 grepl("^/[^*?$]*[$]$", rules$value, useBytes = TRUE))
  hit <- hit[!duplicated(rules[hit, c("group", "value")])]
  value <- rules$value[hit]
  hit[url_safe_path(value, end_anchor_controls(value))]
}

# What a finding says of its rule `at`, shown with filler pair `pair`
# (own_claims()): the Allow opens the control, and the witness is blocked.
allow_anchor_claims <- function(rules, at, pair) {
  control <- end_anchor_controls(rules$value[at])
  query <- paste0(control, end_anchor_fillers()$query[pair])
  rbind(own_claims(control, TRUE, rules$line[at]),
        own_claims(query, FALSE, whole = TRUE))
}

# One row's text for the Allows `value` on lines `line`, each shown with its
# filler pair `pair`: one names its line, more are listed, `cap` at most, then
# a count.
allow_anchor_message <- function(value, line, cap, pair = 1L) {
  shown <- end_anchor_shown(value, pair)
  opens <- sprintf("line %d opens '%s' but not '%s'", line, shown$control,
                   shown$witness)
  k <- utils::head(seq_along(value), cap)
  lead <- if (length(value) == 1L) {
    paste0("The Allow on ", opens,
           ". This end-anchored Allow may exclude URLs with query strings")
  } else {
    paste0("These Allows open a path but not the same path with a query ",
           "added: ", joined_and(opens[k], length(value) - length(k)),
           ". These end-anchored Allows may exclude URLs with query strings")
  }
  paste0(
    lead, ": a final '$' ends the match at the end of the path and query ",
    "together, and the Disallow for the whole site blocks the rest. Links ",
    "that people share often carry a query, such as a tracking parameter. ",
    "If only the URL without a query is meant to be open, no change is needed."
  )
}

# The opening of a stopped check's rule_check_stopped row: what it looks for,
# with the file's count and its earliest skipped value.
allow_anchor_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) "1 Allow rule" else
    sprintf("%d Allow rules", stop$found)
  shown <- end_anchor_shown(stop$value)
  sprintf(paste0(
    "This file has %s for one path that ends in '$', such as '%s', and a ",
    "Disallow for the whole site. For each one, the validator checks whether ",
    "the rules open '%s' but not '%s'."
  ), rules, query_parameter_cap(stop$value, 40L), shown$control,
  shown$witness)
}
