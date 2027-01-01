# The text that Cloudflare puts above a site's own robots.txt
# (R/validate-cloudflare.R). The long block is the example of Cloudflare's page,
# as read on 2027-01-01.

skip_on_cran()

cf_first <- "# BEGIN Cloudflare Managed content"
cf_last <- "# END Cloudflare Managed Content"

cf_names <- c("Amazonbot", "Applebot-Extended", "Bytespider", "CCBot",
              "ClaudeBot", "Google-Extended", "GPTBot", "meta-externalagent")

cf_block <- c(
  cf_first, "", "User-Agent: *",
  "Content-signal: search=yes, ai-train=no, use=reference", "Allow: /", "",
  rbind(paste("User-agent:", cf_names), "Disallow: /", ""), cf_last
)

# The same rules without the two markers: comments of the same length, so the
# line numbers stay.
cf_plain <- replace(cf_block, c(1L, length(cf_block)), "# nothing")

cf_rows <- function(lines, code = NULL, ...) {
  d <- robots_validate_text(paste0(lines, "\n", collapse = ""), ...)$diagnostics
  if (is.null(code)) d else d[d$code %in% code, , drop = FALSE]
}

cf_ask <- function(lines, token, reader, path = "/") {
  got <- robots_evaluate_text_v1(
    paste0(lines, "\n", collapse = ""), paste0("https://example.com", path),
    token, reader = reader
  )$results
  paste(got$url_decision, got$matched_line)
}

test_that("the markers are found once each, in order, and byte for byte", {
  block <- function(...) cloudflare_block(lapply(c(...), charToRaw))
  expect_identical(block("a", cf_first, "b", cf_last),
                   c(first = 2L, last = 4L))
  expect_null(block("a", "b"))
  expect_null(cloudflare_block(list()))
  expect_null(block(cf_first, "b"))
  expect_null(block("b", cf_last))
  expect_null(block(cf_last, "b", cf_first))
  expect_null(block(cf_first, "b", cf_last, cf_first, "b", cf_last))
  expect_null(block(cf_first, cf_first, "b", cf_last))
  expect_null(block(cf_first, "b", cf_last, cf_last))
  expect_null(block(toupper(cf_first), "b", cf_last))
  expect_null(block(cf_first, "b", sub("Content", "content", cf_last)))
  expect_null(block(paste0(cf_first, "."), "b", cf_last))
  expect_identical(cloudflare_holds(c(first = 2L, last = 4L), 1:5),
                   1:5 == 3L)
  expect_identical(cloudflare_holds(NULL, 1:2), c(FALSE, FALSE))
})

test_that("a tie says that the Allow is Cloudflare's, and how to block again", {
  site <- c("User-agent: *", "Disallow: /")
  lines <- c(cf_block, site)
  row <- cf_rows(lines, "disallow_tied_by_allow")
  expect_identical(row$line, 33L)
  expect_identical(row$severity, "warning")
  expect_match(row$message, paste(
    "With Allow: / this Disallow: / blocks nothing. Line 5 is in text marked",
    "as Cloudflare's. To block these crawlers, write `Disallow: /*` on line",
    "33: it is longer than `Allow: /`, so it wins in the package's Google and",
    "Bing matchers, but not in its Yandex matcher. Cloudflare documents",
    "(November 2026) that it adds such text only while \"Enable Bot Preference",
    "Sync\" is on, in Security Settings under \"AI Crawler and Agent access",
    "policies\"."
  ), fixed = TRUE)
  group <- cf_rows(lines, "user_agent_repeated_group")
  expect_match(group$message, paste(
    "the rules of both groups together. Line 3 is in text marked as",
    "Cloudflare's, which Cloudflare puts above a site's own file, so these",
    "groups stay apart."
  ), fixed = TRUE)
  expect_no_match(group$message, "in one group", fixed = TRUE)
  # What the row promises of each matcher.
  fixed <- replace(lines, 33L, "Disallow: /*")
  for (reader in c("google", "bing", "yandex", "rfc9309")) {
    expect_identical(cf_ask(lines, "QuxBot", reader), "allow 5")
    expect_identical(
      cf_ask(fixed, "QuxBot", reader),
      if (reader %in% c("google", "bing")) "disallow 33" else "allow 5"
    )
  }
  adv_none(lines)
})

test_that("without the markers every row keeps its text", {
  site <- c("User-agent: *", "Disallow: /", "", "User-agent: GPTBot",
            "Allow: /")
  marked <- cf_rows(c(cf_block, site))
  plain <- cf_rows(c(cf_plain, site))
  expect_match(marked$message, "marked as Cloudflare's", fixed = TRUE,
               all = FALSE)
  expect_no_match(plain$message, "Cloudflare", fixed = TRUE)
  expect_match(plain$message, paste(
    "If the groups came from separate blocks, put their rules in one group."
  ), fixed = TRUE, all = FALSE)
  # Half a block, or two, is none.
  for (lines in list(
    c(replace(cf_block, 31L, "# nothing"), site),
    c(replace(cf_block, 1L, "# nothing"), site),
    c(cf_block, site, cf_first, "", cf_last)
  )) {
    expect_identical(cf_rows(lines)[seq_len(nrow(plain)), "message"],
                     plain$message)
  }
})

test_that("a tie says that the Disallow is Cloudflare's", {
  lines <- c(cf_block, "User-agent: GPTBot", "Allow: /", "", "User-agent: *",
             "Disallow: /tmp/")
  row <- cf_rows(lines, "disallow_tied_by_allow")
  expect_identical(row$line, 26L)
  expect_match(row$message, paste(
    "this Disallow: / blocks nothing. The Disallow is in text marked as",
    "Cloudflare's, the Allow is not. If these crawlers are meant to be let in,",
    "nothing needs doing; if not, it is the Allow that has to change, not the",
    "marked text.$"
  ))
  # No advice to change a marked line, here or in the rows beside it.
  expect_no_match(row$message, "Keep the line", fixed = TRUE)
  wild <- cf_rows(lines, "allow_reopens_wildcard_disallow")
  expect_match(wild$message, "repeat the Disallow on line 36 in the group at")
  expect_match(wild$message, "at line 32.", fixed = TRUE)
  adv_none(lines)
})

test_that("a group that other crawlers share gets the advice in its own row", {
  lines <- c(cf_block, "User-agent: *", "User-agent: Foo", "Disallow: /")
  row <- cf_rows(lines, "user_agent_repeated_group")
  expect_identical(row$severity, "warning")
  expect_match(row$message, paste(
    "so that Disallow does not block those crawlers. It still blocks Foo. To",
    "block those crawlers, write `Disallow: /[*]` on line 34: .* Line 3 is in",
    "text marked as Cloudflare's"
  ))
  adv_none(lines)
})

test_that("no advice is given that would not block", {
  for (rule in c("Allow: /*", "Allow: /*$")) {
    lines <- c(cf_block, "User-agent: *", "Disallow: /", rule)
    row <- cf_rows(lines, "disallow_tied_by_allow")
    expect_match(row$message, "Line 5 is in text marked", fixed = TRUE)
    expect_no_match(row$message, "To block", fixed = TRUE)
  }
  # A rule can follow the lines that were read.
  lines <- c(cf_block, "User-agent: *", "Disallow: /", "# cut")
  body <- charToRaw(paste(lines, collapse = "\n"))
  cut <- validate_document_bytes(body, "s", "network", body_truncated = TRUE,
                                 max_bytes = length(body))$diagnostics
  cut <- cut$message[cut$code == "disallow_tied_by_allow"]
  expect_match(cut, "Line 5 is in text marked", fixed = TRUE)
  expect_no_match(cut, "To block", fixed = TRUE)
  # Both sides in the marked text, and another pattern.
  both <- append(cf_block, c("Disallow: /"), 5L)
  expect_match(cf_rows(both, "disallow_tied_by_allow")$message,
               "Both lines are in text marked as Cloudflare's.$")
  other <- c(append(cf_block, "Allow: /a", 5L), "User-agent: *",
             "Disallow: /a")
  expect_match(cf_rows(other, "disallow_tied_by_allow")$message,
               "Line 6 is in text marked as Cloudflare's.$")
})

test_that("an empty Disallow beside a marked block is the line to change", {
  lines <- c(cf_block, "User-agent: GPTBot", "Disallow:")
  row <- cf_rows(lines, "empty_disallow_with_full_block")
  expect_match(row$message, paste(
    "Line 26 is in text marked as Cloudflare's. If GPTBot is meant to be let",
    "in, change line 33 to `Allow: /`; if it is meant to be kept out, change",
    "line 33 to `Disallow: /`."
  ), fixed = TRUE)
  adv_none(lines)
  plain <- cf_rows(c(cf_plain, lines[32:33]), "empty_disallow_with_full_block")
  expect_match(plain$message, "change line 26 to an empty", fixed = TRUE)
})

test_that("other rows name no marked line to change", {
  # A policy that blocks user-triggered fetchers can add this name.
  agent <- append(cf_block, c("User-agent: ChatGPT-User", "Disallow: /", ""),
                  6L)
  row <- cf_rows(agent, "named_group_not_obeyed")
  expect_identical(nrow(row), 1L)
  expect_no_match(row$message, "in this group", fixed = TRUE)
  adv_none(agent)
  # A misspelled key that the marked Allow cancels.
  prefix <- c(cf_block, "User-agent: *", "DisallowAITraining: /",
              "Disallow: /tmp/")
  expect_match(cf_rows(prefix, "accepted_directive_prefix_canceled")$message,
               "Line 5 is in text marked as Cloudflare's.$")
})
