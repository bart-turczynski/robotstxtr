# robots.txt acquisition through ssrfr (ROBO-jbralthm; the architecture
# review's candidate 4, ROBO-tlvrxtvb).
#
# This module is the only caller of ssrfr. robots_fetch(),
# robots_validate_url(), allowed_by_robots_url(), robots_evaluate_url_v1()
# and robots_compare_fetches() all reach it through acquire_robots(), which
# returns the make_source_result() shape the rest of the package reads. It
# owns four things:
#
# 1. The policy: one ssrf_policy() for every origin of a call, built by
#    acquire_policy(). It is a plain value that depends on the call's settings
#    alone. What belongs to one chain (its clock, its hop count) is in the
#    chain's own bindings.
# 2. The hop loop: prepare, fetch, then robotstxtr's own redirect rules (a
#    missing Location, the loop check, the redirect budget, a Location
#    with an empty authority) and classify_status() on the final response.
# 3. The translation tables, as data: ssrfr's refusal codes to robotstxtr's
#    (fetch_outcome, terminal_redirect_reason, safety_block_reason), and its
#    failure causes to transport_error_kind. A test walks
#    ssrf_vocabulary("reason_codes") and ssrf_vocabulary("causes") in full, so
#    a code ssrfr adds fails a test instead of falling through.
# 4. ssrfr's misuse errors, which become a robotstxtr error class.
#
# An optional request budget (robots_compare_fetches()'s `max_requests`,
# ROBO-syoccfej) is checked before every hop is prepared, redirect hops
# included, by acquire_within_budget(), and spent by acquire_fetch_budgeted().
# Without one, every caller behaves as before.
#
# ssrfr resolves a name once and pins the connection to the validated
# addresses, so the guard covers what is dialed, not only what is spelled.
# robotstxtr keeps translating ssrfr's refusals into its own published reason
# codes (design/engine-profiles.md section 2).

# --- The ssrfr boundary -------------------------------------------------------

# The two ssrfr primitives, called through these wrappers only. They are the
# seam the tests replace with a fake (tests/testthat/helper-fake-ssrfr.R), so a
# test drives the hop loop with scripted responses and no network.
acquire_prepare_hop <- function(url, policy, request = NULL, from = NULL) {
  ssrfr::ssrf_prepare_hop(url, policy, request = request, from = from)
}

acquire_fetch <- function(binding) {
  ssrfr::ssrf_fetch(binding)
}

# The optional request budget: NULL, or an environment whose `remaining`
# counts the requests left, shared by every chain of one audit call.
#
# Every hop is prepared through acquire_within_budget() and fetched through
# acquire_fetch_budgeted(), so the budget is checked before each hop is
# prepared, which is before its request and before any name lookup: an
# exhausted budget causes no network activity at all. `expr`, the prepare
# call, is evaluated only when a request is left; otherwise the result is an
# outcome of class `robotstxtr_budget_exhausted`, which
# acquire_outcome_result() turns into the audit-only `budget_exhausted`.
acquire_within_budget <- function(budget, expr) {
  if (!is.null(budget) && budget$remaining < 1L) {
    return(structure(list(), class = "robotstxtr_budget_exhausted"))
  }
  expr
}

# One fetch, spending one request of the budget (checked when its hop was
# prepared).
acquire_fetch_budgeted <- function(binding, budget = NULL, capture = NULL) {
  if (!is.null(budget)) {
    budget$remaining <- budget$remaining - 1L
  }
  if (!is.null(capture)) {
    return(capture_fetch(capture, binding))
  }
  acquire_call(acquire_fetch(binding))
}

# Run one ssrfr call, turning a misuse error (class `ssrfr_error`) into a
# robotstxtr error. Arguments are validated before they reach ssrfr, so this
# signals a defect in this module rather than bad caller input. ssrfr's own
# text could quote a URL, so the message leaves it out (#83): it is the
# error's `detail`, and with private capture on it is dropped.
acquire_call <- function(expr, private = FALSE) {
  tryCatch(expr, ssrfr_error = function(e) {
    message <- "ssrfr refused the acquisition request."
    if (private) {
      robots_abort(message, "robotstxtr_acquisition_error")
    }
    robots_abort(
      paste(message, "Its own message is in the error's `detail` field."),
      "robotstxtr_acquisition_error",
      detail = conditionMessage(e)
    )
  })
}

# --- Policy -------------------------------------------------------------------

# Redirects followed per origin by default. PRD 6.4 and RFC 9309 section
# 2.3.1.2: at least five consecutive redirects. The caller's `redirect_limit`
# replaces it.
acquire_redirect_limit <- 5L

# The default connect timeout in seconds, never more than the total. The
# caller's `connect_timeout` replaces it.
acquire_connect_timeout <- 3

# `timeout` as the chain's budget: whole seconds, rounded up.
acquire_total_timeout <- function(timeout) {
  max(1, ceiling(timeout))
}

# The response header limits per hop (acquire_policy()).
acquire_max_header_bytes <- 65536L
acquire_max_header_fields <- 256L

# The policy for the chains of one call, from its fetch settings
# (R/fetch-settings.R), checked to be complete first. ssrfr checks each of the
# 65,535 ports one by one, which takes far longer than the rest of a fetch on
# this side, so a caller with several origins builds it once (#269).
#
# - `max_redirects` is the budget plus one, so the first 3xx past the budget
#   (the sixth by default) comes back as a response and robotstxtr records it
#   as `over_budget` with its Location, instead of as ssrfr's
#   "redirect-limit" refusal, which carries none.
# - `total_timeout` is chain-scoped in ssrfr: fixed by the first hop and
#   inherited through `from`, which is one origin's chain. A fractional
#   `timeout` is rounded up to whole seconds.
# - ssrfr sets no upper bound on `redirect_limit` or `connect_timeout`; it
#   caps each connection attempt at what is left of the total.
# - `allow_ports = 1:65535` keeps the any-port behavior robotstxtr has always
#   had; port 0 is still refused as "port".
# - The response header may take 64 KiB and 256 fields, four and two times
#   ssrfr's defaults: large news and CDN sites send 20 KB of header, and a
#   header over its limit is a `network_error` with no status.
# - `truncate_body = TRUE`: a 2xx body over `max_bytes` comes back as its
#   first `max_bytes` decoded bytes, marked truncated, instead of failing.
#   RFC 9309 section 2.5 lets a crawler parse that prefix (ROBO-ldpahknv).
#   Any other status over the limit still fails, with no body.
# - `fetch_allow_ranges`, the validated CIDR ranges the caller lists
#   (validate_fetch_allow_ranges()), becomes ssrfr's `allow_ranges` at either
#   safety level: those ranges, and nothing else, are reopened. The metadata
#   host names never are (ADR 0001 section 6, ROBO-bamcjvwn). No other
#   setting reopens an address.
# - `safety_level = "crawler"` sets `allow_downgrade = TRUE`: an https to http
#   redirect is an ordinary hop within the budget, as public crawlers follow
#   it (ADR 0001 section 3, ROBO-lwdxzdhw). Every other ssrfr check still
#   applies. Under "strict" the downgrade stays refused.
acquire_policy <- function(settings) {
  check_fetch_settings(settings)
  args <- list(
    allow_ports = 1:65535,
    # A double sum: `redirect_limit` may be the largest integer.
    max_redirects = settings[["redirect_limit"]] + 1,
    connect_timeout = settings[["connect_timeout"]],
    total_timeout = acquire_total_timeout(settings[["timeout"]]),
    max_response_size = settings[["max_bytes"]],
    max_header_bytes = acquire_max_header_bytes,
    max_header_fields = acquire_max_header_fields,
    # Marked, so curl sends its bytes as written in a C session too (#119).
    user_agent = url_native_as_utf8_v1(settings[["fetch_user_agent"]]),
    truncate_body = TRUE,
    allow_downgrade = identical(settings[["safety_level"]], "crawler")
  )
  if (length(settings[["fetch_allow_ranges"]]) > 0L) {
    args$allow_ranges <- unname(settings[["fetch_allow_ranges"]])
  }
  acquire_call(do.call(ssrfr::ssrf_policy, args))
}

# --- Results ------------------------------------------------------------------

# The result for a refusal (`x` of class `ssrfr_refusal`). `redirect` is the
# 3xx context when the refused hop is a redirect target: a list of the
# response `status` and its `location`, or NULL on the first hop.
# `redirect_limit` is the chain's budget, for the message.
acquire_refusal_result <- function(x, redirect_count, redirect_hops,
                                   redirect = NULL, redirect_limit) {
  row <- acquire_refusal_row(x$code)
  if (is.null(redirect)) {
    outcome <- row$fetch_outcome
    terminal <- row$terminal_redirect_reason
  } else {
    outcome <- row$redirect_fetch_outcome
    terminal <- row$redirect_terminal_redirect_reason
  }
  # A refusal the redirect itself causes (its scheme, its downgrade, the
  # budget) ends the chain at the 3xx, which the result records with its
  # Location. A refused target address ends it one hop further on, as a
  # redirect that was followed and then blocked.
  at_redirect <- !is.null(redirect) && terminal != "none"
  if (!is.null(redirect) && !at_redirect) {
    redirect_count <- redirect_count + 1L
  }
  make_source_result(
    outcome, NULL, NULL, redirect_count, NULL,
    acquire_refusal_message(x$code, terminal, redirect_limit),
    redirect_hops = redirect_hops,
    terminal_redirect_reason = terminal,
    location_header = if (at_redirect) redirect$location else NA_character_,
    safety_block_reason = row$safety_block_reason,
    final_http_status = if (at_redirect) redirect$status else NULL
  )
}

# The over-budget message names the limit that applied. The default's text is
# fixed: callers have read it since the limit was a constant.
acquire_over_budget_message <- function(redirect_limit) {
  if (redirect_limit == acquire_redirect_limit) {
    return("Exceeded the maximum of five redirects.")
  }
  sprintf(
    "Exceeded the maximum of %d redirect%s (redirect_limit).",
    as.integer(redirect_limit), if (redirect_limit == 1) "" else "s"
  )
}

acquire_refusal_message <- function(code, terminal, redirect_limit) {
  switch(terminal,
    non_http_target = "Redirect to a non-HTTP(S) target.",
    downgrade = "Rejected an HTTPS-to-HTTP downgrade redirect.",
    over_budget = acquire_over_budget_message(redirect_limit),
    sprintf("Blocked by SSRF guard (%s).", code)
  )
}

# The result for a failure (`x` of class `ssrfr_failure`).
#
# A 4xx or 5xx that ssrfr failed for its body alone (acquire_body_checks) is
# classified by its status, as classify_status() says, as if the body had been
# fine: that body is never read anyway, and a 404 must not pass for an
# unreachable host (RFC 9309 sections 2.3.1.3 and 2.3.1.4).
#
# A 2xx body over `max_bytes` is not a failure: the policy's `truncate_body`
# returns its prefix as a response (acquire_final_result()). Of the other
# decoded bodies over `max_bytes`, a 3xx (ssrfr records no Location for it, so
# it cannot be followed), an unknown status, and a 2xx whose status libcurl and
# the status line disagree on are `body_too_large`, keeping the final status
# and URL; ssrfr returns none of that body, so nothing is stored. A 2xx or 3xx
# body that ssrfr could not unpack is a `network_error`.
#
# A completed 3xx with multiple Location fields has no usable target.
# ssrfr can also report check "location" and a 3xx status when libcurl
# stopped at the second field. In that case ssrfr has no field count and
# the interrupted transfer remains a `network_error`.
acquire_failure_result <- function(x, binding, redirect_count, redirect_hops,
                                   max_bytes) {
  repeated <- acquire_repeated_location_status(x, binding)
  if (!is.null(repeated)) {
    return(acquire_no_location_result(
      binding$url, as.integer(repeated), redirect_count, redirect_hops
    ))
  }
  row <- acquire_cause_row(x$cause, x$detail$check)
  status <- acquire_failure_status(x, binding)
  if (!is.null(status) && status >= 400L &&
        isTRUE(x$detail$check %in% acquire_body_checks)) {
    return(make_source_result(
      classify_status(as.integer(status)), status, binding$url,
      redirect_count, NULL, NA_character_,
      redirect_hops = redirect_hops
    ))
  }
  if (identical(row$fetch_outcome, "body_too_large")) {
    return(acquire_too_large_result(
      x, status, binding$url, redirect_count, redirect_hops, max_bytes
    ))
  }
  make_source_result(
    row$fetch_outcome, NULL, NULL, redirect_count, NULL,
    sprintf("Fetch failed (%s).", x$cause),
    redirect_hops = redirect_hops,
    transport_error_kind = row$fetch_outcome,
    error_class = row$error_class
  )
}

# The checks (`detail$check`) ssrfr makes on a body once the response's header
# is whole and within its limits: the size decoded and as sent, the content
# coding, and the unpacking itself.
acquire_body_checks <- c("decoded-bytes", "compressed-bytes", "content-coding",
                         "unpack-error")

# The final response's status as a failure carries it, or NULL.
acquire_failure_status <- function(x, binding) {
  if (is.null(x$detail$status)) binding$state$status else x$detail$status
}

# The status of a completed 3xx that failed for its several Location fields,
# or NULL for any other failure.
acquire_repeated_location_status <- function(x, binding) {
  if (!identical(x$cause, "protocol-error") ||
        !identical(x$detail$check, "location") ||
        !isTRUE(binding$state$location_count > 1L)) {
    return(NULL)
  }
  status <- binding$state$status
  if (!is.null(status) && status >= 300L && status <= 399L) status
}

# The result for a decoded body over `max_bytes` that ssrfr failed, unless the
# status decides alone.
acquire_too_large_result <- function(x, status, url, redirect_count,
                                     redirect_hops, max_bytes) {
  make_source_result(
    "body_too_large", status, url, redirect_count, NULL,
    sprintf(
      "Decoded response body exceeded the %d-byte limit (max_bytes).",
      max_bytes
    ),
    redirect_hops = redirect_hops,
    observed_bytes = acquire_observed_bytes(x$detail$observed_bytes),
    termination_reason = "ceiling"
  )
}

# A refusal or failure from ssrfr, as a result. `binding` is the hop that was
# being fetched, NULL when the outcome came from preparing a hop.
acquire_outcome_result <- function(x, binding, redirect_count, redirect_hops,
                                   max_bytes, redirect = NULL, redirect_limit) {
  if (inherits(x, "robotstxtr_budget_exhausted")) {
    return(make_source_result(
      "budget_exhausted", NULL, NULL, redirect_count, NULL,
      "The request budget (`max_requests`) ran out before this request.",
      redirect_hops = redirect_hops
    ))
  }
  if (inherits(x, "ssrfr_refusal")) {
    if (identical(x$code, "redirect-limit")) {
      redirect <- list(
        status = binding$state$status, location = NA_character_
      )
    }
    return(acquire_refusal_result(
      x, redirect_count, redirect_hops, redirect, redirect_limit
    ))
  }
  if (inherits(x, "ssrfr_failure")) {
    if (!is.null(redirect)) {
      redirect_count <- redirect_count + 1L
    }
    return(acquire_failure_result(
      x, binding, redirect_count, redirect_hops, max_bytes
    ))
  }
  robots_abort(
    "ssrfr returned an outcome of an unknown class.",
    "robotstxtr_acquisition_invariant"
  )
}

# The URL a Location points at, for the redirect-hop log only. ssrfr decides
# where the next hop goes; this is the same WHATWG resolution, kept so a hop
# that is not followed (the budget, a refusal) still names its target.
acquire_location_target <- function(location, base) {
  target <- catch_error(
    rurl::resolve_url(
      location, base, url_standard = "whatwg", output = "serialized"
    ),
    function(e) NA_character_
  )
  if (length(target) != 1L || is.na(target) || !nzchar(target)) {
    return(NULL)
  }
  target
}

acquire_followable <- function(status) {
  status %in% c(301L, 302L, 303L, 307L, 308L)
}

# A 3xx from `url` that names no target: not a followable status, an empty
# Location, or several Location fields.
acquire_no_location_result <- function(url, status, redirect_count,
                                       redirect_hops) {
  redirect_hops[[length(redirect_hops) + 1L]] <- list(
    from_url = url, status = status, location_target = NA_character_
  )
  make_source_result(
    "redirect_error", NULL, NULL, redirect_count, NULL,
    sprintf("HTTP %d redirect without a usable Location header.", status),
    redirect_hops = redirect_hops,
    terminal_redirect_reason = "no_location",
    final_http_status = status
  )
}

# Whether a Location names an empty authority followed by a path:
# `https:///host/x`, `http:///host/x` or the scheme-relative `///host/x`, with
# `\` read as `/`. An http or https URI with an empty host is invalid (RFC
# 9110 section 4.2.1), but the WHATWG URL Standard skips the extra slashes of
# a special URL and reads the host from the path, so ssrfr would request
# `https://host/x`. Googlebot did not follow such a redirect and crawled the
# host as if it had no robots.txt (design/sitemap-url-crawler-readings.md,
# "Empty-authority robots.txt redirect", 2026-12-11).
#
# Tab, LF and CR are removed and leading C0 controls and spaces stripped
# first, as WHATWG does and as empty_authority() does. Only http, https and
# scheme-relative Locations are read (the chain is http or https, so the last
# inherits one), so another scheme stays a `non_http_target`. A bare
# `https://`, `https:///` or `//`, or one whose slashes are followed by `?`
# or `#`, names no host at all; ssrfr refuses it as `parse`, which this check
# leaves alone. What follows the slashes is not read as a host, so
# `https:///127.0.0.1/x` stops here too, before ssrfr's own checks of the
# target could refuse it. Bytes, so invalid UTF-8 is no error.
acquire_empty_authority <- function(location) {
  location <- gsub("[\t\n\r]", "", location, useBytes = TRUE)
  location <- sub("^[\001-\040]+", "", location, useBytes = TRUE)
  grepl(
    "^([Hh][Tt][Tt][Pp][Ss]?:)?[/\\\\]{3,}[^/\\\\?#]", location,
    useBytes = TRUE
  )
}

# A 3xx whose Location has an empty authority (acquire_empty_authority()):
# the chain stops at the 3xx and nothing more is requested. The hop log
# already holds the raw Location.
acquire_empty_authority_result <- function(location, status, redirect_count,
                                           redirect_hops) {
  make_source_result(
    "redirect_error", NULL, NULL, redirect_count, NULL,
    sprintf(
      "HTTP %d redirect to a Location with an empty authority.", status
    ),
    redirect_hops = redirect_hops,
    terminal_redirect_reason = "empty_authority",
    location_header = location,
    final_http_status = status
  )
}

acquire_loop_result <- function(location, status, redirect_count,
                                redirect_hops) {
  make_source_result(
    "redirect_error", NULL, NULL, redirect_count, NULL,
    "Redirect loop detected.",
    redirect_hops = redirect_hops,
    terminal_redirect_reason = "loop",
    location_header = location,
    final_http_status = status
  )
}

# --- The hop loop -------------------------------------------------------------

# Fetch one robots URL and return a source result (make_source_result()).
# Grouping is by the requested URL (PRD 6.5): the caller keys on `robots_url`,
# not on where the redirects lead. `settings` is the call's fetch settings
# (R/fetch-settings.R), checked to be complete before anything else happens.
# `budget` is NULL (no request budget) or the environment
# acquire_fetch_budgeted() reads. `policy` is acquire_policy()'s for these
# same `settings`, from a caller that fetches more than one URL under them.
acquire_robots <- function(robots_url, settings, budget = NULL,
                           capture = NULL, source_id = NULL,
                           policy = acquire_policy(settings)) {
  check_fetch_settings(settings)
  if (!is.null(capture)) {
    capture_write(capture, {
      capture$hops <- list()
      capture$started <- capture_clock()
      capture$remaining <- budget$remaining
    })
  }
  result <- acquire_chain(
    robots_url, policy, settings[["max_bytes"]], budget, capture,
    settings[["redirect_limit"]]
  )
  if (!is.null(capture)) {
    capture_write(capture, capture_chain(
      capture, source_id, robots_url, settings, policy, budget, result
    ))
  }
  result
}

acquire_chain <- function(robots_url, policy, max_bytes, budget, capture,
                          redirect_limit) {
  redirect_count <- 0L
  redirect_hops <- list()
  visited <- character(0)

  binding <- acquire_within_budget(
    budget, acquire_prepare(robots_url, policy, capture, request = list())
  )
  if (!inherits(binding, "ssrfr_binding")) {
    return(acquire_outcome_result(
      binding, NULL, redirect_count, redirect_hops, max_bytes,
      redirect_limit = redirect_limit
    ))
  }

  repeat {
    response <- acquire_fetch_budgeted(binding, budget, capture)
    ended <- acquire_ended_result(
      response, binding, redirect_count, redirect_hops, max_bytes,
      redirect_limit
    )
    if (!is.null(ended)) {
      return(ended)
    }

    # A 3xx that names a target.
    status <- as.integer(response$status)
    location <- binding$state$location
    empty <- acquire_empty_authority(location)
    target <- acquire_read_target(location, empty, binding, capture)
    redirect_hops[[length(redirect_hops) + 1L]] <- list(
      from_url = binding$url, status = status, location_target = target
    )
    # Before the target is prepared, so no request is spent and no name
    # resolved. Here, not in acquire_prepare_hop(), the seam the tests replace.
    unfollowed <- acquire_unfollowed_result(
      location, empty, status, redirect_count, redirect_hops, redirect_limit
    )
    if (!is.null(unfollowed)) {
      return(unfollowed)
    }

    # The loop check runs after the hop is prepared, on the URL ssrfr will
    # request, so a refusal of the target (a downgrade under "strict") wins
    # over a loop.
    following <- acquire_within_budget(
      budget, acquire_prepare(location, policy, capture, from = binding)
    )
    if (!inherits(following, "ssrfr_binding")) {
      return(acquire_outcome_result(
        following, binding, redirect_count, redirect_hops, max_bytes,
        redirect = list(status = status, location = location),
        redirect_limit = redirect_limit
      ))
    }
    if (following$url %in% c(visited, binding$url)) {
      return(acquire_loop_result(
        location, status, redirect_count, redirect_hops
      ))
    }
    visited <- c(visited, binding$url)
    redirect_count <- redirect_count + 1L
    binding <- following
  }
}

# One hop, prepared with or without private observations.
acquire_prepare <- function(url, policy, capture, request = NULL,
                            from = NULL) {
  if (!is.null(capture)) {
    return(capture_prepare(capture, url, policy, request, from))
  }
  acquire_call(acquire_prepare_hop(url, policy, request, from))
}

# The result for a fetch that ends the chain, or NULL for a 3xx that names a
# target: a refusal or failure, a final status, or a 3xx with no usable
# target. Only a 301, 302, 303, 307 or 308 with a non-empty Location is
# followed. ssrfr returns a response with at most one Location field (several
# are a failure, see acquire_failure_result()).
acquire_ended_result <- function(response, binding, redirect_count,
                                 redirect_hops, max_bytes, redirect_limit) {
  if (!inherits(response, "ssrfr_response")) {
    return(acquire_outcome_result(
      response, binding, redirect_count, redirect_hops, max_bytes,
      redirect_limit = redirect_limit
    ))
  }
  status <- as.integer(response$status)
  location <- binding$state$location
  if (status < 300L || status > 399L) {
    acquire_final_result(
      response, status, binding$url, redirect_count, redirect_hops
    )
  } else if (!acquire_followable(status) || is.null(location) ||
               !nzchar(location)) {
    acquire_no_location_result(
      binding$url, status, redirect_count, redirect_hops
    )
  }
}

# The target a redirect's `location` names, for the chain's record: resolved
# against the hop's URL, or as written when that gives none. An `empty`
# authority is logged as written: its WHATWG resolution would name a host that
# is never requested. A private capture gets the target too, on the hop's own
# record.
acquire_read_target <- function(location, empty, binding, capture) {
  target <- if (!empty) acquire_location_target(location, binding$url)
  ambiguous <- is.null(target)
  if (ambiguous) target <- location
  if (!is.null(capture)) {
    capture_write(capture, {
      i <- binding$hop
      capture$hops[[i]]$target <- target
      if (ambiguous) {
        capture$hops[[i]]$ambiguous_location <- TRUE
      }
    })
  }
  target
}

# The result for a redirect the chain does not follow, or NULL for one it
# does: one past the budget, then one whose Location has an `empty` authority.
# The budget first, so such a Location past it stays `over_budget`.
acquire_unfollowed_result <- function(location, empty, status, redirect_count,
                                      redirect_hops, redirect_limit) {
  if (redirect_count >= redirect_limit) {
    make_source_result(
      "redirect_error", NULL, NULL, redirect_count, NULL,
      acquire_over_budget_message(redirect_limit),
      redirect_hops = redirect_hops,
      terminal_redirect_reason = "over_budget",
      location_header = location,
      final_http_status = status
    )
  } else if (empty) {
    acquire_empty_authority_result(
      location, status, redirect_count, redirect_hops
    )
  }
}

# The time a response arrived, in seconds since the epoch: the reference for
# an HTTP-date Retry-After when the response has no valid Date. A seam the
# tests replace.
acquire_now <- function() {
  as.double(Sys.time())
}

# One field of an ssrfr response, or NA. ssrfr names `headers` by lowercase
# field name; several fields of one name are joined with ", " (RFC 9110
# section 5.3), so a repeated Retry-After parses as invalid.
acquire_header <- function(response, name) {
  headers <- response$headers
  values <- unname(headers[names(headers) %in% name])
  if (length(values) == 0L) {
    return(NA_character_)
  }
  toString(values)
}

# ssrfr's `observed_bytes` (a double) as an integer, NA when absent or past
# the integer range.
acquire_observed_bytes <- function(observed) {
  if (is.null(observed) || length(observed) != 1L || is.na(observed) ||
        observed > .Machine$integer.max) {
    return(NA_integer_)
  }
  as.integer(observed)
}

# The result for a final (non-3xx) response. Only `fetched` stores a body: the
# exact decoded bytes ssrfr read, within `max_bytes` (an empty body is raw(0)).
# A 2xx body over `max_bytes` is its first `max_bytes` bytes, which ssrfr
# marks `truncated` (RFC 9309 section 2.5, ROBO-ldpahknv): it stays `fetched`
# and is matched like any body, with `body_truncated = TRUE`, ssrfr's
# `observed_bytes`, and `termination_reason = "ceiling"`, so the v1 evidence
# keeps calling it `incomplete`. The cut may split a character; the content
# flag reads the kept prefix.
# Retry-After comes from this response only, never from a redirect before it
# (ROBO-cthdyvlk; RFC 9110 section 10.2.3). So does Content-Type, as
# received; the content flag reads the stored body only (ROBO-nhuirvrd). So do
# the cache fields of cache_header_fields, raw and unparsed (ROBO-zleohwyz),
# and Content-Encoding, raw (ROBO-rozvglkd): a coding the fetch asked for
# arrives decoded, so the field says what the server sent, not what the body
# holds.
acquire_final_result <- function(response, status, url, redirect_count,
                                 redirect_hops) {
  retry_after <- acquire_header(response, "retry-after")
  retry_after_seconds <- retry_after_delay(
    retry_after, acquire_header(response, "date"), acquire_now()
  )
  outcome <- classify_status(status)
  body <- NULL
  truncated <- FALSE
  if (identical(outcome, "fetched")) {
    body <- response$body
    if (is.null(body)) {
      body <- raw(0)
    }
    truncated <- isTRUE(response$truncated)
  }
  make_source_result(
    outcome, status, url, redirect_count, body, NA_character_,
    redirect_hops = redirect_hops,
    observed_bytes = if (truncated) {
      acquire_observed_bytes(response$observed_bytes)
    },
    body_truncated = truncated,
    termination_reason = if (truncated) "ceiling" else "none",
    retry_after = retry_after,
    retry_after_seconds = retry_after_seconds,
    content_type = acquire_header(response, "content-type"),
    content_flag = robots_content_flag(body),
    content_encoding = acquire_header(response, "content-encoding"),
    cache_headers = vapply(
      cache_header_fields, acquire_header, character(1L),
      response = response
    )
  )
}

# --- Opt-in private observations ---------------------------------------------

# The same two operations with observations enabled. Keep the private pair
# on this side of the boundary. Only its ordinary value drives the chain.
acquire_diagnostic <- function(url, policy, request, from) {
  ssrfr::ssrf_prepare_hop_diagnostic(url, policy, request, from)
}

acquire_private <- function(binding) {
  if (!capture_keeps_errors()) {
    return(ssrfr::ssrf_fetch_private(
      binding, header_bytes = 65536L, failure_bytes = 1048576L, reports = TRUE
    ))
  }
  ssrfr::ssrf_fetch_private(
    binding, header_bytes = 65536L, failure_bytes = 1048576L, reports = TRUE,
    errors = TRUE
  )
}

# Can this ssrfr keep what curl said of a failed attempt (ssrfr#29)? A build
# from before that has no such argument, and its captures leave `errors` out.
capture_keeps_errors <- function(fetch = ssrfr::ssrf_fetch_private) {
  "errors" %in% names(formals(fetch))
}

capture_record <- function(binding, outcome) {
  ssrfr::ssrf_hop_record(binding, outcome, record_query = "include_sensitive")
}

capture_component <- function(fetched, key) {
  ssrfr::ssrf_extract_sensitive(fetched, key)
}

capture_prepare <- function(capture, url, policy, request, from) {
  start <- capture_write(capture, capture_clock())
  pair <- acquire_call(
    acquire_diagnostic(url, policy, request, from), private = TRUE
  )
  value <- pair$value
  capture_write(capture, {
    # Reserve the guard's hop number before recording optional observations.
    # A missing preparation must not shift later fetches or redirects.
    i <- value$hop
    capture$hops[[i]] <- list(input = url)
    bound <- inherits(value, "ssrfr_binding")
    if (!isTRUE(pair$observations$complete)) {
      capture$loss <- TRUE
    }
    hop <- list(
      input = url, prepared_url = if (bound) value$url,
      prepare_time = capture_write(capture, capture_time(start)),
      prepare = pair$observations,
      plan = if (bound) list(method = value$request$method,
                             budget = value$budget),
      fetch_time = NULL, fetch = NULL, record = NULL,
      response = NULL, failure = NULL, private = NULL
    )
    if (!bound) {
      hop$failure <- value
      hop$record <- capture_write(capture, capture_record(NULL, value))
    }
    capture$hops[[i]] <- hop
  })
  value
}

# The private components of one fetch, as ssrfr gave them. A payload that is
# unavailable or cut short marks the capture as incomplete.
capture_private <- function(capture, fetched) {
  payloads <- c("headers", "failure_prefix",
                if (capture_keeps_errors()) "errors")
  private <- list(attempt = fetched$capture$attempt)
  for (key in c(payloads, "reported_method", "reported_http_version")) {
    component <- capture_write(capture, capture_component(fetched, key))
    if (isTRUE(component$capped) ||
          (key %in% payloads && identical(component$state, "unavailable"))) {
      capture$loss <- TRUE
    }
    private[[key]] <- component
  }
  # Its own capture_write(): a component of a shape this cannot read is a
  # loss, and the hop keeps everything else.
  capture_write(capture, if (capture_errors_lost(private$errors)) {
    capture$loss <- TRUE
  })
  private
}

# Was an attempt left out of the `errors` component, or the text of one cut
# short or unreadable?
capture_errors_lost <- function(component) {
  if (!identical(component$state, "available")) {
    return(FALSE)
  }
  length(component$attempts) == 0L || isTRUE(component$omitted > 0) ||
    any(vapply(component$attempts, function(attempt) {
      is.null(attempt$message) || isTRUE(attempt$capped)
    }, logical(1L)))
}

capture_fetch <- function(capture, binding) {
  start <- capture_write(capture, capture_clock())
  fetched <- acquire_call(acquire_private(binding), private = TRUE)
  pair <- fetched$diagnostic
  value <- pair$value
  capture_write(capture, {
    i <- binding$hop
    hop <- capture$hops[[i]]
    hop$fetch_time <- capture_time(start)
    hop$fetch <- pair$observations
    if (!isTRUE(hop$fetch$complete)) {
      capture$loss <- TRUE
    }
    hop$record <- capture_write(capture, capture_record(binding, value))
    if (inherits(value, "ssrfr_response")) {
      hop$response <- value
      hop$returned_bytes <- length(value$body)
    } else {
      hop$failure <- value
    }
    hop$location <- binding$state$location
    hop$ambiguous_location <- identical(value$detail$check, "location") ||
      isTRUE(binding$state$location_count > 1L)
    hop$private <- capture_private(capture, fetched)
    capture$hops[[i]] <- hop
  })
  value
}
