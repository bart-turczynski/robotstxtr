skip_on_cran()

# #245: what `rfc9309_basis` says where a comparison with a model written from
# the RFC alone found the label too strong, and where the design leaves a
# reading out (design/rfc9309-matcher.md sections 4.2, 4.4, 4.6 and 4.8).

# `rules` as octets, `~` for the octets `odd`.
rfc_label <- function(rules, path, odd = raw()) {
  octets <- charToRaw(paste0("User-agent: *\n", rules, "\n"))
  at <- which(octets == charToRaw("~"))
  body <- unlist(lapply(seq_along(octets), function(k) {
    if (k %in% at) odd else octets[[k]]
  }))
  row <- robots_evaluate_text_v1(
    body, paste0("https://example.com", path), "FooBot", reader = "rfc9309",
    url_normalization = "none"
  )$results
  c(row$url_decision, row$rfc9309_basis, row$rfc9309_basis_points)
}

test_that("a `$` can end its pattern where it stands", {
  ends <- c("allow", "choice", "inner_dollar")
  expect_identical(rfc_label("Disallow: /a$b", "/a"), ends)
  expect_identical(rfc_label("Disallow: /*a$b$", "/xa"), ends)
  # What follows the `$` counts for nothing, so the Allow is the longer rule.
  expect_identical(
    rfc_label("Allow: /*ab\nDisallow: /ab$cdef", "/ab")[1:2],
    c("allow", "choice")
  )
  # A `$` at the end is no such rule, and neither is one past the URL.
  expect_identical(rfc_label("Disallow: /a$", "/a"),
                   c("disallow", "required", NA))
  expect_identical(rfc_label("Disallow: /a$b", "/ab"),
                   c("allow", "required", NA))
})

test_that("U+0080 to U+009F can be control characters", {
  for (last in c(0x80, 0x85, 0x9F)) {
    path <- sprintf("/a%%C2%%%02X", last)
    odd <- as.raw(c(0xC2, last))
    expect_identical(rfc_label("Disallow: /a~", path, odd),
                     c("disallow", "choice", "pattern_ws; del_octet"),
                     info = path)
    # In a comment they change nothing.
    expect_identical(rfc_label("Disallow: /a # ~", "/a", odd),
                     c("disallow", "required", NA), info = path)
  }
  # U+00A0 is none, and neither is U+0145, whose second octet is the same.
  expect_identical(
    rfc_label("Disallow: /a~", "/a%C2%A0", as.raw(c(0xC2, 0xA0))),
    c("disallow", "required", NA)
  )
  expect_identical(
    rfc_label("Disallow: /a~", "/a%C5%85", as.raw(c(0xC5, 0x85))),
    c("disallow", "required", NA)
  )
  # DEL alone can be one: the comment on its own range says so.
  rules <- "Disallow: /a\nAllow: /*%C2%85\nDisallow: /a\x7f~"
  expect_identical(
    rfc_label(sub("%C2%85", "~", rules, fixed = TRUE), "/a%7F%C2%85",
              as.raw(c(0xC2, 0x85)))[1:2],
    c("disallow", "choice")
  )
})

test_that("an allow wins a tie of three only if it equals each disallow", {
  three <- "Allow: /a*\nDisallow: /a*\nDisallow: /*a"
  expect_identical(rfc_label(three, "/a"), c("allow", "choice", "tie"))
  # The SHOULD settles these: each disallow has an equal allow.
  settled <- c("allow", "recommended", "tie")
  expect_identical(rfc_label("Allow: /a*\nDisallow: /a*", "/a"), settled)
  expect_identical(rfc_label(paste0(three, "\nAllow: /*a"), "/a"), settled)
  # A third rule that matches but is shorter is no part of the tie.
  expect_identical(
    rfc_label("Allow: /ab\nDisallow: /ab\nDisallow: /a", "/ab"), settled
  )
})

test_that("a reading that the design leaves out changes no label", {
  required <- function(...) {
    label <- rfc_label(...)
    expect_identical(label[-1L], c("required", NA), info = list(...)[[1L]])
    label[[1L]]
  }
  expect_identical(required("Disallow: /*%84$", "/%E3%83%84"), "disallow")
  # Only the comment holds an octet that is not UTF-8.
  latin <- "# ~\nDisallow: /\u00e9"
  expect_identical(required(latin, "/%C3%A9", as.raw(0xE9)), "disallow")
  expect_identical(required("Disallow: /100%", "/100%"), "disallow")
  expect_identical(required("Disallow: /a%2Fb", "/a/b"), "allow")
  expect_identical(required("Disallow: / # ~", "/", as.raw(1)), "disallow")
  expect_identical(required("Allow: *b\nDisallow: /a*", "/aba"), "disallow")
})
