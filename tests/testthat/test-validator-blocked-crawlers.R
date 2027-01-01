# The crawlers that a file keeps out of the whole site: search_crawlers_blocked
# (#278). R/validate-blocked-crawlers.R.

skip_on_cran()

bc_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

bc_rows <- function(..., code = "search_crawlers_blocked") {
  d <- robots_validate_text(bc_body(...))$diagnostics
  d[d$code == code, , drop = FALSE]
}

# The search crawlers a row names, "" for no row.
bc_named <- function(...) {
  message <- bc_rows(...)$message
  if (!length(message)) return("")
  sub(" cannot crawl any page.*$", "", message)
}

bc_all <- "Googlebot, Bingbot and YandexBot"

test_that("a block of the whole site names the search crawlers it keeps out", {
  d <- robots_validate_text(bc_body("User-agent: *", "Disallow: /"))
  expect_identical(d$diagnostics$code, c("search_crawlers_blocked",
                                         "wildcard_group_not_obeyed"))
  row <- d$diagnostics[1L, ]
  expect_identical(row$severity, "info")
  expect_identical(row$line, 2L)
  expect_identical(row$directive, "disallow")
  expect_identical(d$documents$diagnostic_count, 2L)
  expect_identical(d$documents$warning_count, 1L)
  expect_identical(d$documents$validation_status, "warning")
  one <- robots_validate_text(bc_body("User-agent: Googlebot", "Disallow: /"))
  expect_identical(one$diagnostics$code,
                   c("search_crawlers_blocked", "agent_family_partial"))
  expect_identical(one$documents$diagnostic_count, 2L)
  expect_identical(one$documents$validation_status, "valid")
  expect_identical(one$diagnostics$message[[1L]], paste(
    "Googlebot cannot crawl any page on this site. `Disallow: /` on line 2",
    "blocks every page for it. This can make sense for a test site, but it",
    "can cost you visitors from Google. Google can still list a blocked URL",
    "in search results, without a description."
  ))
  expect_identical(bc_named("User-agent: bingbot", "Disallow: /*"), "Bingbot")
  expect_identical(bc_named("User-agent: Yandex", "Disallow: *"), "YandexBot")
})

test_that("Googlebot and Bingbot are named each by itself", {
  star <- c("User-agent: *", "Disallow: /admin/", "")
  google <- c("User-agent: Googlebot", "Disallow: /", "")
  bing <- c("User-agent: bingbot", "Disallow: /", "")
  expect_identical(bc_named(star, google), "Googlebot")
  expect_identical(bc_named(star, bing), "Bingbot")
  expect_identical(bc_named(star, google, bing), "Googlebot and Bingbot")
  expect_identical(bc_named(star), "")
  # Nothing is said of a listing in Bing, whose documentation was not readable.
  expect_match(bc_rows(star, bing)$message, "visitors from Bing[.]$")
})

test_that("one row speaks for blocks on several lines", {
  row <- bc_rows("User-agent: YandexBot", "Disallow: /", "",
                 "User-agent: Googlebot", "User-agent: Bingbot", "Disallow: /*")
  expect_identical(row$line, 2L)
  expect_match(row$message, fixed = TRUE, paste(
    "on this site. Every page is blocked for YandexBot by `Disallow: /` on",
    "line 2 and for Googlebot and Bingbot by `Disallow: /*` on line 6. This"
  ))
})

test_that("a crawler that the file lets in by name is not named", {
  star <- c("User-agent: *", "Disallow: /", "")
  for (open in c("Allow: /", "Disallow:", "Disallow: /private/")) {
    expect_identical(bc_named(star, "User-agent: Googlebot", open),
                     "Bingbot and YandexBot")
  }
  expect_identical(bc_named(star, "User-agent: Googlebot", "Allow: /", "",
                            "User-agent: Bingbot", "Allow: /", "",
                            "User-agent: Yandex", "Allow: /"), "")
  # A group for another crawler of Google's lets none of the three in.
  expect_identical(bc_named(star, "User-agent: Googlebot-Image", "Allow: /"),
                   bc_all)
  # A general block alone that names others keeps none of the three out.
  expect_identical(bc_named("User-agent: GPTBot", "Disallow: /"), "")
})

test_that("an Allow takes the row away, but for robots.txt itself", {
  star <- function(...) bc_named("User-agent: *", "Disallow: /", ...)
  for (allow in c("/", "/$", "/blog/", "/*.css", "*", "/robots.txt2",
                  "/sitemap.xml", "/robots.txt")) {
    expect_identical(star(paste("Allow:", allow)), "", label = allow)
  }
  # The last two match no path.
  for (own in c("/robots.txt$", "blog", "$")) {
    expect_identical(star(paste("Allow:", own)), bc_all)
  }
  # Google and Bing take an empty Disallow for nothing, Yandex for an Allow.
  expect_identical(star("Disallow:"), "Googlebot and Bingbot")
  # Rules of a second group count, and only for the crawlers it names.
  expect_identical(star("", "User-agent: *", "Allow: /blog/"), "")
  expect_identical(star("", "User-agent: GPTBot", "Allow: /blog/"), bc_all)
})

test_that("every way to write a block of the whole site counts", {
  for (value in c("*", "/*", "**", "*/", "*/*", "/**", "**/", "*$", "/*$",
                  "*/*$")) {
    block <- paste("Disallow:", value)
    expect_identical(bc_named("User-agent: *", block), bc_all, label = value)
  }
})

test_that("a shorter Allow loses for Google and Bing, and not for Yandex", {
  longest <- "Googlebot and Bingbot"
  for (allow in c("Allow: /", "Allow: *")) {
    expect_identical(bc_named("User-agent: *", "Disallow: /*", allow), longest)
    expect_identical(bc_named("User-agent: *", allow, "Disallow: */"), longest)
    expect_identical(bc_named("User-agent: *", "Disallow: *", allow), "")
  }
  # The line is that of the Disallow that wins.
  expect_identical(bc_rows("User-agent: *", "Disallow: /", "Disallow: /*",
                           "Allow: /")$line, 3L)
  expect_identical(bc_named("User-agent: *", "Disallow: /*", "Allow: /",
                            "Allow: /a"), "")
  # An empty Allow opens nothing, for none of the three.
  expect_identical(bc_named("User-agent: *", "Disallow: /", "Allow:"), bc_all)
})

test_that("a block of less than the site gets no row", {
  for (value in c("/$", "*/$", "*//", "/*$*", "/*/", "/?", "/*?", "/a",
                  "/index.html", "$", "")) {
    expect_identical(bc_named("User-agent: *", paste("Disallow:", value)), "",
                     label = value)
  }
})

test_that("each crawler is read by its own reader", {
  # Yandex's matcher ends YandexBot's group at the blank line.
  expect_identical(bc_named("User-agent: YandexBot", "",
                            "User-agent: Googlebot", "Disallow: /"),
                   "Googlebot")
  # It does not read the misspelled key either, and Google and Bing do.
  expect_identical(bc_named("User-agent: *", "Disalow: /"),
                   "Googlebot and Bingbot")
})

test_that("a file that readers end or refuse apart gets no row", {
  block <- charToRaw(bc_body("User-agent: *", "Disallow: /"))
  code <- function(body) {
    "search_crawlers_blocked" %in% robots_validate_text(body)$diagnostics$code
  }
  nul <- as.raw(0L)
  expect_true(code(block))
  expect_false(code(c(block, charToRaw("Allow: /x"), nul, charToRaw("\n"))))
  expect_true(code(c(block, charToRaw("# a"), nul, charToRaw("\n"))))
  note <- charToRaw(paste0("# ", strrep("x", 97L), "\n"))
  long <- function(n) c(block, rep(note, n))
  expect_true(code(long(4990L)))
  expect_false(code(long(5000L)))
})

# The answers of a crawler's own reader for a few paths of every kind.
bc_paths <- c("/", "/zz", "/a", "/a/b.html", "/blog/", "/x?y=1", "/b/c/d.css",
              "/index.html", "/search", "/robots.txt-guide")

bc_reader_blocks <- function(body, token) {
  reader <- c(Googlebot = "google", Bingbot = "bing",
              YandexBot = "yandex")[[token]]
  found <- robots_evaluate_text_v1(
    body, paste0("https://example.com", bc_paths), token, reader, reader
  )$results
  !anyNA(found$url_decision) && all(found$url_decision == "disallow")
}

test_that("a row says what each crawler's evaluator answers, on mixed files", {
  agents <- c("*", "Googlebot", "bingbot", "YandexBot", "Yandex",
              "Bingbot/2.0", "Googlebot/2.1", "FooBot")
  rules <- c("Disallow: /", "Disallow: /*", "Disallow: *", "Disallow:",
             "Disallow: /a", "Allow: /robots.txt", "Allow: /", "Allow: /blog/",
             "Allow:", "Disallow: */*", "Disallow /", "Disalow: /", "",
             "Crawl-delay: 5", "# x")
  # Plain congruential steps: the same files on every version of R.
  drawn <- Reduce(function(n, step) (n * 1103L + 12345L) %% 65521L,
                  seq_len(1800L), 1L, accumulate = TRUE)
  pick <- function(from, at) from[[drawn[[at]] %% length(from) + 1L]]
  seen <- c(named = 0L, silent = 0L)
  for (k in seq_len(150L)) {
    lines <- unlist(lapply(seq_len(1L + k %% 3L), function(i) {
      at <- 12L * (k - 1L) + 4L * (i - 1L) + 1:4
      c(paste("User-agent:", pick(agents, at[[1L]])), if (k %% 5L == 0L) "",
        if (k %% 2L == 0L) paste("User-agent:", pick(agents, at[[2L]])),
        pick(rules, at[[3L]]), if (k %% 3L > 0L) pick(rules, at[[4L]]))
    }))
    body <- bc_body(lines)
    named <- bc_named(lines)
    for (token in c("Googlebot", "Bingbot", "YandexBot")) {
      blocked <- bc_reader_blocks(body, token)
      if (grepl(token, named, fixed = TRUE)) {
        seen[["named"]] <- seen[["named"]] + 1L
        expect_true(blocked, label = paste(token, "in", body))
      } else {
        # Silent though blocked: only beside an Allow that loses by length.
        expect_true(!blocked || any(grepl("^Allow: /", lines)),
                    label = paste(token, "left out of", body))
        seen[["silent"]] <- seen[["silent"]] + 1L
      }
    }
  }
  expect_gt(seen[["named"]], 40L)
  expect_gt(seen[["silent"]], 100L)
})

test_that("canonical message: search_crawlers_blocked", {
  expect_snapshot(bc_rows("User-agent: *", "Disallow: /")$message)
})
