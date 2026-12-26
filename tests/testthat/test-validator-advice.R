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
