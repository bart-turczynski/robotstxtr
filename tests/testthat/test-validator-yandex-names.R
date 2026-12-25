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

# The checks that read a path as Google's matcher does (#104). Each file names
# one crawler of Yandex's by two names in separate groups.

# The URLs a row's text says are blocked and allowed, and by which line (NA
# where it names none).
yandex_names_claims <- function(message) {
  both <- regmatches(message, gregexpr(
    "line [0-9]+ blocks '[^']*' but not '[^']*'", message
  ))[[1L]]
  one <- regmatches(message, gregexpr(
    "on line [0-9]+ \\('[^']*'\\) (blocks|allows) '[^']*'", message
  ))[[1L]]
  control <- regmatches(message, regexpr("on line [0-9]+ blocks '[^']*'\\.",
                                         message))
  line <- function(x) as.integer(sub("^.*?line ([0-9]+).*$", "\\1", x,
                                     perl = TRUE))
  last <- function(x) sub("^.*'([^']*)'[.]?$", "\\1", x)
  rbind(
    data.frame(path = sub("^.*blocks '([^']*)'.*$", "\\1", both),
               url_decision = rep("disallow", length(both)),
               line = line(both)),
    data.frame(path = last(both),
               url_decision = rep("allow", length(both)),
               line = rep(NA_integer_, length(both))),
    data.frame(path = last(one),
               url_decision = ifelse(grepl("allows", one, fixed = TRUE),
                                     "allow", "disallow"),
               line = line(one)),
    data.frame(path = last(control),
               url_decision = rep("disallow", length(control)),
               line = line(control))
  )
}

yandex_names_path_codes <- c(
  "rule_end_anchor_query", "rule_query_parameter_valueless",
  "rule_render_resource_blocked", "allow_reopens_through_query"
)

test_that("no path row says what Yandex's matcher contradicts", {
  first <- list("Disallow: /x$", "Disallow: /x?s=", "Disallow: /a/*.css",
                c("Disallow: /c", "Allow: /*/x/"))
  second <- list("Disallow: /y", "Allow: /", "Disallow: /",
                 c("Allow: /x", "Allow: /a", "Allow: /c"))
  seen <- character()
  for (pair in yandex_names_pairs) {
    for (names in list(pair[2:3], pair[3:2])) {
      for (one in first) {
        for (two in second) {
          txt <- yandex_names_body(paste("User-agent:", names[[1L]]), one, "",
                                   paste("User-agent:", names[[2L]]), two)
          rows <- yandex_names_rows(txt, yandex_names_path_codes)
          # The second group's own rows are about its rules.
          rows <- rows[rows$line == 1L, ]
          claims <- do.call(rbind, lapply(rows$message, yandex_names_claims))
          seen <- c(seen, rows$code)
          for (i in seq_len(NROW(claims))) {
            answer <- yandex_names_answer(txt, claims$path[[i]], pair[[1L]])
            expect_match(answer, paste0("^", claims$url_decision[[i]], " ",
                                        if (!is.na(claims$line[[i]])) {
                                          paste0(claims$line[[i]], "$")
                                        }), label = txt)
          }
        }
      }
    }
  }
  # Each kind of row stays somewhere: the loop above read all four.
  expect_setequal(seen, yandex_names_path_codes)
})

test_that("a path row goes where Yandex's matcher reads another group", {
  rules <- list(
    rule_end_anchor_query = "Disallow: /x$",
    rule_query_parameter_valueless = "Disallow: /x?s=",
    rule_render_resource_blocked = "Disallow: /a/*.css",
    allow_reopens_through_query = c("Disallow: /c", "Allow: /*/x/"),
    rule_prefix_sibling = c("Disallow: /feed", "Disallow: /feeds")
  )
  for (code in names(rules)) {
    body <- function(second) {
      yandex_names_body("User-agent: YandexBot", rules[[code]], "",
                        paste("User-agent:", second), "Disallow: /y")
    }
    expect_identical(nrow(yandex_names_rows(body("examplebot"), code)), 1L,
                     label = code)
    # `Yandex` is a name YandexBot's matcher passes over: the row holds.
    expect_identical(nrow(yandex_names_rows(body("Yandex"), code)), 1L,
                     label = code)
    expect_identical(nrow(yandex_names_rows(body("YandexBot/3.0"), code)), 0L,
                     label = code)
  }
})

test_that("a row's line to add holds for Yandex's matcher too", {
  # It gives the crawler both groups, so the Allow keeps the query open.
  body <- function(second) {
    yandex_names_body("User-agent: YandexAdditionalBot", "Disallow: /x$", "",
                      "User-agent: YandexAdditional", second)
  }
  kept <- body("Disallow: /y")
  row <- yandex_names_rows(kept, "rule_end_anchor_query")
  expect_match(row$message, "add 'Disallow: /x?' to the group", fixed = TRUE)
  fixed <- sub("/x$\n", "/x$\nDisallow: /x?\n", kept, fixed = TRUE)
  expect_identical(yandex_names_answer(fixed, "/x?x=1", "YandexAdditionalBot"),
                   "disallow 3")
  open <- body("Allow: /x?x")
  expect_identical(nrow(yandex_names_rows(open, "rule_end_anchor_query")), 0L)
  fixed <- sub("/x$\n", "/x$\nDisallow: /x?\n", open, fixed = TRUE)
  expect_identical(yandex_names_answer(fixed, "/x?x=1", "YandexAdditionalBot"),
                   "allow 6")
})

test_that("a file whose names share their rules keeps its path rows", {
  txt <- yandex_names_body(
    "User-agent: YandexBot", "User-agent: YandexBot/3.0", "Disallow: /x$",
    "Disallow: /a/*.css", "Disallow: /feed", "Disallow: /feeds"
  )
  codes <- robots_validate_text(txt)$diagnostics$code
  expect_in(c("rule_end_anchor_query", "rule_render_resource_blocked",
              "rule_prefix_sibling"), codes)
})

# allow_reopens_wildcard_disallow and each crawler's own matcher (#105) -------

# The path and the Allow line a row says each crawler gets.
reopened_paths <- function(message) {
  found <- regmatches(message, gregexpr(
    "\\S+ \\(allowed by Allow: \\S+ on line [0-9]+", message
  ))[[1L]]
  data.frame(path = sub(" .*$", "", found),
             line = as.integer(sub("^.* ", "", found)))
}

test_that("a reopened path is allowed for each crawler the row names", {
  readers <- c(YandexBot = "yandex", Yandex = "yandex",
               YandexImages = "yandex", YandexAdditionalBot = "yandex",
               bingbot = "bing", adidxbot = "bing", Googlebot = "google")
  star <- c("Disallow: /ab/c", "Disallow: /q", "Disallow: /*z")
  files <- list(c("Disallow: /ab", "Allow: /a*"),
                c("Disallow: /ab/c", "Allow: /ab/c$"),
                c("Disallow: /q", "Allow: /q/z"),
                c("Disallow: /ab", "Disallow: /q", "Allow: /a*", "Allow: /q/z"),
                c("Disallow: /*z", "Allow: /a**z"))
  shown <- character()
  for (rules in files) {
    txt <- yandex_names_body("User-agent: *", star, "",
                             paste("User-agent:", names(readers)), rules)
    rows <- yandex_names_rows(txt, "allow_reopens_wildcard_disallow")
    for (message in rows$message) {
      named <- names(readers)[vapply(names(readers), function(name) {
        grepl(paste0("\\b", name, "\\b"), sub(" obey.*$", "", message))
      }, NA)]
      shown <- c(shown, named)
      paths <- reopened_paths(message)
      expect_gt(nrow(paths), 0L)
      for (name in named) {
        found <- robots_evaluate_text_v1(
          txt, paste0("https://example.com", paths$path), name,
          readers[[name]], readers[[name]]
        )$results
        expect_identical(found$url_decision, rep("allow", nrow(paths)),
                         label = paste(name, txt))
        expect_identical(found$matched_line, paths$line,
                         label = paste(name, txt))
      }
    }
  }
  expect_setequal(shown, names(readers))
})

test_that("a path Yandex's matcher blocks is listed as not inherited", {
  txt <- yandex_names_body("User-agent: *", "Disallow: /ab/c", "",
                           "User-agent: YandexBot", "User-agent: examplebot",
                           "User-agent: bingbot", "Disallow: /ab",
                           "Allow: /a*")
  expect_identical(yandex_names_answer(txt, "/ab/c", "YandexBot"),
                   "disallow 7")
  rows <- yandex_names_rows(txt, inheritance_codes)
  expect_identical(rows$code, c("allow_reopens_wildcard_disallow",
                                "wildcard_rules_not_inherited"))
  expect_match(rows$message[[1L]], "^examplebot and bingbot obey only")
  expect_match(rows$message[[2L]], "^YandexBot obeys only this group")
  expect_match(rows$message[[2L]], "Disallow: /ab/c (line 2)", fixed = TRUE)
})

test_that("a changed file is the file with its line added or left out", {
  lines <- lapply(c("a", "", "bc"), charToRaw)
  changed <- function(...) {
    claims <- yandex_claims("/", TRUE, ...)
    vapply(yandex_changed_bodies(lines, claims), rawToChar, "")
  }
  expect_identical(changed(added = "X", after = 0L), "X\na\n\nbc\n")
  expect_identical(changed(added = "X", after = 2L), "a\n\nX\nbc\n")
  expect_identical(changed(added = "X", after = 3L), "a\n\nbc\nX\n")
  # The claim's own line stays.
  expect_identical(changed(line = 3L, without = list(c(1L, 3L))),
                   "Disallow: /%00\n\nbc\n")
})

test_that("a row's other lines do what it says on Yandex's matcher too", {
  codes <- c("rule_render_resource_blocked", "rule_prefix_sibling")
  rows <- function(...) {
    yandex_names_rows(yandex_names_body(
      "User-agent: YandexBot", "User-agent: Yandex", ...
    ), codes)$code
  }
  expect_identical(rows("Disallow: /a/*.css", "Disallow: /*.css"), codes[[1L]])
  # Yandex matches a rule's bytes as written, so the second blocks no URL.
  expect_identical(rows("Disallow: /%C3%A9/*.css", "Disallow: /\u00e9/*.css"),
                   character())
  expect_identical(rows("Disallow: /feed", "Disallow: /feeds"), codes[[2L]])
  # Google trims the byte after `/feed`, Yandex reads it as part of the rule.
  expect_identical(rows("Disallow: /feed\v", "Disallow: /feeds"), character())
})

test_that("a row holds for a third crawler of Yandex's in its group", {
  body <- function(gap) {
    yandex_names_body("User-agent: YandexAdditionalBot", gap,
                      "User-agent: YandexBot", "User-agent: Yandex",
                      "Disallow: /x$")
  }
  expect_identical(yandex_names_answer(body(""), "/x", "YandexAdditionalBot"),
                   "allow NA")
  code <- "rule_end_anchor_query"
  expect_identical(nrow(yandex_names_rows(body(""), code)), 0L)
  expect_identical(nrow(yandex_names_rows(body(NULL), code)), 1L)
})

test_that("the cost of asking a matcher counts every line it reads", {
  few <- yandex_names_body("User-agent: Yandex", "Disallow: /a")
  named <- yandex_names_body(paste0("User-agent: Yandex", letters),
                             "Disallow: /a")
  blank <- yandex_names_body("User-agent: Yandex", "Disallow: /a",
                             character(500), paste("#", strrep("x", 1e4)))
  long <- yandex_names_body("User-agent: Yandex",
                            paste0("Disallow: /a", strrep("*", 1988)))
  asked <- lapply(c(few, named, blank, long), function(txt) {
    doc <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)
    # A path no rule blocks: TRUE only where it is not asked.
    past <- crawler_reader_blocks(doc, rep("yandexbot", 30L), rep("/b", 30L),
                                  most = 81)
    list(past = sum(past),
         cost = yandex_claim_costs(doc, yandex_claims(
           c("/b", "/b"), TRUE, added = c("", "Allow: /b")
         )))
  })
  expect_identical(vapply(asked, `[[`, 1L, "past"), c(0L, 28L, 0L, 30L))
  expect_equal(vapply(asked, function(x) x$cost[[1L]], 1),
               c(2.6, 27.6, 2.6, 102))
  expect_gt(asked[[2L]]$cost[[2L]], 5 * 27)
  expect_gt(asked[[3L]]$cost[[2L]], 1000)
})
