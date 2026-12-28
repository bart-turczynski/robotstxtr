# What a response says it is, and what its body looks like: the raw
# Content-Type and the `content_flag` guess on the fetch row, and the
# validator's content_type_* codes. Neither the header nor the flag changes a
# decision. RFC 9309 section 2.3 asks for text/plain in UTF-8; the header's
# grammar is RFC 9110 sections 8.3 and 5.6. Scripted at the ssrfr boundary;
# test-fetch-wire.R reads the header from a real server.

skip_on_cran()

ty_rules <- "User-agent: *\nDisallow: /private\n"
ty_html <- paste0(
  "<!DOCTYPE html>\n<html><head><title>Not found</title></head>\n",
  "<body><p>Welcome</p></body></html>\n"
)
ty_bytes <- function(...) {
  parts <- lapply(list(...), function(p) {
    if (is.character(p)) charToRaw(p) else as.raw(p)
  })
  unlist(parts)
}
ty_bom <- c(0xef, 0xbb, 0xbf)

# --- The flag: a guess from the body ------------------------------------------

ty_flag <- function(body, ...) {
  local_fake_ssrfr(fake_page(body, ...))
  robots_fetch("http://a/")$robots$content_flag
}

ty_flags <- list(
  html = list(
    ty_html,
    "  <!doctype   HTML>\n<p>x</p>",
    "<HTML lang=\"en\">\n</HTML>",
    "\r\n\t<body>\r\n",
    ty_bytes(ty_bom, "<html>"),
    # XHTML opens with an XML declaration.
    "<?xml version=\"1.0\"?>\n<!DOCTYPE html>\n<html></html>",
    "<!-- x --><!DOCTYPE html><html><body>x</body></html>",
    # A script's warning printed before the page.
    "Warning: oops in x.php\n<html>\n</html>",
    # Minified: the marker is in the middle of a line.
    "<script>var a=1;</script><html></html>",
    "<div><script src=\"/a.js\"></script></div>",
    "<DIV><STYLE>p{}</STYLE></DIV>",
    # What may stand before the root element: a declaration, a stray end tag,
    # another doctype with or without a subset, a section, and a comment that
    # HTML closes early or with `--!>`.
    "<?xml version=\"1.0\"?>\n<div><script>a()</script></div>",
    "</div><p><script>a()</script></p>",
    "<!DOCTYPE foo><div><script>",
    "<!DOCTYPE x [<!ELEMENT div ANY>]><div><style>",
    "<![CDATA[x]]><div><script>",
    "<!--><div><style>", "<!-- a --!><div><style>",
    # A custom element, and a root with a namespace prefix.
    "<app-root></app-root><script src=\"a.js\"></script>",
    "<h:html xmlns:h=\"http://www.w3.org/1999/xhtml\"><style/></h:html>"
  ),
  xml = list(
    "<?xml version=\"1.0\"?>\n<Error/>",
    "<Error><Code>NoSuchKey</Code></Error>",
    "\n  <!-- nothing -->\n",
    # Names that only start like an HTML marker.
    "<header>x</header>",
    "<div><scripts/><styles/></div>",
    # HTML's markers under a root that is not HTML.
    "<svg><style>p{}</style></svg>",
    "<!DOCTYPE svg><svg><style/></svg>",
    "<rss><channel><description><![CDATA[<script>]]></description></channel>",
    "<s:svg xmlns:s=\"http://www.w3.org/2000/svg\"><style/></s:svg>",
    # Hyphenated SVG and MathML names are no custom elements (WHATWG HTML,
    # "valid custom element name").
    "<font-face><style/></font-face>", "<annotation-xml><style/>",
    # A comment that never closes, and a long run of ones that close early.
    "<!-- x <script>a()</script>",
    paste0(strrep("<!-->\n", 22L), "<svg><style/>"),
    # A robots.txt behind a markup comment.
    "<!-- generated -->\nUser-agent: *\nDisallow: /*<script\n"
  ),
  json = list("{\"error\": \"not found\"}", " \n{ }", "[]", "[1, 2]",
              "[{\"a\": 1}]", "[true]"),
  binary = list(
    as.raw(0), ty_bytes("user-agent: *", 0),
    ty_bytes(strrep("a", 4095L), 0),
    ty_bytes("<html>", 0),
    # At least 8 bytes, and over a tenth of them all, are no UTF-8.
    ty_bytes(rep(0xff, 8L), strrep("a", 12L)),
    ty_bytes(rep(0xff, 11L), strrep("a", 89L))
  ),
  none = list(
    ty_rules, "",
    "# Questions? <webmaster@a.example>\nUser-agent: *\nDisallow: /<script>\n",
    "User-agent: *\n# <!DOCTYPE html>\nDisallow: /x <html>\n",
    "x <script></script>\n",
    # A bracket that opens no JSON value.
    "[section]\nuser-agent: *\n", "{x}\nuser-agent: *\n",
    # Just under each of the two thresholds above, and valid UTF-8.
    ty_bytes(rep(0xff, 7L), strrep("a", 13L)),
    ty_bytes(rep(0xff, 10L), strrep("a", 90L)),
    ty_bytes(rep(c(0xc3, 0xa9), 50L)), ty_bytes(ty_bom, ty_rules),
    # Only the first 4096 bytes are looked at.
    ty_bytes(strrep("a", 4096L), 0)
  )
)

test_that("content_flag says what a body looks like", {
  for (flag in names(ty_flags)) {
    want <- if (flag == "none") NA_character_ else flag
    for (i in seq_along(ty_flags[[flag]])) {
      expect_identical(ty_flag(ty_flags[[flag]][[i]]), want,
                       info = paste(flag, i))
    }
  }
})

test_that("the flag and the header are independent", {
  expect_identical(
    ty_flag(ty_rules, headers = list("Content-Type" = "text/html")),
    NA_character_
  )
  expect_identical(
    ty_flag(ty_html, headers = list("Content-Type" = "text/plain")), "html"
  )
  # An error page has a header and no stored body to look at.
  local_fake_ssrfr(fake_page(ty_html, 404L,
                             list("Content-Type" = "text/html")))
  row <- robots_fetch("http://a/")$robots
  expect_identical(row$content_type, "text/html")
  expect_identical(row$content_flag, NA_character_)
})

test_that("neither the flag nor the header changes a decision", {
  # A line ends at its first NUL for Google's parser, so the rule stands.
  bodies <- list(ty_rules, ty_bytes("user-agent: *\ndisallow: /private", 0,
                                    "\n"),
                 ty_bytes("<html>\n", ty_rules))
  flags <- c(NA, "binary", "html")
  for (i in seq_along(bodies)) {
    for (type in c("text/plain", "text/html", "image/png")) {
      local_fake_ssrfr(fake_page(bodies[[i]],
                                 headers = list("Content-Type" = type)))
      x <- allowed_by_robots_url(c("http://a/private", "http://a/y"),
                                 "examplebot")
      expect_identical(x$robots$content_flag, flags[[i]])
      expect_identical(x$results$allowed, c(FALSE, TRUE),
                       info = paste(i, type))
    }
  }
})

test_that("only the final response's Content-Type is on the row", {
  html <- "text/html"
  local_fake_ssrfr(fake_router(list(
    "http://a/robots.txt" = fake_moved("/end", "Content-Type" = html),
    "http://a/end" = fake_page(),
    "http://b/robots.txt" = fake_moved("/robots.txt", "Content-Type" = html)
  ))$handler)
  x <- robots_fetch(c("http://a/", "http://b/"))$robots
  expect_identical(x$fetch_outcome, c("fetched", "redirect_error"))
  expect_identical(x$content_type, c(NA_character_, NA_character_))
  text <- allowed_by_robots_text(ty_html, "http://a/", "examplebot")$robots
  expect_identical(text$content_type, NA_character_)
  expect_identical(text$content_flag, NA_character_)
})

# --- The validator's reading of the header ------------------------------------

ty_validate <- function(type, body = ty_rules, status = 200L, ...) {
  headers <- stats::setNames(as.list(type), rep("Content-Type", length(type)))
  local_fake_ssrfr(fake_page(body, status, headers))
  robots_validate_url("https://example.com/", ...)
}

ty_rows <- function(...) {
  d <- ty_validate(...)$diagnostics
  d[startsWith(d$code, "content_type_"), , drop = FALSE]
}

ty_malformed <- "content_type_malformed"
ty_not_plain <- "content_type_not_text_plain"
ty_unsupported <- "content_type_charset_unsupported"
ty_conflict <- "content_type_charset_conflict"

ty_headers <- list(
  none = c(
    "text/plain", "TEXT/PLAIN", "text/plain;charset=UTF-8",
    "text/plain ; charset=\"utf-8\"",
    "text/plain; format=flowed; charset=us-ascii",
    "Text/Plain;\tCharset=\"US-ASCII\"",
    # The same charset twice says one thing.
    "text/plain; charset=utf-8; charset=UTF-8",
    # A quoted string may hold a tab, a space and a quoted pair.
    "text/plain; format=\"a\tb c\\\"d\"; charset=utf-8"
  ),
  content_type_malformed = c(
    "text", "", "text/", "/plain", "text/plain, text/html",
    "text/plain, text/plain", "text/plain; charset=\"utf-8",
    "text/plain; charset = utf-8", "text/plain; charset=",
    "text/plain; format="
  ),
  content_type_not_text_plain = c(
    "text/html", "application/octet-stream", "text/html; charset=utf-8",
    "text/plainer"
  ),
  content_type_charset_unsupported = c(
    "text/plain; charset=\"\"", "text/plain; charset=latin1",
    "text/plain; charset=utf-16", "text/plain; charset=ISO-8859-1",
    "text/plain; charset=utf-8; charset=us-ascii",
    # Not registered names of UTF-8 (IANA character sets).
    "text/plain; charset=utf8", "text/plain; charset=unicode-1-1-utf-8"
  )
)

test_that("each header has its code, as one warning on the document", {
  for (code in names(ty_headers)) {
    for (type in ty_headers[[code]]) {
      v <- ty_validate(type)
      d <- v$diagnostics[startsWith(v$diagnostics$code, "content_type_"), ]
      if (code == "none") {
        expect_identical(nrow(d), 0L, info = type)
        expect_identical(v$documents$validation_status, "valid", info = type)
        next
      }
      expect_identical(d$code, code, info = type)
      expect_identical(d$severity, "warning", info = type)
      expect_identical(d$line, NA_integer_, info = type)
      expect_identical(d$raw_text, type, info = type)
      expect_identical(v$documents$validation_status, "warning", info = type)
      expect_identical(v$documents$warning_count, 1L, info = type)
    }
  }
})

test_that("no header is no finding, and two fields are one malformed value", {
  expect_identical(nrow(ty_rows(character())), 0L)
  d <- ty_rows(c("text/plain", "text/html"))
  expect_identical(d$code, ty_malformed)
  expect_identical(d$raw_text, "text/plain, text/html")
})

test_that("a wrong type and a wrong charset are two findings", {
  d <- ty_rows("text/html; charset=latin1")
  expect_identical(d$code, c(ty_not_plain, ty_unsupported))
})

test_that("control and non-ASCII bytes in a header are shown escaped", {
  # A quoted string holds no control byte but tab (RFC 9110 section 5.6.4).
  for (byte in c(0x01, 0x1f, 0x7f)) {
    d <- ty_rows(rawToChar(ty_bytes("text/plain; charset=\"u", byte, "\"")))
    expect_identical(d$code, ty_malformed)
    expect_identical(d$raw_text,
                     sprintf("text/plain; charset=\"u\\x%02X\"", byte))
  }
  d <- ty_rows(rawToChar(ty_bytes("text/", 0xe9)))
  expect_identical(d$code, ty_malformed)
  expect_identical(d$raw_text, "text/\\xE9")
  d <- ty_rows(rawToChar(ty_bytes("text/plain; charset=\"", 0xe9, "\"")))
  expect_identical(d$code, ty_unsupported)
  expect_identical(d$raw_text, "text/plain; charset=\"\\xE9\"")
})

test_that("us-ascii, by any of its names, over other bytes is a conflict", {
  utf8 <- ty_bytes("User-agent: *\nDisallow: /caf", c(0xc3, 0xa9), "\n")
  # The IANA registry's names for it, in any letter case, and plain "ASCII",
  # which is not registered but can mean nothing else.
  names <- c("us-ascii", "US-ASCII", "ASCII", "us", "ANSI_X3.4-1968",
             "iso-ir-6", "ANSI_X3.4-1986", "\"ISO_646.irv:1991\"",
             "ISO646-US", "IBM367", "cp367", "csASCII")
  for (type in sprintf("text/plain; charset=%s", names)) {
    expect_identical(nrow(ty_rows(type)), 0L, info = type)
    expect_identical(ty_rows(type, utf8)$code, ty_conflict, info = type)
  }
  ascii <- "text/plain; charset=us-ascii"
  expect_identical(ty_rows(ascii, ty_bytes(ty_bom, ty_rules))$code,
                   ty_conflict)
  # UTF-8 declared over UTF-8 is what the RFC asks for.
  expect_identical(nrow(ty_rows("text/plain; charset=utf-8", utf8)), 0L)
})

test_that("the body's own findings are not repeated for the header", {
  wide <- ty_bytes(c(0xff, 0xfe), as.vector(rbind(charToRaw(ty_rules),
                                                  as.raw(0))))
  latin1 <- ty_bytes("User-agent: *\nDisallow: /caf", 0xe9, "\n")
  cases <- list(
    list("text/plain; charset=us-ascii", wide, "utf16_or_utf32_encoding"),
    list("text/plain; charset=utf-8", wide, "utf16_or_utf32_encoding"),
    list("text/plain; charset=utf-8", latin1, "invalid_utf8"),
    list("text/plain", ty_html, "html_body")
  )
  for (case in cases) {
    codes <- ty_validate(case[[1L]], case[[2L]])$diagnostics$code
    expect_identical(sum(codes == case[[3L]]), 1L, info = case[[3L]])
    expect_false(any(startsWith(codes, "content_type_")), info = case[[3L]])
  }
})

test_that("the header is checked for every document, and only those", {
  # An empty or cut body is a document; an error page is none.
  expect_identical(ty_rows("text/html", raw(), 204L)$code, ty_not_plain)
  long <- paste0("User-agent: *\n", strrep("Disallow: /private\n", 20L))
  expect_identical(ty_rows("text/html", long, max_bytes = 100L)$code,
                   ty_not_plain)
  for (status in c(404L, 503L)) {
    expect_identical(nrow(ty_rows("text/html", ty_html, status)), 0L)
  }
})
