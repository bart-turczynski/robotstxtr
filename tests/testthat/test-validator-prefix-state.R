# What the validator says of a key that only starts with `disallow`, which
# Google's parser reads as Disallow (google/robotstxt, robots.cc,
# KeyIsDisallow), by what the line does on Google now. Expected states
# follow RFC 9309 section 2.2.2: an equivalent Allow wins over a Disallow,
# and section 2.2.1: groups naming one crawler are combined.

ps_codes <- c(
  "accepted_directive_prefix", "accepted_directive_prefix_live",
  "accepted_directive_prefix_cancelled",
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
    rows = "2 prefix warning"
  ),
  live_path = list(
    body = ps_body(ps_head, "DisallowAITraining: /x"),
    rows = "2 prefix warning"
  ),
  canceled = list(
    body = ps_body(ps_head, "Allow: /x", "DisallowAITraining: /x"),
    rows = c("3 disallow_tied_by_allow warning", "3 prefix warning")
  ),
  canceled_twice = list(
    body = ps_body(ps_head, "Allow: /x", "DisallowAITraining: /x",
                   "Allow: /x"),
    rows = c("3 disallow_tied_by_allow warning", "3 prefix warning",
             "4 duplicate_rule info")
  ),
  real_before = list(
    body = ps_body(ps_head, "Disallow: /x", "DisallowAITraining: /x"),
    rows = c("3 duplicate_rule info", "3 prefix warning")
  ),
  real_after = list(
    body = ps_body(ps_head, "DisallowAITraining: /x", "Disallow: /x"),
    rows = c("2 prefix warning", "3 duplicate_rule info")
  ),
  real_and_allow = list(
    body = ps_body(ps_head, "Allow: /x", "DisallowAITraining: /x",
                   "Disallow: /x"),
    rows = c("3 disallow_tied_by_allow warning", "3 prefix warning",
             "4 disallow_tied_by_allow warning", "4 duplicate_rule info")
  ),
  two_keys = list(
    body = ps_body(ps_head, "DisallowAITraining: /x", "DisallowFoo: /x"),
    rows = c("2 prefix warning", "3 duplicate_rule info", "3 prefix warning")
  ),
  typo_like = list(
    body = ps_body(ps_head, "Disallowed: /x"),
    rows = "2 prefix warning"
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
    rows = c("4 duplicate_rule info", "4 prefix warning")
  ),
  # Only Bingbot's other group holds the Disallow.
  merged_in_part = list(
    body = ps_body("User-agent: Bingbot", "Disallow: /x", ps_head,
                   "User-agent: Bingbot", "DisallowAITraining: /x"),
    rows = "5 prefix warning"
  ),
  # An identical Allow frees Bingbot only.
  tied_in_part = list(
    body = ps_body("User-agent: Bingbot", "Allow: /x", ps_head,
                   "User-agent: Bingbot", "DisallowAITraining: /x"),
    rows = "5 prefix warning"
  ),
  # Two Disallow lines below the key repeat each other too.
  real_twice = list(
    body = ps_body(ps_head, "DisallowAITraining: /x", "Disallow: /x",
                   "Disallow: /x"),
    rows = c("2 prefix warning", "3 duplicate_rule info",
             "4 duplicate_rule info")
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
  # An identical Allow read before the cut.
  x <- ps_fetch(paste0(ps_cases$canceled$body, pad), 200L)
  expect_identical(ps_rows(x$diagnostics), ps_cases$canceled$rows)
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
