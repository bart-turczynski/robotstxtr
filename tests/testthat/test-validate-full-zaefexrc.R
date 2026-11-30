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
         paste(sprintf(rule, k), collapse = ""), "\n",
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

test_that("ROBO-zaefexrc: robots_validate_full() reads every candidate", {
  skip_on_cran()
  for (kind in names(vf_codes)) {
    body <- vf_bodies[[kind]]
    d <- robots_validate_full(body)$diagnostics
    expect_false("rule_check_stopped" %in% d$code, label = kind)
    # Its rows are those of the check run with no budget, which reads them
    # all, and the budget cut them short.
    full <- vf_found(body, kind, budget = Inf)
    expect_null(attr(full, "stopped"), label = kind)
    rows <- vf_rows(d, vf_codes[[kind]])
    expect_gt(nrow(rows), 0L, label = kind)
    expect_identical(rows$line, full$line, label = kind)
    expect_identical(rows$message, full$message, label = kind)
    budgeted <- vf_rows(robots_validate_text(body)$diagnostics,
                        vf_codes[[kind]])
    expect_false(identical(rows, budgeted), label = kind)
    # Every other row is the budgeted run's.
    text <- robots_validate_text(body)$diagnostics
    keep <- function(x) {
      x[!x$code %in% c(vf_codes, "rule_check_stopped"), , drop = FALSE]
    }
    expect_identical(keep(d), keep(text), label = kind)
  }
})

# Rows from several of the seven codes, each well below the budget.
vf_small <- paste0(
  "User-agent: *\n",
  "Disallow: /a\nDisallow: /a/\n",
  "Disallow: /b/\n",
  "Disallow: /x$\n",
  "Disallow: /*?s=\n",
  "Disallow: /*.js\n",
  "Disallow: /feed\nDisallow: /feeds\n",
  "Disallow: /my/\nAllow: */s/\n"
)

test_that("ROBO-zaefexrc: below the budget the two functions agree", {
  d <- robots_validate_text(vf_small)$diagnostics
  expect_gte(sum(vf_codes %in% d$code), 5L)
  expect_false("rule_check_stopped" %in% d$code)
  bodies <- list(
    small = vf_small,
    raw = charToRaw(vf_small),
    empty = "",
    no_candidates = "User-agent: *\nDisallow: /private\n# a comment\n",
    # A NUL inside a rule: Google's reading.
    nul = c(charToRaw("User-agent: *\nDisallow: /a\nDisallow: /a/"),
            as.raw(0x00), charToRaw("x\nDisallow: /x$\n")),
    invalid_raw = c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0xff),
                    charToRaw("/\nDisallow: /b/\n")),
    latin1 = iconv("User-agent: *\nDisallow: /café/\nDisallow: /b/\n",
                   "UTF-8", "latin1"),
    ai_training = paste0("User-agent: __usage_ai-training\n",
                         "Disallow: /a\nDisallow: /a/\nDisallow: /x$\n",
                         "Disallow: /*.js\nDisallow: /feed\n",
                         "Disallow: /feeds\n")
  )
  expect_identical(Encoding(bodies$latin1), "latin1")
  for (name in names(bodies)) {
    expect_identical(robots_validate_full(bodies[[name]]),
                     robots_validate_text(bodies[[name]]), label = name)
  }
  expect_identical(robots_validate_full(vf_small, source_id = "mine"),
                   robots_validate_text(vf_small, source_id = "mine"))
  d <- robots_validate_full(bodies$ai_training)$diagnostics
  expect_false(any(vf_codes %in% d$code))
})

test_that("ROBO-zaefexrc: a robots_fetch() body validates in full", {
  body <- "User-agent: *\nDisallow: /private\n"
  local_fake_ssrfr(function(req) {
    fake_response(status_code = 200L, url = req$url, body = charToRaw(body))
  })
  fetch <- robots_fetch("http://a/x")
  out <- robots_validate_full(fetch$robots$body[[1]])
  expect_s3_class(out, "robots_validations")
  expect_identical(out, robots_validate_full(body))
})

test_that("ROBO-zaefexrc: the full function rejects what the text one does", {
  for (bad in list(NA_character_, "", c("a", "b"), 1L)) {
    expect_identical(
      tryCatch(robots_validate_full("x", source_id = bad),
               error = function(e) class(e)),
      tryCatch(robots_validate_text("x", source_id = bad),
               error = function(e) class(e))
    )
    expect_error(robots_validate_full("x", source_id = bad),
                 class = "robotstxtr_invalid_source_id")
  }
  expect_error(robots_validate_full(NA_character_),
               class = "robotstxtr_invalid_validation_document")
  expect_named(formals(robots_validate_full), c("robots_txt", "source_id"))
})

test_that("ROBO-zaefexrc: every stop row names robots_validate_full()", {
  stopped <- function(found, checked) {
    list(found = found, checked = checked, skipped = found - checked,
         value = "/a/")
  }
  for (kind in names(vf_codes)) {
    expect_match(slash_stop_message(kind, stopped(1L, 0L)),
                 "[.] Run robots_validate_full\\(\\) to check it[.]$",
                 label = kind)
    for (checked in 0:2) {
      expect_match(slash_stop_message(kind, stopped(5L, checked)),
                   "[.] Run robots_validate_full\\(\\) to check them all[.]$",
                   label = kind)
    }
  }
  # Each budgeted run's stop row ends so too.
  for (kind in names(vf_codes)) {
    d <- robots_validate_text(vf_bodies[[kind]])$diagnostics
    stop <- d$message[d$code == "rule_check_stopped"]
    expect_gt(length(stop), 0L, label = kind)
    expect_true(all(endsWith(
      stop, "Run robots_validate_full() to check them all."
    )), label = kind)
  }
})
