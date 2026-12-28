# The fetch against a real HTTP server on 127.0.0.1, through the real ssrfr
# and libcurl. Loopback is opened with the public `fetch_allow_ranges`, so
# nothing in the package is mocked, and the server's own log is the evidence
# for what was sent. The fake in helper-fake-ssrfr.R cannot show any of this:
# it never sees a method or a request header.

skip_on_cran()

wr_rules <- "user-agent: *\ndisallow: /private\n"

wr_fetch <- function(url, ...) {
  robots_fetch(url, timeout = 5, fetch_allow_ranges = wire_ranges, ...)$robots
}

wr_with_userinfo <- function(url) {
  sub("http://", "http://user:secret@", url, fixed = TRUE)
}

# The request fields a plain, stateless GET carries. Any other field is the
# fetch telling the server something it should not.
wr_plain_fields <- c("host", "user-agent", "accept", "accept-encoding")

# --- What is sent -------------------------------------------------------------

test_that("the request is one plain GET for /robots.txt", {
  srv <- local_wire_server(list("/robots.txt" = list(body = wr_rules)))
  x <- wr_fetch(srv$url("/deep/page?q=1#frag"))
  expect_identical(x$fetch_outcome, "fetched")
  sent <- srv$requests()
  expect_length(sent, 1L)
  expect_identical(sent[[1L]]$method, "get")
  expect_identical(sent[[1L]]$path, "/robots.txt")
  expect_identical(sent[[1L]]$query, "")
  expect_identical(sent[[1L]]$headers$host, srv$authority)
  expect_identical(setdiff(names(sent[[1L]]$headers), wr_plain_fields),
                   character())
})

test_that("the package's user agent is sent unless the caller gives one", {
  srv <- local_wire_server(list("/robots.txt" = list(body = wr_rules)))
  wr_fetch(srv$url("/"))
  wr_fetch(srv$url("/"), fetch_user_agent = "my-crawler/9")
  agents <- vapply(srv$requests(), function(r) r$headers[["user-agent"]], "")
  expect_identical(agents, c(
    sprintf("robotstxtr/%s", utils::packageVersion("robotstxtr")),
    "my-crawler/9"
  ))
})

test_that("credentials and cookies never reach a server", {
  # The caller's URL holds credentials and the first server sets a cookie.
  # Neither may be sent: not at first, not after a redirect on the same
  # origin, and not to another origin (RFC 9110 section 15.4).
  other <- local_wire_server(list("/rules" = list(body = wr_rules)))
  srv <- local_wire_server(list(
    "/robots.txt" = list(
      status = 302L,
      headers = list("Set-Cookie" = "session=1; Path=/", Location = "/second")
    ),
    "/second" = list(
      status = 302L,
      headers = list("Set-Cookie" = "more=2; Path=/",
                     Location = other$url("/rules"))
    )
  ))
  x <- wr_fetch(wr_with_userinfo(srv$url("/page")))
  expect_identical(x$fetch_outcome, "fetched")
  expect_identical(x$redirect_count, 2L)
  expect_identical(x$robots_url, srv$url("/robots.txt"))
  expect_identical(x$effective_url, other$url("/rules"))
  sent <- c(srv$requests(), other$requests())
  expect_identical(vapply(sent, function(r) r$path, ""),
                   c("/robots.txt", "/second", "/rules"))
  for (request in sent) {
    expect_identical(setdiff(names(request$headers), wr_plain_fields),
                     character(), info = request$path)
  }
})

test_that("a second fetch is not conditional", {
  # The response offers both validators (RFC 9110 section 8.8); a fetch that
  # kept them would send If-None-Match or If-Modified-Since.
  srv <- local_wire_server(list("/robots.txt" = list(
    headers = list(ETag = "\"v1\"", "Cache-Control" = "max-age=3600",
                   "Last-Modified" = "Wed, 04 Nov 2026 08:00:00 GMT"),
    body = wr_rules
  )))
  for (i in 1:2) {
    x <- wr_fetch(srv$url("/"))
    expect_identical(x$etag, "\"v1\"")
    expect_identical(x$body[[1L]], charToRaw(wr_rules))
  }
  sent <- srv$requests()
  expect_length(sent, 2L)
  expect_identical(setdiff(names(sent[[2L]]$headers), wr_plain_fields),
                   character())
})

test_that("a redirect target the guard refuses is never requested", {
  # An address `fetch_allow_ranges` does not list, and a spelling ssrfr
  # refuses. The server listens on 127.0.0.1 only, so its log would miss a
  # request to ::1: what is handed to the real ssrfr is recorded as well.
  dialed <- new.env(parent = emptyenv())
  testthat::local_mocked_bindings(
    acquire_fetch = function(binding) {
      dialed$urls <- c(dialed$urls, binding$url)
      ssrfr::ssrf_fetch(binding)
    },
    .package = "robotstxtr"
  )
  srv <- local_wire_server(list("/robots.txt" = list(body = "unused")))
  port <- sub("^.*:", "", srv$authority)
  targets <- c(loopback = sprintf("http://[::1]:%s/x", port),
               userinfo = sprintf("http://u:p@127.0.0.1:%s/x", port))
  for (reason in names(targets)) {
    from <- local_wire_server(list("/robots.txt" = list(
      status = 301L, headers = list(Location = targets[[reason]])
    )))
    dialed$urls <- character()
    x <- wr_fetch(from$url("/"))
    expect_identical(dialed$urls, from$url("/robots.txt"), info = reason)
    expect_identical(x$fetch_outcome, "ssrf_blocked", info = reason)
    expect_identical(x$safety_block_reason, reason, info = reason)
    expect_length(from$requests(), 1L)
  }
  expect_length(srv$requests(), 0L)
})

# --- What comes back ----------------------------------------------------------

test_that("max_bytes counts decoded bytes", {
  # A few hundred bytes of gzip hold 99,000 bytes of rules. Counting what
  # was sent would store them all.
  decoded <- charToRaw(strrep("user-agent: *\ndisallow: /private\n", 3000L))
  coded <- gzip_file_bytes(decoded)
  expect_lt(length(coded), 5000L)
  srv <- local_wire_server(list("/robots.txt" = list(
    headers = list("Content-Encoding" = "gzip"), body = coded
  )))
  x <- wr_fetch(srv$url("/"), max_bytes = 50000L)
  expect_identical(x$fetch_outcome, "fetched")
  expect_true(x$body_truncated)
  expect_identical(x$body[[1L]], decoded[1:50000])
  expect_identical(x$content_encoding, "gzip")
  x <- wr_fetch(srv$url("/"))
  expect_false(x$body_truncated)
  expect_identical(x$body[[1L]], decoded)
})

test_that("a body at the limit is whole, one byte more is cut", {
  body <- strrep("a", 4097L)
  srv <- local_wire_server(list("/robots.txt" = list(body = body)))
  x <- wr_fetch(srv$url("/"), max_bytes = 4097L)
  expect_false(x$body_truncated)
  expect_identical(x$body_size, 4097L)
  x <- wr_fetch(srv$url("/"), max_bytes = 4096L)
  expect_true(x$body_truncated)
  expect_identical(x$body_size, 4096L)
})

test_that("a body that stops decoding is no body", {
  # The first kilobytes decode; the rest is damaged. None of it is matched.
  set.seed(1)
  rules <- sprintf("disallow: /%06d\n", sample.int(999999L, 8000L))
  coded <- gzip_file_bytes(charToRaw(paste(c("user-agent: *\n", rules),
                                           collapse = "")))
  half <- length(coded) %/% 2L
  coded[half:(half + 200L)] <- as.raw(0xff)
  srv <- local_wire_server(list("/robots.txt" = list(
    headers = list("Content-Encoding" = "gzip"), body = coded
  )))
  d <- allowed_by_robots_url(srv$url("/x"), "examplebot", timeout = 5,
                             fetch_allow_ranges = wire_ranges)
  expect_identical(d$robots$fetch_outcome, "network_error")
  expect_null(d$robots$body[[1L]])
  expect_identical(d$results$allowed, NA)
  expect_identical(d$results$decision_source, "fetch_unknown")
})

test_that("a large error page keeps its status", {
  for (status in c(404L, 503L)) {
    srv <- local_wire_server(list("/robots.txt" = list(
      status = status, body = strrep("x", 5000L)
    )))
    x <- wr_fetch(srv$url("/"), max_bytes = 1000L)
    expect_identical(x$http_status, status)
    expect_identical(x$fetch_outcome,
                     if (status == 404L) "missing" else "http_error")
  }
})

test_that("a body in a coding other than gzip leaves only an error status", {
  routes <- list("/next" = list(body = wr_rules))
  for (status in c(200L, 302L, 404L, 410L, 503L)) {
    routes[["/robots.txt"]] <- list(
      status = status, body = memCompress(charToRaw(wr_rules), "gzip"),
      headers = list("Content-Encoding" = "deflate", Location = "/next")
    )
    srv <- local_wire_server(routes)
    d <- allowed_by_robots_url(srv$url("/private"), "examplebot", timeout = 5,
                               fetch_allow_ranges = wire_ranges)
    info <- as.character(status)
    want <- switch(info, "404" = , "410" = "missing", "503" = "http_error",
                   "network_error")
    expect_identical(d$robots$fetch_outcome, want, info = info)
    expect_identical(d$robots$http_status,
                     if (status >= 400L) status else NA_integer_, info = info)
    expect_identical(d$results$allowed, if (want == "missing") TRUE else NA,
                     info = info)
    expect_length(srv$requests(), 1L)
  }
})

test_that("one layer of gzip is unpacked, and a second one stays", {
  once <- gzip_file_bytes(charToRaw(wr_rules))
  srv <- local_wire_server(list("/robots.txt" = list(
    headers = list("Content-Encoding" = "gzip"), body = gzip_file_bytes(once)
  )))
  x <- wr_fetch(srv$url("/"))
  expect_identical(x$fetch_outcome, "fetched")
  expect_identical(x$body[[1L]], once)
})

test_that("a header as large as news sites send is accepted", {
  wide <- stats::setNames(as.list(rep(strrep("a", 1000L), 20L)),
                          sprintf("X-Pad-%02d", 1:20))
  many <- stats::setNames(as.list(rep("1", 150L)), sprintf("X-F-%03d", 1:150))
  for (headers in list(wide, many)) {
    srv <- local_wire_server(list("/robots.txt" = list(
      headers = headers, body = wr_rules
    )))
    expect_identical(wr_fetch(srv$url("/"))$fetch_outcome, "fetched")
  }
})

test_that("response fields reach the row as sent", {
  srv <- local_wire_server(list("/robots.txt" = list(
    status = 503L,
    headers = stats::setNames(
      list("text/html; charset=utf-8", "120", "Accept-Encoding", "User-Agent"),
      c("Content-Type", "Retry-After", "Vary", "Vary")
    ),
    body = "<html></html>"
  )))
  x <- wr_fetch(srv$url("/"))
  expect_identical(x$content_type, "text/html; charset=utf-8")
  expect_identical(x$retry_after, "120")
  expect_identical(x$retry_after_seconds, 120)
  expect_identical(x$vary, "Accept-Encoding, User-Agent")
})

test_that("a response with two Location fields is never followed", {
  # When libcurl refuses the response, ssrfr may have a status but no
  # field count. A completed redirect with both fields has no usable target.
  # Which libcurl is linked is the machine's, so the test asks curl.
  two <- stats::setNames(list("/a", "/b"), c("Location", "Location"))
  routes <- list("/robots.txt" = list(status = 302L, headers = two),
                 "/a" = list(body = wr_rules), "/b" = list(body = wr_rules))
  srv <- local_wire_server(routes)
  x <- wr_fetch(srv$url("/"))
  linked <- sub("[^0-9.].*$", "", curl::curl_version()$version)
  if (package_version(linked) >= "8.17.0") {
    expect_identical(x$fetch_outcome, "network_error")
    expect_identical(x$terminal_redirect_reason, "none")
  } else {
    expect_identical(x$fetch_outcome, "redirect_error")
    expect_identical(x$terminal_redirect_reason, "no_location")
  }
  expect_length(srv$requests(), 1L)

  routes[["/robots.txt"]] <- list(status = 200L, headers = two,
                                  body = wr_rules)
  x <- wr_fetch(local_wire_server(routes)$url("/"))
  expect_identical(x$fetch_outcome, "network_error")
  expect_null(x$body[[1L]])
})
