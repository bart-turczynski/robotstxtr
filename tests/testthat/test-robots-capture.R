# Private captures, through the real ssrfr and libcurl against a server on
# 127.0.0.1 that sends scripted bytes (helper-raw-server.R). Every scripted
# call runs twice, with and without a capture, and must return the same result
# and send the same requests. What a capture holds is compared with what
# ssrfr's exported functions returned for the same hop. Nothing here replaces
# or relies on an ssrfr internal.

# A script's item: a response with this status line, these header lines and
# this body. `missing` bytes of the declared body are never sent.
exchange <- function(status = 200L, fields = "", chunks = list(),
                     missing = 0L, then = "close", head = NULL) {
  if (is.null(head)) {
    size <- sum(lengths(chunks)) + missing
    head <- charToRaw(paste0(
      "HTTP/1.1 ", status, " OK\r\n", fields, "Content-Length: ", size,
      "\r\n\r\n"
    ))
  }
  raw_reply(head, chunks, then)
}

move_to <- function(target, chunks = list()) {
  exchange(302L, paste0("Location: ", target, "\r\n"), chunks)
}

# A URL on one of the server's three origins.
at <- function(origin, path = "/") raw_server()$url(origin, path)

# Runs one call against the server playing `script`. For what no server can be
# told to cause, `prepared` and `fetched` change what ssrfr's two private
# functions return, and `outcome` what a fetch came to, captured or not.
scripted_capture <- function(script, url = at(1L), enabled = TRUE,
                             requests = NULL, prepared = identity,
                             fetched = identity, outcome = identity,
                             timeout = 60,
                             fetch_allow_ranges = wire_ranges, ...) {
  server <- raw_server()
  server$play(script)
  log <- new.env(parent = emptyenv())
  log$prepares <- log$fetches <- 0L
  log$prepared <- log$fetched <- log$bindings <- list()
  # Keep each boundary function before replacing its binding.
  prepare <- acquire_prepare_hop
  diagnose <- acquire_diagnostic
  fetch <- acquire_fetch
  fetch_private <- acquire_private
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(...) {
      log$prepares <- log$prepares + 1L
      prepare(...)
    },
    acquire_diagnostic = function(...) {
      log$prepares <- log$prepares + 1L
      log$prepared[[log$prepares]] <- prepared(diagnose(...))
      log$prepared[[log$prepares]]
    },
    acquire_fetch = function(binding) {
      log$fetches <- log$fetches + 1L
      value <- fetch(binding)
      outcome(value)
    },
    acquire_private = function(binding) {
      log$fetches <- log$fetches + 1L
      x <- fetched(fetch_private(binding))
      x$diagnostic$value <- outcome(x$diagnostic$value)
      log$bindings[[log$fetches]] <- binding
      log$fetched[[log$fetches]] <- x
      x
    },
    acquire_now = function() 1000,
    # Its own tests cover it (test-fetch-ranges-fail-closed.R), and it would
    # take most of this file's time.
    validate_fetch_allow_ranges = function(fetch_allow_ranges) {
      fetch_allow_ranges
    },
    robots_evaluate_url_v1 = function(...) stop("unexpected replay"),
    .package = "robotstxtr"
  )
  x <- if (enabled) robots_capture("private-id", include_sensitive = TRUE)
  if (is.null(requests)) {
    result <- robots_fetch(url, capture = x, timeout = timeout,
                           fetch_allow_ranges = fetch_allow_ranges, ...)
  } else {
    budget <- new.env(parent = emptyenv())
    budget$remaining <- requests
    settings <- new_fetch_settings(
      timeout = timeout, max_bytes = 100L, fetch_user_agent = "bot",
      safety_level = "strict", fetch_allow_ranges = fetch_allow_ranges,
      redirect_limit = 5L, connect_timeout = NULL
    )
    if (enabled) {
      capture_start(x, settings, FALSE, character())
    }
    result <- acquire_robots(robots_origin_key(url), settings,
                             budget = budget, capture = x, source_id = "one")
  }
  sent <- server$requests(length(script))
  expect_length(sent, length(script))
  list(result = result, sent = sent, log = as.list(log), collector = x,
       data = if (enabled) robots_capture_data(x))
}

paired <- function(..., prepares, fetches) {
  plain <- scripted_capture(..., enabled = FALSE)
  saved <- scripted_capture(...)
  expect_identical(saved$result, plain$result)
  expect_identical(saved$sent, plain$sent)
  for (run in list(plain, saved)) {
    expect_identical(run$log$prepares, prepares)
    expect_identical(run$log$fetches, fetches)
  }
  expect_kept_as_returned(saved)
  saved
}

# The capture's hops, in the order they ran, hold what ssrfr returned for them.
expect_kept_as_returned <- function(x) {
  hops <- unlist(lapply(x$data$acquisitions, `[[`, "hops"), recursive = FALSE,
                 use.names = FALSE)
  expect_length(hops, x$log$prepares)
  expect_identical(lapply(hops, `[[`, "prepare"),
                   lapply(x$log$prepared, `[[`, "observations"))
  hops <- Filter(function(hop) !is.null(hop$fetch), hops)
  expect_length(hops, x$log$fetches)
  for (i in seq_along(hops)) {
    fetched <- x$log$fetched[[i]]
    value <- fetched$diagnostic$value
    answered <- inherits(value, "ssrfr_response")
    expect_identical(hops[[i]]$fetch, fetched$diagnostic$observations)
    expect_identical(hops[[i]]$response, if (answered) value)
    expect_identical(hops[[i]]$failure, if (!answered) value)
    expect_identical(hops[[i]]$prepared_url, x$log$bindings[[i]]$url)
    keys <- c("headers", "failure_prefix",
              if (capture_keeps_errors()) "errors",
              "reported_method", "reported_http_version")
    expect_named(hops[[i]]$private, c("attempt", keys))
    for (key in keys) {
      expect_identical(hops[[i]]$private[[key]],
                       capture_component(fetched, key))
    }
  }
}

# The header lines of a request, without the request line.
sent_fields <- function(request) {
  lines <- strsplit(rawToChar(request$bytes), "\r\n", fixed = TRUE)[[1L]]
  lines[nzchar(lines)][-1L]
}

sent_line <- function(request) sub("\r\n.*$", "", rawToChar(request$bytes))

test_that("consent and one call are required even for detached inputs", {
  local_no_hop()
  expect_error(robots_capture("id"), class = "robotstxtr_capture_error")
  expect_error(robots_capture("id", 1), class = "robotstxtr_capture_error")
  expect_error(robots_fetch("bad", capture = TRUE),
               class = "robotstxtr_capture_error")
  x <- paired(list(), c("bad", NA_character_), prepares = 0L, fetches = 0L)
  expect_true(x$data$complete)
  expect_length(x$data$acquisitions, 0L)
  expect_identical(x$data$result, x$result)
  expect_error(robots_fetch("bad", capture = x$collector),
               class = "robotstxtr_capture_error")
  expect_identical(robots_capture_data(x$collector), x$data)
  expect_identical(robots_origin_key(c("HTTPS://A.com:443/x", "bad")),
                   c("https://a.com/robots.txt", NA_character_))
})

test_that("a private chain keeps ordered fields and bytes without forwarding", {
  second <- at(2L, "/path?q=1#frag")
  header <- c(
    charToRaw(paste0(
      "HTTP/1.1 103 Early\r\nX-Early: yes\r\n\r\n",
      "HTTP/1.1 302 Found\r\nX-A: one\r\nX-A: "
    )), as.raw(255), charToRaw(paste0(
      "\r\nSet-Cookie: private-marker\r\nTransfer-Encoding: chunked\r\n",
      "Location: ", second, "\r\n\r\n"
    ))
  )
  binary <- as.raw(c(0, 1, 255))
  trailer <- charToRaw("Location: /late\r\n")
  chunked <- c(charToRaw("3\r\n"), binary, charToRaw("\r\n0\r\n"), trailer,
               charToRaw("\r\n"))
  rules <- charToRaw("User-agent: *\nDisallow: /hidden")
  script <- list(
    exchange(chunks = list(chunked), head = header),
    exchange(307L, paste0("X-B: two\r\nLocation: ", at(3L, "/end"), "\r\n"),
             list(charToRaw("middle"))),
    exchange(200L, "X-C: three\r\n", list(rules))
  )
  x <- paired(script, c(at(1L), "bad", at(1L, "/two")), prepares = 3L,
              fetches = 3L)
  expect_true(x$data$complete)
  expect_identical(x$data$result, x$result)
  expect_identical(x$result$map$source_id, c("robots_1", NA, "robots_1"))
  hops <- x$data$acquisitions$robots_1$hops
  expect_length(hops, 3L)
  expect_identical(hops[[1]]$private$headers$bytes, c(header, trailer))
  expect_identical(hops[[1]]$response$body, binary)
  expect_identical(hops[[2]]$response$body, charToRaw("middle"))
  expect_identical(hops[[3]]$response$body, rules)
  for (i in 2:3) {
    expect_identical(hops[[i]]$private$headers$bytes, script[[i]]$head)
  }
  fields <- hops[[1]]$response$headers
  expect_named(fields, c("x-a", "x-a", "set-cookie", "transfer-encoding",
                         "location"))
  expect_identical(charToRaw(fields[[2]]), as.raw(255))
  expect_identical(Encoding(fields[[2]]), "bytes")
  expect_identical(fields[["location"]], second)
  expect_identical(hops[[1]]$location, second)
  expect_identical(hops[[1]]$target, second)
  expect_identical(hops[[2]]$input, second)

  # Each hop's request is one plain GET: no cookie, no referrer and nothing
  # else of the hop before it.
  expect_identical(vapply(x$sent, `[[`, 1L, "origin"), 1:3)
  expect_identical(vapply(x$sent, sent_line, ""), c(
    "GET /robots.txt HTTP/1.1", "GET /path?q=1 HTTP/1.1", "GET /end HTTP/1.1"
  ))
  for (i in 1:3) {
    expect_setequal(sent_fields(x$sent[[i]]), c(
      paste("Host:", raw_server()$hosts[[i]]),
      paste("User-Agent:", x$data$controls$fetch_ua),
      paste("Accept-Encoding:", hops[[i]]$record$accept_encoding)
    ))
    expect_identical(hops[[i]]$record$pin_used, "127.0.0.1")
  }
  match_rules <- function(body) {
    allowed_by_robots_text(body, "https://a.com/hidden", "bot")$results$allowed
  }
  expect_false(match_rules(x$result$robots$body[[1]]))
  expect_false(match_rules(hops[[3]]$response$body))
  expect_identical(hops[[2]]$prepared_url, at(2L, "/path?q=1"))
  expect_identical(hops[[2]]$record$url, hops[[2]]$prepared_url)
  expect_true(hops[[2]]$record$redirect$cross_origin)
  expect_gt(hops[[2]]$fetch$attempts[[1]]$times[["total"]], 0)
  expect_identical(hops[[2]]$private$reported_method$state, "unavailable")
  expect_identical(hops[[2]]$private$reported_http_version$state, "unavailable")
  expect_identical(unserialize(serialize(x$data, NULL)), x$data)
  expect_identical(summary(x$collector), list(acquisitions = 1L, sources = 1L))
  shown <- capture.output({
    print(x$collector)
    str(x$collector)
    print(summary(x$collector))
    print(format(x$collector))
  })
  expect_false(any(grepl("private-id|private-marker|127.0.0.1|q=1", shown)))
  sent <- lapply(x$sent, `[[`, "bytes")
  for (obj in c(list(x$result, summary(x$collector)), sent)) {
    bytes <- if (is.raw(obj)) obj else serialize(obj, NULL)
    expect_length(grepRaw("private-marker", bytes), 0L)
  }
})

test_that("a preparation refusal has no binding or request", {
  # Without a range to reopen it, the server's own address is refused.
  x <- paired(list(), fetch_allow_ranges = character(), prepares = 1L,
              fetches = 0L)
  expect_true(x$data$complete)
  expect_true(x$data$finished)
  h <- x$data$acquisitions$robots_1$hops[[1]]
  expect_null(h$prepared_url)
  expect_null(h$fetch)
  expect_identical(h$record$result, "refusal")
  expect_identical(h$record$code, "loopback")
  expect_identical(h$failure, x$log$prepared[[1]]$value)
})

test_that("observations ssrfr could not complete are kept and marked", {
  # As ssrfr says it for a name with more answers than it keeps.
  cut <- function(pair) {
    pair$observations$complete <- FALSE
    pair$observations$omitted <- 1L
    pair
  }
  x <- paired(list(), fetch_allow_ranges = character(), prepared = cut,
              prepares = 1L, fetches = 0L)
  expect_false(x$data$complete)
  expect_true(x$data$finished)
  expect_identical(x$data$acquisitions$robots_1$hops[[1]]$prepare$omitted, 1L)

  lost <- function(fetched) {
    fetched$diagnostic$observations$complete <- FALSE
    fetched
  }
  x <- paired(list(exchange()), fetched = lost, prepares = 1L, fetches = 1L)
  expect_false(x$data$complete)
  expect_true(x$data$finished)
})

test_that("a refused, prepared or unprepared redirect stays distinct", {
  userinfo <- sub("//", "//u:p@", at(2L), fixed = TRUE)
  for (target in c("http://[::1]/", userinfo, "/robots.txt")) {
    x <- paired(list(move_to(target)), prepares = 2L, fetches = 1L)
    a <- x$data$acquisitions$robots_1
    expect_true(x$data$complete)
    h <- a$hops[[2]]
    expect_null(h$fetch)
    if (target == "/robots.txt") {
      expect_identical(a$evidence$terminal_redirect_reason, "loop")
      expect_identical(h$prepared_url, at(1L, "/robots.txt"))
      expect_null(h$record)
    } else {
      expect_null(h$prepared_url)
      expect_identical(h$record$result, "refusal")
      expect_true(is.na(h$record$pin_used))
    }
  }
  x <- paired(lapply(paste0("/", 1:6), move_to), prepares = 6L, fetches = 6L)
  a <- x$data$acquisitions$robots_1
  expect_identical(a$evidence$terminal_redirect_reason, "over_budget")
  expect_identical(a$evidence$location_header, "/6")
  expect_identical(a$evidence$final_http_status, 302L)
  expect_length(a$hops, 6L)
  for (item in list(exchange(302L), move_to("///bad"),
                    exchange(302L, "Location: /a\r\nLocation: /b\r\n"))) {
    x <- paired(list(item), prepares = 1L, fetches = 1L)
    h <- x$data$acquisitions$robots_1$hops[[1]]
    # A libcurl that refuses the second Location stops reading there.
    kept <- h$private$headers$bytes
    expect_identical(kept, item$head[seq_along(kept)])
    if (is.null(h$failure)) {
      expect_length(kept, length(item$head))
    }
    expect_identical(h$ambiguous_location, !is.null(h$failure) ||
                       identical(h$location, "///bad"))
  }
})

test_that("a Location refused by curl remains a transport failure", {
  # What ssrfr answers when libcurl (8.17.0 and later) stops at a second,
  # differing Location: the status, but no count of the fields.
  refused <- function(value) {
    fake_failure("protocol-error", check = "location", status = 302L)
  }
  x <- paired(list(move_to("/a")), outcome = refused, prepares = 1L,
              fetches = 1L)
  expect_identical(x$result$robots$fetch_outcome, "network_error")
  expect_identical(x$result$robots$terminal_redirect_reason, "none")
  expect_true(x$data$acquisitions$robots_1$hops[[1]]$ambiguous_location)

  both <- exchange(302L, "Location: /a\r\nLocation: /b\r\n")
  x <- paired(list(both), prepares = 1L, fetches = 1L)
  counted <- isTRUE(x$log$bindings[[1]]$state$location_count > 1L)
  expect_identical(x$result$robots$fetch_outcome,
                   if (counted) "redirect_error" else "network_error")
  expect_identical(x$result$robots$terminal_redirect_reason,
                   if (counted) "no_location" else "none")
  expect_true(x$data$acquisitions$robots_1$hops[[1]]$ambiguous_location)
})

test_that("an interim Location that differs is passed over or refused", {
  # libcurl hands over both header blocks, and the final Location is followed.
  # From 8.17.0 until 8.24.0 it refuses that one as a second Location. ssrfr
  # reports that as a transport check: its "location" is for two in one header.
  both <- move_to("/next")
  both$head <- c(charToRaw("HTTP/1.1 103 Early\r\nLocation: /early\r\n\r\n"),
                 both$head)
  linked <- sub("[^0-9.].*$", "", curl::curl_version()$version)
  linked <- package_version(linked)
  refused <- linked >= "8.17.0" && linked < "8.24.0"
  n <- if (refused) 1L else 2L
  x <- paired(list(both, exchange())[seq_len(n)], prepares = n, fetches = n)
  expect_identical(x$result$robots$fetch_outcome,
                   if (refused) "network_error" else "fetched")
  hops <- x$data$acquisitions$robots_1$hops
  kept <- hops[[1]]$private$headers$bytes
  expect_identical(kept, both$head[seq_along(kept)])
  expect_false(hops[[1]]$ambiguous_location)
  if (refused) {
    expect_identical(hops[[1]]$failure$cause, "protocol-error")
    expect_identical(hops[[1]]$failure$detail$check, "transport")
  } else {
    expect_length(kept, length(both$head))
    expect_identical(hops[[2]]$prepared_url, at(1L, "/next"))
  }
})

test_that("losing a prepare time cannot move a redirect to another hop", {
  normal <- capture_time
  clock <- new.env(parent = emptyenv())
  clock$calls <- 0L
  testthat::local_mocked_bindings(
    capture_time = function(start) {
      clock$calls <- clock$calls + 1L
      if (clock$calls == 3L) stop("second preparation")
      normal(start)
    }
  )
  script <- list(move_to("/second"), move_to("/third"), exchange())
  x <- paired(script, prepares = 3L, fetches = 3L)
  expect_false(x$data$complete)
  hops <- x$data$acquisitions$robots_1$hops
  expect_length(hops, 3L)
  expect_identical(hops[[1]]$target, at(1L, "/second"))
  expect_null(hops[[2]]$prepare_time)
  expect_identical(hops[[2]]$location, "/third")
  expect_identical(hops[[2]]$target, at(1L, "/third"))
  expect_identical(hops[[3]]$prepared_url, hops[[2]]$target)
})

test_that("a shared request budget stops before even preparing a target", {
  for (n in 0:1) {
    script <- if (n == 0L) list() else list(move_to("/next"))
    x <- paired(script, requests = n, prepares = n, fetches = n)
    a <- x$data$acquisitions$one
    expect_identical(a$budget_before, n)
    expect_identical(a$budget_after, 0L)
    expect_identical(a$evidence$legacy_fetch_outcome, "budget_exhausted")
    expect_length(a$hops, n)
  }
})

test_that("failure, empty and ignored bodies remain distinguishable", {
  chunks <- list(charToRaw("ab"), charToRaw("cdefg"))
  whole <- do.call(c, chunks)
  for (status in c(200L, 404L, 503L)) {
    item <- exchange(status, "Retry-After: 10\r\n", chunks)
    run <- function(limit) {
      x <- paired(list(item), max_bytes = limit, prepares = 1L, fetches = 1L)
      expect_true(x$data$complete)
      x$data$acquisitions$robots_1
    }
    full <- run(7L)
    expect_identical(full$hops[[1]]$response$body, whole)
    expect_equal(full$evidence$stored_bytes, if (status == 200L) 7 else 0)
    cut <- run(4L)
    h <- cut$hops[[1]]
    row <- h$fetch$attempts[[1]]
    expect_equal(row$observed, 7)
    expect_identical(row$measurement, "lower-bound")
    if (status == 200L) {
      expect_equal(cut$evidence$observed_bytes, 7)
      expect_equal(cut$evidence$stored_bytes, 4)
      expect_identical(cut$evidence$termination_reason, "ceiling")
      expect_identical(h$response$body, charToRaw("abcd"))
      expect_identical(h$private$failure_prefix$state, "not-applicable")
    } else {
      # The two bytes before the delivery that passed the limit, or none when
      # a busy machine read both in one.
      prefix <- h$private$failure_prefix
      expect_null(h$response)
      expect_true(row$retained %in% c(0, 2))
      expect_identical(prefix$bytes, whole[seq_len(row$retained)])
      expect_identical(prefix$extent, "incomplete")
      expect_false(prefix$capped)
      expect_identical(cut$evidence$final_http_status, status)
    }
  }
  x <- paired(list(exchange()), prepares = 1L, fetches = 1L)
  expect_identical(x$data$acquisitions$robots_1$hops[[1]]$response$body, raw())
})

test_that("a body that stops short is kept as a prefix, never as a body", {
  item <- exchange(chunks = list(charToRaw("ab")), missing = 5L)
  x <- paired(list(item), prepares = 1L, fetches = 1L)
  a <- x$data$acquisitions$robots_1
  expect_null(a$hops[[1]]$response)
  expect_identical(a$hops[[1]]$private$failure_prefix$bytes, charToRaw("ab"))
  expect_identical(a$evidence$transport_error_kind, "network_error")
  expect_false(a$evidence$body_present)
})

test_that("a timeout and a failed handshake keep their kinds", {
  # The server takes the request and never answers.
  silent <- list(raw_reply(then = "wait"))
  x <- paired(silent, timeout = 4, prepares = 1L, fetches = 1L)
  a <- x$data$acquisitions$robots_1
  expect_identical(a$evidence$transport_error_kind, "timeout")
  expect_identical(a$hops[[1]]$record$cause, "timeout")
  # It speaks no TLS, so it closes the connection instead.
  https <- sub("http:", "https:", at(1L), fixed = TRUE)
  x <- paired(list(raw_reply()), https, prepares = 1L, fetches = 1L)
  a <- x$data$acquisitions$robots_1
  expect_identical(a$evidence$transport_error_kind, "tls_error")
  expect_null(a$hops[[1]]$response)
})

# What ssrfr#29 keeps of attempts that failed: `...` holds one text for each,
# in curl's words for a certificate it refused (ssrfr's
# design/evidence/2026-12-25-transport-errors.txt).
curl_errors <- function(..., omitted = 0L) {
  attempts <- lapply(seq_along(c(...)), function(i) {
    text <- charToRaw(paste0(
      "SSL peer certificate or SSH remote key was not OK [127.0.0.1]:\n",
      c(...)[[i]]
    ))
    list(attempt = i, class = "curl_error_peer_failed_verification",
         message = text, source_bytes = as.numeric(length(text)),
         kept_bytes = as.numeric(length(text)), capped = FALSE)
  })
  structure(list(state = "available", attempts = attempts, omitted = omitted),
            class = "ssrfr_sensitive")
}

# What an object prints, and that with every value a result holds.
printed <- function(x) {
  charToRaw(paste(utils::capture.output({
    print(x)
    utils::str(x)
    cat(format(x))
  }), collapse = "\n"))
}
seen_of <- function(result) c(serialize(result, NULL), printed(result))

test_that("a capture keeps curl's error for a refused certificate", {
  skip_if_not(capture_keeps_errors(), "this ssrfr keeps no errors")
  https <- sub("http:", "https:", at(1L), fixed = TRUE)
  reasons <- c(
    expired = "SSL certificate problem: certificate has expired",
    wrong_host = paste(
      "SSL: no alternative certificate subject name matches target hostname",
      "'127.0.0.1'"
    ),
    self_signed = "SSL certificate problem: self signed certificate",
    no_issuer = paste(
      "SSL certificate problem: unable to get local issuer certificate"
    )
  )
  for (reason in reasons) {
    given <- curl_errors(reason)
    # The server speaks no TLS, so the handshake fails; ssrfr's words for it
    # give way to those for a certificate.
    x <- paired(
      list(raw_reply()), https, prepares = 1L, fetches = 1L,
      fetched = function(x) {
        x$capture$errors <- given
        x
      }
    )
    hop <- x$data$acquisitions$robots_1$hops[[1]]
    expect_identical(hop$private$errors, given)
    expect_true(x$data$complete)
    expect_identical(x$result$robots$fetch_outcome, "tls_error")
    expect_length(grepRaw(reason, seen_of(x$result), fixed = TRUE), 0L)
    expect_length(grepRaw(reason, printed(x$collector), fixed = TRUE), 0L)
  }
})

test_that("curl's own error is kept for each hop and each failed attempt", {
  skip_if_not(capture_keeps_errors(), "this ssrfr keeps no errors")
  # The first hop answers, and the second one's handshake fails. The redirect
  # has a query, which is in no word curl says.
  target <- sub("http://", "https://", at(2L, "/r?key=private-query"),
                fixed = TRUE)
  x <- paired(list(move_to(target), raw_reply()), prepares = 2L, fetches = 2L)
  hops <- x$data$acquisitions$robots_1$hops
  expect_identical(hops[[1]]$private$errors$state, "not-applicable")
  errors <- hops[[2]]$private$errors
  expect_identical(errors$state, "available")
  expect_length(errors$attempts, 1L)
  said <- errors$attempts[[1]]
  expect_identical(said$attempt, 1L)
  expect_match(said$class, "^curl_error_")
  text <- rawToChar(said$message)
  expect_true(nzchar(text))
  expect_no_match(text, "private-query", fixed = TRUE)
  expect_length(grepRaw(said$message, seen_of(x$result), fixed = TRUE), 0L)
  expect_length(grepRaw(said$class, seen_of(x$result), fixed = TRUE), 0L)
  expect_true(x$data$complete)

  # An attempt that failed over keeps its own error beside the last one's.
  both <- curl_errors("SSL certificate problem: certificate has expired",
                      "SSL certificate problem: self signed certificate")
  x <- paired(
    list(exchange()), prepares = 1L, fetches = 1L,
    fetched = function(x) {
      x$capture$errors <- both
      x
    }
  )
  hop <- x$data$acquisitions$robots_1$hops[[1]]
  expect_identical(hop$private$errors$attempts, both$attempts)
  expect_identical(x$result$robots$fetch_outcome, "fetched")
  expect_true(x$data$complete)
})

test_that("an error that was lost or cut short leaves the capture incomplete", {
  skip_if_not(capture_keeps_errors(), "this ssrfr keeps no errors")
  full <- curl_errors("SSL certificate problem: certificate has expired")
  cut <- unread <- full
  cut$attempts[[1]]$capped <- TRUE
  unread$attempts[[1]]["message"] <- list(NULL)
  lost <- structure(list(state = "unavailable"), class = "ssrfr_sensitive")
  given <- list(
    full, cut, unread, lost,
    curl_errors("SSL certificate problem: certificate has expired",
                omitted = 1L),
    # Shapes no ssrfr of today gives.
    odd = structure(
      list(state = "available", attempts = c("a", "b")),
      class = "ssrfr_sensitive"
    ),
    none = structure(list(state = "available"), class = "ssrfr_sensitive")
  )
  for (i in seq_along(given)) {
    x <- paired(
      list(exchange()), prepares = 1L, fetches = 1L,
      fetched = function(x) {
        x$capture$errors <- given[[i]]
        x
      }
    )
    expect_identical(x$data$complete, i == 1L)
    hop <- x$data$acquisitions$robots_1$hops[[1]]
    expect_type(hop$response$body, "raw")
    expect_identical(hop$private$errors, given[[i]])
  }
})

test_that("an ssrfr that keeps no errors still gives a complete capture", {
  expect_false(capture_keeps_errors(function(binding, reports = FALSE) NULL))
  expect_true(capture_keeps_errors(function(binding, errors = FALSE) NULL))
  testthat::local_mocked_bindings(capture_keeps_errors = function(...) FALSE)
  https <- sub("http:", "https:", at(1L), fixed = TRUE)
  x <- paired(list(raw_reply()), https, prepares = 1L, fetches = 1L)
  expect_true(x$data$complete)
  hop <- x$data$acquisitions$robots_1$hops[[1]]
  expect_false("errors" %in% names(hop$private))
  expect_identical(x$result$robots$fetch_outcome, "tls_error")
})

test_that("pin mismatch withholds every sensitive response component", {
  # No server can cause a mismatch. ssrfr answers one with this failure and
  # withholds each component; the marker it received must not get past that.
  testthat::local_mocked_bindings(
    capture_component = function(fetched, key) list(state = "withheld")
  )
  mismatch <- function(value) fake_failure("pin-mismatch")
  item <- exchange(fields = "X: private-marker\r\n",
                   chunks = list(charToRaw("private-marker")))
  x <- paired(list(item), outcome = mismatch, prepares = 1L, fetches = 1L)
  expect_identical(x$result$robots$fetch_outcome, "network_error")
  h <- x$data$acquisitions$robots_1$hops[[1]]
  expect_identical(h$failure$cause, "pin-mismatch")
  expect_null(h$response)
  expect_identical(h$private$headers$state, "withheld")
  expect_identical(h$private$failure_prefix$state, "withheld")
  if (capture_keeps_errors()) {
    expect_identical(h$private$errors$state, "withheld")
  }
  expect_length(grepRaw("private-marker", serialize(x$data, NULL)), 0L)
})

test_that("two origins share one failed destination, including origin reuse", {
  # Ports of 127.0.0.1 are one site, so the origins are "localhost", a name of
  # another site that resolves to the same machine.
  local <- function(origin) sub("127.0.0.1", "localhost", at(origin))
  script <- list(move_to(at(3L, "/x")), exchange(),
                 move_to(at(3L, "/y")), exchange(), raw_reply())
  for (reuse in c(FALSE, TRUE)) {
    url <- c(local(1L), local(2L), if (reuse) at(3L))
    x <- paired(script, url, destination_robots = TRUE,
                fetch_allow_ranges = c(wire_ranges, "::1/128"),
                prepares = 5L, fetches = 5L)
    expect_identical(vapply(x$sent, `[[`, 1L, "origin"),
                     c(1L, 3L, 2L, 3L, 3L))
    expect_true(x$data$complete)
    expect_identical(x$data$result, x$result)
    expect_length(x$data$acquisitions, 3L)
    id <- if (reuse) "robots_3" else "destination_1"
    expect_identical(x$data$links[["destination_1"]], id)
    expect_identical(x$result$destination_map$destination_source_id,
                     rep("destination_1", 2L))
    expect_identical(x$data$acquisitions[[id]]$evidence$transport_error_kind,
                     "network_error")
  }
})

test_that("a recording error is private and cannot cause a retry", {
  testthat::local_mocked_bindings(
    capture_record = function(...) stop("private-marker")
  )
  expect_silent(x <- paired(list(exchange()), prepares = 1L, fetches = 1L))
  expect_false(x$data$complete)
  expect_true(x$data$finished)
  expect_identical(x$data$acquisitions$robots_1$hops[[1]]$response$body, raw())
  expect_length(grepRaw("private-marker", serialize(x$data, NULL)), 0L)
})

test_that("copy caps are independent of source extent", {
  for (delta in -1:1) {
    n <- 1048576L + delta
    item <- exchange(chunks = list(raw(n)), missing = 1L)
    x <- paired(list(item), max_bytes = 1048577L, prepares = 1L, fetches = 1L)
    part <- x$data$acquisitions$robots_1$hops[[1]]$private$failure_prefix
    expect_equal(part$source_bytes, n)
    expect_length(part$bytes, min(n, 1048576L))
    expect_identical(part$capped, delta > 0L)
    expect_identical(part$extent, "incomplete")
    expect_identical(x$data$complete, delta <= 0L)

    base <- "HTTP/1.1 200 OK\r\nContent-Length: 0\r\nX: "
    n <- 65536L + delta
    pad <- strrep("x", n - nchar(base) - 4L)
    head <- charToRaw(paste0(base, pad, "\r\n\r\n"))
    x <- paired(list(exchange(head = head)), prepares = 1L, fetches = 1L)
    part <- x$data$acquisitions$robots_1$hops[[1]]$private$headers
    expect_equal(part$source_bytes, n)
    expect_identical(part$bytes, head[seq_len(min(n, 65536L))])
    expect_identical(part$capped, delta > 0L)
  }
})

test_that("private errors hide condition text and leave capture unfinished", {
  x <- robots_capture("private-id", TRUE)
  testthat::local_mocked_bindings(
    acquire_diagnostic = function(...) {
      stop(structure(list(message = "private-marker", call = NULL),
                     class = c("ssrfr_error", "error", "condition")))
    }
  )
  err <- tryCatch(robots_fetch("https://a.com", capture = x), error = identity)
  expect_s3_class(err, "robotstxtr_acquisition_error")
  expect_identical(conditionMessage(err),
                   "ssrfr refused the acquisition request.")
  expect_false("detail" %in% names(err))
  expect_length(grepRaw("private-marker", serialize(err, NULL)), 0L)
  expect_false(robots_capture_data(x)$finished)
  expect_false(robots_capture_data(x)$complete)
})

test_that("a collector rejects attributes carrying executable values", {
  x <- robots_capture("private-id", TRUE)
  url <- structure("bad", context = new.env())
  expect_error(robots_fetch(url, capture = x),
               class = "robotstxtr_capture_error")
  expect_false(robots_capture_data(x)$finished)
})

test_that("capture remains isolated across calls", {
  first <- scripted_capture(list(exchange(404L, "X-A: private-marker\r\n")))
  next_call <- scripted_capture(list(exchange()))
  expect_length(grepRaw("private-marker", serialize(next_call$data, NULL)), 0L)
  expect_identical(robots_capture_data(first$collector), first$data)
  expect_identical(first$data$acquisitions$robots_1$hops[[1]]$record$status,
                   404L)
  expect_type(first$data$time$elapsed, "double")
  expect_gte(first$data$time$elapsed, 0)
  expect_identical(first$data$controls$safety_level, "strict")
  expect_true(paste("User-Agent:", first$data$controls$fetch_ua) %in%
                sent_fields(first$sent[[1]]))
  expect_equal(first$data$policy$max_header_bytes, 65536)
})
