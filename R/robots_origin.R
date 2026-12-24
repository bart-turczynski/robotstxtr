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
#' Ineligible input (failing the scheme guard, with an empty authority such as
#' `https:///example.com/` (`empty_authority()`), rejected by `rurl` as
#' unparseable or host-less, or split apart by the WHATWG reading and the
#' raw string the matcher reads, `origin_reading_split()`: a `\` before the
#' query, a tab, LF or CR, a `;` in the authority, or an authority RFC 3986
#' reads apart or refuses) returns `NA_character_`. This is surfaced per row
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
  # --- An empty authority names no host (RFC 9110 section 4.2.1), though the
  # WHATWG parse below would read one from the path (ROBO-ujuviczh).
  if (empty_authority(url)) {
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

  if (origin_reading_split(url, host)) {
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

# TRUE when the WHATWG reading of `url` and the raw string split it apart,
# so the origin key would name one site while the matcher, which takes its
# path from the raw string as Google's library does, reads another URL
# (ROBO-bbnrfsky, the owner's rule A-narrow; ADR 0003 §9). `host` is the
# idna host robots_origin()'s WHATWG parse gave. Four arms:
#
# (a) a raw `\` before the query: WHATWG reads it as `/`, so
#     `https://evil.com\@good.com/x` is evil.com asked for `/@good.com/x`;
# (b) a raw tab, LF or CR anywhere: WHATWG strips them, the raw string
#     keeps them;
# (c) the host a strict RFC 3986 reading of the raw authority gives
#     (url_split_rfc3986_v1(), then rurl's "rfc3986" reading of it) is not
#     the WHATWG host, or RFC 3986 refuses that authority: an `@` the two
#     readings place apart, as in `http://a@b@c.example/x`. The RFC 3986
#     host is read again the WHATWG way before the comparison, so a host
#     the two only spell apart (`127.1`, an upper-case or fullwidth IDN
#     letter, an IPv6 form) is the same host. The authority's non-ASCII
#     octets are percent-encoded for that reading (RFC 3986 section 2.5):
#     rurl after 3.1.0 refuses them as written (ROBO-srbvuidu). The WHATWG
#     re-read gets them decoded again (decode_high_octets()). An empty
#     raw authority (`https:///host/x`) has no RFC 3986 host, so it is
#     refused here too, though robots_origin() refuses it first
#     (empty_authority(), ROBO-ujuviczh).
# (d) a raw `;` anywhere in the authority: Google's GetPathParamsQuery()
#     starts the path at the first `/`, `?` or `;` (src/robots.cc), so
#     `https://user;@good.com/private` keys good.com while the matcher reads
#     the path `/;@good.com/private`, and `https://good.com;@evil.com/x`
#     keys evil.com while the matcher reads `/;@evil.com/x` (owner, option A). A
#     `;` in the path or query splits nothing.
#
# Percent-encoding and dot segments differ between the readings too, but
# they move no host and split no authority, so they are not refused.
# Input that is not valid UTF-8 is left to the WHATWG parse, which already
# refuses it.
origin_reading_split <- function(url, host) {
  utf8 <- url_utf8_for_rurl_v1(url)
  if (is.na(utf8)) {
    return(FALSE)
  }
  if (grepl("[\t\n\r]", utf8, useBytes = TRUE)) {
    return(TRUE)
  }
  parts <- url_split_rfc3986_v1(charToRaw(utf8))
  if (as.raw(0x5c) %in% c(parts$authority, parts$path)) {
    return(TRUE)
  }
  if (as.raw(0x3b) %in% parts$authority) {
    return(TRUE)
  }
  scheme <- rawToChar(parts$scheme)
  octets <- rawToChar(parts$authority, multiple = TRUE)
  high <- parts$authority >= as.raw(0x80)
  octets[high] <- sprintf("%%%02X", as.integer(parts$authority[high]))
  authority <- paste(octets, collapse = "")
  rfc_host <- tryCatch(
    rurl::safe_parse_url(
      paste0(scheme, "//", authority, "/"),
      host_encoding = "keep", url_standard = "rfc3986"
    )$host,
    error = function(e) NULL
  )
  if (!is.character(rfc_host) || length(rfc_host) != 1L ||
        is.na(rfc_host) || !nzchar(rfc_host)) {
    return(TRUE)
  }
  same_host <- tryCatch(
    rurl::safe_parse_url(
      paste0(scheme, "//", decode_high_octets(rfc_host), "/"),
      host_encoding = "idna", url_standard = "whatwg"
    )$host,
    error = function(e) NULL
  )
  !identical(same_host, host)
}

# The ASCII string `host` with its escapes of non-ASCII octets (`%80` to
# `%FF`) decoded, marked UTF-8; `host` itself when that is not valid UTF-8.
# Escapes of ASCII octets stay, so no delimiter appears. rurl 3.1.0 with CRAN
# punycoder 1.3.0 reads `example.com` U+3002 but refuses the same host with
# that full stop percent-encoded.
decode_high_octets <- function(host) {
  at <- gregexpr("%[89A-Fa-f][0-9A-Fa-f]", host, useBytes = TRUE)[[1L]]
  if (at[[1L]] == -1L) {
    return(host)
  }
  at <- as.integer(at)
  bytes <- charToRaw(host)
  bytes[at] <- as.raw(strtoi(substring(host, at + 1L, at + 2L), 16L))
  out <- string_with_mark_v1(bytes[-c(at + 1L, at + 2L)], "UTF-8")
  if (validUTF8(out)) out else host
}

# Whether `url` has an empty authority: its scheme's `//` is followed at once
# by another `/`, a `?`, a `#` or the end (RFC 3986 section 3.2). An http or
# https URI with an empty host is invalid (RFC 9110 section 4.2.1), and ftp
# needs a host (RFC 1738 section 3.2). The WHATWG URL Standard instead skips
# the extra slashes of a special URL and reads its host from the path, so
# rurl reads `https:///example.com/page` as host `example.com`. This check
# refuses that before the parse, in robots_origin(), redirect_url_parts() and
# sitemap_value_precheck() (ROBO-ujuviczh).
#
# It reads the bytes as WHATWG does first: leading C0 controls and spaces are
# stripped and every tab, LF and CR is removed (`https://<tab>/h` recovers
# `h`), and `\` counts as `/` (`https://\h`), so `https:\\example.com\x`
# opens a non-empty authority. Bytes, so invalid UTF-8 is no error.
empty_authority <- function(url) {
  if (!is.character(url) || length(url) != 1L || is.na(url)) {
    return(FALSE)
  }
  url <- gsub("[\t\n\r]", "", url, useBytes = TRUE)
  url <- sub("^[\001-\040]+", "", url, useBytes = TRUE)
  grepl("^[A-Za-z][A-Za-z0-9+.-]*:[/\\\\]{2}([/\\\\?#]|$)", url,
        useBytes = TRUE)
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
#   `https:\\BÜCHER.example\x` after a `\`, where a `//`-to-`/` match
#   sees none. (An empty authority, `https:///BÜCHER.example/x`, never gets
#   here: empty_authority() refuses it first, ROBO-ujuviczh.)
# - Otherwise the host is read again as rurl gives it before punycode
#   (`host_encoding = "keep"`, which also decodes a percent-encoded UTF-8
#   host). A host still ASCII there is treated as above; rurl after 3.1.0
#   always gives that, having run UTS #46 itself. A non-ASCII one goes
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

# The case-folded idna host (robots_host_fold()) and the path of a URL, or
# NULL when it does not parse to a host. An empty authority
# (`https:///example.com/`) is no host, though the WHATWG parse reads one
# from the path (empty_authority(), ROBO-ujuviczh).
redirect_url_parts <- function(url) {
  if (length(url) != 1L || is.na(url) || empty_authority(url)) {
    return(NULL)
  }
  parsed <- tryCatch(
    rurl::safe_parse_url(url, host_encoding = "idna",
                         url_standard = "whatwg"),
    error = function(e) NULL
  )
  host <- parsed$host
  if (!is.character(host) || length(host) != 1L || is.na(host) ||
        !nzchar(host)) {
    return(NULL)
  }
  path <- parsed$path
  if (!is.character(path) || length(path) != 1L || is.na(path) ||
        !nzchar(path)) {
    path <- "/"
  }
  # The host is case-folded as robots_origin() folds it (ROBO-lpsmbnmp). A
  # fully qualified name's root dot is the same host (as ssrfr's
  # normalize_host_name reads it), and get_domain() finds no domain with it.
  host <- robots_host_fold(url, host)
  if (is.na(host)) {
    return(NULL)
  }
  host <- sub("\\.$", "", host)
  if (!nzchar(host)) {
    return(NULL)
  }
  list(host = host, path = path)
}

# get_domain() parses URLs. Give each folded host an explicit scheme so
# site comparisons do not depend on rurl inferring one.
redirect_site_domains <- function(hosts) {
  urls <- paste0("https://", hosts, recycle0 = TRUE)
  urls[is.na(hosts)] <- NA_character_
  rurl::get_domain(urls, host_encoding = "idna", url_standard = "whatwg")
}

# The registrable domain of a host, or the whole host when it has none (an IP
# literal, a public suffix, or a name under no listed suffix).
redirect_site_key <- function(host) {
  domain <- tryCatch(redirect_site_domains(host),
                     error = function(e) NA_character_)
  if (length(domain) != 1L || is.na(domain) || !nzchar(domain)) {
    return(host)
  }
  ascii_lower(domain)
}

# redirect_site_key() of each host, from one rurl::get_domain() call over the
# distinct hosts, not one per host (ROBO-xhoqzawz). When that call throws,
# each distinct host is read on its own, so one bad host keys only itself.
redirect_site_keys <- function(hosts) {
  uniq <- unique(hosts)
  domains <- tryCatch(redirect_site_domains(uniq), error = function(e) NULL)
  if (is.null(domains)) {
    keys <- vapply(uniq, redirect_site_key, character(1L), USE.NAMES = FALSE)
  } else {
    whole <- is.na(domains) | !nzchar(domains)
    keys <- ascii_lower(domains)
    keys[whole] <- uniq[whole]
  }
  keys[match(hosts, uniq)]
}
