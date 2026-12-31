skip_on_cran()

# #245: what `rfc9309_basis` says where a comparison with a model written from
# the RFC alone found the label too strong, and where the design leaves a
# reading out (design/rfc9309-matcher.md sections 4.2, 4.4, 4.6 and 4.8).

# `rules` as octets, `~` for the octets `odd`.
rfc_body <- function(rules, odd = raw()) {
  octets <- charToRaw(paste0("User-agent: *\n", rules, "\n"))
  at <- which(octets == charToRaw("~"))
  unlist(lapply(seq_along(octets), function(k) {
    if (k %in% at) odd else octets[[k]]
  }))
}

rfc_label <- function(rules, path, odd = raw()) {
  row <- robots_evaluate_text_v1(
    rfc_body(rules, odd), paste0("https://example.com", path), "FooBot",
    reader = "rfc9309", url_normalization = "none"
  )$results
  c(row$url_decision, row$rfc9309_basis, row$rfc9309_basis_points)
}

# Whether `path` is allowed when the named points take these readings.
rfc_allows <- function(rules, path, readings, odd = raw()) {
  x <- rfc9309_reading_p_v1()
  x[names(readings)] <- readings
  body <- rfc9309_body_context_v1(rfc_body(rules, odd))
  target <- rfc9309_request_targets_v1(paste0("https://example.com", path))
  batch <- rfc9309_batch_v1(body, target, "FooBot", Inf)
  rfc9309_evaluate_v1(batch, rfc9309_group_v1(1L), x)$allow
}

test_that("a `$` can end its pattern where it stands", {
  ends <- c("allow", "choice", "inner_dollar")
  expect_identical(rfc_label("Disallow: /a$b", "/a"), ends)
  expect_identical(rfc_label("Disallow: /*a$b$", "/xa"), ends)
  # What follows the `$` counts for nothing, whichever way length is counted:
  # the rule ties with `/ab$`, where the Allow wins, and is longer than `/a`.
  for (count in rfc9309_variant_points_v1()$specificity$readings) {
    x <- c(inner_dollar = "ends_pattern", specificity = count)
    expect_true(rfc_allows("Allow: /ab$\nDisallow: /ab$cdef", "/ab", x),
                info = count)
    expect_false(rfc_allows("Allow: /a\nDisallow: /ab$cdef", "/ab", x),
                 info = count)
  }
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
  c1 <- as.raw(c(0xC2, 0x85))
  drops <- function(reading, path, odd) {
    rfc_allows("Disallow: /a~", path,
               c(del_octet = reading, pattern_ws = "skip"), odd)
  }
  expect_true(drops("control", "/a%7F", as.raw(0x7F)))
  expect_false(drops("control", "/a%C2%85", c1))
  expect_true(drops("control_c1", "/a%7F", as.raw(0x7F)))
  expect_true(drops("control_c1", "/a%C2%85", c1))
})

test_that("an allow wins a tie of three only if it equals each disallow", {
  three <- "Allow: /a*\nDisallow: /a*\nDisallow: /*a"
  expect_identical(rfc_label(three, "/a"), c("allow", "choice", "tie"))
  for (tie in c("allow_identical", "allow_same_set")) {
    expect_false(rfc_allows(three, "/a", c(tie = tie)), info = tie)
    expect_true(rfc_allows(paste0(three, "\nAllow: /*a"), "/a", c(tie = tie)),
                info = tie)
  }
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
