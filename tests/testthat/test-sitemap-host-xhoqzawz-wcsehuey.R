# ROBO-wcsehuey and ROBO-xhoqzawz: the host of a Sitemap value. Every host is
# synthetic. These pins fix the Sitemap row each value gets on a document
# whose robots.txt URL is known and on supplied text.

sh_codes <- c("invalid_sitemap_url", "unsupported_sitemap_scheme",
              "empty_sitemap_value", "sitemap_internal_host",
              "sitemap_cross_site")

# A group, then one Sitemap line per value: line 2 + k holds values[[k]].
sh_body <- function(values) {
  lines <- c(list(charToRaw("User-agent: *"), charToRaw("Disallow: /p/")),
             lapply(values, function(v) {
               c(charToRaw("Sitemap: "), if (is.raw(v)) v else charToRaw(v))
             }))
  unlist(lapply(lines, function(line) c(line, as.raw(0x0a))),
         use.names = FALSE)
}

# The Sitemap codes each value's line holds, joined with "+" ("" for none).
sh_line_codes <- function(diagnostics, n) {
  rows <- diagnostics[diagnostics$code %in% sh_codes & diagnostics$line > 2L,
                      , drop = FALSE]
  vapply(seq_len(n), function(k) {
    paste(rows$code[rows$line == k + 2L], collapse = "+")
  }, character(1L))
}

sh_document <- function(values, robots_url = NA_character_,
                        effective_url = robots_url) {
  validate_document_bytes(
    sh_body(values), "s", if (is.na(robots_url)) "supplied" else "url",
    robots_url = robots_url, effective_url = effective_url,
    fetch_outcome = if (is.na(robots_url)) "supplied" else "success"
  )$diagnostics
}

sh_codes_of <- function(values, robots_url = NA_character_,
                        effective_url = robots_url) {
  sh_line_codes(sh_document(values, robots_url, effective_url),
                length(values))
}

# The values the host checks read, with the row each gets on supplied text
# and with https://www.example.com/robots.txt as the robots.txt URL.
sh_cases <- function() {
  data.frame(
    value = c(
      "https://intranet/s.xml",
      "https://intranet:8080/s.xml",
      "http://localhost/s.xml",
      "http://LOCALHOST./s.xml",
      "http://api.localhost/s.xml",
      "http://local%68ost/s.xml",
      "http://10.0.0.7/s.xml",
      "http://8.8.8.8/s.xml",
      "http://8.8.8.8:8080/s.xml",
      "https://example.com/s.xml",
      "https://www.example.com/s.xml",
      "https://cdn.example.com/s.xml",
      "HTTPS://EXAMPLE.COM./s.xml",
      "http://example.com:8080/s.xml",
      "https://example.net/s.xml",
      "https://sub.example.co.uk/s.xml",
      "http://[::1]/s.xml",
      "https://foo.internal/s.xml",
      "localhost:8080/s.xml",
      "http://127.1/s.xml",
      "https:///s.xml",
      "gopher://intranet/s.xml"
    ),
    text = c(
      "", "", "", "", "", "", "", "", "",
      "", "", "", "", "", "", "", "", "",
      "invalid_sitemap_url", "invalid_sitemap_url", "invalid_sitemap_url",
      "unsupported_sitemap_scheme"
    ),
    fetched = c(
      "", "", "", "", "", "", "", "", "",
      "", "", "", "", "", "", "", "", "",
      "invalid_sitemap_url", "invalid_sitemap_url", "invalid_sitemap_url",
      "unsupported_sitemap_scheme"
    ),
    stringsAsFactors = FALSE
  )
}

sh_robots_url <- "https://www.example.com/robots.txt"

test_that("each Sitemap value gets its pinned row on supplied text", {
  cases <- sh_cases()
  expect_identical(sh_codes_of(cases$value), cases$text)
  d <- robots_validate_text(sh_body(cases$value))$diagnostics
  expect_identical(sh_line_codes(d, nrow(cases)), cases$text)
})

test_that("each Sitemap value gets its pinned row with a robots.txt URL", {
  cases <- sh_cases()
  expect_identical(sh_codes_of(cases$value, sh_robots_url), cases$fetched)
})
