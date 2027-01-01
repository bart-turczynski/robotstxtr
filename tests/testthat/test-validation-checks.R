# The validator's group and rule checks: the static list, the runner that
# decides whether a check runs and reports it, and the adapters between them
# (R/validation-checks.R). What each check finds is tested through the public
# functions, in the test-validator-*.R files.

vc_lines <- function(...) charToRaw(paste0(paste(c(...), collapse = "\n"),
                                           "\n"))

vc_validate <- function(bytes, cut = FALSE, ...) {
  validate_document_bytes(bytes, "s", "network", body_truncated = cut,
                          max_bytes = length(bytes), ...)
}

# A runner, and what it reported, in order.
vc_runner <- function(cut = FALSE, nul_reading = "") {
  seen <- new.env()
  seen$rows <- list()
  run <- validation_runner(cut, nul_reading, function(line, severity, code,
                                                      directive, message) {
    seen$rows[[length(seen$rows) + 1L]] <- data.frame(
      line = line, severity = severity, code = code, directive = directive,
      message = message
    )
  })
  list(run = run, rows = function() do.call(rbind, seen$rows))
}

# --- The list ----------------------------------------------------------------

test_that("every check names its codes and says what it does on a cut body", {
  text <- function(x) {
    is.character(x) && length(x) > 0L && !anyNA(x) && all(nzchar(x))
  }
  expect_named(validation_checks)
  expect_identical(anyDuplicated(names(validation_checks)), 0L)
  for (id in names(validation_checks)) {
    check <- validation_checks[[id]]
    expect_true(text(check$codes), label = paste(id, "names a code"))
    expect_identical(sum(text(check$cut_skipped), text(check$cut_safe)), 1L,
                     label = paste(id, "is skipped, or safe, on a cut body"))
    expect_true(isTRUE(check$nul_sentence) || isFALSE(check$nul_sentence),
                label = paste(id, "says whether it takes the NUL sentence"))
    expect_in(names(check), c("codes", "cut_skipped", "cut_safe",
                              "nul_sentence", "severity", "directive",
                              "stop"))
    for (fixed in check[intersect(c("severity", "directive"),
                                  names(check))]) {
      expect_true(text(fixed), label = paste(id, "has plain fixed values"))
      expect_length(fixed, 1L)
    }
    if (!is.null(check$stop)) {
      expect_type(check$stop$intro, "closure")
      expect_true(text(check$stop$problem),
                  label = paste(id, "has a stop message"))
    }
  }
  codes <- unlist(lapply(validation_checks, `[[`, "codes"))
  expect_identical(anyDuplicated(codes), 0L)
})

test_that("a cut body's row names every skipped check, in its own order", {
  skipped <- Filter(function(check) !is.null(check$cut_skipped),
                    validation_checks)
  expect_setequal(validation_cut_order, names(skipped))
  expect_identical(anyDuplicated(validation_cut_order), 0L)
  d <- vc_validate(vc_lines("User-agent: *", "Disallow: /a"),
                   cut = TRUE)$diagnostics
  expect_identical(d$message[d$code == "body_truncated"], paste0(
    "Decoded body exceeded max_bytes (27); only its first 27 bytes up to the ",
    "last complete line were read. Lines past the cut could change what ",
    "these checks find, so they were not run: `User-agent: *` rules a named ",
    "group does not inherit; groups that could share one set of rules; an ",
    "empty Disallow beside a full block; a search crawler that may crawl no ",
    "page; a named group its crawler does not ",
    "obey; a `User-agent: *` group a crawler ignores; a vendor's robots.txt ",
    "tokens named in part; an AI company whose crawler for answers is ",
    "blocked and whose training crawler is not; a Disallow whose query holds ",
    "a `/` Claude-User ",
    "reads as `%2F`; an Allow that opens a blocked path for some readers ",
    "only; a query parameter rule that misses the parameter in a ",
    "later position; an Allow and a Disallow that readers rank apart by how ",
    "they count `*`; a path whose bare and slash forms get different ",
    "decisions; a `$` rule that the same path with a query added gets past; ",
    "an Allow whose `$` shuts out its path with a query added; ",
    "an Allow of an index page that opens its folder for some readers only; ",
    "a query parameter rule that the parameter without a value gets past; an ",
    "Allow that reopens a blocked path through a query; a Disallow that ",
    "blocks page resources such as scripts or styles; a rule that also ",
    "matches a longer path listed separately; the note that the file has no ",
    "rules."
  ))
})

# --- The runner --------------------------------------------------------------

test_that("each document asks the runner for every check, in list order", {
  asked <- new.env()
  original <- validation_runner
  local_mocked_bindings(validation_runner = function(...) {
    run <- original(...)
    function(id, result) {
      asked$ids <- c(asked$ids, id)
      run(id, result)
    }
  })
  plain <- vc_lines("User-agent: *", "Disallow: /a")
  bodies <- list(
    plain,
    raw(),
    # A check of its own condition: a body Claude-User reads decoded, and one
    # past Google's window.
    c(plain, as.raw(c(0x23, 0xff, 0x0a))),
    c(plain, rep(vc_lines(paste0("#", strrep("x", 998L))), 520L))
  )
  for (body in bodies) {
    for (cut in c(FALSE, TRUE)) {
      asked$ids <- NULL
      vc_validate(body, cut)
      expect_identical(asked$ids, names(validation_checks))
    }
  }
})

test_that("a skipped check is not evaluated and one that runs is, once", {
  skipped <- "rule_prefix_sibling"
  safe <- "duplicate_rule"
  ran <- new.env()
  ran$times <- 0L
  found <- function() {
    ran$times <- ran$times + 1L
    data.frame(line = 2L, directive = "allow", message = "m")
  }
  cut <- vc_runner(cut = TRUE)
  expect_no_error(cut$run(skipped, stop("forced")))
  expect_null(cut$rows())
  expect_error(cut$run(safe, stop("forced")), "forced", fixed = TRUE)
  cut$run(safe, check_frame(found()))
  expect_identical(ran$times, 1L)
  whole <- vc_runner()
  expect_error(whole$run(skipped, stop("forced")), "forced", fixed = TRUE)
  whole$run(skipped, check_frame(found()))
  expect_identical(ran$times, 2L)
  expect_identical(whole$rows()$code, skipped)
  # A name that is not on the list is an error, before anything else.
  for (runner in list(cut, whole)) {
    for (id in list("no_such_check", c(safe, "line"), character(),
                    NA_character_, 1L, TRUE, NULL)) {
      expect_error(runner$run(id, check_frame(found())),
                   "no validation check is called", fixed = TRUE)
    }
  }
  expect_identical(ran$times, 2L)
})

test_that("inheritance is prepared once, and never for a cut body", {
  prepared <- new.env()
  prepared$times <- 0L
  original <- wildcard_inheritance_diagnostics
  local_mocked_bindings(wildcard_inheritance_diagnostics = function(...) {
    prepared$times <- prepared$times + 1L
    original(...)
  })
  body <- vc_lines("User-agent: *", "Disallow: /a", "", "User-agent: Foo",
                   "Disallow: /b")
  code <- "wildcard_disallows_not_inherited"
  expect_in(code, vc_validate(body)$diagnostics$code)
  expect_identical(prepared$times, 1L)
  expect_false(code %in% vc_validate(body, cut = TRUE)$diagnostics$code)
  expect_identical(prepared$times, 1L)
})

# --- The adapters ------------------------------------------------------------

test_that("a definition gives only the fields a finding does not have", {
  # Fixed severity, the directive the finding's own.
  out <- vc_runner(nul_reading = " NUL.")
  out$run("rule_end_anchor_query", check_frame(data.frame(
    line = c(3L, 5L), directive = c("disallow", "allow"), message = c("a", "b")
  )))
  expect_identical(out$rows(), data.frame(
    line = c(3L, 5L), severity = "info", code = "rule_end_anchor_query",
    directive = c("disallow", "allow"), message = c("a NUL.", "b NUL.")
  ))
  # Both the finding's own, and different in each row.
  out <- vc_runner()
  out$run("rule_slash_split", check_frame(data.frame(
    line = 1:2, severity = c("warning", "info"),
    directive = c("allow", "disallow"), message = "m"
  )))
  expect_identical(out$rows()$severity, c("warning", "info"))
  expect_identical(out$rows()$directive, c("allow", "disallow"))
  # A finding's own values win over fixed ones, in either shape.
  found <- data.frame(line = 1:2, severity = c("error", "info"),
                      code = c("x", "y"), directive = c("allow", "sitemap"),
                      message = c("m", "n"))
  as_list <- lapply(1:2, function(i) as.list(found[i, ]))
  for (result in list(check_frame(found), check_list(as_list))) {
    out <- vc_runner()
    out$run("disallow_tied_by_allow", result)
    expect_identical(out$rows(), found)
  }
  # The directive under another name, and a list with only what varies.
  out <- vc_runner()
  out$run("duplicate_rule", check_frame(
    data.frame(line = 4L, type = "allow", message = "m"), directive = "type"
  ))
  out$run("disallow_tied_by_allow",
          check_list(list(list(line = 7L, message = "n", allow_line = 2L))))
  expect_identical(out$rows(), data.frame(
    line = c(4L, 7L), severity = c("info", "warning"),
    code = c("duplicate_rule", "disallow_tied_by_allow"),
    directive = c("allow", "disallow"), message = c("m", "n")
  ))
})

test_that("a result with no findings gives no row, in either shape", {
  out <- vc_runner()
  none <- data.frame(line = integer(), message = character())
  out$run("duplicate_rule", check_frame(NULL))
  out$run("duplicate_rule", check_frame(none))
  out$run("duplicate_rule", check_list(list()))
  out$run("duplicate_rule", check_list(NULL))
  expect_null(out$rows())
})

test_that("a check that stopped says so once, after what it found", {
  id <- "rule_slash_split"
  stopped <- list(found = 3L, checked = 1L, skipped = 2L, value = "/a/")
  notice <- paste(
    "This file has 3 rules whose path ends in '/', such as '/a/'. For each",
    "one, the validator checks whether crawlers treat '/a' and '/a/'",
    "differently. This file is too large to check them all quickly, so only",
    "the first was checked, in line order. The other 2 were skipped, and some",
    "of them may have the same problem. Run robots_validate_full() to check",
    "them all."
  )
  found <- data.frame(line = 2L, severity = "info", directive = "disallow",
                      message = "m")
  partial <- check_frame(structure(found, stopped = stopped))
  none <- check_frame(structure(found[0L, ], stopped = stopped))
  out <- vc_runner(nul_reading = " NUL.")
  out$run(id, partial)
  expect_identical(out$rows(), data.frame(
    line = c(2L, NA), severity = "info", code = c(id, "rule_check_stopped"),
    directive = c("disallow", NA), message = c("m NUL.", notice)
  ))
  out <- vc_runner()
  out$run(id, none)
  expect_identical(out$rows()$code, "rule_check_stopped")
  expect_identical(out$rows()$message, notice)
  out <- vc_runner()
  out$run(id, check_list(structure(list(), stopped = stopped)))
  expect_identical(out$rows()$code, "rule_check_stopped")
  out <- vc_runner(cut = TRUE)
  out$run(id, partial)
  expect_null(out$rows())
})

test_that("a check gives no code or fixed value but those it lists", {
  seen <- new.env()
  report <- report_check
  local_mocked_bindings(report_check = function(check, result, ...) {
    id <- names(which(vapply(validation_checks, identical, NA, check)))
    seen[[id]] <- c(seen[[id]], unique(result$rows$code))
    # The same for a fixed value: a check that gives it gives no other.
    for (fixed in Reduce(intersect, list(c("severity", "directive"),
                                         names(check), names(result$rows)))) {
      expect_in(result$rows[[fixed]], check[[fixed]])
    }
    report(check, result, ...)
  })
  vc_validate(vc_lines("User-agent: *", "Disallow: /a", "Disallow: /b", "",
                       "User-agent: Googlebot", "Allow: /a", "",
                       "User-agent: Qux", "Allow /e", "Disallow: /", "",
                       "User-agent: Foo", "", "User-agent: Bar",
                       "Crawl-delay: 1", "User-agent: Baz", "Disallow: /c", "",
                       "User-agent: ClaudeBot", "Disallow: /d", "",
                       "User-agent: __usage_ai-trainin", "Disallow: /", "",
                       "User-agent: __usage_ai-training", "Disallow: /"))
  several <- names(which(lengths(lapply(validation_checks, `[[`,
                                        "codes")) > 1L))
  for (id in several) {
    expect_gt(length(seen[[id]]), 0L, label = paste(id, "found something"))
    expect_in(seen[[id]], validation_checks[[id]]$codes)
  }
})

# --- Which check reports a line ----------------------------------------------

test_that("each check leaves out the lines another one owns, and no more", {
  codes_at <- function(bytes, line, cut = FALSE) {
    d <- vc_validate(bytes, cut)$diagnostics
    d$code[d$line %in% line]
  }
  # Line 7 names Bar again and opens a group whose crawler Foo loses line 2's
  # rule. The inheritance row owns the line, so no repeat row is on it, but
  # the check for groups with the same rules leaves out no such line. A cut
  # body has no inheritance row, which leaves the line to the repeat row.
  body <- vc_lines("User-agent: *", "Disallow: /a", "", "User-agent: Bar",
                   "Disallow: /a", "", "User-agent: Bar", "User-agent: Foo",
                   "Disallow: /b", "", "User-agent: Baz", "Disallow: /b")
  expect_identical(codes_at(body, 7L), c("user_agent_groups_same_rules",
                                         "wildcard_disallows_not_inherited"))
  expect_identical(codes_at(body, 7L, cut = TRUE), "user_agent_repeated_group")

  # A joined line is left out of all three: line 6 of the first file names Bar
  # again, line 3 of the second repeats Qux within the group, and each group
  # has the rules of Baz's. Without the blank line each gets its rows.
  baz <- c("Disallow: /b", "", "User-agent: Baz", "Disallow: /b")
  joined <- "user_agent_joined_across_blank"
  again <- c("User-agent: Bar", "Disallow: /a", "", "User-agent: Qux", "",
             "User-agent: Bar", baz)
  expect_identical(codes_at(vc_lines(again), 1:10), joined)
  expect_identical(codes_at(vc_lines(again[-5L]), 1:9),
                   c("user_agent_repeated_group",
                     "user_agent_groups_same_rules"))
  twice <- c("User-agent: Qux", "User-agent: Bar", "", "User-agent: Qux", baz)
  expect_identical(codes_at(vc_lines(twice), 1:8), joined)
  expect_identical(codes_at(vc_lines(twice[-3L]), 1:7),
                   c("user_agent_duplicate_in_group",
                     "user_agent_groups_same_rules"))

  # The row on a cut name owns its line: a group whose only name is cut is not
  # said to have the rules of another.
  cut_name <- function(name) vc_lines(paste("User-agent:", name), baz)
  expect_identical(codes_at(cut_name("Foo/2.1"), 1L), "user_agent_cut")
  expect_identical(codes_at(cut_name("Foo"), 1L),
                   "user_agent_groups_same_rules")
})
