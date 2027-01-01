# The crawlers that a file keeps out of the whole site: search_crawlers_blocked
# (#278) and ai_answers_blocked_training_open (#280).
# R/validate-blocked-crawlers.R.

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

# --- AI companies ------------------------------------------------------------

# The apps that the rows name, as "ChatGPT" and "Claude".
ac_rows <- function(...) {
  bc_rows(..., code = "ai_answers_blocked_training_open")
}

ac_apps <- function(...) sub(" .*$", "", ac_rows(...)$message)

ac_openai <- c("User-agent: OAI-SearchBot", "User-agent: ChatGPT-User",
               "Disallow: /", "")

test_that("answers blocked and training open give one row, not the reverse", {
  row <- ac_rows(ac_openai, "User-agent: GPTBot", "Allow: /")
  expect_identical(nrow(row), 1L)
  expect_identical(row$line, 3L)
  expect_identical(row$severity, "info")
  expect_identical(row$directive, "disallow")
  expect_identical(ac_apps("User-agent: GPTBot", "Disallow: /", "",
                           "User-agent: OAI-SearchBot", "Allow: /"),
                   character())
  # Both blocked, or both open.
  expect_identical(ac_apps(ac_openai, "User-agent: GPTBot", "Disallow: /"),
                   character())
  expect_identical(ac_apps("User-agent: *", "Allow: /"), character())
})

test_that("the row says when no group names the training crawler", {
  message <- function(...) ac_rows(ac_openai, ...)$message
  expect_match(message("User-agent: *", "Disallow: /admin/"), paste(
    "No group in this file names GPTBot, which collects pages for training,",
    "so it follows `User-agent: *` (line 5)."
  ), fixed = TRUE)
  expect_match(message(), paste(
    "No group in this file names GPTBot, which collects pages for training,",
    "so it may crawl everything."
  ), fixed = TRUE)
  own <- message("User-agent: GPTBot", "Disallow: /admin/")
  expect_match(own, "training, has its own group (line 5).", fixed = TRUE)
  expect_no_match(own, "No group")
  expect_length(message("User-agent: *", "Disallow: /"), 0L)
})

test_that("the row gives a line of each group naming the training crawler", {
  train <- c("User-agent: GPTBot", "User-agent: gptbot", "Disallow: /", "",
             "User-agent: GPTBot", "Allow: /")
  expect_match(ac_rows(ac_openai, train)$message,
               "training, has its own groups (lines 5 and 9).", fixed = TRUE)
  many <- rep(c("User-agent: GPTBot", "Allow: /a"), 7L)
  expect_match(ac_rows(ac_openai, many)$message,
               "own groups (lines 5, 7, 9, 11, 13 and 2 more).", fixed = TRUE)
})

test_that("ChatGPT-User is judged by the group it obeys", {
  train <- c("", "User-agent: GPTBot", "Allow: /")
  # A group naming only ChatGPT-User, and `*`, do not stop it.
  expect_identical(ac_apps("User-agent: ChatGPT-User", "Disallow: /", train),
                   character())
  expect_identical(ac_apps("User-agent: *", "Disallow: /", train),
                   character())
  expect_identical(ac_apps("User-agent: OAI-SearchBot", "Disallow: /", train),
                   "ChatGPT")
  expect_identical(ac_apps("User-agent: OAI-SearchBot", "Disallow: /",
                           "Allow: /blog/", train), character())
  expect_identical(ac_apps("User-agent: OAI-SearchBot", "Disallow: */*", train),
                   "ChatGPT")
})

test_that("Claude-User falls back to `*`, and ClaudeBot has other names", {
  star <- c("User-agent: *", "Disallow: /", "")
  open <- c("User-agent: ClaudeBot", "Allow: /")
  row <- ac_rows(star, open)
  expect_identical(row$line, 2L)
  expect_match(row$message, "^Claude cannot open pages on this site")
  expect_no_match(row$message, "SearchBot", fixed = TRUE)
  expect_identical(ac_apps("User-agent: Claude-User", "Disallow: /"), "Claude")
  # Both companies, in the order of the lines.
  expect_identical(
    ac_apps("User-agent: Claude-User", "Disallow: /", "", ac_openai),
    c("Claude", "ChatGPT")
  )
  both <- ac_rows("User-agent: Claude-User", ac_openai)
  expect_identical(both$line, 4L)
  expect_match(both$message, "ChatGPT")
  expect_match(both$message, "Claude")
  # ClaudeBot does not take `ClaudeBot/1.0` for its name, and may obey groups
  # of two older names.
  expect_identical(ac_apps(star, "User-agent: ClaudeBot/1.0", "Allow: /"),
                   character())
  for (old in c("anthropic-ai", "Claude-Web")) {
    block <- c("User-agent: Claude-User", paste("User-agent:", old),
               "Disallow: /")
    expect_identical(ac_apps(block), character(), label = old)
  }
  expect_identical(ac_apps("User-agent: Claude-User", "Disallow: /",
                           "User-agent: Claude-Web", "Disallow:"), "Claude")
  # Claude-SearchBot is named by no evidence, so a block of it alone gives no
  # row.
  expect_identical(ac_apps("User-agent: Claude-SearchBot", "Disallow: /"),
                   character())
  # Claude-User reads a body that is not valid UTF-8 otherwise.
  body <- c(charToRaw(bc_body(star, open)), charToRaw("# "), as.raw(c(0xe9,
                                                                      0x0a)))
  expect_false("ai_answers_blocked_training_open" %in%
                 robots_validate_text(body)$diagnostics$code)
})

test_that("a training crawler that may fetch little is not called open", {
  for (rules in list("Disallow: /*", c("Disallow: /", "Allow: /blog/"),
                     c("Disallow: /", "Allow: /$"), "Disallow: /*/",
                     c("Disallow: /", "Allow: /$", "Allow: /zqx"),
                     "Disallow: /$")) {
    expect_identical(ac_apps(ac_openai, "User-agent: GPTBot", rules),
                     character(), label = toString(rules))
  }
  # An Allow that it does not need, or one that opens the whole site.
  for (rules in list("Allow: /*/", "Allow: /zqx", c("Disallow: /", "Allow: /"),
                     c("Disallow: /x", "Allow: /zqx"))) {
    expect_identical(ac_apps(ac_openai, "User-agent: GPTBot", rules),
                     "ChatGPT", label = toString(rules))
  }
})

test_that("the original file and line limits decide training access", {
  # Ask only this check on the large inputs.
  row <- function(bytes) {
    ai_answers_blocked_diagnostics(validation_document(bytes, bytes, FALSE))
  }
  start <- charToRaw(bc_body(ac_openai, "User-agent: GPTBot"))
  # Escaping the non-ASCII bytes again would lose the final Disallow.
  long <- c(charToRaw("Disallow: /"), rep(as.raw(c(0xc3, 0xa9)), 4000L),
            charToRaw("\n"))
  large <- c(start, rep(long, 22L), charToRaw("Disallow: /\n"))
  # The Disallow fills the line buffer exactly. One extra space makes a tie.
  stars <- strrep("*", google_body_line_bytes - nchar("Disallow:*"))
  urls <- paste0("https://example.test", c("/", "/zqx", "/zqx/zqx"))
  full <- c(start, charToRaw(paste0("Disallow:*", stars, "\nAllow: ", stars)))
  for (bytes in list(large, full)) {
    training <- robots_evaluate_text_v1(
      bytes, urls, "GPTBot", "google", "google"
    )$results
    expect_identical(training$url_decision, rep("disallow", 3L))
    expect_null(row(bytes))
  }
  # The original admits all three paths only by exception. Checking without
  # the exceptions must still see the last Disallow.
  expect_null(row(c(large, charToRaw("Allow: /$\nAllow: /zqx\n"))))
})

test_that("the line limit cannot turn a version into a training name", {
  name <- "User-agent: ClaudeBot"
  pad <- strrep(" ", google_body_line_bytes - nchar(name))
  expect_identical(ac_apps("User-agent: *", "Disallow: /",
                           paste0(pad, name, "/1.0"), "Allow: /"), character())
})

test_that("no row where extra text stands beside the answer crawler's name", {
  # Google's matcher gives the group to the name in front (#288). The row that
  # says so adds that the crawler's own reading is unknown.
  url <- "https://example.test/a"
  for (name in c("Claude-User", "OAI-SearchBot")) {
    app <- if (name == "Claude-User") "Claude" else "ChatGPT"
    expect_identical(ac_apps(paste("User-agent:", name), "Disallow: /"), app)
    for (more in c("/1.0", " (x)", "*", " GPTBot", ", GPTBot", "/")) {
      lines <- c(paste0("User-agent: ", name, more), "Disallow: /")
      google <- robots_evaluate_text_v1(bc_body(lines), url, name, "google",
                                        "google")$results
      expect_identical(google$matched_line, 2L, info = lines[[1L]])
      expect_identical(ac_apps(lines), character(), info = lines[[1L]])
      expect_identical(nrow(bc_rows(lines, code = "user_agent_cut")), 1L,
                       info = lines[[1L]])
      # Beside a line that holds the name alone, too.
      expect_identical(ac_apps(lines, "", paste("User-agent:", name),
                               "Disallow: /"), character(), info = lines[[1L]])
    }
    # The other company keeps its row, also on the same rule.
    other <- setdiff(c("Claude-User", "OAI-SearchBot"), name)
    expect_identical(
      ac_apps(paste0("User-agent: ", name, "/1.0"), paste("User-agent:", other),
              "Disallow: /"),
      setdiff(c("Claude", "ChatGPT"), app)
    )
    pad <- strrep(" ", google_body_line_bytes)
    expect_identical(ac_apps(paste0("User-agent: ", name, pad, "/1.0"),
                             "Disallow: /"), character())
  }
  # Google's matcher reads `* x` as `*`, and the package's others don't.
  train <- c("User-agent: ClaudeBot", "Allow: /")
  expect_identical(ac_apps("User-agent: * x", "Disallow: /", train),
                   character())
  expect_identical(ac_apps("User-agent: Claude-User", "Disallow: /",
                           "User-agent: * x", "Disallow: /", train), "Claude")
})

test_that("a ClaudeBot Allow across a Crawl-delay is uncertain", {
  lines <- c("User-agent: Claude-User", "Disallow: /", "User-agent: ClaudeBot",
             "Disallow: /")
  expect_identical(ac_apps(lines, "User-agent: ClaudeBot", "Crawl-delay: 5",
                           "User-agent: Other", "Allow: /"), character())
  expect_identical(ac_apps(lines, "User-agent: Other", "Crawl-delay: 5",
                           "User-agent: ClaudeBot", "Allow: /"), "Claude")
})

test_that("Claude can open a page through an anchored robots.txt Allow", {
  lines <- c("User-agent: Claude-User", "Disallow: /", "Allow: /robots.txt$")
  app <- robots_evaluate_text_v1(
    bc_body(lines), "https://example.test/robots.txt/", reader = "claude"
  )$results
  expect_identical(app$url_decision, "allow")
  expect_identical(ac_apps(lines), character())
  expect_identical(ac_apps("User-agent: *", lines[-1L], "User-agent: ClaudeBot",
                           "Allow: /"), character())
  shared <- ac_rows("User-agent: OAI-SearchBot", lines)
  expect_match(shared$message, "ChatGPT")
  expect_no_match(shared$message, "Claude")
})

test_that("a company with no evidence for both crawlers gets no row", {
  listed <- ai_vendor_tokens()
  evidence <- ai_reader_tokens()
  for (company in ai_answer_crawlers) {
    at <- match(c(company$training, company$fetcher), listed$token)
    expect_identical(listed$vendor[at], rep(company$vendor, 2L))
    expect_identical(listed$role[at], c("training", "user-triggered"))
    expect_identical(listed$status[at], c("current", "current"))
    said <- evidence$behavior[match(c(company$training, company$fetcher),
                                    evidence$token)]
    expect_match(said, "^obeys .*observed")
    expect_in(ascii_lower(company$fetcher), ai_fetcher_readers$key)
  }
  expect_identical(
    ac_apps("User-agent: PerplexityBot", "User-agent: meta-webindexer",
            "User-agent: Amzn-SearchBot", "User-agent: MistralAI-User",
            "User-agent: Google-Extended", "User-agent: Googlebot",
            "Disallow: /"), character()
  )
})

test_that("each row is what the crawlers' evaluators answer", {
  url <- paste0("https://example.com", c("/", "/zz", "/a/b.html"))
  for (body in list(
    bc_body(ac_openai, "User-agent: *", "Disallow: /admin/"),
    bc_body("User-agent: *", "Disallow: /*", "", "User-agent: ClaudeBot",
            "Disallow: /x")
  )) {
    openai <- grepl("OAI-SearchBot", body, fixed = TRUE)
    app <- robots_evaluate_text_v1(
      body, url, reader = if (openai) "chatgpt" else "claude"
    )$results
    expect_identical(unique(app$url_decision), "disallow")
    training <- robots_evaluate_text_v1(
      body, url, if (openai) "GPTBot" else "ClaudeBot", "google", "google"
    )$results
    expect_identical(unique(training$url_decision), "allow")
    found <- robots_validate_text(body)$diagnostics
    expect_identical(
      found$line[found$code == "ai_answers_blocked_training_open"],
      app$matched_line[[1L]]
    )
  }
})

test_that("canonical message: ai_answers_blocked_training_open", {
  expect_snapshot({
    ac_rows(ac_openai, "User-agent: GPTBot", "Allow: /")$message
    ac_rows("User-agent: *", "Disallow: /", "", "User-agent: ClaudeBot",
            "Allow: /")$message
  })
})
