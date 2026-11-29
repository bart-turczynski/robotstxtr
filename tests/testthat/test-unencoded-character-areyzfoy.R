# ROBO-areyzfoy: a rule value holding a raw `{`, `}` or `|`. RFC 3986 bars all
# three from a URI. This file first pins what the matchers do with each shape
# (the evidence the message's wording rests on) and the cases that must stay
# silent; the warning's own pins follow in the next commit.

# The validator's rows for one rule line, after a User-agent line.
uc_rows <- function(value, type = "Disallow") {
  robots_validate_text(
    paste0("User-agent: *\n", type, ": ", value, "\n")
  )$diagnostics
}

# A body from pieces: a string is text, a raw vector is bytes.
uc_body <- function(...) {
  parts <- list(...)
  unlist(lapply(parts, function(p) if (is.raw(p)) p else charToRaw(p)))
}

test_that("ROBO-areyzfoy: an encoded brace or bar is silent", {
  for (value in c("/a%7Bb", "/a%7Db", "/a%7Cb")) {
    expect_identical(uc_rows(value)$code, character(0), label = value)
  }
  expect_identical(uc_rows("/a%7cb")$code, "rule_lowercase_escape")
  expect_identical(uc_rows("/a")$code, character(0))
})

test_that("ROBO-areyzfoy: a brace outside a rule value is silent", {
  # A User-agent value, a Sitemap value and a comment never reach the check.
  expect_identical(
    robots_validate_text("User-agent: {x}\nDisallow: /\n")$diagnostics$code,
    "user_agent_cut"
  )
  expect_identical(
    robots_validate_text(
      "Sitemap: https://example.com/{x}.xml\nUser-agent: *\nDisallow: /\n"
    )$diagnostics$code,
    character(0)
  )
  expect_identical(uc_rows("/a # {x}")$code, character(0))
  expect_identical(uc_rows("/a#{x}")$code, "rule_cut_by_comment")
  # A NUL cuts the value before the brace, so the brace is never read.
  expect_identical(
    robots_validate_text(uc_body(
      "User-agent: *\nDisallow: /a", as.raw(0), "{\n"
    ))$diagnostics$code,
    c("nul_byte", "rule_cut_by_nul")
  )
})

# The package's matchers on each shape, under the default url_normalization
# "rfc3986" and under "none": a raw character matches the raw URL and never
# its encoded form, on google, bing and yandex alike (ROBO-areyzfoy).
uc_engines <- list(google = "Googlebot", bing = "bingbot", yandex = "Yandex")

uc_eval <- function(rule, paths, backend, mode = "rfc3986") {
  robots_evaluate_text_v1(
    paste0("User-agent: *\nDisallow: ", rule, "\n"),
    paste0("https://example.com", paths), uc_engines[[backend]], backend,
    backend, url_normalization = mode
  )$results
}

uc_shapes <- list(
  "/p?u={{name}}" = c("/p?u={{name}}", "/p?u=%7B%7Bname%7D%7D"),
  "/*|NAME|*" = c("/x|NAME|y", "/x%7CNAME%7Cy"),
  "/a{b" = c("/a{b", "/a%7Bb"),
  "/a|b" = c("/a|b", "/a%7Cb"),
  "/a}b" = c("/a}b", "/a%7Db")
)

test_that("ROBO-areyzfoy: the matchers compare a raw brace or bar as written", {
  for (mode in c("rfc3986", "none")) {
    for (backend in names(uc_engines)) {
      for (rule in names(uc_shapes)) {
        r <- uc_eval(rule, uc_shapes[[rule]], backend, mode)
        expect_identical(r$url_decision, c("disallow", "allow"),
                         label = paste(mode, backend, rule))
      }
    }
  }
})

test_that("ROBO-areyzfoy: under whatwg the path's braces are encoded first", {
  skip_if_not_installed("rurl")
  # WHATWG encodes `{` and `}` in the path, so the raw rule misses both URLs;
  # a `|` and a query `{` stay raw, so the raw URL is disallowed.
  for (backend in names(uc_engines)) {
    expect_identical(
      uc_eval("/a{b", uc_shapes[["/a{b"]], backend, "whatwg")$url_decision,
      c("allow", "allow"), label = paste(backend, "/a{b")
    )
    expect_identical(
      uc_eval("/a}b", uc_shapes[["/a}b"]], backend, "whatwg")$url_decision,
      c("allow", "allow"), label = paste(backend, "/a}b")
    )
    expect_identical(
      uc_eval("/a|b", uc_shapes[["/a|b"]], backend, "whatwg")$url_decision,
      c("disallow", "allow"), label = paste(backend, "/a|b")
    )
    expect_identical(
      uc_eval("/p?u={{name}}", uc_shapes[["/p?u={{name}}"]], backend,
              "whatwg")$url_decision,
      c("disallow", "allow"), label = paste(backend, "/p?u={{name}}")
    )
  }
})
