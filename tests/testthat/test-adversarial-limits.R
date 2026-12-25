# Adversarial complexity guards: one generous setTimeLimit() bound per
# matcher engine on pathological wildcard and 512 KiB inputs, the rules that
# once made the rfc9309 matcher slow, plus linear-time parsing of long quoted
# Content-Type parameters and validator scale.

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
  rules <- lapply(text, function(p) {
    list(pattern = charToRaw(p), written = nchar(p))
  })
  p <- rfc9309_reading_p_v1()
  other <- p
  other[c("inner_dollar", "star_unit")] <- c("literal", "unit")
  for (path in c("/", "/a", "/A%2Fb", "/a$b", "/a|?b=1")) {
    units <- rfc9309_units_v1(charToRaw(path))
    for (x in list(p, other)) {
      target <- rfc9309_canonical_target_v1(units, x)
      together <- rfc9309_rule_matches_v1(rules, target, x)
      for (k in seq_along(rules)) {
        alone <- rfc9309_rule_matches_v1(rules[k], target, x)
        expect_identical(together$match[[k]], alone$match[[1L]],
                         info = paste(path, text[[k]]))
        expect_identical(together$triggers[k, ], alone$triggers[1L, ],
                         info = paste(path, text[[k]]))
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
