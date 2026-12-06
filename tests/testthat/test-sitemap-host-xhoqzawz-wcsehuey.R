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
      # Read as the WHATWG URL Standard reads it, 127.0.0.1 (ROBO-bbnrfsky).
      "http://127.1/s.xml",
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
      "https:///s.xml",
      "gopher://intranet/s.xml"
    ),
    text = c(
      rep("sitemap_internal_host", 10L),
      "", "", "", "", "", "", "", "", "",
      "invalid_sitemap_url", "invalid_sitemap_url",
      "unsupported_sitemap_scheme"
    ),
    # The internal host wins over the cross-site note on its line. An IPv6
    # literal or a name under no listed suffix is its own site.
    fetched = c(
      rep("sitemap_internal_host", 10L),
      "", "", "", "", "",
      "sitemap_cross_site", "sitemap_cross_site", "sitemap_cross_site",
      "sitemap_cross_site",
      "invalid_sitemap_url", "invalid_sitemap_url",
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

test_that("ROBO-wcsehuey: an internal host is a warning naming its form", {
  d <- sh_document(c("https://intranet:8080/s.xml", "http://LOCALHOST./s.xml",
                     "http://api.localhost/s.xml", "http://8.8.8.8/s.xml",
                     "https://intranet/s.xml"))
  rows <- d[d$code == "sitemap_internal_host", , drop = FALSE]
  expect_identical(rows$line, 3:7)
  expect_identical(rows$severity, rep("warning", 5L))
  expect_identical(rows$directive, rep("sitemap", 5L))
  expect_identical(rows$message, c(
    paste0("Sitemap URL host 'intranet' on port 8080 is a single-label ",
           "host, which the public cannot reach; it is probably an internal ",
           "URL left in the file."),
    paste0("Sitemap URL host 'localhost' is a `localhost` name, which the ",
           "public cannot reach; it is probably an internal URL left in the ",
           "file."),
    paste0("Sitemap URL host 'api.localhost' is a `localhost` name, which ",
           "the public cannot reach; it is probably an internal URL left in ",
           "the file."),
    paste0("Sitemap URL host '8.8.8.8' is an IP address, not a host name; ",
           "if it is a private or loopback address, crawlers cannot reach it ",
           "and it is probably an internal URL left in the file."),
    paste0("Sitemap URL host 'intranet' is a single-label host, which the ",
           "public cannot reach; it is probably an internal URL left in the ",
           "file.")
  ))
})

test_that("ROBO-wcsehuey: the host forms are read on the folded host", {
  hosts <- c("intranet", "localhost", "a.b.localhost", "0.0.0.0",
             "255.255.255.255", "10.0.0.7", "256.1.1.1", "1.2.3.999",
             "1.2.3", "1.2.3.4.5", "[::1]", "[::ffff:127.0.0.1]",
             "foo.internal", "printer.local", "localhost.example",
             "mylocalhost", "example.com", NA)
  expect_identical(sitemap_internal_host_form(hosts), c(
    "single_label", "localhost", "localhost", "ipv4", "ipv4", "ipv4",
    NA, NA, NA, NA, NA, NA, NA, NA, NA, "single_label", NA, NA
  ))
  expect_identical(sitemap_internal_host_form(character()), character())
})

test_that("ROBO-wcsehuey: a pure-decimal host is never silent", {
  # rurl either rejects it, as an IPv4 address it cannot hold here, or
  # returns it as a host: as written (a single label) or as the dotted
  # address it reads (127.0.0.1). Each reading has its own row.
  value <- "http://2130706433/s.xml"
  host <- rurl::safe_parse_url(value, host_encoding = "idna",
                               url_standard = "whatwg")$host
  expected <- if (is.null(host) || is.na(host) || !nzchar(host)) {
    "invalid_sitemap_url"
  } else {
    expect_true(host %in% c("2130706433", "127.0.0.1"), label = host)
    "sitemap_internal_host"
  }
  expect_identical(sh_codes_of(value), expected)
  expect_identical(sh_codes_of(value, sh_robots_url), expected)
})

test_that("ROBO-xhoqzawz: another site's Sitemap is an info note", {
  d <- sh_document(
    c("https://natu-care.example/sitemap-index.xml", "https://shop.example/s"),
    "https://shop.example/robots.txt"
  )
  rows <- d[d$code == "sitemap_cross_site", , drop = FALSE]
  expect_identical(rows$line, 3L)
  expect_identical(rows$severity, "info")
  expect_identical(rows$directive, "sitemap")
  expect_identical(rows$message, paste0(
    "Sitemap URL host 'natu-care.example' is on another site than this ",
    "robots.txt's host 'shop.example'. Hosting a sitemap there is allowed, ",
    "but Google documents that a robots.txt reference lets a sitemap list ",
    "only the referring site's URLs (\"Build and submit a sitemap\", ",
    "cross-submission with robots.txt). Check the line is intended, not left ",
    "from a staging or copied site."
  ))
})

test_that("ROBO-xhoqzawz: the Public Suffix List decides the site", {
  values <- c("https://b.example.co.uk/s.xml", "https://y.a.co.uk/s.xml",
              "https://x.a.co.uk/s.xml", "https://a.co.uk/s.xml")
  expect_identical(
    sh_codes_of(values, "https://x.a.co.uk/robots.txt"),
    c("sitemap_cross_site", "", "", "")
  )
  expect_identical(
    sh_codes_of(values, "https://a.example.co.uk/robots.txt"),
    c("", "sitemap_cross_site", "sitemap_cross_site", "sitemap_cross_site")
  )
})

test_that("ROBO-xhoqzawz: case, root dot, IDN, scheme and port are one site", {
  expect_identical(
    sh_codes_of(c("https://bücher.example/s.xml",
                  "HTTPS://XN--BCHER-KVA.EXAMPLE./s",
                  "ftp://xn--bcher-kva.example:2121/s.xml"),
                "https://xn--bcher-kva.example/robots.txt"),
    c("", "", "")
  )
  expect_identical(
    sh_codes_of("https://www.example.com/s.xml",
                "http://EXAMPLE.COM.:8080/robots.txt"),
    ""
  )
})

test_that("ROBO-xhoqzawz: the robots.txt URL as requested is compared", {
  values <- c("https://example.org/s.xml", "https://example.net/s.xml")
  expect_identical(
    sh_codes_of(values, "https://example.org/robots.txt",
                "https://example.net/robots.txt"),
    c("", "sitemap_cross_site")
  )
})

test_that("ROBO-xhoqzawz: a robots.txt URL with no host compares nothing", {
  expect_identical(sh_codes_of("https://example.net/s.xml", "not a url"), "")
})

# example.com/robots.txt moves to example.net's robots.txt, whose Sitemap
# lines name both sites.
sh_fetch_routes <- function() {
  body <- paste0("User-agent: *\nDisallow: /p/\n",
                 "Sitemap: https://example.com/s.xml\n",
                 "Sitemap: https://example.net/s.xml\n")
  list(
    "http://example.com/robots.txt" = function(req) {
      fake_response(301L, url = req$url,
                    headers = list(Location = "http://example.net/robots.txt"))
    },
    "http://example.net/robots.txt" = function(req) {
      fake_response(200L, url = req$url,
                    headers = list(`Content-Type` = "text/plain"), body = body)
    }
  )
}

sh_fake <- function(routes) {
  local_fake_ssrfr(function(req) {
    route <- routes[[req$url]]
    if (is.null(route)) {
      stop(sprintf("unexpected request URL in mock: %s", req$url))
    }
    route(req)
  }, env = parent.frame())
}

test_that("ROBO-xhoqzawz: a fetched body is compared with the URL requested", {
  sh_fake(sh_fetch_routes())
  v <- robots_validate_url("http://example.com/page")
  rows <- v$diagnostics[v$diagnostics$code == "sitemap_cross_site", ,
                        drop = FALSE]
  expect_identical(rows$line, 4L)
  expect_match(rows$message, "host 'example.net' is on another site",
               fixed = TRUE)
  expect_true("redirect_cross_site" %in% v$diagnostics$code)
  # The info note leaves the document's status to its warnings.
  expect_identical(v$documents$warning_count,
                   sum(v$diagnostics$severity == "warning"))
})

test_that("ROBO-xhoqzawz: a destination body is compared with its own URL", {
  # The origin's robots.txt moves to example.net's home page, so the
  # destination's own robots.txt is read.
  routes <- sh_fetch_routes()
  routes[["http://example.com/robots.txt"]] <- function(req) {
    fake_response(301L, url = req$url,
                  headers = list(Location = "http://example.net/"))
  }
  routes[["http://example.net/"]] <- function(req) {
    fake_response(200L, url = req$url,
                  headers = list(`Content-Type` = "text/html"),
                  body = "<html></html>")
  }
  sh_fake(routes)
  v <- robots_validate_url("http://example.com/page", destination_robots = TRUE)
  rows <- v$destination_diagnostics[
    v$destination_diagnostics$code == "sitemap_cross_site", , drop = FALSE
  ]
  expect_identical(rows$line, 3L)
  expect_match(rows$message, "host 'example.com' is on another site",
               fixed = TRUE)
})

test_that("an empty, invalid or schemeless Sitemap value gets no host row", {
  values <- list(
    "", "https:///s.xml", "intranet/s.xml", "localhost:8080/s.xml",
    "gopher://localhost/s.xml",
    c(charToRaw("https://a"), as.raw(0xff), charToRaw("/s.xml"))
  )
  for (robots_url in c(NA, "https://example.com/robots.txt")) {
    d <- expect_no_warning(sh_document(values, robots_url))
    expect_false(any(d$code %in% c("sitemap_internal_host",
                                   "sitemap_cross_site")),
                 label = paste("robots_url", robots_url))
  }
})

test_that("ROBO-bbnrfsky: both Sitemap paths read a short IPv4 host alike", {
  # The WHATWG URL Standard reads `127.1` as 127.0.0.1, an internal host;
  # rurl's legacy reading refused it as an invalid URL.
  value <- "http://127.1/s.xml"
  expect_identical(sitemap_value_diagnostic(value)$code,
                   "sitemap_internal_host")
  expect_identical(sitemap_value_diagnostics(value)[[1L]]$code,
                   "sitemap_internal_host")
})

test_that("a NUL after the host leaves the host row of the host before it", {
  value <- c(charToRaw("http://localhost/s"), as.raw(0x00), charToRaw(".xml"))
  d <- expect_no_warning(sh_document(list(value)))
  expect_identical(d$code[d$line == 3L],
                   c("nul_byte", "sitemap_internal_host"))
})

test_that("latin1 and line-buffer Sitemap values parse without error", {
  latin1 <- "https://b\xfccher.example/s.xml"
  Encoding(latin1) <- "latin1"
  long <- paste0("https://intranet/", strrep("a", 17000L), ".xml")
  d <- expect_no_warning(robots_validate_text(
    paste0("User-agent: *\nSitemap: ", latin1, "\nSitemap: ", long, "\n")
  )$diagnostics)
  expect_true("line_too_long" %in% d$code)
  expect_false("sitemap_cross_site" %in% d$code)
})

# A mix of every case, in order, reversed and with repeats.
sh_mix <- function() {
  cases <- sh_cases()
  set.seed(20261203L)
  c(cases$value, rev(cases$value),
    sample(cases$value, 2L * nrow(cases), replace = TRUE))
}

test_that("the batch and the per-value checks give the same findings", {
  robots <- sitemap_robots_site(sh_robots_url)
  values <- sh_mix()
  for (url in list(NA_character_, sh_robots_url)) {
    batch <- expect_no_warning(sitemap_value_diagnostics(values, url))
    scalar <- lapply(values, sitemap_value_diagnostic,
                     robots = if (is.na(url)) NULL else robots)
    expect_identical(batch, scalar)
  }
})

test_that("a batch that throws gives the same host rows per value", {
  values <- sh_mix()
  clean <- sh_document(values, sh_robots_url)
  local_mocked_bindings(sitemap_parse_batch = function(...) stop("boom"))
  d <- expect_no_warning(sh_document(values, sh_robots_url))
  expect_identical(d, clean)
  expect_identical(sh_line_codes(d, length(values))[seq_len(22L)],
                   sh_cases()$fetched)
})

# Hosts of every kind redirect_site_key() reads: under a listed suffix (one
# and two labels deep), a public suffix itself, under no listed suffix, IP
# literals and IDN, with repeats.
sh_key_hosts <- c(
  "www.example.com", "example.com", "shop.example.co.uk", "co.uk", "uk",
  "www.shop.example", "shop.example", "intranet", "8.8.8.8", "10.0.0.7",
  "[::1]", "[2001:db8::1]", "xn--bcher-kva.example", "xn--bcher-kva.de",
  "www.xn--bcher-kva.de", "a.b.github.io", "www.example.com", "co.uk"
)

test_that("ROBO-xhoqzawz: the batch site keys are redirect_site_key()'s", {
  expect_identical(
    redirect_site_keys(sh_key_hosts),
    vapply(sh_key_hosts, redirect_site_key, character(1L), USE.NAMES = FALSE)
  )
  expect_identical(redirect_site_keys(character()), character())
})

test_that("ROBO-xhoqzawz: a site-key batch that throws keys each host alone", {
  get_domain <- rurl::get_domain
  local_mocked_bindings(
    get_domain = function(url, ...) {
      if (length(url) > 1L) stop("boom")
      get_domain(url, ...)
    },
    .package = "rurl"
  )
  expect_identical(
    redirect_site_keys(sh_key_hosts),
    vapply(sh_key_hosts, redirect_site_key, character(1L), USE.NAMES = FALSE)
  )
})

test_that("ROBO-xhoqzawz: the batch fold is redirect_url_parts()'s", {
  values <- c(
    "https://WWW.Example.COM./s.xml", "https://www.example.com/s%20x.xml",
    "https://bücher.example/s.xml", "https://b%C3%BCcher.example/s.xml",
    "https://example.com/bücher.xml", "http://user%40x@example.com/s",
    "http://local%68ost/s.xml",
    "https://bücher.example/s.xml", "https://example.com/bücher.xml"
  )
  hosts <- rurl::safe_parse_urls(values, host_encoding = "idna",
                                 url_standard = "whatwg")$host
  expect_identical(
    sitemap_folded_hosts(values, hosts),
    vapply(values, function(v) redirect_url_parts(v)$host, character(1L),
           USE.NAMES = FALSE)
  )
})

test_that("ROBO-xhoqzawz: a path's `%` or non-ASCII byte costs no parse", {
  values <- c("https://example.com/s%20x.xml", "https://example.com/bücher")
  hosts <- c("example.com", "example.com")
  local_mocked_bindings(robots_host_fold = function(...) stop("parsed"))
  expect_identical(sitemap_folded_hosts(values, hosts), hosts)
})

# Distinct Sitemap hosts read against a robots.txt URL cost one site-key
# call, rurl::get_domain() over the distinct hosts, not one per host.
# Counted, not timed (ROBO-akiaxfqp): ten hosts and a thousand make the
# same rurl calls. Every host is on the robots.txt URL's site and every path
# holds a `%`, so no row is added and no host is folded again.
test_that("ROBO-xhoqzawz: distinct Sitemap hosts cost one site-key call", {
  counts <- function(n) {
    body <- sh_body(sprintf("https://h%d.example.com/s%%20%d.xml",
                            seq_len(n), seq_len(n)))
    rurl_call_counts(function() {
      d <- validate_document_bytes(
        body, "s", "url", robots_url = sh_robots_url,
        effective_url = sh_robots_url, fetch_outcome = "success"
      )$diagnostics
      expect_false(any(d$code %in% sh_codes))
    }, c("get_domain", "safe_parse_url", "safe_parse_urls"))
  }
  few <- counts(10L)
  expect_gte(few[["get_domain"]], 1L)
  expect_identical(counts(1000L), few)
})

# The same hosts next to relative lines the prechecks reject before any URL
# parse, in the timing tier: per-host work in robotstxtr's own code, which
# the rurl counts cannot see. expect_small_share(), best of five,
# interleaved; the 2x bound of the guard it replaces (ROBO-wwdowbmn).
test_that("ROBO-xhoqzawz: distinct Sitemap hosts cost about as much as none", {
  skip_on_cran()
  skip_timing_tier()
  n <- 3000L
  hosts <- sh_body(sprintf("https://h%d.example.com/s%%20%d.xml",
                           seq_len(n), seq_len(n)))
  relative <- sh_body(sprintf("/h%d/s%%20%d.xml", seq_len(n), seq_len(n)))
  run <- function(body) {
    validate_document_bytes(
      body, "s", "url", robots_url = sh_robots_url,
      effective_url = sh_robots_url, fetch_outcome = "success"
    )$diagnostics
  }
  run(hosts)
  run(relative)
  expect_small_share(function() run(hosts), function() run(relative),
                     share = 2, floor = 0.1)
})
