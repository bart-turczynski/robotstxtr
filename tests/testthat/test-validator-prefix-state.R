# What the validator says of a key that only starts with `disallow`, which
# Google's parser reads as Disallow (google/robotstxt, robots.cc,
# KeyIsDisallow), by what the line does on Google now. Expected states
# follow RFC 9309 section 2.2.2: an equivalent Allow wins over a Disallow,
# and section 2.2.1: groups naming one crawler are combined.

ps_codes <- c(
  "accepted_directive_prefix", "accepted_directive_prefix_live",
  "accepted_directive_prefix_canceled",
  "accepted_directive_prefix_redundant", "disallow_tied_by_allow",
  "duplicate_rule"
)

ps_body <- function(...) paste0(c(...), "\n", collapse = "")

# The rows of those codes as "line code severity", sorted (every
# line here has one digit).
ps_rows <- function(d) {
  d <- d[d$code %in% ps_codes, ]
  rows <- paste(d$line, sub("^accepted_directive_", "", d$code), d$severity)
  sort(rows, method = "radix")
}

ps_text <- function(body) robots_validate_text(body)$diagnostics

ps_fetch <- function(body, max_bytes) {
  local_fake_ssrfr(fake_router(list(
    "https://example.com/robots.txt" = fake_page(body)
  ))$handler)
  robots_validate_url("https://example.com/", max_bytes = max_bytes)
}

ps_head <- "User-agent: Googlebot"

ps_cases <- list(
  live_site = list(
    body = ps_body(ps_head, "DisallowAITraining: /"),
    rows = "2 prefix_live warning"
  ),
  live_path = list(
    body = ps_body(ps_head, "DisallowAITraining: /x"),
    rows = "2 prefix_live warning"
  ),
  canceled = list(
    body = ps_body(ps_head, "Allow: /x", "DisallowAITraining: /x"),
    rows = "3 prefix_canceled warning"
  ),
  canceled_twice = list(
    body = ps_body(ps_head, "Allow: /x", "DisallowAITraining: /x",
                   "Allow: /x"),
    rows = c("3 prefix_canceled warning", "4 duplicate_rule info")
  ),
  real_before = list(
    body = ps_body(ps_head, "Disallow: /x", "DisallowAITraining: /x"),
    rows = "3 prefix_redundant info"
  ),
  real_after = list(
    body = ps_body(ps_head, "DisallowAITraining: /x", "Disallow: /x"),
    rows = "2 prefix_redundant info"
  ),
  real_and_allow = list(
    body = ps_body(ps_head, "Allow: /x", "DisallowAITraining: /x",
                   "Disallow: /x"),
    rows = c("3 prefix_redundant info", "4 disallow_tied_by_allow warning")
  ),
  two_keys = list(
    body = ps_body(ps_head, "DisallowAITraining: /x", "DisallowFoo: /x"),
    rows = c("2 prefix_live warning", "3 prefix_redundant info")
  ),
  typo_like = list(
    body = ps_body(ps_head, "Disallowed: /x"),
    rows = "2 prefix_live warning"
  ),
  empty_value = list(
    body = ps_body(ps_head, "DisallowAITraining:"),
    rows = "2 prefix warning"
  ),
  slashless = list(
    body = ps_body(ps_head, "DisallowAITraining: x"),
    rows = "2 prefix warning"
  ),
  # The real Disallow sits in another group naming Googlebot.
  merged_groups = list(
    body = ps_body(ps_head, "Disallow: /x", "User-agent: googlebot",
                   "DisallowAITraining: /x", "Disallow: /y"),
    rows = "4 prefix_redundant info"
  ),
  # Only Bingbot's other group holds the Disallow.
  merged_in_part = list(
    body = ps_body("User-agent: Bingbot", "Disallow: /x", ps_head,
                   "User-agent: Bingbot", "DisallowAITraining: /x"),
    rows = "5 prefix_live warning"
  ),
  # An identical Allow frees Bingbot only.
  tied_in_part = list(
    body = ps_body("User-agent: Bingbot", "Allow: /x", ps_head,
                   "User-agent: Bingbot", "DisallowAITraining: /x"),
    rows = "5 prefix_live warning"
  ),
  # Two Disallow lines below the key repeat each other too.
  real_twice = list(
    body = ps_body(ps_head, "DisallowAITraining: /x", "Disallow: /x",
                   "Disallow: /x"),
    rows = c("2 prefix_redundant info", "4 duplicate_rule info")
  ),
  # `Disalow` is a typo Google's parser accepts (robots.cc, KeyIsDisallow),
  # neither a key read by prefix nor a line written `Disallow`.
  typo_before = list(
    body = ps_body(ps_head, "Disalow: /x", "DisallowFoo: /x"),
    rows = c("3 duplicate_rule info", "3 prefix warning")
  ),
  typo_after = list(
    body = ps_body(ps_head, "DisallowFoo: /x", "Disalow: /x"),
    rows = c("2 prefix warning", "3 duplicate_rule info")
  ),
  # 512,000 bytes is what Google reads of a robots.txt.
  oversized = list(
    body = ps_body(ps_head, "DisallowAITraining: /x",
                   paste0("# ", strrep("a", 512001L))),
    rows = "2 prefix warning"
  )
)

test_that("each prefix-key state gives its rows", {
  for (name in names(ps_cases)) {
    case <- ps_cases[[name]]
    expect_identical(ps_rows(ps_text(case$body)), case$rows, label = name)
  }
})

test_that("a cut body gives its prefix-key rows", {
  pad <- strrep("# pad\n", 100L)
  live <- paste0(ps_cases$live_path$body, pad)
  x <- ps_fetch(live, 200L)
  expect_true(x$documents$body_truncated)
  expect_identical(ps_rows(x$diagnostics), "2 prefix warning")
  # A line past the cut could still change these two: a real Disallow after
  # an identical Allow read before the cut.
  x <- ps_fetch(paste0(ps_cases$canceled$body, pad), 200L)
  expect_identical(ps_rows(x$diagnostics),
                   c("3 disallow_tied_by_allow warning", "3 prefix warning"))
  # None can undo a repeat.
  x <- ps_fetch(paste0(ps_cases$real_before$body, pad), 200L)
  expect_identical(ps_rows(x$diagnostics), "3 prefix_redundant info")
})

# Googlebot's decision on /x, as written and with lines replaced (NA drops
# the line).
ps_allowed <- function(name, ..., url = "https://example.com/x") {
  lines <- strsplit(ps_cases[[name]]$body, "\n", fixed = TRUE)[[1L]]
  edits <- list(...)
  for (edit in edits) lines[[edit[[1L]]]] <- edit[[2L]]
  allowed_by_robots_text(ps_body(lines[!is.na(lines)]), url,
                         "Googlebot")$results$allowed
}

test_that("Google decides as each state says", {
  empty <- "Disallow:"
  # Live: blocked now, open once the line is an empty Disallow.
  for (name in c("live_site", "live_path", "typo_like", "merged_in_part")) {
    at <- if (name == "merged_in_part") 5L else 2L
    expect_false(ps_allowed(name), label = name)
    expect_true(ps_allowed(name, list(at, empty)), label = name)
  }
  home <- "https://example.com/"
  expect_false(ps_allowed("live_site", url = home))
  expect_true(ps_allowed("live_path", url = home))
  # Canceled: open now and once replaced, blocked without every Allow.
  expect_true(ps_allowed("canceled"))
  expect_true(ps_allowed("canceled", list(3L, empty)))
  expect_false(ps_allowed("canceled", list(2L, NA)))
  expect_true(ps_allowed("canceled_twice"))
  expect_true(ps_allowed("canceled_twice", list(3L, empty)))
  expect_true(ps_allowed("canceled_twice", list(2L, NA)))
  expect_false(ps_allowed("canceled_twice", list(2L, NA), list(4L, NA)))
  # Redundant: replacing the line changes nothing.
  redundant <- c(real_before = 3L, real_after = 2L, real_and_allow = 3L,
                 two_keys = 3L, merged_groups = 4L)
  for (name in names(redundant)) {
    expect_identical(ps_allowed(name, list(redundant[[name]], empty)),
                     ps_allowed(name), label = name)
    expect_identical(ps_allowed(name), name == "real_and_allow",
                     label = name)
  }
})

ps_message <- function(...) {
  d <- ps_text(ps_body(...))
  d$message[startsWith(d$code, "accepted_directive_prefix_")]
}

test_that("a live row names what Google blocks and for whom", {
  says <- function(text, ...) {
    expect_match(ps_message(...), text, fixed = TRUE, all = TRUE)
  }
  for (value in c("/", "/*")) {
    says("Google now blocks the whole site for User-agent `Googlebot`.",
         ps_head, paste("DisallowAITraining:", value))
  }
  says("Google now blocks paths matching `/x` for User-agent `Googlebot`.",
       ps_head, "DisallowAITraining: /x")
  says("the whole site for User-agent `Googlebot`, except what another Allow",
       ps_head, "DisallowAITraining: /", "Allow: /open/")
  # Only the crawlers it blocks: an Allow frees Bingbot, a group of its own
  # already gives Foo the rule.
  says("matching `/x` for User-agent `Googlebot` and `*`.",
       "User-agent: Bingbot", "Allow: /x", "User-agent: Foo", "Disallow: /x",
       ps_head, "User-agent: Bingbot", "User-agent: Foo", "User-agent: *",
       "User-agent: googlebot", "DisallowAITraining: /x")
  says("for User-agent `a`, `b`, `c`, `d`, `e` and 2 more.",
       paste("User-agent:", letters[1:7]), "DisallowAITraining: /x")
})

test_that("a canceled row names the Allow that alone stops the block", {
  expect_match(
    ps_message(ps_head, "Allow: /x", "DisallowAITraining: /x"),
    paste("today only because of the Allow on line 2; deleting that Allow",
          "makes Google block paths matching `/x` for User-agent `Googlebot`."),
    fixed = TRUE
  )
  expect_match(
    ps_message(ps_head, "Allow: /x", "DisallowAITraining: /x", "Allow: /x"),
    paste("the Allow on line 2 and any other identical one for these",
          "crawlers; deleting them all makes"),
    fixed = TRUE
  )
  # Each crawler has its own Allow, in its own group.
  expect_match(
    ps_message(ps_head, "Allow: /x", "User-agent: Bingbot", "Allow: /x",
               ps_head, "User-agent: Bingbot", "DisallowAITraining: /x"),
    "line 2 and any other identical one", fixed = TRUE
  )
})

test_that("a redundant row names the line that gives the same rule", {
  already <- function(line, ...) {
    expect_match(ps_message(...), paste(line, "already"), fixed = TRUE)
  }
  already("line 2", ps_head, "Disallow: /x", "DisallowAITraining: /x")
  already("line 3", ps_head, "DisallowAITraining: /x", "Disallow: /x")
  # The real Disallow is named, not the key above.
  d <- ps_text(ps_body(ps_head, "DisallowFoo: /x", "DisallowBar: /x",
                       "Disallow: /x"))
  rows <- d[d$code == "accepted_directive_prefix_redundant", ]
  expect_identical(rows$line, 2:3)
  expect_match(rows$message, "line 4 already", fixed = TRUE)
  # Two crawlers, each given the rule in a group of its own.
  already("lines 2 and 4", ps_head, "Disallow: /x", "User-agent: Bingbot",
          "Disallow: /x", ps_head, "User-agent: Bingbot",
          "DisallowAITraining: /x")
})

test_that("each row advises an empty Disallow, never a deletion", {
  for (name in c("live_path", "canceled", "typo_like", "two_keys")) {
    message <- ps_text(ps_cases[[name]]$body)
    message <- message$message[
      startsWith(message$code, "accepted_directive_prefix_")
    ]
    expect_match(message, "replace the line with an empty `Disallow:`",
                 ignore.case = TRUE, all = TRUE, label = name)
    # Written plainly, a canceled line would still lose to the Allow.
    expect_identical(
      grepl("If you did, write `Disallow: /x`.", message[[1L]], fixed = TRUE),
      name != "canceled", label = name
    )
    expect_no_match(message, "(delete|remove) (the|this) line")
  }
  # A value too long to print is not offered as text to write.
  long <- paste0("/", strrep("a", 80L))
  expect_match(ps_message(ps_head, paste("DisallowAITraining:", long)),
               "write the same value after `Disallow:`.", fixed = TRUE)
})

test_that("a Disallow is not said to repeat a prefix key above it", {
  d <- ps_text(ps_cases$real_twice$body)
  expect_match(d$message[d$code == "duplicate_rule"], "line 3 already",
               fixed = TRUE)
  # Nor where the prefix key keeps its general row, past Google's window.
  d <- ps_text(paste0(ps_cases$real_after$body, "# ", strrep("a", 512001L)))
  expect_identical(ps_rows(d), "2 prefix warning")
})

test_that("look-alike and AI-training notes follow the state", {
  message <- ps_message(ps_head, "Disallow\u2011AI: /x")
  at <- vapply(c("If you did, write", "U+2011", "No crawler operator"),
               function(x) regexpr(x, message, fixed = TRUE)[[1L]], 1L)
  expect_true(all(at > 0L))
  expect_false(is.unsorted(at))
})

test_that("more than ten rows of one state give one row, per state", {
  body <- ps_body(ps_head, paste0("DisallowFoo: /a", 1:11),
                  paste0("DisallowBar: /a", 1:2))
  d <- ps_text(body)
  d <- d[startsWith(d$code, "accepted_directive_prefix"), ]
  expect_identical(d$code, paste0("accepted_directive_prefix_",
                                  c("live", "redundant", "redundant")))
  expect_identical(d$line, c(2L, 13L, 14L))
  expect_match(d$message[[1L]], "on 11 lines", fixed = TRUE)
  every <- robots_validate_text(body, per_line = TRUE)$diagnostics
  expect_identical(sum(every$code == "accepted_directive_prefix_live"), 11L)
})

test_that("an HTML body leaves the row out, as its other findings", {
  body <- ps_body("<html>", ps_head, "DisallowFoo: /x", "</html>")
  expect_identical(ps_rows(ps_text(body)), character())
  every <- robots_validate_text(body, per_line = TRUE)$diagnostics
  expect_identical(ps_rows(every), "3 prefix_live warning")
})

test_that("a group naming thousands of crawlers apart is read", {
  # Each crawler also has a group of its own, so none can stand for another.
  ids <- vapply(0:2999, function(i) {
    paste(letters[i %/% 26L^(0:2) %% 26L + 1L], collapse = "")
  }, "")
  body <- ps_body(paste0("User-agent: ", ids), "DisallowFoo: /x",
                  rbind(paste0("User-agent: ", ids), "Disallow: /y"))
  expect_match(ps_message(body), "and 2995 more.", fixed = TRUE)
})
