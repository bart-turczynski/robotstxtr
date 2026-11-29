# ROBO-lpsmbnmp: the origin key of an upper-case IDN host. Under rurl's
# legacy reading (no `url_standard`), an upper-case non-ASCII letter is
# punycoded as written and only the ASCII letters are folded afterwards, so
# `BÜCHER.example` and `bücher.example` key as two origins.
#
# These pins state today's (wrong) behavior: the two spellings split in
# robots_origin(), destination_origin() and redirect_url_parts(). The fix
# flips them to equal. Hosts are synthetic and written as escapes.

upper_url <- "https://BÜCHER.example/robots.txt"
lower_url <- "https://bücher.example/robots.txt"

test_that("robots_origin() splits an upper-case IDN host (wrong, pinned)", {
  expect_identical(
    robots_origin(lower_url), "https://xn--bcher-kva.example/robots.txt"
  )
  expect_identical(
    robots_origin(upper_url), "https://xn--bcher-2pa.example/robots.txt"
  )
})

test_that("destination_origin() splits an upper-case IDN host (wrong)", {
  expect_identical(
    destination_origin(lower_url), "https://xn--bcher-kva.example/robots.txt"
  )
  expect_identical(
    destination_origin("https://BÜCHER.example./robots.txt"),
    "https://xn--bcher-2pa.example/robots.txt"
  )
})

test_that("redirect_url_parts() splits an upper-case IDN host (wrong)", {
  expect_identical(redirect_url_parts(lower_url)$host, "xn--bcher-kva.example")
  expect_identical(redirect_url_parts(upper_url)$host, "xn--bcher-2pa.example")
})

test_that("an ASCII-only or A-label spelling already folds", {
  expect_identical(
    robots_origin("https://XN--BCHER-KVA.EXAMPLE/x"),
    "https://xn--bcher-kva.example/robots.txt"
  )
  expect_identical(
    robots_origin("https://BüCHER.example/x"),
    "https://xn--bcher-kva.example/robots.txt"
  )
})
