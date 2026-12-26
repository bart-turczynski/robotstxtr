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
#' For an eligible URL, `rurl::safe_parse_urls()` validates and decomposes it,
#' and the origin is serialized with a lowercased scheme and host, IDN hostnames
#' UTS #46-mapped and converted to ASCII/punycode (`robots_host_fold()`, so
#' an upper-case IDN host keys as its lower-case spelling; a host UTS #46
#' rejects is ineligible), non-default ports preserved and default ports
#' (http 80, https 443) omitted, IPv6 literals bracketed, userinfo dropped, and
#' path/params/query/fragment ignored in favor of exactly `/robots.txt`.
#'
#' Ineligible input (failing the scheme guard, with an empty authority such as
#' `https:///example.com/` (`empty_authority()`), rejected by `rurl` as
#' unparseable or host-less, or split apart by the WHATWG reading and the
#' raw string the matcher reads, `origin_raw_split()` and
#' `origin_host_split()`: a `\` before the query, a tab, LF or CR, a `;` in the
#' authority, or an authority RFC 3986 reads apart or refuses) returns
#' `NA_character_`. This is surfaced per row by the caller as an
#' `input_unknown`/`input_invalid` decision (§6.6); it is never a whole-call
#' error, and no error metadata is built here.
#'
#' @param url A character vector of URLs.
#'
#' @return The serialized grouping key `scheme://host[:port]/robots.txt` of each
#'   URL, `NA_character_` for ineligible input.
#' @keywords internal
#' @noRd
robots_origin <- function(url) {
  # Its bytes are read as UTF-8 in every UTF-8 or C session alike (#119).
  # One marked "bytes" is read as the bytes it holds (#143).
  url <- bytes_as_utf8_v1(url_native_as_utf8_v1(url))
  origin <- rep(NA_character_, length(url))
  # --- Explicit-scheme guard (§6.3): run FIRST, on the untouched input string,
  # BEFORE any rurl parse.
  at <- which(origin_eligible(url))
  if (length(at) == 0L) {
    return(origin)
  }
  sites <- url_dedup_v1(origin_site_text(url[at]))
  origin[at] <- origin_of_sites(sites$unique)[sites$map]
  origin
}

# The part of each eligible URL that decides its origin, NA where the raw
# string and the WHATWG reading split it apart (origin_raw_split()): scheme and
# authority as written, then `/`. rurl is asked about these alone, so once for
# a sitemap of 50,000 URLs on one site; its 3.1.0 takes time that grows with
# the square of the distinct URLs it is given (#121). The text is UTF-8, as
# paste0() in a C session writes latin1 text as "<xx>". A URL that is not valid
# UTF-8 goes to rurl whole, as given, which reads or refuses it, and so does a
# latin1 one with a byte that is a control in Latin-1 and a letter or nothing in
# Windows-1252, which rurl refuses.
origin_site_text <- function(url) {
  utf8 <- url_utf8_for_rurl_v1(url)
  site <- paste0(origin_heads(utf8), "/", recycle0 = TRUE)
  whole <- is.na(utf8) | (
    Encoding(url) == "latin1" &
      grepl("[\\x80-\\x9f]", url, perl = TRUE, useBytes = TRUE)
  )
  site[whole] <- url[whole]
  site[origin_raw_split(utf8)] <- NA_character_
  site
}

# robots_origin() of each distinct origin_site_text(). Everything rurl reads
# is read in one call over all of them.
origin_of_sites <- function(site) {
  origin <- rep(NA_character_, length(site))
  at <- which(!is.na(site))
  if (length(at) == 0L) {
    return(origin)
  }
  # --- Eligible: decompose with rurl. `host_encoding = "idna"` yields the
  # ASCII/punycode host (subdomains preserved, IDN labels punycoded); the
  # default `case_handling = "lower_host"` lowercases the host and IPv6 literals
  # keep their brackets. userinfo is not part of the host field. The URL is
  # read as the WHATWG URL Standard reads it, named rather than left to rurl's
  # default (ROBO-bbnrfsky): `\` ends the host and `127.1` is `127.0.0.1`.
  parsed <- rurl::safe_parse_urls(
    site[at], host_encoding = "idna", url_standard = "whatwg"
  )

  # --- rurl rejects unparseable / host-less input by returning a missing
  # scheme or host (§6.6: per-row invalid, not a call error).
  read <- parsed$scheme %in% c("http", "https") & has_text(parsed$host)
  read[read] <- !origin_host_split(site[at[read]], parsed$host[read])
  at <- at[read]
  parsed <- parsed[read, , drop = FALSE]

  host <- robots_host_fold(site[at], parsed$host)
  scheme <- ascii_lower(parsed$scheme)
  # --- Emit exactly `/robots.txt`; path, params, query, and fragment ignored.
  key <- paste0(scheme, "://", host, origin_port_part(scheme, parsed$port),
                "/robots.txt", recycle0 = TRUE)
  key[is.na(host)] <- NA_character_
  origin[at] <- key
  origin
}

# Which elements of `x` hold text: not `NA` and not empty.
has_text <- function(x) {
  !is.na(x) & nzchar(x)
}

# Whether each of `url` names a scheme and a host by itself. rurl would assign
# HTTP to a scheme-less input, so scheme-relative and scheme-less inputs are
# refused here, and so is text that is not valid in its own encoding. An empty
# authority names no host (RFC 9110 section 4.2.1), though a WHATWG parse would
# read one from the path (ROBO-ujuviczh). A URL still marked "bytes" is not
# valid UTF-8 (bytes_as_utf8_v1()), and is refused wherever its odd bytes are: a
# matcher cannot take one. So is a latin1 one with
# a byte that Windows-1252, as which R reads latin1, leaves undefined. One that
# has no UTF-8 text is refused in every locale (#140): no reading of it is sure
# to name the site the matcher reads, and R's own warning about one repeats the
# whole URL. Validates only; no string is changed.
origin_eligible <- function(url) {
  mark <- Encoding(url)
  undefined <- mark == "latin1" &
    grepl("[\\x81\\x8d\\x8f\\x90\\x9d]", url, perl = TRUE, useBytes = TRUE)
  !is.na(url) & mark != "bytes" & !undefined & validEnc(url) &
    !is.na(url_utf8_for_rurl_v1(url)) &
    grepl("^https?://", url, ignore.case = TRUE, useBytes = TRUE) &
    !empty_authority(url)
}

# The `:port` of each origin: a non-default port is preserved, a scheme's
# default (http 80, https 443) and a missing one are omitted.
origin_port_part <- function(scheme, port) {
  default <- c(http = 80L, https = 443L)[scheme]
  ifelse(is.na(port) | port == default, "", paste0(":", port))
}

# The scheme and authority of each http or https URL as written, up to the
# first `/`, `\`, `?` or `#`: all of an address that decides its host.
origin_heads <- function(url) {
  marks <- Encoding(url)
  heads <- sub("(?s)^([^:]*://[^/\\\\?#]*).*$", "\\1", url, perl = TRUE,
               useBytes = TRUE)
  for (mark in setdiff(unique(marks), "unknown")) {
    Encoding(heads[marks == mark]) <- mark
  }
  heads
}

# TRUE when the WHATWG reading of `url` and the raw string split it apart,
# so the origin key would name one site while the matcher, which takes its
# path from the raw string as Google's library does, reads another URL
# (ROBO-bbnrfsky, the owner's rule A-narrow; ADR 0003 §9). `host`, below, is
# the idna host robots_origin()'s WHATWG parse gave. Four arms:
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
#
# Both functions are vectorized. This one finds (a), (b) and (d), in `utf8`,
# url_utf8_for_rurl_v1() of each whole URL.
origin_raw_split <- function(utf8) {
  has <- function(pattern) grepl(pattern, utf8, perl = TRUE, useBytes = TRUE)
  !is.na(utf8) & (
    has("[\\t\\n\\r]") | has("^[^?#]*\\\\") | has("^[^:/?#]*://[^/?#]*;")
  )
}

# And this one finds (c), in each distinct origin_site_text().
origin_host_split <- function(site, host) {
  utf8 <- url_utf8_for_rurl_v1(site)
  split <- rep(FALSE, length(site))
  at <- which(!is.na(utf8))
  strict <- rfc3986_host_as_whatwg(origin_heads(utf8[at]))
  split[at] <- is.na(strict) | strict != host[at]
  split
}

# The host a strict RFC 3986 reading gives each of `heads` (origin_heads()),
# read again the WHATWG way; NA where either reading refuses it.
rfc3986_host_as_whatwg <- function(heads) {
  slashes <- regexpr("//", heads, fixed = TRUE, useBytes = TRUE)
  scheme <- substr(heads, 1L, slashes + 1L)
  authority <- vapply(heads, function(head) {
    encode_high_octets(charToRaw(head))
  }, character(1L), USE.NAMES = FALSE)
  authority <- substring(authority, slashes + 2L)
  read <- function(authority, host_encoding, url_standard) {
    urls <- paste0(scheme, authority, "/", recycle0 = TRUE)
    urls[is.na(authority)] <- NA_character_
    hosts <- rurl_each_v1(urls, function(x) {
      rurl::safe_parse_urls(
        x, host_encoding = host_encoding, url_standard = url_standard
      )$host
    })
    hosts[!has_text(hosts)] <- NA_character_
    hosts
  }
  host <- read(authority, "keep", "rfc3986")
  known <- !is.na(host)
  host[known] <- vapply(
    host[known], decode_high_octets, character(1L), USE.NAMES = FALSE
  )
  read(host, "idna", "whatwg")
}

# Bytes as a string with each non-ASCII octet percent-encoded.
encode_high_octets <- function(bytes) {
  octets <- rawToChar(bytes, multiple = TRUE)
  high <- bytes >= as.raw(0x80)
  octets[high] <- sprintf("%%%02X", as.integer(bytes[high]))
  paste(octets, collapse = "")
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
# Vectorized.
empty_authority <- function(url) {
  url <- gsub("[\t\n\r]", "", url, useBytes = TRUE)
  url <- sub("^[\001-\040]+", "", url, useBytes = TRUE)
  !is.na(url) & grepl(
    "^[A-Za-z][A-Za-z0-9+.-]*:[/\\\\]{2}([/\\\\?#]|$)", url, useBytes = TRUE
  )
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
# Vectorized over `url` and `host`.
robots_host_fold <- function(url, host) {
  fold <- ascii_lower(host)
  at <- grep("[^\\x01-\\x7F]|%", url, perl = TRUE, useBytes = TRUE)
  raw <- rurl_each_v1(url[at], function(x) {
    rurl::safe_parse_urls(
      x, host_encoding = "keep", url_standard = "whatwg"
    )$host
  })
  known <- has_text(raw)
  fold[at[!known]] <- NA_character_
  wide <- known & grepl("[^\\x01-\\x7F]", raw, perl = TRUE, useBytes = TRUE)
  names <- unique(raw[wide])
  folded <- vapply(names, unicode_host_fold, character(1L), USE.NAMES = FALSE)
  fold[at[wide]] <- folded[match(raw[wide], names)]
  fold
}

# A host with a non-ASCII letter through UTS #46, or NA where that rejects it.
unicode_host_fold <- function(host) {
  if (validUTF8(host)) {
    host <- gsub("[\u3002\uff0e\uff61]", ".", host, perl = TRUE)
  }
  folded <- catch_error(
    punycoder::host_normalize(
      host,
      check_hyphens = FALSE, use_std3 = FALSE, verify_dns_length = FALSE
    ),
    function(e) NA_character_
  )
  if (!is_nonempty_string(folded)) {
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
  url <- url_native_as_utf8_v1(url)
  parsed <- catch_error(
    rurl::safe_parse_url(url, host_encoding = "idna",
                         url_standard = "whatwg"),
    function(e) NULL
  )
  host <- parsed$host
  if (!is_nonempty_string(host)) {
    return(NULL)
  }
  path <- parsed$path
  if (!is_nonempty_string(path)) {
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
  domain <- catch_error(redirect_site_domains(host),
                        function(e) NA_character_)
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
  domains <- catch_error(redirect_site_domains(uniq), function(e) NULL)
  if (is.null(domains)) {
    keys <- vapply(uniq, redirect_site_key, character(1L), USE.NAMES = FALSE)
  } else {
    whole <- is.na(domains) | !nzchar(domains)
    keys <- ascii_lower(domains)
    keys[whole] <- uniq[whole]
  }
  keys[match(hosts, uniq)]
}
