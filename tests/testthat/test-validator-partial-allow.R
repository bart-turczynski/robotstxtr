# disallow_tied_for_some: an Allow with the pattern of a Disallow that only
# some readers apply, so that they allow a path the others block. The row says
# what each of the package's matchers decides, so every row here is put to
# robots_evaluate_text_v1() as the readers it names.

partial_body <- function(...) {
  paste0(paste(c(...), collapse = "\n"), "\n")
}

partial_rows <- function(txt, code = "disallow_tied_for_some", ...) {
  d <- robots_validate_text(txt, ...)$diagnostics
  d[d$code == code, , drop = FALSE]
}

partial_answer <- function(txt, path, reader, token) {
  found <- robots_evaluate_text_v1(txt, paste0("https://example.com", path),
                                   token, reader, reader)$results
  paste(found$url_decision, found$matched_line)
}

# The crawlers a part of a message speaks for, as list(reader, token) pairs:
# Google's and the RFC 9309 matcher as `token`, Bing's as the crawlers it
# lists, Yandex's as `yandex`.
partial_speakers <- function(part, token, yandex = "YandexBot") {
  has <- function(text) grepl(text, part, fixed = TRUE)
  c(if (has("Google's")) list(c("google", token)),
    if (has("Bingbot")) list(c("bing", "bingbot")),
    if (has("AdIdxBot")) list(c("bing", "adidxbot")),
    if (has("Yandex")) list(c("yandex", yandex)),
    if (has("RFC 9309 m") || has("the package's RFC 9309"))
      list(c("rfc9309", token)))
}

# Holds the row `message` of a Disallow on line `line` to the public answers:
# each reader it says allows the path does, by an Allow line the message
# names; each it says blocks it does, by the Disallow; and the edit it offers,
# if any, makes all of them allow it.
expect_partial_row <- function(txt, line, message, token = "examplebot") {
  path <- sub("^Readers disagree on the path '([^']*)'.*$", "\\1", message)
  allow_line <- sub("^.*?the Allow on line ([0-9]+) .*$", "\\1", message,
                    perl = TRUE)
  said <- sub("^.*section 2\\.2\\.2\\)\\. ", "", message)
  said <- sub("(this Disallow)\\..*$", "\\1", said)
  sides <- strsplit(said, "; ", fixed = TRUE)[[1L]]
  expect_length(sides, 2L)
  want <- c(paste("allow", allow_line), paste("disallow", line))
  for (k in 1:2) {
    speakers <- partial_speakers(sides[[k]], token)
    expect_gt(length(speakers), 0L)
    for (who in speakers) {
      expect_identical(partial_answer(txt, path, who[[1L]], who[[2L]]),
                       want[[k]],
                       label = paste(c(who, "on", path), collapse = " "))
    }
  }
  if (!grepl(" To open it for all of them, write line ", message,
             fixed = TRUE)) {
    return(invisible())
  }
  lines <- strsplit(txt, "\n", fixed = TRUE)[[1L]]
  lines[[as.integer(allow_line)]] <- sub("^.* as `(Allow: [^`]*)`.*$", "\\1",
                                         message)
  edited <- partial_body(lines)
  for (who in partial_speakers(said, token)) {
    expect_match(partial_answer(edited, path, who[[1L]], who[[2L]]), "^allow ")
  }
}

test_that("an Allow with no colon ties a Disallow for some readers only", {
  txt <- partial_body("User-agent: *", "Allow /", "Disallow: /")
  rows <- partial_rows(txt)
  expect_identical(rows$line, 3L)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$directive, "disallow")
  expect_identical(partial_answer(txt, "/", "google", "examplebot"), "allow 2")
  expect_identical(partial_answer(txt, "/", "bing", "bingbot"), "allow 2")
  expect_identical(partial_answer(txt, "/", "yandex", "YandexBot"),
                   "disallow 3")
  expect_identical(partial_answer(txt, "/", "rfc9309", "examplebot"),
                   "disallow 3")
  expect_partial_row(txt, 3L, rows$message)
})

test_that("each way of writing an Allow some readers skip gets a true row", {
  star <- "User-agent: *"
  # The file, and the matchers its row says allow the path.
  files <- list(
    list(partial_body(star, "Allowed: /", "Disallow: /"),
         "Google's matcher and the package's Bing matcher (for Bingbot)"),
    list(partial_body(star, "Allow: /caf\u00e9", "Disallow: /caf%C3%A9"),
         "Google's matcher and the package's RFC 9309 matcher"),
    list(partial_body(star, "Allow: /a%3cb", "Disallow: /a%3Cb"), NA),
    list(partial_body(star, "Allow /ab", "Disallow: /ab"), NA),
    list(partial_body(star, "Allow /*?x=", "Disallow: /*?x="), NA)
  )
  for (file in files) {
    rows <- partial_rows(file[[1L]])
    expect_identical(rows$line, 3L, label = file[[1L]])
    expect_partial_row(file[[1L]], 3L, rows$message)
    if (!is.na(file[[2L]])) {
      expect_match(rows$message, paste0("2.2.2). ", file[[2L]], " allow the"),
                   fixed = TRUE)
    }
  }
})

test_that("canonical message: disallow_tied_for_some", {
  rows <- partial_rows(partial_body("User-agent: *", "Allow /",
                                    "Disallow: /"))
  # canonical message: disallow_tied_for_some
  expect_snapshot(rows$message[[1L]])
})

test_that("a group for one operator's crawlers names only the readers it has", {
  # Bing's and Yandex's crawlers do not select a Googlebot group.
  txt <- partial_body("User-agent: Googlebot", "Allow /", "Disallow: /")
  rows <- partial_rows(txt)
  expect_identical(rows$line, 3L)
  expect_no_match(rows$message, "Bing|Yandex")
  expect_partial_row(txt, 3L, rows$message, token = "googlebot")
  # Nor does AdIdxBot select a `*` group; a group that names it holds it.
  txt <- partial_body("User-agent: adidxbot", "User-agent: *", "Allow /",
                      "Disallow: /")
  rows <- partial_rows(txt)
  expect_match(rows$message, "(for Bingbot and AdIdxBot)", fixed = TRUE)
  expect_partial_row(txt, 4L, rows$message, token = "adidxbot")
})

test_that("a third rule moves the row to a path the readers still split on", {
  # `/a$` settles `/a` for every reader and says nothing of `/ax`.
  txt <- partial_body("User-agent: *", "Allow /a", "Disallow: /a",
                      "Allow: /a$")
  rows <- partial_rows(txt)
  expect_identical(rows$line, 3L)
  expect_no_match(rows$message, "the path '/a'", fixed = TRUE)
  expect_partial_row(txt, 3L, rows$message)
})

test_that("no row where the readers agree or the row could not speak for all", {
  star <- "User-agent: *"
  files <- list(
    # Every reader applies the Allow: disallow_tied_by_allow's row.
    partial_body(star, "Allow: /", "Disallow: /"),
    partial_body(star, "Allow /", "Allow: /", "Disallow: /"),
    # The Disallow is skipped by the same readers.
    partial_body(star, "Allow /", "Disallow /"),
    # A longer rule every reader applies decides every path.
    partial_body(star, "Allow /", "Allow: /*", "Disallow: /"),
    partial_body(star, "Allow /", "Disallow: /", "Disallow: /*"),
    # Every reader applies these Allows as they are written.
    partial_body(star, "Allow: /a|b", "Disallow: /a|b"),
    # The Disallow's group names a crawler the Allow's group does not.
    partial_body("User-agent: a", "User-agent: b", "Disallow: /",
                 "User-agent: a", "Allow /"),
    # Two groups that share no crawler.
    partial_body("User-agent: a", "Allow /", "", "User-agent: b",
                 "Disallow: /"),
    # The Disallow blocks nothing.
    partial_body(star, "Allow /", "Disallow:")
  )
  for (txt in files) {
    expect_identical(nrow(partial_rows(txt)), 0L, label = txt)
  }
})

test_that("an Allow of another group is not named beside the one that ties", {
  # Yandex's matcher reads the line with the NUL as a User-agent line, so
  # YandexAdditionalBot has both groups there and allows `/a` by line 3; the
  # tie is line 6's, in the group for Googlebot.
  bytes <- c(
    charToRaw(partial_body("User-agent: YandexAdditionalBot", "Disallow: /*b",
                           "Allow: /a")),
    charToRaw("User-agen"), as.raw(0L),
    charToRaw(partial_body("t: YandexAdditionalBot", "User-agent: Googlebot",
                           "Allow /a", "Disallow: /a"))
  )
  rows <- partial_rows(bytes)
  expect_identical(rows$line, 7L)
  expect_match(rows$message, "the Allow on line 6 has", fixed = TRUE)
  expect_no_match(rows$message, "Yandex", fixed = TRUE)
})

test_that("no Disallow gets a row for all readers and one for some", {
  files <- list(
    partial_body("User-agent: *", "Allow: /", "Allow /", "Disallow: /"),
    partial_body("User-agent: *", "Allow: /a%3cb", "Allow: /a%3Cb",
                 "Disallow: /a%3Cb"),
    partial_body("User-agent: a", "Allow /x", "Allow: /x", "Disallow: /x",
                 "", "User-agent: *", "Allow /x", "Disallow: /x")
  )
  for (txt in files) {
    d <- robots_validate_text(txt)$diagnostics
    all <- d$line[d$code == "disallow_tied_by_allow"]
    some <- d$line[d$code == "disallow_tied_for_some"]
    expect_length(intersect(all, some), 0L)
  }
})

test_that("an edit is offered only where it is known to work", {
  # The Allow is in another group for the readers that end one at a blank
  # line, so an edit of it says nothing of them.
  split <- partial_body("User-agent: a", "", "User-agent: b", "Allow /",
                        "Disallow: /")
  rows <- partial_rows(split)
  expect_no_match(rows$message, "To open it", fixed = TRUE)
  # A byte that is not UTF-8.
  latin <- c(charToRaw("User-agent: *\nAllow: /caf"), as.raw(0xe9),
             charToRaw("\nDisallow: /caf%E9\n"))
  rows <- partial_rows(latin)
  expect_identical(rows$line, 3L)
  expect_no_match(rows$message, "To open it", fixed = TRUE)
  # A NUL, which Google's matcher ends the line at.
  nul <- c(charToRaw("User-agent: *\nAllow: /a"), as.raw(0L),
           charToRaw("b\nDisallow: /a\n"))
  rows <- partial_rows(nul)
  expect_identical(rows$line, 3L)
  expect_no_match(rows$message, "To open it", fixed = TRUE)
  # Deleting line 2 leaves line 3, as long as the Disallow, by which Google's
  # matcher then allows the path.
  txt <- partial_body("User-agent: *", "Allow /ab", "Allow /a*",
                      "Disallow: /ab")
  rows <- partial_rows(txt)
  expect_match(rows$message, "write line 2 as `Allow: /ab`.", fixed = TRUE)
  expect_identical(partial_answer(partial_body("User-agent: *", "Allow /a*",
                                               "Disallow: /ab"),
                                  "/ab", "google", "examplebot"), "allow 2")
  # The edit offered is the pattern as every reader reads it.
  rows <- partial_rows(partial_body("User-agent: *", "Allow: /caf\u00e9",
                                    "Disallow: /caf%C3%A9"))
  expect_match(rows$message, "write line 2 as `Allow: /caf%C3%A9`;",
               fixed = TRUE)
})

test_that("an Allow past the bytes Google reads ties for the others", {
  txt <- partial_body("User-agent: *", "Disallow: /a",
                      paste0("#", strrep("x", 512000L)), "Allow: /a")
  rows <- partial_rows(txt)
  expect_identical(rows$line, 2L)
  expect_match(rows$message, "The package's Yandex matcher allows the path",
               fixed = TRUE)
  expect_no_match(rows$message, "To open it", fixed = TRUE)
  expect_identical(partial_answer(txt, "/a", "google", "examplebot"),
                   "disallow 2")
  expect_identical(partial_answer(txt, "/a", "yandex", "YandexBot"),
                   "allow 4")
})

test_that("the Allows checked for only some readers share a work budget", {
  k <- seq_len(300L)
  txt <- partial_body("User-agent: *", paste0("Allow /p", k),
                      paste0("Disallow: /p", k))
  d <- robots_validate_text(txt, per_line = TRUE)$diagnostics
  stop <- d[d$code == "rule_check_stopped" &
              startsWith(d$message, "This file has 300 Allow rules"), ,
            drop = FALSE]
  expect_identical(nrow(stop), 1L)
  expect_match(stop$message, "Run robots_validate_full()", fixed = TRUE)
  checked <- as.integer(sub("^.*only the first ([0-9]+) were checked.*$",
                            "\\1", stop$message))
  expect_identical(sum(d$code == "disallow_tied_for_some"), checked)
})

test_that("a body cut at max_bytes gets no row of this kind", {
  bytes <- charToRaw(partial_body("User-agent: *", "Allow /", "Disallow: /",
                                  "Disallow: /b"))
  d <- validate_document_bytes(bytes, "s", "network", max_bytes = 40L,
                               body_truncated = TRUE)$diagnostics
  expect_false("disallow_tied_for_some" %in% d$code)
  expect_match(d$message[d$code == "body_truncated"], paste0(
    "an Allow that opens a blocked path for some readers only"
  ), fixed = TRUE)
})
