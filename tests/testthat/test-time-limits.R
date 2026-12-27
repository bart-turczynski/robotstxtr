# The caller's time limit (setTimeLimit(), R.utils::withTimeout()) ends a call
# with R's own error in every step that robotstxtr takes itself (#122); a
# package it calls can still swallow it. Each test lets it run out in the very
# step that a handler watches for every error.

tl_text <- gettext("reached elapsed time limit", domain = "R")
tl_out <- function(...) stop(tl_text, call. = FALSE)

expect_time_limit <- function(expr) {
  cnd <- tryCatch(expr, error = identity)
  expect_s3_class(cnd, c("simpleError", "error", "condition"), exact = TRUE)
  expect_identical(conditionMessage(cnd), tl_text)
}

test_that("a time limit of R's own passes through, and no other error does", {
  on.exit(setTimeLimit())
  slow <- function() {
    setTimeLimit(elapsed = 0.05, transient = TRUE)
    repeat Sys.sleep(0.01)
  }
  expect_time_limit(catch_error(slow(), function(e) NULL))
  setTimeLimit()
  expect_identical(catch_error(stop("a"), conditionMessage), "a")
  theirs <- errorCondition(tl_text, class = "db_error")
  expect_identical(catch_error(stop(theirs), identity), theirs)
  expect_identical(catch_error(1L, identity), 1L)
})

test_that("a time limit passes through where a URL is read", {
  local_mocked_bindings(
    safe_parse_url = tl_out, safe_parse_urls = tl_out, get_domain = tl_out,
    resolve_url = tl_out, .package = "rurl"
  )
  expect_time_limit(robots_origin("https://b\u00fccher.example/"))
  expect_time_limit(robots_host_fold("https://b\u00fccher.example/", "b"))
  expect_time_limit(redirect_url_parts("https://example.com/a"))
  expect_time_limit(redirect_site_key("example.com"))
  expect_time_limit(redirect_site_keys(c("example.com", "example.org")))
  expect_time_limit(acquire_location_target("/b", "https://example.com/"))
  sitemap <- "https://example.com/s.xml"
  expect_time_limit(sitemap_value_diagnostic(sitemap))
  expect_time_limit(sitemap_value_diagnostics(sitemap))
  expect_time_limit(
    robots_validate_text(paste0("User-agent: *\nDisallow: /a\nSitemap: ",
                                sitemap, "\n"))
  )
  expect_time_limit(rurl_each_v1("https://example.com/", tl_out))
})

test_that("a time limit passes through where a host is folded", {
  local_mocked_bindings(host_normalize = tl_out, .package = "punycoder")
  url <- "https://b\u00fccher.example/"
  expect_time_limit(robots_host_fold(url, "b\u00fccher.example"))
})

test_that("a time limit passes through the checks of the arguments", {
  expect_time_limit(fetch_endpoint_check(tl_out()))
  local_mocked_bindings(crawler_token_list = tl_out)
  expect_time_limit(validate_extra_crawlers(data.frame(token = "a")))
})

test_that("a time limit passes through where a call is recorded", {
  capture <- new.env()
  expect_time_limit(capture_write(capture, tl_out()))
  expect_null(capture$loss)
  for (signal in list(stop, warning, message)) {
    capture$loss <- NULL
    expect_null(capture_write(capture, signal("a")))
    expect_true(capture$loss)
  }
})

test_that("a time limit passes through where a file is read", {
  path <- tempfile()
  on.exit(unlink(path), add = TRUE)
  writeLines("User-agent: *", path)
  read <- cd_read_file
  environment(read) <- list2env(list(readBin = tl_out),
                                parent = environment(read))
  expect_time_limit(read(path))
  expect_identical(cd_read_file(path), readBin(path, "raw", 100))
  expect_null(cd_read_file(file.path(tempdir(), "none")))
  expect_null(cd_read_file(tempdir()))
})

test_that("a time limit passes through the checks of a corpus", {
  dir <- tempfile()
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  writeLines("[]", file.path(dir, "cases.json"))
  expect_time_limit(corpus_canonical_errors(list(), dir, tl_out))
  local_mocked_bindings(bing_corpus_sha256_string = tl_out)
  expect_time_limit(bing_corpus_target_errors("a", list(request_target = "/")))
  skip_if_not_installed("jsonlite")
  local_mocked_bindings(fromJSON = tl_out, .package = "jsonlite")
  expect_time_limit(corpus_read_records(dir))
})

# The handlers above are all there are: a new one that catches every error
# itself would swallow the limit again.
tl_by_class <- c("tryCatch", "withCallingHandlers", "try_fetch")
tl_every <- c("try", "catch_cnd", "requireNamespace", "possibly", "safely")

# Whether `x`, code or a piece of it, catches every error: it names one of
# `tl_every`, or calls one of `tl_by_class` for every error, or hands one on.
catches_all <- function(x) {
  if (is.symbol(x) || is.character(x)) {
    return(any(as.character(x) %in% c(tl_every, tl_by_class)))
  }
  if (!is.call(x) && !is.pairlist(x)) {
    return(FALSE)
  }
  parts <- as.list(x)
  head <- if (is.call(x)) x[[1L]]
  mine <- as.character(if (is.call(head)) head[[length(head)]] else head)
  if (length(mine) == 1L && mine %in% tl_by_class) {
    if (any(c("error", "simpleError", "condition") %in% names(x))) {
      return(TRUE)
    }
    parts <- parts[-1L]
  }
  any(vapply(parts, catches_all, NA))
}

# The functions `x` is or holds, at any depth.
functions_in <- function(x) {
  if (is.function(x)) {
    list(x)
  } else if (is.list(x)) {
    unlist(lapply(x, functions_in), recursive = FALSE)
  }
}

test_that("no other function catches every error", {
  for (caught in expression(
    tryCatch(f(), simpleError = identity),
    catch_cnd(f(), "error"),
    function(x = try(f())) x,
    (function() tryCatch(f(), error = identity))(),
    do.call(tryCatch, list(f(), error = identity)),
    do.call("try", list(f())),
    possibly(f)(),
    base::tryCatch(f(), error = identity)
  )) {
    expect_true(catches_all(caught), info = deparse(caught)[1L])
  }
  expect_false(catches_all(quote(tryCatch(f(), ssrfr_error = identity))))
  expect_false(catches_all(quote(withCallingHandlers(f(), warning = g))))
  held <- as.list(environment(robots_fetch), all.names = TRUE)
  functions <- functions_in(held)
  expect_gt(length(functions), sum(vapply(held, is.function, NA)))
  # The defaults of the arguments too.
  code <- lapply(functions, function(f) as.call(c(quote(f), as.list(f))))
  expect_setequal(
    names(which(vapply(code, catches_all, NA))),
    # The last six ask whether jsonlite is there, and end with an error of
    # their own where it is not. Only the package's own checks call them.
    c("catch_error",
      paste0(c("bing", "yandex"), "_corpus_serialize"),
      paste0("read_", c("bing", "yandex"), "_corpus"),
      paste0("verify_", c("bing", "yandex"), "_corpus"))
  )
})

test_that("a time limit ends a long match (#137)", {
  skip_on_cran()
  on.exit(setTimeLimit())
  # Stars against a path of one letter cost the most that a rule of this
  # length can. Without a check the C++ code comes back after its last URL.
  body <- paste0("User-agent: *\n", strrep("Disallow: /*a*a*a*a*b\n", 100L))
  url <- paste0("https://site.test/", strrep("a", 1000L), seq_len(2000L))
  bodies <- rep(list(charToRaw(body)), length(url))
  agent <- rep("ExampleBot", length(url))
  calls <- list(
    legacy = function() robotstxtr_allowed_text_(body, url, "ExampleBot"),
    line = function() robotstxtr_matching_line_text_(body, url, "ExampleBot"),
    google = function() match_google_batch_v1(bodies, url, agent),
    # Fast enough to need four times the work to be stopped in the middle.
    yandex = function() {
      match_yandex_v1(rep(bodies, 4L), rep(url, 4L), rep(agent, 4L))
    }
  )
  for (name in names(calls)) {
    whole <- system.time(calls[[name]]())[["elapsed"]]
    stopped <- system.time({
      setTimeLimit(elapsed = whole / 10, transient = TRUE)
      cnd <- tryCatch(calls[[name]](), error = identity)
      setTimeLimit()
    })[["elapsed"]]
    expect_true(is_time_limit(cnd), label = name)
    # R sees a time limit up to a few hundredths of a second late, however much
    # work is left; a whole run can be as short (#158).
    expect_lt(stopped, whole / 4 + 0.1, label = paste(name, "stopped after"))
  }
})
