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

# Whether each of `path` may be fetched.
cf_ask_all <- function(lines, token, reader, path) {
  robots_evaluate_text_v1(
    paste0(lines, "\n", collapse = ""), paste0("https://example.com", path),
    token, reader = reader
  )$results$url_decision == "allow"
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
  expect_null(block("# BEGIN Cloudflare Managed Content", "b", cf_last))
  expect_null(block(cf_first, "b", "# END Cloudflare Managed content"))
  expect_null(block(paste0(cf_first, "."), "b", cf_last))
  expect_identical(cloudflare_holds(c(first = 2L, last = 4L), 1:5),
                   1:5 == 3L)
  expect_identical(cloudflare_holds(NULL, 1:2), c(FALSE, FALSE))
})

test_that("a tie says that the Allow is Cloudflare's", {
  site <- c("User-agent: *", "Disallow: /")
  lines <- c(cf_block, site)
  row <- cf_rows(lines, "disallow_tied_by_allow")
  expect_identical(row$line, 33L)
  expect_identical(row$severity, "warning")
  expect_match(row$message, paste(
    "With Allow: / this Disallow: / blocks nothing. Line 5 is in text marked",
    "as Cloudflare's."
  ), fixed = TRUE)
  group <- cf_rows(lines, "user_agent_repeated_group")
  expect_identical(group$message, paste(
    "`User-agent: *` (line 32) names the same crawlers as line 3, which is in",
    "text marked as Cloudflare's. Google, Bing and Yandex merge the two",
    "groups. `Allow: /` on line 5 cancels the site's own `Disallow: /` on line",
    "33."
  ))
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
    "Cloudflare's.$"
  ))
  wild <- cf_rows(lines, "allow_reopens_wildcard_disallow")
  expect_no_match(wild$message, "repeat the Disallow", fixed = TRUE)
  adv_none(lines)
})

test_that("a shared group says which crawler is still blocked", {
  lines <- c(cf_block, "User-agent: *", "User-agent: Foo", "Disallow: /")
  row <- cf_rows(lines, "user_agent_repeated_group")
  expect_identical(row$severity, "warning")
  expect_match(row$message, paste(
    "^`User-agent: [*]` [(]line 32[)] names the same crawlers as line 3, which",
    "is in text marked as Cloudflare's[.] .* so that Disallow does not block",
    "those crawlers[.] It still blocks Foo[.]$"
  ))
  adv_none(lines)
})

test_that("the row on two groups describes the rules they share", {
  said <- function(...) {
    lines <- c(cf_block, ...)
    adv_none(lines)
    row <- cf_rows(lines, "user_agent_repeated_group")
    expect_length(row$message, 1L)
    sub("^.* merge the two groups[.] ?", "", row$message)
  }
  expect_identical(
    said("User-agent: *", "Disallow: /tmp/", "Allow: /tmp/a"),
    paste("Nothing needs to change here: `Allow: /` on line 5 cancels none of",
          "the site's own rules.")
  )
  expect_identical(said("User-agent: *", "Disallow: *"), "")
  gptbot <- "User-agent: GPTBot"
  expect_identical(said(gptbot, "Allow: /"), paste(
    "The site's own `Allow: /` on line 33 wins over `Disallow: /` on line 26."
  ))
  expect_identical(said(gptbot, "Disallow:"), "")
  expect_identical(
    said(gptbot, "Disallow: /"),
    "Both groups have `Disallow: /`. Nothing needs to change here."
  )
  expect_identical(said(gptbot, "Disallow: /tmp/"), paste(
    "`Disallow: /` on line 26 also blocks paths outside the site's own",
    "Disallow rules."
  ))
  # The site's group first, and two of them.
  first <- cf_rows(c("User-agent: *", "Disallow: /a", "", cf_block),
                   "user_agent_repeated_group")
  expect_match(first$message, paste(
    "^`User-agent: [*]` [(]line 6[)], in text marked as Cloudflare's, names",
    "the same crawlers as line 1[.]"
  ))
  two <- cf_rows(c(cf_block, "User-agent: *", "Disallow: /a", "",
                   "User-agent: *", "Disallow: /"), "user_agent_repeated_group")
  expect_match(two$message[[2L]], paste(
    "as lines 3 and 32; line 3 is in text marked as Cloudflare's. Google, Bing",
    "and Yandex merge these groups."
  ), fixed = TRUE)
  # Lines that nobody read can hold other rules.
  body <- charToRaw(paste(c(cf_block, "User-agent: *", "Disallow: /a", "#"),
                          collapse = "\n"))
  cut <- validate_document_bytes(body, "s", "network", body_truncated = TRUE,
                                 max_bytes = length(body))$diagnostics
  expect_no_match(cut$message[cut$code == "user_agent_repeated_group"],
                  "Nothing needs to change", fixed = TRUE)
})

test_that("what the row says of the site's rules holds in every matcher", {
  sets <- list("Disallow: /", "Allow: /", "Disallow: /a", "Disallow: /*",
               c("Disallow: /a", "Allow: /a/b"),
               c("Disallow: /", "Allow: /a/b"),
               c("Disallow: /a", "Allow: /"))
  path <- c("/", "/a", "/a/b", "/z")
  asked <- function(lines, token) {
    vapply(c("google", "bing", "yandex", "rfc9309"), function(reader) {
      cf_ask_all(lines, token, reader, path)
    }, logical(length(path)))
  }
  texts <- character()
  for (token in c("*", "GPTBot")) {
    for (own in sets) {
      lines <- c(cf_block, paste("User-agent:", token), own)
      name <- if (token == "*") "QuxBot" else token
      text <- cf_rows(lines, "user_agent_repeated_group")$message
      texts <- c(texts, sub("^.* groups[.] ?", "", text))
      got <- asked(lines, name)
      label <- paste(c(token, own), collapse = " | ")
      without <- asked(replace(lines, if (token == "*") 5L else 26L,
                               "Allow: /none"), name)
      has <- function(x) {
        grepl(x, text, fixed = TRUE)
      }
      if (has("cancels none")) expect_identical(got, without, label = label)
      if (has("cancels the site's own") || has("wins over `Disallow: /`")) {
        expect_true(all(got[4L, ]), label = label)
      }
      if (has("Both groups have") || has("also blocks paths")) {
        expect_false(any(got), label = label)
      }
    }
  }
  # Every kind of text came up, and the empty one.
  expect_length(unique(gsub("line [0-9]+", "line", texts)), 6L)
})

test_that("nothing is said of the site's rules where a reader differs", {
  allow <- c(cf_first, "User-agent: *", "Allow: /", cf_last)
  block <- c(cf_first, "User-agent: GPTBot", "Disallow: /", cf_last)
  pair <- c(cf_first, "# Training crawlers", "User-agent: GPTBot",
            "User-agent: ClaudeBot", "Disallow: /", cf_last)
  star <- "User-agent: *"
  gptbot <- "User-agent: GPTBot"
  facts <- list(
    # Bing doesn't read a rule without its colon, or GPTBot/1 as GPTBot.
    c(allow, star, "Disallow /*"),
    c(block, gptbot, "Allow /"),
    c(block, gptbot, "Disallow: /", "User-agent: GPTBot/1", "Allow: /"),
    # An inner `$` has no length for the RFC 9309 matcher.
    c(allow, star, "Disallow: /$*"),
    c(block, gptbot, "Allow:"),
    c(block, gptbot, "Disallow: /a", gptbot, "Disallow: /"),
    # The first rule after the marked text belongs to its last group.
    c(pair, "Allow: /", gptbot, "Disallow: /")
  )
  for (lines in facts) {
    rows <- cf_rows(lines, "user_agent_repeated_group")
    expect_match(rows$message[[1L]], "merge the two groups[.]$")
  }
  # No way to block again where Bing reads the groups otherwise.
  for (apart in list(c("UserAgent: *", "User-agent: Fox"),
                     c(star, "Crawl-delay: 5", "User-agent: Fox"))) {
    rows <- cf_rows(c(allow, apart, "Disallow: /"))
    expect_in("user_agent_repeated_group", rows$code)
    expect_no_match(rows$message, "To block", fixed = TRUE)
  }
})

test_that("no row asks to put marked groups or lines together", {
  twice <- cf_rows(c(cf_first, "User-agent: GPTBot", "User-agent: GPTBot",
                     "Disallow: /", cf_last), "user_agent_duplicate_in_group")
  expect_match(twice$message, paste(
    "with or without this line. Line 3 is in text marked as Cloudflare's.$"
  ))
  same <- cf_rows(c(cf_first, "# x", "User-agent: GPTBot", "Disallow: /",
                    cf_last, "User-agent: Fox", "Disallow: /"),
                  "user_agent_groups_same_rules", per_line = TRUE)
  expect_identical(same$message, paste(
    "The group at line 3 and the group at line 6 give their crawlers the same",
    "rules, as written. Line 3 is in text marked as Cloudflare's."
  ))
})

test_that("ties name the marked lines even for other patterns", {
  # Both sides in the marked text, and another pattern.
  both <- append(cf_block, "Disallow: /", 5L)
  expect_match(cf_rows(both, "disallow_tied_by_allow")$message,
               "Both lines are in text marked as Cloudflare's.$")
  other <- c(append(cf_block, "Allow: /a", 5L), "User-agent: *",
             "Disallow: /a")
  expect_match(cf_rows(other, "disallow_tied_by_allow")$message,
               "Line 6 is in text marked as Cloudflare's.$")
})

test_that("an empty Disallow beside a marked block gets no edit", {
  lines <- c(cf_block, "User-agent: GPTBot", "Disallow:")
  row <- cf_rows(lines, "empty_disallow_with_full_block")
  expect_match(row$message, "Line 26 is in text marked as Cloudflare's.$")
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

# --- One row for the text (#281) ---------------------------------------------

cf_folded <- c("content_signal_directive", "user_agent_groups_same_rules",
               "agent_family_partial")

test_that("canonical message: cloudflare_managed_text", {
  rows <- cf_rows(cf_block)
  expect_snapshot(rows$message)
})

test_that("Cloudflare's text alone gives one row, and all of them if asked", {
  report <- robots_validate_text(paste0(cf_block, "\n", collapse = ""))
  rows <- report$diagnostics
  expect_identical(rows$code, "cloudflare_managed_text")
  expect_identical(rows$severity, "info")
  expect_identical(rows$line, 1L)
  expect_identical(report$documents$validation_status, "valid")
  # What was a warning, and what says whom a group binds, is in the row.
  all <- cf_rows(cf_block, per_line = TRUE)
  plain <- cf_rows(cf_plain, per_line = TRUE)
  expect_match(rows$message, all$message[all$code == cf_folded[[1L]]],
               fixed = TRUE)
  expect_match(rows$message, paste(
    "The group that names `Google-Extended` on line 22 also applies to",
    "GoogleAgent-URLContext"
  ), fixed = TRUE)
  one <- all$code == "cloudflare_managed_text"
  other <- all$code[!one] != "user_agent_groups_same_rules"
  expect_identical(all$code[!one], plain$code)
  expect_identical(all$message[!one][other], plain$message[other])
  expect_setequal(plain$code, cf_folded)
  expect_no_match(all$message[one], "left out", fixed = TRUE)
})

test_that("a fault of the site's own keeps every row it had", {
  sites <- list(
    c("User-agent: *", "Disallow: /"),
    c("User-agent: GPTBot", "Allow: /", "", "User-agent: *", "Disallow: /tmp"),
    c("User-agent: *", "Content-Signal: search=yes", "Disallow: private"),
    c("User-agent: foo", "Disallow: /a", "", "User-agent: bar",
      "Disallow: /a", "", "User-agent: PerplexityBot", "Disallow: /b"),
    c("User-agent: CCBot", "Disallow:", "", "Dissallow: /x", "nonsense")
  )
  for (site in sites) {
    lines <- c(cf_block, site)
    got <- cf_rows(lines)
    all <- cf_rows(lines, per_line = TRUE)
    left_out <- !paste(all$line, all$code) %in% paste(got$line, got$code)
    expect_in(all$code[left_out], cf_folded)
    expect_true(all(all$line[left_out] < length(cf_block)))
    one <- got$code == "cloudflare_managed_text"
    expect_identical(sum(one), 1L)
    expect_identical(got$message[!one], all$message[!left_out][!one])
  }
})

test_that("rows that speak of the site's own lines too are kept", {
  # The site names a crawler of OpenAI itself.
  own <- cf_rows(c(cf_block, "User-agent: OAI-SearchBot", "Disallow: /a"))
  expect_match(own$message[own$code == "agent_family_partial"],
               "not `ChatGPT-User`", fixed = TRUE)
  # Two groups of its own could be one, and none of the marked ones with them.
  pair <- cf_rows(c(cf_block, "User-agent: foo", "Disallow: /", "",
                    "User-agent: bar", "Disallow: /"), cf_folded[[2L]])
  expect_identical(pair$line, 32L)
  expect_match(pair$message, "The group at line 32 and the group at line 35",
               fixed = TRUE)
  # Google's own row says whom its group binds, once.
  google <- cf_rows(c(cf_block, "User-agent: Google-Agent", "Disallow: /a"))
  expect_length(grep("GoogleAgent-URLContext", google$message, fixed = TRUE),
                1L)
})

test_that("text that isn't as Cloudflare writes it hides nothing", {
  changed <- list(
    replace(cf_block, 4L, "Content-signal: typo"),
    replace(cf_block, 4L, "Content-signal:"),
    append(cf_block, cf_block[[4L]], 4L),
    replace(cf_block, 7L, "User-agent: LocalBot"),
    append(cf_block, "Disallow: /a", 5L),
    replace(cf_block, 5L, "Disallow: /"),
    replace(cf_block, 5L, "Allow: /a"),
    append(cf_block, "# a note", 5L),
    append(cf_block, "User-agent: foo", 6L),
    append(cf_block, "Sitemap: https://example.com/s.xml", 6L),
    replace(cf_block, 7L, "User-agent: Amazonbot "),
    replace(cf_block, 8L, "Disallow:"),
    cf_block[-5L],
    cf_block[-length(cf_block)], cf_block[-1L],
    c(cf_block, cf_first, "", cf_last)
  )
  for (lines in changed) {
    rows <- cf_rows(lines)
    expect_false("cloudflare_managed_text" %in% rows$code)
    expect_identical(rows, cf_rows(lines, per_line = TRUE))
    expect_in(cf_folded, rows$code)
  }
  empty <- cf_rows(c(cf_first, cf_last, "User-agent: *", "Disallow: /a"))
  expect_false("cloudflare_managed_text" %in% empty$code)
  nul <- charToRaw(paste0(cf_block, "\n", collapse = ""))
  nul[[which(nul == as.raw(0x0a))[[8L]] - 1L]] <- as.raw(0L)
  nul <- robots_validate_text(nul)$diagnostics
  expect_false("cloudflare_managed_text" %in% nul$code)
  # Past Google's window the checks see only a part of the file.
  long <- c(cf_block, rep(paste0("#", strrep("x", 998L)), 520L))
  expect_in(cf_folded[-2L], cf_rows(long)$code)
})

test_that("a policy heading can introduce groups with paired names", {
  lines <- c(cf_first, "User-agent: *",
             "Content-signal: search=yes,ai-train=no", "Allow: /",
             "# Training crawlers", "User-agent: GPTBot",
             "User-agent: ClaudeBot", "Disallow: /", cf_last)
  expect_identical(cf_rows(lines)$code, "cloudflare_managed_text")
  expect_in("content_signal_directive", cf_rows(lines, per_line = TRUE)$code)
  for (changed in list(replace(lines, 5L, "# other crawlers"),
                       append(lines, lines[[5L]], 5L),
                       replace(lines, 8L, "Disallow: /a"))) {
    expect_identical(cf_rows(changed), cf_rows(changed, per_line = TRUE))
    expect_in("content_signal_directive", cf_rows(changed)$code)
  }
})

test_that("a block without signals, or with one crawler, is read too", {
  few <- cf_block[c(1:3, 5:8, 31L)]
  rows <- cf_rows(few)
  expect_identical(rows$code, "cloudflare_managed_text")
  expect_no_match(rows$message, "Content-Signal", fixed = TRUE)
  expect_no_match(rows$message, "Google-Extended", fixed = TRUE)
  expect_identical(cf_rows(cf_block[c(1L, 7:31)])$code,
                   "cloudflare_managed_text")
})

test_that("a cut file keeps the row", {
  body <- charToRaw(paste(c(cf_block, "User-agent: *", "Disallow: /a", "#"),
                          collapse = "\n"))
  cut <- validate_document_bytes(body, "s", "network", body_truncated = TRUE,
                                 max_bytes = length(body))$diagnostics
  expect_true("cloudflare_managed_text" %in% cut$code)
  expect_false("content_signal_directive" %in% cut$code)
})

test_that("a prefix rule can follow the marked text without a tie", {
  lines <- c(cf_first, "User-agent: *", "Allow: /", cf_last,
             "DisallowAITraining: /a")
  rows <- cf_rows(lines)
  expect_in(5L, rows$line)
  expect_no_match(rows$message, "Line NA", fixed = TRUE)
})

test_that("no edit is suggested for an exception or a shared group", {
  allow <- c(cf_first, "User-agent: *", "Allow: /", cf_last)
  for (site in list(
    c("User-agent: *", "Disallow: /", "Allow: */"),
    c("User-agent: *", "User-agent: Fox", "Disallow: /",
      "User-agent: Fox", "Allow: /"),
    c("User-agent: *", "Disallow: /", "User-agent: *", "Allow: /a")
  )) {
    rows <- cf_rows(c(allow, site))
    expect_in("user_agent_repeated_group", rows$code)
    expect_no_match(rows$message, "To block", fixed = TRUE)
  }
})

test_that("the group that ChatGPT-User also follows gets no edit", {
  agent <- "User-agent: OAI-SearchBot"
  rows <- cf_rows(c(cf_first, "# AI Agents", agent, "Disallow: /", cf_last,
                    agent, "Allow: /"))
  expect_in("user_agent_repeated_group", rows$code)
  expect_no_match(rows$message, "To block", fixed = TRUE)
})

test_that("two groups near the size limit get no edits to add up", {
  agents <- c("User-agent: GPTBot", "User-agent: ClaudeBot")
  lines <- c(cf_first, rbind(agents, "Disallow: /"), cf_last,
             rbind(agents, "Disallow: /a"))
  padding <- rep(paste0("#", strrep("x", 998L)), 499L)
  size <- sum(nchar(lines) + 1L)
  padded <- c(padding, paste0("#", strrep("x", 988L - size - 2L)), lines)
  expect_equal(sum(nchar(padded) + 1L), 499988L)
  for (body in list(padded, lines)) {
    rows <- cf_rows(body, "user_agent_repeated_group")
    expect_equal(nrow(rows), 2L)
    expect_no_match(rows$message, "To let", fixed = TRUE)
  }
})

test_that("only the marked line of a duplicate is identified as marked", {
  agent <- "User-agent: GPTBot"
  rows <- cf_rows(c(cf_first, agent, cf_last, agent, "Disallow: /"),
                  "user_agent_duplicate_in_group")
  expect_match(rows$message, "Line 2 is in text marked", fixed = TRUE)
  joined <- cf_rows(c(cf_first, agent, "", "User-agent: ClaudeBot",
                      "Disallow: /", cf_last), "user_agent_joined_across_blank")
  expect_equal(nrow(joined), 1L)
  expect_no_match(joined$message, "remove the blank", fixed = TRUE)
})

test_that("policy headings are distinct without regard to case", {
  lines <- c(cf_first, "# Training crawlers", "User-agent: GPTBot",
             "Disallow: /", "# training crawlers", "User-agent: ClaudeBot",
             "Disallow: /", cf_last)
  expect_false("cloudflare_managed_text" %in% cf_rows(lines)$code)
})

test_that("a single site-wide block gets one tested edit in the tie row", {
  for (block in list(cf_block, cf_block[c(1L, 3L, 5L, 31L)])) {
    lines <- c(block, "User-agent: *", "Disallow: /")
    rows <- cf_rows(lines)
    advice <- grep("To block", rows$message, fixed = TRUE)
    expect_identical(rows$code[advice], "disallow_tied_by_allow")
    expect_match(rows$message[advice], sprintf(
      "write `Disallow: /*` on line %d.", length(lines)
    ), fixed = TRUE)
    expect_match(rows$message[advice], paste(
      "It beats `Allow: /` in the package's Google and Bing matchers.",
      "In its Yandex and RFC 9309 matchers, `Allow: /` still wins."
    ), fixed = TRUE)
    adv_none(lines)
  }
  # Check the sentence independently through the exported interface.
  lines <- c(cf_block, "User-agent: *", "Disallow: /")
  edited <- replace(lines, length(lines), "Disallow: /*")
  tokens <- rep(c("QuxBot", cf_names), each = 2L)
  paths <- rep(c("/", "/a"), length(cf_names) + 1L)
  for (reader in c("google", "bing", "yandex", "rfc9309")) {
    before <- cf_ask_all(lines, tokens, reader, paths)
    after <- cf_ask_all(edited, tokens, reader, paths)
    expect_identical(before, tokens == "QuxBot")
    expect_identical(after, before & reader %in% c("yandex", "rfc9309"))
  }
})

test_that("a partial file or one too close to a limit gets no edit", {
  lines <- c(cf_block, "User-agent: *", "Disallow: /")
  body <- charToRaw(paste(c(lines, "#"), collapse = "\n"))
  cut <- validate_document_bytes(body, "s", "network", body_truncated = TRUE,
                                 max_bytes = length(body))$diagnostics
  expect_no_match(cut$message, "To block", fixed = TRUE)
  long <- c(rep(paste0("#", strrep("x", 998L)), 500L), lines)
  expect_no_match(cf_rows(long)$message, "To block", fixed = TRUE)
})

test_that("a change for a named crawler vetoes the edit", {
  lines <- c(cf_block, "User-agent: *", "Disallow: /")
  read <- partial_allow_read
  local_mocked_bindings(partial_allow_read = function(reader, bodies, k, path,
                                                      token) {
    got <- read(reader, bodies, k, path, token)
    if (reader == "bing") {
      changed <- k == 2L & ascii_lower(token) == "gptbot"
      got$allowed[changed] <- TRUE
    }
    got
  })
  rows <- cf_rows(lines, "disallow_tied_by_allow")
  expect_match(rows$message, "marked as Cloudflare's", fixed = TRUE)
  expect_no_match(rows$message, "To block", fixed = TRUE)
})

test_that("rows on what crawlers may do stand beside the text's own row", {
  rows <- cf_rows(c(
    cf_block, "", "User-agent: Googlebot", "Disallow: /", "",
    "User-agent: OAI-SearchBot", "Disallow: /", "",
    "User-agent: GPTBot", "Allow: /", "Disallow: /[0-9]+/"
  ))
  one <- function(code) rows[rows$code == code, ]
  expect_identical(anyDuplicated(rows$code), 0L)
  expect_identical(one("cloudflare_managed_text")$line, 1L)
  expect_match(one("search_crawlers_blocked")$message, "^Googlebot cannot ")
  # The marked group blocks GPTBot, and the site's own group lets it in.
  marked <- match("User-agent: GPTBot", cf_block)
  site <- length(cf_block) + 8L
  expect_match(one("ai_answers_blocked_training_open")$message,
               sprintf("has its own groups (lines %d and %d).", marked, site),
               fixed = TRUE)
  expect_identical(one("user_agent_repeated_group")$line, site)
  expect_identical(one("disallow_tied_by_allow")$line, marked + 1L)
  expect_identical(one("rule_regular_expression")$line, site + 2L)
})
