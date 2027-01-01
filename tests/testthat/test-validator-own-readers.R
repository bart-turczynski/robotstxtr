# Two rows say what a crawler obeys: wildcard_disallows_not_inherited and
# rule_slash_split. The package's Yandex matcher gives Yandex's crawlers the
# groups of more names than their token, or of one name before another, so
# where a file names one of them by two names in separate groups, neither row
# may say what robots_evaluate_text_v1() contradicts for that crawler.

skip_on_cran()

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

own_document <- function(txt, budget = NULL) {
  validation_document(charToRaw(txt), charToRaw(txt), FALSE, budget)
}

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
  expect_match(yandex_names_rows(txt, "rule_slash_split")$message,
               "This holds for 'Other', but not for 'YandexBot'", fixed = TRUE)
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

test_that("a row's other lines do what it says on Yandex's matcher too", {
  codes <- c("rule_render_resource_blocked", "rule_prefix_sibling")
  rows <- function(...) {
    yandex_names_rows(yandex_names_body(
      "User-agent: YandexBot", "User-agent: Yandex", ...
    ), codes)
  }
  found <- rows("Disallow: /a/*.css", "Disallow: /*.css")
  expect_identical(found$code, codes[[1L]])
  expect_match(found$message, "The Disallow on line 4 does the same.",
               fixed = TRUE)
  # Yandex matches a rule's bytes as written, so the second blocks no URL: the
  # row does not name it.
  found <- rows("Disallow: /%C3%A9/*.css", "Disallow: /\u00e9/*.css")
  expect_identical(found$code, codes[[1L]])
  expect_no_match(found$message, "do(es)? the same|another result")
  expect_identical(rows("Disallow: /feed", "Disallow: /feeds")$code,
                   codes[[2L]])
  # Google trims the byte after `/feed`, Yandex reads it as part of the rule.
  expect_identical(nrow(rows("Disallow: /feed\v", "Disallow: /feeds")), 0L)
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
  expect_match(yandex_names_rows(body(""), code)$message, fixed = TRUE, paste(
    "This holds for 'YandexBot' and 'Yandex', but not for",
    "'YandexAdditionalBot'"
  ))
  expect_match(yandex_names_rows(body(NULL), code)$message, fixed = TRUE,
               "every crawler the group names: 'YandexAdditionalBot', 'Yandex")
})

test_that("the cost of asking a matcher counts every line it reads", {
  star <- c("User-agent: *", "Disallow: /b")
  few <- yandex_names_body(star, "User-agent: Yandexa", "Allow: /b")
  named <- yandex_names_body(star, paste0("User-agent: Yandex", letters),
                             "Allow: /b")
  blank <- yandex_names_body(star, "User-agent: Yandexa", "Allow: /b",
                             character(500), paste("#", strrep("x", 1e4)))
  long <- yandex_names_body(star, "User-agent: Yandexa",
                            paste0("Allow: /b", strrep("*", 1991)))
  asked <- lapply(c(few, named, blank, long), function(txt) {
    doc <- own_document(txt)
    # Paths the crawler's Allow reopens: no row only where one is not asked.
    found <- reader_reopens(
      doc, doc$own, "yandex", rep("yandexa", 30L),
      as.list(paste0("/b", 10:39)), rep(2L, 30L), most = 900
    )
    expect_equal(attr(found, "asked"), nrow(found))
    list(past = 30L - nrow(found), cost = matcher_url_cost(doc, "/b"))
  })
  # The crawler's own question holds its rules alone; the one about `*` costs
  # the file's User-agent lines too.
  expect_identical(vapply(asked, `[[`, 1L, "past"), c(0L, 5L, 0L, 30L))
  expect_equal(vapply(asked, `[[`, 1, "cost"),
               c(10, 35, 10, 1012 + 1990 * 2 / 25))
})

test_that("a question costs what the rules it is put with do", {
  rules <- data.frame(line = 1:4)
  rules$value <- lapply(c("/a", "/a*b**c", "", strrep("*x", 50)), charToRaw)
  # A line, a line for two bytes, eight for a run of `*`, and, for a rule with
  # one, its bytes times the path's, by 25.
  each <- c(2, 1 + 3.5 + 16 + 7 * 10 / 25, 1, 1 + 50 + 400 + 100 * 10 / 25)
  expect_equal(own_rule_costs(rules, c(1L, 2L, 3L, 4L, 1L), c(1:4, 4L),
                              rep(10, 5)),
               c(each[1:3], each[[4L]] + each[[1L]], 0))
  expect_identical(own_rule_costs(rules, integer(), integer(), c(1, 1)),
                   c(0, 0))
})

test_that("each rule pays for its own wildcards, whatever rule is beside it", {
  # The two `*` are neighbors only once the values are joined (#255).
  rules <- data.frame(line = 1:3)
  rules$value <- lapply(c("/a*", "*z", ""), charToRaw)
  alone <- own_rule_costs(rules, 2L, 1L, 3)
  expect_equal(alone, 1 + 2 / 2 + 8 + 2 * 3 / 25)
  expect_equal(own_rule_costs(rules, 1:2, 1:2, c(3, 3)),
               c(own_rule_costs(rules, 1L, 1L, 3), alone))
  # An empty value between them has no byte of its own.
  expect_equal(own_rule_costs(rules, c(1L, 3L, 2L), 1:3, c(3, 3, 3))[[3]],
               alone)
})

# One name for each crawler (#107) --------------------------------------------

test_that("a path the crawler's own matcher reopens is found past others", {
  code <- "allow_reopens_wildcard_disallow"
  # Yandex counts no `*`, so it blocks the shortest path Google reopens.
  txt <- yandex_names_body("User-agent: *", "Disallow: /ab", "",
                           "User-agent: YandexBot", "User-agent: examplebot",
                           "Disallow: /ab", "Allow: /a**", "Allow: /ab/open/")
  expect_match(yandex_names_answer(txt, "/ab", "YandexBot"), "^disallow ")
  expect_identical(yandex_names_answer(txt, "/ab/open/", "YandexBot"),
                   "allow 8")
  rows <- yandex_names_rows(txt, code)
  expect_match(rows$message[[1L]], "^YandexBot obeys only this group.*?: /ab/o",
               perl = TRUE)
  expect_identical(reopened_paths(rows$message[[1L]]),
                   data.frame(path = "/ab/open/", line = 8L))
  expect_match(rows$message[[2L]], "^examplebot obeys only this group")
  expect_identical(reopened_paths(rows$message[[2L]]),
                   data.frame(path = "/ab", line = 7L))
  # With no other path there is no row for it.
  gone <- sub("Allow: /ab/open/\n", "", txt, fixed = TRUE)
  expect_match(yandex_names_rows(gone, code)$message, "^examplebot obeys")
})

test_that("a reopened path names the Allow the crawler's own matcher uses", {
  txt <- yandex_names_body("User-agent: *", "Disallow: /ab/c", "",
                           "User-agent: YandexBot", "Disallow: /ab",
                           "Allow: /a*****", "Allow: /ab/c")
  expect_identical(yandex_names_answer(txt, "/ab/c", "YandexBot"), "allow 7")
  message <- yandex_names_rows(txt, "allow_reopens_wildcard_disallow")$message
  expect_match(message, "/ab/c (allowed by Allow: /ab/c on line 7;",
               fixed = TRUE)
})

test_that("a path that is not blocked for `*` there is not reopened", {
  code <- "allow_reopens_wildcard_disallow"
  body <- function(gap) {
    yandex_names_body("User-agent: *", gap, "User-agent: other",
                      "Disallow: /ab", "",
                      "User-agent: YandexBot", "User-agent: examplebot",
                      "Disallow: /q", "Disallow: /a", "Allow: /ab")
  }
  expect_match(yandex_names_rows(body(NULL), code)$message,
               "^YandexBot and examplebot obey")
  # Yandex's matcher ends the `*` group at the blank line, before its rule.
  expect_identical(yandex_names_answer(body(""), "/ab", "nobodysbot"),
                   "allow NA")
  expect_match(yandex_names_rows(body(""), code)$message, "^examplebot obeys")
})

test_that("the reopened path is the one YandexAdditionalBot gets", {
  # Yandex's matcher gives it both names' groups, and `YandexAdditional`, asked
  # as any other name is, the first one's only.
  txt <- yandex_names_body("User-agent: *", "Disallow: /ab",
                           "User-agent: YandexAdditional", "Disallow: /ab",
                           "Allow: /a**", "Allow: /a*x",
                           "User-agent: YandexAdditional/1.0", "Disallow: /abx")
  code <- "allow_reopens_wildcard_disallow"
  expect_identical(yandex_names_answer(txt, "/abx", "YandexAdditionalBot"),
                   "disallow 8")
  expect_identical(yandex_names_answer(txt, "/abx", "YandexAdditional"),
                   "allow 6")
  expect_identical(yandex_names_answer(txt, "/ab/x", "YandexAdditionalBot"),
                   "allow 6")
  expect_identical(reopened_paths(yandex_names_rows(txt, code)$message),
                   data.frame(path = "/ab/x", line = 6L))
  # With no other path there is no row for it.
  shut <- sub("Disallow: /abx", "Disallow: /ab*x", txt, fixed = TRUE)
  expect_identical(nrow(yandex_names_rows(shut, code)), 0L)
})

test_that("the `*` rule a row names is one the crawler's matcher blocks by", {
  code <- "allow_reopens_wildcard_disallow"
  body <- function(...) {
    yandex_names_body("User-agent: *", ..., "", "User-agent: YandexBot",
                      "User-agent: examplebot", "Disallow: /a", "Allow: /abc")
  }
  # Google reads the misspelled line 2; Yandex blocks the path by line 3.
  txt <- body("Disalow: /ab", "Disallow: /a")
  expect_identical(yandex_names_answer(txt, "/abc", "nobodysbot"),
                   "disallow 3")
  rows <- yandex_names_rows(txt, code)
  expect_match(rows$message[[1L]], "^YandexBot obeys")
  expect_no_match(rows$message[[1L]], "on line 2", fixed = TRUE)
  expect_match(rows$message[[2L]], "^examplebot obeys")
  expect_match(rows$message[[2L]], "Disallow: /ab on line 2", fixed = TRUE)
  # A `*` Allow outweighs line 2 there, and Google counts its `*`.
  txt <- body("Disallow: /a**", "Allow: /ab", "Disallow: /abc")
  expect_identical(yandex_names_answer(txt, "/abc", "nobodysbot"),
                   "disallow 4")
  rows <- yandex_names_rows(txt, code)
  expect_match(rows$message[[1L]], "^YandexBot obeys")
  expect_no_match(rows$message[[1L]], "on line 2", fixed = TRUE)
  # Yandex's matcher ends the first `*` group at the blank line.
  txt <- yandex_names_body("User-agent: *", "", "User-agent: other",
                           "Disallow: /ab", "", "User-agent: *", "Disallow: /a",
                           "", "User-agent: YandexBot", "Disallow: /q",
                           "Disallow: /a", "Allow: /ab")
  expect_identical(yandex_names_answer(txt, "/ab", "nobodysbot"), "disallow 7")
  message <- yandex_names_rows(txt, code)$message
  expect_match(message, "^YandexBot obeys.*Disallow: /a on line 7")
  expect_no_match(message, "on line 4", fixed = TRUE)
  # Where another `*` Disallow is longer, the shorter one blocks it as well.
  txt <- body("Disallow: /a", "Disallow: /abc")
  rows <- yandex_names_rows(txt, code)
  expect_match(rows$message, "^YandexBot and examplebot obey only")
  expect_match(rows$message, "Disallow: /a on line 2", fixed = TRUE)
  expect_match(rows$message, "Disallow: /abc on line 3", fixed = TRUE)
})

test_that("a row that is Google's reading names Google's Allow, or is none", {
  code <- "allow_reopens_wildcard_disallow"
  rows <- function(allow) {
    txt <- charToRaw(yandex_names_body(
      "User-agent: *", "Disallow: /ab", "", "User-agent: YandexBot",
      "User-agent: examplebot", "Disallow: /a", allow
    ))
    yandex_names_rows(c(txt, as.raw(0x00), as.raw(0x0a)), code)
  }
  # Google counts each `*`, so its Allow is line 7 and Yandex's line 8.
  found <- rows(c("Allow: /a**", "Allow: /ab"))
  expect_match(found$message, "^examplebot obeys only")
  expect_match(found$message, "on line 7;", fixed = TRUE)
  expect_match(found$message, "This is Google's reading", fixed = TRUE)
  expect_match(rows("Allow: /ab")$message,
               "^YandexBot and examplebot obey only")
})

test_that("a candidate is asked about with all its paths or not at all", {
  doc <- own_document(yandex_names_body("User-agent: *", "Disallow: /b",
                                        "User-agent: YandexA", "Allow: /b"))
  asked <- function(paths, most) {
    n <- length(paths)
    found <- reader_reopens(doc, doc$own, "yandex", rep("yandexa", n), paths,
                            rep(2L, n), most)
    expect_identical(found$star, rep(2L, nrow(found)))
    expect_identical(found$line, rep(4L, nrow(found)))
    list(found$at, found$path, attr(found, "asked"))
  }
  # The many paths of the candidates that share them are never laid out.
  long <- rep(list(paste0("/b", seq_len(1e5))), 1e5)
  expect_equal(asked(c(list(character(), "/b"), long), 60),
               list(2L, "/b", 2))
  expect_equal(asked(list(c("/b", "/c", "/b2"), "/b"), Inf),
               list(c(1L, 1L, 2L), c("/b", "/b2", "/b"), 2))
  expect_equal(asked(list(), 60), list(integer(), character(), 0))
  expect_equal(asked(list("/b"), 0), list(integer(), character(), 0))
})

test_that("the `*` side is asked within the budget too", {
  doc <- own_document(yandex_names_body(
    "User-agent: *", "Disallow: /a", "Disallow: /b", "Allow: /c",
    "User-agent: *", "Allow: /dd"
  ))
  asked <- function(most, reader = "yandex") {
    reader_star_blocks(doc, reader, reader_star_rules(doc, reader),
                       c("/a", "/a/x", "/b", "/a", "/b"),
                       c(2L, 2L, 3L, 3L, 4L), most)
  }
  for (reader in c("bing", "yandex")) {
    expect_identical(asked(1e3, reader), c(TRUE, TRUE, TRUE, FALSE, FALSE))
  }
  # A first question about a line costs its file too.
  one <- matcher_url_cost(doc, "/a")
  file <- 20 + nchar("User-agent: *\nAllow: /c\nAllow: /dd\n") / 20
  expect_identical(asked(3 * one + 2 * file), c(TRUE, TRUE, TRUE))
  expect_identical(asked(3 * one + 2 * file - 1), c(TRUE, TRUE))
  expect_length(asked(2 * one + file - 1), 1L)
  expect_identical(asked(0), logical())
})

test_that("a stop row says where a crawler's own matcher is not asked", {
  code <- "allow_reopens_wildcard_disallow"
  # Long rules and paths, so that a short file is past the limit.
  paths <- sprintf("/%s%03d/", strrep("a", 300L), seq_len(70L))
  body <- function(names, n) {
    yandex_names_body("User-agent: *", sprintf("Disallow: %s*", paths[1:n]), "",
                      paste("User-agent:", names), "Disallow: /",
                      sprintf("Allow: %s*", paths[1:n]))
  }
  txt <- body(c("YandexImages", "Googlebot"), 70L)
  some <- robots_validate_text(txt)$diagnostics
  stop <- some$message[some$code == "rule_check_stopped"]
  expect_length(stop, 1L)
  expect_match(stop, paste0("^This file has 70 `User-agent: \\*` Disallows, ",
                            "such as '/a+.*', that an Allow for one of ",
                            "Yandex's or Bing's crawlers reopens"))
  read <- as.integer(sub(".*only the first (\\d+) were checked.*", "\\1", stop))
  expect_gt(read, 0L)
  expect_match(stop, sprintf("The other %d were skipped", 70L - read))
  # How many paths each crawler's row says are reopened, and Yandex's answer.
  reopened <- function(d) {
    message <- d$message[d$code == code]
    more <- sub(".* and (\\d+) more.*", "\\1", message)
    listed <- lengths(regmatches(message, gregexpr("allowed by", message,
                                                   fixed = TRUE)))
    stats::setNames(as.integer(more) + listed, sub(" .*", "", message))
  }
  expect_identical(reopened(some), c(YandexImages = read, Googlebot = 70L))
  every <- robots_validate_full(txt)$diagnostics
  expect_false("rule_check_stopped" %in% every$code)
  expect_match(every$message[every$code == code],
               "^YandexImages and Googlebot obey only this group")
  expect_identical(yandex_names_answer(txt, paths[[70L]], "YandexImages"),
                   "allow 145")
  # Names that read the same groups are asked about once.
  many <- body(sprintf("Yandex%s", letters), 30L)
  expect_false("rule_check_stopped" %in%
                 robots_validate_text(many)$diagnostics$code)
})

test_that("a reopened path cites the `*` Disallow that Yandex reads", {
  code <- "allow_reopens_wildcard_disallow"
  own <- c("", "User-agent: YandexBot", "Disallow: /a", "Allow: /ab")
  txt <- yandex_names_body("User-agent: *", "Disalow: /ab", "Disallow: /ab*",
                           own)
  expect_identical(yandex_names_answer(txt, "/ab", "nobodysbot"), "disallow 3")
  expect_match(yandex_names_rows(txt, code)$message, fixed = TRUE, paste(
    "/ab (allowed by Allow: /ab on line 7; disallowed for `*` by",
    "Disallow: /ab* on line 3)"
  ))
  # The first one in a group that a blank line splits off on Yandex.
  txt <- yandex_names_body("User-agent: *", "", "User-agent: other",
                           "Disallow: /ab", "User-agent: *", "Disallow: /ab",
                           own)
  expect_identical(yandex_names_answer(txt, "/ab", "nobodysbot"), "disallow 6")
  expect_match(yandex_names_rows(txt, code)$message, "on line 6)", fixed = TRUE)
  # Google's crawler of the same group keeps the line Google's matcher uses.
  own[[2L]] <- "User-agent: YandexBot\nUser-agent: Googlebot"
  txt <- yandex_names_body("User-agent: *", "Disalow: /ab", "Disallow: /ab",
                           own)
  message <- yandex_names_rows(txt, code)$message
  expect_length(message, 2L)
  expect_match(message[startsWith(message, "YandexBot")], "on line 3)",
               fixed = TRUE)
  expect_match(message[startsWith(message, "Googlebot")], "on line 2)",
               fixed = TRUE)
})

test_that("no wildcard row says a crawler obeys a group Yandex never opens", {
  code <- c("wildcard_disallows_not_inherited", "wildcard_rules_not_inherited",
            "allow_reopens_wildcard_disallow")
  star <- c("", "User-agent: *", "Disallow: /b", "Allow: /b/c")
  # YandexAdditionalBot obeys no `*` group, so it gets nothing here.
  txt <- yandex_names_body("UserAgent: YandexAdditional", "Disallow: /a", star)
  expect_match(yandex_names_answer(txt, "/a", "YandexAdditional"), "^allow")
  expect_identical(nrow(yandex_names_rows(txt, code)), 0L)
  # Here it gets the second group, not the first one.
  txt <- yandex_names_body("UserAgent: YandexAdditional", "Disallow: /a",
                           "User-agent: YandexAdditional", "Disallow: /q", star)
  expect_match(yandex_names_answer(txt, "/a", "YandexAdditional"), "^allow")
  rows <- yandex_names_rows(txt, code)
  expect_identical(rows$line, c(3L, 3L))
  expect_match(rows$message, "^YandexAdditional obeys only this group")
  txt <- sub("UserAgent", "User-agent", txt, fixed = TRUE)
  expect_identical(yandex_names_answer(txt, "/a", "YandexAdditional"),
                   "disallow 2")
  expect_gt(nrow(yandex_names_rows(txt, code)), 0L)
})

test_that("questions are put in batches, with the same answers", {
  txt <- yandex_names_body("User-agent: YandexBot", "Disallow: /a$",
                           "Disallow: /b", "Allow: /b/c")
  own <- own_document(txt)$own
  asked <- own_claims(
    path = c("/a?x", "/a", "/a?x", "/b/c", "/b/c", "/b", "/b", "/b/c", "/b",
             NA, NA),
    allowed = c(TRUE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, NA, NA,
                NA),
    line = c(NA, 2L, NA, 4L, 3L, 3L, 2L, NA, 4L, 3L, 9L),
    added = c("", "", "Disallow: /a?", rep("", 8L)),
    alone = c(rep(FALSE, 8L), TRUE, FALSE, FALSE)
  )
  asked$reads <- 1L
  # An Allow of the crawler's decides `/b/c`, so line 3 does not block it.
  hold <- c(TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, FALSE, FALSE, FALSE, TRUE,
            FALSE)
  expect_identical(own_confirmed(own$named, asked, Inf), hold)
  # Past the limit nothing is settled.
  cost <- 20 + own_rule_costs(own$named$rules, 1:2, c(1L, 1L), 4)
  some <- own_confirmed(own$named, asked, cost)
  expect_identical(some, c(TRUE, rep(NA, 10L)))
  # The last file of a batch may take it past the limit, no more.
  seen <- new.env()
  twice <- function(at) {
    seen$calls <- c(seen$calls, list(at))
    2L * at
  }
  expect_identical(in_batches(c(6, 0, 6, 6, 20, 1), twice, most = 10),
                   2L * 1:6)
  expect_identical(seen$calls, list(1:2, 3:4, 5:6))
  # A list is taken apart by one level.
  expect_identical(in_batches(c(6, 6), function(at) list(list(at)), most = 5),
                   list(list(1L), list(2L)))
})

test_that("the lead names Yandex only where its matcher reopens the path", {
  code <- "allow_reopens_wildcard_disallow"
  body <- function(allow, star) {
    yandex_names_body("User-agent: bingbot", "Disallow: /ab", allow, "", star)
  }
  # Bingbot reads the last two lines, so Bing's part of the row stands.
  star <- c("UserAgent: *", "Disallowed: /ab/c")
  txt <- body("Allow: /a*", star)
  expect_identical(yandex_names_answer(txt, "/ab/c", "bingbot"), "disallow 2")
  message <- yandex_names_rows(txt, code)$message
  expect_match(message, "^On Google, bingbot obeys only this group")
  expect_match(message, "On Bing, Bingbot does obey line 6.", fixed = TRUE)
  # Where its matcher does, and that `*` rule blocks the path there too.
  star <- c("User-agent: *", "User-agent: bingbots", "Disallow: /ab/c")
  agrees <- function(txt, line) {
    wildcard_reopened_on_yandex(
      list(list(crawler = "bingbot")),
      data.frame(path = "/ab/c", allow_line = line, star_line = 7L),
      function(...) {
        reader_reopens(own_document(txt), own_document(txt)$own, ...)
      }
    )
  }
  expect_true(agrees(body("Allow: /ab/c", star), 3L))
  expect_false(agrees(body("Allow: /ab/c", star), 2L))
  expect_false(agrees(txt, 3L))
  found <- data.frame(path = "/ab/c", allow_line = 3L)
  expect_false(wildcard_reopened_on_yandex(
    list(list(crawler = "bingbot")), found[c(1L, 1L), ], stop, most = 1
  ))
})

test_that("an Allow for another crawler of the group keeps the row", {
  code <- "rule_end_anchor_query"
  body <- function(second, third) {
    yandex_names_body("User-agent: YandexBot", "User-agent: Googlebot",
                      "Disallow: /x$", "", paste("User-agent:", second),
                      "Allow: /x?x", "", paste("User-agent:", third),
                      "Disallow: /q")
  }
  with_line <- function(txt) {
    sub("/x$\n", "/x$\nDisallow: /x?\n", txt, fixed = TRUE)
  }
  # The line blocks the query for YandexBot, and Googlebot's Allow opens it.
  for (third in c("Yandex", "other")) {
    txt <- body("Googlebot", third)
    message <- yandex_names_rows(txt, code)$message
    expect_match(message, "would not block it for 'Googlebot'. To block",
                 fixed = TRUE, label = third)
    expect_identical(yandex_names_answer(with_line(txt), "/x?x=1",
                                         "YandexBot"), "disallow 4")
  }
  # The Allow is YandexBot's own: the row says so of it.
  txt <- body("YandexBot", "Yandex")
  message <- yandex_names_rows(txt, code)$message
  expect_match(message, "on line 6 keeps the query open, so.* for 'YandexBot'")
  expect_identical(yandex_names_answer(with_line(txt), "/x?x=1", "YandexBot"),
                   "allow 7")
  # Google's matcher gives `Yandex` the Allow, and Yandex's does not.
  txt <- yandex_names_body("User-agent: YandexBot", "User-agent: Yandex",
                           "Disallow: /x$", "", "User-agent: Yandex",
                           "Allow: /x?x")
  expect_identical(yandex_names_answer(with_line(txt), "/x?x=1", "Yandex"),
                   "disallow 4")
  message <- yandex_names_rows(txt, code)$message
  expect_match(message, fixed = TRUE,
               "add 'Disallow: /x?' to the group. This holds for every crawler")
  expect_no_match(message, "keeps the query open", fixed = TRUE)
})

test_that("a line Yandex's matcher ends a group at takes it out of rows", {
  rules <- list(
    rule_end_anchor_query = "Disallow: /x$",
    rule_query_parameter_valueless = "Disallow: /x?s=",
    rule_render_resource_blocked = "Disallow: /a/*.css",
    allow_reopens_through_query = c("Disallow: /c", "Allow: /*/x/"),
    rule_prefix_sibling = c("Disallow: /feed", "Disallow: /feeds"),
    rule_slash_split = "Disallow: /x/",
    allow_reopens_wildcard_disallow = c("Disallow: /ab", "Allow: /ab/c")
  )
  for (name in c("YandexBot", "YandexAdditionalBot", "YandexImages")) {
    for (code in names(rules)) {
      body <- function(gap) {
        yandex_names_body(paste("User-agent:", name), gap,
                          "User-agent: Googlebot", rules[[code]], "",
                          "User-agent: *", "Disallow: /ab/c")
      }
      label <- paste(name, code)
      own <- function(gap) {
        rows <- yandex_names_rows(body(gap), code)
        sum(grepl(name, rows$message, fixed = TRUE) | rows$line == 1L)
      }
      expect_identical(own(NULL), 1L, label = label)
      # The crawler gets a group with no rules.
      expect_identical(yandex_names_answer(body(""), "/x", name), "allow NA")
      reopens <- code == "allow_reopens_wildcard_disallow"
      for (gap in c("", "# a comment")) {
        rows <- yandex_names_rows(body(gap), code)
        expect_identical(nrow(rows), 1L, label = label)
        # That row is about each crawler by itself; the others are the group's.
        if (reopens) {
          expect_no_match(rows$message, name, fixed = TRUE)
        } else {
          expect_match(rows$message, fixed = TRUE, label = label, paste0(
            "This holds for 'Googlebot', but not for '", name, "': the "
          ))
        }
      }
    }
  }
})

test_that("a name its own matcher does not know gets no such row", {
  # `YandexBot/4.0` is no name of YandexBot's to Yandex's matcher.
  for (name in c("YandexBot/4.0", "YandexImages/3.0")) {
    txt <- yandex_names_body(paste("User-agent:", name), "Disallow: /x$")
    token <- sub("/.*$", "", name)
    expect_identical(yandex_names_answer(txt, "/x", token), "allow NA")
    expect_identical(nrow(yandex_names_rows(txt, "rule_end_anchor_query")), 0L)
    kept <- sub(name, token, txt, fixed = TRUE)
    expect_identical(nrow(yandex_names_rows(kept, "rule_end_anchor_query")),
                     1L)
  }
})

test_that("each crawler of Yandex's is read by the groups it is given", {
  read <- function(..., most = 4e6) {
    doc <- own_document(yandex_names_body(...))
    own_table(doc, own_named_parts(doc, most))
  }
  none <- read("User-agent: Googlebot", "Disallow: /x$")
  expect_identical(nrow(none$who), 0L)
  lines <- c("User-agent: Yandex", "User-agent: YandexBot",
             "User-agent: YandexImages", "Disallow: /a", "",
             "User-agent: YandexImages", "", "User-agent: YandexMedia",
             "Disallow: /b")
  found <- read(lines)
  expect_identical(found$who$key, c("yandex", "yandexbot", "yandeximages",
                                    "yandexmedia"))
  # YandexImages has the first group and an empty one; YandexMedia's group is
  # one with it for Google only, and its rules are the same.
  expect_identical(found$who$reads, c(1L, 1L, 2L, 3L))
  expect_identical(own_is_apart(found$who), c(FALSE, FALSE, TRUE, FALSE))
  expect_identical(found$who$other, logical(4L))
  expect_identical(lengths(found$who$withheld), c(0L, 0L, 1L, 0L))
  expect_identical(found$given, list(1L, 1L, 2L))
  expect_identical(found$rules$line, c(4L, 9L))
  # A line its matcher does not read as User-agent takes no rule from the
  # group, and names no crawler; a rule it does not read tells nothing.
  apart <- function(...) own_is_apart(read(...)$who)
  expect_false(apart("User-agent: YandexBot", "UserAgent: foo", "Disallow: /a"))
  expect_false(apart("User-agent: YandexBot", "Disalow: /a", "Disallow: /b"))
  expect_true(apart("UserAgent: YandexBot", "Disallow: /a", "",
                    "User-agent: *", "Disallow: /b"))
  expect_true(apart("User-agent: YandexBot", "Disallow: /a", "",
                    "UserAgent: other", "Disallow: /b"))
  # The first two names are asked about; the rest are taken to be apart.
  short <- read(lines, most = 14)
  expect_identical(short$who$reads, c(1L, 1L, 2L, 0L))
  expect_identical(own_is_apart(short$who), c(FALSE, FALSE, TRUE, TRUE))

  # From one past the cost, or of a crawler not asked about, on, no finding is
  # settled.
  agents <- own_document(yandex_names_body(lines))$groups$agents
  held <- function(table, group, ..., most = 4e6) {
    own_left_out(list(named = table, most = most), agents, group,
                 own_claims(...))
  }
  expect_identical(held(short, c(1L, 1L), c("/a", "/a"), FALSE, 4L), c("", ""))
  expect_identical(held(short, c(1L, 1L), c("/a", "/a"), FALSE, 4L,
                        finding = c(1L, 1L)), c("", ""))
  expect_identical(held(short, c(1L, 2L, 1L), rep("/a", 3L), FALSE, 4L),
                   c("", NA, NA))
  # With no limit every crawler is asked.
  expect_identical(held(found, c(2L, 2L), c("/b", "/a"), FALSE,
                        keys = list("yandexmedia")), c("", "3"))
  # Two sets of groups are asked about for each finding: 20 lines each, then
  # those of the file it is put with.
  expect_identical(held(short, c(1L, 1L), c("/a", "/a"), FALSE, most = 88),
                   c("", ""))
  expect_identical(held(short, c(1L, 1L), c("/a", "/a"), FALSE, most = 87),
                   c("", NA))
  expect_identical(held(short, c(1L, 1L), c("/a", "/a"), FALSE, most = 79),
                   c("", NA))
  # A claim of one crawler is not asked of another, and takes no other one out
  # that has the same rules.
  only <- function(...) held(short, 1L, "/a", TRUE, keys = list(c(...)))
  expect_identical(only("googlebot"), "")
  expect_identical(only("yandexbot"), "=yandexbot")
  expect_identical(only("yandexbot", "yandex"), "1")
  expect_identical(only("yandexbot", "yandeximages"), "2 =yandexbot")
  both <- function(...) {
    held(short, 1L, c("/a", "/a"), TRUE, finding = c(1L, 1L), keys = list(...))
  }
  expect_identical(both("yandex", "yandexbot"), "1")
  expect_identical(both("yandex", NULL), "1 2")
})

test_that("a crawler that ends a split stack keeps its wildcard rows", {
  # The blank or comment line takes the rules from the name above it only.
  for (gap in c("", "# main", "Sitemap: https://example.com/s.xml")) {
    txt <- yandex_names_body("User-agent: YandexImages", gap,
                             "User-agent: YandexBot", "Disallow: /ab",
                             "Allow: /ab/c", "", "User-agent: *",
                             "Disallow: /ab/c", "Disallow: /private/")
    rows <- yandex_names_rows(txt, inheritance_codes)
    split <- yandex_names_answer(txt, "/ab", "YandexImages") == "allow NA"
    expect_identical(yandex_names_answer(txt, "/ab/c", "YandexBot"), "allow 5")
    expect_identical(yandex_names_answer(txt, "/private/", "YandexBot"),
                     "allow NA")
    expect_setequal(rows$code, c("allow_reopens_wildcard_disallow",
                                 "wildcard_disallows_not_inherited"))
    expect_match(rows$message, if (split) "^YandexBot obeys" else
      "^YandexImages and YandexBot obey")
  }
  expect_true(split)
})

test_that("a misspelled `*` line below a crawler's group takes its rows", {
  txt <- yandex_names_body("User-agent: YandexBot", "User-agent: other",
                           "Disallow: /y", "", "UserAgent: *", "Disallow: /c")
  expect_identical(yandex_names_answer(txt, "/c", "YandexBot"), "disallow 6")
  rows <- yandex_names_rows(txt, inheritance_codes)
  expect_identical(rows$code, "wildcard_disallows_not_inherited")
  expect_match(rows$message, "^other obeys only")
})

# Where a matcher gives no answer, or is not asked ----------------------------

test_that("a path a crawler's matcher gives no answer about stays Google's", {
  code <- "allow_reopens_wildcard_disallow"
  # Bing's matcher refuses a file with a line this long.
  txt <- yandex_names_body(paste("#", strrep("x", 7e4)), "User-agent: bingbot",
                           "Disallow: /ab", "Allow: /ab/c", "",
                           "User-agent: *", "Disallow: /ab/c")
  answer <- robots_evaluate_text_v1(txt, "https://example.com/ab/c", "bingbot",
                                    "bing", "bing")$results
  expect_identical(answer$url_decision, NA_character_)
  rows <- yandex_names_rows(txt, code)
  expect_match(rows$message, "bingbot obeys only this group", fixed = TRUE)
  expect_identical(reopened_paths(rows$message),
                   data.frame(path = "/ab/c", line = 4L))
  # Here it gives up on the last two `*` Disallows alone.
  a <- function(n) strrep("a", n)
  txt <- yandex_names_body("User-agent: *", "Disallow: /aa", "Disallow: /aaa",
                           paste0("Disallow: /*", a(8000), "b"),
                           paste0("Disallow: /*", a(8001), "b"), "",
                           "User-agent: bingbot", "Disallow: /a",
                           sprintf("Allow: /%s", a(16000)))
  rows <- robots_validate_full(txt)$diagnostics
  rows <- rows[rows$code == code, ]
  expect_match(rows$message, "Disallow: /aa on line 2", fixed = TRUE)
  expect_match(rows$message, "Disallow: /aaa on line 3", fixed = TRUE)
})

test_that("a check ends at the first finding a matcher is not asked about", {
  local_mocked_bindings(own_left_out = function(own, agents, group, ...) {
    own[seq_along(group)]
  })
  stops <- function(check, ..., held = c("", NA, NA)) {
    txt <- yandex_names_body("User-agent: YandexBot", ...)
    doc <- own_document(txt)
    out <- if ("views" %in% names(formals(check))) {
      check(doc$groups, own = held, views = doc$views)
    } else {
      check(doc$groups, own = held)
    }
    c(attr(out, "stopped")$found, attr(out, "stopped")$checked)
  }
  expect_identical(stops(slash_split_diagnostics, "Disallow: /a/",
                         "Disallow: /b/", "Disallow: /c/"), c(3L, 1L))
  expect_identical(stops(slash_pair_diagnostics, "Disallow: /a",
                         "Disallow: /a/", "Disallow: /b", "Disallow: /b/",
                         "Disallow: /c", "Disallow: /c/"), c(6L, 3L))
  expect_identical(stops(end_anchor_diagnostics, "Disallow: /a$",
                         "Disallow: /b$", "Disallow: /c$"), c(3L, 1L))
  expect_identical(stops(query_valueless_diagnostics, "Disallow: /a?s=",
                         "Disallow: /b?s=", "Disallow: /c?s="), c(3L, 1L))
  expect_identical(stops(allow_reopens_diagnostics, "Disallow: /c",
                         "Allow: /*/x/", "Allow: /*/y/", "Allow: /*/z/"),
                   c(3L, 1L))
  expect_identical(stops(prefix_sibling_diagnostics, "Disallow: /a",
                         "Disallow: /ab", "Disallow: /ac", "Disallow: /ad"),
                   c(3L, 1L))
  # One row names all of a group's lines, so it is not given in part.
  render <- function(second, ...) {
    stops(render_resource_diagnostics, "Disallow: /*.css", "",
          paste("User-agent:", second), "Disallow: /*.js", "",
          "User-agent: c", "Disallow: /*.json", ...)
  }
  expect_identical(render("b"), c(3L, 1L))
  expect_identical(render("b", held = c("", "", NA)), c(3L, 2L))
  expect_identical(render("YandexBot"), c(3L, 0L))
  expect_identical(render("YandexBot", held = c("", "", NA)), c(3L, 2L))
})

test_that("a file past the budget says so, and one read in full does not", {
  # No rule can be left out of another's question, as readers may differ on
  # every byte that tells them apart.
  n <- 1000L
  odd <- do.call(paste0, expand.grid(rep(list(c("!", ",", ";", "@")), 5L)))
  txt <- yandex_names_body("User-agent: YandexBot",
                           sprintf("Disallow: /*/%s*x$", odd[seq_len(n)]))
  code <- c("rule_end_anchor_query", "rule_check_stopped")
  rows <- yandex_names_rows(txt, code)
  expect_setequal(rows$code, code)
  shown <- as.integer(sub("^.*and ([0-9]+) more.*$", "\\1",
                          rows$message[rows$code == code[[1L]]]))
  expect_lt(shown, n - 100L)
  expect_match(rows$message[rows$code == code[[2L]]],
               "only the first [0-9]+ were checked")
  full <- robots_validate_full(txt)$diagnostics
  full <- full[full$code %in% code, ]
  expect_identical(full$code, code[[1L]])
  expect_gt(as.integer(sub("^.*and ([0-9]+) more.*$", "\\1", full$message)),
            n - 10L)
})

# Every crawler with a reader of its own (#112, #113, #114, #117, #120) -------

# What the package's evaluator says of `path` for the crawler `token`, on the
# matcher `engine`, or for an AI fetcher's `reader`.
own_answer <- function(txt, path, token, engine = NULL, reader = NULL) {
  url <- paste0("https://example.com", path)
  found <- if (is.null(reader)) {
    robots_evaluate_text_v1(txt, url, token, engine, engine)
  } else {
    robots_evaluate_text_v1(txt, url, reader = reader)
  }
  paste(found$results$url_decision, found$results$matched_line)
}

# A file for each path row, about a group that `lead`, User-agent lines, opens.
own_path_rules <- list(
  rule_end_anchor_query = "Disallow: /x$",
  allow_end_anchor_query = c("Disallow: /", "Allow: /x$"),
  rule_query_parameter_valueless = "Disallow: /x?s=",
  rule_render_resource_blocked = "Disallow: /a/*.css",
  allow_reopens_through_query = c("Disallow: /c", "Allow: /*/x/"),
  rule_prefix_sibling = c("Disallow: /feed", "Disallow: /feeds"),
  rule_slash_split = "Disallow: /x/",
  rule_slash_pair = c("Disallow: /x", "Disallow: /x/")
)

test_that("each crawler's own Allow that keeps a query open is named (#112)", {
  code <- "rule_end_anchor_query"
  txt <- yandex_names_body("User-agent: a", "User-agent: b", "Disallow: /x$",
                           "", "User-agent: a", "Allow: /x?", "",
                           "User-agent: b", "Allow: /x?x")
  message <- yandex_names_rows(txt, code)$message
  expect_match(message, fixed = TRUE, paste(
    "'Allow: /x?' on line 6 keeps the query open, so a 'Disallow: /x?' would",
    "not block it for 'a'. 'Allow: /x?x' on line 9 keeps the query open, so a",
    "'Disallow: /x?' would not block it for 'b'."
  ))
  expect_no_match(message, "add 'Disallow", fixed = TRUE)
  fixed <- sub("/x$\n", "/x$\nDisallow: /x?\n", txt, fixed = TRUE)
  expect_identical(own_answer(fixed, "/x?x=1", "a", "google"), "allow 7")
  expect_identical(own_answer(fixed, "/x?x=1", "b", "google"), "allow 10")
  # One Allow for both is named once, and for nobody by name.
  one <- yandex_names_body("User-agent: a", "User-agent: b", "Disallow: /x$",
                           "Allow: /x?")
  expect_match(yandex_names_rows(one, code)$message, fixed = TRUE,
               "'Allow: /x?' on line 4 keeps the query open, so a 'Disallow: ")
  expect_no_match(yandex_names_rows(one, code)$message, "block it for",
                  fixed = TRUE)
  # A crawler the row leaves out takes the Allow that is only its own along.
  gone <- yandex_names_body("User-agent: YandexBot", "", "User-agent: a",
                            "User-agent: b", "Disallow: /x$", "",
                            "User-agent: YandexBot", "Allow: /x?", "",
                            "User-agent: a", "Allow: /x?x", "",
                            "User-agent: b", "Allow: /x?x=")
  expect_identical(own_answer(gone, "/x", "YandexBot", "yandex"), "allow NA")
  message <- yandex_names_rows(gone, code)$message
  expect_no_match(message, "on line 8", fixed = TRUE)
  expect_match(message, "'Allow: /x[?]x' on line 11 .* for 'a'\\. ")
  expect_match(message, "'Allow: /x[?]x=' on line 14 .* for 'b'\\. ")
  expect_match(message, fixed = TRUE,
               "This holds for 'a' and 'b', but not for 'YandexBot'")
})

test_that("a path row is asked of Bing's matcher too (#113)", {
  for (code in names(own_path_rules)) {
    body <- function(...) {
      yandex_names_body(paste("User-agent:", c(...)), own_path_rules[[code]])
    }
    # Bing's matcher reads no `/` after AdIdxBot's name.
    expect_identical(own_answer(body("adidxbot/2.0"), "/x", "adidxbot", "bing"),
                     "allow NA")
    expect_identical(nrow(yandex_names_rows(body("adidxbot/2.0"), code)), 0L,
                     label = code)
    for (name in c("adidxbot", "adidxbot2", "bingbot", "bingbot/2.0")) {
      row <- yandex_names_rows(body(name), code)
      expect_identical(nrow(row), 1L, label = paste(code, name))
      expect_no_match(row$message, "another result", fixed = TRUE)
    }
    row <- yandex_names_rows(body("adidxbot/2.0", "Googlebot"), code)
    expect_match(row$message, fixed = TRUE, label = code, paste0(
      "This holds for 'Googlebot', but not for 'adidxbot/2.0': the package's ",
      "matcher for it gives another result."
    ))
  }
  # It compares a rule's bytes as written, and so does Yandex's.
  raw <- yandex_names_body("User-agent: bingbot", "Disallow: /\u00e9$")
  expect_identical(own_answer(raw, "/%C3%A9", "bingbot", "bing"), "allow NA")
  expect_identical(nrow(yandex_names_rows(raw, "rule_end_anchor_query")), 0L)
  star <- sub("bingbot", "*", raw, fixed = TRUE)
  expect_match(yandex_names_rows(star, "rule_end_anchor_query")$message,
               fixed = TRUE, paste0(
    "This does not hold for Bingbot and Yandex's crawlers that follow `*`: ",
    "the package's matchers for them give another result."
  ))
  kept <- yandex_names_body("User-agent: bingbot", "Disallow: /%C3%A9$")
  expect_identical(nrow(yandex_names_rows(kept, "rule_end_anchor_query")), 1L)
})

test_that("a path row speaks for a crawler that follows `*` too (#114)", {
  who <- "Yandex's crawlers that follow `*`"
  for (code in names(own_path_rules)) {
    body <- function(gap) {
      yandex_names_body("User-agent: *", gap, "User-agent: Googlebot",
                        own_path_rules[[code]])
    }
    row <- yandex_names_rows(body(""), code)
    expect_match(row$message, fixed = TRUE, label = code, paste0(
      " This holds for '*' and 'Googlebot', but not for ", who, ": the ",
      "package's matcher for them gives another result."
    ))
    expect_no_match(yandex_names_rows(body(NULL), code)$message, who,
                    fixed = TRUE)
  }
  txt <- yandex_names_body("User-agent: *", "", "User-agent: Googlebot",
                           "Disallow: /x$")
  expect_identical(own_answer(txt, "/x", "YandexBot", "yandex"), "allow NA")
  expect_identical(own_answer(txt, "/x", "bingbot", "bing"), "disallow 4")
  # A crawler with a group of its own does not follow `*`.
  named <- yandex_names_body("User-agent: bingbot", "Disallow: /y", "",
                             "User-agent: *", "Disallow: /\u00e9$")
  message <- yandex_names_rows(named, "rule_end_anchor_query")$message
  expect_match(message, "This does not hold for Yandex's crawlers that",
               fixed = TRUE)
  expect_no_match(message, "Bingbot", fixed = TRUE)
})

test_that("a wildcard row says what Bingbot obeys on Bing (#117)", {
  code <- "wildcard_disallows_not_inherited"
  txt <- yandex_names_body("User-agent: bingbot", "Disallow: /y", "",
                           "UserAgent: *", "Disallow: /c")
  expect_identical(own_answer(txt, "/c", "bingbot", "bing"), "disallow 5")
  message <- yandex_names_rows(txt, code)$message
  # Yandex's matcher reads the misspelled line as no User-agent line either.
  expect_match(message, "^On Google, bingbot obeys only this group")
  expect_match(message, "On Bing, Bingbot does obey line 5.", fixed = TRUE)
  read <- sub("UserAgent", "User-agent", txt, fixed = TRUE)
  expect_identical(own_answer(read, "/c", "bingbot", "bing"), "allow NA")
  expect_match(yandex_names_rows(read, code)$message, "^bingbot obeys only")
  # Bing's matcher gives AdIdxBot nothing here, so there is nothing to say.
  other <- sub("bingbot", "adidxbot/2.0", read, fixed = TRUE)
  expect_identical(own_answer(other, "/y", "adidxbot", "bing"), "allow NA")
  expect_identical(nrow(yandex_names_rows(other, inheritance_codes)), 0L)
})

test_that("a `*` rule of Bingbot's own group is no news about Bing", {
  # Line 3 is one of its own rules on Google too, and a `*` Disallow.
  txt <- yandex_names_body("User-agent: *", "User-agent: bingbot",
                           "Disallow: /*.css", "", "User-agent: bingbot",
                           "Allow: /a/*.css")
  expect_identical(own_answer(txt, "/a/x.css", "bingbot", "bing"), "allow 6")
  message <- yandex_names_rows(txt, "allow_reopens_wildcard_disallow")$message
  expect_match(message, "^bingbot obeys only the groups that name it")
  expect_no_match(message, "On Bing", fixed = TRUE)
})

test_that("a page file is blocked on the crawler's own reading (#258)", {
  code <- "rule_render_resource_blocked"
  body <- function(...) {
    yandex_names_body("User-agent: yandeximages", "Disallow: /a/*.css$", ...)
  }
  row <- function(txt) {
    rows <- yandex_names_rows(txt, code)
    expect_identical(rows$line, 1L)
    rows$message
  }
  for (allow in c("Allow: /a/x.css", "Allow: /a/x*css")) {
    txt <- body(allow)
    expect_identical(yandex_names_answer(txt, "/a/x.css", "YandexImages"),
                     "allow 3")
    expect_identical(yandex_names_answer(txt, "/a/y.css", "YandexImages"),
                     "disallow 2")
    expect_match(row(txt), "blocks '/a/y.css'", fixed = TRUE)
  }
  # Another folder's file does not displace a file that both readers block.
  txt <- body("Allow: /b/x.css", "Allow: /a/y*css")
  expect_identical(yandex_names_answer(txt, "/a/x.css", "YandexImages"),
                   "disallow 2")
  expect_match(row(txt), "blocks '/a/x.css'", fixed = TRUE)
  mixed <- paste0("User-agent: Googlebot\n", body("Allow: /a/x.css"))
  message <- row(mixed)
  expect_match(message, "blocks '/a/x.css'", fixed = TRUE)
  expect_match(message, "but not for 'yandeximages'", fixed = TRUE)

  txt <- body("Allow: /a/x.css", "Allow: /a/y*css", "Disallow: /a/*.css")
  expect_match(row(txt), fixed = TRUE,
               "blocks '/a/z.css'. The Disallow on line 5 does the same.")
  txt <- body("Allow: /a/x.css", "Allow: /a/y.css", "Allow: /a/z.css",
              "Allow: /a/*a.css")
  expect_match(row(txt), "blocks '/a/[^xyz]+[.]css'")
  txt <- body("Allow: /a/x.css", "Allow: /abcdefghijklmnopqrstuvwxyz/1a.css")
  expect_match(row(txt), "blocks '/a/2a.css'", fixed = TRUE)
  expect_equal(nrow(yandex_names_rows(body("Allow: /a/*.css"), code)), 0L)
})

test_that("a page file with two spellings names the line Yandex reads (#261)", {
  code <- "rule_render_resource_blocked"
  path <- "/%C3%A9/x.css"
  media <- yandex_names_body(
    "User-agent: *", "Disallow: /***.css", "Disallow: /a/", "",
    "User-agent: YandexAdditionalBot", "Disallow: /a", "Disallow: /a*s", "",
    "User-agent: YandexMedia", "Disallow: /\u00e9/*.css", "Allow: /***.css",
    "", "Disallow: /%C3%A9/*.css", ""
  )
  expect_identical(own_answer(media, path, "YandexMedia", "google"),
                   "disallow 10")
  expect_identical(own_answer(media, path, "YandexMedia", "yandex"),
                   "disallow 13")
  rows <- yandex_names_rows(media, code)
  expect_identical(rows$line, c(1L, 9L))
  expect_match(rows$message[rows$line == 9L], fixed = TRUE,
               "line 13 ('/%C3%A9/*.css') blocks '/%C3%A9/x.css'. A page")

  bot <- yandex_names_body(
    "User-agent: *", "Disallow: /a/*.css$", "", "User-agent: otherbot",
    "Disallow: ", "User-agent: yandexbot", "Disallow: /a/*.css$",
    "Disallow: /\u00e9/*.css", "Disallow: /*.js", "Disallow: /%C3%A9/*.css", ""
  )
  expect_identical(own_answer(bot, path, "YandexBot", "google"), "disallow 8")
  expect_identical(own_answer(bot, path, "YandexBot", "yandex"), "disallow 10")
  expect_identical(yandex_names_answer(bot, "/a/x.css", "YandexBot"),
                   "disallow 7")
  expect_identical(yandex_names_answer(bot, "/x.js", "YandexBot"), "disallow 9")
  rows <- yandex_names_rows(bot, code)
  expect_identical(rows$line, c(1L, 6L))
  expect_match(rows$message[rows$line == 6L], fixed = TRUE, paste(
    "line 7 ('/a/*.css$') blocks '/a/x.css'. The Disallows on lines 9 and 10",
    "do the same. A page"
  ))
})

test_that("a second spelling keeps other crawlers' page files (#261)", {
  code <- "rule_render_resource_blocked"
  raw <- "Disallow: /\u00e9/*.css"
  escaped <- "Disallow: /%C3%A9/*.css"
  txt <- yandex_names_body(
    "User-agent: Googlebot", "", "User-agent: examplebot", "",
    "User-agent: YandexB", "User-agent: YandexAdditional/1.0", "",
    "Allow: /a*s", "Disalow: /\u00e9/*.css", "Disallow: /***.css", escaped,
    "", "User-agent: adidxbot", "Disallow: /*.css", "Disallow: /a", ""
  )
  path <- "/%C3%A9/x.css"
  expect_identical(own_answer(txt, path, "Googlebot", "google"), "disallow 9")
  expect_identical(yandex_names_answer(txt, path, "YandexBot"), "disallow 11")
  message <- yandex_names_rows(txt, code)$message
  expect_length(message, 3L)
  expect_match(message[1L], "line 9 ('/%C3%A9/*.css') blocks '/%C3%A9/x.css'",
               fixed = TRUE)
  expect_match(message[1L], "This holds for 'Googlebot' and 'examplebot'",
               fixed = TRUE)
  expect_match(message[2L], "line 10 ('/***.css') blocks '/xxx.css'",
               fixed = TRUE)

  txt <- yandex_names_body("User-agent: YandexBot", raw, escaped)
  d <- validate_document_bytes(charToRaw(enc2utf8(txt)), "s", "supplied",
                               budget = 16)$diagnostics
  expect_false(code %in% d$code)
  stop <- d$message[d$code == "rule_check_stopped"]
  expect_match(grep("end in a file type", stop, fixed = TRUE, value = TRUE),
               "only the first was checked")
})

test_that("a row names every line that blocks the page's file (#120)", {
  code <- "rule_render_resource_blocked"
  txt <- yandex_names_body("User-agent: YandexAdditionalBot", "Disallow: /*.js",
                           "Disallow: /*.css", "Disallow: /***.css")
  expect_identical(own_answer(txt, "/x.css", "YandexAdditionalBot", "yandex"),
                   "disallow 3")
  message <- yandex_names_rows(txt, code)$message
  expect_length(message, 1L)
  expect_match(message, "The Disallow on line 2 ('/*.js') blocks '/x.js'",
               fixed = TRUE)
  expect_match(message, "The Disallows on lines 3 and 4 do the same",
               fixed = TRUE)
  expect_no_match(message, "another result", fixed = TRUE)
  # Line 7 ties the Allow of the other `*` group, so it blocks nobody but `a`.
  some <- yandex_names_body("User-agent: *", "Allow: /*.css", "",
                            "User-agent: a", "User-agent: *",
                            "Disallow: /***.css", "Disallow: /*.css")
  only <- sub("Disallow: /***.css", "", some, fixed = TRUE)
  expect_identical(own_answer(only, "/x.css", "a", "google"), "disallow 7")
  expect_identical(own_answer(only, "/x.css", "other", "google"), "allow 2")
  expect_match(yandex_names_rows(some, code)$message, fixed = TRUE, paste(
    "The Disallow on line 6 ('/***.css') blocks '/xxx.css'. The Disallow on",
    "line 7 does the same for 'a'."
  ))
  # Google reads the names on lines 2 and 8 as `yandexbot`, whose own matcher
  # picks the first group: line 9 is not said of it, which is no reason to leave
  # it out.
  cut <- yandex_names_body("User-agent: a", "User-agent: YandexBot/3.0",
                           "Disallow: /a/*.css$", "", "User-agent: Yandex",
                           "Disallow: /y", "", "User-agent: YandexBot/4.0",
                           "Disallow: /*.css")
  expect_identical(own_answer(cut, "/a/x.css", "YandexBot", "yandex"),
                   "disallow 3")
  rows <- yandex_names_rows(cut, code)
  expect_match(rows$message[rows$line == 1L], fixed = TRUE,
               "This holds for every crawler the group names: 'a' and")
})

test_that("a row is asked of the AI fetchers' own readers", {
  body <- function(...) {
    yandex_names_body("User-agent: ChatGPT-User", "User-agent: Claude-User",
                      "User-agent: GoogleAgent-URLContext", "User-agent: b",
                      ...)
  }
  txt <- body("Disallow: /c", "Allow: /*/x/", "Disallow: /e$")
  answer <- function(path, reader) {
    own_answer(txt, path, "b", "google", reader)
  }
  # ChatGPT-User obeys `OAI-SearchBot` groups, GoogleAgent-URLContext those of
  # `Google-Extended`; Claude-User writes a query's `/` as `%2F`.
  expect_identical(answer("/e", "chatgpt"), "allow NA")
  expect_identical(answer("/e", "gemini"), "allow NA")
  expect_identical(answer("/e", "claude"), "disallow 7")
  expect_match(yandex_names_rows(txt, "rule_end_anchor_query")$message,
               fixed = TRUE, paste0(
    "This holds for 'Claude-User' and 'b', but not for 'ChatGPT-User' and ",
    "'GoogleAgent-URLContext': the package's matchers for them give another ",
    "result."
  ))
  expect_identical(answer("/c?q=/x/", NULL), "allow 6")
  expect_identical(answer("/c?q=/x/", "claude"), "disallow 5")
  expect_match(yandex_names_rows(txt, "allow_reopens_through_query")$message,
               "This holds for 'b', but not for 'ChatGPT-User', 'Claude-User'",
               fixed = TRUE)
  # The group it does obey keeps its row, and so does the split's own sentence.
  own <- yandex_names_body("User-agent: ChatGPT-User",
                           "User-agent: OAI-SearchBot", "Disallow: /e$")
  expect_match(yandex_names_rows(own, "rule_end_anchor_query")$message,
               "every crawler the group names: 'ChatGPT-User' and 'OAI-Sea",
               fixed = TRUE)
  split <- yandex_names_rows(body("Disallow: /x/"), "rule_slash_split")$message
  expect_match(split, fixed = TRUE, paste(
    "This holds for 'b', but not for 'ChatGPT-User', 'Claude-User' and",
    "'GoogleAgent-URLContext'"
  ))
  expect_match(split, "Claude-User, Anthropic's fetcher", fixed = TRUE)
})

test_that("an empty Disallow's row says whom the group's rules are for", {
  code <- "allow_all_disallow"
  txt <- yandex_names_body("User-agent: *", "Disallow: /x", "",
                           "User-agent: ChatGPT-User", "User-agent: a",
                           "Disallow:", "", "User-agent: YandexBot/4.0",
                           "Disallow:", "", "User-agent: b", "Disallow:")
  rows <- yandex_names_rows(txt, code)
  expect_identical(rows$line, c(6L, 9L, 12L))
  follow <- "The crawlers this group names follow it, merged with any other"
  expect_identical(grepl(follow, rows$message, fixed = TRUE),
                   c(TRUE, FALSE, TRUE))
  expect_match(rows$message[[1L]], fixed = TRUE, paste(
    "`User-agent: *` group. This holds for 'a', but not for 'ChatGPT-User':",
    "the package's matcher for it gives another result."
  ))
  # `YandexBot/4.0` is no name of YandexBot's to Yandex's matcher.
  expect_identical(own_answer(txt, "/x", "YandexBot", "yandex"), "disallow 2")
  expect_no_match(rows$message[[3L]], "another result", fixed = TRUE)
})

test_that("Claude-User keeps the rows on rules that end in a slash", {
  # Its reader takes the slash off `/x/`, which `/x/` then does not match. The
  # rule still matches every path below.
  txt <- yandex_names_body("User-agent: Claude-User", "User-agent: GPTBot",
                           "Disallow: /x", "Disallow: /x/", "Disallow: /xy/")
  expect_identical(own_answer(txt, "/x/a", reader = "claude"),
                   "disallow 4")
  rows <- yandex_names_rows(txt, c("rule_slash_pair", "rule_prefix_sibling"))
  expect_identical(rows$code, c("rule_slash_pair", "rule_prefix_sibling"))
  for (message in rows$message) {
    expect_match(message, fixed = TRUE, paste(
      "This holds for every crawler the group names: 'Claude-User' and",
      "'GPTBot'."
    ))
  }
})

test_that("a slash rule for Claude-User alone gets no row of its own", {
  # Claude-User may fetch `/x/` too, so only the row with its sentence stays.
  # Yandex's matcher does not read line 6 of the second file.
  own <- c("User-agent: Claude-User", "Disallow: /y/", "")
  for (rest in list(c("User-agent: Claude-User/1.0", "Disallow: /x/"),
                    c("User-agent: Claude-User", "User-agent: YandexBot",
                      "Disallow /x/"))) {
    txt <- yandex_names_body(own, rest)
    expect_identical(own_answer(txt, "/x/", reader = "claude"), "allow NA")
    row <- yandex_names_rows(txt, "rule_slash_split")
    expect_identical(row$line, 1L)
    expect_match(row$message, paste("Claude-User may fetch '/y/'. It reads",
                                    "the file's other Disallows that end in",
                                    "'/' the same way."), fixed = TRUE)
  }
  expect_identical(yandex_names_answer(txt, "/x/", "YandexBot"), "allow NA")
  # Another crawler of the group keeps the row.
  txt <- yandex_names_body(own, "User-agent: Claude-User", "User-agent: a",
                           "Disallow: /x/")
  expect_identical(yandex_names_rows(txt, "rule_slash_split")$line, c(1L, 4L))
})

test_that("two names one matcher reads alike are left out one by one", {
  # Yandex's matcher answers for `Yandex` as for YandexBot, which does not get
  # line 2. The row names it for `Yandex` only.
  txt <- yandex_names_body("User-agent: Yandex", "Disallow: /x", "",
                           "User-agent: a", "User-agent: YandexBot",
                           "Disallow: /x", "", "User-agent: Yandex",
                           "User-agent: YandexBot", "User-agent: a",
                           "Disallow: /x/")
  message <- yandex_names_rows(txt, "rule_slash_pair")$message
  expect_match(message, "^The Disallow on line 6 has '/x' and this one '/x/'")
  expect_match(message, fixed = TRUE,
               "This holds for 'YandexBot' and 'a', but not for 'Yandex'")
  # The Allow keeps the query open for `Yandex` on Google's reading alone, so
  # the added line closes it for all three.
  txt <- yandex_names_body("User-agent: Yandex", "User-agent: YandexBot",
                           "User-agent: a", "Disallow: /x$", "",
                           "User-agent: Yandex", "Allow: /x?")
  added <- yandex_names_body("User-agent: Yandex", "User-agent: YandexBot",
                             "User-agent: a", "Disallow: /x$",
                             "Disallow: /x?", "", "User-agent: Yandex",
                             "Allow: /x?")
  expect_identical(own_answer(added, "/x?x=1", "YandexBot", "yandex"),
                   "disallow 5")
  message <- yandex_names_rows(txt, "rule_end_anchor_query")$message
  expect_match(message, fixed = TRUE,
               "add 'Disallow: /x?' to the group. This holds for every crawler")
  expect_no_match(message, "keeps the query open", fixed = TRUE)
})

test_that("a crawler that gets some of its groups keeps its wildcard rows", {
  # Bing's matcher reads line 1 as no User-agent line, so Bingbot has line 5
  # alone. It still does not follow `*`.
  txt <- yandex_names_body("UserAgent: bingbot", "Disallow: /", "",
                           "User-agent: bingbot", "Disallow: /b", "",
                           "User-agent: *", "Disallow: /c", "Allow: /c/d")
  expect_identical(own_answer(txt, "/c", "bingbot", "bing"), "allow NA")
  rows <- yandex_names_rows(txt, inheritance_codes)
  expect_identical(rows$code, c("wildcard_disallows_not_inherited",
                                "wildcard_rules_not_inherited"))
  expect_identical(rows$line, c(4L, 4L))
  expect_match(rows$message, "^bingbot obeys only this group")
  # Line 2, which it does not have, is no full block for it.
  expect_no_match(rows$message[[2L]], "full|every path")
})

test_that("a repeated group is judged by the groups up to its own line", {
  # Bing's matcher reads line 8 as no User-agent line, so Bingbot does not get
  # line 9. It gets the two groups above whole.
  txt <- yandex_names_body("User-agent: bingbot", "Disallow: /a", "",
                           "User-agent: bingbot", "User-agent: q",
                           "Disallow: /b", "User-agent: w",
                           "UserAgent: bingbot", "Disallow: /k", "",
                           "User-agent: bingbot", "Disallow: /m")
  expect_identical(own_answer(txt, "/b", "bingbot", "bing"), "disallow 6")
  expect_identical(own_answer(txt, "/k", "bingbot", "bing"), "allow NA")
  rows <- yandex_names_rows(txt, "user_agent_repeated_group")
  apart <- "On Bing, Bingbot does not follow every one of these groups"
  expect_identical(grepl(apart, rows$message, fixed = TRUE), rows$line > 4L)
  expect_true(all(c(4L, 11L) %in% rows$line))
})

test_that("a rule that a crawler's reader does not read is none of its own", {
  # Google's matcher reads both spellings as `Disallow: /`, Yandex's neither.
  for (rule in c("Disallow /", "Disalow: /")) {
    txt <- yandex_names_body("User-agent: YandexBot", rule, "",
                             "User-agent: *", "Disallow: /c", "Allow: /d")
    expect_identical(yandex_names_answer(txt, "/z", "YandexBot"), "allow NA")
    rows <- yandex_names_rows(txt, inheritance_codes)
    expect_identical(rows$code, c("wildcard_disallows_not_inherited",
                                  "wildcard_rules_not_inherited"))
    expect_match(rows$message, "^YandexBot obeys only this group, so th")
    expect_no_match(rows$message, "holds no Disallow", fixed = TRUE)
    google <- yandex_names_rows(sub("YandexBot", "a", txt, fixed = TRUE),
                                inheritance_codes)
    expect_match(google$message, "which disallows `/`", fixed = TRUE)
  }
})

test_that("a group a crawler's reader passes over is still told about", {
  # The wildcard row stands on line 4 and does not name line 1.
  for (name in c("bingbot", "YandexBot")) {
    txt <- yandex_names_body(paste("UserAgent:", name), "Disallow: /private/",
                             "", paste("User-agent:", name), "Disallow: /b",
                             "", "User-agent: *", "Disallow: /c")
    engine <- c(bingbot = "bing", YandexBot = "yandex")[[name]]
    expect_identical(own_answer(txt, "/private/", name, engine), "allow NA")
    rows <- yandex_names_rows(txt, c("user_agent_repeated_group",
                                     "wildcard_disallows_not_inherited"))
    expect_identical(rows$line, c(4L, 4L))
    expect_match(rows$message[[1L]], "Google merges these groups",
                 fixed = TRUE)
  }
})

test_that("finding the groups passed over takes time in line with the file", {
  n <- 8000L
  agents <- data.frame(key = "bingbot", group = seq_len(n + 1L))
  rules <- data.frame(line = seq_len(2L * n + 1L),
                      group = c(rep(seq_len(n), each = 2L), n + 1L))
  taken <- system.time({
    out <- wildcard_passed_over(agents, rules,
                                list(bingbot = seq(1L, 2L * n, by = 2L)),
                                list(bingbot = seq(2L, 2L * n, by = 2L)))
  })[["user.self"]]
  expect_identical(out, rep(c(TRUE, FALSE), c(n, 1L)))
  # Some 0.02 s; one search in every line for each group took 3 s.
  expect_lt(taken, 1)
})

test_that("a line an Allow keeps open on Google closes the query on Yandex", {
  allow <- "Allow: /*?*=*"
  add <- "add 'Disallow: /xab?' to the group."
  closed <- function(txt, at) {
    lines <- strsplit(txt, "\n", fixed = TRUE)[[1L]]
    added <- yandex_names_body(append(lines, "Disallow: /xab?", at))
    expect_identical(own_answer(added, "/xab?x=1", "a", "google"),
                     paste("allow", at + 2L))
    expect_identical(yandex_names_answer(added, "/xab?x=1", "YandexBot"),
                     paste("disallow", at + 1L))
  }
  message <- function(txt) {
    yandex_names_rows(txt, "rule_end_anchor_query")$message
  }
  both <- yandex_names_body("User-agent: YandexBot", "User-agent: a",
                            "Disallow: /xab$", allow)
  closed(both, 3L)
  expect_match(message(both), fixed = TRUE, paste0(
    "'Allow: /*?*=*' on line 4 keeps the query open, so a 'Disallow: /xab?' ",
    "would not block it for 'a'. To block the path with every query except ",
    "those an Allow still opens, ", add, " This holds for every crawler"
  ))
  # For YandexBot alone there is no such Allow, and for `a` alone no line.
  one <- sub("User-agent: a\n", "", both, fixed = TRUE)
  expect_match(message(one), add, fixed = TRUE)
  expect_no_match(message(one), "keeps the query open", fixed = TRUE)
  other <- sub("User-agent: YandexBot\n", "", both, fixed = TRUE)
  expect_match(message(other), "would not block it.$")
  # With an Allow each, YandexBot's is the one that does not hold.
  each <- yandex_names_body("User-agent: YandexBot", "User-agent: a",
                            "Disallow: /xab$", "", "User-agent: YandexBot",
                            allow, "", "User-agent: a", "Allow: /xab?x")
  expect_match(message(each), "line 9 keeps the query open.* for 'a'[.] To")
  expect_match(message(each), add, fixed = TRUE)
  # Under `*` no line names Yandex's crawlers, so the row leaves them out.
  star <- yandex_names_body("User-agent: *", "Disallow: /xab$", allow)
  expect_match(message(star), "This does not hold for Yandex's crawlers",
               fixed = TRUE)
})

test_that("a path that an empty `*` Disallow opens is not reopened", {
  # Yandex's matcher lets line 3 win over line 2, so `*` blocks nothing.
  txt <- yandex_names_body("User-agent: *", "Disallow: /", "Disallow:", "",
                           "User-agent: YandexAdditional", "Allow: /$",
                           "Disallow: /")
  code <- "allow_reopens_wildcard_disallow"
  expect_identical(yandex_names_answer(txt, "/", "other"), "allow 3")
  expect_identical(nrow(yandex_names_rows(txt, code)), 0L)
  full <- sub("Disallow:\n", "", txt, fixed = TRUE)
  expect_identical(nrow(yandex_names_rows(full, code)), 1L)
})

test_that("an Allow that opens a URL for nobody gets no row", {
  code <- "rule_slash_split"
  body <- function(...) {
    yandex_names_body(..., "User-agent: Claude-User", "Disallow: /x",
                      "Allow: /x/")
  }
  # Yandex's matcher ends YandexBot's group at the blank line, and Claude-User
  # asks for `/x`.
  txt <- body("User-agent: YandexBot", "")
  expect_identical(yandex_names_answer(txt, "/x/", "YandexBot"), "allow NA")
  expect_identical(own_answer(txt, "/x/", reader = "claude"),
                   "disallow 4")
  # Only what Claude-User makes of it is said.
  only <- "^Claude-User, .* so this Allow does not open '/x/' for it[.]$"
  expect_match(yandex_names_rows(txt, code)$message, only)
  expect_match(yandex_names_rows(body("User-agent: a", "User-agent: YandexBot",
                                      ""), code)$message,
               "This holds for 'a', but not for", fixed = TRUE)
  # A group that names Claude-User alone.
  txt <- body()
  expect_identical(own_answer(txt, "/x/", reader = "claude"), "disallow 2")
  expect_match(yandex_names_rows(txt, code)$message, only)
  # After a byte that is no UTF-8 no row speaks of Claude-User, so one about its
  # Disallow would say that it blocks `/x/` for it.
  odd <- function(name) {
    c(as.raw(c(0x23, 0xff, 0x0a)),
      charToRaw(paste0("User-agent: ", name, "\nDisallow: /x/\n")))
  }
  answer <- robots_evaluate_text_v1(odd("Claude-User"),
                                    "https://example.com/x/",
                                    reader = "claude")$results
  expect_identical(answer$url_decision, "allow")
  expect_identical(nrow(yandex_names_rows(odd("Claude-User"), code)), 0L)
  expect_identical(nrow(yandex_names_rows(odd("a"), code)), 1L)
})

test_that("a row's list of names always shows the crawlers behind `*`", {
  star <- c("Bingbot", "Yandex's crawlers that follow `*`")
  expect_identical(quoted_names(letters[1:4]), "'a', 'b', 'c' and 'd'")
  expect_identical(quoted_names(letters[1:6]),
                   "'a', 'b', 'c', 'd', 'e' and 1 more")
  expect_identical(quoted_names(letters[1:6], star), paste(
    "'a', 'b', 'c', Bingbot, Yandex's crawlers that follow `*` and 3 more"
  ))
  expect_identical(quoted_names(character(), star[[1L]]), "Bingbot")
})

test_that("a rule that can match a path is never left out of its question", {
  # Each reader's own matcher, asked with all of the crawler's rules, and
  # through own_decided(), with those own_question_rules() picks.
  value <- c("/", "/a", "/a*", "*b", "/%61", "/%C3%A9", "/%c3%a9", "/\u00e9",
             "/a$", "/*a$", "/A", "/a%2fb", "/a%2Fb", "/a/b", "a", "/a?b=/c",
             "/a+b", "/a%2bb", "/a b", "/a%", "/~a", "/%7Ea", "/a.b", "*$", "")
  path <- c("/", "/a", "/a/b", "/a%2Fb", "/a%2fb", "/%61", "/%C3%A9", "/%c3%a9",
            "/A", "/a?b=/c", "/a+b", "/a%2Bb", "/a%20b", "/~a", "/%7Ea", "/a.b",
            "/xb", "/a%")
  asked <- 0L
  for (reader in c("bing", "yandex")) {
    token <- c(bing = "bingbot", yandex = "YandexBot")[[reader]]
    for (k in seq_along(value)) {
      txt <- yandex_names_body(paste("User-agent:", token),
                               paste("Disallow:", value[[k]]), "Allow: /a/")
      table <- own_document(txt)$own$named
      found <- own_decided(table, data.frame(
        finding = seq_along(path), path = path, reads = 1L, alone = FALSE,
        added = ""
      ), rep(NA_integer_, length(path)), Inf)
      whole <- robots_evaluate_text_v1(
        txt, paste0("https://example.com", path), token, reader, reader,
        url_normalization = "none"
      )$results
      expect_identical(ifelse(found$allowed, "allow", "disallow"),
                       whole$url_decision, label = paste(reader, value[[k]]))
      line <- table$rules$line[found$rule]
      expect_identical(line, whole$matched_line,
                       label = paste(reader, value[[k]]))
      asked <- asked + sum(!is.na(line))
    }
  }
  expect_gt(asked, 100L)
})

test_that("every check says how it knows for whom its rows hold", {
  # design/validator-own-matchers.md, "Which rows". A new check goes in here.
  step <- names(own_path_rules)
  table <- c("wildcard_disallows_not_inherited", "wildcard_rules_not_inherited",
             "allow_reopens_wildcard_disallow", "user_agent_repeated_group")
  every_matcher <- c(
    "duplicate_rule", "disallow_tied_by_allow", "disallow_tied_for_some",
    "allow_opens_for_some", "allow_index_opens_folder",
    "rule_wildcard_length_split", "empty_disallow_with_full_block",
    "user_agent_joined_across_directive", "user_agent_joined_across_blank",
    "user_agent_groups_same_rules", "rule_regular_expression",
    "search_crawlers_blocked", "ai_answers_blocked_training_open"
  )
  # About the text of the file, or a test of one crawler.
  none <- c(
    "user_agent_cut", "directive_in_value", "user_agent_near_miss",
    "user_agent_product_name", "ai_training_token_near_miss",
    "ai_training_token_stacked", "ai_training_group_extra_line",
    "ai_training_preference", "user_agent_duplicate_in_group",
    "named_group_not_obeyed", "wildcard_group_not_obeyed",
    "agent_family_partial", "query_slash_encoded",
    "rule_query_parameter_position", "rule_query_crawl_not_index",
    "rule_star_led_pattern", "cloudflare_managed_text"
  )
  expect_setequal(unlist(lapply(validation_checks, `[[`, "codes")),
                  c(step, table, every_matcher, none))
})

test_that("no row says `/` is blocked where an empty Disallow wins (#260)", {
  code <- "wildcard_rules_not_inherited"
  blocks <- "which disallows `/`"
  rows <- function(...) {
    d <- robots_validate_text(paste0(c(...), "\n", collapse = ""))$diagnostics
    d$message[d$code == code]
  }
  open <- function(lines, token, reader) {
    robots_evaluate_text_v1(paste0(lines, "\n", collapse = ""),
                            "https://example.com/zz", token, reader,
                            reader)$results$url_decision
  }
  star <- c("User-agent: *", "Allow: /x?", "")
  for (block in c("Disallow: /", "Disallow: /*")) {
    for (group in list(c(block, "Disallow:"), c("Disallow:", block))) {
      txt <- c(star, "User-agent: YandexImages", "User-agent: OtherBot", group)
      expect_identical(open(txt, "YandexImages", "yandex"), "allow")
      expect_identical(open(txt, "OtherBot", "google"), "disallow")
      message <- rows(txt)
      expect_length(message, 2L)
      yandex <- grepl("^YandexImages obeys only this group, so", message)
      expect_identical(sum(yandex), 1L)
      expect_no_match(message[yandex], blocks, fixed = TRUE)
      expect_match(message[!yandex], paste0("OtherBot obeys only this group, ",
                                            blocks), fixed = TRUE)
    }
  }
  # Without the empty Disallow the site is closed to both.
  message <- rows(star, "User-agent: YandexImages", "User-agent: OtherBot",
                  "Disallow: /")
  expect_length(message, 1L)
  expect_match(message, blocks, fixed = TRUE)
})
