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
  star <- c("User-agent: *", "Disallow: /b")
  few <- yandex_names_body(star, "User-agent: Yandexa", "Allow: /b")
  named <- yandex_names_body(star, paste0("User-agent: Yandex", letters),
                             "Allow: /b")
  blank <- yandex_names_body(star, "User-agent: Yandexa", "Allow: /b",
                             character(500), paste("#", strrep("x", 1e4)))
  long <- yandex_names_body(star, "User-agent: Yandexa",
                            paste0("Allow: /b", strrep("*", 1991)))
  asked <- lapply(c(few, named, blank, long), function(txt) {
    doc <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)
    # Paths the crawler's Allow reopens: no row only where one is not asked.
    found <- reader_reopens(
      doc, yandex_named_crawlers(doc$bytes, doc$groups), "yandex",
      rep("yandexa", 30L), as.list(paste0("/b", 10:39)), rep(2L, 30L),
      most = 301
    )
    expect_equal(attr(found, "asked"), nrow(found))
    list(past = 30L - nrow(found),
         cost = yandex_claim_costs(doc, yandex_claims(
           c("/b", "/b"), TRUE, added = c("", "Allow: /b")
         )))
  })
  expect_identical(vapply(asked, `[[`, 1L, "past"), c(0L, 22L, 0L, 30L))
  expect_equal(vapply(asked, function(x) x$cost[[1L]], 1),
               c(10, 35, 10, 1012 + 1990 * 2 / 25))
  expect_gt(asked[[2L]]$cost[[2L]], 10 * 29)
  expect_gt(asked[[3L]]$cost[[2L]], 1000)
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
  txt <- yandex_names_body("User-agent: *", "Disallow: /b",
                           "User-agent: YandexA", "Allow: /b")
  doc <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)
  crawlers <- yandex_named_crawlers(doc$bytes, doc$groups)
  asked <- function(paths, most) {
    n <- length(paths)
    found <- reader_reopens(doc, crawlers, "yandex", rep("yandexa", n), paths,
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
  txt <- yandex_names_body("User-agent: *", "Disallow: /a", "Disallow: /b",
                           "Allow: /c", "User-agent: *", "Allow: /dd")
  doc <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)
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
  expect_identical(nrow(yandex_names_rows(txt, code)), 0L)
  txt <- sub("UserAgent", "User-agent", txt, fixed = TRUE)
  expect_identical(yandex_names_answer(txt, "/a", "YandexAdditional"),
                   "disallow 2")
  expect_gt(nrow(yandex_names_rows(txt, code)), 0L)
})

test_that("changed files are read in batches, with the same answers", {
  txt <- yandex_names_body("User-agent: YandexBot", "Disallow: /a$",
                           "Disallow: /b", "Allow: /b/c")
  doc <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)
  claims <- yandex_claims(
    path = c("/a?x", "/a", "/a?x", "/b/c", "/b/c", "/b", "/b"),
    allowed = c(TRUE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
    line = c(NA, 2L, NA, 4L, 3L, 3L, 2L),
    added = c("", "", "Disallow: /a?", "", "", "", ""), after = 2L,
    without = list(integer(), integer(), integer(), integer(), 4L, integer(),
                   3L)
  )
  hold <- c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE)
  expect_identical(yandex_claims_hold(doc, "YandexBot", claims), hold)
  expect_identical(yandex_claims_hold(doc, "YandexBot", claims, most = 1), hold)
  expect_identical(yandex_claims_hold(doc, "YandexBot", claims, most = 150),
                   hold)
  # The last file of a batch may take it past the limit, no more.
  seen <- new.env()
  twice <- function(at) {
    seen$calls <- c(seen$calls, list(at))
    2L * at
  }
  expect_identical(in_batches(c(6, 0, 6, 6, 20, 1), twice, most = 10),
                   2L * 1:6)
  expect_identical(seen$calls, list(1:2, 3:4, 5:6))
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
  doc <- function(txt) {
    validation_document(charToRaw(txt), charToRaw(txt), FALSE)
  }
  agrees <- function(txt, line) {
    wildcard_reopened_on_yandex(
      list(list(crawler = "bingbot")),
      data.frame(path = "/ab/c", allow_line = line, star_line = 7L),
      function(...) {
        reader_reopens(doc(txt), yandex_named_crawlers(raw(), doc(txt)$groups),
                       ...)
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
  expect_identical(nrow(yandex_names_rows(txt, code)), 0L)
})

test_that("a line Yandex's matcher ends a group at takes the path rows", {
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
        # That row is about each crawler by itself; the others are the group's.
        expect_identical(nrow(rows), as.integer(reopens), label = label)
        expect_no_match(rows$message, name, fixed = TRUE)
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
    txt <- yandex_names_body(...)
    doc <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)
    list(doc = doc,
         crawlers = yandex_named_crawlers(doc$bytes, doc$groups, most = most))
  }
  none <- read("User-agent: Googlebot", "Disallow: /x$")$crawlers
  expect_identical(nrow(none), 0L)
  lines <- c("User-agent: Yandex", "User-agent: YandexBot",
             "User-agent: YandexImages", "Disallow: /a", "",
             "User-agent: YandexImages", "", "User-agent: YandexMedia",
             "Disallow: /b")
  found <- read(lines)$crawlers
  expect_identical(found$key, c("yandex", "yandexbot", "yandeximages",
                                "yandexmedia"))
  expect_identical(found$token, c("YandexBot", "YandexBot", "yandeximages",
                                  "yandexmedia"))
  # YandexImages has the first group and an empty one; YandexMedia's group is
  # one with it for Google only, and its rules are the same.
  expect_identical(found$reads, c(1L, 1L, 2L, 3L))
  expect_identical(found$apart, c(FALSE, FALSE, TRUE, FALSE))
  # A line its matcher does not read as User-agent takes no rule from the
  # group, and names no crawler; a rule it does not read tells nothing.
  apart <- function(...) read(...)$crawlers$apart
  expect_false(apart("User-agent: YandexBot", "UserAgent: foo", "Disallow: /a"))
  expect_false(apart("User-agent: YandexBot", "Disalow: /a", "Disallow: /b"))
  expect_true(apart("UserAgent: YandexBot", "Disallow: /a", "",
                    "User-agent: *", "Disallow: /b"))
  expect_true(apart("User-agent: YandexBot", "Disallow: /a", "",
                    "UserAgent: other", "Disallow: /b"))
  # The first two names are asked about; the rest are taken to be apart.
  short <- read(lines, most = 14)
  expect_identical(short$crawlers$reads, c(1L, 1L, 2L, 0L))
  expect_identical(short$crawlers$apart, c(FALSE, FALSE, TRUE, TRUE))

  # From one past the cost, or of a crawler not asked about, on, no finding is
  # settled.
  held <- function(group, ...) {
    yandex_findings_hold(short$doc, short$crawlers, group,
                         yandex_claims(rep("/a", length(group)), ...))
  }
  expect_identical(held(c(1L, 1L), FALSE, 4L), c(TRUE, TRUE))
  expect_identical(held(c(1L, 1L), FALSE, 4L, finding = c(1L, 1L)),
                   c(TRUE, TRUE))
  expect_identical(held(c(1L, 2L, 1L), FALSE, 4L), c(TRUE, NA, NA))
  # With no limit every crawler is asked.
  every <- read(lines, most = Inf)
  expect_identical(
    yandex_findings_hold(every$doc, every$crawlers, c(2L, 2L),
                         yandex_claims(c("/b", "/a"), FALSE,
                                       keys = list("yandexmedia")), most = Inf),
    c(TRUE, FALSE)
  )
  cost <- yandex_claim_costs(short$doc, yandex_claims("/a", FALSE))
  # Two sets of groups are asked about for each finding.
  expect_identical(
    yandex_findings_hold(short$doc, short$crawlers, c(1L, 1L),
                         yandex_claims(c("/a", "/a"), FALSE), most = 2 * cost),
    c(TRUE, NA)
  )
  # A claim of one crawler is not asked of another.
  only <- function(key) {
    yandex_findings_hold(short$doc, short$crawlers, 1L,
                         yandex_claims("/a", TRUE, keys = list(key)))
  }
  expect_identical(vapply(c("googlebot", "yandexbot"), only, NA,
                          USE.NAMES = FALSE), c(TRUE, FALSE))
})

test_that("a claim's line moves with a line put in above it", {
  txt <- yandex_names_body("User-agent: YandexBot", "Disallow: /x$",
                           "Allow: /x?x")
  doc <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)
  holds <- function(line, after) {
    yandex_claims_hold(doc, "YandexBot", yandex_claims(
      "/x?x=1", TRUE, line, added = "Disallow: /x?", after = after
    ))
  }
  expect_true(holds(3L, 2L))
  expect_true(holds(3L, 3L))
  expect_false(holds(2L, 2L))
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

test_that("a check ends at the first finding Yandex's matcher is not asked", {
  stops <- function(check, ...) {
    txt <- yandex_names_body("User-agent: YandexBot", ...)
    groups <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)$groups
    out <- check(groups, yandex_holds = function(group, ...) {
      c(TRUE, NA, NA)[seq_along(group)]
    })
    c(attr(out, "stopped")$found, attr(out, "stopped")$checked)
  }
  expect_identical(stops(slash_split_diagnostics, "Disallow: /a/",
                         "Disallow: /b/", "Disallow: /c/"), c(3L, 1L))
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
  render <- function(...) stops(render_resource_diagnostics, ...)
  expect_identical(render("Disallow: /*.css", "", "User-agent: a",
                          "Disallow: /*.js", "", "User-agent: b",
                          "Disallow: /*.json"), c(3L, 1L))
  given <- function(second, held) {
    txt <- yandex_names_body("User-agent: a", "Disallow: /*.css", "",
                             "User-agent: b", "Disallow: /*.js", "",
                             paste("User-agent:", second), "Disallow: /*.json")
    groups <- validation_document(charToRaw(txt), charToRaw(txt), FALSE)$groups
    render_resource_given(slash_groups(groups), 1:3, 1:3, as.list(1:3),
                          c("/x.css", "/x.js", "/x.json"), function(...) held)
  }
  expect_identical(given("b", c(TRUE, TRUE, NA)), c(TRUE, NA, NA))
  expect_identical(given("a", c(TRUE, TRUE, NA)), rep(NA, 3L))
  expect_identical(given("a", c(TRUE, TRUE, FALSE)), c(FALSE, TRUE, FALSE))
  expect_identical(yandex_checked(5L, c(2L, 4L, 5L), c(TRUE, FALSE, NA)), 4L)
  expect_identical(yandex_checked(5L, c(2L, 4L), c(TRUE, FALSE)), 5L)
})

test_that("a file past the budget says so, and one read in full does not", {
  n <- 700L
  txt <- yandex_names_body("User-agent: YandexBot",
                           sprintf("Disallow: /*/%d*x$", seq_len(n)))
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
