# Redirects of a robots.txt fetch: which are followed, how a chain ends, and
# what the validator says about where it ended. RFC 9309 section 2.3.1.2 asks
# for at least five consecutive redirects, across authorities. Scripted at the
# ssrfr boundary; the https to http cases are in test-crawler-downgrade.R and
# refused targets in test-ssrf-guard.R.

skip_on_cran()

rd_evidence <- function(routes, url = "http://a/x", ...) {
  router <- fake_router(routes)
  local_fake_ssrfr(router$handler)
  e <- robots_evaluate_url_v1(url, "Googlebot", "google", "google",
                              ...)$evidence
  list(e = e, urls = router$seen$urls)
}

# http://a/robots.txt -> http://a/1 -> ... with `n` redirects, then a 200.
rd_chain <- function(n) {
  from <- c("http://a/robots.txt", sprintf("http://a/%d", seq_len(n)))
  routes <- lapply(sprintf("/%d", seq_len(n)), fake_moved)
  stats::setNames(c(routes, list(fake_page())), from)
}

# --- Following ----------------------------------------------------------------

test_that("the five redirect statuses are followed, other 3xx are not", {
  # RFC 9110 section 15.4: 300 offers a choice, 304 answers a condition the
  # fetch never sets, 305 and 306 are obsolete.
  for (status in c(301L, 302L, 303L, 307L, 308L)) {
    run <- rd_evidence(list(
      "http://a/robots.txt" = fake_moved("http://b/rules", status),
      "http://b/rules" = fake_page()
    ))
    expect_identical(run$e$evidence_status, "usable_body", info = status)
    expect_identical(run$e$effective_url, "http://b/rules", info = status)
    expect_identical(run$e$requested_url, "http://a/robots.txt", info = status)
    expect_identical(run$e$redirect_count, 1L, info = status)
    expect_identical(run$e$redirect_hops[[1L]], list(list(
      from_url = "http://a/robots.txt", status = status,
      location_target = "http://b/rules"
    )), info = status)
  }
  for (status in c(300L, 304L, 305L, 306L)) {
    run <- rd_evidence(list(
      "http://a/robots.txt" = fake_moved("http://b/rules", status)
    ))
    expect_identical(run$urls, "http://a/robots.txt", info = status)
    expect_identical(run$e$terminal_redirect_reason, "no_location",
                     info = status)
    expect_identical(run$e$legacy_fetch_outcome, "redirect_error",
                     info = status)
    expect_identical(run$e$final_http_status, status, info = status)
  }
})

test_that("a Location is resolved against the URL that sent it", {
  # RFC 3986 section 5.2, from http://a/robots.txt by way of http://b/d/e.
  want <- c("f" = "http://b/d/f", "/f" = "http://b/f", "../f" = "http://b/f",
            "?q" = "http://b/d/e?q", "//c/f" = "http://c/f")
  for (location in names(want)) {
    routes <- list("http://a/robots.txt" = fake_moved("http://b/d/e"),
                   "http://b/d/e" = fake_moved(location))
    routes[[want[[location]]]] <- fake_page()
    run <- rd_evidence(routes)
    expect_identical(run$e$effective_url, want[[location]], info = location)
    expect_identical(run$e$redirect_count, 2L, info = location)
  }
})

test_that("five redirects are followed and the sixth is not", {
  run <- rd_evidence(rd_chain(5L))
  expect_identical(run$e$evidence_status, "usable_body")
  expect_identical(run$e$redirect_count, 5L)
  expect_length(run$urls, 6L)

  run <- rd_evidence(rd_chain(6L))
  expect_identical(run$e$evidence_status, "redirect_over_budget")
  expect_identical(run$e$terminal_redirect_reason, "over_budget")
  expect_identical(run$e$redirect_count, 5L)
  expect_length(run$e$redirect_hops[[1L]], 6L)
  expect_identical(run$e$location_header, "/6")
  expect_identical(run$e$final_http_status, 301L)
  # http://a/6 is never requested.
  expect_identical(run$urls[[6L]], "http://a/5")
  expect_length(run$urls, 6L)
})

test_that("ssrfr's own redirect limit would read as over budget too", {
  # Its limit is one past the package's, so a real chain never reaches it.
  run <- rd_evidence(list(
    "http://a/robots.txt" = function(req) fake_refusal("redirect-limit")
  ))
  expect_identical(run$e$terminal_redirect_reason, "over_budget")
  expect_identical(run$e$evidence_status, "redirect_over_budget")
})

# --- Chains with no final response --------------------------------------------

test_that("a target that fails counts as a redirect followed", {
  run <- rd_evidence(list(
    "http://a/robots.txt" = fake_moved("http://b/"),
    "http://b/" = function(req) fake_failure("timeout")
  ))
  expect_identical(run$e$evidence_status, "transport_fail")
  expect_identical(run$e$redirect_count, 1L)
  expect_identical(run$e$final_http_status, NA_integer_)
})

test_that("a redirect with no Location is a protocol error", {
  # An empty one would resolve to the URL itself, and is no loop.
  for (moved in list(function(req) fake_response(301L), fake_moved(""))) {
    run <- rd_evidence(list("http://a/robots.txt" = moved))
    expect_identical(run$e$terminal_redirect_reason, "no_location")
    expect_identical(run$e$evidence_status, "http_protocol_error")
    expect_identical(run$e$legacy_fetch_outcome, "redirect_error")
    expect_identical(run$e$location_header, NA_character_)
  }
})

test_that("a chain that returns to a URL it left is a loop", {
  loops <- list(
    self = list("http://a/robots.txt" = fake_moved("http://a/robots.txt")),
    # A fragment is not part of what is requested (RFC 9110 section 7.1).
    fragment = list("http://a/robots.txt" = fake_moved("/robots.txt#top")),
    pair = list("http://a/robots.txt" = fake_moved("/b"),
                "http://a/b" = fake_moved("/robots.txt"))
  )
  locations <- c(self = "http://a/robots.txt", fragment = "/robots.txt#top",
                 pair = "/robots.txt")
  for (name in names(loops)) {
    run <- rd_evidence(loops[[name]])
    expect_identical(run$e$terminal_redirect_reason, "loop", info = name)
    expect_identical(run$e$location_header, locations[[name]], info = name)
    expect_identical(run$e$evidence_status, "http_protocol_error", info = name)
    expect_identical(run$e$final_http_status, 301L, info = name)
    # Each URL of the loop is requested once.
    expect_identical(run$urls, names(loops[[name]]), info = name)
  }
})

test_that("strict reads an http, https, http cycle as a downgrade", {
  # Both are true of it; the refusal is the one that protects the caller.
  run <- rd_evidence(list("http://a/robots.txt" = fake_moved("https://a/r"),
                          "https://a/r" = fake_moved("http://a/robots.txt")))
  expect_identical(run$e$terminal_redirect_reason, "downgrade")
  expect_identical(run$e$safety_block_reason, "https_downgrade")
  expect_identical(run$e$location_header, "http://a/robots.txt")
})

test_that("a redirect to another scheme is refused", {
  for (target in c("ftp://a/robots.txt", "file:///etc/passwd",
                   "gopher://a/")) {
    run <- rd_evidence(list("http://a/robots.txt" = fake_moved(target)))
    expect_identical(run$e$terminal_redirect_reason, "non_http_target",
                     info = target)
    expect_identical(run$e$safety_block_reason, "scheme", info = target)
    expect_identical(run$e$location_header, target, info = target)
    expect_identical(run$e$legacy_fetch_outcome, "redirect_error",
                     info = target)
    expect_identical(run$urls, "http://a/robots.txt", info = target)
  }
})

# --- A Location with an empty authority ---------------------------------------

# RFC 9110 section 4.2.1: an http or https URI with an empty host is invalid.
# The WHATWG URL Standard skips the extra slashes of a special URL and reads
# the host from the path, so `https:///b/robots.txt` names b.
rd_empty <- function(location, url = "https://a/x", ...) {
  rd_evidence(list(
    "https://a/robots.txt" = fake_moved(location),
    "https://b/robots.txt" = fake_page(),
    "http://b/robots.txt" = fake_page()
  ), url = url, ...)
}

# Each is read as written: `\` counts as `/`, tab, LF and CR are removed and
# leading C0 controls and spaces are stripped (WHATWG URL Standard, URL
# parsing), and the scheme is matched in any case. `http:///` is stopped
# before the https to http refusal could read it, and bytes that are not
# UTF-8 are no error.
rd_empty_paths <- c(
  "https:///b/robots.txt", "http:///b/robots.txt", "HTTPS:///b/robots.txt",
  "https:////b/robots.txt", "https:\\\\\\b\\robots.txt",
  "https:/\\/b/robots.txt", "https://\t/b/robots.txt",
  "https:/\n//b/robots.txt", " https:///b/robots.txt",
  "\001https:///b/robots.txt", "\037https:///b/robots.txt",
  "\thttps:///b/robots.txt", "\001 \037///b/robots.txt",
  "///b/robots.txt", "\\\\\\b/robots.txt", "/\\/b/robots.txt",
  "https:///\xff/robots.txt"
)

test_that("an empty authority with a path stops the chain at the 3xx", {
  for (location in rd_empty_paths) {
    info <- encodeString(location)
    run <- rd_empty(location)
    # b is never requested, and no name is resolved for it.
    expect_identical(run$urls, "https://a/robots.txt", info = info)
    expect_identical(run$e$terminal_redirect_reason, "empty_authority",
                     info = info)
    expect_identical(run$e$evidence_status, "http_protocol_error",
                     info = info)
    expect_identical(run$e$legacy_fetch_outcome, "redirect_error",
                     info = info)
    expect_identical(run$e$safety_block_reason, NA_character_, info = info)
    expect_identical(run$e$final_http_status, 301L, info = info)
    # ssrfr marks a value that is not UTF-8 as bytes.
    if (!validUTF8(location)) {
      Encoding(location) <- "bytes"
    }
    expect_identical(run$e$location_header, location, info = info)
    expect_identical(run$e$redirect_count, 0L, info = info)
    expect_identical(run$e$effective_url, NA_character_, info = info)
    # The hop names the Location as written, not the host WHATWG reads.
    expect_identical(run$e$redirect_hops[[1L]], list(list(
      from_url = "https://a/robots.txt", status = 301L,
      location_target = location
    )), info = info)
  }
})

test_that("a later hop with an empty authority stops there too", {
  run <- rd_evidence(list(
    "http://a/robots.txt" = fake_moved("http://c/r"),
    "http://c/r" = fake_moved("///b/robots.txt", 308L)
  ))
  expect_identical(run$urls, c("http://a/robots.txt", "http://c/r"))
  expect_identical(run$e$terminal_redirect_reason, "empty_authority")
  expect_identical(run$e$redirect_count, 1L)
  expect_identical(run$e$final_http_status, 308L)
  expect_identical(run$e$redirect_hops[[1L]][[2L]]$location_target,
                   "///b/robots.txt")
})

test_that("only Google reads an empty-authority redirect, as allow_all", {
  # Googlebot did not follow one and crawled the host as if it had no
  # robots.txt (a probe of 2026-12-11); Bing did not follow one either, but
  # whether it then crawls was not yet seen, and Yandex never read the file.
  want <- c(google = "evaluated", yandex = "documentation_gap",
            rfc9309 = "documentation_gap", bing = "documentation_gap",
            assumed_rfc9309 = "documentation_gap")
  local_fake_ssrfr(fake_router(list(
    "https://a/robots.txt" = fake_moved("https:///b/robots.txt")
  ))$handler)
  r <- robots_evaluate_url_v1(rep("https://a/x", 5L), "Googlebot",
                              names(want), "google")$results
  expect_identical(r$evidence_status, rep("http_protocol_error", 5L))
  expect_identical(stats::setNames(r$policy_status, r$robots_policy_ruleset),
                   want)
  google <- r[r$robots_policy_ruleset == "google", , drop = FALSE]
  expect_identical(google$policy_action, "allow_all")
  expect_identical(google$policy_reason, "redirect_empty_authority_allow_all")
  expect_identical(google$policy_provenance, "observed")
  expect_identical(
    google$policy_source,
    "design/sitemap-url-crawler-readings.md#empty-authority-redirect"
  )
  expect_identical(google$url_decision, "allow")
  expect_true(all(is.na(r$policy_action[r$robots_policy_ruleset != "google"])))
})

test_that("a sixth redirect with an empty authority stays over budget", {
  routes <- rd_chain(6L)
  routes[["http://a/5"]] <- fake_moved("///b/robots.txt")
  run <- rd_evidence(routes)
  expect_identical(run$e$terminal_redirect_reason, "over_budget")
  expect_identical(run$e$location_header, "///b/robots.txt")
  expect_identical(run$e$redirect_hops[[1L]][[6L]]$location_target,
                   "///b/robots.txt")
  expect_length(run$urls, 6L)
})

test_that("another scheme with an empty authority stays a non-http target", {
  for (target in c("ftp:///b/robots.txt", "file:///etc/passwd")) {
    run <- rd_empty(target)
    expect_identical(run$e$terminal_redirect_reason, "non_http_target",
                     info = target)
    expect_identical(run$e$safety_block_reason, "scheme", info = target)
  }
})

test_that("a scheme-relative Location with a host is still followed", {
  run <- rd_empty("//b/robots.txt")
  expect_identical(run$e$terminal_redirect_reason, "none")
  expect_identical(run$e$effective_url, "https://b/robots.txt")
})

test_that("a leading byte past the space is not stripped", {
  # WHATWG strips C0 controls and space (0x00 to 0x20) only, so a leading
  # `!` makes a relative path on the origin's host, which is followed.
  run <- rd_evidence(list(
    "https://a/robots.txt" = fake_moved("!https:///b/robots.txt"),
    "https://a/!https:///b/robots.txt" = fake_page()
  ), url = "https://a/x")
  expect_identical(run$e$terminal_redirect_reason, "none")
  expect_identical(run$e$effective_url, "https://a/!https:///b/robots.txt")
})

test_that("an empty authority with no path is ssrfr's parse refusal", {
  # Nothing but `?`, `#` or more slashes after the slashes: no host at all,
  # and no crawler was probed with one, so the reading is ssrfr's.
  for (origin in c("https://a/", "http://a/")) {
    robots <- paste0(origin, "robots.txt")
    for (location in c("https://", "//", "https:///", "///", "https:////",
                       "https:///?q", "https:///#f")) {
      info <- paste(origin, location)
      routes <- stats::setNames(list(fake_moved(location)), robots)
      run <- rd_evidence(routes, url = paste0(origin, "x"))
      expect_identical(run$urls, robots, info = info)
      expect_identical(run$e$terminal_redirect_reason, "none", info = info)
      expect_identical(run$e$evidence_status, "safety_refused", info = info)
      expect_identical(run$e$safety_block_reason, "parse", info = info)
      expect_identical(run$e$legacy_fetch_outcome, "ssrf_blocked",
                       info = info)
      expect_identical(run$e$redirect_count, 1L, info = info)
      expect_identical(run$e$location_header, NA_character_, info = info)
      expect_identical(run$e$final_http_status, NA_integer_, info = info)
      expect_identical(run$e$redirect_hops[[1L]], list(list(
        from_url = robots, status = 301L, location_target = location
      )), info = info)
    }
  }
})

test_that("the stop comes before ssrfr's checks of the target", {
  # What follows the slashes is not read as a host: a metadata address, a
  # loopback literal or a host ssrfr cannot parse stops the chain at the 3xx
  # as an empty authority, with no safety reason, and nothing is requested.
  for (level in c("strict", "crawler")) {
    for (location in c("https:///169.254.169.254/x", "https:///127.0.0.1/x",
                       "https:///%2F/x", "https:///:80/x")) {
      info <- paste(level, location)
      run <- rd_empty(location, safety_level = level)
      expect_identical(run$urls, "https://a/robots.txt", info = info)
      expect_identical(run$e$terminal_redirect_reason, "empty_authority",
                       info = info)
      expect_identical(run$e$evidence_status, "http_protocol_error",
                       info = info)
      expect_identical(run$e$safety_block_reason, NA_character_, info = info)
      expect_identical(run$e$location_header, location, info = info)
    }
  }
})

test_that("the validator names an empty authority, with each engine", {
  for (location in c("https:///b/robots.txt", "///b/robots.txt")) {
    local_fake_ssrfr(fake_router(list(
      "https://a/robots.txt" = fake_moved(location)
    ))$handler)
    v <- robots_validate_url("https://a/x")
    d <- v$diagnostics
    expect_identical(d$code, "acquisition_redirect_empty_authority",
                     info = location)
    expect_identical(d$severity, "error", info = location)
    expect_identical(v$documents$validation_status, "not_validated",
                     info = location)
    expect_false("redirect_cross_site" %in% d$code)
    expect_match(d$message, "HTTP 301 redirect to a Location with an empty",
                 fixed = TRUE, info = location)
    expect_match(d$message, paste(
      "robotstxtr does not follow it; Google: observed not to follow it and",
      "to crawl as if there were no",
      "robots.txt, which places no restrictions on crawling; Yandex: not",
      "documented; Bing: not documented."
    ), fixed = TRUE, info = location)
  }

  for (location in c("https://", "//")) {
    local_fake_ssrfr(fake_router(list(
      "https://a/robots.txt" = fake_moved(location)
    ))$handler)
    v <- robots_validate_url("https://a/x")
    expect_identical(v$diagnostics$code, "acquisition_safety_refused",
                     info = location)
    expect_identical(v$documents$validation_status, "not_validated",
                     info = location)
  }
})

test_that("each ending has its own validator code, as an error", {
  endings <- list(
    acquisition_redirect_over_budget = rd_chain(6L),
    acquisition_redirect_no_location =
      list("http://a/robots.txt" = function(req) fake_response(301L)),
    acquisition_redirect_loop =
      list("http://a/robots.txt" = fake_moved("/robots.txt")),
    acquisition_redirect_empty_authority =
      list("http://a/robots.txt" = fake_moved("http:///b/robots.txt")),
    acquisition_redirect_non_http =
      list("http://a/robots.txt" = fake_moved("ftp://a/robots.txt")),
    acquisition_transport_failed =
      list("http://a/robots.txt" = fake_moved("http://b/"),
           "http://b/" = function(req) fake_failure("timeout")),
    acquisition_safety_refused =
      list("http://a/robots.txt" = fake_moved("http://10.0.0.1/"))
  )
  for (code in names(endings)) {
    local_fake_ssrfr(fake_router(endings[[code]])$handler)
    # Two URLs on one origin: one document, one row.
    v <- robots_validate_url(c("http://a/x", "http://a/y"))
    expect_identical(v$diagnostics$code, code)
    expect_identical(v$diagnostics$severity, "error", info = code)
    expect_identical(v$documents$validation_status, "not_validated",
                     info = code)
    expect_identical(v$map$validation_status, rep("not_validated", 2L),
                     info = code)
  }
})

# --- Where a followed chain ended ---------------------------------------------

rd_html <- "<!DOCTYPE html>\n<html><body>Welcome</body></html>\n"

# The redirect rows of `from`/robots.txt moving to `to`.
rd_landing <- function(from, to, body = "user-agent: *\nallow: /\n") {
  origin <- paste0(from, "/robots.txt") # nolint: paste_linter.
  routes <- stats::setNames(list(fake_moved(to), fake_page(body)),
                            c(origin, to))
  local_fake_ssrfr(fake_router(routes)$handler)
  d <- robots_validate_url(origin)$diagnostics
  d[startsWith(d$code, "redirect_"), , drop = FALSE]
}

# The site is the registrable domain under the Public Suffix List: co.uk is a
# suffix, so two names sharing only that are two sites. An IP address, or a
# name under no listed suffix, is a site of its own.
rd_landings <- data.frame(
  from = c("http://example.com", "http://example.com",
           "http://www.example.com", "http://shop.example.com",
           "http://a.example.co.uk", "http://a.example.co.uk",
           "http://example.com", "http://example.com", "http://a.example",
           "http://example.com", "http://example.com.",
           "http://xn--bcher-kva.example.com", "http://example.com"),
  to = c("http://example.net/robots.txt", "http://www.example.com/robots.txt",
         "https://example.com/robots.txt",
         "http://static.example.com/robots.txt",
         "http://b.example.co.uk/robots.txt",
         "http://a.example-other.co.uk/robots.txt",
         "http://example.com/robots-old.txt", "http://8.8.8.8/robots.txt",
         "http://b.example/robots.txt", "https://example.com/robots.txt",
         "https://example.com/robots.txt",
         "https://xn--bcher-kva.example.com/robots.txt",
         "http://example.com:8080/robots.txt"),
  code = c("redirect_cross_site", "redirect_same_site", "redirect_same_site",
           "redirect_same_site", "redirect_same_site", "redirect_cross_site",
           "redirect_other_path", "redirect_cross_site",
           "redirect_cross_site", NA, NA, NA, NA),
  stringsAsFactors = FALSE
)

test_that("single and batched site keys agree on folded hosts and fallbacks", {
  hosts <- c("a.example.co.uk", "other.org", "b.example.co.uk", "co.uk",
             "127.0.0.1", "[2001:db8::1]", "a.xn--bcher-kva.de",
             "bad host", "", NA_character_, "a.example.co.uk")
  expected <- c("example.co.uk", "other.org", "example.co.uk", "co.uk",
                "127.0.0.1", "[2001:db8::1]", "xn--bcher-kva.de",
                "bad host", "", NA_character_, "example.co.uk")
  expect_identical(vapply(hosts, redirect_site_key, "", USE.NAMES = FALSE),
                   expected)
  expect_identical(redirect_site_keys(hosts), expected)
  expect_identical(redirect_site_keys(character()), character())
})

test_that("a sibling redirect and sitemap stay on the original site", {
  origin <- "https://a.example.co.uk/robots.txt"
  landing <- "https://b.example.co.uk/path"
  body <- paste0(
    "User-agent: *\nAllow: /\n",
    "Sitemap: https://b.example.co.uk/map.xml\n",
    "Sitemap: https://other.org/map.xml\n"
  )
  router <- fake_router(stats::setNames(
    list(fake_moved(landing), fake_page(body)), c(origin, landing)
  ))
  local_fake_ssrfr(router$handler)
  result <- robots_validate_url(origin, destination_robots = TRUE)
  expect_identical(router$seen$urls, c(origin, landing))
  expect_identical(nrow(result$destination_map), 0L)
  d <- result$diagnostics
  expect_identical(d$severity[d$code == "redirect_same_site"], "info")
  expect_identical(d$line[d$code == "sitemap_cross_site"], 4L)
})

test_that("the landing is compared with the origin by site", {
  for (i in seq_len(nrow(rd_landings))) {
    case <- rd_landings[i, ]
    d <- rd_landing(case$from, case$to)
    info <- paste(case$from, "->", case$to)
    if (is.na(case$code)) {
      # The same host's own robots.txt: nothing to report.
      expect_identical(nrow(d), 0L, info = info)
    } else {
      expect_identical(d$code, case$code, info = info)
      expect_identical(
        d$severity,
        if (case$code == "redirect_cross_site") "warning" else "info",
        info = info
      )
      expect_match(d$message, case$to, fixed = TRUE, info = info)
    }
  }
})

test_that("letter case and a root dot in a Location change no host", {
  for (host in c("EXAMPLE.com", "example.COM.")) {
    router <- fake_router(list(
      "http://example.com/robots.txt" =
        fake_moved(sprintf("https://%s/robots.txt", host)),
      "https://example.com/robots.txt" = fake_page(),
      "https://example.com./robots.txt" = fake_page()
    ))
    local_fake_ssrfr(router$handler)
    d <- robots_validate_url("http://example.com/")$diagnostics
    expect_length(router$seen$urls, 2L)
    expect_false(any(startsWith(d$code, "redirect_")), info = host)
  }
})

test_that("a landing on an HTML page is a warning on any site", {
  for (to in c(redirect_other_path = "http://example.com/",
               redirect_same_site = "http://www.example.com/",
               redirect_cross_site = "http://example.net/")) {
    d <- rd_landing("http://example.com", to, rd_html)
    expect_identical(d$severity, "warning", info = to)
  }
})

test_that("a cross-site landing with an empty body is still reported", {
  d <- rd_landing("http://example.com", "http://example.net/robots.txt", raw())
  expect_identical(d$code, "redirect_cross_site")
  expect_identical(d$severity, "warning")
})

test_that("a chain that ends with no body has no landing row", {
  local_fake_ssrfr(fake_router(list(
    "http://example.com/robots.txt" = fake_moved("http://example.net/"),
    "http://example.net/" = fake_page(status = 404L)
  ))$handler)
  d <- robots_validate_url("http://example.com/")$diagnostics
  expect_identical(d$code, "acquisition_missing")
})

# --- A followed https to http redirect ----------------------------------------

test_that("crawler reports each https to http hop it followed, in one row", {
  local_fake_ssrfr(fake_router(list(
    "https://a/robots.txt" = fake_moved("http://a/r2"),
    "http://a/r2" = fake_moved("https://a/r3"),
    "https://a/r3" = fake_moved("http://a/r4"),
    "http://a/r4" = fake_page()
  ))$handler)
  d <- robots_validate_url("https://a/x", safety_level = "crawler")$diagnostics
  d <- d[d$code == "redirect_downgrade_followed", , drop = FALSE]
  expect_identical(d$severity, "info")
  expect_match(d$message, "https://a/robots.txt -> http://a/r2", fixed = TRUE)
  expect_match(d$message, "https://a/r3 -> http://a/r4", fixed = TRUE)
  expect_no_match(d$message, "http://a/r2 -> https://a/r3", fixed = TRUE)
})

test_that("an http to https redirect is no such row", {
  # A chain that stops at a downgrade it did not follow has no body, so it
  # gets its acquisition code instead and never this row.
  local_fake_ssrfr(fake_router(list(
    "http://a/robots.txt" = fake_moved("https://a/robots.txt"),
    "https://a/robots.txt" = fake_page()
  ))$handler)
  v <- robots_validate_url("http://a/x", safety_level = "crawler")
  expect_identical(v$documents$fetch_outcome, "fetched")
  expect_false("redirect_downgrade_followed" %in% v$diagnostics$code)

  local_fake_ssrfr(fake_router(list(
    "http://a/robots.txt" = fake_moved("https://a/r2"),
    "https://a/r2" = fake_moved("http://a/robots.txt")
  ))$handler)
  v <- robots_validate_url("http://a/x", safety_level = "crawler")
  expect_identical(v$diagnostics$code, "acquisition_redirect_loop")
})
