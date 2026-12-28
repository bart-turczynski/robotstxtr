# `destination_robots = TRUE`: when a robots.txt redirects to another site and
# does not end at that site's own robots.txt, the destination's file is read
# too and reported apart. RFC 9309 section 2.3.1.2 applies the file reached by
# redirect to the first authority, so the origin's own result never changes.
# robots_evaluate_url_v1() has no such argument. Requests are counted at the
# ssrfr boundary; one case goes to real servers.

skip_on_cran()

ds_rules <- "User-agent: *\nDisallow: /private/\n"
ds_html <- "<!DOCTYPE html>\n<html><body>Moved</body></html>\n"
ds_page <- fake_page(ds_html)
ds_input <- c("http://example.com/page", "http://example.com/private/x")

# example.com/robots.txt moves to example.net's home page.
ds_routes <- function(destination = fake_page(ds_rules)) {
  list("http://example.com/robots.txt" = fake_moved("http://example.net/"),
       "http://example.net/" = ds_page,
       "http://example.net/robots.txt" = destination)
}
ds_three <- names(ds_routes())

# The call without and with the option, and the URLs the second requested.
ds_run <- function(routes, url = ds_input, call = robots_fetch, ...) {
  local_fake_ssrfr(fake_router(routes)$handler)
  default <- call(url, ...)
  router <- fake_router(routes)
  local_fake_ssrfr(router$handler)
  opted <- call(url, ..., destination_robots = TRUE)
  list(default = default, opted = opted, urls = router$seen$urls)
}
ds_decide <- function(url, ...) allowed_by_robots_url(url, "examplebot", ...)

# --- What the option adds -----------------------------------------------------

test_that("by default the destination is not read", {
  entries <- list(robots_fetch, ds_decide, robots_validate_url)
  parts <- list(c("map", "robots"), c("results", "robots"),
                c("map", "documents", "diagnostics"))
  for (i in seq_along(entries)) {
    router <- fake_router(ds_routes())
    local_fake_ssrfr(router$handler)
    x <- entries[[i]](ds_input)
    expect_named(x, parts[[i]])
    expect_identical(router$seen$urls, ds_three[1:2])
    expect_identical(entries[[i]](ds_input, destination_robots = FALSE), x)
  }
})

test_that("robots_fetch() adds the destination's row and its map", {
  run <- ds_run(ds_routes())
  expect_identical(run$urls, ds_three)
  x <- run$opted
  expect_named(x, c("map", "robots", "destinations", "destination_map"))
  expect_identical(x$map, run$default$map)
  expect_identical(x$robots, run$default$robots)
  expect_named(x$destinations, names(x$robots))
  expect_identical(x$destinations$source_id, "destination_1")
  expect_identical(x$destinations$source_type, "redirect_destination")
  expect_identical(x$destinations$robots_url, "http://example.net/robots.txt")
  expect_identical(x$destinations$body[[1L]], charToRaw(ds_rules))
  expect_identical(x$destination_map, data.frame(
    origin_source_id = "robots_1", destination_source_id = "destination_1",
    stringsAsFactors = FALSE
  ))
})

test_that("allowed_by_robots_url() adds the destination's decisions", {
  run <- ds_run(ds_routes(), call = ds_decide)
  r <- run$opted$results
  expect_identical(r[names(run$default$results)], run$default$results)
  expect_identical(run$opted$robots, run$default$robots)
  # The origin's answer is still the page it reached: no rules, allowed.
  expect_identical(r$allowed, c(TRUE, TRUE))
  added <- r[setdiff(names(r), names(run$default$results))]
  expect_identical(as.list(added), list(
    destination_source_id = rep("destination_1", 2L),
    destination_allowed = c(TRUE, FALSE),
    destination_decision_source = c("default_allow", "rule_disallow"),
    destination_matched_line = c(NA, 2L),
    destination_matched_rule_type = c("none", "disallow"),
    destination_matched_rule_value = c(NA, "/private/")
  ))
  # robots_body() reads it by its id; no id still means the origin's.
  expect_identical(robots_body(run$opted, "destination_1", raw = TRUE),
                   charToRaw(ds_rules))
  expect_identical(robots_body(run$opted, raw = TRUE), charToRaw(ds_html))
})

test_that("robots_validate_url() adds the destination's document", {
  run <- ds_run(ds_routes(fake_page("User-agent: *\nDisalow: /x\n")),
                call = robots_validate_url)
  v <- run$opted
  for (part in names(run$default)) {
    expect_identical(v[[part]], run$default[[part]], info = part)
  }
  expect_named(v$destination_documents, names(v$documents))
  expect_identical(v$destination_documents$source_id, "destination_1")
  expect_named(v$destination_diagnostics, names(v$diagnostics))
  expect_identical(unique(v$destination_diagnostics$source_id),
                   "destination_1")
  # The typo is in the destination's file only.
  typo <- "accepted_directive_typo"
  expect_true(typo %in% v$destination_diagnostics$code)
  expect_false(typo %in% v$diagnostics$code)
  expect_identical(v$destination_map$destination_source_id, "destination_1")
})

# --- When a destination is read -----------------------------------------------

ds_com <- "http://example.com/robots.txt"
ds_net <- "http://example.net/robots.txt"

# Chains from example.com/robots.txt, and the follow-up each one asks for (NA:
# none). The routes are exactly what may be requested.
ds_chains <- list(
  "ends at the other site's robots.txt" = list(NA, list(
    fake_moved(ds_net), fake_page(ds_rules)
  ), c(ds_com, ds_net)),
  "ends there with a query" = list(NA, list(
    fake_moved("http://example.net/robots.txt?x=1"), fake_page(ds_rules)
  ), c(ds_com, "http://example.net/robots.txt?x=1")),
  "stays on the host" = list(NA, list(
    fake_moved("/home"), ds_page
  ), c(ds_com, "http://example.com/home")),
  "stays on the site" = list(NA, list(
    fake_moved("http://www.example.com/"), ds_page
  ), c(ds_com, "http://www.example.com/")),
  "ends in a timeout" = list(NA, list(
    fake_moved("http://example.net/a"), function(req) fake_failure("timeout")
  ), c(ds_com, "http://example.net/a")),
  "ends in a refusal" = list(NA, list(
    fake_moved("http://example.net/a"), function(req) fake_refusal("private")
  ), c(ds_com, "http://example.net/a")),
  "ends in a loop" = list(NA, list(
    fake_moved("http://example.net/a"), fake_moved("http://example.net/a")
  ), c(ds_com, "http://example.net/a")),
  "ends in an error status" = list(ds_net, list(
    fake_moved("http://example.net/"), fake_page(status = 500L),
    fake_page(ds_rules)
  ), c(ds_com, "http://example.net/", ds_net)),
  "ends on a host with a root dot" = list(ds_net, list(
    fake_moved("http://example.net./home"), ds_page, fake_page(ds_rules)
  ), c(ds_com, "http://example.net./home", ds_net)),
  "passes robots.txt with a query" = list(ds_net, list(
    fake_moved("http://example.net/robots.txt?x=1"), fake_moved("/home"),
    ds_page, fake_page(ds_rules)
  ), c(ds_com, "http://example.net/robots.txt?x=1", "http://example.net/home",
       ds_net)),
  "ends on another port" = list("http://example.net:8080/robots.txt", list(
    fake_moved("http://example.net:8080/"), ds_page, fake_page(ds_rules)
  ), c(ds_com, "http://example.net:8080/",
       "http://example.net:8080/robots.txt")),
  "ends at an internationalized name" = list(
    "http://xn--bcher-kva.example/robots.txt", list(
      fake_moved("http://xn--bcher-kva.example/"), ds_page,
      fake_page(ds_rules)
    ), c(ds_com, "http://xn--bcher-kva.example/",
         "http://xn--bcher-kva.example/robots.txt")
  )
)

test_that("only another site reached away from its robots.txt is read", {
  for (name in names(ds_chains)) {
    case <- ds_chains[[name]]
    run <- ds_run(stats::setNames(case[[2L]], case[[3L]]))
    # Every route is requested once, in order, and nothing else is.
    expect_identical(run$urls, case[[3L]], info = name)
    expect_identical(run$opted$robots, run$default$robots, info = name)
    dest <- run$opted$destinations
    want <- if (is.na(case[[1L]])) character() else case[[1L]]
    expect_identical(dest$robots_url, want, info = name)
    expect_identical(nrow(run$opted$destination_map), length(want),
                     info = name)
    expect_named(dest, names(run$opted$robots))
  }
})

test_that("a redirect over max_bytes still names its destination", {
  # It is not followed, but it is the other site's answer.
  routes <- ds_routes()
  routes[["http://example.net/"]] <- function(req) {
    fake_response(302L, headers = list(Location = "/elsewhere"),
                  body = strrep("x", 100L))
  }
  run <- ds_run(routes, max_bytes = 50L)
  expect_identical(run$opted$robots$fetch_outcome, "body_too_large")
  expect_identical(run$urls, ds_three)
  expect_identical(run$opted$destinations$robots_url, ds_net)
})

test_that("a robots.txt the chain only passed through is read again", {
  # It moved on to a page, so its own chain is the answer for that site.
  run <- ds_run(list(
    "http://example.com/robots.txt" = fake_moved(ds_net),
    "http://example.net/robots.txt" = fake_moved("http://example.net/"),
    "http://example.net/" = ds_page
  ))
  expect_identical(run$urls, c(ds_com, ds_net, "http://example.net/", ds_net,
                               "http://example.net/"))
  expect_identical(run$opted$robots$redirect_count, 2L)
  expect_identical(run$opted$destinations$redirect_count, 1L)
})

test_that("the class of a URL vector reaches neither the map nor a read", {
  # A class with no data frame form ended the call before #143.
  registerS3method("as.data.frame", "ds_unframed", function(x, ...) {
    stop("no data frame of this class")
  })
  router <- fake_router(ds_routes())
  local_fake_ssrfr(router$handler)
  url <- structure(ds_input[[1L]], class = "ds_unframed")
  x <- robots_fetch(url, destination_robots = TRUE)
  expect_identical(x$map$url, ds_input[[1L]])
  expect_identical(router$seen$urls, ds_three)
})

test_that("a destination is not followed up in turn", {
  routes <- ds_routes(fake_moved("http://example.org/"))
  routes[["http://example.org/"]] <- ds_page
  # example.org/robots.txt has no route: asking for it is an error.
  run <- ds_run(routes)
  expect_identical(run$urls, c(ds_three, "http://example.org/"))
  expect_identical(run$opted$destinations$effective_url, "http://example.org/")
})

# --- One read per destination -------------------------------------------------

test_that("origins that share a destination share its read", {
  routes <- ds_routes()
  routes[["http://example.org/robots.txt"]] <- fake_moved("http://example.net/")
  run <- ds_run(routes, c("http://example.com/a", "http://example.org/b",
                          "http://example.com/c"))
  expect_identical(sum(run$urls == ds_net), 1L)
  expect_identical(run$opted$destination_map, data.frame(
    origin_source_id = c("robots_1", "robots_2"),
    destination_source_id = rep("destination_1", 2L),
    stringsAsFactors = FALSE
  ))
})

test_that("a destination the call already fetched is reused", {
  both <- c("http://example.com/", "http://example.net/x")
  for (url in list(both, rev(both))) {
    run <- ds_run(ds_routes(), url)
    expect_identical(sum(run$urls == ds_net), 1L)
    x <- run$opted
    expect_identical(x$robots, run$default$robots)
    origin <- x$robots[x$robots$robots_url == ds_net, ]
    same <- setdiff(names(origin), c("source_id", "source_type"))
    expect_identical(as.list(x$destinations[same]), as.list(origin[same]))
    expect_identical(x$destinations$source_id, "destination_1")
    expect_identical(x$destination_map$origin_source_id,
                     x$robots$source_id[x$robots$robots_url == ds_com])
  }
})

# --- The destination's own outcome --------------------------------------------

test_that("a destination with no rules to give is reported as such", {
  cases <- list(
    missing = list(fake_page(status = 404L), TRUE, "missing_allow"),
    ssrf_blocked = list(function(req) fake_refusal("private"), NA,
                        "fetch_unknown"),
    timeout = list(function(req) fake_failure("timeout"), NA, "fetch_unknown")
  )
  for (outcome in names(cases)) {
    case <- cases[[outcome]]
    x <- ds_run(ds_routes(case[[1L]]), call = ds_decide)$opted
    expect_identical(x$destinations$fetch_outcome, outcome)
    expect_identical(x$results$destination_allowed, rep(case[[2L]], 2L),
                     info = outcome)
    expect_identical(x$results$destination_decision_source,
                     rep(case[[3L]], 2L), info = outcome)
    expect_identical(x$results$allowed, c(TRUE, TRUE), info = outcome)
  }
})

test_that("the call's controls apply to the destination's fetch", {
  routes <- list(
    "http://example.com/robots.txt" = fake_moved("https://example.net/"),
    "https://example.net/" = ds_page,
    "https://example.net/robots.txt" = fake_moved(ds_net),
    "http://example.net/robots.txt" = fake_page(ds_rules)
  )
  strict <- ds_run(routes)$opted$destinations
  expect_identical(strict$terminal_redirect_reason, "downgrade")
  crawler <- ds_run(routes, safety_level = "crawler")$opted$destinations
  expect_identical(crawler$fetch_outcome, "fetched")
  cut <- ds_run(ds_routes(), max_bytes = 20L)$opted$destinations
  expect_true(cut$body_truncated)
  expect_identical(cut$body[[1L]], charToRaw(ds_rules)[1:20])
})

test_that("rows with nothing to follow have typed NA columns", {
  x <- ds_run(ds_routes(), call = function(url, ...) {
    allowed_by_robots_url(url, c("examplebot", ""), ...)
  })$opted$results
  expect_identical(x$destination_source_id, c("destination_1", NA))
  expect_identical(x$destination_allowed, c(TRUE, NA))

  local_no_hop()
  none <- ds_decide(character(), destination_robots = TRUE)
  expect_identical(nrow(none$results), 0L)
  expect_type(none$results$destination_allowed, "logical")
  expect_type(none$results$destination_matched_line, "integer")
  expect_identical(nrow(none$destinations), 0L)
  expect_named(none$destination_map,
               c("origin_source_id", "destination_source_id"))
  v <- robots_validate_url(character(), destination_robots = TRUE)
  expect_identical(nrow(v$destination_documents), 0L)
})

test_that("destination_robots is TRUE or FALSE, and is checked first", {
  local_no_hop()
  for (call in list(robots_fetch, ds_decide, robots_validate_url)) {
    for (bad in list(NA, "yes", c(TRUE, FALSE), 1L, NULL)) {
      expect_error(call(ds_input, timeout = -1, destination_robots = bad),
                   class = "robotstxtr_invalid_destination_robots",
                   info = deparse1(bad))
    }
  }
})

# --- Over the wire ------------------------------------------------------------

test_that("real servers: the follow-up is one more plain GET", {
  # Two ports of 127.0.0.1 are one host, so the origin is "localhost", a name
  # of another site that resolves to the same machine.
  other <- local_wire_server(list(
    "/home" = list(body = ds_html), "/robots.txt" = list(body = ds_rules)
  ))
  srv <- local_wire_server(list("/robots.txt" = list(
    status = 302L, headers = list(Location = other$url("/home"),
                                  "Set-Cookie" = "session=1")
  )))
  origin <- sub("127.0.0.1", "user:secret@localhost", srv$url("/private/x"),
                fixed = TRUE)
  x <- allowed_by_robots_url(
    origin, "examplebot", timeout = 5, destination_robots = TRUE,
    fetch_user_agent = "audit-bot/1",
    fetch_allow_ranges = c(wire_ranges, "::1/128")
  )
  expect_identical(x$robots$fetch_outcome, "fetched")
  expect_true(x$results$allowed)
  expect_false(x$results$destination_allowed)
  sent <- other$requests()
  expect_identical(vapply(sent, function(r) r$path, ""),
                   c("/home", "/robots.txt"))
  for (request in c(srv$requests(), sent)) {
    expect_identical(request$method, "get")
    expect_identical(request$headers[["user-agent"]], "audit-bot/1")
    expect_false(any(c("authorization", "cookie", "referer") %in%
                       names(request$headers)), info = request$path)
  }
})
