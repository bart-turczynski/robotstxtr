# rule_wildcard_length_split: an Allow and a Disallow of one group that
# Google's and Bing's matchers rank one way and Yandex's the other. Google's
# matcher counts each `*` and a final `$` in a rule's length (src/robots.cc,
# `pattern.length()`); the Bing Webmaster Tools tester agrees on `*`, and the
# Yandex Webmaster tester counts neither (both probed 2026-07-12 to
# 2026-07-17, tests/spec/compliance.jsonl). The package's RFC 9309 matcher
# counts literal octets only by default; RFC 9309 section 2.2.2 is silent.

skip_on_cran()

length_rows <- function(txt, ...) {
  d <- robots_validate_text(txt, ...)$diagnostics
  d[d$code == "rule_wildcard_length_split", , drop = FALSE]
}

length_body <- function(...) {
  paste0(paste(c(...), collapse = "\n"), "\n")
}

# What each reader decides for the path a row's message names: Google's and
# the RFC 9309 matchers as `token`, Bing's as Bingbot and Yandex's as
# YandexBot. NA where the reader decides by neither line the message names.
reader_answers <- function(txt, message, token = "examplebot") {
  path <- sub("^Readers disagree on the path '([^']*)'.*$", "\\1", message)
  lines <- as.integer(regmatches(message, gregexpr("(?<=line )[0-9]+",
                                                   message, perl = TRUE))[[1L]])
  as <- c(google = token, bing = "bingbot", yandex = "YandexBot",
          rfc9309 = token)
  vapply(names(as), function(reader) {
    found <- robots_evaluate_text_v1(txt, paste0("https://example.com", path),
                                     as[[reader]], reader, reader)$results
    if (found$matched_line %in% lines) found$url_decision else NA_character_
  }, "")
}

# The readers a message says allow the path, and those it says block it.
named_sides <- function(message) {
  first <- sub("^[^:]*: ", "", sub("\\. Google and Bing count.*$", "",
                                   message))
  parts <- strsplit(first, ", and ", fixed = TRUE)[[1L]]
  side <- function(part) {
    who <- c(google = "Google's", bing = "Bing", yandex = "Yandex",
             rfc9309 = "RFC 9309")
    names(who)[vapply(who, grepl, NA, x = sub(" (allow|block).*$", "", part),
                      fixed = TRUE)]
  }
  allows <- grepl(" allows? it ", parts)
  list(allow = sort(unlist(lapply(parts[allows], side))),
       block = sort(unlist(lapply(parts[!allows], side))))
}

expect_sides_match <- function(txt, message, token = "examplebot") {
  answers <- reader_answers(txt, message, token)
  sides <- named_sides(message)
  answers <- answers[!is.na(answers)]
  expect_identical(sides$allow, sort(names(answers)[answers == "allow"]))
  expect_identical(sides$block, sort(names(answers)[answers == "disallow"]))
}

test_that("a wildcard that outranks an Allow only by its length gets a row", {
  files <- list(
    length_body("User-agent: *", "Allow: /", "Disallow: /*"),
    length_body("User-agent: *", "Allow: /a", "Disallow: /a*"),
    length_body("User-agent: *", "Allow: /a/*", "Disallow: */a/*"),
    length_body("User-agent: *", "Allow: /", "Disallow: *b*")
  )
  for (txt in files) {
    rows <- length_rows(txt)
    expect_identical(nrow(rows), 1L, label = txt)
    expect_identical(rows$line, 3L)
    expect_identical(rows$severity, "warning")
    expect_identical(rows$directive, "disallow")
    expect_match(rows$message, "this Disallow (line 3, ", fixed = TRUE)
    expect_match(rows$message, "by the Allow on line 2 (", fixed = TRUE)
    expect_match(rows$message, paste0(
      "Google's matcher and the package's Bing matcher block it by this ",
      "Disallow"
    ), fixed = TRUE)
    expect_match(rows$message, paste0(
      "the package's Yandex and RFC 9309 matchers allow it by the Allow"
    ), fixed = TRUE)
    expect_sides_match(txt, rows$message)
  }
})

test_that("a final `$` that outranks an Allow by its length gets a row", {
  txt <- length_body("User-agent: *", "Allow: /p", "Disallow: /p$")
  rows <- length_rows(txt)
  expect_identical(rows$line, 3L)
  expect_match(rows$message, "on the path '/p':", fixed = TRUE)
  expect_sides_match(txt, rows$message)
})

test_that("an Allow that outranks a Disallow only by its `*` gets a row", {
  txt <- length_body("User-agent: *", "Disallow: /page", "Allow: /pag*")
  rows <- length_rows(txt)
  expect_identical(rows$line, 2L)
  expect_match(rows$message, paste0(
    "Readers disagree on the path '/page': Google's matcher and the ",
    "package's Bing matcher allow it by the Allow on line 3 ('/pag*'), and ",
    "the package's Yandex and RFC 9309 matchers block it by this Disallow ",
    "(line 2, '/page')."
  ), fixed = TRUE)
  expect_sides_match(txt, rows$message)
})

test_that("a folder and an Allow of a file type get a row (#211)", {
  # The Allow counts at least as long as the Disallow on Google and Bing, and
  # shorter on Yandex and the RFC 9309 matcher.
  files <- list(
    list("Disallow: /shop/", "Allow: /*.pdf$", "/shop/x.pdf"),
    list("Disallow: /cache/", "Allow: /*.css*", "/cache/x.css"),
    # Written without its last `/`, with a `*` after it, and under an Allow
    # that starts with a part of its name.
    list("Disallow: /cgi-bin", "Allow: /*/*.css", "/cgi-bin/x/x.css"),
    list("Disallow: /archive/*", "Allow: /*?page=1$", "/archive/x?page=1"),
    list("Disallow: /wp-admin/", "Allow: /wp-*.jpeg", "/wp-admin/x.jpeg"),
    list("Disallow: /searches/", "Allow: *?*source=x*", "/searches/x?source=x")
  )
  for (file in files) {
    txt <- length_body("User-agent: *", file[[1L]], file[[2L]])
    rows <- length_rows(txt)
    expect_identical(rows$line, 2L, label = txt)
    expect_match(rows$message, paste0(
      "Readers disagree on the path '", file[[3L]], "': Google's matcher and ",
      "the package's Bing matcher allow it by the Allow on line 3 ("
    ), fixed = TRUE)
    expect_match(rows$message, paste0(
      "the package's Yandex and RFC 9309 matchers block it by this Disallow ",
      "(line 2, "
    ), fixed = TRUE)
    expect_sides_match(txt, rows$message)
  }
})

test_that("a pair that shares only an unlikely URL gets no row (#211)", {
  # The readers do split on each URL here, but no reader would expect it.
  files <- list(
    list("Disallow: /*/media/oembed", "Allow: /profiles/*.js$",
         "/profiles/media/oembed.js"),
    # A file, a query and one exact URL are no folder.
    list("Disallow: /xmlrpc.php", "Allow: /*/*/*.webp",
         "/xmlrpc.php/x/x.webp"),
    list("Disallow: /?s=", "Allow: *.js", "/?s=x.js"),
    list("Disallow: /old/wp-", "Allow: /*/*.css$", "/old/wp-x.css"),
    # Written for `/media/x?gclid=1`.
    list("Disallow: /media/", "Allow: /*gclid", "/media/xgclid")
  )
  for (file in files) {
    txt <- length_body("User-agent: *", file[[1L]], file[[2L]])
    expect_identical(nrow(length_rows(txt)), 0L, label = txt)
    decided <- vapply(c("google", "yandex"), function(reader) {
      robots_evaluate_text_v1(txt, paste0("https://example.com", file[[3L]]),
                              "examplebot", reader, reader)$results$url_decision
    }, "")
    expect_identical(unname(decided), c("allow", "disallow"), label = txt)
  }
})

test_that("canonical message: rule_wildcard_length_split", {
  rows <- length_rows(length_body("User-agent: *", "Allow: /", "Disallow: /*"))
  expect_snapshot(rows$message[[1L]])
})

test_that("pairs every reader ranks alike get no row", {
  files <- list(
    # The Disallow is longer on every reader.
    length_body("User-agent: *", "Allow: /", "Disallow: /a*"),
    # `Allow: /*` ties `Disallow: /*` on every reader, and the Allow wins.
    length_body("User-agent: *", "Allow: /", "Disallow: /*", "Allow: /*"),
    # A longer Allow decides every path the pair shares.
    length_body("User-agent: *", "Allow: /", "Disallow: /*", "Allow: /*$"),
    # No path matches both.
    length_body("User-agent: *", "Allow: /a", "Disallow: /b*"),
    # Two groups for one crawler: the pair is not in one group.
    length_body("User-agent: x", "Allow: /", "", "User-agent: x",
                "Disallow: /*"),
    # Only Google reads an Allow with no colon.
    length_body("User-agent: *", "Allow /", "Disallow: /*"),
    # Plain rules: no `*` or `$` to count.
    length_body("User-agent: *", "Allow: /a", "Disallow: /ab")
  )
  for (txt in files) {
    expect_identical(nrow(length_rows(txt)), 0L, label = txt)
  }
})

test_that("a reader is named only for a group its crawler selects", {
  # Yandex's crawlers select neither a Googlebot group nor a `*` group beside
  # one of their own: no reader then disagrees with Google there.
  files <- list(
    length_body("User-agent: Googlebot", "Allow: /", "Disallow: /*"),
    length_body("User-agent: foo", "User-agent: bar", "Allow: /",
                "Disallow: /*"),
    length_body("User-agent: *", "Allow: /", "Disallow: /*", "",
                "User-agent: Yandex", "Disallow: /private")
  )
  for (txt in files) {
    expect_identical(nrow(length_rows(txt)), 0L, label = txt)
  }
  # A Yandex group: Bing's crawlers take `*`, so Bing's matcher is not named.
  txt <- length_body("User-agent: *", "Disallow: /tmp", "",
                     "User-agent: Yandex", "Allow: /", "Disallow: /*")
  rows <- length_rows(txt)
  expect_identical(rows$line, 6L)
  expect_match(rows$message, paste0(
    "Readers disagree on the path '/': Google's matcher blocks it by this ",
    "Disallow (line 6, '/*'), and the package's Yandex and RFC 9309 matchers ",
    "allow it by the Allow on line 5 ('/')."
  ), fixed = TRUE)
  expect_sides_match(txt, rows$message, "Yandex")
  # Bingbot's own group: Bing's matcher sides with Google.
  txt <- length_body("User-agent: bingbot", "User-agent: Yandex", "Allow: /",
                     "Disallow: /*")
  rows <- length_rows(txt)
  expect_identical(rows$line, 4L)
  expect_match(rows$message, "Google's matcher and the package's Bing matcher",
               fixed = TRUE)
  expect_sides_match(txt, rows$message, "Yandex")
  # A group naming only a value no reader takes as a crawler's name.
  expect_identical(nrow(length_rows(
    length_body("User-agent: foo/1.0 bar", "Allow: /", "Disallow: /*")
  )), 0L)
})

test_that("one row per Disallow, naming its first Allow that splits", {
  txt <- length_body("User-agent: *", "Allow: /a", "Allow: /", "Disallow: /*",
                     "Disallow: /a*")
  rows <- length_rows(txt)
  expect_identical(rows$line, c(4L, 5L))
  # `/a` ties `/*` on Google's count and wins on Yandex's: no split.
  expect_match(rows$message[[1L]], "the Allow on line 3 ('/')", fixed = TRUE)
  expect_match(rows$message[[2L]], "the Allow on line 2 ('/a')", fixed = TRUE)
  for (message in rows$message) {
    expect_sides_match(txt, message)
  }
})

test_that("a body cut at max_bytes is skipped", {
  txt <- length_body("User-agent: *", "Allow: /", "Disallow: /*",
                     "Disallow: /x")
  whole <- validate_document_bytes(charToRaw(txt), "s", "network")
  expect_true("rule_wildcard_length_split" %in% whole$diagnostics$code)
  cut <- validate_document_bytes(charToRaw(txt), "s", "network",
                                 max_bytes = 40L, body_truncated = TRUE)
  d <- cut$diagnostics
  expect_false("rule_wildcard_length_split" %in% d$code)
  expect_match(d$message[d$code == "body_truncated"],
               "an Allow and a Disallow that readers rank apart", fixed = TRUE)
})

test_that("past its work budget the check stops in line order and says so", {
  k <- 1:3
  txt <- paste0("User-agent: *\n",
                paste0("Allow: /p", k, "\nDisallow: /p", k, "*\n",
                       collapse = ""))
  # The first Disallow with a pair pays the RFC 9309 call and rule_readings()
  # (12,500 and 80 a rule of the file) and the round's three calls (25,000
  # and 5 a rule each). Each pays 10.15 to find its pairs among three Allows,
  # 122 for its first pair's paths and reads (50, and a unit a rule for each
  # of Google's crawler and Bing's and Yandex's five, on two paths), and 2,400
  # for its RFC 9309 read: 90,602 for one, 93,134 for two.
  d <- validate_document_bytes(charToRaw(txt), "s", "supplied",
                               budget = 92000)$diagnostics
  expect_identical(d$line[d$code == "rule_wildcard_length_split"], 3L)
  stop <- d$message[d$code == "rule_check_stopped" &
                      grepl("rank apart", d$message, fixed = TRUE)]
  expect_identical(stop, paste0(
    "This file has 3 Disallow rules that readers may rank apart from an ",
    "Allow of the same group, by how they count '*' and a final '$', such ",
    "as '/p2*'. For each one, the validator checks whether the readers ",
    "decide a path differently. This file is too large to check them all ",
    "quickly, so only the first was checked, in line order. The other 2 ",
    "were skipped, and some of them may split the readers that way. Run ",
    "robots_validate_full() to check them all."
  ))
  full <- robots_validate_full(txt)$diagnostics
  expect_identical(full$line[full$code == "rule_wildcard_length_split"],
                   c(3L, 5L, 7L))
  expect_false("rule_check_stopped" %in% full$code)
  # The default budget reads all three.
  expect_identical(length_rows(txt)$line, c(3L, 5L, 7L))
  # Each reader call parses the whole file: a thousand rules of another group
  # cost 95 a rule more, so the first Disallow costs over 185,000.
  other <- paste0("User-agent: other\n",
                  paste0("Disallow: /o", seq_len(1000L), "\n", collapse = ""))
  bytes <- charToRaw(paste0(other, "\n", txt))
  d <- validate_document_bytes(bytes, "s", "supplied",
                               budget = 150000)$diagnostics
  expect_false("rule_wildcard_length_split" %in% d$code)
  stop <- d$message[d$code == "rule_check_stopped" &
                      grepl("rank apart", d$message, fixed = TRUE)]
  expect_match(stop, "so none of them were checked", fixed = TRUE)
})

test_that("a field-name typo Bing's crawlers obey does not silence it", {
  # Bingbot and AdIdxBot obey `Disalow`, which gives them readings of their
  # own; a rule of a group they do not select has none there.
  files <- list(
    length_body("User-agent: *", "Allow: /", "Disallow: /*", "",
                "User-agent: bingbot", "Disalow: /tmp"),
    length_body("User-agent: *", "Disalow: /tmp", "Allow: /", "Disallow: /*")
  )
  lines <- c(3L, 4L)
  for (i in seq_along(files)) {
    rows <- length_rows(files[[i]])
    expect_identical(rows$line, lines[[i]])
    expect_sides_match(files[[i]], rows$message)
  }
})

test_that("a lone `%` is matched by the escape a crawler sends for it", {
  # `*%*` matches `/%25` for Google and Bing, and ties `/` for Yandex and the
  # RFC 9309 matcher, which count one character: the `%` (#126).
  txt <- length_body("User-agent: *", "Allow: /", "Disallow: *%*")
  rows <- length_rows(txt)
  expect_identical(rows$line, 3L)
  expect_match(rows$message, paste0(
    "Readers disagree on the path '/%25': Google's matcher and the package's ",
    "Bing matcher block it by this Disallow (line 3, '*%*'), and the ",
    "package's Yandex and RFC 9309 matchers allow it by the Allow on line 2 ",
    "('/')."
  ), fixed = TRUE)
  expect_sides_match(txt, rows$message)
})

test_that("the default budget covers the RFC 9309 reads and finding pairs", {
  k <- seq_len(400L)
  txt <- paste0("User-agent: *\n", paste0("Allow: /p", k, "?\n", collapse = ""),
                paste0("Disallow: /*.js", k, "$\n", collapse = ""))
  # The first Disallow costs 493,687 with the parses, the RFC 9309 call and
  # the round; each other 330,092, mostly its RFC 9309 read over 801 rules:
  # four fit in 1,500,000.
  d <- robots_validate_text(txt)$diagnostics
  stop <- d$message[d$code == "rule_check_stopped" &
                      grepl("rank apart", d$message, fixed = TRUE)]
  expect_match(stop, "only the first 4 were checked", fixed = TRUE)
  # Pairs are found only for the Disallows reached. Here 300 Allows each pair
  # with all 300 Disallows (601 rules): the first Disallow costs 392,282 with
  # the parses, the call and the round, each other 247,687, so five fit and
  # the sixth is looked at but does not fit; no other is. Only the first
  # settles in that round, as an earlier Disallow decides the others' first
  # paths; a second round (84,015 for its calls) settles two more.
  n <- sprintf("%04d", seq_len(300L))
  big <- paste0("User-agent: *\n",
                paste0("Allow: /a", n, "\n", collapse = ""),
                paste0("Disallow: /a*", n, "\n", collapse = ""))
  seen <- new.env()
  seen$calls <- 0L
  real <- rule_length_allows
  local_mocked_bindings(rule_length_allows = function(...) {
    seen$calls <- seen$calls + 1L
    real(...)
  })
  d <- robots_validate_text(big)$diagnostics
  stop <- d$message[d$code == "rule_check_stopped" &
                      grepl("rank apart", d$message, fixed = TRUE)]
  expect_match(stop, "only the first 3 were checked", fixed = TRUE)
  expect_identical(seen$calls, 6L)
})

test_that("a line one reader skips gets no row", {
  # The package's RFC 9309 matcher drops a line that is not valid UTF-8, so
  # it allows `/` because it never reads the Disallow, not by its length.
  txt <- c(charToRaw("User-agent: *\nAllow: /\nDisallow: /* # "),
           as.raw(0xff), charToRaw("\n"))
  answers <- reader_answers(txt, paste(
    "Readers disagree on the path '/': (line 3) (line 2)"
  ))
  expect_identical(unname(answers), c("disallow", "disallow", "allow",
                                      "allow"))
  expect_identical(nrow(length_rows(txt)), 0L)
})

test_that("odd inputs give no row and no error", {
  bodies <- list(
    "",
    "Allow: /\nDisallow: /*\n",
    c(charToRaw("User-agent: *\nAllow: /\nDisallow: /*"), as.raw(0),
      charToRaw("x\n")),
    # No crawler sends a raw space.
    length_body("User-agent: *", "Allow: /a b", "Disallow: /a b*"),
    length_body("User-agent: *", "Allow: /a/../b", "Disallow: /a/../b*"),
    # A crawler resolves `/shop/x/.?x` to `/shop/x/?x`.
    length_body("User-agent: *", "Disallow: /shop/", "Allow: /*/.?x$")
  )
  for (txt in bodies) {
    expect_identical(nrow(length_rows(txt)), 0L)
  }
})

test_that("runs of `*` and a long pattern are read and shown elided", {
  txt <- length_body("User-agent: *", "Allow: /a", "Disallow: /a**")
  rows <- length_rows(txt)
  expect_identical(rows$line, 3L)
  expect_sides_match(txt, rows$message)
  long <- paste0("/", strrep("b", 300L))
  txt <- length_body("User-agent: *", paste0("Allow: ", long),
                     paste0("Disallow: ", long, "*"))
  rows <- length_rows(txt)
  expect_identical(rows$line, 3L)
  expect_match(rows$message,
               paste0("on the path '/", strrep("b", 95L), "...'"),
               fixed = TRUE)
  # The path shown is one to try: the page `x.bbb`, not a cut piece of it.
  txt <- length_body("User-agent: *",
                     paste0("Disallow: /", strrep("a", 20L), "/"),
                     paste0("Allow: /*.", strrep("b", 19L), "$"))
  rows <- length_rows(txt)
  expect_identical(rows$line, 2L)
  expect_sides_match(txt, rows$message)
})

test_that("a page in the folder takes no other path's place", {
  # Readers agree on `/xx/x`, which the second Allow opens, and on the page.
  txt <- length_body("User-agent: *", "Disallow: /xx*", "Allow: /*/*",
                     "Allow: /xx/x")
  rows <- length_rows(txt)
  expect_identical(rows$line, 2L)
  expect_match(rows$message, "on the path '/xxx/x'", fixed = TRUE)
  expect_sides_match(txt, rows$message)
})

test_that("rule lengths use the same crawler profiles as supplied text", {
  bytes <- charToRaw(length_body(
    "User-agent: *", "Disallow: /public",
    "User-agent: Googlebot", "Disallow: /private"
  ))
  path <- c("/private", "/public", "/public")
  tokens <- list(google = c("Googlebot-Image", "AdsBot-Google", "Other"),
                 bing = c("bingbot", "adidxbot", "bingbot"),
                 yandex = rule_length_crawlers$yandex,
                 rfc9309 = c("Googlebot", "Other", "Other"))
  for (reader in names(tokens)) {
    token <- tokens[[reader]]
    got <- rule_length_read(bytes, reader, token, path)
    ref <- robots_evaluate_text_v1(
      bytes, paste0("https://example.com", path), token, reader, reader,
      url_normalization = "none"
    )$results
    expect_identical(got$allowed, ref$url_decision == "allow")
    expect_identical(got$line, ref$matched_line)
  }
})
