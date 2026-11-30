# ROBO-zaefexrc: robots_validate_full() runs the seven checks that
# robots_validate_text() reads within a work budget (rule_slash_pair,
# rule_slash_split, rule_end_anchor_query, rule_query_parameter_valueless,
# allow_reopens_through_query, rule_render_resource_blocked and
# rule_prefix_sibling) with no budget, so a file that gets a
# rule_check_stopped row from robots_validate_text() gets every row instead.
# Every fixture is synthetic.

# The code each budgeted check reports, by its slash_stop_message() kind.
vf_codes <- c(
  pair = "rule_slash_pair",
  split = "rule_slash_split",
  end_anchor = "rule_end_anchor_query",
  query_valueless = "rule_query_parameter_valueless",
  allow_reopen = "allow_reopens_through_query",
  render_resource = "rule_render_resource_blocked",
  prefix_sibling = "rule_prefix_sibling"
)

# `n` crawlers named in one group of `rules`, each crawler with a group of
# its own, so every candidate is read once per class.
vf_classes <- function(n, rule) {
  k <- seq_len(n)
  paste0(paste0("User-agent: bot", k, "\n", collapse = ""),
         paste0(sprintf(rule, k), collapse = ""), "\n",
         paste0("User-agent: bot", k, "\nDisallow: /z", k, "\n",
                collapse = "\n"))
}

# One body per kind that the default budget stops: the stop fixtures of
# each check's own tests, as small as still stops.
vf_bodies <- local({
  k <- seq_len(400L)
  list(
    pair = vf_classes(250L, "Disallow: /d%1$d/\nDisallow: /d%1$d\n"),
    split = vf_classes(120L, "Disallow: /d%d/\n"),
    end_anchor = vf_classes(120L, "Disallow: /d%d$\n"),
    query_valueless = vf_classes(120L, "Disallow: /*?p%d=\n"),
    allow_reopen = paste0("User-agent: *\n",
                          paste0("Disallow: /d", k, "/\n", collapse = ""),
                          paste0("Allow: */aaaaaa", k, "/\n", collapse = "")),
    render_resource = paste0("User-agent: *\n",
                             paste0("Disallow: /d", k, "/*.js\n",
                                    collapse = ""),
                             paste0("Allow: /*.js", k, "x\n", collapse = "")),
    prefix_sibling = paste0("User-agent: *\n",
                            paste0("Disallow: /", strrep("a", k), "\n",
                                   collapse = ""))
  )
})

# The check of `kind` called directly on `body`, as validate_document_bytes()
# reads it, within `budget` (NULL: the default).
vf_found <- function(body, kind, budget = NULL) {
  bytes <- charToRaw(body)
  parsed <- as.data.frame(robotstxtr_validation_parse_(bytes),
                          stringsAsFactors = FALSE)
  raw_lines <- split_validation_lines(bytes)
  groups <- validation_groups(parsed, raw_lines)
  line <- groups$rules$line
  written <- slash_written_rules(
    raw_lines[line], line, parsed$missing_colon[match(line, parsed$line)],
    groups$rules$empty
  )
  switch(
    kind,
    pair = slash_pair_diagnostics(groups, budget = budget),
    split = slash_split_diagnostics(groups, written = written,
                                    budget = budget),
    end_anchor = end_anchor_diagnostics(groups, written = written,
                                        budget = budget),
    query_valueless = query_valueless_diagnostics(groups, written = written,
                                                  budget = budget),
    allow_reopen = allow_reopens_diagnostics(groups, written = written,
                                             budget = budget),
    render_resource = render_resource_diagnostics(groups, written = written,
                                                  budget = budget),
    prefix_sibling = prefix_sibling_diagnostics(groups, written = written,
                                                budget = budget)
  )
}

vf_rows <- function(d, code) {
  d[d$code == code, c("line", "message"), drop = FALSE]
}

test_that("ROBO-zaefexrc: robots_validate_text() stops each check", {
  for (kind in names(vf_codes)) {
    found <- vf_found(vf_bodies[[kind]], kind)
    stop <- attr(found, "stopped")
    expect_false(is.null(stop), label = kind)
    d <- robots_validate_text(vf_bodies[[kind]])$diagnostics
    stopped <- d$message[d$code == "rule_check_stopped"]
    expect_true(slash_stop_message(kind, stop) %in% stopped, label = kind)
    # The rows it gives are those the budgeted check gives.
    rows <- vf_rows(d, vf_codes[[kind]])
    expect_identical(rows$line, found$line, label = kind)
    expect_identical(rows$message, found$message, label = kind)
  }
})
