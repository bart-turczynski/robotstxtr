# The validator's own work grows with the file, not with its square (#132).
# Each test counts work at two small sizes instead of timing a large file: a
# test that needs a large file to fail could take down the machine it runs on.

skip_on_cran()

growth_words <- function(n) {
  vapply(seq_len(n), function(i) {
    paste(letters[(i %/% c(676, 26, 1)) %% 26 + 1], collapse = "")
  }, "")
}

growth_lines <- function(...) paste0(..., "\n", collapse = "")

# How much Google's matcher is asked to read by the `*` comparisons for the
# file `text`: rule lines put to a path, over all paths.
growth_wildcard_work <- function(text) {
  read <- 0
  decide <- wildcard_witness_decide
  local_mocked_bindings(wildcard_witness_decide = function(bodies, ids, paths) {
    lines <- lengths(gregexpr("\n", bodies, fixed = TRUE))
    read <<- read + sum(lines[ids]) # nolint: undesirable_operator_linter.
    decide(bodies, ids, paths)
  })
  bytes <- charToRaw(text)
  groups <- validation_document(bytes, bytes, FALSE)$groups
  invisible(wildcard_inheritance_diagnostics(
    groups, who = list(key = character(), other = logical(),
                       withheld = list(), unread = list())
  ))
  read
}

test_that("many groups beside many `*` rules cost in line with the file", {
  star <- function(w) growth_lines("User-agent: *\n", growth_lines(
    "Disallow: /", w, "/"
  ))
  shapes <- list(
    other_paths = function(w) paste0(star(w), growth_lines(
      "User-agent: n", w, "\nDisallow: /x", w, "\n"
    )),
    opened_again = function(w) paste0(star(w), growth_lines(
      "User-agent: n", w, "\nDisallow: /\nAllow: /", w, "/a\n"
    )),
    one_large = function(w) paste0(star(w), "User-agent: foo\n", growth_lines(
      "Disallow: /x", w
    )),
    star_allows = function(w) paste0(
      "User-agent: *\n", growth_lines("Allow: /", w, "/a"),
      growth_lines("Disallow: /", w), "\nUser-agent: foo\nDisallow: /q\n"
    )
  )
  for (shape in names(shapes)) {
    small <- growth_wildcard_work(shapes[[shape]](growth_words(30L)))
    large <- growth_wildcard_work(shapes[[shape]](growth_words(60L)))
    expect_gt(small, 0)
    expect_lt(large, 2.6 * small, label = shape)
  }
})

test_that("patterns that share their parts are not paired with every path", {
  pairs <- function(patterns, paths) {
    n <- length(patterns)
    near <- slash_near_rules(
      rep("disallow", n), patterns,
      list(rule = seq_len(n), class = rep(1L, n)), paths, rep(1L, n),
      seq_len(n), Inf
    )
    # Its own rule is always among those of a path.
    expect_true(all(seq_len(n) %in% near$rule[near$row == near$rule]))
    length(near$row)
  }
  w <- growth_words(40L)
  # The end is every pattern's: found by the head.
  expect_identical(pairs(paste0("/", w, "*q="), paste0("/", w, "?q=1")), 40L)
  # The head is every pattern's: found by the end.
  expect_identical(pairs(paste0("/shop/*", w, "="),
                         paste0("/shop/?", w, "=1")), 40L)
  # The head and the start of the fragment are: found by the rest of it.
  expect_identical(pairs(sprintf("/*/shop/%s", w), sprintf("/x/shop/%s", w)),
                   40L)
})

test_that("Allows beside no Disallow cost no search, and advice has a limit", {
  # `n` `*` Disallows with a `*`, beside one group of `n` Allows, or `n` groups
  # of one Allow each (#152).
  star <- function(w) growth_lines("User-agent: *\n", growth_lines(
    "Disallow: /*", w, ".html"
  ))
  shapes <- list(
    one_group = function(w) paste0(
      star(w), "User-agent: foo\n", growth_lines("Allow: /", w, "/")
    ),
    many_groups = function(w) paste0(star(w), growth_lines(
      "User-agent: n", w, "\nAllow: /", w, "/\n"
    ))
  )
  for (shape in names(shapes)) {
    for (n in c(30L, 60L)) {
      # A few paths for each rule, each put to the crawler's rules only.
      expect_lte(growth_wildcard_work(shapes[[shape]](growth_words(n))),
                 40 * n, label = paste(shape, n))
    }
  }
  # The advice is asked of three matchers, each path once per set of rules,
  # and stops at its limit instead of growing with the groups.
  asked <- 0
  read <- partial_allow_read
  local_mocked_bindings(partial_allow_read = function(reader, bodies, k, path,
                                                      token) {
    expect_identical(anyDuplicated(data.frame(k, path)), 0L)
    lines <- vapply(bodies, function(x) sum(x == as.raw(10L)), 0L)
    asked <<- asked + sum(lines[k]) # nolint: undesirable_operator_linter.
    read(reader, bodies, k, path, token)
  })
  for (n in c(30L, 60L)) {
    asked <- 0
    robots_validate_text(shapes$many_groups(growth_words(n)))
    expect_gt(asked, 0)
    expect_lte(asked, 1e6)
  }
})

test_that("an Allow away from the group's own Disallows costs no search", {
  # The first file of #152 with one more line in the named group.
  body <- function(w) paste0(
    "User-agent: *\n", growth_lines("Disallow: /*", w, ".html"),
    "\nUser-agent: foo\n", growth_lines("Allow: /", w, "/"),
    "Disallow: /zz\n"
  )
  for (n in c(30L, 60L)) {
    expect_lte(growth_wildcard_work(body(growth_words(n))), 40 * n)
  }
})

test_that("the search for reopened paths ends at its limit", {
  # With a Disallow for each Allow, every pair can reopen a path (#152).
  star <- function(w) paste0("User-agent: *\n", growth_lines(
    "Disallow: /*", w, ".html"
  ))
  shapes <- list(
    one_group = function(w) paste0(
      star(w), "\nUser-agent: foo\n", growth_lines("Allow: /", w, "/"),
      growth_lines("Disallow: /", w, "/x")
    ),
    many_groups = function(w) paste0(star(w), growth_lines(
      "\nUser-agent: n", w, "\nAllow: /", w, "/\nDisallow: /", w
    ))
  )
  for (shape in names(shapes)) {
    text <- charToRaw(shapes[[shape]](growth_words(20L)))
    groups <- validation_document(text, text, FALSE)$groups
    who <- list(key = character(), other = logical(), withheld = list(),
                unread = list())
    all <- wildcard_inheritance_diagnostics(groups, who = who)
    expect_null(attr(all, "stopped"), label = shape)
    # A small limit: the check says where it stopped, and reads less.
    some <- wildcard_inheritance_diagnostics(groups, who = who, most = 5e4)
    expect_false(is.null(attr(some, "stopped")), label = shape)
  }
})

test_that("the star Allows that decide no path stay out of the reads", {
  # Many `/*` Allows beside one Disallow for each (#132).
  written <- 0
  eval <- wildcard_witness_eval
  local_mocked_bindings(wildcard_witness_eval = function(bodies, ids, paths) {
    size <- sum(nchar(bodies))
    written <<- written + size # nolint: undesirable_operator_linter.
    eval(bodies, ids, paths)
  })
  size <- function(n) {
    w <- growth_words(n)
    star <- data.frame(type = rep(c("allow", "disallow"), each = n),
                       value = c(paste0("/*x", w), paste0("/x", w)),
                       empty = FALSE)
    written <<- 0 # nolint: undesirable_operator_linter.
    at <- seq_len(n) + n
    open <- wildcard_star_reader(star)(star$value[at], as.list(star$value[at]))
    # The Allow is the longer match, so no path stays closed.
    expect_true(all(lengths(open) == 0L))
    written
  }
  expect_lt(size(60L), 2.6 * size(30L))
})

test_that("many crawlers in one end-anchor comparison give rows", {
  # Each name is in the first group and in one of its own (#152). R allows
  # 10,000 bytes in a variable name, about 1,200 crawlers here.
  name <- paste0("bot", growth_words(1500L))
  bytes <- charToRaw(paste0(
    growth_lines("User-agent: ", name), "Disallow: /a$\n\n",
    growth_lines("User-agent: ", name, "\nAllow: /a?\n")
  ))
  expect_no_error(robots_validate_text(bytes))
})

test_that("a group of many rules and crawlers is not crossed all at once", {
  # Each crawler of the first group also has a group of its own, so none stands
  # for another (#152).
  body <- function(n, own) {
    w <- growth_words(n)
    bytes <- charToRaw(paste0(
      growth_lines("User-agent: n", w), growth_lines("Disallow: /r", w), "\n",
      growth_lines("User-agent: n", w, "\nDisallow: /", own, w, "\n")
    ))
    validation_document(bytes, bytes, FALSE)$groups
  }
  asked <- integer()
  match_rules <- same_rule_match
  local_mocked_bindings(same_rule_match = function(key, ...) {
    asked <<- c(asked, length(key)) # nolint: undesirable_operator_linter.
    match_rules(key, ...)
  })
  # No rule has a twin: none is crossed with the crawlers.
  expect_identical(nrow(duplicate_rule_diagnostics(body(40L, "s"))), 0L)
  expect_identical(sum(asked), 0L)
  # Every rule has one: each part holds whole crawlers, and gives the same rows.
  groups <- body(40L, "r")
  rules <- groups$rules
  rules$readings <- no_readings(groups)
  rules$sole <- FALSE
  expand <- validation_token_expander(groups)
  parts <- class_parts(rules$group, expand, most = 200)
  expect_gt(length(parts), 5L)
  row_count <- function(among) length(expand(rules$group, among)$owner)
  expect_true(all(vapply(parts, row_count, 0L) <= 300L))
  expect_identical(sum(vapply(parts, row_count, 0L)),
                   length(expand(rules$group)$owner))
  whole <- duplicate_rule_repeats(rules, expand)
  expect_length(whole$owner, 40L)
  parts_of <- class_parts
  local_mocked_bindings(class_parts = function(group, expand, most) {
    parts_of(group, expand, most = 200)
  })
  expect_identical(duplicate_rule_repeats(rules, expand), whole)
  expect_length(tied_disallow_diagnostics(groups), 0L)
})

test_that("one rule on many lines is read twice per group (#164)", {
  body <- function(n) {
    w <- growth_words(n)
    charToRaw(paste0(
      growth_lines("User-agent: n", w),
      growth_lines("Disallow: /a", rep("", n)), "Allow: /a\nAllow: /a\n\n",
      growth_lines("User-agent: n", w, "\nDisallow: /a\nAllow: /a\n")
    ))
  }
  read <- 0
  expander <- validation_token_expander
  local_mocked_bindings(validation_token_expander = function(...) {
    expand <- expander(...)
    counted <- function(rule_group, among = NULL) {
      out <- expand(rule_group, among)
      read <<- read + length(out$owner) # nolint: undesirable_operator_linter.
      out
    }
    attributes(counted) <- attributes(expand)
    counted
  })
  work <- function(n) {
    doc <- validation_document(body(n), body(n), FALSE)
    read <<- 0 # nolint: undesirable_operator_linter.
    known <- validation_known_findings(doc)
    # Of the first group every rule line but the first of each type, and in
    # each group after it both rules.
    expect_length(known$duplicates$line, n + 2 * n)
    expect_length(known$tied, 2 * n)
    read
  }
  small <- work(40L)
  expect_gt(small, 0)
  expect_lt(work(80L), 2.6 * small)
})

test_that("reading a rule twice per group gives the rows of reading each", {
  # Groups that share crawlers, and spellings that readers take apart.
  rule <- c("Disallow: /a", "Allow: /a", "disallow: /a", "Disallow: /%c3%a9",
            "Disallow: /%C3%A9", "Disallow: /\u00e9", "Allow /a",
            "Disalow: /a", "Allow: /%c3%a9")
  names <- list(c("foo", "bar"), "foo", c("bar", "bingbot"), "foo/2", "*",
                c("Yandex", "foo", "bar"), "bingbot/2.0", "foo web")
  body <- function(seed) {
    pick <- function(x, k) x[1L + (seed * seq_len(k) * 7L + k) %% length(x)]
    paste(vapply(seq_len(7L), function(g) {
      seed <<- seed * 5L %% 7919L + g # nolint: undesirable_operator_linter.
      paste(c(paste("User-agent:", pick(names, 1L)[[1L]]), pick(rule, 9L), ""),
            collapse = "\n")
    }, ""), collapse = "\n")
  }
  rows <- function() {
    lapply(1:12, function(seed) {
      robots_validate_text(body(seed), per_line = TRUE)$diagnostics
    })
  }
  twice <- rows()
  local_mocked_bindings(class_twins = function(group, key) {
    list(keep = seq_along(group), as = seq_along(group))
  })
  expect_identical(rows(), twice)
  codes <- unlist(lapply(twice, `[[`, "code"))
  expect_true(all(c("duplicate_rule", "disallow_tied_by_allow") %in% codes))
})

test_that("the path of an Allow that matches nothing is still tried", {
  # Only the last Allow gives the path `/az`, which the one before it opens.
  rows <- robots_validate_text(paste(
    "User-agent: *", "Disallow: /a", "User-agent: foo", "Disallow: /a",
    "Allow: /*z$", "Allow: az", sep = "\n"
  ))$diagnostics
  rows <- rows[rows$code == "allow_reopens_wildcard_disallow", ]
  expect_match(rows$message, "line 5", fixed = TRUE)
  expect_match(rows$message, "/az", fixed = TRUE)
})

test_that("many groups with one name cost in line with their number", {
  # Each later group names the first few lines, not all earlier ones (#221).
  make <- function(n) {
    bytes <- charToRaw(growth_lines(
      "User-agent: *\nUser-agent: ", c(rep("FooBot", n - 1), "BarBot"),
      "\nDisallow: /a"
    ))
    validation_document(bytes, bytes, FALSE)
  }
  run <- function(doc) repeated_group_diagnostics(doc$groups, views = doc$views)
  rows <- expect_linear_time(run, make, 4000)
  expect_identical(nrow(rows), 2L * 3999L - 1L)
  star <- rows[startsWith(rows$message, "`User-agent: *`"), ]
  expect_match(star$message[[5L]], "as lines 1, 4, 7, 10 and 13 in earlier",
               fixed = TRUE)
  expect_match(star$message[[3999L]],
               "as lines 1, 4, 7, 10, 13 and 3994 more in earlier",
               fixed = TRUE)
  # Only the last group names another crawler than the first one.
  apart <- grepl("do not all name the same crawlers", star$message,
                 fixed = TRUE)
  expect_identical(which(apart), 3999L)
})

test_that("inheritance needs both a named crawler and a global group", {
  for (name in c("*", "ExampleBot")) {
    bytes <- charToRaw(paste0("User-agent: ", name, "\nDisallow: /shop/\n"))
    groups <- validation_document(bytes, bytes, FALSE)$groups
    expect_length(wildcard_inheritance_diagnostics(
      groups, who = fail("asked another reader without a comparison")
    ), 0L)
  }
})

test_that("a row left out still owns its line without a second advice pass", {
  bytes <- charToRaw(paste0(
    "User-agent: *\nDisallow: /closed\nAllow: /open\n",
    "User-agent: Claude-User\nDisallow: /other\n",
    "User-agent: ExampleBot\nDisallow: /more\n"
  ))
  doc <- validation_document(bytes, bytes, FALSE)
  read <- wildcard_disallow_rows
  calls <- 0L
  local_mocked_bindings(wildcard_disallow_rows = function(...) {
    calls <<- calls + 1L # nolint: undesirable_operator_linter.
    read(...)
  })
  rows <- wildcard_inheritance_diagnostics(
    doc$groups, claude_user = FALSE, who = doc$own$named$who, views = doc$views
  )
  expect_setequal(wildcard_inheritance_owned(rows), c(4L, 6L))
  expect_false(any(vapply(rows, `[[`, 0L, "line") == 4L))
  expect_identical(calls, 1L)
})
