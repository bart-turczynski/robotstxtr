# YandexBot as the yandex backend's robot name, with `Yandex` as its alias,
# selecting groups as Yandex's main indexing robot does (ROBO-hegmdbon).
#
# robotstxtyandex 0.3.0 (YDX-uawkbqtk) selects the groups whose `User-agent`
# value is the longest ASCII case-insensitive prefix of `YandexBot/3.0`, at
# least `Yandex` long, else `*`. The tester rows behind it are the corpus's
# `ydx-crawler-yandexbot-*` cases (observations of 2026-11-30 and
# 2026-12-04). `YandexAdditionalBot` keeps exact matching (owner decision,
# 2026-12-06).

hb_eval <- function(body, path, token = "YandexBot") {
  n <- max(length(path), length(token))
  robots_evaluate_text_v1(
    robots_txt = body,
    url = rep(paste0("https://example.test", path), length.out = n),
    robots_product_token = rep(token, length.out = n),
    robots_policy_ruleset = "yandex",
    matcher_backend = "yandex"
  )$results
}

hb_skip <- function() {
  skip_if_not(
    identical(engine_matcher_availability_v1()[["yandex"]], "available"),
    "yandex unavailable"
  )
}

test_that("a YandexBot group is read for YandexBot and its alias Yandex", {
  hb_skip()
  # The washingtonpost.com shape: a YandexBot group beside `*`.
  body <- paste0(
    "User-agent: *\nDisallow: /star/\n\n",
    "User-agent: YandexBot\nDisallow: /ybot/\n"
  )
  for (token in c("YandexBot", "Yandex", "yandexbot", "YANDEX")) {
    res <- hb_eval(body, c("/ybot/x", "/star/x", "/ok"), token)
    expect_identical(res$matcher_status, rep("evaluated", 3L), info = token)
    expect_identical(res$url_decision, c("disallow", "allow", "allow"),
                     info = token)
    expect_identical(res$matched_line, c(5L, NA, NA), info = token)
    expect_identical(res$group_selection, rep("prefix_else_wildcard", 3L),
                     info = token)
  }
})

test_that("the longest prefix wins over Yandex and *", {
  hb_skip()
  body <- paste0(
    "User-agent: YandexBot\nDisallow: /ybot/\n\n",
    "User-agent: Yandex\nDisallow: /yandex/\n\n",
    "User-agent: *\nDisallow: /star/\n"
  )
  res <- hb_eval(body, c("/ybot/x", "/yandex/x", "/star/x"))
  expect_identical(res$url_decision, c("disallow", "allow", "allow"))
})

test_that("prefixes of YandexBot/3.0 select; other values do not", {
  hb_skip()
  for (value in c("YandexB", "YandexBot/3", "YandexBot/", "YandexBot/3.0")) {
    body <- sprintf(
      "User-agent: %s\nDisallow: /named/\n\nUser-agent: *\nDisallow: /star/\n",
      value
    )
    res <- hb_eval(body, c("/named/x", "/star/x"))
    expect_identical(res$url_decision, c("disallow", "allow"), info = value)
  }
  for (value in c("YandexBot/4.0", "Yandex/1.0", "YandexBot*",
                  "YandexBot 3.0", "Yandexx")) {
    body <- sprintf(
      "User-agent: %s\nDisallow: /named/\n\nUser-agent: *\nDisallow: /star/\n",
      value
    )
    res <- hb_eval(body, c("/named/x", "/star/x"))
    expect_identical(res$url_decision, c("allow", "disallow"), info = value)
  }
})

test_that("a *-only file binds YandexBot", {
  hb_skip()
  res <- hb_eval("User-agent: *\nDisallow: /star/\n", c("/star/x", "/ok"))
  expect_identical(res$url_decision, c("disallow", "allow"))
  expect_identical(res$reason, c("rule_disallow", "default_allow"))
})

test_that("YandexAdditionalBot keeps exact matching", {
  hb_skip()
  # Neither a YandexBot group nor `*` binds it; only its own exact group.
  body <- paste0(
    "User-agent: YandexBot\nDisallow: /ybot/\n\n",
    "User-agent: *\nDisallow: /star/\n"
  )
  res <- hb_eval(body, c("/ybot/x", "/star/x"), "YandexAdditionalBot")
  expect_identical(res$url_decision, c("allow", "allow"))
  expect_identical(res$group_selection, rep("exact_only", 2L))
  res <- hb_eval(
    "User-agent: YandexAdditional\nDisallow: /a/\n", "/a/x",
    "YandexAdditionalBot"
  )
  expect_identical(res$url_decision, "allow")
})
