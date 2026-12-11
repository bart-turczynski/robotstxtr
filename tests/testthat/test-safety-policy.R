# The caller's controls over the guard: `safety_level` ("strict" and
# "crawler"), `fetch_allow_ranges`, and the deprecated `ssrf_guard = FALSE`.
# The design is ADR 0001: a crawler records an internal address as a file no
# public crawler could reach, and neither level ever requests one. Offline:
# ssrfr's own inspection, or a scripted refusal, decides each hop.

sp_evaluate <- function(url = "http://a/x", ..., ruleset = "google") {
  robots_evaluate_url_v1(rep(url, length(ruleset)), "Googlebot", ruleset,
                         "google", ...)
}

# Refuse with `code` on hop `on_hop`: 1 is the robots.txt URL itself, 2 the
# target of a redirect from it. `fetches` counts the requests made.
sp_local_refusal <- function(code, on_hop, env = parent.frame()) {
  calls <- new.env(parent = emptyenv())
  calls$fetches <- 0L
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(url, policy, request = NULL, from = NULL) {
      hop <- if (is.null(from)) 1L else from$hop + 1L
      if (hop == on_hop) {
        return(fake_refusal(code, hop = hop))
      }
      fake_prepare_hop(url, policy, from)
    },
    acquire_fetch = function(binding) {
      calls$fetches <- calls$fetches + 1L
      fake_fetch(binding, fake_moved("http://b/robots.txt"))
    },
    .package = "robotstxtr", .env = env
  )
  calls
}

# The warning classes `expr` raises, in order, and its value.
sp_warnings <- function(expr) {
  seen <- new.env(parent = emptyenv())
  seen$classes <- character()
  value <- withCallingHandlers(expr, warning = function(w) {
    seen$classes <- c(seen$classes, class(w)[[1L]])
    invokeRestart("muffleWarning")
  })
  list(value = value, classes = seen$classes)
}

sp_entries <- list(
  robots_fetch = function(url, ...) robots_fetch(url, ...),
  robots_validate_url = function(url, ...) robots_validate_url(url, ...),
  allowed_by_robots_url = function(url, ...) {
    allowed_by_robots_url(url, "examplebot", ...)
  },
  robots_evaluate_url_v1 = function(url, ...) {
    robots_evaluate_url_v1(url, "Googlebot", "google", "google", ...)
  }
)

# The fetch outcomes of any entry point's result.
sp_outcome <- function(x) {
  frame <- if (is.null(x$robots)) x$documents else x$robots
  if (is.null(frame)) x$evidence$legacy_fetch_outcome else frame$fetch_outcome
}

# --- The two levels -----------------------------------------------------------

# ADR 0001 section 3, by hand. An address code says the target is internal. A
# transition code does not: 6to4 and Teredo are refused whatever IPv4 address
# they wrap. A shape code is about the URL.
sp_codes <- list(
  address = c("loopback", "private", "link-local", "cloud-metadata", "shared",
              "unspecified", "this-network", "multicast", "reserved",
              "ipv4-mapped", "ipv4-translated", "ipv4-compatible", "nat64"),
  transition = c("6to4", "teredo", "isatap"),
  shape = c("userinfo", "port", "parse", "numeric-literal",
            "malformed-address")
)

test_that("only a crawler's address refusal is unreachable_local", {
  for (kind in names(sp_codes)) {
    for (code in sp_codes[[kind]]) {
      for (level in c("strict", "crawler")) {
        for (hop in 1:2) {
          info <- paste(code, level, "hop", hop)
          calls <- sp_local_refusal(code, hop)
          e <- sp_evaluate(safety_level = level)$evidence
          want <- if (kind == "address" && level == "crawler") {
            "unreachable_local"
          } else {
            "safety_refused"
          }
          expect_identical(e$evidence_status, want, info = info)
          expect_identical(e$safety_block_reason, code, info = info)
          expect_identical(e$legacy_fetch_outcome, "ssrf_blocked", info = info)
          expect_identical(e$redirect_count, hop - 1L, info = info)
          expect_identical(e$safety_level, level, info = info)
          expect_identical(calls$fetches, hop - 1L, info = info)
        }
      }
    }
  }
})

test_that("every refusal ssrfr can give is accounted for", {
  # A code ssrfr adds fails here until someone says what it means. `scheme`,
  # `downgrade` and `redirect-limit` end a redirect (test-redirect-policy.R,
  # test-crawler-downgrade.R). The package's policy denies no host or range
  # of its own, so those two, like an unknown code, must never pass for a
  # result.
  never <- c("host-denied", "range-denied")
  expect_setequal(
    c(unlist(sp_codes), "scheme", "downgrade", "redirect-limit", never),
    ssrfr::ssrf_vocabulary("reason_codes")$code
  )
  for (code in c(never, "no-such-code")) {
    sp_local_refusal(code, 1L)
    expect_error(robots_fetch("http://a/"),
                 class = "robotstxtr_acquisition_invariant", info = code)
  }
})

test_that("no ruleset reads unreachable_local as allow or disallow", {
  # RFC 9309 section 2.3.1.4 and Google make an unreachable file depend on
  # the crawler's history; Yandex and Bing document nothing for it.
  want <- c(google = "context_required", yandex = "documentation_gap",
            rfc9309 = "context_required", bing = "documentation_gap",
            assumed_rfc9309 = "context_required")
  local_no_fetch()
  r <- sp_evaluate("http://10.0.0.1/x", ruleset = names(want),
                   safety_level = "crawler")$results
  expect_identical(r$evidence_status, rep("unreachable_local", 5L))
  expect_identical(stats::setNames(r$policy_status, r$robots_policy_ruleset),
                   want)
  expect_true(all(is.na(r$policy_action)))
  expect_true(all(is.na(r$url_decision)))
  expect_identical(r$matcher_status, rep("not_evaluated", 5L))
})

test_that("the validator reports a refusal as each level reads it", {
  local_no_fetch()
  for (level in c("strict", "crawler")) {
    for (url in c("http://127.0.0.1/", "http://[2002:808:808::1]/")) {
      v <- robots_validate_url(url, safety_level = level)
      info <- paste(level, url)
      expect_identical(v$diagnostics$code, "acquisition_safety_refused",
                       info = info)
      expect_identical(v$diagnostics$severity, "error", info = info)
      expect_identical(v$documents$validation_status, "not_validated",
                       info = info)
      # Only the crawler's reading of an internal address is an engine's.
      expect_identical(
        grepl("Google", v$diagnostics$message, fixed = TRUE),
        level == "crawler" && url == "http://127.0.0.1/", info = info
      )
    }
  }
})

test_that("strict is the default, and a name on the value is ignored", {
  # The chain ends differently under crawler, so the default is visible.
  local_fake_ssrfr(fake_router(list(
    "https://a/robots.txt" = fake_moved("http://a/robots.txt"),
    "http://a/robots.txt" = fake_page()
  ))$handler)
  for (name in names(sp_entries)) {
    call <- sp_entries[[name]]
    strict <- call("https://a/x", safety_level = "strict")
    crawler <- call("https://a/x", safety_level = "crawler")
    expect_identical(call("https://a/x"), strict, info = name)
    expect_false(identical(crawler, strict), info = name)
    expect_identical(call("https://a/x", safety_level = c(level = "crawler")),
                     crawler, info = name)
  }
})

test_that("the evidence records the controls, and none for a given text", {
  local_fake_ssrfr(fake_page())
  e <- sp_evaluate()$evidence
  expect_identical(e$safety_level, "strict")
  expect_true(e$https_downgrade_guard)
  expect_true(e$ssrf_guard)
  expect_identical(e$fetch_allow_ranges, list(character()))

  text <- robots_evaluate_text_v1("user-agent: *\n", "http://a/", "Googlebot",
                                  "google", "google")$evidence
  expect_identical(text$safety_level, NA_character_)
  expect_identical(text$https_downgrade_guard, NA)
  expect_identical(text$fetch_allow_ranges, list(NA_character_))

  none <- sp_evaluate("not-a-url")$evidence
  expect_identical(nrow(none), 0L)
  expect_type(none$safety_level, "character")
  expect_type(none$fetch_allow_ranges, "list")
})

# --- fetch_allow_ranges -------------------------------------------------------

test_that("a listed range is fetched, and only that range", {
  url <- c("http://10.1.2.3/x", "http://192.168.0.1/x", "http://[fd00::1]/x",
           "http://[fe80::1]/x")
  ranges <- c("10.0.0.0/8", "fd00::/8")
  for (level in c("strict", "crawler")) {
    router <- fake_router(list("http://10.1.2.3/robots.txt" = fake_page(),
                               "http://[fd00::1]/robots.txt" = fake_page()))
    local_fake_ssrfr(router$handler)
    x <- expect_silent(
      robots_fetch(url, safety_level = level, fetch_allow_ranges = ranges)
    )
    expect_identical(x$robots$fetch_outcome,
                     c("fetched", "ssrf_blocked", "fetched", "ssrf_blocked"),
                     info = level)
    expect_identical(x$robots$safety_block_reason,
                     c(NA, "private", NA, "link-local"), info = level)
    expect_length(router$seen$urls, 2L)
  }
})

test_that("every entry point passes the ranges to the fetch", {
  local_fake_ssrfr(fake_page())
  for (name in names(sp_entries)) {
    x <- sp_entries[[name]]("http://10.1.2.3/x",
                            fetch_allow_ranges = "10.0.0.0/8")
    expect_identical(sp_outcome(x), "fetched", info = name)
    x <- sp_entries[[name]]("http://10.1.2.3/x")
    expect_identical(sp_outcome(x), "ssrf_blocked", info = name)
  }
})

test_that("the evidence records the ranges as passed, without attributes", {
  local_fake_ssrfr(fake_page())
  passed <- list(
    c("10.0.0.0/8", "fd00::/8", "10.0.0.0/8"),
    c(intranet = "10.0.0.0/8"),
    matrix(c("10.0.0.0/8", "fd00::/8"), nrow = 1L)
  )
  stored <- list(c("10.0.0.0/8", "fd00::/8", "10.0.0.0/8"), "10.0.0.0/8",
                 c("10.0.0.0/8", "fd00::/8"))
  for (i in seq_along(passed)) {
    e <- sp_evaluate("http://10.1.2.3/x", fetch_allow_ranges = passed[[i]])
    expect_identical(e$evidence$fetch_allow_ranges, stored[i])
  }
})

test_that("no range reopens a cloud metadata endpoint", {
  local_no_fetch()
  url <- c("http://metadata.google.internal/x", "http://metadata/x",
           "http://169.254.169.254/x", "http://[fd00:ec2::254]/x")
  wide <- list(c("0.0.0.0/0", "::/0"), c("169.254.0.0/16", "fd00::/8"),
               c("fd00:ec2::/32", "fd20:ce::/032", "fe80::/32"))
  for (ranges in wide) {
    e <- sp_evaluate(url[[3L]], fetch_allow_ranges = ranges)$evidence
    expect_identical(e$safety_block_reason, "cloud-metadata",
                     info = toString(ranges))
  }
  x <- robots_fetch(url, fetch_allow_ranges = wide[[1L]])$robots
  expect_identical(x$safety_block_reason, rep("cloud-metadata", 4L))
})

test_that("an entry naming a metadata endpoint exactly is an error", {
  local_no_hop()
  for (entry in c("169.254.169.254/32", "169.254.169.254/032",
                  "100.100.100.200/32",
                  "fe80::a9fe:a9fe/128", "fd00:ec2::254/128",
                  "FD00:EC2::254/128", "fd00:0ec2::254/128",
                  "fd00:ec2::254/0128",
                  "fd20:ce::254/128")) {
    expect_error(
      robots_fetch("http://10.0.0.1/", fetch_allow_ranges = c("10.0.0.0/8",
                                                              entry)),
      "would reopen a cloud provider metadata endpoint",
      class = "robotstxtr_invalid_fetch_allow_ranges", info = entry
    )
  }
})

test_that("ordinary exact host ranges remain accepted", {
  expect_identical(
    validate_fetch_allow_ranges(c("10.0.0.1/32", "fd00::1/128"), TRUE),
    c("10.0.0.1/32", "fd00::1/128")
  )
  expect_error(
    validate_fetch_allow_ranges("not-a-cidr", TRUE),
    "Entry 1 is not a range",
    class = "robotstxtr_invalid_fetch_allow_ranges"
  )
})

test_that("the endpoint check fails closed", {
  # With no usable list of endpoints, or a probe ssrfr cannot read, nothing
  # shows that a range is safe.
  local_no_hop()
  vocabularies <- list(
    data.frame(address = character()), data.frame(address = NA_character_),
    data.frame(address = 1L), data.frame(other = "169.254.169.254"),
    data.frame(address = "[fd00:ec2::254]"), data.frame(address = "")
  )
  for (vocabulary in vocabularies) {
    testthat::local_mocked_bindings(
      ssrf_vocabulary = function(...) vocabulary, .package = "ssrfr"
    )
    expect_error(
      robots_fetch("http://10.0.0.1/", fetch_allow_ranges = "10.0.0.0/8"),
      class = "robotstxtr_invalid_fetch_allow_ranges",
      info = deparse1(vocabulary)
    )
  }
})

test_that("a value that is no list of ranges is an error at every entry", {
  local_no_hop()
  bad <- list(
    NA_character_, "", c("10.0.0.0/8", NA), 10, list("10.0.0.0/8"), NULL,
    "10.0.0.1/8", "not-a-cidr", "10.0.0.1", " 10.0.0.0/8", "é/8",
    rawToChar(as.raw(c(0xff, 0x2f, 0x38)))
  )
  for (name in names(sp_entries)) {
    for (value in bad) {
      # Checked with no URL to fetch, too.
      for (url in list("http://10.1.2.3/x", character())) {
        expect_error(
          sp_entries[[name]](url, fetch_allow_ranges = value),
          class = "robotstxtr_invalid_fetch_allow_ranges",
          info = paste(name, deparse1(value))
        )
      }
    }
  }
})

# --- ssrf_guard = FALSE, deprecated -------------------------------------------

test_that("ssrf_guard = FALSE reopens internal addresses, with warnings", {
  local_fake_ssrfr(fake_page())
  # The metadata host names too, but not the providers' addresses (below).
  url <- c("http://10.1.2.3/x", "http://127.0.0.1/y", "http://[fd00::1]/z",
           "http://metadata.google.internal/")
  warned <- list(
    strict = "robotstxtr_deprecated_ssrf_guard",
    crawler = c("robotstxtr_deprecated_ssrf_guard",
                "robotstxtr_ssrf_guard_crawler")
  )
  for (level in names(warned)) {
    # Once per call, not once per URL.
    for (name in names(sp_entries)) {
      w <- sp_warnings(sp_entries[[name]](url, ssrf_guard = FALSE,
                                          safety_level = level))
      expect_identical(w$classes, warned[[level]], info = paste(name, level))
      expect_identical(sp_outcome(w$value), rep("fetched", 4L),
                       info = paste(name, level))
    }
    e <- w$value$evidence
    expect_identical(e$evidence_status, rep("usable_body", 4L), info = level)
    expect_identical(e$ssrf_guard, rep(FALSE, 4L), info = level)
  }
  # The warning names its replacement.
  expect_warning(robots_fetch(url, ssrf_guard = FALSE), "fetch_allow_ranges",
                 class = "robotstxtr_deprecated_ssrf_guard")
})

test_that("ssrf_guard = FALSE still refuses metadata and transition forms", {
  local_no_fetch()
  w <- sp_warnings(robots_fetch(
    c("http://169.254.169.254/", "http://[fd00:ec2::254]/",
      "http://[2002:7f00:1::]/"),
    ssrf_guard = FALSE
  ))
  expect_identical(w$value$robots$safety_block_reason,
                   c("cloud-metadata", "cloud-metadata", "6to4"))
})

test_that("ssrf_guard = FALSE with any range is an error", {
  # Whatever the entries are, and with nothing to fetch.
  local_no_hop()
  for (name in names(sp_entries)) {
    for (url in list("http://10.1.2.3/x", "not-a-url", character())) {
      for (ranges in list("10.0.0.0/8", "169.254.169.254/32", "not-a-cidr",
                          10, NA_character_)) {
        expect_error(
          sp_entries[[name]](url, ssrf_guard = FALSE,
                             fetch_allow_ranges = ranges),
          class = "robotstxtr_invalid_ssrf_guard",
          info = paste(name, toString(url), deparse1(ranges))
        )
      }
    }
  }
})
