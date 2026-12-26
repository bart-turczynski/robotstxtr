# Advice is followed: each row that tells a reader to change the file is put to
# the test by making that change and asking every matcher again
# (helper-advice.R).

adv_text_of <- function(lines, code) {
  d <- robots_validate_text(paste0(lines, "\n", collapse = ""))$diagnostics
  d$message[d$code %in% code]
}

adv_none <- function(lines, codes = NULL) {
  expect_identical(adv_faults(lines, codes)$problem, character(),
                   info = paste(lines, collapse = " | "))
}

test_that("letting a crawler in or keeping it out joins no groups (#131)", {
  code <- "empty_disallow_with_full_block"
  kept <- c("User-agent: GPTBot", "Disallow: /", "", "User-agent: GPTBot",
            "Disallow:", "", "User-agent: *", "Allow: /")
  expect_match(adv_text_of(kept, code), paste(
    "If GPTBot is meant to be let in, change line 2 to an empty `Disallow:`;",
    "if it is meant to be kept out, change line 5 to `Disallow: /`."
  ), fixed = TRUE)
  adv_none(kept, code)
  yoast <- c("User-agent: *", "Disallow: /", "", "User-agent: AhrefsBot",
             "Disallow: /", "", "# START YOAST BLOCK", "User-agent: *",
             "Disallow:")
  expect_match(adv_text_of(yoast, code), paste(
    "If these crawlers are meant to be let in, change line 2 to an empty",
    "`Disallow:`; if they are meant to be kept out, change line 9 to",
    "`Disallow: /`."
  ), fixed = TRUE)
  adv_none(yoast, code)
  # A line that other crawlers share stays as it is.
  shared <- c("User-agent: a", "User-agent: b", "Disallow: /", "",
              "User-agent: a", "Disallow:")
  expect_match(adv_text_of(shared, code), paste(
    "If a is meant to be let in, give it a group of its own with the same",
    "rules, but with an empty `Disallow:` instead of line 3, which other",
    "crawlers share; if it is meant to be kept out, change line 6 to",
    "`Disallow: /`."
  ), fixed = TRUE)
  adv_none(shared, code)
})

test_that("a rule that never decides but parts two groups is kept (#131)", {
  code <- "disallow_tied_by_allow"
  parts <- c("User-agent: a", "Disallow: /y", "User-agent: *", "Disallow: /*",
             "User-agent: a", "Allow: /y")
  expect_match(adv_text_of(parts, code), paste(
    "Keep the line, or put an empty `Allow:` in its place: without a rule",
    "here, the User-agent lines of its group would join the next group (RFC",
    "9309 section 2.2.1)."
  ), fixed = TRUE)
  adv_none(parts)
  # The group's other rule parts them too.
  two <- c("User-agent: a", "Disallow: /y", "Disallow: /z", "User-agent: *",
           "Disallow: /*", "User-agent: a", "Allow: /y")
  expect_no_match(adv_text_of(two, code), "Keep the line", fixed = TRUE)
  adv_none(two)
  # Each of two idle rules could go alone, but not both.
  both <- c("User-agent: a", "Allow: /y", "Allow: /z", "", "User-agent: a",
            "Disallow: /y", "Allow: /z", "", "User-agent: b", "Disallow: /")
  for (row in c(adv_text_of(both, code), adv_text_of(both, "duplicate_rule"))) {
    expect_match(row, "Keep the line, or put an empty `Allow:`", fixed = TRUE)
  }
  adv_none(both)
})

test_that("repeating a `*` Disallow takes the `*` Allows beside it along", {
  # The WordPress default file and one named group (#130).
  code <- "wildcard_disallows_not_inherited"
  wordpress <- c("User-agent: *", "Disallow: /wp-admin/",
                 "Allow: /wp-admin/admin-ajax.php", "",
                 "User-agent: Googlebot", "Disallow: /tmp/")
  expect_match(adv_text_of(wordpress, code), paste(
    "If the group was meant to add to `User-agent: [*]`, repeat this Disallow",
    "and the Allow on line 3 in it[.]$"
  ))
  adv_none(wordpress)
  # An Allow that opens nothing in it is not named.
  other <- replace(wordpress, 3L, "Allow: /wp-content/uploads/")
  expect_match(adv_text_of(other, code), "repeat this Disallow in it[.]$")
  adv_none(other)
  # A crawler of two groups is sent to one of them.
  two <- c("User-agent: *", "Disallow: /a/", "Disallow: /b/", "Allow: /b/c", "",
           "User-agent: foo", "Disallow: /x", "", "User-agent: *",
           "Disallow: /d", "", "User-agent: foo", "Disallow: /y")
  expect_match(adv_text_of(two, code), paste(
    "If the groups were meant to add to `User-agent: [*]`, repeat these",
    "Disallows and the Allow on line 4 in the group at line 6[.]$"
  ))
  adv_none(two, code)
  # A group that names another crawler too gets no instruction.
  shared <- c("User-agent: *", "Disallow: /a/", "", "User-agent: foo",
              "Disallow: /x", "", "User-agent: foo", "User-agent: bar",
              "Disallow: /y")
  expect_length(grep("repeat this Disallow in the group at line 4[.]$",
                     adv_text_of(shared, code)), 1L)
  adv_none(shared, code)
})

test_that("a crawler let into a closed site is not told to close it (#130)", {
  d <- robots_validate_text(paste0(c(
    "User-agent: *", "Disallow: /", "", "User-agent: Googlebot",
    "Disallow: /private/"
  ), "\n", collapse = ""))$diagnostics
  row <- d[d$code == "wildcard_disallows_not_inherited", ]
  expect_identical(row$severity, "info")
  expect_match(row$message, paste(
    "Such a group often lets a crawler in where `User-agent: [*]` keeps the",
    "others out[.]$"
  ))
  # A group with an Allow of some paths keeps its warning.
  d <- robots_validate_text(paste0(c(
    "User-agent: *", "Disallow: /", "", "User-agent: Googlebot",
    "Allow: /shop/", "Disallow: /private/"
  ), "\n", collapse = ""))$diagnostics
  row <- d[d$code == "wildcard_disallows_not_inherited", ]
  expect_identical(row$severity, "warning")
})

test_that("a reopened path gets advice that closes it (#130)", {
  code <- "allow_reopens_wildcard_disallow"
  # No rule for exactly this path is longer than the Allow.
  public <- c("User-agent: *", "Disallow: /a/", "", "User-agent: YandexBot",
              "Disallow: /", "Allow: /a/public")
  expect_match(adv_text_of(public, code), paste(
    "If this path was meant to stay blocked for it, remove the Allow on line",
    "6[.]$"
  ))
  adv_none(public)
  # Here the `*` Disallow outranks the Allow.
  deeper <- c("User-agent: *", "Disallow: /a/b/", "Disallow: /c",
              "Allow: /a/b/c", "", "User-agent: Googlebot", "Allow: /a/",
              "Allow: /c/d", "Disallow: /")
  expect_match(adv_text_of(deeper, code), paste(
    "If these paths were meant to stay blocked for it, repeat the Disallow on",
    "line 2 and the Allow on line 4 in this group and remove the Allow on line",
    "8[.]$"
  ))
  adv_none(deeper)
  # Without its only rule the group would join the next one.
  sole <- c("User-agent: *", "Disallow: /a", "", "User-agent: *",
            "Disallow: /b", "", "User-agent: foo", "Allow: /a/b",
            "User-agent: bar", "Disallow: /")
  adv_none(sole)
})
