# Two rows say what a crawler obeys: wildcard_disallows_not_inherited and
# rule_slash_split. The package's Yandex matcher gives Yandex's crawlers the
# groups of more names than their token, or of one name before another, so
# where a file names one of them by two names in separate groups, neither row
# may say what robots_evaluate_text_v1() contradicts for that crawler.

yandex_names_answer <- function(txt, path, token) {
  found <- robots_evaluate_text_v1(txt, paste0("https://example.com", path),
                                   token, "yandex", "yandex")$results
  paste(found$url_decision, found$matched_line)
}

yandex_names_rows <- function(txt, code) {
  d <- robots_validate_text(txt)$diagnostics
  d[d$code %in% code, , drop = FALSE]
}

yandex_names_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

# Each crawler with the two names its matcher selects it by.
yandex_names_pairs <- list(
  c("YandexAdditionalBot", "YandexAdditionalBot", "YandexAdditional"),
  c("YandexBot", "YandexBot", "Yandex"),
  c("YandexAdditionalBot", "YandexAdditionalBot", "YandexAdditionalBot/1.0"),
  c("YandexBot", "YandexBot", "YandexBot/3.0")
)

inheritance_codes <- c("wildcard_disallows_not_inherited",
                       "wildcard_rules_not_inherited",
                       "allow_reopens_wildcard_disallow")

test_that("no row says a `*` Disallow is lost where Yandex's matcher blocks", {
  for (pair in yandex_names_pairs) {
    for (names in list(pair[2:3], pair[3:2])) {
      txt <- yandex_names_body(
        "User-agent: *", "Disallow: /a", "",
        paste("User-agent:", names[[1L]]), "Disallow: /b", "",
        paste("User-agent:", names[[2L]]), "Disallow: /a"
      )
      rows <- yandex_names_rows(txt, "wildcard_disallows_not_inherited")
      answer <- yandex_names_answer(txt, "/a", pair[[1L]])
      if (nrow(rows) > 0L) {
        # The row says that `/a` does not apply to the crawler.
        expect_identical(rows$line, 4L, label = txt)
        expect_identical(answer, "allow NA", label = txt)
      }
    }
  }
  # YandexBot obeys its own name before `Yandex`, so there the row stands.
  txt <- yandex_names_body("User-agent: *", "Disallow: /a", "",
                           "User-agent: YandexBot", "Disallow: /b", "",
                           "User-agent: Yandex", "Disallow: /a")
  rows <- yandex_names_rows(txt, "wildcard_disallows_not_inherited")
  expect_match(rows$message, "YandexBot obeys only this group", fixed = TRUE)
  expect_identical(yandex_names_answer(txt, "/a", "YandexBot"), "allow NA")
  # The other way round `Yandex` is the name its matcher passes over.
  txt <- yandex_names_body("User-agent: *", "Disallow: /a", "",
                           "User-agent: Yandex", "Disallow: /b", "",
                           "User-agent: YandexBot", "Disallow: /a")
  expect_identical(nrow(yandex_names_rows(txt, inheritance_codes)), 0L)
  expect_identical(yandex_names_answer(txt, "/a", "Yandex"), "disallow 8")
})

test_that("a crawler beside Yandex's in the group keeps its row", {
  txt <- yandex_names_body("User-agent: *", "Disallow: /a", "",
                           "User-agent: YandexAdditionalBot",
                           "User-agent: examplebot", "Disallow: /b", "",
                           "User-agent: YandexAdditional", "Disallow: /a")
  rows <- yandex_names_rows(txt, "wildcard_disallows_not_inherited")
  expect_identical(nrow(rows), 1L)
  expect_match(rows$message, "examplebot obeys only this group", fixed = TRUE)
  expect_no_match(rows$message, "Yandex", fixed = TRUE)
})

test_that("rule_slash_split says nothing Yandex's matcher contradicts", {
  # The rule for `/x/`, and those of the second group.
  rules <- list(c("Disallow: /x/", "Disallow: /x"),
                c("Disallow: /x/", "Disallow: /y"),
                c("Allow: /x/", "Disallow: /x"))
  for (pair in yandex_names_pairs) {
    for (names in list(pair[2:3], pair[3:2])) {
      for (rule in rules) {
        txt <- yandex_names_body(
          paste("User-agent:", names[[1L]]), rule[[1L]], "",
          paste("User-agent:", names[[2L]]), rule[[2L]]
        )
        rows <- yandex_names_rows(txt, "rule_slash_split")
        slash <- yandex_names_answer(txt, "/x/", pair[[1L]])
        bare <- yandex_names_answer(txt, "/x", pair[[1L]])
        if (nrow(rows) == 0L) {
          next
        }
        if (startsWith(rule[[1L]], "Allow")) {
          expect_match(rows$message, "stays disallowed by line 5",
                       fixed = TRUE, label = txt)
          expect_identical(c(slash, bare), c("allow 2", "disallow 5"),
                           label = txt)
        } else {
          expect_match(rows$message, "blocks the URL '/x/', but '/x' stays",
                       fixed = TRUE, label = txt)
          expect_identical(slash, "disallow 2", label = txt)
          expect_match(bare, "^allow ", label = txt)
        }
      }
    }
  }
  gone <- yandex_names_body("User-agent: YandexAdditionalBot",
                            "Disallow: /x/", "",
                            "User-agent: YandexAdditional", "Disallow: /x")
  expect_identical(nrow(yandex_names_rows(gone, "rule_slash_split")), 0L)
  # One the matcher agrees with stays: it reads both groups here.
  kept <- yandex_names_body("User-agent: YandexAdditionalBot",
                            "Disallow: /x/", "",
                            "User-agent: YandexAdditional", "Disallow: /y")
  expect_identical(yandex_names_rows(kept, "rule_slash_split")$line, 1L)
  expect_identical(yandex_names_answer(kept, "/x/", "YandexAdditionalBot"),
                   "disallow 2")
})

test_that("each slash rule of such a group is asked about by itself", {
  txt <- yandex_names_body("User-agent: YandexAdditionalBot",
                           "Disallow: /x/", "Disallow: /y/", "Disallow: /z/",
                           "", "User-agent: YandexAdditional", "Disallow: /y")
  message <- yandex_names_rows(txt, "rule_slash_split")$message
  expect_match(message, "'/x/'", fixed = TRUE)
  expect_match(message, "'/z/'", fixed = TRUE)
  expect_no_match(message, "'/y/'", fixed = TRUE)
  expect_identical(yandex_names_answer(txt, "/z/", "YandexAdditionalBot"),
                   "disallow 4")
  expect_identical(yandex_names_answer(txt, "/y", "YandexAdditionalBot"),
                   "disallow 7")
})

test_that("a blank line between the two names splits them for Yandex only", {
  # Google's matcher reads one group here; Yandex's gives both crawlers the
  # first name's, which holds no rule.
  txt <- yandex_names_body("User-agent: YandexBot", "", "User-agent: Yandex",
                           "Disallow: /x/")
  expect_identical(yandex_names_answer(txt, "/x/", "YandexBot"), "allow NA")
  expect_identical(nrow(yandex_names_rows(txt, "rule_slash_split")), 0L)
  # So does a blank line after one name, whatever the name below it.
  txt <- yandex_names_body("User-agent: YandexBot", "", "User-agent: Other",
                           "Disallow: /x/", "User-agent: Yandex",
                           "Disallow: /y")
  expect_identical(yandex_names_answer(txt, "/x/", "YandexBot"), "allow NA")
  expect_identical(nrow(yandex_names_rows(txt, "rule_slash_split")), 0L)
  # With no blank line the two are one group for it too.
  txt <- yandex_names_body("User-agent: YandexBot", "User-agent: Yandex",
                           "Disallow: /x/")
  expect_identical(yandex_names_answer(txt, "/x/", "YandexBot"), "disallow 3")
  expect_identical(nrow(yandex_names_rows(txt, "rule_slash_split")), 1L)
})

test_that("the other two inheritance rows go where the first does", {
  # Beside a group for YandexBot, its matcher does not give `Yandex` its own.
  files <- list(
    allow_reopens_wildcard_disallow = c("Disallow: /", "Allow: /a"),
    wildcard_rules_not_inherited = c("Disallow: /b", "Disallow: /a")
  )
  star <- list("Disallow: /a/b", c("Disallow: /a", "Allow: /c"))
  for (k in seq_along(files)) {
    body <- function(second) {
      yandex_names_body("User-agent: *", star[[k]], "", "User-agent: Yandex",
                        files[[k]], "", paste("User-agent:", second),
                        "Disallow: /")
    }
    # The line that names Yandex.
    at <- length(star[[k]]) + 3L
    code <- names(files)[[k]]
    expect_true(at %in% yandex_names_rows(body("examplebot"), code)$line,
                label = code)
    expect_false(at %in% yandex_names_rows(body("YandexBot"), code)$line,
                 label = code)
    expect_match(yandex_names_answer(body("YandexBot"), "/a/b", "Yandex"),
                 "^disallow ")
  }
})

test_that("a file with one name for each crawler keeps its rows", {
  for (name in c("YandexBot", "Yandex", "YandexAdditionalBot",
                 "YandexAdditional", "YandexBot/3.0")) {
    txt <- yandex_names_body(
      "User-agent: *", "Disallow: /a", "", paste("User-agent:", name),
      "Disallow: /x/", "", paste("User-agent:", name), "Disallow: /c"
    )
    d <- robots_validate_text(txt)$diagnostics
    expect_true("wildcard_disallows_not_inherited" %in% d$code, label = name)
    expect_true("rule_slash_split" %in% d$code, label = name)
  }
})
