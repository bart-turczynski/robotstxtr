# Adversarial complexity guards: one generous setTimeLimit() bound per
# matcher engine on pathological wildcard and 512 KiB inputs, the rules that
# once made the rfc9309 matcher slow, plus linear-time parsing of long quoted
# Content-Type parameters and validator scale.

skip_on_cran()

# The rfc9309 matcher's row for one URL.
rfc9309_row <- function(body, url, token,
                        shared = rfc9309_body_context_v1(body), ...) {
  r <- rfc9309_rows_v1(shared, rfc9309_request_targets_v1(url), token, ...)
  list(
    decision = if (r$allow) "allow" else "disallow", basis = r$basis,
    basis_points = r$basis_points, closed = rfc9309_points_in_v1(r$closed)
  )
}

# The matches of rules, given as text, with one path under the reading `x`.
rfc9309_rules_on_path <- function(rules, path, x) {
  at <- seq_along(rules)
  patterns <- rfc9309_patterns_v1(rules, x)
  target <- rfc9309_canonical_targets_v1(rfc9309_target_units_v1(path), x)
  c(rfc9309_rule_matches_v1(patterns, at, target, x),
    patterns[c("written", "n_ops", "n_lits", "folds", "hex_after_star")],
    list(triggers = patterns$triggers,
         keys = lapply(at, function(k) {
           rfc9309_pattern_keys_v1(rfc9309_tokens_of_v1(patterns, k), TRUE)
         })))
}

al_with_limit <- function(seconds, expr) {
  setTimeLimit(elapsed = seconds, transient = TRUE)
  on.exit(setTimeLimit(elapsed = Inf, transient = TRUE), add = TRUE)
  force(expr)
}

test_that("each matcher engine finishes pathological wildcards and 512 KiB", {
  # Classic backtracking trap: repeated * segments against a non-matching tail,
  # plus a body right near 512 KiB.
  star_rule <- paste0("/", strrep("a*", 30L), "b$")
  star_url <- paste0("https://example.com/", strrep("a", 80L), "c")
  star_body <- paste0("User-agent: *\nDisallow: ", star_rule, "\n")

  filler <- paste(rep(paste0("# ", strrep("x", 97L)), 5000L), collapse = "\n")
  big_body <- paste0("User-agent: *\nDisallow: /secret\n", filler, "\n")
  big_url <- "https://example.com/secret/page"

  engines <- list(
    list(backend = "google", ruleset = "google", token = "FooBot"),
    list(backend = "bing", ruleset = "google", token = "bingbot"),
    list(backend = "yandex", ruleset = "yandex", token = "Yandex"),
    list(backend = "rfc9309", ruleset = "rfc9309", token = "FooBot")
  )

  for (eng in engines) {
    al_with_limit(15, {
      r_star <- robots_evaluate_text_v1(
        star_body, star_url, eng$token, eng$ruleset, eng$backend
      )$results
      expect_true(
        r_star$matcher_status %in% c(
          "evaluated", "matcher_work_limit_exceeded"
        ),
        info = paste(eng$backend, "star")
      )
      if (identical(r_star$matcher_status, "evaluated")) {
        expect_identical(r_star$url_decision, "allow", info = eng$backend)
      }

      r_big <- robots_evaluate_text_v1(
        big_body, big_url, eng$token, eng$ruleset, eng$backend
      )$results
      expect_identical(
        r_big$matcher_status, "evaluated", info = paste(eng$backend, "big")
      )
      expect_identical(
        r_big$url_decision, "disallow", info = paste(eng$backend, "big")
      )
    })
  }
})

test_that("the rfc9309 matcher stays fast on rules made of stars", {
  # #103. The limit is CPU time, so that other work on the machine matters
  # less. Each rule takes a few seconds at most, and took longer than the
  # limit before.
  decide <- function(rule, path) {
    setTimeLimit(cpu = 12, transient = TRUE)
    on.exit(setTimeLimit(cpu = Inf, transient = TRUE), add = TRUE)
    r <- robots_evaluate_text_v1(
      paste0("User-agent: *\nDisallow: /", rule, "\n"),
      paste0("https://example.com", path), "FooBot", "rfc9309", "rfc9309"
    )$results
    c(r$matcher_status, r$url_decision)
  }
  # Many `*` against a long path: at most path length times rule length.
  expect_identical(
    decide(strrep("a*", 8000L), paste0("/", strrep("a", 8000L))),
    c("evaluated", "disallow")
  )
  # One long run of `*`: the length of the rule, not its square.
  expect_identical(
    decide(strrep("*", 60000L), "/x"),
    c("evaluated", "disallow")
  )
})

test_that("the rfc9309 matcher reads each rule of a file by itself", {
  # #115. All rules of a file are split and matched together. Each must get
  # what it gets alone: an escape cut short at a rule's end, a `$` that ends
  # one rule only and a rule that ends in `*` must not reach into the next.
  text <- c("/a%", "41", "/a%4", "1", "/a$", "/a$b", "/a*", "2Fb", "/A", "/a",
            "*", "$", "%2a", "/%61", "/*?b=", "/a|", "/caf%C3%A9", "/*2")
  p <- rfc9309_reading_p_v1()
  other <- p
  other[c("inner_dollar", "star_unit")] <- c("literal", "unit")
  for (path in c("/", "/a", "/A%2Fb", "/a$b", "/a|?b=1")) {
    for (x in list(p, other)) {
      together <- rfc9309_rules_on_path(text, path, x)
      for (k in seq_along(text)) {
        alone <- rfc9309_rules_on_path(text[[k]], path, x)
        of_rule <- lapply(together$hits[-2L], `[`, together$hits$pattern == k)
        expect_identical(of_rule, alone$hits[-2L],
                         info = paste(path, text[[k]]))
        expect_identical(together$triggers[k, ], alone$triggers[1L, ],
                         info = paste(path, text[[k]]))
        for (fact in c("written", "n_ops", "n_lits", "folds", "hex_after_star",
                       "keys")) {
          expect_identical(together[[fact]][k], alone[[fact]],
                           info = paste(path, text[[k]], fact))
        }
      }
    }
  }
})

test_that("each reading of a rule still counts towards the rfc9309 basis", {
  # #115. The answers of the code that read every rule by itself, for rules
  # that match under some readings of one point only.
  cases <- list(
    c("/a?b=/c", "Allow: /a", "Disallow: /a?b=/c", "disallow", "required", NA),
    c("/a?b:c", "Allow: /a", "Disallow: /*%3Ac", "allow", "choice",
      "reserved_class"),
    c("/a,b?c,d", "Allow: /a", "Disallow: /*,b?c%2Cd", "allow", "choice",
      "reserved_class"),
    c("/a|b", "Allow: /a", "Disallow: /a%7Cb", "disallow", "choice",
      "other_ascii"),
    c("/ab", "Allow: /a", "Disallow: /%61b", "disallow", "choice",
      "rule_decoding"),
    c("/p$q", "Allow: /p", "Disallow: /p$q", "allow", "choice",
      "inner_dollar"),
    c("/%2Fb", "Allow: /", "Disallow: /*2F", "disallow", "choice",
      "star_unit"),
    c("/a", "Allow: /a", "Disallow: /A", "allow", "recommended",
      "path_case; tie")
  )
  for (case in cases) {
    r <- robots_evaluate_text_v1(
      paste0("User-agent: *\n", case[[2L]], "\n", case[[3L]], "\n"),
      paste0("https://example.com", case[[1L]]), "FooBot", "rfc9309",
      "rfc9309"
    )$results
    expect_identical(
      c(r$url_decision, r$rfc9309_basis, r$rfc9309_basis_points), case[4:6],
      info = paste(case[1:3], collapse = " ")
    )
  }
})

test_that("URLs matched together get what each gets alone from rfc9309", {
  # The URLs fire different points, so the closure parts them more than once.
  body <- charToRaw(paste0(
    "User-agent: *\nAllow: /a\nDisallow: /A\nDisallow: /*b=1\n",
    "Allow: /*2Fx\nDisallow: /~c%7Ed$\nDisallow: /e;f\nAllow: /e%3Bf\n"
  ))
  urls <- paste0("https://example.com", c(
    "/a", "/A", "/", "/robots.txt", "/z?b=1", "/z?b%3D1", "/y%2Fx",
    "/~c~d", "/e;f", "/e%3Bf", "/a", "?b=1#c"
  ))
  targets <- rfc9309_request_targets_v1(urls)
  shared <- rfc9309_body_context_v1(body)
  for (work_limit in c(rfc9309_work_limit_v1(), 20000, 0)) {
    together <- rfc9309_rows_v1(shared, targets, "FooBot",
                                work_limit = work_limit)
    alone <- lapply(targets, function(target) {
      rfc9309_rows_v1(rfc9309_body_context_v1(body), target, "FooBot",
                      work_limit = work_limit)
    })
    for (column in names(together)) {
      expect_identical(together[[column]],
                       unlist(lapply(alone, `[[`, column)), info = column)
    }
  }
  expect_gt(length(unique(together$closed)), 2L)
})

test_that("rules match alike whether or not rfc9309 counts their work", {
  rules <- c("/", "/a", "/a$", "/*a", "/*a$", "/a*", "/*b*a", "/*ab*ab$", "*$",
             "/*2F*b", "/*B*a*", "/a*a*a", "/*aa*$", "/a%62*%2F", "/*c", "/$*a")
  paths <- c("/", "/a", "/aaaa", "/abab", "/xbAab", "/ab%2F2Fb", "/b?a=ab",
             "/aabaa/ab?ba", "/%2Fb")
  readings <- rfc9309_reading_p_v1()
  for (star_unit in rfc9309_variant_points_v1()$star_unit$readings) {
    x <- replace(readings, "star_unit", star_unit)
    patterns <- rfc9309_patterns_v1(rules, x)
    target <- rfc9309_canonical_targets_v1(rfc9309_target_units_v1(paths), x)
    match_all <- function(...) {
      rfc9309_rule_matches_v1(patterns, seq_along(rules), target, x, ...)$hits
    }
    counted <- match_all()
    expect_gt(length(counted$row), 40L)
    expect_identical(match_all(enough = rep(-Inf, length(paths))), counted)
    # The count stops halfway through a rule.
    expect_identical(match_all(enough = rep(1700, length(paths))), counted)
  }
})

test_that("rfc9309 counts the same octets on either side of the query mark", {
  rules <- c("/a?x=*", "/a?x=$", "/*=", "/*=*", "/*/*", "/*?*?", "/*??",
             "/a*?x=/*$", "/*a?b?c", "/*?b?c*", "/*2F$", "/*2F?*", "/*2F*",
             "/a$*", "/*$*a", "/a?$$", "/a?*$", "*=*/*", "*/?*", "**?**")
  paths <- c("/a", "/a?", "/a?x=", "/a?x=/", "/a=b?x=y", "/a?b?c", "/a??",
             "/a%3Fb?c", "/a?b%3Fc", "/%2F?%2F", "/a?%2F", "/a?x=%2f",
             "/A?X=/", "/a/b?c/d", "/a=b?c=d/", "/%2F?a%2Fb")
  for (reading in c("figure4_data", "figure4_delimiter")) {
    for (unit in c("octet", "unit")) {
      x <- rfc9309_reading_p_v1()
      x[["reserved_class"]] <- reading
      x[["star_unit"]] <- unit
      patterns <- rfc9309_patterns_v1(rules, x)
      target <- rfc9309_canonical_targets_v1(rfc9309_target_units_v1(paths), x)
      matches <- function(limit) {
        rfc9309_rule_matches_v1(patterns, seq_along(rules), target, x,
                                enough = rep(limit, length(paths)))
      }
      counted <- matches(Inf)
      short <- matches(-Inf)
      expect_identical(short$hits, counted$hits)
      expect_identical(matches(1700)$hits, counted$hits)
      expect_true(all(short$work < counted$work))
    }
  }
})

test_that("a file whose only rules are empty ties under rfc9309", {
  for (body in c("User-agent: *\nAllow:\nDisallow:\n",
                 "User-agent: *\nDisallow:\nAllow:\n")) {
    r <- rfc9309_row(charToRaw(body), "https://example.com/a", "FooBot")
    expect_identical(r$decision, "allow", info = body)
  }
})

test_that("a time limit stops the rfc9309 matcher inside a long match", {
  # Rules that differ in letter case alone, each with a `*` at its end: without
  # the limit, going over half a million octets for each takes over 10 seconds.
  bits <- vapply(1:14000, function(k) {
    paste(ifelse(bitwAnd(k, 2^(0:13)) > 0, "A", "a"), collapse = "")
  }, character(1L))
  body <- paste0("User-agent: *\n",
                 paste0("Disallow: /=", bits, "*\n", collapse = ""))
  url <- paste0("https://example.com/%3D", strrep("a", 5e5))
  taken <- system.time({
    expect_error({
      setTimeLimit(cpu = 1.5, transient = TRUE)
      robots_evaluate_text_v1(body, url, "FooBot", "rfc9309", "rfc9309")
    }, "time limit")
    setTimeLimit(cpu = Inf, transient = TRUE)
  })
  expect_lt(sum(taken[1:2]), 6)
})

test_that("the rfc9309 adapter tells URLs apart by their octets", {
  text <- "https://example.com/\u00e9"
  urls <- c(text, iconv(text, "UTF-8", "latin1"))
  body <- charToRaw("User-agent: *\nDisallow: /%E9\n")
  decide <- function(url) {
    match_rfc9309_v1(rep(list(body), length(url)), url, "FooBot")$url_decision
  }
  expect_identical(decide(urls), c("allow", "disallow"))
  expect_identical(decide(rev(urls)), c("disallow", "allow"))
})

test_that("the rfc9309 adapter answers no rows with no rows", {
  none <- match_rfc9309_v1(list(), character(), character())
  one <- match_rfc9309_v1(list(raw()), "https://example.com/", "FooBot")
  expect_identical(nrow(none), 0L)
  expect_identical(lapply(none, typeof), lapply(one, typeof))
  # Names of the bodies are no part of the answer.
  bodies <- list(raw(), charToRaw("User-agent: *"))
  expect_identical(match_rfc9309_v1(setNames(bodies, c(NA, "a")), "/", "*"),
                   match_rfc9309_v1(bodies, "/", "*"))
})

test_that("rfc9309 works out long URLs in smaller sets than short ones", {
  body <- charToRaw("User-agent: *\nDisallow: /a\n")
  sets_of <- function(targets, bytes = body) {
    sets <- rfc9309_row_sets_v1(seq_along(targets), bytes, targets)
    expect_setequal(unlist(sets), seq_along(targets))
    lengths(sets)
  }
  expect_identical(sets_of(rep("/a", 5000L)), 5000L)
  expect_lte(max(sets_of(rep(strrep("a", 8000L), 500L))), 63L)
  expect_identical(sets_of(rep(strrep("a", 6e5), 3L)), rep(1L, 3L))
  expect_lte(max(sets_of(rep("/a", 500L), raw(5e5))), 40L)
  # The rows come back in the order they were asked for.
  urls <- paste0("https://example.com/", rep(c("a", "b"), 100L),
                 strrep("x", 7000L), seq_len(200L))
  r <- match_rfc9309_v1(rep(list(body), 200L), urls, "FooBot")
  expect_identical(r$url_decision, rep(c("disallow", "allow"), 100L))
})

test_that("a rule of many dollar signs is read in one pass for rfc9309", {
  setTimeLimit(cpu = 12, transient = TRUE)
  on.exit(setTimeLimit(cpu = Inf, transient = TRUE), add = TRUE)
  used <- function(rule) {
    body <- paste0("User-agent: *\nDisallow: ", rule, "\n")
    length(rfc9309_matcher_lines(charToRaw(body))$rules)
  }
  expect_identical(used(paste0("/", strrep("$", 4e5))), 1L)
  expect_identical(
    vapply(c("/a$", "/a$*", "/a*$$", "/a$b", "/$*$b", "/$a$", "/a*"), used, 1L,
           USE.NAMES = FALSE),
    c(1L, 1L, 1L, 0L, 0L, 0L, 1L)
  )
})

test_that("a large file or a long URL finishes within bound for rfc9309", {
  setTimeLimit(cpu = 20, transient = TRUE)
  on.exit(setTimeLimit(cpu = Inf, transient = TRUE), add = TRUE)
  answer <- function(body, path) {
    robots_evaluate_text_v1(body, paste0("https://example.com/", path),
                            "FooBot", "rfc9309", "rfc9309")$results
  }
  # Lines without a rule, in UTF-16: each is read under every reading of the
  # bytes.
  wide <- as.vector(rbind(charToRaw(strrep("a:b\n", 32768L)), as.raw(0)))
  expect_identical(
    answer(c(as.raw(c(0xff, 0xfe)), wide), "")$url_decision, "allow"
  )
  # A URL of many separators, which are each a unit of their own.
  expect_identical(
    answer("User-agent: *\nDisallow: /a\n",
           paste0("?", strrep("=", 5e5)))$url_decision, "allow"
  )
  # Rules made of stars against a long path: past the work limit, no rule costs
  # its length times the path's.
  stars <- vapply(1:3000, function(k) {
    bits <- bitwAnd(k, 2^(0:11)) > 0
    paste(c("a*", "b*")[1L + rep(bits, 2L)], collapse = "")
  }, character(1L))
  body <- paste0("User-agent: *\n",
                 paste0("Disallow: /*", stars, "c$\n", collapse = ""))
  r <- answer(body, paste0(strrep("ab", 32000L), "cd"))
  expect_identical(r$url_decision, "allow")
})

test_that("the rfc9309 matcher stays fast on many rules with many readings", {
  # #115. 800 rules that every reading of the standard must be tried on: about
  # a second of CPU time, and half a minute when each reading splits and
  # matches every rule by itself.
  rules <- paste0("Disallow: /*", seq_len(800L), "A%61|?*2$a\n",
                  collapse = "")
  setTimeLimit(cpu = 12, transient = TRUE)
  on.exit(setTimeLimit(cpu = Inf, transient = TRUE), add = TRUE)
  r <- robots_evaluate_text_v1(
    paste0("User-agent: *\n", rules), "https://example.com/x/%2F?a=1",
    "FooBot", "rfc9309", "rfc9309"
  )$results
  expect_identical(c(r$matcher_status, r$url_decision),
                   c("evaluated", "allow"))
})

test_that("the rfc9309 work limit moves the basis, never the decision", {
  # #118.
  row <- function(rules, path, work_limit) {
    r <- rfc9309_row(
      charToRaw(paste0("User-agent: *\n", paste0(rules, "\n", collapse = ""))),
      paste0("https://example.com", path), "FooBot", work_limit = work_limit
    )
    c(r$decision, r$basis, r$basis_points)
  }
  # Two readings of `%61` disagree on the first file.
  split <- c("Allow: /*a", "Disallow: /*%61b")
  expect_identical(row(split, "/ab", Inf),
                   c("disallow", "choice", "rule_decoding"))
  expect_identical(
    row(split, "/ab", 0),
    c("disallow", "choice", "rule_decoding; specificity; closure_limit")
  )
  # Every reading gives one answer here, which a stopped row cannot say.
  expect_identical(row("Disallow: /*b", "/ab?x", Inf),
                   c("disallow", "required", NA))
  stopped <- row("Disallow: /*b", "/ab?x", 0)
  expect_identical(stopped[1:2], c("disallow", "choice"))
  expect_match(stopped[[3L]], "; closure_limit$")
  # A file that no reading changes needs one evaluation, which always counts.
  expect_identical(row("Disallow: /*b", "/ab", 0),
                   c("disallow", "required", NA))
})

test_that("the rfc9309 work limit counts what a rule costs, not time", {
  # #118. The matcher counts its own steps, so the numbers are the same on
  # every machine. Each was compared with the CPU time of its shape: a unit is
  # about 100 ns.
  a <- function(n) strrep("a", n)
  work <- function(rules, path, ...) {
    x <- replace(rfc9309_reading_p_v1(), ...names(), c(...))
    rfc9309_rules_on_path(rules, path, x)$work
  }
  # Looking for `n` literals of `size` octets in all costs this per octet of
  # the path.
  look <- function(n, size) n / 10 + size / 1000
  # A rule, its three steps, and what each does: `/` at one position, a `*`
  # over the two after it, and `a` at both and then at the one that fits.
  expect_equal(work("/*a", "/aa"),
               1500 + 3 * 50 + (50 + 1 / 5) + (100 + 3 / 5) +
                 (50 + 3 / 5) + (10 + 2 / 5) + 3 * look(2, 2))
  # The path has no `b`, so the rule is only looked at.
  expect_equal(work("/*a*b", "/a"), 2 * look(3, 3))
  # A run of `*` is one, and each rule counts by itself.
  expect_equal(work("/**a***b", "/ab"), work("/*a*b", "/ab"))
  # `/` is looked for once.
  expect_equal(work(c("/*a", "/*b"), "/ab"),
               work("/*a", "/ab") + work("/*b", "/ab") - 3 * look(1, 1))
  # Shapes made to cost much for their size, against 8,000 octets. The counts
  # are at least the positions a step looks at, a fifth of a unit each.
  path <- paste0("/", a(8000L), "b")
  # Many `*`; a `$` that every position of the last one must reach.
  expect_gt(work(paste0("/", strrep("*a", 500L), "$"), path),
            500 * 3 * 7000 / 5)
  # A long literal after a `*` that occurs at nearly every octet.
  expect_gt(work(paste0("/*", a(4000L), "$"), path), 4000 * 4000 / 5)
  # Many rules with one long start and a `*` after it.
  expect_gt(work(paste0("/", a(3000L), "*", a(1:5)), path),
            5 * (1500 + 3 * 5000 / 5))
  # Literals that differ in their last octet only, and don't occur.
  expect_equal(work(paste0("/*", a(1000L), c("c", "d")), path),
               8002 * look(3, 2003))
  # Under Figure 4's readings each `=` and `/` is a step of its own, whether a
  # `*` stands before it or not.
  same <- strrep("=", 4000L)
  expect_gt(work(paste0("/?", same), paste0("/?", same, "a"),
                 reserved_class = "figure4_data"), 4000 * 150)
  sides <- paste0(strrep("/", 4000L), "?", strrep("/", 4000L), "a")
  expect_gt(work(paste0("/*", strrep("/", 200L)), sides,
                 reserved_class = "figure4_data"), 200 * 3 * 7000 / 5)
  # One literal whose form differs by component, after a `*` over the five
  # octets of `/a?=a` and its end: telling the components apart, then for each
  # of the three its own positions (two, one and two) and what a literal costs
  # there, `%3D` before the query and `=` in it. Then all again in lower case.
  expect_equal(work("*=", "/a?=a", reserved_class = "figure4_data"),
               1500 + 2 * (2 * 50 + (100 + 6 / 5) + (50 + 6 / 5) +
                             3 * (100 + 6 / 5) + (50 + 2 / 5) + (50 + 1 / 5) +
                             (50 + 2 / 5) + 2 * (10 + 2 / 5)))
  # Rows that share a body count for themselves.
  body <- charToRaw("User-agent: *\nDisallow: /*%61b\nAllow: /*a\n")
  shared <- rfc9309_body_context_v1(body)
  url <- "https://example.com/ab"
  first <- rfc9309_row(body, url, "FooBot", shared, work_limit = 5000)
  expect_match(first$basis_points, "; closure_limit$")
  expect_identical(
    rfc9309_row(body, url, "FooBot", shared, work_limit = 5000), first
  )
  expect_identical(
    rfc9309_row(body, url, "FooBot", work_limit = 5000), first
  )
  # Under this limit one row finishes, though 5,000 stops it: so two rows cost
  # more together, and only a count of its own lets the second one finish.
  shared <- rfc9309_body_context_v1(body)
  for (one in c(url, "https://example.com/xab")) {
    expect_match(rfc9309_row(body, one, "FooBot",
                             work_limit = 5000)$basis_points,
                 "; closure_limit$")
    expect_identical(
      rfc9309_row(body, one, "FooBot", shared,
                     work_limit = 8000)$basis_points, "rule_decoding"
    )
  }
})

test_that("the rfc9309 matcher stops trying readings of a hostile file", {
  # #118. About ten seconds of CPU time each with the work limit, over a minute
  # without it: one rule of 32 KB made of `*`, and three rules with a literal
  # of 4,000 octets that nearly occurs at every octet of the path.
  tail <- "A%61|?*2$a"
  rules <- list(
    paste0("Disallow: /", strrep("a*", 16000L), tail),
    paste0("Disallow: /*", strrep("a", 4000L + 1:3), tail)
  )
  for (r in rules) {
    setTimeLimit(cpu = 40, transient = TRUE)
    on.exit(setTimeLimit(cpu = Inf, transient = TRUE), add = TRUE)
    out <- match_rfc9309_v1(
      list(charToRaw(paste0("User-agent: *\n", paste(r, collapse = "\n")))),
      paste0("https://example.com/", strrep("a", 8000L), "Aa|?x%2F2$a"),
      "FooBot"
    )
    expect_identical(c(out$url_decision, out$rfc9309_basis),
                     c("allow", "choice"))
    expect_match(out$rfc9309_basis_points, "; closure_limit$")
  }
})

test_that("the rfc9309 matcher reads a line once per reading that changes it", {
  # #123.
  read_lines <- rfc9309_read_lines_v1
  match_rules <- rfc9309_stage_matches_v1
  calls <- new.env()
  calls$lines <- 0L
  calls$sets <- 0L
  local_mocked_bindings(
    rfc9309_read_lines_v1 = function(pre, ...) {
      calls$lines <- calls$lines + length(pre$line)
      read_lines(pre, ...)
    },
    rfc9309_stage_matches_v1 = function(...) {
      calls$sets <- calls$sets + 1L
      match_rules(...)
    }
  )
  # Ten agents that `ua_value` reads in three ways, 20 rules with one reading
  # and 30 that `pattern_ws` and `slashless_other` read in six.
  body <- paste0(
    c(rep("User-agent: * x", 10L), paste0("Disallow: /p", 1:20),
      paste0("Disallow: b c", 1:30)), "\n", collapse = ""
  )
  row <- rfc9309_row(charToRaw(body), "https://example.com/x", "FooBot")
  expect_identical(row$closed, c("pattern_ws", "ua_value", "pre_group_rule",
                                 "slashless_other", "other_ascii"))
  expect_identical(calls$lines, 10L * 3L + 20L + 30L * 6L)
  # The 72 readings select four sets of rules (none, the 20, and those with
  # `/b` or with the 30 as `/b c1`), each matched under two readings of
  # `other_ascii`.
  expect_identical(calls$sets, 4L * 2L)
})

test_that("every reading a line is shared under counts towards the basis", {
  # #123. `p` is read first, so a point missing from what a line or a set of
  # rules is kept under leaves the decision right and the basis wrong. The
  # answers of the code that read every line anew.
  basis <- function(body) {
    r <- rfc9309_row(charToRaw(body), "https://example.com/ab", "foo")
    c(r$decision, r$basis, r$basis_points)
  }
  expect_identical(basis("User-agent: *\nDisallow: /a b"),
                   c("allow", "choice", "final_line; pattern_ws"))
  expect_identical(
    basis("User-agent: * x\nDisallow: a\nDisallow: *a\nAllow: /a b"),
    c("allow", "choice",
      paste0("final_line; pattern_ws; ua_value; pre_group_rule; ",
             "slashless_star; slashless_other; other_ascii; specificity; ",
             "tie; closure_limit"))
  )
  expect_identical(basis("User-agent: *\nDisalow: /a"),
                   c("allow", "choice", "final_line; misspelling"))
  expect_identical(basis("User-agent: *\nDisallow: /a\x7f"),
                   c("allow", "choice", "final_line; pattern_ws; del_octet"))
})

test_that("the first of equal rules decides under the rfc9309 matcher", {
  # #123 compares equal rules once.
  line <- function(rules) {
    match_rfc9309_v1(
      list(charToRaw(paste0("User-agent: *\n",
                            paste0(rules, "\n", collapse = "")))),
      "https://example.com/ab", "FooBot"
    )[c("url_decision", "matched_line", "matched_rule_value")]
  }
  same <- c("Disallow: /a", "Disallow: /a", "Allow: /b", "Disallow: /a")
  expect_identical(line(same)$matched_line, 2L)
  # An allow and a disallow with one pattern are two rules.
  expect_identical(line(c("Disallow: /a", "Allow: /a", "Allow: /a")),
                   line(c("Disallow: /b", "Allow: /a")))
  # `/%61` matches what `/a` does, but is a rule of its own.
  expect_identical(line(c("Disallow: /%61", "Disallow: /a"))$matched_line, 2L)
})

test_that("many groups and equal rules finish within bound for rfc9309", {
  # #123. About a second of CPU time; reading every line again under every
  # reading took 28. The body leaves so many points open that not all their
  # readings are tried, `refused_rule` (#136) among them.
  body <- paste0(strrep("User-agent: a b\n", 1300L), "Disallow: x d\x7f\n",
                 strrep("User-agent: x\nDisallow: /b$c\n", 1300L))
  setTimeLimit(cpu = 12, transient = TRUE)
  on.exit(setTimeLimit(cpu = Inf, transient = TRUE))
  out <- match_rfc9309_v1(list(charToRaw(body)), "https://example.com/x",
                          "FooBot")
  expect_identical(c(out$url_decision, out$rfc9309_basis),
                   c("allow", "choice"))
  expect_match(out$rfc9309_basis_points, "; closure_limit$")
})

test_that("long quoted Content-Type parameters finish within bound", {
  # RFC 9110 section 5.6.4: a 64 KiB quoted value and a 32 KiB quoted-pair
  # string must parse in one pass rather than copying byte by byte.
  quoted_val <- paste0("text/plain; x=\"", strrep("a", 65536L), "\"")
  quoted_pairs <- paste0("text/plain; charset=\"", strrep("\\a", 32768L), "\"")

  al_with_limit(10, {
    p1 <- content_type_parse(quoted_val)
    expect_identical(p1$reason, NA_character_)
    expect_identical(p1$media_type, "text/plain")

    p2 <- content_type_parse(quoted_pairs)
    expect_identical(p2$charsets, strrep("a", 32768L))
  })
})

test_that("a long run of blanks inside a text finishes within bound", {
  # #227. Milliseconds of CPU time each; about half a minute or more while
  # every blank of the run was tried as the start of the end. The limits come
  # after the call, for setTimeLimit() cannot end one regex.
  inner <- paste0("a", strrep(" \t", 32768L), "b")
  cpu <- function(expr) system.time(expr)[["user.self"]]

  expect_lt(cpu(seconds <- http_date_seconds(inner, 0)), 5)
  expect_identical(seconds, NA_real_)
  expect_lt(cpu(delay <- retry_after_delay(inner, inner, 0)), 5)
  expect_identical(delay, NA_real_)

  inner <- paste0("a", strrep(" \t", 131072L), "b")
  line <- charToRaw(paste0(inner, " # ", inner))
  expect_lt(cpu(profile <- cd_lexical_profile(line)), 5)
  expect_identical(profile$full, "a b")
  expect_identical(profile$with_comment, paste0("a b\001 # ", inner))
})

test_that("trim_blanks() trims as trimws() does", {
  x <- c(
    all = " \t ", none = "", na = NA, ends = "\t a b \t", inner = "a \t b",
    line = " a \n", other = "\r a \f", utf8 = " \u00fc \u00a0 ",
    latin1 = " \xfc "
  )
  Encoding(x[["latin1"]]) <- "latin1"
  expect_identical(trim_blanks(x), trimws(x, whitespace = "[ \t]"))
})

test_that("validator handles many distinct crawlers and sitemaps in bound", {
  agents <- paste0(
    "User-agent: Bot", seq_len(400L), "\nDisallow: /p", seq_len(400L)
  )
  sitemaps <- paste0("Sitemap: https://example.com/s", seq_len(400L), ".xml")
  body <- paste(c(agents, sitemaps), collapse = "\n")

  al_with_limit(15, {
    v <- robots_validate_text(body)
    expect_identical(v$documents$user_agent_directives, 400L)
    expect_identical(v$documents$sitemap_directives, 400L)
  })
})

test_that("the rfc9309 matcher refuses a target too long to count (#232)", {
  match_sized <- function(size) {
    robotstxtr_rfc9309_match_(
      tokens = list(op = 0L, text = 1L, path = "/a", separator = "/a",
                    query = "/a", texts = "/a"),
      rules = list(first = 1L, size = 1L, folds = FALSE),
      targets = list(octets = charToRaw("/ab"), first = 1L, size = size,
                     path = 3L, unit_start = logical()),
      rows = list(target = 1L, work = 0, enough = Inf)
    )
  }
  expect_identical(match_sized(3L)$consumed, 2L)
  # A longer one has no integer size, so it comes as NA.
  for (size in c(.Machine$integer.max, NA_integer_)) {
    expect_error(match_sized(size), "2^31 - 1 octets or more", fixed = TRUE)
  }
})
