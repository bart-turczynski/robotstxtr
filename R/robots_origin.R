#' Construct the robots.txt fetch-origin grouping key for a URL
#'
#' Pure, offline helper (no HTTP) that turns a target URL into the per-call
#' robots.txt grouping key `scheme://host[:port]/robots.txt` (§6.3). It is used
#' by the URL-first and fetch functions to decide which `/robots.txt` document
#' governs a URL and to group rows that share an origin.
#'
#' An explicit-scheme guard runs first, on the untouched input string, before
#' any `rurl` parse: the input must begin (ASCII case-insensitively) with
#' `http://` or `https://`. Scheme-relative (`//host/...`) and scheme-less
#' (`host/...`) inputs are ineligible, because `rurl` would otherwise silently
#' default them to HTTP. The guard validates eligibility only; it never mutates
#' the string later passed to the matcher (§6.2).
#'
#' For an eligible URL, `rurl::safe_parse_url()` validates and decomposes it and
#' the origin is serialized with a lowercased scheme and host, IDN hostnames
#' UTS #46-mapped and converted to ASCII/punycode (`robots_host_fold()`, so
#' an upper-case IDN host keys as its lower-case spelling; a host UTS #46
#' rejects is ineligible), non-default ports preserved and default ports
#' (http 80, https 443) omitted, IPv6 literals bracketed, userinfo dropped, and
#' path/params/query/fragment ignored in favor of exactly `/robots.txt`.
#'
#' Ineligible input (failing the scheme guard, or rejected by `rurl` as
#' unparseable or host-less) returns `NA_character_`. This is surfaced per row
#' by the caller as an `input_unknown`/`input_invalid` decision (§6.6); it never
#' a whole-call error, and no error metadata is built here.
#'
#' @param url A single URL string.
#'
#' @return The serialized grouping key `scheme://host[:port]/robots.txt`, or
#'   `NA_character_` for ineligible input.
#' @keywords internal
#' @noRd
robots_origin <- function(url) {
  # --- Explicit-scheme guard (§6.3): run FIRST, on the untouched input string,
  # BEFORE any rurl parse. rurl would otherwise assign HTTP to a scheme-less
  # input, so scheme-relative and scheme-less inputs must be rejected here.
  # Validate eligibility only; do not mutate the string.
  if (length(url) != 1L || !is.character(url) || is.na(url) ||
        !grepl("^https?://", url, ignore.case = TRUE)) {
    return(NA_character_)
  }

  # --- Eligible: decompose with rurl. `host_encoding = "idna"` yields the
  # ASCII/punycode host (subdomains preserved, IDN labels punycoded); the
  # default `case_handling = "lower_host"` lowercases the host and IPv6 literals
  # keep their brackets. userinfo is not part of the host field. The URL is
  # read as the WHATWG URL Standard reads it, named rather than left to rurl's
  # default (ROBO-bbnrfsky): `\` ends the host and `127.1` is `127.0.0.1`.
  parsed <- rurl::safe_parse_url(
    url, host_encoding = "idna", url_standard = "whatwg"
  )
  scheme <- parsed$scheme
  host <- parsed$host
  port <- parsed$port

  # --- rurl rejects unparseable / host-less input by returning an empty scheme
  # and a NULL/NA/empty host (§6.6: per-row invalid, not a call error).
  if (length(scheme) != 1L || is.na(scheme) ||
        !scheme %in% c("http", "https") ||
        is.null(host) || length(host) != 1L || is.na(host) || !nzchar(host)) {
    return(NA_character_)
  }

  scheme <- ascii_lower(scheme)
  host <- robots_host_fold(url, host)
  if (is.na(host)) {
    return(NA_character_)
  }

  # --- Preserve non-default ports; omit scheme defaults (http 80, https 443).
  port_part <- ""
  if (length(port) == 1L && !is.na(port)) {
    is_default <- (scheme == "http" && port == 80L) ||
      (scheme == "https" && port == 443L)
    if (!is_default) {
      port_part <- paste0(":", port)
    }
  }

  # --- Emit exactly `/robots.txt`; path, params, query, and fragment ignored.
  paste0(scheme, "://", host, port_part, "/robots.txt")
}

# The origin host of `url`, case-folded (ROBO-lpsmbnmp). `host` is the
# idna host rurl's WHATWG parse gave for `url`, which robots_origin() and
# redirect_url_parts() both make. rurl's legacy parse punycoded a non-ASCII
# letter as written, so `BÜCHER.example` and `bücher.example` keyed
# apart; the fold keeps them together on every rurl version.
#
# - A URL holding no non-ASCII byte and no `%` anywhere has an ASCII host:
#   it gets ascii_lower() of `host`, the treatment it had before this helper.
#   The whole URL is tested, not a guessed authority: rurl reads the host of
#   `https:///BÜCHER.example/x` after the extra slash, where a
#   `//`-to-`/` match sees an empty authority.
# - Otherwise the host is read again as rurl gives it before punycode
#   (`host_encoding = "keep"`, which also decodes a percent-encoded UTF-8
#   host). A host still ASCII there is treated as above. A non-ASCII one goes
#   through UTS #46 with the WHATWG URL Standard's flags (no STD3 rules, no
#   hyphen-position check, no DNS length check), so `bucher_x` and
#   `r3---sn-` style labels keep working.
# - The ideographic, fullwidth and halfwidth full stops (U+3002, U+FF0E,
#   U+FF61) are mapped to `.` first. UTS #46 maps them so itself, but CRAN
#   punycoder 1.3.0 refuses one that ends the host, where a `.` is a root
#   dot.
# - A host UTS #46 rejects is NA, invalid input. There is no fallback to the
#   punycode of the host as written.
# - Without STD3 rules UTS #46 maps the fullwidth delimiters (U+FF20 `@`,
#   U+FF0F `/`, U+FF1A `:`, U+FF03 `#`, U+FF1F `?`, U+FF05 `%`, U+FF3C `\`,
#   U+FF3B `[`, U+FF3D `]`) and NBSP to their ASCII forms, which would split
#   the origin key (`evil.com` U+FF0F `good.com` keying as
#   `evil.com/good.com`). A folded host holding a forbidden domain code point
#   is NA, as the WHATWG URL Standard's host parser rejects it.
#
# Only the host is folded. Both parses name `url_standard = "whatwg"`, the
# reading robots_origin() and redirect_url_parts() use (ROBO-bbnrfsky).
robots_host_fold <- function(url, host) {
  ascii_host <- ascii_lower(host)
  if (!grepl("[^\\x01-\\x7F]|%", url, perl = TRUE, useBytes = TRUE)) {
    return(ascii_host)
  }
  raw <- tryCatch(
    rurl::safe_parse_url(
      url, host_encoding = "keep", url_standard = "whatwg"
    )$host,
    error = function(e) NULL
  )
  if (!is.character(raw) || length(raw) != 1L || is.na(raw) ||
        !nzchar(raw)) {
    return(NA_character_)
  }
  if (!grepl("[^\\x01-\\x7F]", raw, perl = TRUE, useBytes = TRUE)) {
    return(ascii_host)
  }
  if (validUTF8(raw)) {
    raw <- gsub("[\u3002\uff0e\uff61]", ".", raw, perl = TRUE)
  }
  folded <- tryCatch(
    punycoder::host_normalize(
      raw,
      check_hyphens = FALSE, use_std3 = FALSE, verify_dns_length = FALSE
    ),
    error = function(e) NA_character_
  )
  if (!is.character(folded) || length(folded) != 1L || is.na(folded) ||
        !nzchar(folded)) {
    return(NA_character_)
  }
  # WHATWG's forbidden domain code points: C0 controls, space, `#`, `%`, `/`,
  # `:`, `<`, `>`, `?`, `@`, `[`, `\`, `]`, `^`, `|` and DEL.
  if (grepl("[\\x01-\\x20#%/:<>?@\\[\\\\\\]^|\\x7F]", folded, perl = TRUE)) {
    return(NA_character_)
  }
  folded
}
