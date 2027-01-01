# One row per URL, whatever the names, dimensions or encoding mark of the
# vector (#143): one odd element may not end the call for the others.

skip_on_cran()

url_calls <- function() {
  body <- "User-agent: *\nDisallow: /s\n"
  engine <- function(backend, mode = "rfc3986") {
    function(url, agent) {
      robots_evaluate_text_v1(body, url, agent, "google", backend,
                              url_normalization = mode)$results
    }
  }
  list(
    allowed_by_robots_text = function(url, agent) {
      allowed_by_robots_text(body, url, agent)$results
    },
    allowed_by_robots_url = function(url, agent) {
      allowed_by_robots_url(url, agent, destination_robots = TRUE)$results
    },
    robots_fetch = function(url, agent) robots_fetch(url)$map,
    robots_validate_url = function(url, agent) robots_validate_url(url)$map,
    robots_evaluate_url_v1 = function(url, agent) {
      robots_evaluate_url_v1(url, agent, "google", "google")$results
    },
    robots_evaluate_url_whatwg = function(url, agent) {
      robots_evaluate_url_v1(url, agent, "google", "google",
                             url_normalization = "whatwg")$results
    },
    google = engine("google"), google_none = engine("google", "none"),
    google_whatwg = engine("google", "whatwg"), bing = engine("bing"),
    yandex = engine("yandex"), rfc9309 = engine("rfc9309"),
    chatgpt = function(url, agent) {
      robots_evaluate_text_v1(body, url, agent, reader = "chatgpt")$results
    }
  )
}

local_site <- function(env = parent.frame()) {
  local_fake_ssrfr(fake_page("User-agent: *\nDisallow: /s\n"), env = env)
}

test_that("a URL vector's names and dimensions change nothing", {
  local_site()
  urls <- c(home = "https://a.test/s", blog = "https://a.test/x")
  missing <- urls[c("home", "missing")]
  column <- matrix(urls, ncol = 1L, dimnames = list(NULL, "address"))
  agent <- c(own = "FooBot")[c("own", "none")]
  agent[[2L]] <- "BarBot"
  for (name in names(url_calls())) {
    call <- url_calls()[[name]]
    expect_identical(call(missing, "FooBot"), call(unname(missing), "FooBot"),
                     label = name)
    expect_identical(call(column, "FooBot"), call(unname(urls), "FooBot"),
                     label = name)
    expect_identical(call(urls, agent), call(unname(urls), unname(agent)),
                     label = name)
    rows <- call(missing, "FooBot")
    expect_identical(rows$url, unname(missing), label = name)
    expect_identical(attr(rows, "row.names"), 1:2, label = name)
  }
})

test_that("a URL marked \"bytes\" is read as its bytes", {
  local_site()
  plain <- c("https://a.test/s", "https://a.test/s\u00e9", "https://a.test/x")
  bytes <- plain
  # R keeps the mark on a string with a byte outside ASCII only.
  Encoding(bytes) <- "bytes"
  expect_identical(Encoding(bytes), c("unknown", "bytes", "unknown"))
  for (name in names(url_calls())) {
    call <- url_calls()[[name]]
    expected <- call(plain, "FooBot")
    rows <- call(bytes, "FooBot")
    # The column holds what the caller gave.
    expect_identical(Encoding(rows$url), Encoding(bytes), label = name)
    rows$url <- expected$url
    expect_identical(rows, expected, label = name)
  }
  expect_identical(robots_origin_key(bytes), robots_origin_key(plain))
})

test_that("a user agent marked \"bytes\" ends no call", {
  local_site()
  plain <- c("FooBot", "Foo\u00e9")
  marked <- plain
  Encoding(marked) <- "bytes"
  urls <- c("https://a.test/s", "https://a.test/s")
  for (name in names(url_calls())) {
    call <- url_calls()[[name]]
    rows <- call(urls, marked)
    expected <- call(urls, plain)
    decision <- intersect(
      c("allowed", "url_decision", "reason", "fetch_outcome"), names(rows)
    )
    expect_identical(rows[decision], expected[decision], label = name)
  }
})

test_that("the comparisons take names and \"bytes\" too", {
  local_site()
  url <- c(a = "https://a.test/s\u00e9", b = "https://b.test/x")
  marked <- url
  Encoding(marked) <- "bytes"
  odd <- url[c("a", "b")]
  names(odd)[[2L]] <- NA
  body <- "User-agent: *\nDisallow: /s\n"
  by_url <- function(url) {
    robots_compare_documents(
      data.frame(document_id = c("a", "b"), text = c(body, ""), order = 1:2),
      "FooBot", readers = "google", urls = url
    )$decision_changes
  }
  expect_gt(nrow(by_url(url)), 0L)
  expect_identical(by_url(odd), by_url(unname(url)))
  expect_identical(by_url(marked), by_url(unname(url)))
  expect_identical(by_url(matrix(url, ncol = 1L)), by_url(unname(url)))
  variants <- function(url) {
    x <- data.frame(id = 1:2)
    x$url <- url
    x$label <- c("a", "b")
    x$fetch_user_agent <- c("a", "b")
    robots_compare_fetches(x[-1L], max_requests = 40)$observations
  }
  expect_identical(nrow(variants(odd)), 2L)
  expect_identical(nrow(variants(marked)), 2L)
})

test_that("the names of every other text input change nothing", {
  local_site()
  body <- "User-agent: *\nDisallow: /s\n"
  url <- "https://a.test/s"
  by_source <- list(
    allowed = function(id) {
      unclass(allowed_by_robots_text(body, url, "FooBot", source_id = id))
    },
    evaluate = function(id) {
      unclass(robots_evaluate_text_v1(body, url, "FooBot", "google", "google",
                                      source_id = id))
    },
    inspect = function(id) robots_inspect_user_agents(body, source_id = id),
    validate = function(id) unclass(robots_validate_text(body, source_id = id)),
    full = function(id) unclass(robots_validate_full(body, source_id = id))
  )
  settings <- function(agent) {
    checked_fetch_settings(10, 1000L, agent, "strict", character(), 5L, NULL,
                           limits_last = FALSE)
  }
  for (name in c("own", "", NA)) {
    for (call in names(by_source)) {
      expect_identical(
        by_source[[call]](stats::setNames("file-1", name)),
        by_source[[call]]("file-1"), label = paste(call, name)
      )
    }
    expect_identical(
      robots_inspect_user_agents(body, stats::setNames("bing", name)),
      robots_inspect_user_agents(body, "bing")
    )
    extra <- stats::setNames("MyOwnBot", name)
    expect_identical(
      robots_inspect_user_agents(body, extra_crawlers = extra),
      robots_inspect_user_agents(body, extra_crawlers = "MyOwnBot")
    )
    expect_identical(
      robots_validate_text(body, extra_crawlers = extra),
      robots_validate_text(body, extra_crawlers = "MyOwnBot")
    )
    expect_identical(settings(stats::setNames("agent/1", name)),
                     settings("agent/1"))
    named <- robots_evaluate_url_v1(
      url, "FooBot", "google", "google",
      fetch_user_agent = stats::setNames("agent/1", name)
    )
    expect_identical(named$results$http_user_agent, "agent/1")
    expect_identical(named$evidence$http_user_agent, "agent/1")
    expect_identical(attr(named$evidence, "row.names"), 1L)
  }
})
