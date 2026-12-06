# ROBO-areyzfoy: a rule value holding a raw `{`, `}` or `|`. RFC 3986 bars all
# three from a URI. This file pins what the matchers do with each shape (the
# evidence the message's wording rests on), the warning's rows and messages,
# and the cases that must stay silent.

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

# The `*` group's own info row (ROBO-frmysrfv); the rule line draws none.
uc_wild <- "wildcard_group_not_obeyed"

test_that("ROBO-areyzfoy: an encoded brace or bar is silent", {
  for (value in c("/a%7Bb", "/a%7Db", "/a%7Cb")) {
    expect_identical(uc_rows(value)$code, uc_wild, label = value)
  }
  expect_identical(uc_rows("/a%7cb")$code, c("rule_lowercase_escape", uc_wild))
  expect_identical(uc_rows("/a")$code, uc_wild)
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
    uc_wild
  )
  expect_identical(uc_rows("/a # {x}")$code, uc_wild)
  expect_identical(uc_rows("/a#{x}")$code, c("rule_cut_by_comment", uc_wild))
  # A NUL cuts the value before the brace, so the brace is never read.
  expect_identical(
    robots_validate_text(uc_body(
      "User-agent: *\nDisallow: /a", as.raw(0), "{\n"
    ))$diagnostics$code,
    c("nul_byte", "rule_cut_by_nul", uc_wild)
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

# The message's sentences: what a raw character does, and the placeholder.
# uc_rfc names several raw bytes, uc_rfc1 one.
uc_rfc <- paste0(
  " RFC 3986 bars these characters from a URI, so a client that encodes one ",
  "sends its %XX escape, which this rule does not match: the package's ",
  "Google, Bing and Yandex matchers compare the rule as written, so it ",
  "matches only a URL that carries the raw character."
)

uc_rfc1 <- paste0(
  " RFC 3986 bars this character from a URI, so a client that encodes one ",
  "sends its %XX escape, which this rule does not match: the package's ",
  "Google, Bing and Yandex matchers compare the rule as written, so it ",
  "matches only a URL that carries the raw character."
)

uc_ph <- function(name) {
  paste0(" '", name, "' looks like an unfilled template placeholder, so the ",
         "rule matches no filled-in value.")
}

# The message of each row of the code, for one rule line.
uc_message <- function(value, type = "Disallow") {
  d <- uc_rows(value, type)
  d$message[d$code == "rule_unencoded_character"]
}

test_that("ROBO-areyzfoy: one row per line, each raw byte with its escape", {
  expect_identical(
    uc_message("/a{b"),
    paste0("Pattern holds the raw character '{' (%7B).", uc_rfc1)
  )
  expect_identical(
    uc_message("/a|b"),
    paste0("Pattern holds the raw character '|' (%7C).", uc_rfc1)
  )
  # Listed in ascending byte order, whatever order they appear in.
  expect_identical(
    uc_message("/a}b|c{"),
    paste0("Pattern holds raw characters '{' (%7B), '|' (%7C), '}' (%7D).",
           uc_rfc)
  )
  # An encoded byte beside a raw one is not listed.
  expect_identical(
    uc_message("/a%7Bb{"),
    paste0("Pattern holds the raw character '{' (%7B).", uc_rfc1)
  )
  expect_identical(uc_message("/a{b", "Allow"), uc_message("/a{b"))
  expect_identical(sum(uc_rows("/a{b|c}")$code == "rule_unencoded_character"),
                   1L)
})

test_that("ROBO-areyzfoy: the unfilled placeholder shapes are named", {
  both <- "Pattern holds raw characters '{' (%7B), '}' (%7D)."
  expect_identical(
    uc_message("/p?u={{name}}"),
    paste0(both, uc_ph("{{name}}"), uc_rfc)
  )
  # The inner blanks of `{{ name }}` are part of the placeholder.
  expect_identical(
    uc_message("/p?u={{ name }}"),
    paste0(both, uc_ph("{{ name }}"), uc_rfc)
  )
  expect_identical(
    uc_message("/*|NAME|*"),
    paste0("Pattern holds the raw character '|' (%7C).", uc_ph("*|NAME|*"),
           uc_rfc1)
  )
  # The first placeholder is named; a second is not.
  expect_identical(
    uc_message("/a{{x}}b{{y}}"),
    paste0(both, uc_ph("{{x}}"), uc_rfc)
  )
  # Not a placeholder: no close, a single brace, or a name with a space.
  expect_identical(
    uc_message("/a{{x"),
    paste0("Pattern holds the raw character '{' (%7B).", uc_rfc1)
  )
  expect_identical(
    uc_message("/a{b}"),
    paste0(both, uc_rfc)
  )
  expect_identical(
    uc_message("/*|NA ME|*"),
    paste0("Pattern holds the raw character '|' (%7C).", uc_rfc1)
  )
})

test_that("ROBO-areyzfoy: a placeholder is quoted as the file wrote it", {
  both <- "Pattern holds raw characters '{' (%7B), '}' (%7D)."
  # A non-ASCII byte is written as its hex code, so the message stays ASCII.
  expect_identical(
    uc_message("/p?u={{café}}"),
    paste0(both, uc_ph("{{caf\\xC3\\xA9}}"), uc_rfc)
  )
  # A single quote would end the quoted placeholder, so it is written \x27.
  expect_identical(
    uc_message("/a{{x'y}}"),
    paste0(both, uc_ph("{{x\\x27y}}"), uc_rfc)
  )
})

test_that("ROBO-areyzfoy: a bracket placeholder gets no raw-character row", {
  # `[% name %]` holds no raw character; rule_invalid_percent_escape names it
  # (test-invalid-percent-escape-rswdwrnp.R).
  expect_identical(uc_rows("/[% name %]")$code,
                   c("rule_inner_whitespace", "rule_invalid_percent_escape",
                     uc_wild))
  expect_false("rule_unencoded_character" %in%
                 uc_rows("/[% name %]")$code)
})

test_that("ROBO-areyzfoy: a full-URL value gets its missing-slash row alone", {
  # Such a rule matches no URL path, so a raw byte adds no row to it.
  for (value in c("https://e.example/a{b", "https://e.example/a?q=\"x\"{y}",
                  "HTTP://e.example/a|b")) {
    expect_identical(uc_rows(value)$code,
                     c("rule_missing_leading_slash", uc_wild), label = value)
  }
})

test_that("ROBO-areyzfoy: a brace past the line buffer is not read", {
  long <- paste0("User-agent: *\nDisallow: /", strrep("a", 16700L), "{b\n")
  x <- robots_validate_text(long)$diagnostics
  expect_true("line_too_long" %in% x$code)
  expect_false("rule_unencoded_character" %in% x$code)
})

test_that("ROBO-areyzfoy: invalid UTF-8 and latin1 bytes beside a brace", {
  # A lone 0xE9 after a brace: the value is read as bytes.
  x <- robots_validate_text(uc_body(
    "User-agent: *\nDisallow: /a{", as.raw(0xe9), "\n"
  ))$diagnostics
  expect_true(all(c("invalid_utf8", "rule_unencoded_character") %in% x$code))
  expect_identical(
    x$message[x$code == "rule_unencoded_character"],
    paste0("Pattern holds the raw character '{' (%7B).", uc_rfc1)
  )
  # A latin1-marked body is read as UTF-8, and its brace is still found.
  latin <- "User-agent: *\nDisallow: /a{b\xe9\n"
  Encoding(latin) <- "latin1"
  x <- robots_validate_text(latin)$diagnostics
  expect_identical(
    x$message[x$code == "rule_unencoded_character"],
    paste0("Pattern holds the raw character '{' (%7B).", uc_rfc1)
  )
})
