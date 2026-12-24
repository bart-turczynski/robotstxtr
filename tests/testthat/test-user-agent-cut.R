# User-agent truncation (user_agent_cut) and browser-UA validator rules.
# Google cuts a User-agent value at the first byte outside [a-zA-Z_-]; the
# validator flags cut tokens and browser UAs (Mozilla/5.0 ... Googlebot) with
# severity reflecting whether a crawler actually reads the intended group.

uac_rows <- function(body, code = NULL) {
  d <- robots_validate_text(body)$diagnostics
  if (is.null(code)) d else d[d$code == code, , drop = FALSE]
}

test_that("values cut at space or slash emit user_agent_cut with cut token", {
  d <- uac_rows("User-agent: Foo Bot\nDisallow: /x\n", "user_agent_cut")
  expect_identical(nrow(d), 1L)
  expect_identical(d$line, 1L)
  expect_identical(d$severity, "info")
  expect_match(d$message, "Foo", fixed = TRUE)

  # Two cut lines in one group produce one row each at its own line.
  d2 <- uac_rows(
    "User-agent: Bot/1.0\nUser-agent: Other/2.0\nDisallow: /x\n",
    "user_agent_cut"
  )
  expect_identical(d2$line, c(1L, 2L))
  expect_match(d2$message[[1L]], "Bot", fixed = TRUE)
  expect_match(d2$message[[2L]], "Other", fixed = TRUE)

  # Plain valid tokens and * draw no user_agent_cut.
  expect_identical(
    nrow(uac_rows("User-agent: *\nUser-agent: Foo_Bot-1\nDisallow: /\n",
                  "user_agent_cut")),
    1L
  )
  expect_identical(
    nrow(uac_rows("User-agent: *\nUser-agent: Foo_Bot\nDisallow: /\n",
                  "user_agent_cut")),
    0L
  )
})

test_that("cut line still forms its group for the Google matcher", {
  body <- "User-agent: FooBot/2.0\nDisallow: /priv\n\nUser-agent: *\nAllow: /\n"
  r <- robots_evaluate_text_v1(
    body, "https://example.com/priv", "FooBot", "google", "google"
  )$results
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$group_token, "FooBot")
})

test_that("non-UTF-8 byte cuts cleanly without error; NUL leaves nul_byte", {
  bad_utf8 <- c(charToRaw("User-agent: Foo"), as.raw(0xff),
                charToRaw("Bot\nDisallow: /x\n"))
  d <- uac_rows(bad_utf8, "user_agent_cut")
  expect_identical(nrow(d), 1L)
  expect_match(d$message, "Foo", fixed = TRUE)

  nul_ua <- c(charToRaw("User-agent: Foo"), as.raw(0x00),
              charToRaw("Bot\nDisallow: /x\n"))
  codes <- robots_validate_text(nul_ua)$diagnostics$code
  expect_true("nul_byte" %in% codes)
  expect_false("user_agent_cut" %in% codes)
})

test_that("Mozilla browser UA naming Googlebot is a warning unless covered", {
  moz <- paste0(
    "User-agent: Mozilla/5.0 (compatible; Googlebot/2.1; ",
    "+http://www.google.com/bot.html)\nDisallow: /priv\n"
  )
  d <- uac_rows(moz, "user_agent_cut")
  expect_identical(nrow(d), 1L)
  expect_identical(d$severity, "warning")
  expect_match(d$message, "Googlebot", fixed = TRUE)

  # Adding User-agent: Googlebot in the same group downgrades to info.
  covered <- paste0("User-agent: Googlebot\n", moz)
  d_cov <- uac_rows(covered, "user_agent_cut")
  expect_identical(nrow(d_cov), 1L)
  expect_identical(d_cov$severity, "info")

  # A Mozilla value naming no crawler is info, not warning.
  plain_moz <- "User-agent: Mozilla/5.0 (X11; Linux x86_64)\nDisallow: /x\n"
  d_plain <- uac_rows(plain_moz, "user_agent_cut")
  expect_identical(nrow(d_plain), 1L)
  expect_identical(d_plain$severity, "info")
})

test_that("browser UA naming bingbot or Yandex mentions that engine", {
  bing_moz <- paste0(
    "User-agent: Mozilla/5.0 (compatible; bingbot/2.0)\nDisallow: /x\n"
  )
  d_b <- uac_rows(bing_moz, "user_agent_cut")
  expect_identical(nrow(d_b), 1L)
  expect_match(d_b$message, "Bing", fixed = TRUE)

  ydx_moz <- paste0(
    "User-agent: Mozilla/5.0 (compatible; YandexBot/3.0)\nDisallow: /x\n"
  )
  d_y <- uac_rows(ydx_moz, "user_agent_cut")
  expect_identical(nrow(d_y), 1L)
  expect_match(d_y$message, "Yandex", fixed = TRUE)

  # YandexAdditionalBot takes listed names, no prefix, and this is none.
  d_a <- uac_rows(sub("YandexBot/3.0", "YandexAdditionalBot/1.0", ydx_moz,
                      fixed = TRUE), "user_agent_cut")
  expect_match(d_a$message, paste(
    "only when its value is one of the names it lists, such as",
    "`YandexAdditionalBot/1.0`, which this value is not"
  ), fixed = TRUE)
  d_l <- uac_rows("User-agent: Yandex\u0410dditionalBot\nDisallow: /x\n",
                  "user_agent_cut")
  expect_match(d_l$message, paste(
    "takes a group only when its value, as written, is a name it lists"
  ), fixed = TRUE)
})

test_that("user_agent_cut is only for a line Google reads", {
  # Google reads a line that ends within the first 512,000 bytes.
  window <- 512000L
  drawn <- function(value, end, ending) {
    head <- "User-agent: examplebot\nDisallow: /a\n"
    line <- paste0("User-agent: ", value)
    fill <- end - nchar(head) - nchar(line) - 2L
    body <- paste0(head, "#", strrep("p", fill), "\n", line, ending,
                   "Disallow: /c\n")
    uac_rows(charToRaw(body), "user_agent_cut")$line
  }
  # One value each: a plain cut, ClaudeBot's own sentence, a value read as no
  # crawler, and a browser header.
  for (value in c("Bar/1.0", "ClaudeBot/1.0", "*bot",
                  "Mozilla/5.0 (compatible; bingbot/2.0)")) {
    for (ending in c("\n", "\r\n", "\r")) {
      label <- paste(encodeString(ending), value)
      expect_identical(drawn(value, window, ending), 4L, label = label)
      expect_identical(drawn(value, window + 1L, ending), integer(),
                       label = label)
    }
  }
  expect_identical(drawn("Bar/1.0", window + 100L, "\n"), integer())
})
