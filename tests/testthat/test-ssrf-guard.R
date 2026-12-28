# Which targets the fetch refuses, and that a refused one is never requested.
# The real ssrfr classifies every address here: literals, metadata names and
# ports are decided before any resolution or connection, so the file is
# offline. How each refusal is reported at each safety level is in
# test-safety-policy.R; a refusal on a live redirect is in test-fetch-wire.R.

skip_on_cran()

sg_evidence <- function(url, ...) {
  robots_evaluate_url_v1(url, "Googlebot", "google", "google", ...)$evidence
}

# The special-purpose blocks of RFC 6890 and the IANA registries, the cloud
# providers' documented metadata endpoints, and the IPv6 forms that carry an
# IPv4 address: mapped and compatible (RFC 4291 section 2.5.5), translated
# (RFC 2765), NAT64 (RFC 6052), 6to4 (RFC 3056), Teredo (RFC 4380) and
# ISATAP (RFC 5214).
sg_refused <- c(
  "http://127.0.0.1/" = "loopback",
  "http://127.255.255.254/" = "loopback",
  "http://[::1]/" = "loopback",
  "http://10.0.0.1/" = "private",
  "http://172.16.0.1/" = "private",
  "http://172.31.255.255/" = "private",
  "http://192.168.1.1/" = "private",
  "http://[fd00::1]/" = "private",
  "http://169.254.0.1/" = "link-local",
  "http://[fe80::1]/" = "link-local",
  "http://100.64.0.1/" = "shared",
  "http://0.0.0.0/" = "unspecified",
  "http://[::]/" = "unspecified",
  "http://0.1.2.3/" = "this-network",
  "http://224.0.0.1/" = "multicast",
  "http://240.0.0.1/" = "reserved",
  "http://[2001:db8::1]/" = "reserved",
  "http://169.254.169.254/" = "cloud-metadata",
  "http://[fd00:ec2::254]/" = "cloud-metadata",
  "http://[fd00:0ec2::254]/" = "cloud-metadata",
  "http://[fd20:ce::254]/" = "cloud-metadata",
  "http://metadata.google.internal/" = "cloud-metadata",
  "http://METADATA.google.internal./" = "cloud-metadata",
  "http://metadata/" = "cloud-metadata",
  "http://[::ffff:127.0.0.1]/" = "ipv4-mapped",
  "http://[::ffff:0:7f00:1]/" = "ipv4-translated",
  "http://[::7f00:1]/" = "ipv4-compatible",
  "http://[64:ff9b::7f00:1]/" = "nat64",
  "http://[2002:7f00:1::]/" = "6to4",
  "http://[2002:808:808::1]/" = "6to4",
  "http://[2001::f7f7:f7f7]/" = "teredo",
  "http://[2600::5efe:a00:1]/" = "isatap",
  "http://[fe80::5efe:5db8:d822]/" = "isatap",
  "http://a:0/" = "port"
)

test_that("a refused origin is never fetched, and says why", {
  local_no_fetch()
  x <- robots_evaluate_url_v1(names(sg_refused), "Googlebot", "google",
                              "google")
  # Evidence is one row per origin, and two spellings above share one.
  e <- x$evidence[match(x$results$source_id, x$evidence$source_id), ]
  expect_identical(
    stats::setNames(e$safety_block_reason, names(sg_refused)), sg_refused
  )
  expect_identical(unique(e$legacy_fetch_outcome), "ssrf_blocked")
  expect_identical(unique(e$evidence_status), "safety_refused")
  expect_identical(unique(e$redirect_count), 0L)
  expect_true(all(is.na(e$final_http_status)))
})

test_that("addresses just outside a refused block are fetched", {
  # Without these, a guard that refused every literal would pass the table.
  open <- c("http://9.255.255.255/", "http://11.0.0.1/", "http://172.15.0.1/",
            "http://172.32.0.1/", "http://100.63.255.255/",
            "http://100.128.0.1/", "http://126.255.255.255/",
            "http://128.0.0.1/", "http://[2606:4700::1]/",
            "http://[2600::5efe:a83f:8110]/")
  local_fake_ssrfr(fake_page())
  x <- robots_fetch(open)$robots
  expect_identical(stats::setNames(x$fetch_outcome, open),
                   stats::setNames(rep("fetched", length(open)), open))
})

test_that("a refused redirect target is never fetched, and says why", {
  for (target in names(sg_refused)) {
    router <- fake_router(list("http://a/robots.txt" = fake_moved(target)))
    local_fake_ssrfr(router$handler)
    e <- sg_evidence("http://a/x")
    expect_identical(e$safety_block_reason, sg_refused[[target]],
                     info = target)
    expect_identical(e$legacy_fetch_outcome, "ssrf_blocked", info = target)
    # The redirect was followed as far as its target's check.
    expect_identical(e$redirect_count, 1L, info = target)
    expect_identical(e$final_http_status, NA_integer_, info = target)
    expect_identical(router$seen$urls, "http://a/robots.txt", info = target)
  }
})

test_that("a refusal decides nothing for the caller", {
  local_no_fetch()
  x <- allowed_by_robots_url("http://169.254.169.254/x", "examplebot")
  expect_identical(x$results$allowed, NA)
  expect_identical(x$results$decision_source, "fetch_unknown")
  expect_identical(x$robots$error_class, "robots_ssrf_blocked")
  expect_identical(x$robots$safety_block_reason, "cloud-metadata")
  expect_match(x$robots$error_message, "cloud-metadata", fixed = TRUE)
  expect_null(x$robots$body[[1L]])
})

# --- Spellings of a Location that must not slip past --------------------------

# A redirect from http://a/robots.txt to `location`, which must not be
# requested: the router stops on any other URL.
sg_redirect <- function(location) {
  router <- fake_router(list("http://a/robots.txt" = fake_moved(location)))
  local_fake_ssrfr(router$handler)
  sg_evidence("http://a/x")
}

test_that("other spellings of loopback in a Location are refused too", {
  for (location in c("//[::1]/x", "HTTP://[::1]/robots.txt",
                     "//127.0.0.1/x")) {
    e <- sg_redirect(location)
    expect_identical(e$safety_block_reason, "loopback", info = location)
    expect_identical(e$redirect_count, 1L, info = location)
  }
})

test_that("a Location with a malformed IPv6 literal is refused", {
  for (location in c("http://[::1/", "http://[]/", "http://[::1]]/",
                     "http://[:::1]/", "http://[::1é]/")) {
    e <- sg_redirect(location)
    expect_identical(e$safety_block_reason, "parse", info = location)
    expect_identical(e$evidence_status, "safety_refused", info = location)
  }
})

# libcurl drops a zone ID and dials the bare address, while the WHATWG URL
# parser rejects the host. A guard reading one and a client reading the other
# would let the address through.
sg_zoned <- c(
  "http://[::1%25lo0]/", "http://[::1%lo0]/", "http://[::1%25lo0]:8080/",
  "http://[fd00:ec2::254%25lo0]/", "http://[::ffff:127.0.0.1%25lo0]/",
  "http://[fe80::1%25eth0]/", "http://user:pw@[::1%25lo0]/",
  "http://[2606:4700::1%25eth0]/", "http://[not-an-address%25x]/",
  "http://[v1.foo]/"
)

test_that("an IPv6 literal with a zone ID is no origin", {
  local_no_hop()
  x <- robots_fetch(sg_zoned)
  expect_identical(x$map$fetch_outcome,
                   rep("input_invalid", length(sg_zoned)))
  expect_identical(nrow(x$robots), 0L)
})

test_that("a redirect to an IPv6 literal with a zone ID is refused", {
  for (location in sg_zoned) {
    e <- sg_redirect(location)
    expect_identical(e$safety_block_reason, "parse", info = location)
    expect_identical(e$evidence_status, "safety_refused", info = location)
  }
})

test_that("the metadata name is refused in a Turkish locale", {
  # There tolower("I") is a dotless i, so a locale-dependent fold misses it.
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  set <- suppressWarnings(Sys.setlocale("LC_CTYPE", "tr_TR.UTF-8"))
  skip_if(!nzchar(set), "tr_TR.UTF-8 locale not installed")
  local_no_fetch()
  e <- sg_evidence("http://METADATA.GOOGLE.INTERNAL/x")
  expect_identical(e$safety_block_reason, "cloud-metadata")
})
