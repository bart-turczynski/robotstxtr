# The encoding-variant experiment contract under dev/corpus/
# (ROBO-ybiyyffa): candidates from the inventory (ROBO-orajbfhj) evaluated
# per witness, URL preprocessing mode and backend, with spelling, target and
# decision changes kept apart, neutral-mask counterfactuals, explicit failure
# rows, capture states and the NUL path, on synthetic bodies only.
#
# dev/ is not in the built package, so under R CMD check these tests skip
# (.fleet-ci.yml allowed_skips); they run from the source tree.

ex_dev_file <- function(name) {
  testthat::test_path("..", "..", "dev", "corpus", name)
}

# The harness, then the inventory in a child environment, as the inventory's
# own test loads them (ei_load()). A missing dev/ skips (the built package).
ex_load_inventory <- function() {
  skip_if(
    !file.exists(ex_dev_file("harness.R")),
    "corpus harness dev/ not present (built package)"
  )
  if (!file.exists(ex_dev_file("encoding-inventory.R"))) {
    testthat::fail("dev/corpus/encoding-inventory.R is missing")
  }
  h <- new.env(parent = globalenv())
  sys.source(ex_dev_file("harness.R"), envir = h)
  e <- new.env(parent = h)
  sys.source(ex_dev_file("encoding-inventory.R"), envir = e)
  list(harness = h, inventory = e)
}

# The experiment in a child of the inventory's environment: it calls the
# harness and inventory functions from its parents. Missing beside the
# harness, it fails.
ex_load <- function() {
  env <- ex_load_inventory()
  if (!file.exists(ex_dev_file("encoding-experiment.R"))) {
    testthat::fail("dev/corpus/encoding-experiment.R is missing")
  }
  x <- new.env(parent = env$inventory)
  sys.source(ex_dev_file("encoding-experiment.R"), envir = x)
  c(env, list(experiment = x))
}

ex_bytes <- function(...) {
  charToRaw(enc2utf8(paste0(...)))
}

ex_tokens <- c(google = "Googlebot", bing = "bingbot", yandex = "Yandex")

# Non-ASCII text built from code points, so this file stays ASCII.
ex_u <- function(...) {
  intToUtf8(c(...))
}
ex_cafe <- paste0("caf", ex_u(0xe9))

# The twin body: one value raw, its twin percent-escaped, in one group, and
# an unrelated control rule.
ex_twin_body <- function() {
  ex_bytes("User-agent: *\nDisallow: /r/", ex_cafe, "\n",
           "Disallow: /r/caf%C3%A9\nAllow: /other\n")
}

test_that("today's inventory and evaluator read the twin body (pin)", {
  env <- ex_load_inventory()
  body <- ex_twin_body()
  scan <- env$inventory$ei_scan_body(body)
  expect_identical(scan$pairs$rule_a, 1L)
  expect_identical(scan$pairs$rule_b, 2L)
  expect_identical(scan$pairs$relation, "spelling")
  expect_identical(scan$pairs$kinds, "utf8_escape")
  expect_identical(scan$rules$candidate, c(TRUE, TRUE, FALSE))
  raw_target <- paste0("https://example.com/r/", ex_cafe)
  esc_target <- "https://example.com/r/caf%C3%A9"
  backends <- names(ex_tokens)
  run <- function(mode) {
    robots_evaluate_text_v1(
      env$harness$evaluated_text(body),
      rep(c(raw_target, esc_target), times = 3L),
      rep(unname(ex_tokens), each = 2L), rep(backends, each = 2L),
      rep(backends, each = 2L), url_normalization = mode
    )$results
  }
  rfc <- run("rfc3986")
  # google, raw then escaped; bing; yandex. Bing holds the raw rule inert;
  # yandex writes the raw target as %C3%A9, so its escaped rule decides
  # both (ROBO-spssfbdo).
  expect_identical(rfc$url_decision,
                   c("allow", "disallow", "allow", "disallow",
                     "disallow", "disallow"))
  expect_identical(rfc$matched_line, c(NA, 2L, NA, 3L, 3L, 3L))
  expect_null(rfc$matched_rule_value_raw[[1L]])
  expect_identical(rfc$matched_rule_value_raw[[4L]],
                   charToRaw("/r/caf%C3%A9"))
  expect_identical(rfc$matcher_url[c(2L, 4L, 6L)], rep(esc_target, 3L))
  # Relations, not literal bytes, for a raw non-ASCII target.
  expect_false(rfc$matcher_url[[1L]] == esc_target)
  none <- run("none")
  expect_identical(none$url_decision, rfc$url_decision)
  expect_identical(none$matcher_url, rfc$matcher_url)
  whatwg <- run("whatwg")
  expect_identical(whatwg$matcher_url[c(1L, 3L, 5L)],
                   whatwg$matcher_url[c(2L, 4L, 6L)])
  expect_identical(whatwg$url_decision, rep("disallow", 6L))
  expect_identical(unique(rfc$matcher_input_bytes), length(body))
  expect_false(any(rfc$matcher_body_truncated))
})

ex_cell <- function(run, witness, mode, backend, experiment = "original",
                    variant = NA_integer_) {
  cl <- run$cells
  hit <- cl$experiment == experiment & cl$witness == witness &
    cl$mode == mode & cl$backend == backend &
    (is.na(variant) & is.na(cl$variant) | cl$variant %in% variant)
  cl[hit, , drop = FALSE]
}

ex_verdict <- function(run, variant, mode, backend) {
  k <- run$contributions
  k$isolated_contribution[k$variant == variant & k$mode == mode &
                            k$backend == backend]
}

test_that("the twin body runs the full grid with provenance", {
  env <- ex_load()
  run <- env$experiment$ex_run(ex_twin_body(), controls = "/other",
                               evaluate = robots_evaluate_text_v1)
  expect_identical(run$meta$nul_path, "evaluated_text")
  expect_null(run$meta$url_steps)
  expect_identical(run$witnesses$role, c("rule", "rule", "control"))
  expect_identical(run$witnesses$witness_rule, c(1L, 2L, NA))
  orig <- run$cells[run$cells$experiment == "original", ]
  # Every witness x mode x backend, none dropped, each with provenance.
  expect_identical(nrow(orig), 3L * 3L * 3L)
  expect_true(all(orig$status == "ok"))
  expect_true(all(c("decision", "matched_line", "matched_rule_value",
                    "matched_rule_value_raw", "matcher_url") %in%
                    names(orig)))
  g <- ex_cell(run, 1L, "rfc3986", "google")
  expect_identical(g$decision, "allow")
  expect_identical(g$matched_line, NA_integer_)
  # Bing holds the raw rule inert (ROBO-spssfbdo).
  b <- ex_cell(run, 1L, "rfc3986", "bing")
  expect_identical(b$matched_line, NA_integer_)
  expect_null(b$matched_rule_value_raw[[1L]])
  esc <- ex_cell(run, 2L, "rfc3986", "yandex")
  expect_identical(esc$matcher_url, "https://example.com/r/caf%C3%A9")
})

test_that("spelling, target and decision changes stay separate", {
  env <- ex_load()
  run <- env$experiment$ex_run(ex_twin_body(), controls = "/other",
                               evaluate = robots_evaluate_text_v1,
                               deletion = FALSE)
  ch <- run$changes
  # One row per pair, mode and backend: equal-decision rows are kept.
  expect_identical(nrow(ch), 9L)
  expect_true(all(ch$spelling_change))
  expect_identical(unique(ch$kinds), "utf8_escape")
  row <- function(mode, backend) ch[ch$mode == mode & ch$backend == backend, ]
  # Target changed, decision changed (google, rfc3986).
  expect_true(row("rfc3986", "google")$target_change)
  expect_true(row("rfc3986", "google")$decision_change)
  # Target changed, decision changed (bing, rfc3986): bing holds the raw
  # rule inert (ROBO-spssfbdo).
  expect_true(row("rfc3986", "bing")$target_change)
  expect_true(row("rfc3986", "bing")$decision_change)
  # Target changed, decision equal (yandex, rfc3986): kept.
  expect_true(row("rfc3986", "yandex")$target_change)
  expect_false(row("rfc3986", "yandex")$decision_change)
  # Spelling differs, target equal (whatwg), decision equal: kept.
  w <- row("whatwg", "google")
  expect_false(w$target_change)
  expect_false(w$decision_change)
  expect_identical(w$target_a, w$target_b)
  expect_identical(sum(!ch$decision_change), 5L)
  expect_true(all(is.na(ch$reason)))
  # The spelling change is the two values' bytes: identical bytes are none.
  x <- env$experiment
  same <- x$ex_change_row(run$pairs[1L, ], data.frame(), data.frame(),
                          "rfc3986", "google", charToRaw("/a"),
                          charToRaw("/a"))
  expect_false(same$spelling_change)
  differ <- x$ex_change_row(run$pairs[1L, ], data.frame(), data.frame(),
                            "rfc3986", "google", charToRaw("/a"),
                            charToRaw("/%61"))
  expect_true(differ$spelling_change)
})

# A value repeated across groups, or under Allow and Disallow in one group:
# every rule maps to its target's witness, so no pair fails and no mask
# reads the shared witness as unrelated.
test_that("rules sharing a target share its witness", {
  env <- ex_load()
  x <- env$experiment
  twins <- ex_bytes("Disallow: /r/", ex_cafe, "\nDisallow: /r/caf%C3%A9\n")
  body <- c(ex_bytes("User-agent: Googlebot\n"), twins,
            ex_bytes("User-agent: *\n"), twins)
  run <- x$ex_run(body, controls = "/other",
                  evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                  deletion = FALSE)
  expect_identical(nrow(run$witnesses), 3L)
  expect_identical(run$rules$witness, c(1L, 2L, 1L, 2L))
  expect_identical(nrow(run$changes), 6L)
  expect_true(all(run$changes$status == "ok"))
  expect_false(anyNA(run$changes$decision_change))
  expect_false(any(run$contributions$isolated_contribution ==
                     "unsupported"))
  # Bing and yandex read the `*` group, but neither matches its raw twin
  # (ROBO-spssfbdo): masking it changes nothing there.
  expect_identical(ex_verdict(run, 3L, "rfc3986", "bing"), "none")
  both <- ex_bytes("User-agent: *\nAllow: /r/", ex_cafe,
                   "\nDisallow: /r/caf%C3%A9\nDisallow: /r/", ex_cafe, "\n")
  run <- x$ex_run(both, controls = "/other",
                  evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                  deletion = FALSE)
  expect_identical(run$rules$witness, c(1L, 2L, 1L))
  expect_identical(nrow(run$changes), 6L)
  expect_true(all(run$changes$status == "ok"))
  expect_false(any(run$contributions$isolated_contribution ==
                     "unsupported"))
})

test_that("a neutral mask isolates each rule per backend", {
  env <- ex_load()
  x <- env$experiment
  run <- x$ex_run(ex_twin_body(), controls = "/other",
                  evaluate = robots_evaluate_text_v1, deletion = FALSE)
  k <- run$contributions
  expect_identical(nrow(k), 2L * 9L)
  expect_identical(k$mask_bytes, k$value_bytes)
  expect_identical(unique(k$experiment), "neutral_mask")
  # Bing holds the raw rule inert (ROBO-spssfbdo): masking it changes nothing.
  expect_identical(ex_verdict(run, 1L, "rfc3986", "bing"), "none")
  expect_identical(ex_verdict(run, 1L, "rfc3986", "google"), "match_change")
  expect_identical(ex_verdict(run, 2L, "rfc3986", "google"), "none")
  expect_identical(ex_verdict(run, 1L, "whatwg", "bing"), "none")
  # The mask: same length, the directive and the line count kept.
  m <- run$masks[[1L]]
  expect_identical(m$mask, charToRaw("/ZZZZZZZ"))
  expect_length(m$body, length(ex_twin_body()))
  before <- env$inventory$ei_parse(ex_twin_body())$rules
  after <- env$inventory$ei_parse(m$body)$rules
  expect_identical(after$line, before$line)
  expect_identical(after$directive, before$directive)
  expect_identical(after$value[[1L]], m$mask)
  expect_identical(after$value[-1L], before$value[-1L])
})

test_that("no sentinel is assumed neutral", {
  env <- ex_load()
  x <- env$experiment
  zs <- paste0("/", strrep("z", 12L))
  # The default mask avoids every witness's letters, either case.
  run <- x$ex_run(ex_twin_body(), controls = c("/other", zs),
                  evaluate = robots_evaluate_text_v1, deletion = FALSE,
                  modes = "rfc3986")
  expect_identical(run$masks[[1L]]$mask, charToRaw("/QQQQQQQ"))
  expect_false(any(run$contributions$isolated_contribution ==
                     "unsupported"))
  # A mask that prefix-matches a control is unsupported, never a
  # contribution.
  lower_z <- function(bytes, rule, witnesses) {
    n <- rule$value_end - rule$value_start + 1L
    mask <- c(charToRaw("/"), rep(charToRaw("z"), n - 1L))
    bytes[rule$value_start:rule$value_end] <- mask
    list(body = bytes, mask = mask, reason = NA_character_)
  }
  bad <- x$ex_run(ex_twin_body(), controls = c("/other", zs),
                  evaluate = robots_evaluate_text_v1, deletion = FALSE,
                  modes = "rfc3986", mask = lower_z)
  expect_identical(unique(bad$contributions$isolated_contribution),
                   "unsupported")
  expect_identical(unique(bad$contributions$unsupported_reason),
                   "the mask matched a witness")
  # A rule that also decides an unrelated witness cannot be masked there.
  wide <- x$ex_run(ex_twin_body(), controls = "/r/caf%C3%A9-more",
                   evaluate = robots_evaluate_text_v1, deletion = FALSE,
                   modes = "rfc3986")
  expect_identical(ex_verdict(wide, 2L, "rfc3986", "bing"), "unsupported")
  k <- wide$contributions
  expect_identical(
    k$unsupported_reason[k$variant == 2L & k$backend == "bing"],
    "the mask changed an unrelated witness"
  )
  # A value of one byte has no neutral mask.
  short <- x$ex_run(ex_bytes("User-agent: *\nDisallow: /\nAllow: %2F\n"),
                    controls = "/x", evaluate = robots_evaluate_text_v1,
                    deletion = FALSE, modes = "rfc3986")
  expect_identical(short$pairs$kinds, "reserved_escape")
  k <- short$contributions
  expect_identical(unique(k$isolated_contribution[k$variant == 1L]),
                   "unsupported")
  expect_identical(unique(k$unsupported_reason[k$variant == 1L]),
                   "value too short to mask")
})

test_that("literal deletion is its own labeled experiment", {
  env <- ex_load()
  run <- env$experiment$ex_run(ex_twin_body(), controls = "/other",
                               evaluate = robots_evaluate_text_v1,
                               modes = "rfc3986")
  d <- run$deletions
  expect_identical(nrow(d), 2L * 3L)
  expect_identical(unique(d$experiment), "literal_deletion")
  expect_true(all(d$modified_body))
  # A small body: every deletion shortens it, but no cutoff moves.
  expect_false(any(d$window_changed))
  expect_false("deletion_effect" %in% names(run$contributions))
  expect_false("isolated_contribution" %in% names(d))
  expect_setequal(unique(run$cells$experiment),
                  c("original", "neutral_mask", "literal_deletion"))
  # Bing holds the deleted raw rule inert (ROBO-spssfbdo).
  expect_identical(
    d$deletion_effect[d$variant == 1L & d$backend == "bing"],
    "none"
  )
})

test_that("literal deletion removes the line and its terminator", {
  env <- ex_load()
  x <- env$experiment
  body <- charToRaw(paste0("User-agent: *\nDisallow: /a\r\n",
                           "Disallow: /b\nDisallow: /c"))
  rules <- env$inventory$ei_parse(body)$rules
  cut <- function(k) rawToChar(x$ex_delete(body, rules[k, ]))
  # A CR LF line, an LF line, and the last line with no terminator.
  expect_identical(cut(1L), "User-agent: *\nDisallow: /b\nDisallow: /c")
  expect_identical(cut(2L), "User-agent: *\nDisallow: /a\r\nDisallow: /c")
  expect_identical(cut(3L), "User-agent: *\nDisallow: /a\r\nDisallow: /b\n")
})

# A body whose variant line `Allow: /r/caf%C3%A9` ends at byte `end`
# (1-based, terminator excluded), its raw twin early, comment filler between
# and a closing rule after.
ex_boundary_body <- function(end) {
  head <- ex_bytes("User-agent: *\nDisallow: /r/", ex_cafe, "\n")
  line <- charToRaw("Allow: /r/caf%C3%A9")
  need <- end - length(line) - length(head)
  fill <- character()
  while (need > 0L) {
    width <- min(need, 100L)
    if (need - width == 1L) {
      width <- width - 1L
    }
    fill <- c(fill, paste0(strrep("#", width - 1L), "\n"))
    need <- need - width
  }
  c(head, charToRaw(paste(fill, collapse = "")), line,
    charToRaw("\nAllow: /tail\n"))
}

test_that("masking keeps cutoff exposure around Google's window", {
  env <- ex_load()
  x <- env$experiment
  ends <- c(511999L, 512000L, 512001L, 512019L)
  for (end in ends) {
    run <- x$ex_run(ex_boundary_body(end), controls = "/tail",
                    evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                    deletion = FALSE)
    variant <- run$rules[run$rules$candidate, ]
    expect_identical(variant$line_end[[2L]], end)
    if (end == 512019L) {
      expect_identical(variant$line_start[[2L]], 512001L)
    }
    k <- run$contributions
    expect_identical(k$mask_bytes, k$value_bytes)
    expect_false(any(k$isolated_contribution == "unsupported"))
    for (v in 1:2) {
      o <- run$cells[run$cells$experiment == "original" &
                       run$cells$backend == "google", ]
      m <- run$cells[run$cells$experiment == "neutral_mask" &
                       run$cells$variant == v &
                       run$cells$backend == "google", ]
      expect_identical(m$matcher_input_bytes, o$matcher_input_bytes)
      expect_identical(m$matcher_body_truncated, o$matcher_body_truncated)
    }
    g <- k[k$backend == "google" & k$variant == 2L, ]
    expect_true(g$window_truncated)
    inside <- end <= 512000L
    expect_identical(g$variant_in_window, inside)
    expect_identical(g$isolated_contribution,
                     if (inside) "decision_change" else "none")
    # Bing and yandex have no window here; a supplied text body over
    # 512,000 bytes is still read by its rules on yandex.
    y <- run$cells[run$cells$experiment == "original" &
                     run$cells$backend == "yandex", ]
    expect_false(any(y$matcher_body_truncated))
    expect_identical(unique(y$matcher_input_bytes),
                     length(ex_boundary_body(end)))
    expect_true(all(y$reason %in% c("rule_allow", "rule_disallow")))
    expect_identical(ex_verdict(run, 2L, "rfc3986", "yandex"),
                     "match_change")
  }
})

test_that("a deletion that brings a cut line back changes the window", {
  env <- ex_load()
  # The variant line starts past the window; deleting the raw twin's line
  # pulls it inside on google, and the body stays over the window.
  run <- env$experiment$ex_run(ex_boundary_body(512019L), controls = "/tail",
                               evaluate = robots_evaluate_text_v1,
                               modes = "rfc3986", variants = 1L)
  d <- run$deletions
  cells <- run$cells[run$cells$backend == "google", ]
  expect_true(all(cells$matcher_body_truncated))
  expect_true(d$window_changed[d$backend == "google"])
  expect_false(d$window_changed[d$backend == "bing"])
  expect_false(d$window_changed[d$backend == "yandex"])
  # Every rule inside the window, the body just over it in comments:
  # deleting a rule only ends the truncation, and that alone counts.
  head <- ex_twin_body()
  need <- 512010L - length(head)
  fill <- strrep(paste0(strrep("#", 99L), "\n"), need %/% 100L)
  fill <- paste0(fill, strrep("#", need %% 100L))
  run <- env$experiment$ex_run(c(head, charToRaw(fill)), controls = "/other",
                               evaluate = robots_evaluate_text_v1,
                               modes = "rfc3986", variants = 1L)
  d <- run$deletions
  o <- run$cells[run$cells$experiment == "original" &
                   run$cells$backend == "google", ]
  expect_true(all(o$matcher_body_truncated))
  expect_true(d$window_changed[d$backend == "google"])
  expect_false(d$window_changed[d$backend == "bing"])
})

test_that("a mask of another length is unsupported, not a contribution", {
  env <- ex_load()
  x <- env$experiment
  shorter <- function(bytes, rule, witnesses) {
    m <- x$ex_mask(bytes, rule, witnesses)
    m$body <- m$body[-rule$value_end]
    m$mask <- m$mask[-1L]
    m
  }
  run <- x$ex_run(ex_boundary_body(512001L), controls = "/tail",
                  evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                  deletion = FALSE, variants = 1L, mask = shorter)
  k <- run$contributions
  expect_identical(k$isolated_contribution, rep("unsupported", 3L))
  expect_identical(unique(k$unsupported_reason),
                   "the mask changed the window")
})

test_that("mask spans count evaluated bytes when a value holds a NUL", {
  env <- ex_load()
  x <- env$experiment
  body <- c(ex_bytes("User-agent: *\nDisallow: /r/ca"), as.raw(0L),
            ex_bytes("f", ex_u(0xe9), "\nDisallow: /r/caf%C3%A9\n",
                     "Allow: /other\n"))
  run <- x$ex_run(body, controls = "/other",
                  evaluate = robots_evaluate_text_v1, deletion = FALSE,
                  modes = "rfc3986")
  expect_identical(run$meta$nul_removed, 1L)
  expect_identical(run$meta$evaluated_bytes, length(body) - 1L)
  expect_identical(run$rules$value[[1L]], ex_bytes("/r/", ex_cafe))
  m <- run$masks[[1L]]
  expect_length(m$body, length(body) - 1L)
  after <- env$inventory$ei_parse(m$body)$rules
  expect_identical(after$value[[1L]], m$mask)
  expect_identical(after$value[-1L], run$rules$value[-1L])
  k <- run$contributions
  expect_false(any(k$isolated_contribution == "unsupported"))
  o <- run$cells[run$cells$experiment == "original", ]
  expect_identical(unique(o$matcher_input_bytes), length(body) - 1L)
})

test_that("NUL removal comes before trimming, as evaluation reads it", {
  env <- ex_load()
  nul <- as.raw(0L)
  body <- c(
    ex_bytes("User-agent: *\nDisallow: /a"), nul, ex_bytes(" \n"),
    ex_bytes("Allow:"), nul, ex_bytes(" /a\n"),
    ex_bytes("Disallow:\t"), nul, ex_bytes("/a\r\n"),
    ex_bytes("Allow: /a \t"), nul, ex_bytes("\r"), nul, ex_bytes("\n"),
    ex_bytes("Disallow: %2Fa\n")
  )
  run <- env$experiment$ex_run(body, evaluate = robots_evaluate_text_v1,
                               modes = "rfc3986", deletion = FALSE)
  values <- unclass(run$rules$value)
  expect_identical(values[1:4], rep(list(charToRaw("/a")), 4L))
  # The harness's own reader and the inventory on the raw bytes agree.
  expect_identical(unclass(values), env$harness$rule_values(body))
  raw_parse <- env$inventory$ei_parse(body)$rules
  expect_identical(unclass(raw_parse$value), unclass(values))
  expect_identical(run$meta$nul_removed, 5L)
  expect_true(all(run$pairs$kinds == "reserved_escape"))
})

test_that("Google reads a raw NUL body differently (NUL path a)", {
  env <- ex_load()
  body <- c(ex_bytes("User-agent: *\nDisallow: /a"), as.raw(0L),
            ex_bytes("b\n"))
  url <- "https://example.com/ax"
  raw <- robots_evaluate_text_v1(body, url, "Googlebot", "google", "google")
  ev <- robots_evaluate_text_v1(env$experiment$ex_evaluated(body), url,
                                "Googlebot", "google", "google")
  expect_identical(raw$results$url_decision, "disallow")
  expect_identical(ev$results$url_decision, "allow")
  run <- env$experiment$ex_run(body, controls = "/ax",
                               evaluate = robots_evaluate_text_v1,
                               modes = "rfc3986")
  expect_identical(run$meta$nul_path, "evaluated_text")
  expect_identical(ex_cell(run, 1L, "rfc3986", "google")$decision, "allow")
})

test_that("unknown completeness never reads as complete", {
  env <- ex_load()
  x <- env$experiment
  confirm <- list(list(body_truncated = FALSE))
  expect_identical(x$ex_capture_state(NULL), "unknown")
  expect_identical(x$ex_capture_state(list(truncated = NA)), "unknown")
  expect_identical(
    x$ex_capture_state(list(truncated = c(NA, NA), records = confirm)),
    "unknown"
  )
  expect_identical(
    x$ex_capture_state(list(truncated = c(FALSE, NA), records = confirm)),
    "unknown"
  )
  expect_identical(
    x$ex_capture_state(list(truncated = FALSE, records = list(list()))),
    "unknown"
  )
  expect_identical(
    x$ex_capture_state(list(truncated = FALSE,
                            records = list(list(body_truncated = c(NA,
                                                                   NA))))),
    "unknown"
  )
  expect_identical(
    x$ex_capture_state(list(truncated = c(FALSE, TRUE), records = confirm)),
    "truncated"
  )
  expect_identical(
    x$ex_capture_state(list(truncated = c(FALSE, FALSE), records = confirm)),
    "complete"
  )
  run <- x$ex_run(ex_twin_body(), controls = "/other",
                  evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                  capture = list(truncated = c(FALSE, NA), records = confirm))
  expect_identical(run$meta$capture_state, "unknown")
  # The window says the body was whole; the capture stays unknown.
  expect_false(any(run$cells$matcher_body_truncated))
  expect_identical(unique(run$cells$capture_state), "unknown")
  expect_identical(unique(run$contributions$capture_state), "unknown")
  expect_identical(unique(run$deletions$capture_state), "unknown")
})

test_that("a failing cell is a failure row with its reason", {
  env <- ex_load()
  x <- env$experiment
  # A token outside RFC 9309's identifier grammar on bing (an in-grammar
  # one is decided by the generic token mode since ROBO-bqfdoimn), no token
  # at all on yandex.
  run <- x$ex_run(ex_twin_body(), controls = "/other",
                  evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                  token = c(google = "Googlebot", bing = "example/bot"),
                  deletion = FALSE)
  o <- run$cells[run$cells$experiment == "original", ]
  expect_identical(nrow(o), 9L)
  expect_true(all(o$status[o$backend == "google"] == "ok"))
  bing <- o[o$backend == "bing", ]
  expect_true(all(bing$status == "failed"))
  expect_true(all(grepl("robots_invalid_product_token", bing$failure_reason,
                        fixed = TRUE)))
  yandex <- o[o$backend == "yandex", ]
  expect_true(all(yandex$status == "failed"))
  expect_false(anyNA(yandex$failure_reason))
  ch <- run$changes
  expect_identical(nrow(ch), 3L)
  expect_identical(ch$status[ch$backend == "bing"], "failed")
  expect_identical(ch$decision_change[ch$backend == "bing"], NA)
  expect_identical(ch$target_change[ch$backend == "bing"], NA)
  # A failed pair row says why, naming the failing side.
  why <- ch$reason[ch$backend == "bing"]
  expect_true(nzchar(why))
  expect_true(grepl("robots_invalid_product_token", why, fixed = TRUE))
  expect_true(startsWith(why, "rule 1: "))
  expect_true(is.na(ch$reason[ch$backend == "google"]))
  k <- run$contributions
  expect_identical(unique(k$isolated_contribution[k$backend != "google"]),
                   "unsupported")
  expect_identical(unique(k$unsupported_reason[k$backend != "google"]),
                   "a cell failed to evaluate")
  # A call the evaluator refuses is retried per witness: only the refused
  # target's cells fail, with the condition as the reason.
  picky <- function(robots_txt, url, ...) {
    if (any(grepl("/other", url, fixed = TRUE))) {
      stop("refused /other")
    }
    robots_evaluate_text_v1(robots_txt, url, ...)
  }
  run <- x$ex_run(ex_twin_body(), controls = "/other", evaluate = picky,
                  modes = "rfc3986", deletion = FALSE)
  o <- run$cells[run$cells$experiment == "original", ]
  expect_identical(nrow(o), 9L)
  expect_identical(o$status[o$witness == 3L], rep("failed", 3L))
  expect_true(all(grepl("refused /other", o$failure_reason[o$witness == 3L],
                        fixed = TRUE)))
  expect_true(all(o$status[o$witness != 3L] == "ok"))
})

test_that("cell helpers keep reasons, windows and byte marks honest", {
  env <- ex_load()
  x <- env$experiment
  # An undecided row keeps the evaluator's reason, or says it gave none.
  res <- list(
    url_decision = c(NA_character_, NA_character_),
    reason = c("invalid_url", NA), error_class = c(NA, "some_error"),
    matched_line = c(NA, NA), matched_rule_value = c(NA, NA),
    matched_rule_value_raw = list(NULL, NULL), matcher_url = c(NA, NA),
    matcher_input_bytes = c(NA, NA), matcher_body_truncated = c(NA, NA)
  )
  rows <- x$ex_result_rows(res, data.frame(witness = 1:2), "rfc3986",
                           "google")
  expect_identical(rows$failure_reason,
                   c("not decided: invalid_url",
                     "not decided: no reason (some_error)"))
  # The window of a mode and backend is NA when its cells disagree.
  cells <- data.frame(status = c("ok", "ok", "failed"),
                      matcher_input_bytes = c(5L, 6L, 7L))
  expect_identical(x$ex_window(cells, "matcher_input_bytes"), NA_integer_)
  cells$matcher_input_bytes[[2L]] <- 5L
  expect_identical(x$ex_window(cells, "matcher_input_bytes"), 5L)
  # A target that is not UTF-8 is marked "bytes", never UTF-8.
  expect_identical(Encoding(x$ex_url(as.raw(c(0x2f, 0xe9)))), "bytes")
  expect_identical(Encoding(x$ex_url(ex_bytes("/", ex_cafe))), "UTF-8")
})

test_that("a variant index that names no rule stops up front", {
  env <- ex_load()
  seen <- new.env()
  seen$calls <- 0L
  counting <- function(...) {
    seen$calls <- seen$calls + 1L
    robots_evaluate_text_v1(...)
  }
  expect_error(
    env$experiment$ex_run(ex_twin_body(), evaluate = counting,
                          modes = "rfc3986", variants = c(1L, 7L)),
    "variants 7 names no rule of the body (rules 1 to 3)", fixed = TRUE
  )
  expect_identical(seen$calls, 0L)
})

test_that("witness bytes repeat rule_paths()'s steps, unescaped", {
  env <- ex_load()
  x <- env$experiment
  h <- env$harness
  values <- c("*s/x$", "/s*/a", paste0("/d/", ex_cafe, "$"), "a/b", "*",
              "/x$y")
  for (v in values) {
    body <- ex_bytes("User-agent: *\nDisallow: ", v, "\n")
    expect_identical(
      h$encode_path_bytes(x$ex_witness_bytes(ex_bytes(v))),
      h$rule_paths(body, 2L)[[1L]],
      label = v
    )
  }
  # Unescaped: the raw spelling stays.
  expect_identical(x$ex_witness_bytes(ex_bytes("*", ex_cafe, "$")),
                   ex_bytes("/", ex_cafe))
})

# One small body per family missing from the target-encoding matrix, each
# with its twin in one group and an unrelated control.
ex_family_bodies <- function() {
  esc <- "caf%C3%A9"
  # Paths are built from parts; they are URL paths, not file paths.
  p <- function(...) paste(c(...), collapse = "")
  list(
    transliteration = c(paste0("/stra", ex_u(0xdf), "e"), "/strasse",
                        "transliteration"),
    confusable = c("/paypal", paste0("/p", ex_u(0x430), "ypal"),
                   "confusable"),
    nfc_nfd = c(paste0("/", ex_cafe), paste0("/cafe", ex_u(0x301)),
                "nfc_nfd"),
    dot_segment = c("/a/../b", "/a/%2E%2E/b", "dot_segment"),
    malformed_pct = c(p("/m%zz/", ex_cafe), p("/m%zz/", esc),
                      "malformed_escape"),
    lone_pct = c(p("/p%/", ex_cafe), p("/p%/", esc), "malformed_escape"),
    star = c(p("/s*/", ex_cafe), p("/s*/", esc), "utf8_escape"),
    dollar = c(p("/d/", ex_cafe, "$"), p("/d/", esc, "$"), "utf8_escape")
  )
}

test_that("missing families: the inventory and the experiment agree", {
  env <- ex_load()
  x <- env$experiment
  esc <- "caf%C3%A9"
  for (name in names(ex_family_bodies())) {
    f <- ex_family_bodies()[[name]]
    body <- ex_bytes("User-agent: *\nDisallow: ", f[[1L]], "\n",
                     "Disallow: ", f[[2L]], "\nAllow: /control\n")
    scan <- env$inventory$ei_scan_body(body)
    run <- x$ex_run(body, controls = "/control",
                    evaluate = robots_evaluate_text_v1, deletion = FALSE)
    expect_identical(run$pairs, scan$pairs, label = name)
    expect_identical(nrow(run$pairs), 1L, label = name)
    kinds <- strsplit(run$pairs$kinds, ";", fixed = TRUE)[[1L]]
    expect_true(f[[3L]] %in% kinds, label = name)
    # Every pair x mode x backend is a row, ok or failed with a reason.
    expect_identical(nrow(run$changes), 9L, label = name)
    o <- run$cells[run$cells$experiment == "original", ]
    expect_identical(nrow(o), nrow(run$witnesses) * 9L, label = name)
    expect_false(anyNA(o$failure_reason[o$status == "failed"]),
                 label = name)
    # The equal-decision control: one decision everywhere, kept.
    ctl <- o[o$witness == run$witnesses$witness[
      run$witnesses$role == "control"], ]
    expect_identical(nrow(ctl), 9L, label = name)
    expect_identical(unique(ctl$decision), "allow", label = name)
    # The `*` and `$` twins name the literal path, `*` and the final `$`
    # dropped, unescaped; google and bing tell the twins apart (bing holds
    # the raw one inert), yandex does not (ROBO-spssfbdo).
    if (name %in% c("star", "dollar")) {
      dir <- if (name == "star") "/s/" else "/d/"
      expect_identical(run$witnesses$target[1:2],
                       paste0("https://example.com",
                              c(paste0(dir, ex_cafe), paste0(dir, esc))),
                       label = name)
      ch <- run$changes[run$changes$mode == "rfc3986", ]
      expect_identical(ch$decision_a, c("allow", "allow", "disallow"),
                       label = name)
      expect_identical(ch$decision_b, rep("disallow", 3L), label = name)
    }
  }
})

test_that("edge inputs run without dropping rows", {
  env <- ex_load()
  x <- env$experiment
  # Empty body: no rules, the control still evaluated.
  empty <- x$ex_run(raw(), controls = "/x",
                    evaluate = robots_evaluate_text_v1, modes = "rfc3986")
  expect_identical(nrow(empty$rules), 0L)
  expect_identical(nrow(empty$cells), 3L)
  expect_identical(unique(empty$cells$decision), "allow")
  expect_null(empty$changes)
  expect_null(empty$contributions)
  # Latin-1 byte in a rule (invalid UTF-8) against its escape.
  latin <- c(ex_bytes("User-agent: *\nDisallow: /caf"), as.raw(0xe9),
             ex_bytes("\nDisallow: /caf%E9\n"))
  run <- x$ex_run(latin, controls = "/x",
                  evaluate = robots_evaluate_text_v1, deletion = FALSE)
  expect_identical(run$pairs$kinds, "malformed_escape")
  o <- run$cells[run$cells$experiment == "original", ]
  expect_identical(nrow(o), 3L * 9L)
  expect_false(anyNA(o$failure_reason[o$status == "failed"]))
  expect_identical(nrow(run$changes), 9L)
  # A BOM: reported, its first line still read.
  bom <- c(as.raw(c(0xef, 0xbb, 0xbf)), ex_twin_body())
  run <- x$ex_run(bom, controls = "/other",
                  evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                  deletion = FALSE)
  expect_true(run$meta$bom)
  expect_identical(run$pairs$kinds, "utf8_escape")
  expect_identical(nrow(run$changes), 3L)
  # CR-only line ends: lines, spans and the mask still line up.
  cr <- ex_bytes("User-agent: *\rDisallow: /r/", ex_cafe,
                 "\rDisallow: /r/caf%C3%A9\rAllow: /other\r")
  run <- x$ex_run(cr, controls = "/other",
                  evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                  deletion = FALSE)
  expect_identical(run$rules$line, 2:4)
  after <- env$inventory$ei_parse(run$masks[[1L]]$body)$rules
  expect_identical(after$line, run$rules$line)
  expect_identical(ex_cell(run, 2L, "rfc3986", "google")$matched_line, 2L)
  expect_identical(ex_verdict(run, 1L, "rfc3986", "google"),
                   "match_change")
  # Bing and yandex end a line at a lone CR too (ROBO-gwmdrbrv): the
  # escaped twin decides there.
  expect_identical(ex_cell(run, 2L, "rfc3986", "bing")$reason,
                   "rule_disallow")
  expect_identical(ex_cell(run, 2L, "rfc3986", "yandex")$reason,
                   "rule_disallow")
  expect_identical(ex_verdict(run, 1L, "rfc3986", "bing"), "none")
  # Mixed CR and LF: bing and yandex count the lines as the inventory does,
  # so `Allow: /other` is line 4, and masking the escaped twin changes
  # their decision.
  mixed <- ex_bytes("User-agent: *\nDisallow: /r/", ex_cafe,
                    "\rDisallow: /r/caf%C3%A9\nAllow: /other\n")
  run <- x$ex_run(mixed, controls = "/other",
                  evaluate = robots_evaluate_text_v1, modes = "rfc3986",
                  deletion = FALSE)
  expect_identical(run$rules$line[[2L]], 3L)
  expect_identical(ex_cell(run, 3L, "rfc3986", "bing")$matched_line, 4L)
  expect_false(any(run$contributions$isolated_contribution ==
                     "unsupported"))
  expect_identical(ex_verdict(run, 2L, "rfc3986", "bing"), "decision_change")
  expect_identical(ex_verdict(run, 2L, "rfc3986", "yandex"),
                   "decision_change")
})
