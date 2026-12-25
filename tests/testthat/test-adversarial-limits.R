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
  # less. Each rule takes a few seconds at most, and took far longer than the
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
