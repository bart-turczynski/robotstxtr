# Exercise the pinned guard and its real callbacks, with no resolver or
# sockets. Compare the entire option list and guard transcript in both modes.
exchange <- function(status = 200L, fields = "", chunks = list(),
                     error = NULL, pin = "8.8.8.8", buffer = NULL) {
  if (is.null(buffer)) {
    buffer <- charToRaw(paste0("HTTP/1.1 ", status, " OK\r\n", fields, "\r\n"))
  }
  list(status = status, buffer = buffer, chunks = chunks, error = error,
       pin = pin)
}

move_to <- function(target) {
  exchange(302L, paste0("Location: ", target, "\r\n"))
}

scripted_capture <- function(script, url = "https://a.com/",
                             enabled = TRUE, answers = "8.8.8.8",
                             requests = NULL, ...) {
  log <- new.env(parent = emptyenv())
  log$options <- list()
  log$queries <- character()
  log$prepares <- log$fetches <- 0L
  # Save each public entry point before replacing its binding.
  counted <- function(fun, field) {
    force(fun)
    function(...) {
      log[[field]] <- log[[field]] + 1L
      fun(...)
    }
  }
  testthat::local_mocked_bindings(
    ssrf_prepare_hop = counted(ssrfr::ssrf_prepare_hop, "prepares"),
    ssrf_prepare_hop_diagnostic = counted(
      ssrfr::ssrf_prepare_hop_diagnostic, "prepares"
    ),
    ssrf_fetch = counted(ssrfr::ssrf_fetch, "fetches"),
    ssrf_fetch_private = counted(ssrfr::ssrf_fetch_private, "fetches"),
    dep_nslookup = function(query) {
      log$queries <- c(log$queries, query)
      answers
    },
    now = function() 0,
    elapsed_since = function(start) 0,
    dep_curl_transfer = function(opts, on_body, debug, progress) {
      i <- length(log$options) + 1L
      log$options[[i]] <- opts
      item <- script[[i]]
      port <- if (startsWith(opts$url, "https:")) 443L else 80L
      debug(0L, charToRaw(sprintf("Trying %s:%d...\n", item$pin, port)))
      go <- TRUE
      for (chunk in item$chunks) {
        go <- on_body(chunk, function() item$buffer)
        if (!go) break
      }
      list(aborted = !go, failed = NULL, error = item$error,
           multiple_location = item$multiple_location,
           status = item$status, headers = item$buffer, connect = 0.1,
           times = c(connect = 0.1, total = 0.2))
    },
    .package = "ssrfr"
  )
  testthat::local_mocked_bindings(
    acquire_now = function() 1000,
    robots_evaluate_url_v1 = function(...) stop("unexpected replay"),
    .package = "robotstxtr"
  )
  x <- if (enabled) robots_capture("private-id", include_sensitive = TRUE)
  if (is.null(requests)) {
    result <- robots_fetch(url, capture = x, ...)
  } else {
    budget <- new.env(parent = emptyenv())
    budget$remaining <- requests
    settings <- new_fetch_settings(
      timeout = 10, max_bytes = 100L, fetch_user_agent = "bot",
      safety_level = "strict", fetch_allow_ranges = character(),
      redirect_limit = 5L, connect_timeout = NULL
    )
    if (enabled) {
      capture_start(x, settings, FALSE, character())
    }
    result <- acquire_robots(robots_origin_key(url), settings,
                             budget = budget, capture = x, source_id = "one")
  }
  expect_length(log$options, length(script))
  list(result = result, log = as.list(log), collector = x,
       data = if (enabled) robots_capture_data(x))
}

paired <- function(..., prepares, fetches) {
  plain <- scripted_capture(..., enabled = FALSE)
  saved <- scripted_capture(...)
  expect_identical(saved$result, plain$result)
  expect_identical(saved$log, plain$log)
  expect_identical(saved$log$prepares, prepares)
  expect_identical(saved$log$fetches, fetches)
  saved
}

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
  header <- c(
    charToRaw(paste0(
      "HTTP/1.1 103 Early\r\nLocation: /early\r\n\r\n",
      "HTTP/1.1 302 Found\r\nX-A: one\r\nX-A: "
    )), as.raw(255), charToRaw(paste0(
      "\r\nSet-Cookie: private-marker\r\n",
      "Location: https://b.org/path?q=1#frag\r\n\r\nLocation: /late\r\n"
    ))
  )
  binary <- as.raw(c(0, 1, 255))
  rules <- charToRaw("User-agent: *\nDisallow: /hidden")
  script <- list(
    exchange(302L, chunks = list(binary), buffer = header),
    exchange(307L, "X-B: two\r\nLocation: https://c.net/end\r\n",
             list(charToRaw("middle"))),
    exchange(200L, "X-C: three\r\n", list(rules))
  )
  x <- paired(script, c("https://a.com/", "bad", "https://A.com/two"),
              prepares = 3L, fetches = 3L)
  expect_true(x$data$complete)
  expect_identical(x$data$result, x$result)
  expect_identical(x$result$map$source_id, c("robots_1", NA, "robots_1"))
  hops <- x$data$acquisitions$robots_1$hops
  expect_length(hops, 3L)
  expect_identical(hops[[1]]$private$headers$bytes, header)
  expect_identical(hops[[1]]$response$body, binary)
  expect_identical(hops[[2]]$response$body, charToRaw("middle"))
  expect_identical(hops[[3]]$response$body, rules)
  fields <- hops[[1]]$response$headers
  expect_named(fields, c("x-a", "x-a", "set-cookie", "location"))
  expect_identical(charToRaw(fields[[2]]), as.raw(255))
  expect_identical(Encoding(fields[[2]]), "bytes")
  expect_identical(fields[[4]], "https://b.org/path?q=1#frag")
  expect_identical(hops[[1]]$location, fields[[4]])
  expect_identical(hops[[1]]$target, fields[[4]])
  expect_identical(hops[[2]]$input, fields[[4]])
  for (opts in x$log$options) {
    expect_identical(opts$httpheader, "Accept:")
    expect_null(opts$cookiefile)
    expect_identical(opts$httpget, 1L)
  }
  match_rules <- function(body) {
    allowed_by_robots_text(body, "https://a.com/hidden", "bot")$results$allowed
  }
  expect_false(match_rules(x$result$robots$body[[1]]))
  expect_false(match_rules(hops[[3]]$response$body))
  expect_identical(hops[[2]]$prepared_url, "https://b.org/path?q=1")
  expect_identical(hops[[2]]$record$url, hops[[2]]$prepared_url)
  expect_true(hops[[2]]$record$redirect$cross_origin)
  expect_identical(hops[[1]]$record$pin_used, "8.8.8.8")
  expect_length(hops[[1]]$prepare$dns$answers, 1L)
  expect_length(x$log$queries, 3L)
  expect_equal(hops[[2]]$fetch$attempts[[1]]$times[["total"]], 0.2)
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
  expect_false(any(grepl("private-id|private-marker|a.com|q=1", shown)))
  for (obj in list(x$result, x$log, summary(x$collector))) {
    expect_length(grepRaw("private-marker", serialize(obj, NULL)), 0L)
  }
})

test_that("a preparation refusal has no binding or request", {
  x <- paired(list(), answers = c(rep("8.8.8.8", 64), "127.0.0.1"),
              prepares = 1L, fetches = 0L)
  expect_false(x$data$complete)
  expect_true(x$data$finished)
  h <- x$data$acquisitions$robots_1$hops[[1]]
  expect_null(h$prepared_url)
  expect_null(h$fetch)
  expect_identical(h$record$result, "refusal")
  expect_equal(h$prepare$omitted, 1)
  expect_equal(h$prepare$dns$answers[[64]]$index, 65)
  expect_length(x$log$queries, 1L)
})

test_that("a refused, prepared or unprepared redirect stays distinct", {
  for (target in c("http://b.org/", "https://127.0.0.1/", "/robots.txt")) {
    x <- paired(list(move_to(target)), prepares = 2L, fetches = 1L)
    a <- x$data$acquisitions$robots_1
    expect_true(x$data$complete)
    h <- a$hops[[2]]
    expect_null(h$fetch)
    if (target == "/robots.txt") {
      expect_identical(a$evidence$terminal_redirect_reason, "loop")
      expect_identical(h$prepared_url, "https://a.com/robots.txt")
      expect_null(h$record)
    } else {
      expect_null(h$prepared_url)
      expect_identical(h$record$result, "refusal")
      expect_true(is.na(h$record$pin_used))
    }
  }
  x <- paired(list(move_to("http://b.org/"), exchange()),
              safety_level = "crawler", prepares = 2L, fetches = 2L)
  expect_true(x$data$acquisitions$robots_1$hops[[2]]$record$downgrade)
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
    expect_identical(h$private$headers$bytes, item$buffer)
    expect_identical(h$ambiguous_location, !is.null(h$failure) ||
                       identical(h$location, "///bad"))
  }
})

test_that("a Location refused by curl remains a transport failure", {
  buf <- charToRaw("HTTP/1.1 302 Found\r\nLocation: /a\r\n")
  item <- exchange(302L, buffer = buf, error = "curl_error_weird_server_reply")
  item$multiple_location <- TRUE
  x <- paired(list(item), prepares = 1L, fetches = 1L)
  expect_identical(x$result$robots$fetch_outcome, "network_error")
  expect_identical(x$result$robots$terminal_redirect_reason, "none")
  h <- x$data$acquisitions$robots_1$hops[[1]]
  expect_identical(h$private$headers$bytes, buf)
  expect_true(h$ambiguous_location)

  both <- exchange(302L, "Location: /a\r\nLocation: /b\r\n")
  x <- paired(list(both), prepares = 1L, fetches = 1L)
  expect_identical(x$result$robots$fetch_outcome, "redirect_error")
  expect_identical(x$result$robots$terminal_redirect_reason, "no_location")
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
  expect_identical(hops[[1]]$target, "https://a.com/second")
  expect_null(hops[[2]]$prepare_time)
  expect_identical(hops[[2]]$location, "/third")
  expect_identical(hops[[2]]$target, "https://a.com/third")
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
  first <- charToRaw("ab")
  chunks <- list(first, charToRaw("cdefg"))
  for (status in c(200L, 404L, 503L)) {
    item <- exchange(status, "Retry-After: 10\r\n", chunks)
    run <- function(limit) {
      x <- paired(list(item), max_bytes = limit, prepares = 1L, fetches = 1L)
      expect_true(x$data$complete)
      x$data$acquisitions$robots_1
    }
    full <- run(7L)
    expect_identical(full$hops[[1]]$response$body, do.call(c, chunks))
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
      expect_null(h$response)
      expect_equal(row$retained, 2)
      expect_identical(h$private$failure_prefix$bytes, first)
      expect_identical(h$private$failure_prefix$extent, "incomplete")
      expect_false(h$private$failure_prefix$capped)
      expect_identical(cut$evidence$final_http_status, status)
    }
  }
  x <- paired(list(exchange()), prepares = 1L, fetches = 1L)
  expect_identical(x$data$acquisitions$robots_1$hops[[1]]$response$body, raw())
  errors <- c("curl_error_operation_timedout", "curl_error_ssl_connect_error")
  for (err in errors) {
    item <- exchange(chunks = list(first), error = err)
    x <- paired(list(item), prepares = 1L, fetches = 1L)
    a <- x$data$acquisitions$robots_1
    expect_identical(a$hops[[1]]$private$failure_prefix$bytes, first)
    expect_true(a$evidence$transport_error_kind %in% c("timeout", "tls_error"))
  }
})

test_that("pin mismatch withholds every sensitive response component", {
  item <- exchange(fields = "X: private-marker\r\n", pin = "8.8.4.4",
                   chunks = list(charToRaw("private-marker")))
  x <- paired(list(item), prepares = 1L, fetches = 1L)
  h <- x$data$acquisitions$robots_1$hops[[1]]
  expect_identical(h$record$cause, "pin-mismatch")
  expect_null(h$response)
  expect_identical(h$private$headers$state, "withheld")
  expect_identical(h$private$failure_prefix$state, "withheld")
  expect_length(grepRaw("private-marker", serialize(x$data, NULL)), 0L)
})

test_that("two origins share one failed destination, including origin reuse", {
  script <- list(move_to("https://c.net/x"), exchange(),
                 move_to("https://c.net/y"), exchange(),
                 exchange(error = "curl_error_operation_timedout"))
  for (reuse in c(FALSE, TRUE)) {
    url <- c("https://a.com", "https://b.org", if (reuse) "https://c.net")
    x <- paired(script, url, destination_robots = TRUE,
                prepares = 5L, fetches = 5L)
    expect_true(x$data$complete)
    expect_identical(x$data$result, x$result)
    expect_length(x$data$acquisitions, 3L)
    id <- if (reuse) "robots_3" else "destination_1"
    expect_identical(x$data$links[["destination_1"]], id)
    expect_identical(x$result$destination_map$destination_source_id,
                     rep("destination_1", 2L))
    expect_identical(x$data$acquisitions[[id]]$evidence$transport_error_kind,
                     "timeout")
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
    item <- exchange(chunks = list(raw(n)),
                     error = "curl_error_operation_timedout")
    x <- paired(list(item), max_bytes = 1048577L, prepares = 1L, fetches = 1L)
    part <- x$data$acquisitions$robots_1$hops[[1]]$private$failure_prefix
    expect_equal(part$source_bytes, n)
    expect_length(part$bytes, min(n, 1048576L))
    expect_identical(part$capped, delta > 0L)
    expect_identical(part$extent, "incomplete")
    expect_identical(x$data$complete, delta <= 0L)

    base <- "HTTP/1.1 200 OK\r\nX: "
    n <- 65536L + delta
    pad <- strrep("x", n - nchar(base) - 4L)
    buf <- charToRaw(paste0(base, pad, "\r\n\r\n"))
    x <- paired(list(exchange(buffer = buf)), prepares = 1L, fetches = 1L)
    part <- x$data$acquisitions$robots_1$hops[[1]]$private$headers
    expect_equal(part$source_bytes, n)
    expect_identical(part$bytes, buf[seq_len(min(n, 65536L))])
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
  expect_identical(first$data$controls$fetch_ua,
                   first$log$options[[1]]$useragent)
  expect_equal(first$data$policy$max_header_bytes, 65536)
})
