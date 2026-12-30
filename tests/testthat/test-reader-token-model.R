# Reader token model and AI-fetcher presets (chatgpt, claude, gemini) plus
# the four engine readers (google, bing, yandex, rfc9309).

test_that("chatgpt binds OAI-SearchBot only and keeps index.html & query /", {
  # ChatGPT-User ignores * and its own group when OAI-SearchBot is absent.
  no_oai <- paste0(
    "User-agent: ChatGPT-User\nDisallow: /\n\n",
    "User-agent: *\nDisallow: /\n"
  )
  r_star <- robots_evaluate_text_v1(
    no_oai, "https://example.com/a", reader = "chatgpt"
  )$results
  expect_identical(r_star$url_decision, "allow")
  expect_identical(r_star$reason, "default_allow")

  # OAI-SearchBot group binds ChatGPT-User; index.html shortcut applies.
  body <- paste0(
    "User-agent: OAI-SearchBot\n",
    "Disallow: /dir/\n",
    "Allow: /dir/index.html\n",
    "Disallow: /q?a=/b\n"
  )
  r <- robots_evaluate_text_v1(
    body,
    c("https://example.com/dir/", "https://example.com/q?a=/b"),
    reader = "chatgpt"
  )$results
  expect_identical(r$url_decision, c("allow", "disallow"))
  expect_identical(r$matcher_url[[2L]], "https://example.com/q?a=/b")
})

test_that("claude binds Claude-User else *, strips trailing /, encodes ?/", {
  # Claude-User falls back to *, strips non-root trailing / and encodes query /.
  # Google's index.html shortcut works for it on `/` only: any other folder has
  # lost its final / by then, so `Allow: /dir/index.html` does not open /dir/.
  body <- paste0(
    "User-agent: *\n",
    "Disallow: /dir/\n",
    "Allow: /dir/index.html\n",
    "Disallow: /dir\n",
    "Disallow: /q?a=%2Fb\n"
  )
  r <- robots_evaluate_text_v1(
    body,
    c("https://example.com/", "https://example.com/dir/",
      "https://example.com/q?a=/b"),
    reader = "claude"
  )$results
  expect_identical(r$matcher_url[[1L]], "https://example.com/")
  expect_identical(r$matcher_url[[2L]], "https://example.com/dir")
  expect_identical(r$matcher_url[[3L]], "https://example.com/q?a=%2Fb")
  expect_identical(r$url_decision, c("allow", "disallow", "disallow"))

  # Own Claude-User group overrides *.
  own <- paste0(
    "User-agent: Claude-User\nAllow: /open\n\n",
    "User-agent: *\nDisallow: /\n"
  )
  r_own <- robots_evaluate_text_v1(
    own, "https://example.com/open", reader = "claude"
  )$results
  expect_identical(r_own$url_decision, "allow")
  expect_identical(r_own$group_token, "Claude-User")
})

test_that("claude decodes invalid UTF-8 bytes as U+FFFD before matching", {
  # Live-probed Claude-User replacement decoding: lone 0xff becomes U+FFFD
  # (EF BF BD -> %EF%BF%BD) in the rule, unlike Google/ChatGPT which read %FF.
  body <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0xff),
            charToRaw("\n"))
  r_cl <- robots_evaluate_text_v1(
    body,
    c("https://example.com/a%EF%BF%BD", "https://example.com/a%FF"),
    reader = "claude"
  )$results
  expect_identical(r_cl$url_decision, c("disallow", "allow"))

  r_go <- robots_evaluate_text_v1(
    body,
    c("https://example.com/a%EF%BF%BD", "https://example.com/a%FF"),
    "FooBot", reader = "google"
  )$results
  expect_identical(r_go$url_decision, c("allow", "disallow"))
})

test_that("gemini binds Google-Extended else *, never GoogleAgent-URLContext", {
  body <- paste0(
    "User-agent: GoogleAgent-URLContext\nDisallow: /own\n\n",
    "User-agent: Google-Extended\nDisallow: /ext\n\n",
    "User-agent: *\nDisallow: /star\n"
  )
  r <- robots_evaluate_text_v1(
    body,
    c("https://example.com/ext", "https://example.com/own",
      "https://example.com/star"),
    reader = "gemini"
  )$results
  expect_identical(r$url_decision, c("disallow", "allow", "allow"))
  expect_identical(r$group_token, rep("Google-Extended", 3L))

  # Without Google-Extended, Gemini falls back to *.
  star <- "User-agent: *\nDisallow: /star\n"
  r_s <- robots_evaluate_text_v1(
    star, "https://example.com/star", reader = "gemini"
  )$results
  expect_identical(r_s$url_decision, "disallow")
  expect_identical(r_s$group_token, "*")
})

test_that("both chatgpt and claude uppercase percent-escape hex digits", {
  body <- paste0(
    "User-agent: OAI-SearchBot\nDisallow: /a%2Fb\n\n",
    "User-agent: *\nDisallow: /a%2Fb\n"
  )
  url <- "https://example.com/a%2fb"
  for (rd in c("chatgpt", "claude")) {
    r <- robots_evaluate_text_v1(body, url, reader = rd)$results
    expect_identical(r$matcher_url, "https://example.com/a%2Fb", info = rd)
    expect_identical(r$url_decision, "disallow", info = rd)
  }
  # Plain google does NOT uppercase target escapes.
  g <- robots_evaluate_text_v1(body, url, "FooBot", reader = "google")$results
  expect_identical(g$matcher_url, url)
  expect_identical(g$url_decision, "allow")
})

test_that("engine readers match their underlying (ruleset, backend) pairs", {
  body <- "User-agent: *\nDisallow: /x\n"
  url <- "https://example.com/x"
  pairs <- list(
    google = c("FooBot", "google", "google"),
    bing = c("bingbot", "bing", "bing"),
    yandex = c("Yandex", "yandex", "yandex"),
    rfc9309 = c("FooBot", "rfc9309", "rfc9309")
  )
  for (rd in names(pairs)) {
    p <- pairs[[rd]]
    by_reader <- robots_evaluate_text_v1(body, url, p[[1L]], reader = rd)
    by_pair <- robots_evaluate_text_v1(body, url, p[[1L]], p[[2L]], p[[3L]])
    expect_identical(
      by_reader$results$url_decision, by_pair$results$url_decision, info = rd
    )
    expect_identical(
      by_reader$results$group_token, by_pair$results$group_token, info = rd
    )
  }
})

test_that("conflicting reader axes abort; custom token on agent reader notes", {
  r_custom <- robots_evaluate_text_v1(
    "User-agent: *\n", "https://example.com/", "FooBot", reader = "chatgpt"
  )$results
  expect_match(r_custom$group_note, "assumed for this token", fixed = TRUE)

  expect_error(
    robots_evaluate_text_v1(
      "User-agent: *\n", "https://example.com/", "FooBot",
      robots_policy_ruleset = "yandex", reader = "google"
    ),
    class = "robotstxtr_reader_conflict"
  )
})

test_that("a Yandex robot's note says what Yandex's list says of it (#147)", {
  tokens <- c("YandexImages", "YandexMarket", "YandexDirect", "yandexmetrika",
              "YandexAdditional", "YandexRenderResourcesBot", "FooBot")
  rows <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /\n",
    rep("https://a.test/x", length(tokens)), tokens, "yandex", "yandex"
  )$results
  starless <- grepl("does not take the `User-agent: *` rules into account",
                    rows$group_note, fixed = TRUE)
  expect_identical(starless, c(FALSE, FALSE, TRUE, TRUE, TRUE, TRUE, FALSE))
  expect_identical(
    startsWith(rows$group_note, "Yandex documents a `Yandex` group"),
    c(TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, NA)
  )
})
