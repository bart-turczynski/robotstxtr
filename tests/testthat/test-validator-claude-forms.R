skip_on_cran()

test_that("the validator asks each reader about the forms it compares", {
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
    want <- robots_evaluate_text_v1(
      text, paste0("https://x.test", paths), reader = reader
    )$results
    expect_identical(found$allowed, want$url_decision == "allow",
                     info = reader)
    expect_identical(table$rules$line[found$rule], want$matched_line,
                     info = reader)
    # When work runs short a written form may have to wait. Every
    # question answered must still have its plain answer or the reader's.
    plain <- own_read_paths(rep(reader, length(paths)), paths)
    first <- robots_evaluate_text_v1(
      text, paste0("https://x.test", plain), reader = reader
    )$results
    n <- integer()
    for (most in seq(0, 1000, 20)) {
      some <- own_decided(table, asked, rep(NA_integer_, length(paths)), most)
      n <- c(n, some$n)
      k <- seq_len(some$n)
      expect_true(all(some$allowed[k] == found$allowed[k] |
                        some$allowed[k] == (first$url_decision[k] == "allow")))
    }
    expect_identical(range(n), c(0L, length(paths)))
  }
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
  left <- index_allow_limits()
  rows <- testthat::with_mocked_bindings(
    robots_validate_text(text, per_line = TRUE)$diagnostics,
    index_allow_limits = function(budget) left, .package = "robotstxtr"
  )
  expect_equal(5000 - left$fast, 293.6)
  expect_false("rule_check_stopped" %in% rows$code)
  # One row for each family of folders, which counts those it does not name.
  opens <- rows[rows$code == "allow_index_opens_folder", ]
  expect_identical(opens$line, c(904L, 924L))
  expect_match(opens$message[[1L]], " and 15 more. ", fixed = TRUE)
  expect_match(opens$message[[2L]], " and 11 more. ", fixed = TRUE)
})

# Count the work on the rules actually put to the matcher, independently of
# the limit passed to the rule selection.
forms_ask <- function(values, paths, most) {
  text <- paste0(c("User-agent: Claude-User", paste("Disallow:", values)),
                 "\n", collapse = "")
  bytes <- charToRaw(text)
  table <- validation_document(bytes, bytes, FALSE)$own$named
  asked <- data.frame(finding = seq_along(paths), path = paths, reads = 1L,
                      alone = FALSE, added = "")
  work <- new.env(parent = emptyenv())
  answer <- own_answers
  count <- function(reader, rules, asked, held) {
    cost <- own_rule_costs(rules, unlist(held),
                           rep(seq_along(held), lengths(held)),
                           nchar(asked$read, "bytes"))
    work$spent <- c(work$spent, 20 + cost)
    answer(reader, rules, asked, held)
  }
  found <- testthat::with_mocked_bindings(
    own_decided(table, asked, rep(NA_integer_, length(paths)), most),
    own_answers = count, .package = "robotstxtr"
  )
  expect_equal(found$n, length(paths))
  expect_lte(sum(work$spent), most)
  list(allowed = found$allowed, line = table$rules$line[found$rule],
       spend = work$spent)
}

test_that("the written form decides only where the plain form is open", {
  rules <- c("/c%24d", "/e$f", "/e%24f", "/g%24h")
  paths <- c("/c%24d", "/e%24f", "/g%24h")
  all <- forms_ask(rules, paths, Inf)
  expect_identical(all$allowed, rep(FALSE, 3L))
  expect_identical(all$line, c(2L, 3L, 5L))
  # Only the first written form fits after all three plain questions.
  one <- forms_ask(rules, paths, sum(all$spend[1:4]))
  expect_identical(one$allowed, c(FALSE, FALSE, TRUE))
  expect_identical(one$line, c(2L, 3L, NA_integer_))
})

test_that("wildcard counts for one form do not change the other's work", {
  rules <- c("/aB", paste0("/a*xyz*", 1:12))
  two <- forms_ask(rules, c("/a0", "/b%41xyz"), 170)
  expect_identical(two$allowed, c(TRUE, TRUE))
  expect_equal(two$spend[[1L]], 20)
  # Excluding the blocked fourth path changes which wildcard rules are
  # tried for the first written form. Charge what is actually tried.
  paths <- c("/a%41", "/b%41xyz", "/b%42xyz", "/a%42")
  four <- forms_ask(rules[1:5], paths, 170)
  expect_identical(four$allowed, c(TRUE, TRUE, TRUE, FALSE))
  expect_identical(four$line, c(NA_integer_, NA_integer_, NA_integer_, 2L))
})

test_that("an expensive written match cannot displace a later plain one", {
  paths <- c("/a%41x%42y%43z", "/b%41x%42y%43z", "/z")
  rules <- c("/a*A*x*B*y*C*z", "/b*41*x*42*y*43*z", "/z")
  few <- forms_ask(rules, paths, 170)
  expect_identical(few$allowed, c(FALSE, TRUE, FALSE))
  expect_equal(few$spend, c(80.48, 20, 22))
  expect_identical(forms_ask(rules, paths, Inf)$line, 2:4)

  x <- strrep("x", 16000L)
  paths <- c(paste0(c("/a", "/b"), "%41", x), "/z")
  rules <- c(paste0(c("/a*A", "/b*41"), x), "/z")
  expect_identical(forms_ask(rules, paths, 2e7)$allowed, c(FALSE, TRUE, FALSE))
  expect_identical(forms_ask(rules, paths, Inf)$line, 2:4)
})

test_that("a written folder can be the only reason for an index row", {
  text <- paste0("User-agent: Googlebot\nUser-agent: Claude-User\n",
                 "Disallow: /c%24d\nAllow: /c%24d/index.html\n")
  rows <- robots_validate_text(text)$diagnostics
  row <- rows[rows$code == "allow_index_opens_folder", ]
  expect_identical(row$line, 4L)
  expect_match(row$message, "Claude-User keeps it blocked by the Disallow on")
  expect_match(row$message, "line 3")
})

test_that("a written folder waits for later batches and their advice", {
  bytes <- charToRaw(paste0(c(
    "User-agent: Googlebot", "User-agent: Claude-User",
    "Disallow: /c%24d", "Allow: /c%24d/index.html", "Disallow: /d",
    sprintf("Allow: /d%d/index.html", 1:15)
  ), "\n", collapse = ""))
  doc <- validation_document(bytes, bytes, FALSE)
  run <- function(left) {
    left$slow <- 80 # ten folders in the first batch
    testthat::with_mocked_bindings(
      index_allow_diagnostics(doc),
      index_allow_limits = function(budget) left, .package = "robotstxtr"
    )
  }
  left <- index_allow_limits()
  plain <- testthat::with_mocked_bindings(
    run(left), index_allow_written = function(table, found, left) found,
    .package = "robotstxtr"
  )
  expect_identical(plain$line, 6L)
  expect_match(plain$message, "and 10 more")
  expect_match(plain$message, "To open the folders")
  tight <- index_allow_limits()
  tight$fast <- 5000 - left$fast + 0.01
  expect_identical(run(tight), plain)
  expect_equal(tight$fast, 0.01)
  both <- run(index_allow_limits())
  expect_identical(both$line, c(4L, 6L))
  expect_identical(both$message[[2L]], plain$message)
})
