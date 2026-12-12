# Evidence: Yandex Webmaster's robots.txt analyzer, submitted bodies, crawler
# label Yandex, Disallow rules only. The accepted cases and their observation
# IDs are in inst/yandex-corpus/cases.json:
# - ydx-y4-raw-non-ascii-rules and ydx-y4-escaped-rule-control, observed
#   2026-11-24 and 2026-11-30;
# - ydx-20-literal-unicode-rules and ydx-21-escaped-unicode-rules, observed
#   2026-07-17 and 2026-11-24.
# Expected lines are written by hand from those bodies. Allow, wildcards and
# any other character are inferred from the package's Yandex backend.
yandex_unicode_body <- function(id) {
  path <- file.path(yandex_corpus_dir(), "bodies", paste0(id, ".txt"))
  readBin(path, "raw", file.size(path))
}

yandex_unicode_decisions <- function(rule, paths, token = "Yandex",
                                     reader = "yandex") {
  body <- paste0("User-agent: ", token, "\nDisallow: ", rule, "\n")
  robots_evaluate_text_v1(
    body, paste0("https://example.com", paths), token, reader, reader
  )$results$url_decision
}

test_that("the backend matches escaped rules only, whatever the target", {
  # Raw, upper-case and lower-case spellings of one target; the first three
  # characters are measured, U+4E00 is not.
  spellings <- list(
    c("/x/п", "/x/%D0%BF", "/x/%d0%bf"),
    c("/x/é", "/x/%C3%A9", "/x/%c3%a9"),
    c("/x/\U0001F600", "/x/%F0%9F%98%80", "/x/%f0%9f%98%80"),
    c("/x/一", "/x/%E4%B8%80", "/x/%e4%b8%80")
  )
  for (s in spellings) {
    expect_identical(yandex_unicode_decisions(s[[1L]], s), rep("allow", 3L),
                     info = s[[2L]])
    expect_identical(yandex_unicode_decisions(s[[2L]], s),
                     rep("disallow", 3L), info = s[[2L]])
    expect_identical(yandex_unicode_decisions(s[[3L]], s), rep("allow", 3L),
                     info = s[[2L]])
  }
})

test_that("Google matches a raw rule against the escaped URL", {
  # Google, "How Google interprets the robots.txt specification": UTF-8 rule
  # values are compared in percent-encoded form.
  expect_identical(
    yandex_unicode_decisions("/café", "/caf%C3%A9", "Googlebot",
                             "google"),
    "disallow"
  )
})
