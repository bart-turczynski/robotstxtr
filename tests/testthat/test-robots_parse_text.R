# robots_parse_text(): its tables against the parse inventory they come from,
# on the corpora and on files made for one point each. The vendored cores move,
# so nothing here stores an answer of Bing's or Yandex's parser that could.

parse_text_readers <- c("google", "bing", "yandex")

pt_body <- function(...) {
  unlist(lapply(list(...), function(p) if (is.raw(p)) p else charToRaw(p)))
}

test_that("one file comes back as tables", {
  x <- robots_parse_text(paste(
    "User-agent: FooBot", "User-agent: BarBot", "Crawl-delay: 5",
    "Disallow: /a%2fb # note", "", "User-agent: *", "Disallow:",
    "Sitemap: https://example.com/s.xml", "Host: example.com",
    sep = "\n"
  ))
  expect_named(x, c("groups", "rules", "sitemaps", "crawl_delays",
                    "other_lines", "readers"))
  groups <- data.frame(group_id = 1:2)
  groups$group_agents <- list(c("FooBot", "BarBot"), "*")
  groups$line <- c(1L, 6L)
  expect_identical(x$groups, groups)
  expect_identical(x$rules, data.frame(
    group_id = 1:2, type = c("disallow", "disallow"),
    value = c("/a%2fb", ""), value_matched = c("/a%2Fb", ""),
    line = c(4L, 7L)
  ))
  expect_identical(x$sitemaps, data.frame(
    value = "https://example.com/s.xml", line = 8L
  ))
  expect_identical(x$crawl_delays, data.frame(
    group_id = 1L, value = "5", seconds = 5, used_by_reader = FALSE, line = 3L
  ))
  expect_identical(x$other_lines, data.frame(
    name = "Host", value = "example.com", line = 9L
  ))
  expect_identical(x$readers, data.frame(
    reader = "google", view_status = "complete", input_bytes = 154L,
    note = NA_character_
  ))
})

test_that("an empty file gives the same columns with no rows", {
  full <- robots_parse_text(
    "User-agent: a\nCrawl-delay: 1\nAllow: /\nSitemap: /s\nHost: b"
  )
  for (reader in parse_text_readers) {
    for (none in list("", raw(0), "# nothing\n\n")) {
      x <- robots_parse_text(none, reader)
      expect_identical(lapply(x[-6L], function(d) d[0L, ]),
                       lapply(full[-6L], function(d) {
                         d <- d[0L, ]
                         rownames(d) <- NULL
                         d
                       }))
      expect_identical(vapply(x, nrow, 1L),
                       c(groups = 0L, rules = 0L, sitemaps = 0L,
                         crawl_delays = 0L, other_lines = 0L, readers = 1L))
    }
  }
})

test_that("every row equals the inventory on the corpora", {
  files <- unlist(lapply(c("yandex-corpus", "bing-corpus"), function(corpus) {
    list.files(system.file(corpus, "bodies", package = "robotstxtr"),
               full.names = TRUE)
  }))
  expect_gt(length(files), 200L)
  faults <- unlist(lapply(files, function(file) {
    body <- readBin(file, "raw", file.size(file))
    lapply(parse_text_readers, function(reader) {
      at <- parse_text_faults(body, reader)
      if (length(at)) paste(basename(file), reader, toString(at))
    })
  }))
  expect_null(faults)
})

test_that("odd lines, bytes and groups equal the inventory too", {
  bodies <- list(
    delays = pt_body("Crawl-delay: 1\nUser-agent: a\nCrawl-delay: 2\n",
                     "User-agent: b\nCRAWL-DELAY : 3 # c\nDisallow: /x\n",
                     "Crawl-delay: 4\nUser-agent:\nCrawl-delay: 5\n",
                     "Disallow: /y\nCrawl-delay: 6\nUser-agent: c\n",
                     "User-agent:\nCrawl-delay: 7\nCrawl-delay 8\n"),
    bytes = pt_body("User-agent: caf", as.raw(0xe9), "\nDisallow: /",
                    as.raw(c(0xc3, 0xa9, 0xff, 0x00, 0x7f)), "x\nAllow: /",
                    as.raw(c(0xe2, 0x82)), "\nF", as.raw(0xe9), "o: ",
                    as.raw(0xc3), "\nCrawl-delay: ", as.raw(0xe9), "\n"),
    lines = pt_body(as.raw(c(0xef, 0xbb, 0xbf)), "Disallow: /early\r",
                    "User-agent: a\r\nDisalow: /b\rdisallow /c\n\nword\n",
                    "two words\nSitemap:\nSite-map: /s\nHost: b\n",
                    "Clean-param: r /x\n: x\n")
  )
  for (name in names(bodies)) {
    for (reader in parse_text_readers) {
      expect_identical(parse_text_faults(bodies[[name]], reader), character(),
                       info = paste(name, reader))
    }
  }
})

test_that("a rule before the first group has no group", {
  text <- "Disallow: /a\nUser-agent: *\nDisallow: /b"
  bing <- robots_parse_text(text, "bing")$rules
  expect_identical(bing$group_id, c(NA, 1L))
  expect_identical(bing$value, c("/a", "/b"))
  expect_identical(robots_parse_text(text)$rules$value, "/b")
  expect_identical(robots_parse_text(text, "yandex")$rules$value, "/b")
})

test_that("a Crawl-delay value is a number only when it is written as one", {
  values <- c("5", "2.5", ".5", "0", "", "1,5", "-1", "1e3", "5 s", "0x10",
              "NA", "99999999999")
  text <- paste(c("Crawl-delay: 9", "User-agent: *",
                  paste("Crawl-delay:", values)), collapse = "\n")
  for (reader in parse_text_readers) {
    x <- robots_parse_text(text, reader)$crawl_delays
    expect_identical(x$value, c("9", values))
    expect_identical(x$seconds, c(9, 5, 2.5, 0.5, 0, rep(NA, 7L), 99999999999))
    expect_identical(x$group_id, c(NA, rep(1L, length(values))))
    # Only Bing uses the line: in a group, with a value its parser takes.
    expect_identical(x$value[x$used_by_reader],
                     if (reader == "bing") c("5", "0") else character())
  }
})

test_that("a Crawl-delay value with hundreds of digits is read right", {
  values <- c(paste0("1.", strrep("0", 400L)), paste0("2.5", strrep("3", 400L)),
              paste0(strrep("0", 400L), "7"), strrep("9", 400L))
  text <- paste(c("User-agent: *", paste("Crawl-delay:", values)),
                collapse = "\n")
  for (reader in parse_text_readers) {
    x <- robots_parse_text(text, reader)$crawl_delays
    expect_identical(x$value, values)
    expect_equal(x$seconds, c(1, 2.5 + 1 / 30, 7, NA))
  }
})

test_that("values are UTF-8 text, with any other byte escaped", {
  body <- pt_body("User-agent: a", as.raw(0xe9), "\nDisallow: /",
                  as.raw(c(0xc3, 0xa9, 0xe9)), "b\nSitemap: /",
                  as.raw(c(0xe2, 0x82)), "x")
  accented <- rawToChar(as.raw(c(0xc3, 0xa9)))
  Encoding(accented) <- "UTF-8"
  for (reader in parse_text_readers) {
    x <- robots_parse_text(body, reader)
    expect_identical(x$groups$group_agents, list("a\\xE9"))
    expect_identical(x$rules$value, paste0("/", accented, "\\xE9b"))
    expect_identical(x$sitemaps$value, "/\\xE2\\x82x")
    expect_true(all(validUTF8(unlist(x$rules[c("value", "value_matched")])),
                    na.rm = TRUE))
  }
  # Google's parser ends the line at a NUL byte; the other two read on.
  nul <- pt_body("User-agent: a\nDisallow: /b", as.raw(0), "c")
  shown <- vapply(parse_text_readers, function(reader) {
    robots_parse_text(nul, reader)$rules$value
  }, "")
  expect_identical(unname(shown), c("/b", "/b\\x00c", "/b\\x00c"))
})

test_that("text in another encoding is read as UTF-8", {
  latin1 <- rawToChar(pt_body("User-agent: a\nDisallow: /caf", as.raw(0xe9)))
  Encoding(latin1) <- "latin1"
  utf8 <- pt_body("User-agent: a\nDisallow: /caf", as.raw(c(0xc3, 0xa9)))
  expect_identical(robots_parse_text(latin1), robots_parse_text(utf8))
})

test_that("a file over the limit gives its complete lines, and says so", {
  head <- "User-agent: *\nDisallow: /a\n"
  fill <- strrep("#", 512000L - nchar(head) - 11L)
  body <- paste0(head, fill, "\nDisallow: /cut\nDisallow: /past\n")
  google <- robots_parse_text(body)
  expect_identical(google$rules$value, "/a")
  expect_identical(google$readers$view_status, "window_cut")
  expect_lt(google$readers$input_bytes, 512000L)
  expect_match(google$readers$note, "over Google's window")
  yandex <- robots_parse_text(body, "yandex")
  expect_identical(yandex$rules$value, c("/a", "/cut", "/past"))
  expect_identical(yandex$readers$view_status, "complete")
})

test_that("a file Bing's parser refuses gives empty tables, and says so", {
  rule <- strrep("a", 70000L)
  x <- robots_parse_text(paste0("User-agent: *\nDisallow: ", rule), "bing")
  expect_identical(vapply(x[-6L], nrow, 1L, USE.NAMES = FALSE), rep(0L, 5L))
  expect_identical(x$readers$view_status, "not_parsed")
  expect_match(x$readers$note, "Bing's parser refuses the body")
})

test_that("any other reader or text is refused", {
  expect_error(robots_parse_text("", "rfc9309"), "does not list the lines",
               class = "robotstxtr_invalid_reader")
  for (bad in list("claude", "Google", NA_character_, NULL, 1,
                   c("google", "bing"))) {
    expect_error(robots_parse_text("", bad), "`reader` must be",
                 class = "robotstxtr_invalid_reader")
  }
  expect_identical(robots_parse_text("", c(a = "bing")),
                   robots_parse_text("", "bing"))
  for (bad in list(NA_character_, c("a", "b"), NULL, 1)) {
    expect_error(robots_parse_text(bad), "`robots_txt` must be",
                 class = "robotstxtr_invalid_robots_txt")
  }
})

test_that("a Crawl-delay below a group that Bingbot ended is in no group", {
  said <- function(...) {
    robots_parse_text(paste0(c("User-agent: *", "Disallow: /a", ...),
                             "\n", collapse = ""), "bing")
  }
  ended <- said("User-agent:", "Crawl-delay: 5")$crawl_delays
  expect_identical(ended$group_id, NA_integer_)
  expect_false(ended$used_by_reader)
  ended <- said("User-agent:", "Crawl-delay: 5", "Disallow: /x")
  expect_identical(ended$crawl_delays$group_id, NA_integer_)
  expect_identical(ended$rules$group_id, c(1L, NA))
  # A line between, and the group goes on.
  open <- said("Crawl-delay: 1", "User-agent:", "Crawl-delay: 5")$crawl_delays
  expect_identical(open$group_id, c(1L, 1L))
  expect_true(all(open$used_by_reader))
  # The next name opens a group of its own.
  again <- said("User-agent:", "User-agent: x", "Crawl-delay: 5")$crawl_delays
  expect_identical(again$group_id, 2L)
})
