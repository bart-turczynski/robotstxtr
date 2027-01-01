# The escapes in a URL's path that Claude-User and ChatGPT-User write as the
# plain character (#246, design/reserved-escapes.md): what each reader compares
# with a rule, against what the two agents did on two test hosts.

skip_on_cran()

esc_ask <- function(rules, paths, reader, ...) {
  body <- paste0("User-agent: OAI-SearchBot\nUser-agent: Claude-User\n",
                 paste0(rules, "\n", collapse = ""))
  robots_evaluate_text_v1(body, paste0("https://example.com", paths),
                          reader = reader, ...)$results
}

esc_path <- function(results) {
  sub("https://example.com", "", results$matcher_url, fixed = TRUE)
}

# The rules of the first host and, for each page, whether each agent opened it,
# the same on 31 December 2026 and 1 January 2027; NA where its tool gave no
# usable answer.
esc_first <- c("Disallow: /a/file-%2A.html", "Disallow: /b/foo-%24",
               "Disallow: /c/foo-$x", "Disallow: /h/foo-$x",
               "Disallow: /h/foo-%24x", "Disallow: /p/page.html")
esc_first_pages <- utils::read.table(text = "
  page              claude  chatgpt
  /ok/page.html     TRUE    TRUE
  /p/page.html      FALSE   FALSE
  /a/file-*.html    TRUE    TRUE
  /a/file-%2A.html  FALSE   TRUE
  /b/foo-$          TRUE    NA
  /b/foo-%24        FALSE   TRUE
  /c/foo-$x         FALSE   NA
  /c/foo-%24x       FALSE   FALSE
  /h/foo-$x         FALSE   NA
  /h/foo-%24x       FALSE   FALSE
", header = TRUE, comment.char = "", stringsAsFactors = FALSE)

test_that("both readers answer as the agents did for `$` and `*`", {
  for (reader in c("claude", "chatgpt")) {
    seen <- esc_first_pages[!is.na(esc_first_pages[[reader]]), ]
    found <- esc_ask(esc_first, seen$page, reader)
    expect_identical(found$url_decision == "allow", seen[[reader]],
                     info = reader)
  }
})

# The second host: each character plain in one rule and escaped in another.
esc_second <- c("Disallow: /p/page.html", paste0(
  "Disallow: /", rep(c("a", "b"), each = 4L), "/",
  c("semi-", "colon-", "comma-", "plus-"),
  c(";", ":", ",", "+", "%3B", "%3A", "%2C", "%2B"), "x.html"
))
esc_second_pages <- utils::read.table(text = "
  page                 claude  chatgpt
  /ok/page.html        TRUE    TRUE
  /p/page.html         FALSE   FALSE
  /a/semi-;x.html      FALSE   FALSE
  /a/semi-%3Bx.html    TRUE    FALSE
  /a/colon-:x.html     FALSE   FALSE
  /a/colon-%3Ax.html   FALSE   FALSE
  /a/comma-,x.html     FALSE   FALSE
  /a/comma-%2Cx.html   FALSE   FALSE
  /a/plus-+x.html      FALSE   TRUE
  /a/plus-%2Bx.html    TRUE    TRUE
  /b/semi-;x.html      TRUE    TRUE
  /b/semi-%3Bx.html    FALSE   TRUE
  /b/colon-:x.html     TRUE    TRUE
  /b/colon-%3Ax.html   FALSE   TRUE
  /b/comma-,x.html     TRUE    TRUE
  /b/comma-%2Cx.html   FALSE   TRUE
  /b/plus-+x.html      TRUE    FALSE
  /b/plus-%2Bx.html    FALSE   FALSE
  /ok/p%61ge.html      TRUE    TRUE
  /p/p%61ge.html       FALSE   FALSE
  /a/semi%2D;x.html    FALSE   FALSE
  /a/col%6Fn-:x.html   FALSE   FALSE
", header = TRUE, comment.char = "", stringsAsFactors = FALSE)

test_that("both readers answer as the agents did for `;`, `:`, `,` and `+`", {
  for (reader in c("claude", "chatgpt")) {
    found <- esc_ask(esc_second, esc_second_pages$page, reader)
    expect_identical(found$url_decision == "allow", esc_second_pages[[reader]],
                     info = reader)
  }
})

test_that("each reader rewrites the escapes its agent did, and no other", {
  # The four pages without a rule, as the agents were asked for them.
  asked <- c("/g/e1-%21-%26-%27-%28-%29", "/g/e2-%2B-%3A-%3B-%3D-%40",
             "/g/e3-%2C-%2F-%3F-%23-%25", "/g/e4-%5B-%5D", "/g/%24%2A",
             "/g/%2a%c3%a9", "/g/%7E%41%7a%30%2D%5F%2E%20")
  plain <- c("/g/e1-!-&-'-(-)", "/g/e2-%2B-:-%3B-=-@",
             "/g/e3-,-%2F-%3F-%23-%25", "/g/e4-%5B-%5D", "/g/$*", "/g/*%C3%A9",
             "/g/~Az0-_%2E%20")
  expect_identical(esc_path(esc_ask("Allow: /", asked, "claude")), plain)
  expect_identical(esc_path(esc_ask("Allow: /", asked, "chatgpt")),
                   sub("%3B", ";", plain, fixed = TRUE))
  # Gemini's fetcher asked for `%24` and `%2A` as written.
  expect_identical(esc_path(esc_ask("Allow: /", asked, "gemini")), asked)
  # An escape is read once, and one that is cut short is none.
  odd <- c("/%2524", "/%%3240", "/%%33B", "/%2", "/%", "/%24", "/a%4", "/%3a%")
  expect_identical(
    esc_path(esc_ask("Allow: /", odd, "chatgpt")),
    c("/%2524", "/%240", "/%3B", "/%2", "/%", "/$", "/a%4", "/:%")
  )
  # Only the path is rewritten: no query, no fragment and no host.
  outside <- c("/a?b=%24+c", "/a%24?b=%24#%24+", "/a#%24")
  expect_identical(esc_path(esc_ask("Allow: /", outside, "chatgpt")),
                   c("/a?b=%24+c", "/a$?b=%24#%24+", "/a#%24"))
  found <- robots_evaluate_text_v1(
    "", c("https://u%24+@example.com/a+", "/a%24+", "example.com/%24"),
    reader = "chatgpt"
  )$results
  expect_identical(
    found$matcher_url,
    c("https://u%24+@example.com/a%2B", "/a$%2B", "example.com/$")
  )
})

test_that("claude's row holds the form that decided, with its line and why", {
  both <- "claude also checks the URL with these escapes as written"
  written <- "only this form, as written, is blocked"
  # The plain form alone, the written one alone, both, and neither.
  rules <- c("Disallow: /a$b", "Disallow: /c%24d", "Disallow: /e%24f",
             "Disallow: /e$f")
  found <- esc_ask(rules, c("/a%24b", "/c%24d", "/e%24f", "/g%24h"), "claude")
  expect_identical(found$url_decision,
                   c("disallow", "disallow", "disallow", "allow"))
  expect_identical(found$matched_line, c(3L, 4L, 6L, NA))
  expect_identical(found$matched_rule_value,
                   c("/a$b", "/c%24d", "/e$f", NA))
  expect_identical(esc_path(found), c("/a$b", "/c%24d", "/e$f", "/g$h"))
  note <- found$url_preprocessing_note
  expect_identical(grepl(both, note, fixed = TRUE), c(TRUE, FALSE, TRUE, TRUE))
  expect_identical(grepl(written, note, fixed = TRUE),
                   c(FALSE, TRUE, FALSE, FALSE))
  # The other steps change both forms.
  found <- esc_ask("Disallow: /c%2Ad$", "/c%2ad/", "claude")
  expect_identical(esc_path(found), "/c%2Ad")
  expect_match(found$url_preprocessing_note,
               "^percent-escape hex digits uppercased; trailing / removed; ")
  # Without such an escape there is one form and nothing to say.
  found <- esc_ask(rules, c("/a$b", "/x"), "claude")
  expect_identical(found$url_preprocessing_note, rep(NA_character_, 2L))
  expect_no_match(esc_ask(rules, "/c%24d", "chatgpt")$url_preprocessing_note,
                  "also checks", fixed = TRUE)
})

test_that("an Allow has to open both forms for claude", {
  # Each form is read against the whole file, so one Allow opens one form.
  one <- c("Disallow: /", "Allow: /a$b")
  expect_identical(esc_ask(one, "/a%24b", "claude")$url_decision, "disallow")
  expect_identical(esc_ask(one, "/a%24b", "chatgpt")$url_decision, "allow")
  expect_identical(esc_ask(c(one, "Allow: /a%24b"), "/a%24b",
                           "claude")$url_decision, "allow")
})

test_that("the rules that the help recommends close a page to both agents", {
  pages <- c("/a$", "/a%24", "/b,c", "/b%2Cc", "/d+", "/d%2B", "/e;", "/e%3B")
  rules <- paste("Disallow:", c("/a$*", "/b,c", "/d+", "/d%2B", "/e;",
                                "/e%3B"))
  for (reader in c("claude", "chatgpt")) {
    expect_identical(esc_ask(rules, pages, reader)$url_decision,
                     rep("disallow", length(pages)), info = reader)
  }
})

test_that("the second check is part of claude's own list of steps only", {
  own <- agent_preset_url_steps_v1("claude")
  rule <- "Disallow: /c%24d"
  expect_identical(esc_ask(rule, "/c%24d", "claude", url_steps = own),
                   esc_ask(rule, "/c%24d", "claude"))
  custom <- esc_ask(rule, "/c%24d", "claude",
                    url_steps = "decode_path_escapes")
  expect_identical(custom$url_decision, "allow")
  expect_identical(esc_path(custom), "/c$d")
})

test_that("repeated URLs and rows without a matcher keep their own notes", {
  urls <- paste0("https://example.com", c("/c%24d", "/x", "/c%24d", "/g%24h"))
  text <- "User-agent: Claude-User\nDisallow: /c%24d\n"
  found <- robots_evaluate_text_v1(text, c(urls, NA), reader = "claude")$results
  each <- lapply(urls, function(url) {
    robots_evaluate_text_v1(text, url, reader = "claude")$results
  })
  same <- c("url_decision", "matched_line", "matcher_url",
            "url_preprocessing_note")
  expect_identical(found[1:4, same], do.call(rbind, each)[same],
                   ignore_attr = TRUE)
  expect_identical(found$url_decision[[5L]], NA_character_)
  # A file that Claude-User refuses whole is never matched.
  big <- c(charToRaw(text), rep(charToRaw("#"), 500001L))
  suppressWarnings(
    row <- robots_evaluate_text_v1(big, urls[[1L]], reader = "claude")$results
  )
  expect_identical(row$reason, "policy_disallow_all")
})

test_that("what was not asked is read as written, and the note says so", {
  for (reader in c("claude", "chatgpt")) {
    dot <- "escaped . outside a dot segment"
    asked <- c("/a%2Ehtml", "/%2E%2E/a%2Eb")
    found <- esc_ask("Disallow: /a.html", asked, reader)
    expect_identical(found$url_decision, rep("allow", 2L))
    expect_identical(esc_path(found), asked)
    expect_identical(found$url_preprocessing_note[[1L]], paste0(
      "left as given, unmeasured for ", reader, ": ", dot
    ))
    expect_match(found$url_preprocessing_note[[2L]], dot, fixed = TRUE)
    # An encoded dot segment alone has its own words.
    expect_no_match(
      esc_ask("Allow: /", "/b/%2E%2E/a", reader)$url_preprocessing_note, dot,
      fixed = TRUE
    )
  }
})

test_that("a query that the agent may rebuild is kept, with a note", {
  rebuilt <- paste0("/a", c("?b=2&a=1", "?x=%24", "?x=a:b", "?flag", "?x=", "?",
                            "?x=a;b", "?x=a+b"))
  for (reader in c("claude", "chatgpt")) {
    found <- esc_ask("Allow: /", rebuilt, reader)
    expect_identical(esc_path(found), rebuilt)
    expect_identical(
      found$url_preprocessing_note,
      rep(paste0("left as given, measured but not modeled for ", reader,
                 ": query other than one plain name=value"), length(rebuilt))
    )
    kept <- esc_ask("Allow: /", c("/a", "/a?x=1", "/a?x=b/c", "/a#?b&a"),
                    reader)
    expect_no_match(kept$url_preprocessing_note, "query other", fixed = TRUE)
  }
  # Claude-User asks for a `/` in a value as `%2F`; nobody asked ChatGPT-User
  # for a `%2F`.
  expect_identical(
    esc_ask("Allow: /", "/a?x=%2F", "claude")$url_preprocessing_note,
    NA_character_
  )
  expect_match(esc_ask("Allow: /", "/a?x=%2F",
                       "chatgpt")$url_preprocessing_note,
               "query other", fixed = TRUE)
})

test_that("the evidence table has a row for each step, dated and sourced", {
  published <- robots_engine_contract_v1()$readers
  rows <- published$behaviors
  for (reader in c("claude", "chatgpt")) {
    own <- rows[rows$reader == reader, ]
    steps <- agent_preset_url_steps_v1(reader)
    at <- match(steps, own$behavior)
    expect_false(anyNA(at), info = reader)
    expect_true(all(own$modeled[at]), info = reader)
    expect_false(anyNA(own$measured[at]), info = reader)
    left <- own[own$behavior %in% c("query_rebuilt", "dot_escapes"), ]
    expect_identical(left$evidence_tier[order(left$behavior)],
                     c("unmeasured", "observed"))
    expect_false(any(left$modeled))
  }
  expect_identical(rows$reader[rows$behavior == "escapes_as_written"],
                   "claude")
  expect_false(any(rows$behavior[rows$reader == "gemini"] %in%
                     c("query_rebuilt", "dot_escapes")))
})

# --- The validator and the comparison ask the same readers -------------------

test_that("the validator asks both readers about the plain form of a path", {
  paths <- c("/a$b", "/a%24b", "/a%2ab", "/a;b", "/a%3Bb", "/a+b", "/a%2Bb",
             "/a%3Ab?c=%3A/", "/a%2C/")
  rules <- c("Disallow: /a$b", "Disallow: /a%2Ab", "Disallow: /a%3Bb",
             "Disallow: /a%2Bb", "Allow: /a", "Disallow: /a%2C$",
             "Disallow: /a%3Ab?c=%3A%2F")
  text <- paste0("User-agent: Claude-User\nUser-agent: OAI-SearchBot\n",
                 "User-agent: ChatGPT-User\n",
                 paste0(rules, "\n", collapse = ""))
  bytes <- charToRaw(text)
  table <- validation_document(bytes, bytes, FALSE)$own$named
  for (reader in c("claude", "chatgpt")) {
    reads <- table$who$reads[table$who$reader == reader][[1L]]
    asked <- data.frame(finding = seq_along(paths), path = paths,
                        reads = reads, alone = FALSE, added = "")
    found <- own_decided(table, asked, rep(NA_integer_, length(paths)), Inf)
    # A path already in its plain form has no second one.
    plain <- preprocess_matcher_url_v1(paste0("https://example.com", paths),
                                       reader)
    want <- esc_ask(rules, esc_path(plain), reader)
    expect_identical(found$allowed, want$url_decision == "allow",
                     info = reader)
    # This file has one User-agent line more.
    expect_identical(table$rules$line[found$rule], want$matched_line + 1L,
                     info = reader)
    # The questions that fit a cost are the first ones, answered alike.
    n <- integer()
    for (most in seq(0, 1000, 20)) {
      some <- own_decided(table, asked, rep(NA_integer_, length(paths)), most)
      n <- c(n, some$n)
      expect_identical(some$allowed[seq_len(some$n)],
                       found$allowed[seq_len(some$n)], info = reader)
    }
    expect_identical(range(n), c(0L, length(paths)))
  }
})

test_that("the validator takes a URL blocked only as written for open", {
  text <- "User-agent: Claude-User\nDisallow: /c%24d\n"
  bytes <- charToRaw(text)
  table <- validation_document(bytes, bytes, FALSE)$own$named
  asked <- data.frame(finding = 1L, path = "/c%24d",
                      reads = table$who$reads[table$who$reader == "claude"],
                      alone = FALSE, added = "")
  expect_true(own_decided(table, asked, NA_integer_, Inf)$allowed)
  # The help of robots_validation_codes says that the reader disagrees.
  expect_identical(esc_ask("Disallow: /c%24d", "/c%24d",
                           "claude")$url_decision, "disallow")
})

test_that("escapes in index Allows take no work from the other checks", {
  # Asking about a second form of each `%24` path made the wildcard rules count
  # for every folder, and the check stopped before the first one.
  text <- paste0(c(
    "User-agent: Googlebot", "User-agent: Claude-User", "Disallow: /",
    sprintf("Disallow: /shop/*?filter=%03d", 1:900),
    sprintf("Allow: /shop/part%02d/index.html", 1:20),
    sprintf("Allow: /parts/%%24filter%02d/index.html", 1:16)
  ), "\n", collapse = "")
  rows <- robots_validate_text(text, per_line = TRUE)$diagnostics
  expect_false("rule_check_stopped" %in% rows$code)
  # One row for each family of folders, which counts those it does not name.
  opens <- rows[rows$code == "allow_index_opens_folder", ]
  expect_identical(opens$line, c(904L, 924L))
  expect_match(opens$message[[1L]], " and 15 more. ", fixed = TRUE)
  expect_match(opens$message[[2L]], " and 11 more. ", fixed = TRUE)
})

test_that("a misspelled Claude-User is compared by both of its forms", {
  readers <- user_agent_near_miss_urls(
    c("/c%24d", "/c"), list(list(preset = "claude"), list(preset = "claude"))
  )
  expect_identical(as.character(readers),
                   paste0("https://example.com", c("/c$d", "/c")))
  expect_identical(attr(readers, "written"),
                   c("https://example.com/c%24d", NA))
  # Only the escaped form is blocked, so correcting the name closes the page.
  text <- "User-agent: ClaudeUser\nDisallow: /c%24d$\n"
  rows <- robots_validate_text(text)$diagnostics
  row <- rows[grepl("near_miss", rows$code, fixed = TRUE), ]
  expect_identical(nrow(row), 1L)
  expect_match(row$message, "/c%24d", fixed = TRUE)
})

test_that("a misspelled Claude-User is charged for both of its forms", {
  # `/` is always tried; the rule's own paths only within the units left.
  tried <- function(rule, left, strips) {
    length(user_agent_near_miss_paths(rule, character(), left, 100, 0,
                                      strips)$paths) > 1L
  }
  expect_true(tried("/c%24d", 100, strips = FALSE))
  expect_false(tried("/c%24d", 199, strips = TRUE))
  expect_true(tried("/c%24d", 200, strips = TRUE))
  expect_true(tried("/c$d", 100, strips = TRUE))
})

test_that("a document comparison gives claude the same second check", {
  rules <- c("/c$d", "/c%24d")
  files <- data.frame(
    document_id = c("plain", "escaped"), order = 1:2,
    text = paste0("User-agent: *\nDisallow: ", rules, "\n")
  )
  asked <- c("https://example.com/c%24d", "https://example.com/c$d")
  found <- robots_compare_documents(
    files, readers = c("claude", "chatgpt"), tokens = "Claude-User",
    urls = asked, derive_probes = FALSE
  )
  cells <- found$cells
  url <- found$probes$url[match(cells$probe_id, found$probes$probe_id)]
  body <- found$documents$body_label[match(1:2, files$order)]
  at <- cbind(match(cells$body_label, body), match(url, asked))
  # One row for each file, one column for each URL.
  want <- list(claude = rbind(c("disallow", "disallow"),
                              c("disallow", "allow")),
               chatgpt = rbind(c("disallow", "disallow"),
                               c("allow", "allow")))
  for (reader in names(want)) {
    mine <- cells$reader == reader
    expect_identical(cells$url_decision[mine],
                     want[[reader]][at[mine, , drop = FALSE]], info = reader)
    expect_identical(sum(mine), 4L)
  }
})
