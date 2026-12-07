# ROBO-fuhcwaom: an Allow or Disallow whose pattern names a query parameter
# right after its first `?` (`/items/*?sort=`). The matchers read `?` as a
# literal byte, so the rule may miss a URL where that parameter follows
# another one (`/items/x?a=1&sort=a`). One info row per rule line, silent
# when every crawler the group names also has the `&` form of the rule.

qp_code <- "rule_query_parameter_position"

# A `User-agent: *` group with a non-empty Disallow also draws this info on
# its User-agent line (ROBO-frmysrfv); an Allow-only group does not.
qp_wild <- "wildcard_group_not_obeyed"
qp_wild_message <- paste0(
  "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): ",
  "they follow only a group naming `OAI-SearchBot`, and this file has none."
)

qp_diag <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  # The crawl-not-index note (ROBO-jnnnkyat) and the valueless-key row
  # (ROBO-aswiwvuu, which many `?name=` fixtures here also draw) have their
  # own tests; leave them out.
  d[!d$code %in% qp_other, , drop = FALSE]
}

qp_other <- c("rule_query_crawl_not_index", "rule_query_parameter_valueless")

qp_codes <- function(body) {
  qp_diag(body)$code
}

qp_one <- function(type, value) {
  qp_codes(paste0("User-agent: *\n", type, ": ", value, "\n"))
}

# The lines of this check's rows.
qp_lines <- function(body) {
  d <- qp_diag(body)
  d$line[d$code == qp_code]
}

qp_message <- function(name, example, type = "disallow") {
  effect <- if (type == "allow") {
    sprintf(paste0("this Allow may not apply to URLs where '%s' follows ",
                   "another parameter, such as %s, and the gap can leave ",
                   "them restricted."), name, example)
  } else {
    sprintf(paste0("this rule may miss URLs where '%s' follows another ",
                   "parameter, such as %s."), name, example)
  }
  sprintf(paste0("Pattern holds '?%s=', which matches '%s' only where a '?' ",
                 "stands right before it, so %s"), name, name, effect)
}

# Each positive value with its parameter, the control path (each `*`
# written `x`) and the example path the message shows.
qp_hits <- list(
  "/items/*?sort=" = c("sort", "/items/x?sort=", "/items/x?a=1&sort="),
  "/search?page=" = c("page", "/search?page=", "/search?a=1&page="),
  "*?q=" = c("q", "/x?q=", "/x?a=1&q="),
  "/search?page=*&view=list" = c("page", "/search?page=x&view=list",
                                "/search?a=1&page=x&view=list"),
  "/p?a=" = c("a", "/p?a=", "/p?b=2&a="),
  "/p?page_no.x-1=2" = c("page_no.x-1", "/p?page_no.x-1=2",
                         "/p?a=1&page_no.x-1=2"),
  # Only the first `?` counts: the parameter is `back`, never `sort`.
  "/items?back=?sort=" = c("back", "/items?back=?sort=",
                         "/items?a=1&back=?sort="),
  # A `?` after the `=` does not matter: the first `?` starts `name=`.
  "/p?q=?" = c("q", "/p?q=?", "/p?a=1&q=?"),
  "/p?q=*?" = c("q", "/p?q=x?", "/p?a=1&q=x?"),
  # The stray `%` sits in the suffix; rule_invalid_percent_escape stands too.
  "/p?q=%" = c("q", "/p?q=%", "/p?a=1&q=%")
)

# Values that get no row, each with the codes it gets today.
qp_misses <- list(
  "/*?*sort=" = character(0),
  "/items?x*?sort=" = character(0),
  "/items*?" = character(0),
  "/v?$" = character(0),
  "/v?page=2$" = character(0),
  "/items/*?sort=*$" = character(0),
  "/p?" = character(0),
  "/p?=1" = character(0),
  "/p?q" = character(0),
  "/p&q=" = character(0),
  "/p?%C3%A9=1" = character(0),
  "p?q=" = "rule_missing_leading_slash",
  "/a/./p?q=" = "rule_dot_segment",
  # A dot segment after a `*` or escaped, anywhere before the first `?`.
  "/*/../p?q=" = character(0),
  "*/../p?q=" = "rule_star_led_pattern",
  "/*/./p?q=" = character(0),
  "/a/*/../p?q=" = character(0),
  "/a/*/..?q=" = character(0),
  "/p/%2e%2e/x?q=" = c("rule_escaped_unreserved", "rule_lowercase_escape"),
  "/p/.%2E/x?q=" = "rule_escaped_unreserved",
  "/p/%2e/x?q=" = c("rule_escaped_unreserved", "rule_lowercase_escape")
)

# The same values as a Disallow, which adds qp_wild (ROBO-frmysrfv), in the
# order the validator emits it.
qp_misses_disallow <- list(
  "/*?*sort=" = qp_wild,
  "/items?x*?sort=" = qp_wild,
  "/items*?" = qp_wild,
  "/v?$" = c(qp_wild, "rule_end_anchor_query"),
  "/v?page=2$" = qp_wild,
  "/items/*?sort=*$" = qp_wild,
  "/p?" = qp_wild,
  "/p?=1" = qp_wild,
  "/p?q" = qp_wild,
  "/p&q=" = qp_wild,
  "/p?%C3%A9=1" = qp_wild,
  "p?q=" = c("rule_missing_leading_slash", qp_wild),
  "/a/./p?q=" = c("rule_dot_segment", qp_wild),
  "/*/../p?q=" = qp_wild,
  "*/../p?q=" = c(qp_wild, "rule_star_led_pattern"),
  "/*/./p?q=" = qp_wild,
  "/a/*/../p?q=" = qp_wild,
  "/a/*/..?q=" = qp_wild,
  "/p/%2e%2e/x?q=" = c("rule_escaped_unreserved", "rule_lowercase_escape",
                       qp_wild),
  "/p/.%2E/x?q=" = c("rule_escaped_unreserved", qp_wild),
  "/p/%2e/x?q=" = c("rule_escaped_unreserved", "rule_lowercase_escape",
                    qp_wild)
)

# Why those are skipped: under the v1 default `url_normalization =
# "rfc3986"` the control path loses its dot segment before matching, so the
# rule does not match it on at least one backend. Yandex no longer matches
# `/p/%2e%2e/x?q=` either: it decodes the target's %2E and never matches a
# lower-case escape (ROBO-polznjqh).
qp_dot_controls <- list(
  "/*/../p?q=" = c("allow", "allow", "allow"),
  "*/../p?q=" = c("allow", "allow", "allow"),
  "/*/./p?q=" = c("allow", "allow", "allow"),
  "/a/*/../p?q=" = c("allow", "allow", "allow"),
  "/p/%2e%2e/x?q=" = c("allow", "allow", "allow")
)

test_that("ROBO-fuhcwaom: a query-parameter rule is one info row", {
  x <- robots_validate_text("User-agent: *\nDisallow: /items/*?sort=\n")
  # A Disallow also draws the crawl-not-index note (ROBO-jnnnkyat), and
  # this one the valueless-key row (ROBO-aswiwvuu): both rows stand.
  expect_identical(x$diagnostics$code,
                   c(qp_wild, qp_code, "rule_query_crawl_not_index",
                     "rule_query_parameter_valueless"))
  d <- x$diagnostics[x$diagnostics$code == qp_code, , drop = FALSE]
  expect_identical(d$line, 2L)
  expect_identical(d$severity, "info")
  expect_identical(d$directive, "disallow")
  expect_identical(d$raw_text, "Disallow: /items/*?sort=")
  expect_identical(d$message, qp_message("sort", "/items/x?a=1&sort="))
  expect_identical(x$documents$validation_status, "valid")

  y <- robots_validate_text("User-agent: *\nAllow: /search?page=\n")
  expect_identical(y$diagnostics$code, qp_code)
  expect_identical(y$diagnostics$directive, "allow")
  expect_identical(y$diagnostics$message,
                   qp_message("page", "/search?a=1&page=", "allow"))
})

test_that("ROBO-fuhcwaom: each positive shape names its example", {
  for (type in c("Allow", "Disallow")) {
    for (value in names(qp_hits)) {
      hit <- qp_hits[[value]]
      d <- qp_diag(paste0("User-agent: *\n", type, ": ", value, "\n"))
      # A `*`-led value also draws the grammar note (ROBO-ktmnbirm). A
      # Disallow also draws qp_wild (ROBO-frmysrfv).
      wild <- if (type == "Disallow") qp_wild else character(0)
      expected <- if (value == "/p?q=%") {
        c("rule_invalid_percent_escape", wild, qp_code)
      } else if (value == "*?q=") {
        c(wild, qp_code, "rule_star_led_pattern")
      } else {
        c(wild, qp_code)
      }
      expect_identical(d$code, expected, label = paste(type, value))
      expect_identical(
        d$message[d$code == qp_code],
        qp_message(hit[[1L]], hit[[3L]], ascii_lower(type)),
        label = paste(type, value)
      )
    }
  }
})

test_that("ROBO-fuhcwaom: the other shapes keep their codes", {
  for (type in c("Allow", "Disallow")) {
    for (value in names(qp_misses)) {
      # ROBO-yhkaugan: a Disallow `?$` blocks only the empty query, so it
      # draws rule_end_anchor_query; the check reads no Allow.
      # As a Disallow each also draws qp_wild (qp_misses_disallow).
      expected <- if (type == "Disallow") {
        qp_misses_disallow[[value]]
      } else {
        qp_misses[[value]]
      }
      expect_identical(qp_one(type, value), expected,
                       label = paste(type, value))
    }
  }
  expect_identical(qp_one("Disallow", ""), "allow_all_disallow")
  expect_identical(qp_one("Allow", ""), "empty_rule_value")
})

# The witness, in code: the paths the check builds, read by Google's
# matcher with the value alone as a one-rule Disallow (no URL
# preprocessing). The control matches and the example misses, so neither
# needs a matcher call at validation time.
qp_witness <- function(values) {
  paths <- query_parameter_paths(values)
  n <- length(values)
  found <- wildcard_witness_decide(
    paste0("User-agent: witness\nDisallow: ", values, "\n"),
    rep(seq_len(n), each = 2L),
    as.vector(rbind(paths$control, paths$example))
  )$allowed
  list(paths = paths, control = found[c(TRUE, FALSE)],
       example = found[c(FALSE, TRUE)])
}

test_that("ROBO-fuhcwaom: the control matches the pattern, the example not", {
  # Long and star-heavy values too: a later `?` and `*` runs in the suffix.
  values <- c(names(qp_hits), "/*?q=*?q=*", "/*?q=?q=", "/a*b?n=*?*?x",
              "*?a=*a=1&a=")
  found <- qp_witness(values)
  expect_identical(found$control, rep(FALSE, length(values)))
  expect_identical(found$example, rep(TRUE, length(values)))
  expect_identical(found$paths$control[seq_along(qp_hits)],
                   unname(vapply(qp_hits, `[[`, "", 2L)))
  expect_identical(found$paths$example[seq_along(qp_hits)],
                   unname(vapply(qp_hits, `[[`, "", 3L)))
  expect_identical(found$paths$name[seq_along(qp_hits)],
                   unname(vapply(qp_hits, `[[`, "", 1L)))
  expect_identical(query_parameter_paths(character(0))$example, character(0))
})

# The groups the validator reads from a body.
qp_parsed_groups <- function(body) {
  validation_groups(as.data.frame(
    robotstxtr_validation_parse_(charToRaw(body)),
    stringsAsFactors = FALSE
  ))
}

# The scan alone, where the exclusions are made.
qp_groups <- function(values) {
  qp_parsed_groups(paste0(
    "User-agent: *\n", paste0("Disallow: ", values, "\n", collapse = "")
  ))
}

test_that("ROBO-fuhcwaom: the scan makes each exclusion", {
  groups <- qp_groups(c(names(qp_misses), "/p?q=$", "/a/../p?q="))
  expect_identical(query_parameter_candidates(groups$rules, integer()),
                   integer(0))
  groups <- qp_groups(names(qp_hits))
  expect_identical(query_parameter_candidates(groups$rules, integer()),
                   seq_along(qp_hits))
  expect_identical(query_parameter_candidates(groups$rules, 3L),
                   seq_along(qp_hits)[-2L])
})

# The message's claim, on google, bing and yandex alike with the v1 default
# `url_normalization = "rfc3986"` (no fixture path holds a dot segment, so
# every mode decides the same): `?` is a literal byte and `*` any run. A
# Disallow disallows the control and allows the example; an Allow under a
# fixture-only `Disallow: /` does the reverse. No backend disagrees, so the
# message names none. The rfc9309 backend, capability_unavailable until
# ROBO-tcgppljp, canonicalizes both sides as RFC 9309 says and reads an
# escape's hex case as equal (RFC 3986 section 2.1), so it decides the
# lower-case escapes otherwise; test-rfc9309-matcher-tcgppljp.R tests it.
qp_engines <- list(google = "Googlebot", bing = "bingbot", yandex = "Yandex")

qp_decide <- function(body, paths, backend) {
  robots_evaluate_text_v1(
    body, paste0("https://example.com", paths), qp_engines[[backend]],
    backend, backend
  )$results$url_decision
}

test_that("ROBO-fuhcwaom: every backend decides the control and example", {
  for (backend in names(qp_engines)) {
    for (value in names(qp_hits)) {
      paths <- qp_hits[[value]][2:3]
      label <- paste(backend, value)
      expect_identical(
        qp_decide(paste0("User-agent: *\nDisallow: ", value, "\n"), paths,
                  backend),
        c("disallow", "allow"), label = label
      )
      expect_identical(
        qp_decide(paste0("User-agent: *\nDisallow: /\nAllow: ", value, "\n"),
                  paths, backend),
        c("allow", "disallow"), label = label
      )
    }
    # A `*` can reach a later `?`, so this path is matched, as a Disallow
    # and as an Allow under a fixture-only `Disallow: /`.
    expect_identical(
      qp_decide("User-agent: *\nDisallow: /items/*?sort=\n",
                "/items/x?a=?sort=1", backend),
      "disallow", label = backend
    )
    expect_identical(
      qp_decide("User-agent: *\nDisallow: /\nAllow: /items/*?sort=\n",
                "/items/x?a=?sort=1", backend),
      "allow", label = backend
    )
  }
})

# A lower-case escape: the paths come from the canonical value, upper-cased.
# Google and Bing upper-case the pattern too, so they decide as above; the
# package's Yandex matcher compares the pattern as written, so it matches
# neither path. The row stays.
qp_lower <- list(
  "/a%3f?q=" = c("/a%3F?q=", "/a%3F?a=1&q="),
  "/p?q=%2b" = c("/p?q=%2B", "/p?a=1&q=%2B")
)
qp_lower_decisions <- list(
  disallow = list(google = c("disallow", "allow"),
                  bing = c("disallow", "allow"),
                  yandex = c("allow", "allow")),
  allow = list(google = c("allow", "disallow"),
               bing = c("allow", "disallow"),
               yandex = c("disallow", "disallow"))
)

test_that("ROBO-fuhcwaom: a lower-case escape splits the backends", {
  for (value in names(qp_lower)) {
    paths <- qp_lower[[value]]
    d <- qp_diag(paste0("User-agent: *\nDisallow: ", value, "\n"))
    expect_identical(d$code, c("rule_lowercase_escape", qp_wild, qp_code),
                     label = value)
    expect_identical(d$message[[3L]], qp_message("q", paths[[2L]]),
                     label = value)
    for (backend in names(qp_engines)) {
      label <- paste(backend, value)
      expect_identical(
        qp_decide(paste0("User-agent: *\nDisallow: ", value, "\n"), paths,
                  backend),
        qp_lower_decisions$disallow[[backend]], label = label
      )
      expect_identical(
        qp_decide(paste0("User-agent: *\nDisallow: /\nAllow: ", value, "\n"),
                  paths, backend),
        qp_lower_decisions$allow[[backend]], label = label
      )
    }
  }
})

test_that("ROBO-fuhcwaom: a dot segment before `?` loses the control", {
  backends <- names(qp_engines)
  for (value in names(qp_dot_controls)) {
    control <- query_parameter_paths(value)$control
    got <- vapply(backends, function(backend) {
      qp_decide(paste0("User-agent: *\nDisallow: ", value, "\n"), control,
                backend)
    }, "", USE.NAMES = FALSE)
    expect_identical(got, qp_dot_controls[[value]], label = value)
  }
})

test_that("ROBO-fuhcwaom: the `&` twin in the merged rules silences the row", {
  expect_identical(
    qp_codes("User-agent: *\nDisallow: /*?page=\nDisallow: /*&page=\n"),
    qp_wild
  )
  # The twin may come first, and Allow twins Allow.
  expect_identical(
    qp_codes("User-agent: *\nAllow: /*&page=\nAllow: /*?page=\n"),
    character(0)
  )
  # Two groups naming the same crawler merge.
  expect_identical(
    qp_codes(paste0("User-agent: a\nDisallow: /*?page=\n\n",
                    "User-agent: a\nDisallow: /*&page=\n")),
    "user_agent_repeated_group"
  )
  # Every crawler the group names needs the twin.
  two <- "User-agent: Foo\nUser-agent: Bar\nDisallow: /*?q=\n\n"
  expect_identical(
    qp_lines(paste0(two, "User-agent: Foo\nDisallow: /*&q=\n")), 3L
  )
  expect_identical(
    qp_lines(paste0(two, "User-agent: Foo\nUser-agent: Bar\n",
                    "Disallow: /*&q=\n")),
    integer(0)
  )
})

# The `&` twin reaches a later parameter only with a `*` right before it:
# on google, bing and yandex, `/search&page=` beside `/search?page=` leaves
# `/search?a=1&page=1` allowed, `/search*&page=` disallows it, and
# `/*&page=` beside `/*?page=` disallows `/x?a=1&page=1`.
test_that("ROBO-fuhcwaom: a twin with no `*` before it keeps the row", {
  plain <- paste0("User-agent: *\nDisallow: /search?page=\n",
                  "Disallow: /search&page=\n")
  for (backend in names(qp_engines)) {
    expect_identical(
      qp_decide(plain, c("/search?page=1", "/search?a=1&page=1"), backend),
      c("disallow", "allow"), label = backend
    )
    expect_identical(
      qp_decide(paste0("User-agent: *\nDisallow: /search?page=\n",
                       "Disallow: /search*&page=\n"),
                "/search?a=1&page=1", backend),
      "disallow", label = backend
    )
    expect_identical(
      qp_decide("User-agent: *\nDisallow: /*?page=\nDisallow: /*&page=\n",
                "/x?a=1&page=1", backend),
      "disallow", label = backend
    )
  }
  d <- qp_diag(plain)
  expect_identical(d$code, c(qp_wild, qp_code))
  expect_identical(d$line, c(1L, 2L))
  # The row says only what the rule misses, and suggests no rewrite.
  expect_identical(d$message, c(qp_wild_message,
                                qp_message("page", "/search?a=1&page=")))
  d <- qp_diag("User-agent: *\nAllow: /p/a?q=x*\nAllow: /p/a&q=x*\n")
  expect_identical(d$message, qp_message("q", "/p/a?a=1&q=xx", "allow"))
  # A `*` right before the `?` makes the twin reach: silent, led by `*` too.
  # The `*` lead draws only the grammar note (ROBO-ktmnbirm).
  expect_identical(qp_codes("User-agent: *\nDisallow: *?q=\nDisallow: *&q=\n"),
                   c(qp_wild, "rule_star_led_pattern"))
  expect_identical(
    qp_lines("User-agent: *\nDisallow: /a*?q=\nDisallow: /a*&q=\n"),
    integer(0)
  )
})

# Both twin forms cover the later position on google, bing and yandex, as
# a Disallow and as an Allow under a fixture-only `Disallow: /`: the value
# with its first `?` written `*&`, and written `&` after a `*` that stands
# right before that `?`. Each silences the row, for every crawler the
# group names.
test_that("ROBO-fuhcwaom: either twin form covers the later position", {
  pairs <- list(
    c("/search?page=", "/search*&page=", "/search?a=1&page=1"),
    c("/*?page=", "/*&page=", "/x?a=1&page=1"),
    c("/*?page=", "/**&page=", "/x?a=1&page=1")
  )
  for (pair in pairs) {
    label <- paste(pair[[1L]], pair[[2L]])
    for (backend in names(qp_engines)) {
      expect_identical(
        qp_decide(paste0("User-agent: *\nDisallow: ", pair[[1L]],
                         "\nDisallow: ", pair[[2L]], "\n"),
                  pair[[3L]], backend),
        "disallow", label = paste(backend, label)
      )
      expect_identical(
        qp_decide(paste0("User-agent: *\nDisallow: /\nAllow: ", pair[[1L]],
                         "\nAllow: ", pair[[2L]], "\n"),
                  pair[[3L]], backend),
        "allow", label = paste(backend, label)
      )
    }
    for (type in c("Allow", "Disallow")) {
      expect_identical(
        qp_lines(paste0("User-agent: *\n", type, ": ", pair[[1L]], "\n",
                        type, ": ", pair[[2L]], "\n")),
        integer(0), label = paste(type, label)
      )
    }
  }
  # Per crawler class: Bar lacks the `*&` twin, so the row stays.
  two <- "User-agent: Foo\nUser-agent: Bar\nDisallow: /search?page=\n\n"
  expect_identical(
    qp_lines(paste0(two, "User-agent: Foo\nDisallow: /search*&page=\n")), 3L
  )
  expect_identical(
    qp_lines(paste0(two, "User-agent: Foo\nUser-agent: Bar\n",
                    "Disallow: /search*&page=\n")),
    integer(0)
  )
  # Another head or type is no twin.
  expect_identical(
    qp_lines("User-agent: *\nDisallow: /search?page=\nAllow: /search*&page=\n"),
    2L
  )
  expect_identical(
    qp_lines("User-agent: *\nDisallow: /search?page=\nDisallow: /s*&page=\n"),
    2L
  )
})

# The filler never ends on the head's last byte, so an `&` rule with the
# same head (no `*` right before the `?`, so no twin) cannot match the
# example: on every backend, every rule of the group misses it.
qp_fillers <- list(
  "/*1?q=" = "/x1?b=2&q=",
  "/*=1?q=" = "/x=1?b=2&q=",
  "/*a=1?q=" = "/xa=1?b=2&q=",
  "/*1?a=" = "/x1?b=2&a=",
  "/*b=1?a=" = "/xb=1?b=2&a=",
  "/*2?a=" = "/x2?c=3&a="
)

# A twin a NUL cuts is Google's reading only: Google reads `/*&q=`, while
# the package's Bing and Yandex matchers read the NUL and the byte after it
# as part of the rule, which then misses the later position. So it is no
# twin.
test_that("ROBO-fuhcwaom: a twin cut by a NUL keeps the row", {
  body <- c(charToRaw("User-agent: *\nDisallow: /*?q=\nDisallow: /*&q="),
            as.raw(0), charToRaw("z\n"))
  d <- qp_diag(body)
  expect_identical(d$code, c("nul_byte", "rule_cut_by_nul", qp_wild, qp_code))
  expect_identical(d$line, c(3L, 3L, 1L, 2L))
  expect_identical(d$message[[4L]], paste0(
    qp_message("q", "/x?a=1&q="),
    " This is Google's reading, which ends each line at its first NUL."
  ))
  text <- rawToChar(body[body != as.raw(0)])
  expect_identical(qp_lines(sub("&q=z", "&q=", text, fixed = TRUE)),
                   integer(0))
  # The evaluator takes text, so the raw body goes to each matcher, as in
  # test-validator-nul-reading-xuusttbp.R.
  url <- "https://example.com/x?a=1&q=1"
  expect_identical(match_google_v1(body, url, "Googlebot")$url_decision,
                   "disallow")
  expect_identical(match_bing_v1(list(body), url, "bingbot")$url_decision,
                   "allow")
  expect_identical(match_yandex_v1(list(body), url, "Yandex")$url_decision,
                   "allow")
  # A NUL in the twin's comment cuts nothing: the row stays silent.
  body <- c(charToRaw("User-agent: *\nDisallow: /*?q=\nDisallow: /*&q= #"),
            as.raw(0), charToRaw("\n"))
  expect_identical(qp_lines(body), integer(0))
})

test_that("ROBO-fuhcwaom: the example misses the `&` rule beside it", {
  for (value in names(qp_fillers)) {
    example <- qp_fillers[[value]]
    expect_identical(query_parameter_paths(value)$example, example,
                     label = value)
    twin <- sub("?", "&", value, fixed = TRUE)
    body <- paste0("User-agent: *\nDisallow: ", value, "\nDisallow: ", twin,
                   "\n")
    d <- qp_diag(body)
    name <- sub("^[^?]*[?]([^=]*)=.*$", "\\1", value)
    expect_identical(d$line[d$code == qp_code], 2L, label = value)
    expect_identical(d$message[d$code == qp_code],
                     qp_message(name, example), label = value)
    for (backend in names(qp_engines)) {
      expect_identical(qp_decide(body, example, backend), "allow",
                       label = paste(backend, value))
    }
  }
})

test_that("ROBO-fuhcwaom: anything less than the identical twin keeps it", {
  for (twin in c("/x*&page=", "/*&page=1", "/*&page=$", "/*&page",
                 "/*&Page=", "/*;page=")) {
    expect_identical(
      qp_lines(paste0("User-agent: *\nDisallow: /*?page=\nDisallow: ",
                      twin, "\n")),
      2L, label = twin
    )
  }
  # Another type is not a twin.
  expect_identical(
    qp_lines("User-agent: *\nDisallow: /*?page=\nAllow: /*&page=\n"), 2L
  )
  # `*` and named crawlers are kept apart, both ways.
  expect_identical(
    qp_lines(paste0("User-agent: *\nDisallow: /*&q=\n\n",
                    "User-agent: Foo\nDisallow: /*?q=\n")),
    5L
  )
  expect_identical(
    qp_lines(paste0("User-agent: Foo\nDisallow: /*&q=\n\n",
                    "User-agent: *\nDisallow: /*?q=\n")),
    5L
  )
})

# Groups merge on the whole User-agent value: Google's matcher cuts
# `Foo/1.0` to `Foo` and merges the groups, so there the twin covers the
# URL, but a matcher that compares the whole value keeps them apart.
test_that("ROBO-fuhcwaom: a twin only Google's cut supplies keeps the row", {
  d <- qp_diag(paste0("User-agent: Foo/1.0\nDisallow: /*?q=\n\n",
                      "User-agent: Foo\nDisallow: /*&q=\n"))
  expect_identical(d$line[d$code == qp_code], 2L)
  expect_identical(
    qp_lines(paste0("User-agent: Foo/1.0\nDisallow: /*?q=\n\n",
                    "User-agent: foo/1.0\nDisallow: /*&q=\n")),
    integer(0)
  )
  # The split on the backends, for a crawler each evaluates: Google merges
  # the groups and disallows both paths, and so does Bing, where
  # `bingbot/1.0` selects bingbot's group (rule B2, ROBO-mtjcdmjm); Yandex
  # reads the plain group alone, so its `&` rule disallows only the later
  # position.
  paths <- c("/x?q=1", "/x?b=2&q=1")
  for (backend in names(qp_engines)) {
    token <- qp_engines[[backend]]
    body <- sprintf(paste0("User-agent: %s/1.0\nDisallow: /*?q=\n\n",
                           "User-agent: %s\nDisallow: /*&q=\n"), token, token)
    expected <- if (backend %in% c("google", "bing")) {
      c("disallow", "disallow")
    } else {
      c("allow", "disallow")
    }
    expect_identical(qp_decide(body, paths, backend), expected,
                     label = backend)
  }
  # A bingbot value Bing reads through rule B2 merges with bingbot's group
  # in the validator too, so the twin covers it and there is no row. A `.`
  # is no B2 suffix: Bing keeps `bingbot.1` apart and the row stays.
  for (agent in c("bingbot/1.0", "bingbot spider", "bingbot*")) {
    expect_identical(
      qp_lines(paste0("User-agent: ", agent, "\nDisallow: /*?q=\n\n",
                      "User-agent: bingbot\nDisallow: /*&q=\n")),
      integer(0), label = agent
    )
  }
  expect_identical(
    qp_lines(paste0("User-agent: bingbot.1\nDisallow: /*?q=\n\n",
                    "User-agent: bingbot\nDisallow: /*&q=\n")),
    2L
  )
  expect_identical(
    qp_decide(paste0("User-agent: bingbot.1\nDisallow: /*?q=\n\n",
                     "User-agent: bingbot\nDisallow: /*&q=\n"),
              paths, "bing"),
    c("allow", "disallow")
  )
})

test_that("ROBO-fuhcwaom: a lower-case-escape twin line gets no row", {
  d <- qp_diag("User-agent: *\nDisallow: /p?q=%2b\nDisallow: /p?q=%2B\n")
  expect_identical(d$code, c("rule_lowercase_escape_twin", qp_wild, qp_code))
  expect_identical(d$line, c(2L, 1L, 3L))
  expect_identical(d$message[[3L]], qp_message("q", "/p?a=1&q=%2B"))
  # Its canonical value is upper-cased, so an `&` twin written in upper case
  # silences it.
  expect_identical(
    qp_codes("User-agent: *\nDisallow: /p*?q=%2b\nDisallow: /p*&q=%2B\n"),
    c("rule_lowercase_escape", qp_wild)
  )
  # Alone, the line keeps the row, and the example shows the escape in
  # upper case.
  d <- qp_diag("User-agent: *\nDisallow: /p?q=%2b\n")
  expect_identical(d$code, c("rule_lowercase_escape", qp_wild, qp_code))
  expect_identical(d$message[[3L]], qp_message("q", "/p?a=1&q=%2B"))
})

test_that("ROBO-fuhcwaom: the row coexists with duplicate_rule", {
  d <- qp_diag("User-agent: *\nDisallow: /*?q=\nDisallow: /*?q=\n")
  expect_identical(d$code, c(qp_wild, "duplicate_rule", qp_code, qp_code))
  expect_identical(d$line, c(1L, 3L, 2L, 3L))
  expect_false(anyDuplicated(paste(d$line, d$message)) > 0L)
})

test_that("ROBO-fuhcwaom: edge inputs", {
  # A NUL on another rule line: the message says it is Google's reading.
  body <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0),
            charToRaw("b\nDisallow: /search?page=\n"))
  d <- qp_diag(body)
  expect_identical(d$code, c("nul_byte", "rule_cut_by_nul", qp_wild, qp_code))
  expect_identical(d$message[[4L]], paste0(
    qp_message("page", "/search?a=1&page="),
    " This is Google's reading, which ends each line at its first NUL."
  ))
  # A non-ASCII parameter name is escaped, so it is outside the name class.
  body <- c(charToRaw("User-agent: *\nDisallow: /p?"), as.raw(c(0xc3, 0xa9)),
            charToRaw("=1\n"))
  expect_identical(qp_codes(body), qp_wild)
  # A control byte in the suffix is shown escaped, as raw_text is.
  body <- c(charToRaw("User-agent: *\nDisallow: /p?q="), as.raw(1),
            charToRaw("\n"))
  d <- qp_diag(body)
  expect_identical(d$code, c("rule_control_character", qp_wild, qp_code))
  expect_identical(d$message[[3L]], qp_message("q", "/p?a=1&q=\\x01"))
  # Rules before any User-agent belong to no group, and a group under an
  # empty User-agent line names no crawler class: neither gets a row.
  expect_identical(qp_codes("Disallow: /search?page=\n"),
                   c("rule_without_user_agent", "missing_user_agent"))
  expect_identical(qp_lines("User-agent:\nDisallow: /*?q=\n"), integer(0))
  # Without a `*` before the `?` too, where no twin could silence it.
  expect_identical(qp_lines("User-agent:\nDisallow: /search?page=\n"),
                   integer(0))
  expect_identical(
    qp_lines(paste0("User-agent:\nDisallow: /*?q=\n\n",
                    "User-agent: *\nDisallow: /*?q=\n")),
    5L
  )
  # No candidate: the check returns before it builds the uncut expander.
  local({
    local_mocked_bindings(validation_token_expander = function(...) {
      stop("expander built")
    })
    found <- query_parameter_position_diagnostics(
      qp_parsed_groups("User-agent: *\nDisallow: /p\n")
    )
    expect_identical(nrow(found), 0L)
    expect_named(found, c("line", "type", "message"))
  })
  # No candidate: the helpers return empty vectors.
  groups <- qp_parsed_groups("User-agent: *\nDisallow: /p\n")
  expect_identical(query_parameter_kept(groups, integer()), logical(0))
  expect_identical(
    query_parameter_message(character(), query_parameter_paths(character())),
    character(0)
  )
})

# The name, the text before the `?` and the text after the `=` are each
# shown up to 40 bytes (36 and "..."), as ai_training_name() elides.
test_that("ROBO-fuhcwaom: the quoted example is capped", {
  long <- paste0("/", strrep("a", 8000L), "?q=", strrep("b", 8996L))
  expect_identical(nchar(long), 17000L)
  d <- qp_diag(paste0("User-agent: *\nDisallow: ", long, "\n"))
  expect_identical(d$code, c("line_too_long", qp_wild, qp_code))
  example <- paste0("/", strrep("a", 35L), "...?a=1&q=", strrep("b", 36L),
                    "...")
  expect_identical(d$message[[3L]], qp_message("q", example))
  expect_lt(nchar(d$message[[3L]]), 300L)
  # A long name is elided too, in the `?name=` run as in the example.
  name <- strrep("n", 9000L)
  d <- qp_diag(paste0("User-agent: *\nDisallow: /p?", name, "=1\n"))
  shown <- paste0(strrep("n", 36L), "...")
  expect_identical(d$code, c(qp_wild, qp_code))
  expect_identical(d$message,
                   c(qp_wild_message,
                     qp_message(shown, paste0("/p?a=1&", shown, "=1"))))
  # The cut never splits an escape: a `%` at the 36th or 35th byte goes
  # with its escape; one at the 34th keeps it whole.
  expect_identical(
    query_parameter_cap(paste0(strrep("a", c(35L, 34L, 33L)), "%2F",
                               strrep("b", 10L)), 40L),
    c(paste0(strrep("a", 35L), "..."), paste0(strrep("a", 34L), "..."),
      paste0(strrep("a", 33L), "%2F..."))
  )
  expect_identical(query_parameter_cap(strrep("a", 40L), 40L),
                   strrep("a", 40L))
  part <- paste0(strrep("a", 34L), "%2F", strrep("b", 10L))
  d <- qp_diag(paste0("User-agent: *\nDisallow: /", part, "?q=", part, "\n"))
  expect_identical(d$message, c(qp_wild_message, qp_message("q", paste0(
    "/", strrep("a", 34L), "...?a=1&q=", strrep("a", 34L), "..."
  ))))
})

test_that("ROBO-fuhcwaom: a body cut at max_bytes is not checked", {
  body <- charToRaw(paste0(
    "User-agent: *\nDisallow: /search?page=\n",
    "Disallow: /later-", strrep("x", 200L), "\n"
  ))[seq_len(60L)]
  x <- validate_document_bytes(
    body, "s", "supplied", max_bytes = 60L, body_truncated = TRUE
  )
  # The crawl-not-index note reads a cut body too (ROBO-jnnnkyat).
  expect_identical(x$diagnostics$code,
                   c("rule_query_crawl_not_index", "body_truncated"))
  # The same bytes, not marked cut, get the row.
  x <- validate_document_bytes(body, "s", "supplied")
  expect_identical(x$diagnostics$line[x$diagnostics$code == qp_code], 2L)
})

# Best of five runs, so a loaded machine cannot fail the ratio
# (test-cut-note-zqyqbudf.R).
qp_time <- function(body) {
  min(vapply(1:5, function(i) {
    system.time(robots_validate_text(body))[["elapsed"]]
  }, 0))
}

# `n` candidates over two groups naming two crawlers each; every other rule
# has its `&` twin, so the scan, the twin lookup and the witness all run.
qp_rules <- function(n) {
  half <- seq_len(n %/% 2L)
  rules <- paste0(
    "Disallow: /p", half, "?q=\n", "Disallow: /t", half, "*?q=\n",
    "Disallow: /t", half, "*&q=\n", collapse = ""
  )
  paste0("User-agent: Foo\nUser-agent: Bar\n", rules,
         "\nUser-agent: Foo\nUser-agent: Baz\n", rules)
}

# The check alone on a parsed body, 10 calls per run: the rest of the
# validator costs far more and would hide the check's growth.
qp_time_check <- function(body) {
  groups <- qp_parsed_groups(body)
  min(vapply(1:5, function(i) {
    system.time(for (k in 1:10) {
      query_parameter_position_diagnostics(groups)
    })[["elapsed"]]
  }, 0))
}

test_that("ROBO-fuhcwaom: the check is linear in the rules (ROBO-dbvmxcfw)", {
  skip_on_cran()
  expect_length(qp_lines(qp_rules(4L)), 4L)
  expect_identical(
    nrow(query_parameter_position_diagnostics(
      qp_parsed_groups(qp_rules(1000L))
    )),
    1000L
  )
  skip_timing_tier()
  small <- qp_time_check(qp_rules(1000L))
  large <- qp_time_check(qp_rules(4000L))
  expect_lt(large, 8 * max(small, 0.05))
  # The whole validator too, on the same bodies.
  small <- qp_time(qp_rules(500L))
  large <- qp_time(qp_rules(2000L))
  expect_lt(large, 8 * max(small, 0.05))
})

# The ticket's shape (ROBO-jblqcvra): `n` rules in one group naming n/10
# crawlers, each crawler with a group of its own, so every rule crosses n/10
# crawler classes. `twins = "none"` gives `Disallow: /pI?q=` rules, n rows.
# "same" adds each one's `*&` twin (`/pI*&q=`) to the big group, and
# "starsame" writes the rules `/pI*?q=` with their `&` twin `/pI*&q=` there;
# both silence every row, so neither has one. The twin sits in other groups
# only in the last two (ROBO-rmlnkayd): "other" puts every `*&` twin in a
# second group naming the same n/10 crawlers, which silences every row, and
# "own" puts rule I's twin in the own group of crawler ((I - 1) mod n/10) + 1,
# which covers one class of the n/10, so every row stays; "ownall" is "own"
# with n crawlers, each holding one twin. "pairs" is another
# shape: n groups `User-agent: AI` holding `/*?q=` and n groups
# `User-agent: BI` holding its twin `/*&q=`, so n groups share one set of n
# holders, none naming their crawler, and every row stays.
qp_crawlers <- function(n, twins = "none") {
  if (twins == "pairs") {
    return(paste0(
      paste0("User-agent: A", seq_len(n), "\nDisallow: /*?q=\n\n",
             collapse = ""),
      paste0("User-agent: B", seq_len(n), "\nDisallow: /*&q=\n\n",
             collapse = "")
    ))
  }
  m <- if (twins == "ownall") n else n %/% 10L
  if (twins == "ownall") twins <- "own"
  id <- seq_len(n)
  bots <- paste0("User-agent: Bot", seq_len(m), "\n", collapse = "")
  cand <- if (twins == "starsame") "*?" else "?"
  twin <- paste0("Disallow: /p", id, "*&q=\n")
  same <- if (twins %in% c("same", "starsame")) paste(twin, collapse = "")
  other <- if (twins == "other") paste0("\n", bots, paste(twin, collapse = ""))
  own <- rep("", m)
  if (twins == "own") {
    own <- vapply(split(twin, factor((id - 1L) %% m + 1L, seq_len(m))),
                  paste, "", collapse = "")
  }
  paste0(
    bots,
    paste0("Disallow: /p", id, cand, "q=\n", collapse = ""),
    same,
    other,
    paste0("\nUser-agent: Bot", seq_len(m), "\nDisallow: /z\n", own,
           collapse = "")
  )
}

# Timing (helper-timing-guard.R): the 8x input's bound is 8^1.3, about 14.9.
# A run fails once r > (14.9 - 8) / (8^2 - 14.9) = 0.141 at its small size,
# r being the quadratic cost over the linear one there. r grows with n, so at
# n = 300 the figure in the helper's terms is 0.141 * 1000 / 300 = 0.47, under
# the old guards' 0.5. The small run takes 0.08 to 0.13 s over its 100 calls,
# above twice the 0.01 s floor; "other" and "own" take 0.4 to 0.6 s under
# peer load and run 7.0x and 7.3x. Crossing every candidate with every class,
# as before ROBO-rmlnkayd, ran them 143x and 98x. "ownall" and "pairs" take
# 0.16 s and 0.16 s over 20 calls and run 8.6x and 8.5x; looking up every
# class of a group whose holders name fewer runs "ownall" 117x, and crossing
# each candidate group with each holder ran "pairs" 98x.
test_that("ROBO-jblqcvra: the check is linear in the crawler classes", {
  skip_on_cran()
  small_n <- 300L
  # "other", "own", "ownall" and "pairs" hold the twin in other groups only
  # (ROBO-rmlnkayd).
  shapes <- c("none", "same", "starsame", "other", "own", "ownall", "pairs")
  for (twins in shapes) {
    expect_identical(
      nrow(query_parameter_position_diagnostics(
        qp_parsed_groups(qp_crawlers(small_n, twins))
      )),
      if (twins %in% c("none", "own", "ownall", "pairs")) small_n else 0L
    )
  }
  skip_timing_tier()
  for (twins in shapes) {
    small <- qp_parsed_groups(qp_crawlers(small_n, twins))
    large <- qp_parsed_groups(qp_crawlers(8L * small_n, twins))
    # 100 calls a run, 20 on the costlier last two, so the small run clears
    # the timing floor.
    calls <- if (twins %in% c("ownall", "pairs")) 20L else 100L
    expect_linear_time(
      function() for (i in seq_len(calls)) {
        query_parameter_position_diagnostics(small)
      },
      function() for (i in seq_len(calls)) {
        query_parameter_position_diagnostics(large)
      },
      label = sprintf("the crawler shape, twins %s", twins), ratio = 8
    )
  }
})

# A twin in other groups only (ROBO-rmlnkayd): the rows of each shape.
test_that("ROBO-rmlnkayd: a twin in other groups decides every class", {
  for (n in c(20L, 300L)) {
    expect_identical(
      nrow(query_parameter_position_diagnostics(
        qp_parsed_groups(qp_crawlers(n, "other"))
      )),
      0L
    )
    # The n candidates follow the n/10 User-agent lines.
    expect_identical(
      query_parameter_position_diagnostics(
        qp_parsed_groups(qp_crawlers(n, "own"))
      )$line,
      n %/% 10L + seq_len(n)
    )
  }
  expect_identical(qp_lines(qp_crawlers(20L, "own")), 2L + seq_len(20L))
  expect_length(qp_lines(qp_crawlers(20L, "other")), 0L)
  # Two groups, each holding a twin for one of the two classes, cover both
  # between them; one of them alone leaves the row, as a holder naming no
  # class or only `*` does.
  pair <- "User-agent: A\nUser-agent: B\nDisallow: /*?q=\n"
  expect_identical(
    qp_lines(paste0(pair, "\nUser-agent: A\nDisallow: /*&q=\n",
                    "\nUser-agent: B\nDisallow: /**&q=\n")),
    integer(0)
  )
  for (holder in c("A", "", "*")) {
    expect_identical(
      qp_lines(paste0(pair, "\nUser-agent: ", holder,
                      "\nDisallow: /*&q=\nDisallow: /**&q=\n")),
      3L, label = holder
    )
  }
  # Candidates sharing a group and their holders share the answer; another
  # group with the same holder is decided on its own classes.
  expect_identical(
    qp_lines(paste0(pair, "Disallow: /*?q=\n\nUser-agent: A\nDisallow: /*?q=\n",
                    "\nUser-agent: A\nDisallow: /*&q=\n")),
    3:4
  )
  # Two holders naming more classes than the group, A in one and B in the
  # other, cover both of its classes: each class is looked up in the set.
  spread <- paste0(
    pair, "\nUser-agent: A\nUser-agent: C\nUser-agent: D\nDisallow: /*&q=\n",
    "\nUser-agent: B\nUser-agent: E\nUser-agent: F\nDisallow: /*&q=\n",
    "\nUser-agent: C\nDisallow: /z\n\nUser-agent: E\nDisallow: /z\n"
  )
  expect_identical(qp_lines(spread), integer(0))
  # Without B's holder, the set still names three classes, but not B.
  expect_identical(
    qp_lines(sub("User-agent: B\nUser-agent: E", "User-agent: G\nUser-agent: E",
                 spread, fixed = TRUE)),
    3L
  )
  # The pairs shape: each crawler is named by its own group alone; when the
  # holders name the candidates' crawlers too, every row goes.
  expect_identical(qp_lines(qp_crawlers(5L, "pairs")), 2L + 3L * 0:4)
  covered <- paste0(
    paste0("User-agent: A", 1:5, "\nDisallow: /*?q=\n\n", collapse = ""),
    paste0("User-agent: A", 1:5, "\nUser-agent: Z", 1:5,
           "\nDisallow: /*&q=\n\n", collapse = "")
  )
  expect_identical(qp_lines(covered), integer(0))
})

# One rule whose prefix and suffix carry the length, inside the 16,663-byte
# line buffer; the check alone, 20 calls per run so a cost that grows with
# the value clears the floor.
qp_value <- function(n) {
  paste0("/", strrep("ab", n), "?q=", strrep("*c", n))
}

qp_time_value <- function(value) {
  groups <- qp_parsed_groups(paste0("User-agent: *\nDisallow: ", value, "\n"))
  expect_identical(nrow(query_parameter_position_diagnostics(groups)), 1L)
  min(vapply(1:5, function(i) {
    system.time(for (k in 1:20) {
      query_parameter_position_diagnostics(groups)
    })[["elapsed"]]
  }, 0))
}

test_that("ROBO-fuhcwaom: the check is linear in the value's length", {
  skip_on_cran()
  long <- qp_parsed_groups(paste0("User-agent: *\nDisallow: ",
                                  qp_value(4000L), "\n"))
  expect_identical(nrow(query_parameter_position_diagnostics(long)), 1L)
  skip_timing_tier()
  short <- qp_time_value(qp_value(1000L))
  long <- qp_time_value(qp_value(4000L))
  expect_lt(long, 8 * max(short, 0.05))
})
