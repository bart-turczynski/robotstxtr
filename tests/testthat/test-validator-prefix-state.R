# What the validator says of a key that only starts with `disallow`, which
# Google's parser reads as Disallow (google/robotstxt, robots.cc,
# KeyIsDisallow), by what the line does on Google now. Expected states
# follow RFC 9309 section 2.2.2: an equivalent Allow wins over a Disallow,
# and section 2.2.1: groups naming one crawler are combined.

skip_on_cran()

ps_codes <- c(
  "accepted_directive_prefix", "accepted_directive_prefix_live",
  "accepted_directive_prefix_canceled",
  "accepted_directive_prefix_redundant", "disallow_tied_by_allow",
  "duplicate_rule", "rule_lowercase_escape_twin"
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
  # so it is as real a Disallow as one spelled right.
  typo_before = list(
    body = ps_body(ps_head, "Disalow: /x", "DisallowFoo: /x"),
    rows = "3 prefix_redundant info"
  ),
  typo_after = list(
    body = ps_body(ps_head, "DisallowFoo: /x", "Disalow: /x"),
    rows = "2 prefix_redundant info"
  ),
  typo_and_real = list(
    body = ps_body(ps_head, "DisallowFoo: /x", "Disalow: /x",
                   "Disallow: /x"),
    # Yandex's matcher reads line 4 alone, so it is no repeat of the typo.
    rows = "2 prefix_redundant info"
  ),
  # Google upper-cases a pattern's escapes (robots.cc, MaybeEscapePattern).
  # The key is no twin of the line it repeats, on either side.
  escape_after = list(
    body = ps_body(ps_head, "DisallowFoo: /%C3%A9", "Disallow: /%c3%a9"),
    rows = "2 prefix_redundant info"
  ),
  escape_before = list(
    body = ps_body(ps_head, "Disallow: /%C3%A9", "DisallowFoo: /%c3%a9"),
    rows = "3 prefix_redundant info"
  ),
  # A twin's own row says it repeats line 3, so it has no duplicate row.
  escape_twin = list(
    body = ps_body(ps_head, "DisallowFoo: /%C3%A9", "Disallow: /%C3%A9",
                   "Disallow: /%c3%a9"),
    rows = c("2 prefix_redundant info", "4 rule_lowercase_escape_twin info")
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

# Google's decision for each crawler (rows) on each path (columns).
ps_google <- function(lines, paths = c("/", "/x", "/y", "/%C3%A9")) {
  vapply(paste0("https://example.com", paths), function(url) {
    allowed_by_robots_text(ps_body(lines), rep(url, 2L),
                           c("Googlebot", "Bingbot"))$results$allowed
  }, logical(2L))
}

# The lines a report says do nothing because another gives the same rule.
ps_idle <- function(d) {
  d$line[d$code %in% c("accepted_directive_prefix_redundant",
                       "duplicate_rule")]
}

test_that("Google decides as each state says", {
  seen <- character()
  for (name in names(ps_cases)) {
    lines <- strsplit(ps_cases[[name]]$body, "\n", fixed = TRUE)[[1L]]
    d <- ps_text(ps_cases[[name]]$body)
    idle <- ps_idle(d)
    # A live or canceled line is read without the lines said to repeat it.
    bare <- function(at) replace(lines, setdiff(idle, at), "#")
    for (k in grep("^accepted_directive_prefix_", d$code)) {
      at <- d$line[[k]]
      state <- substring(d$code[[k]], nchar("accepted_directive_prefix_") + 1L)
      seen <- c(seen, state)
      empty <- function(x) replace(x, at, "Disallow:")
      now <- ps_google(bare(at))
      if (state == "live") {
        expect_true(any(!now & ps_google(empty(bare(at)))), label = name)
      } else if (state == "redundant") {
        expect_identical(ps_google(empty(lines)), ps_google(lines),
                         label = name)
      } else {
        expect_identical(ps_google(empty(bare(at))), now, label = name)
        allow <- as.integer(sub(".*Allow on line ([0-9]+).*", "\\1",
                                d$message[[k]]))
        one <- replace(lines, allow, "#")
        all <- replace(lines, lines == lines[[allow]], "#")
        # "any other identical one" is said only where one Allow is left.
        expect_identical(
          identical(ps_google(one), ps_google(lines)),
          grepl("any other identical one", d$message[[k]], fixed = TRUE),
          label = name
        )
        expect_true(any(now & !ps_google(all)), label = name)
      }
    }
  }
  expect_setequal(seen, c("live", "canceled", "redundant"))
})

test_that("deleting every line said to have no effect changes nothing", {
  pool <- c("DisallowFoo: /x", "DisallowBar: /x", "Disalow: /x",
            "Disallow: /x", "Allow: /x")
  files <- expand.grid(a = pool, b = pool, c = pool, stringsAsFactors = FALSE)
  bodies <- c(
    Map(function(a, b, c) c(ps_head, a, b, c, "Disallow: /y"),
        files$a, files$b, files$c),
    # Googlebot is in both groups, Bingbot in the first only.
    Map(function(a, b, c) {
      c(ps_head, "User-agent: Bingbot", a, "Disallow: /y", ps_head, b, c,
        "Disallow: /z")
    }, files$a, files$b, files$c),
    list(c(ps_head, "DisallowFoo: /%C3%A9", "Disallow: /%c3%a9"),
         c(ps_head, "Disallow: /%C3%A9", "DisallowFoo: /%c3%a9",
           "Disalow: /%C3%A9"))
  )
  deleted <- 0L
  for (lines in bodies) {
    idle <- ps_idle(ps_text(ps_body(lines)))
    deleted <- deleted + length(idle)
    if (length(idle) > 0L) {
      expect_identical(ps_google(lines[-idle]), ps_google(lines),
                       label = paste(lines, collapse = " | "))
    }
  }
  expect_gt(deleted, 100L)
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
    says(paste("Google now blocks the whole site for User-agent `Googlebot`,",
               "except where an Allow rule wins."),
         ps_head, paste("DisallowAITraining:", value))
  }
  says(paste("Google now blocks paths matching `/x` for User-agent",
             "`Googlebot`, except where an Allow rule wins."),
       ps_head, "DisallowAITraining: /x")
  # Only the crawlers it blocks: an Allow frees Bingbot, a group of its own
  # already gives Foo the rule.
  says("matching `/x` for User-agent `Googlebot` and `*`, except",
       "User-agent: Bingbot", "Allow: /x", "User-agent: Foo", "Disallow: /x",
       ps_head, "User-agent: Bingbot", "User-agent: Foo", "User-agent: *",
       "User-agent: googlebot", "DisallowAITraining: /x")
  says("for User-agent `a`, `b`, `c`, `d`, `e` and 2 more, except",
       paste("User-agent:", letters[1:7]), "DisallowAITraining: /x")
  # `*` and a blank, whatever follows, is every crawler (robots.cc,
  # HandleUserAgent); a backtick would end the code span.
  says("for User-agent `*` and `foo\\x60bar`, except",
       "User-agent: * x", "User-agent: foo`bar", "DisallowAITraining: /x")
  # Each row names its own crawlers: two rules of one group, then another's.
  rows <- ps_message("User-agent: Bingbot", "Allow: /x", ps_head,
                     "User-agent: Bingbot", "DisallowFoo: /x",
                     "DisallowFoo: /y", "User-agent: Foo", "DisallowFoo: /y")
  named <- c("`Googlebot`", "`Googlebot` and `Bingbot`", "`Foo`")
  expect_identical(
    sub(".* for User-agent (.*), except where.*", "\\1", rows), named
  )
  # A token that runs into a lost line's key names no crawler.
  says("for User-agent `Googlebot`, except",
       "User-agent: FooAllow: /", ps_head, "DisallowAITraining: /x")
})

test_that("a canceled row names the Allow that alone stops the block", {
  expect_match(
    ps_message(ps_head, "Allow: /x", "DisallowAITraining: /x"),
    paste("today only because of the Allow on line 2; without it, Google",
          "would block paths matching `/x` for User-agent `Googlebot`, except",
          "where an Allow rule wins."),
    fixed = TRUE
  )
  expect_match(
    ps_message(ps_head, "Allow: /x", "DisallowAITraining: /x", "Allow: /x"),
    paste("the Allow on line 2 and any other identical one for these",
          "crawlers; without them, Google would block"),
    fixed = TRUE
  )
  # Each crawler has its own Allow, in its own group; the first is named
  # whichever crawler the group names first.
  both <- c(ps_head, "User-agent: Bingbot")
  for (agents in list(both, rev(both))) {
    expect_match(
      ps_message(ps_head, "Allow: /x", "User-agent: Bingbot", "Allow: /x",
                 agents, "DisallowAITraining: /x"),
      "line 2 and any other identical one", fixed = TRUE
    )
  }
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
  # An accepted typo is a real Disallow too, and the first one is named.
  already("line 3", ps_head, "DisallowFoo: /x", "Disalow: /x", "Disallow: /x")
  # Two crawlers, each given the rule in a group of its own.
  both <- c(ps_head, "User-agent: Bingbot")
  for (agents in list(both, rev(both))) {
    already("lines 2 and 4", ps_head, "Disallow: /x", "User-agent: Bingbot",
            "Disallow: /x", agents, "DisallowAITraining: /x")
  }
})

ps_live_advice <- paste(
  "delete the line. If its group has no other line that starts with exactly",
  "`Allow:` or `Disallow:`, colon included, write an empty `Allow:` in its",
  "place, which keeps the next User-agent line out of the group."
)

test_that("each row advises deletion, and an empty Allow for a bare group", {
  for (name in c("live_path", "canceled", "typo_like", "two_keys")) {
    # `DisallowFoo` is a key that no Bing crawler obeys.
    d <- ps_text(gsub("DisallowAITraining", "DisallowFoo",
                      ps_cases[[name]]$body, fixed = TRUE))
    d <- d[startsWith(d$code, "accepted_directive_prefix_"), ]
    live <- d$code == "accepted_directive_prefix_live"
    expect_identical(grepl(ps_live_advice, d$message, fixed = TRUE), live,
                     label = name)
    expect_identical(grepl(paste(
      "Delete the line. If that leaves its group with no rule, write an empty",
      "`Allow:` there, which keeps the next User-agent line out of the group."
    ), d$message, fixed = TRUE), !live, label = name)
    for (text in c("If you did not mean to block this, delete",
                   "If you did, write `Disallow: /x`.")) {
      expect_identical(grepl(text, d$message, fixed = TRUE), live,
                       label = name)
    }
  }
  # A value too long to print is not offered as text to write.
  long <- paste0("/", strrep("a", 80L))
  expect_match(ps_message(ps_head, paste("DisallowAITraining:", long)),
               "write the same value after `Disallow:`.", fixed = TRUE)
})

test_that("a row beside a line only Bing's crawlers obey gives no advice", {
  # robotstxtbing 0.4.0: Bingbot and AdIdxBot obey `Disallow-extra`,
  # `Disallowed` and `Disallow /a`, and neither obeys `disallow /a`.
  note <- paste(
    "The package's Bing matcher reads a line of this file as a rule or",
    "User-agent line for Bingbot and AdIdxBot only, for its field name or",
    "missing colon, so check what those two do before you change this line."
  )
  training <- " No crawler operator documents"
  row <- function(lines, at) {
    d <- ps_text(ps_body(lines))
    d$message[d$line == at & startsWith(d$code, "accepted_directive_prefix_")]
  }
  same <- "%s this line, and line%s not give it the same rule. "
  # list(rules, the line the row is on, what it says before the note)
  for (case in list(
    list("bingbot", c("disallow /a", "Disallow-extra: /a"), 3L,
         sprintf(same, "Bingbot obeys", " 2 does")),
    list("adidxbot", c("disallow /a", "Disallowed: /a"), 3L,
         sprintf(same, "AdIdxBot obeys", " 2 does")),
    list("*", c("disallow /a", "DisallowAITraining: /a"), 3L,
         sprintf(same, "Bingbot obeys", " 2 does")),
    list("bingbot", c("Disallowed: /", "allow /"), 2L,
         "Bingbot obeys this line and follows no identical Allow. "),
    # Line 2 gives AdIdxBot the rule, with no colon.
    list("adidxbot", c("Disallow /a", "Disallowed: /a"), 3L, ""),
    # AdIdxBot does not obey line 3.
    list("adidxbot", c("Disallow /a", "DisallowFoo: /a"), 3L, ""),
    list("bingbot", c("Disallow: /a", "Disallowed: /a"), 3L, ""),
    # Line 3 gives Bingbot the rule, though the row names line 2.
    list("bingbot", c("disallow /x", "Disallow: /x", "Disallow-extra: /x"),
         4L, ""),
    list("bingbot", c("Disallowed: /", "Allow: /"), 2L, ""),
    list("Foo", c("disallow /a", "Disallow-extra: /a"), 3L, ""),
    # The line they alone obey can be another one.
    list("bingbot", c("Disallow: /a", "DisallowFoo: /a", "Disalow: /b"), 3L,
         "")
  )) {
    lines <- c(paste("User-agent:", case[[1L]]), case[[2L]])
    info <- paste(lines, collapse = " | ")
    text <- row(lines, case[[3L]])
    expect_length(text, 1L)
    expect_match(text, paste0(". ", case[[4L]], note, training), fixed = TRUE,
                 info = info)
    expect_no_match(text, "[Dd]elete|keep|correct|`Disallow:`|empty `Allow:`",
                    info = info)
    expect_identical(grepl("obeys? this line", text), nzchar(case[[4L]]),
                     info = info)
  }
  both <- c("User-agent: bingbot", "User-agent: adidxbot", "disallow /a",
            "Disallow-extra: /a")
  expect_match(row(both, 4L), paste0(
    ". Bingbot and AdIdxBot obey this line, and line 3 does not give them ",
    "the same rule. ", note
  ), fixed = TRUE)
  # A live line keeps its advice, and so does a file with no such line.
  expect_match(row(c("User-agent: bingbot", "Disallowed: /a"), 2L),
               "If you did not mean to block this, delete the line.",
               fixed = TRUE)
  expect_match(row(c("User-agent: bingbot", "disallow /a", "DisallowFoo: /a"),
                   3L), "the same rule. Delete the line. If that leaves",
               fixed = TRUE)
})

test_that("a line that keeps groups apart elsewhere gets no advice", {
  note <- paste("Not every crawler groups the lines of this file as Google",
                "does, so check what each does before you change this line.",
                "No crawler operator")
  # Line 5 alone ends Bing's run of bingbot, which would join Foo's without it.
  bing <- c("User-agent: bingbot", "Disallow: /a", "User-agent: bingbot",
            "disallow /a", "DisallowFoo: /a", "User-agent: Foo", "Allow: /a")
  decide <- function(lines, reader, token) {
    robots_evaluate_text_v1(ps_body(lines), "https://example.com/a", token,
                            reader = reader)$results$url_decision
  }
  expect_identical(decide(bing, "bing", "bingbot"), "disallow")
  expect_identical(decide(bing[-5L], "bing", "bingbot"), "allow")
  # The RFC 9309 reader joins lines 1 and 3, which an empty `Allow:` would part.
  rfc <- c("User-agent: a", "DisallowFoo: /a", "User-agent: b", "Allow: /a",
           "User-agent: a", "Disallow: /a")
  expect_identical(decide(rfc, "rfc9309", "a"), "allow")
  expect_identical(decide(replace(rfc, 2L, "Allow:"), "rfc9309", "a"),
                   "disallow")
  for (case in list(list(bing, "redundant"), list(rfc, "redundant"),
                    list(replace(bing, c(2L, 4L), c("Allow: /a", "allow /a")),
                         "canceled"))) {
    d <- ps_text(ps_body(case[[1L]]))
    text <- d$message[d$code == paste0("accepted_directive_prefix_",
                                       case[[2L]])]
    expect_match(text, note, fixed = TRUE)
    expect_no_match(text, "Delete the line")
  }
  d <- ps_text(ps_body(append(bing, "Disallow: /a", 4L)))
  expect_match(d$message[d$code == "accepted_directive_prefix_redundant"],
               "Delete the line", fixed = TRUE)
})

test_that("the advice keeps what each reader decides", {
  decide <- function(reader, token, lines, path = "/x") {
    robots_evaluate_text_v1(
      ps_body(lines), paste0("https://example.com", path), token,
      reader = reader
    )$results$url_decision
  }
  lines <- c("User-agent: *", "Disallow: /", "DisallowAITraining: /")
  readers <- c(google = "Googlebot", bing = "bingbot", yandex = "Yandex")
  for (reader in names(readers)) {
    token <- readers[[reader]]
    expect_identical(decide(reader, token, lines), "disallow", label = reader)
    expect_identical(decide(reader, token, lines[-3L]), "disallow",
                     label = reader)
  }
  # The only rule of a second group for the same crawler: on Yandex an empty
  # Disallow would allow everything, an empty Allow changes nothing.
  lines <- c("User-agent: *", "Disallow: /", "User-agent: *",
             "DisallowAITraining: /", "User-agent: Foo", "Disallow: /y")
  for (reader in names(readers)) {
    expect_identical(
      decide(reader, readers[[reader]], replace(lines, 4L, "Allow:")),
      "disallow", label = reader
    )
  }
  expect_identical(
    decide("yandex", "Yandex", replace(lines, 4L, "Disallow:")), "allow"
  )
  # A group's only rule: without any, the group joins the next one.
  lines <- c(ps_head, "DisallowFoo: /x", "User-agent: Bingbot",
             "Disallow: /y")
  google <- function(lines) decide("google", "Googlebot", lines, "/y")
  expect_identical(google(lines), "allow")
  expect_identical(google(replace(lines, 2L, "Allow:")), "allow")
  expect_identical(google(lines[-2L]), "disallow")
})

# Each reader's decision for `a` and `b` on paths the key's own does not match.
ps_decisions <- function(lines, reader) {
  ask <- expand.grid(path = c("/", "/y", "/z", "/q"), token = c("a", "b"),
                     stringsAsFactors = FALSE)
  robots_evaluate_text_v1(
    ps_body(lines), paste0("https://example.com", ask$path), ask$token,
    reader = reader
  )$results$url_decision
}

# `lines` after the live advice for line `at`, whose group's other rule lines
# are `others`, followed to the letter. The condition is read out of the
# message: the starts it names, or any line Google reads as a rule.
ps_follow <- function(lines, at, others) {
  d <- ps_text(ps_body(lines))
  text <- d$message[d$line == at &
                      d$code == "accepted_directive_prefix_live"]
  exact <- "no other line that starts with exactly `Allow:` or `Disallow:`"
  kept <- if (grepl(exact, text, fixed = TRUE)) {
    startsWith(others, "Allow:") | startsWith(others, "Disallow:")
  } else {
    grepl("^(allow|disallow)", others, ignore.case = TRUE)
  }
  if (any(kept)) lines[-at] else replace(lines, at, "Allow:")
}

test_that("following a live row's advice widens no block elsewhere", {
  # The group's other rule: the package's Bing matcher reads no rule in the
  # first two.
  for (other in c("Disallow /z", "Allow /z", "Disalow: /z", "DisallowBar: /z",
                  "Disallow: /z", "Allow: /z", "Disallow: /z\u00e9")) {
    lines <- c("User-agent: a", "DisallowFoo: /x", other, "User-agent: b",
               "Disallow: /y")
    after <- ps_follow(lines, 2L, other)
    plain <- grepl("^(Allow|Disallow):", other)
    expect_identical(after[[2L]], if (plain) other else "Allow:",
                     label = other)
    for (reader in c("google", "bing", "yandex")) {
      expect_identical(ps_decisions(after, reader),
                       ps_decisions(lines, reader),
                       label = paste(reader, other))
    }
    # The RFC 9309 matcher reads neither line 2 nor a line that is not plain,
    # so it has `a` and `b` in one group until the `Allow:` parts them, as
    # every other reader does. That only lifts b's block on /y from `a`.
    was <- ps_decisions(lines, "rfc9309")
    now <- ps_decisions(after, "rfc9309")
    expect_identical(which(was != now), if (plain) integer() else 2L,
                     label = other)
    expect_identical(now[[2L]], "allow", label = other)
  }
  # Without the `Allow:`, Bing joins `a` to b's group and blocks /y for it.
  for (other in c("Disallow /z", "Allow /z")) {
    lines <- c("User-agent: a", "DisallowFoo: /x", other, "User-agent: b",
               "Disallow: /y")
    expect_identical(ps_decisions(lines, "bing")[[2L]], "allow")
    expect_identical(ps_decisions(lines[-2L], "bing")[[2L]], "disallow")
  }
})

test_that("a redundant row asks for no `Allow:` that would part a group", {
  # Line 2 alone keeps Bing's groups apart, so line 3 can just go; the RFC
  # 9309 matcher has `a` and `b` in one group, which an `Allow:` would part.
  lines <- c("User-agent: a", "DisallowBar: /x", "DisallowFoo: /x",
             "User-agent: b", "Disallow: /y")
  expect_match(ps_message(lines)[[2L]],
               "Delete the line. If that leaves its group with no rule, write",
               fixed = TRUE)
  for (reader in c("google", "bing", "yandex", "rfc9309")) {
    expect_identical(ps_decisions(lines[-3L], reader),
                     ps_decisions(lines, reader), label = reader)
  }
  expect_false(identical(
    ps_decisions(replace(lines, 3L, "Allow:"), "rfc9309"),
    ps_decisions(lines, "rfc9309")
  ))
})

test_that("a redundant key with a lower-case escape is only to be deleted", {
  escape_rows <- function(...) {
    d <- robots_validate_text(ps_body(ps_head, ...))$diagnostics
    d$line[d$code == "rule_lowercase_escape"]
  }
  expect_length(escape_rows("Disallow: /%C3%A9", "DisallowFoo: /%c3%a9"), 0L)
  expect_identical(escape_rows("DisallowFoo: /%c3%a9"), 2L)
})

test_that("a Disallow is not said to repeat a prefix key above it", {
  d <- ps_text(ps_cases$real_twice$body)
  expect_match(d$message[d$code == "duplicate_rule"], "line 3 already",
               fixed = TRUE)
})

test_that("past Google's window a prefix key keeps its repeat row", {
  big <- function(...) {
    d <- ps_text(paste0(ps_body(ps_head, ...), "# ", strrep("a", 512001L)))
    d[d$code %in% c("duplicate_rule", "rule_lowercase_escape_twin"),
      c("line", "code", "message")]
  }
  expect_identical(nrow(big("DisallowFoo: /x", "Disallow: /x")), 0L)
  d <- big("Disallow: /x", "DisallowFoo: /x", "Disallow: /x")
  expect_identical(d$line, 3:4)
  expect_match(d$message, "line 2 already", fixed = TRUE, all = TRUE)
  # As for any rule, a twin is not the line named. Yandex's matcher ignores
  # a raw pattern and a prefix key alike, so the second adds nothing there.
  d <- big("Disallow: /%c3%a9", "Disallow: /%C3%A9", "DisallowFoo: /%C3%A9")
  expect_match(d$message[d$line == 4L], "line 3 already", fixed = TRUE)
  expect_identical(big("Disallow: /\u00e9", "DisallowFoo: /%C3%A9")$line, 3L)
  # Nor is a rule it applies a repeat of one it ignores.
  d <- big("Disalow: /x", "Disallow: /x", "DisallowFoo: /x")
  expect_identical(d$line, 4L)
})

test_that("a key with no state of its own says what is known", {
  general <- function(d) {
    d$message[d$code == "accepted_directive_prefix"]
  }
  says <- function(text, ...) {
    expect_match(general(ps_text(ps_body(...))), text, fixed = TRUE)
  }
  says("Its value is empty, so it blocks nothing.", ps_head, "DisallowFoo:")
  says("Its value does not start with `/` or `*`, so it matches no path.",
       ps_head, "DisallowFoo: x")
  expect_match(general(ps_text(ps_cases$oversized$body)),
               "so what the line does on Google is not stated.", fixed = TRUE)
  cut <- function(...) {
    body <- paste0(ps_body(...), strrep("# pad\n", 100L))
    general(ps_fetch(body, 200L)$diagnostics)
  }
  expect_match(cut(ps_head, "DisallowFoo: /x"), paste(
    "Google applies it as `Disallow: /x` to the crawlers of its group:",
    "`Googlebot`. The body was cut, and lines past the cut were not read."
  ), fixed = TRUE)
  tie <- paste("It has no effect now: the Allow on line 2 has the identical",
               "pattern and Allow wins ties; removing that Allow")
  expect_match(cut(ps_head, "Allow: /x", "DisallowFoo: /x"),
               paste(tie, "would make it block."), fixed = TRUE)
  expect_match(cut(ps_head, "Allow: /x", "DisallowFoo: /x", "Allow: /x"),
               paste(tie, "and any other identical one would make it block."),
               fixed = TRUE)
  # No state: a line in no group, and a group naming no crawler.
  bare <- paste("RFC 9309 defines no such record. Bing and Yandex may read",
                "this line differently.")
  says(bare, "DisallowFoo: /x")
  nobody <- c("User-agent: FooAllow: /", "DisallowFoo: /x")
  says(bare, nobody)
  # Nor is Google said to apply a line whose one real crawler an Allow frees.
  says(bare, ps_head, "Allow: /x", ps_head, nobody)
  expect_match(cut(nobody), bare, fixed = TRUE)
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
  expect_match(ps_message(body), "and 2995 more, except", fixed = TRUE)
})
