#' Fetch robots.txt documents for URLs under the deterministic fetch policy
#'
#' Performs the grouped robots.txt fetch stage for one or more target URLs and
#' returns a `robots_fetches` object. It matches nothing (that is what
#' [allowed_by_robots_url()] does): it only computes each URL's fetch-origin,
#' fetches each distinct `/robots.txt` once, and classifies the HTTP outcome.
#'
#' For every input URL the fetch-origin grouping key
#' `scheme://host[:port]/robots.txt` is built from the URL alone. The URL must
#' begin with an explicit `http://` or `https://` (in any letter case); a
#' scheme-relative (`//host/...`) or scheme-less URL is invalid, never defaulted
#' to HTTP. The scheme and host are put in lower case, an IDN host is converted
#' to its ASCII form, a default port (80 for `http`, 443 for `https`) is dropped
#' while any other port is kept, an IPv6 literal stays bracketed, userinfo is
#' dropped, and the path, query, and fragment are replaced by `/robots.txt`.
#' Within one call each distinct grouping key is fetched exactly once and every
#' input row sharing that key references the same source row and stored body.
#' Grouping is keyed on the requested robots URL, not on the final redirect
#' destination. Input order is preserved in `map`, and fetch groups run
#' sequentially in first-occurrence order; source IDs are assigned `robots_1`,
#' `robots_2`, and so on in that order. There is no persistent, cross-call, or
#' hidden HTTP cache.
#'
#' A non-ASCII host is mapped with UTS #46 (non-transitional processing, with
#' the options the WHATWG URL Standard and browsers use: no STD3 rules, no
#' hyphen-position check, no DNS length check) before conversion to punycode,
#' as RFC 3986 §3.2.2 requires an IDNA transform before lookup. Case, width
#' and compatibility variants of a name therefore share one robots.txt origin
#' (`BÜCHER.example` and `bücher.example` both give `xn--bcher-kva.example`),
#' and ideographic full stops separate labels. The deviation characters `ß`
#' and the Greek final sigma (U+03C2) are kept, as IDNA2008 keeps them, rather
#' than mapped as IDNA2003 (RFC 3490) did. ZWJ and ZWNJ are kept only where
#' UTS #46's `CONTEXTJ` rules allow them; anywhere else the host is
#' invalid input. A host UTS #46 rejects is invalid input, and so,
#' as in the WHATWG URL Standard's forbidden-domain-code-point check, is a
#' mapped host holding a URL delimiter, space or control character (a
#' fullwidth slash, U+FF0F, at sign, U+FF20, or colon, U+FF1A, does not split
#' the host). ASCII hosts are only
#' lower-cased. The URL itself is read as the WHATWG URL Standard reads it:
#' a short or numeric IPv4 host such as `127.1` is the address it names
#' (`127.0.0.1`). A URL that reading and the raw string split apart is
#' invalid input: one holding a raw `\` before the query (so
#' `https://evil.com\@good.com/` is never fetched), a tab or newline, a `;`
#' in the authority (where Google's matcher starts the path), or an authority
#' a strict RFC 3986 reading puts on another host or refuses
#' (`http://a@b@c.example/`). A URL with bytes that are not valid UTF-8 is
#' invalid input too.
#'
#' A URL whose fetch-origin cannot be constructed (missing, empty, malformed,
#' non-HTTP(S), or with an empty host, as in `https:///x`) is invalid: it never
#' triggers an HTTP request and appears in `map` with
#' `fetch_outcome = "input_invalid"`, no `source_id`, and invalid-URL error
#' metadata.
#'
#' The request policy is deterministic and intentionally conservative: HTTP
#' `GET` over a new HTTP/1.1 connection; TLS verified with platform defaults;
#' no proxy; one total timeout per origin, redirects included; at most
#' `redirect_limit` redirects, five by default; redirects allowed only to
#' `http`/`https`; HTTP-to-HTTPS upgrades allowed; every HTTPS-to-HTTP
#' downgrade rejected as `redirect_error` under `safety_level = "strict"` and
#' followed as an ordinary hop under `"crawler"`; a redirect whose target
#' holds userinfo refused; no URL userinfo of the input,
#' authorization, cookies, or caller session state forwarded; a package fetch
#' user agent (`robotstxtr/<version>`) unless
#' the caller supplies one; and no automatic retries.
#'
#' Every request goes through the \pkg{ssrfr} guard, for the initial origin and
#' for every redirect target. A host name is resolved once, every address it
#' resolves to is checked, and the connection is pinned to those addresses, so
#' a name cannot be rebound between the check and the request. An origin or
#' target that is, or resolves to, a loopback, private, link-local, shared,
#' multicast, reserved, or cloud-metadata address, an IPv6 form that embeds
#' one, or a known metadata host name is refused before any connection, as
#' `ssrf_blocked`; so is a URL whose host the two URL parsers read differently,
#' or one on port 0. An address inside a range listed in `fetch_allow_ranges`
#' is fetched instead, at either safety level; the metadata host names, the
#' cloud-metadata endpoints and the IPv6 transition forms stay refused whatever
#' it lists.
#'
#' Each response is classified into a stable `fetch_outcome`. For a `fetched`
#' outcome the exact decoded entity bytes are stored once as a raw vector in
#' the source row's `body` (an empty body is valid); all other outcomes store
#' no body.
#'
#' `max_bytes` caps the decoded response body. A body sent as it is counts as
#' it arrives, and the transfer stops the moment it exceeds the limit. A `gzip`
#' body is downloaded first, then unpacked no further than the limit. As sent
#' it has a limit of its own, `max_bytes` plus 9/64 of it and 64 KiB; what
#' arrived by then is unpacked, and if that stays within `max_bytes`, the body
#' counts as one that cannot be unpacked (see below). A body at
#' or under the limit is stored normally as a `fetched` result. A 2xx body over
#' the limit is cut at it: its first `max_bytes` decoded bytes are stored as a
#' `fetched` result and matched, and anything after the cut is ignored, as
#' RFC 9309 section 2.5 allows. The cut falls at a byte, so the stored body may
#' end inside a multibyte character, and `body_size` then equals `max_bytes`.
#' The source row's logical `body_truncated` is `TRUE` for such a cut body and
#' `FALSE` otherwise. The cut usually falls inside a line, so
#' [allowed_by_robots_url()] matches, and [robots_validate_url()] validates, a
#' cut body only up to its last complete line (its last line break): a rule cut
#' short is never read as a shorter rule. A cut body with no line break yields
#' no rules. `body` and `body_size` keep every stored byte.
#' A 4xx or 5xx keeps its status outcome, with no stored body, even when its
#' body is over the limit or cannot be unpacked. A body over the limit with a
#' 3xx status, an unknown status, or a 2xx whose libcurl and status-line
#' statuses disagree ends as `body_too_large`; a 3xx is not followed, because
#' \pkg{ssrfr} keeps no `Location` for it.
#'
#' The fetch asks for `gzip` and no other coding. A body in another one, such as
#' `deflate` or `br`, packed in two layers that `Content-Encoding` names, or in
#' `gzip` that is damaged, cut off, made of several members or followed by
#' other bytes, cannot be unpacked. Unless its status is a
#' 4xx or 5xx, it ends as a `network_error`; a redirect with such a body is not
#' followed either. A transfer that breaks off or runs out of time is a
#' `network_error` or a `timeout` whatever its status.
#'
#' The response header may take up to 64 KiB and 256 fields per hop; a header
#' over either limit is a `network_error`.
#'
#' A 429 or 503 for robots.txt may say when to try again (RFC 9110 section
#' 10.2.3). Each source row keeps the final response's `Retry-After` field
#' value as `retry_after`, as \pkg{ssrfr} delivers it (optional whitespace
#' trimmed, obs-fold unfolded; several fields joined with `", "`), and the
#' delay it asks for as `retry_after_seconds`: the `delay-seconds` value, or
#' an HTTP-date less the response's `Date` (the fetch time when `Date` is
#' absent or invalid), with a date already past giving `0`. The delay is
#' unbounded, since RFC 9110 sets no maximum, so clamp it before waiting.
#' `retry_after_seconds` alone is `NA` when the value is neither form. Only
#' the final response counts, never a redirect before it.
#'
#' `NA` in both columns means the delay is not available, not that none was
#' requested. That is the case when the final response has no `Retry-After`,
#' and also when the fetch ends without a usable final response: a refusal, a
#' transport failure, a redirect error, or a body over `max_bytes` with a 3xx
#' status, an unknown status, or a 2xx whose libcurl and status-line statuses
#' disagree. A 4xx or 5xx whose body exceeds `max_bytes` or cannot be unpacked
#' keeps its status and outcome, but its headers are not available, so its
#' `Retry-After` is `NA` even when the server sent one. `robots_fetch()` never
#' retries: honoring the delay is the caller's choice.
#'
#' Each source row also keeps the final response's `Content-Type` field value
#' as `content_type`, exactly as received (`NA` when absent, when there is
#' no final response, or for a 4xx or 5xx whose body is over `max_bytes` or
#' cannot be unpacked; see "Header values" below), and a heuristic
#' `content_flag` read from the first
#' 4096 bytes of a stored body: `"binary"` (a NUL byte, or at least 8 bytes,
#' and more than 10% of them, not valid UTF-8), `"html"` (a line starting
#' with `<!doctype html`, `<html`, `<head` or `<body`, possibly after an
#' `<?xml ...?>` or `<!-- ... -->` on that line; or a body starting with `<`
#' whose root element, after any leading declarations, comments, end tags and
#' markup declarations, is an HTML or custom element (or is a
#' `<!doctype html`), and that holds `<!doctype html`, `<html`, `<head`,
#' `<body`, `<script` or `<style`
#' anywhere), `"xml"` (any other body starting with `<`, such as a feed or an
#' XML error), `"json"` (the body starts with a JSON object or array), or `NA`.
#' The flag comes from the body alone, never from `content_type`, and changes
#' nothing: the body is matched as it is either way.
#'
#' Each source row also keeps the final response's `Content-Encoding` field
#' value as `content_encoding`, exactly as received (`NA` in the same cases
#' as `content_type`). \pkg{ssrfr} unpacks one layer of `gzip`, so
#' `content_encoding = "gzip"` does not mean the stored body is
#' compressed: `body` holds the decoded bytes. A body still compressed, as when
#' a server serves gzip bytes with no `Content-Encoding` (a `.gz` file as the
#' robots.txt) or packs a body twice and names one layer, is
#' stored that way; [robots_validate_url()] reports it as
#' `compressed_body`, while the matchers, [allowed_by_robots_url()] among
#' them, still read its bytes as rules. Raw deflate and brotli bodies are not
#' detected.
#'
#' To help explain why a robots.txt change seems not to have been picked up,
#' each source row also keeps seven cache fields of the final response,
#' unparsed and exactly as \pkg{ssrfr} delivers them: `cache_control`
#' (`Cache-Control`), `age` (`Age`), `date` (`Date`), `expires` (`Expires`),
#' `etag` (`ETag`), `last_modified` (`Last-Modified`) and `vary` (`Vary`).
#' Several fields of one name are joined with `", "`. `NA` means the field is
#' not available: the final response did not send it, or the fetch ended
#' without a usable final response (the same cases as `Retry-After` above,
#' a 4xx or 5xx whose body is over `max_bytes` or cannot be unpacked included).
#' `""` means the field was sent
#' with an empty value. Only the final response counts, never a redirect
#' before it. Nothing is derived from them: no age, freshness or expiry is
#' computed, and a malformed value is kept as it is. As a rough guide,
#' `Cache-Control` (such as `max-age`), `Expires`, `Date` and `Age` describe
#' how long a cache may reuse this response; `ETag` and `Last-Modified` are
#' validators a cache may use to ask whether its copy is still current; and
#' `Vary` names the request fields a cache may key its copy on. They describe
#' this response only: they do not show what any crawler has cached, when it
#' fetched robots.txt last or when it will fetch it again, and a crawler may
#' apply them differently or not at all (Google documents that it may use
#' `Cache-Control` to set how long it caches robots.txt). The fetch itself
#' is never conditional and nothing is cached between calls. The validation
#' functions do not report these fields; read them from `robots_fetch()`.
#'
#' Each source row also says why a redirect chain ended without a final
#' response, as `terminal_redirect_reason`: `"over_budget"` (one redirect
#' more than `redirect_limit`, so a sixth by default), `"no_location"` (a 3xx
#' that names no target: not a 301, 302, 303, 307 or 308, or an empty or
#' repeated `Location`), `"loop"` (a target already requested),
#' `"empty_authority"` (a `Location` with an empty authority followed by a
#' path, such as `https:///host/robots.txt` or `///host/robots.txt`, not
#' followed: nothing more is requested; a bare
#' `https://` or `//` is refused as `"parse"` instead), `"downgrade"` (an
#' `https` to `http` redirect, refused
#' under `safety_level = "strict"`),
#' `"non_http_target"` (a redirect to a scheme other than `http` or `https`,
#' refused), or `"none"` for every other outcome, a redirect followed to its
#' end included. A refusal by the guard sets `safety_block_reason` to its
#' reason code, the same value the v1 evidence of [robots_evaluate_url_v1()]
#' carries (such as `"loopback"`, `"private"` or `"cloud-metadata"`, and
#' `"https_downgrade"` or `"scheme"` for the two refused redirects); it is
#' `NA` when nothing was refused. The codes are \pkg{ssrfr}'s, with one spelled
#' differently: `"https_downgrade"` is its `downgrade`.
#'
#' `timeout` is one budget for the whole chain of one origin, redirects
#' included, rounded up to whole seconds; each connection attempt also gets at
#' most `connect_timeout` seconds, three by default. `redirect_limit` bounds
#' the number of redirects, not their time: raise `timeout` with it, or a
#' longer chain runs out of time first. Three things can make a fetch overrun
#' it: the time spent between hops in robotstxtr's own code is not counted; the
#' system resolver cannot be interrupted, so a slow DNS answer is only noticed
#' once it returns; and a step of unpacking a `gzip` body, which cannot be
#' interrupted either, may take some tenths of a second for each MiB received.
#'
#' @param url A character vector of target URLs. May have length zero (an empty
#'   result is returned). A wrong R type is a call-level error.
#' @param timeout A single positive, finite numeric total timeout in seconds per
#'   origin, including redirects, rounded up to whole seconds. Defaults to
#'   `10`.
#' @param max_bytes A single positive, finite, whole-number decoded-body byte
#'   limit no greater than `.Machine$integer.max`, coerced to integer and
#'   recorded on each source row. A whole-number double (for example `524288`)
#'   is accepted; fractional, non-positive, out-of-range, or non-scalar values
#'   are call-level errors. Defaults to `524288L` (512 KiB). RFC 9309 section
#'   2.5 asks a crawler to parse at least 500 KiB (`512000` bytes) of a
#'   robots.txt file; a smaller value is accepted but falls below that floor.
#' @param fetch_user_agent `NULL` (use the package fetch user agent) or a single
#'   non-empty character HTTP user agent to send instead. It must be a valid
#'   HTTP field value: no control character, and no leading or trailing
#'   whitespace. It is the only header you can set: no other header, cookie or
#'   login is taken or sent. For a site behind a login, read its
#'   `robots.txt` yourself and give the text to [robots_evaluate_text_v1()],
#'   or to [robots_validate_text()] to validate it.
#' @param safety_level A single string: what the fetch may do on the network,
#'   whatever ruleset reads the outcome. `"strict"`, the default, refuses an
#'   `https` to `http` redirect and every address the guard refuses.
#'   `"crawler"` fetches as a public crawler does: it follows an `https` to
#'   `http` redirect as an ordinary hop within `redirect_limit`, and
#'   still refuses every address the guard refuses. Any other value is a
#'   call-level error.
#' @param fetch_allow_ranges A character vector of CIDR ranges, such as
#'   `"10.0.0.0/8"` or `"fd00::/8"`, whose addresses are fetched although the
#'   guard would refuse them, at either safety level: for example to read
#'   `robots.txt` from a trusted intranet host, or from a server on your own
#'   machine with `c("127.0.0.0/8", "::1/128")`. Defaults to `character()`,
#'   which reopens nothing. List the smallest range that works: it is open on
#'   every port, and to redirects too, so any site you fetch from can send the
#'   request to an address in it. Each entry is an address and a prefix length
#'   with no host bits set. The metadata host names are never reopened, and an
#'   entry naming exactly one cloud-metadata endpoint (such as
#'   `"169.254.169.254/32"`) is a call-level error, as is `NA`, an empty
#'   string or any other entry the guard cannot read.
#' @param destination_robots A single logical, `FALSE` by default. `TRUE`
#'   also reads the redirect destination's own robots.txt when an origin's
#'   robots.txt request ended on another site; see "Destination robots.txt"
#'   in [robots_fetch()].
#'   Any other value is a call-level error, raised before any request.
#'
#' @param capture Optional fresh [robots_capture()] collector. The default
#'   `NULL` keeps no additional evidence. The returned object is unchanged.
#'   Both the ordinary result and private evidence can contain secrets.
#' @param redirect_limit A single whole number from 0 to
#'   `.Machine$integer.max`: the most redirects one origin's chain follows.
#'   Defaults to `5L`, the number RFC 9309 section 2.3.1.2 asks crawlers to
#'   follow at least and Google documents following; `0` follows none. Every
#'   hop is checked by the guard, whatever the limit. Above five the fetch can
#'   reach a file Google may never read: see "Redirect limit" in
#'   [robots_fetch()].
#' @param connect_timeout `NULL` or a single positive, finite number of
#'   seconds, rounded up to whole seconds: the most each connection attempt
#'   may take. `NULL`, the default, is 3 seconds. It is never more than
#'   `timeout`, which still covers the whole chain, so a larger value is
#'   lowered to it.
#'
#' @section Header values:
#' `content_type`, `content_encoding`, `retry_after` and the seven cache
#' fields are kept byte for byte, so a server can put bytes in them that are
#' not valid UTF-8. R marks such a value as `"bytes"`, and `write.csv()`,
#' `table()` and `order()` then stop with an error for the whole column.
#' Convert the column first:
#' `iconv(x$robots$content_type, "UTF-8", "UTF-8", sub = "byte")` writes the
#' byte FF as `<ff>` and leaves the other values as they are.
#'
#' @section Redirect limit:
#' No standard sets a maximum number of redirects for robots.txt, so the limit
#' is the caller's to set. Crawlers differ: Google documents following five
#' and then reading the site as having no robots.txt, Bing was observed
#' following ten and then doing the same, and the WHATWG Fetch limit for
#' browsers is 20. A chain of more than five redirects that a higher limit
#' follows is reported as what it reached, with its `redirect_count`, not as
#' what an engine would have read.
#' [robots_evaluate_url_v1()] keeps the two apart: under a ruleset whose
#' engine stops earlier, the row is decided as for a chain over that engine's
#' limit, listed in `robots_engine_contract_v1()$redirect_limits`.
#' [robots_validate_url()] reports such a file as
#' `redirect_past_engine_limit`. [allowed_by_robots_url()] applies Google's
#' matcher to the file reached, however long the chain, so a `redirect_count`
#' above 5 on its source row means the decision is not Google's.
#'
#' @section Destination robots.txt:
#' A robots.txt request that redirects to another site often lands on an HTML
#' page, so the origin reads as having no rules. With
#' `destination_robots = TRUE`, an origin row whose fetch ended with a final
#' response (an `effective_url` and an `http_status`, whatever the status) on
#' another registrable domain (the test [robots_validate_url()]'s
#' `redirect_cross_site` uses), and not on that site's own `/robots.txt`
#' (whatever its query or fragment), gets a follow-up read of
#' `scheme://host[:port]/robots.txt` built from `effective_url`, the host's
#' trailing root dot dropped. It runs through the same acquisition path and
#' safety policy as every origin (the guard, `safety_level`,
#' `fetch_allow_ranges`, `timeout`, `max_bytes` and `fetch_user_agent`), so a
#' destination the guard refuses is reported as `ssrf_blocked` and never
#' fetched. Each distinct destination robots.txt URL is read once per call,
#' however many origins land on it. The one reuse is a destination robots.txt
#' URL the same call also fetched as an origin: that origin's result is used,
#' with no second request, and copied into its `destinations` row, body
#' included, so the body is stored there once more. Any other destination is
#' read fresh, even when an origin's redirect chain passed through that URL.
#' A destination is never followed up in turn: one whose robots.txt
#' redirects again is reported as it ended.
#'
#' The destination's file never governs the origin: `map` and `robots` are
#' exactly those of a call without the argument, and the file reached still
#' decides the origin. The destination's rows are evidence for the caller to
#' weigh, under `source_type = "redirect_destination"`. With the default
#' `FALSE` nothing is requested beyond the origins and the result has no
#' destination component.
#'
#' @return An S3 object of class `robots_fetches`: a named list with two
#'   components, `map` (one row per input URL, in input order: `input_id`,
#'   `url`, `robots_url`, `source_id`, `http_status`, `fetch_outcome`, and
#'   `error_stage`, `error_class` and
#'   `error_message` for an invalid URL or a failed fetch) and `robots` (one
#'   row per fetched source, with the fetched body stored once as a raw vector
#'   in `robots$body`, and the final response's `Retry-After` as the character
#'   `retry_after` and the double `retry_after_seconds`, its `Content-Type` as
#'   the character `content_type`, the character `content_flag`, its
#'   `Content-Encoding` as the character `content_encoding`, its cache
#'   fields as the character `cache_control`, `age`, `date`, `expires`,
#'   `etag`, `last_modified` and `vary`, the logical `body_truncated`, the
#'   character `terminal_redirect_reason` and `safety_block_reason`, the
#'   limits used as the integer `redirect_limit` and the double
#'   `connect_timeout` (in seconds), and the
#'   list `redirect_hops`, which holds one list per source of the redirects
#'   met, each a list of `from_url`, `status` and `location_target`; the first
#'   `redirect_count` of them were followed). With `destination_robots =
#'   TRUE` it has two more: `destinations`, one row per destination read,
#'   with the columns of `robots`, `source_type = "redirect_destination"` and
#'   source IDs `destination_1`, `destination_2`, and so on; and
#'   `destination_map`, one row per origin followed up, linking its
#'   `origin_source_id` to its `destination_source_id`.
#'
#' @examples
#' # A refused origin is decided before any request, so this runs offline.
#' # Both URLs share one fetch-origin, which is refused once; the invalid URL
#' # is never fetched.
#' robots_fetch(c("http://127.0.0.1/", "http://127.0.0.1/private", "not-a-url"))
#'
#' if (interactive()) {
#'   # robots_fetch() performs live HTTP. Both URLs share one fetch-origin, so
#'   # https://example.com/robots.txt is fetched once.
#'   robots_fetch(c("https://example.com/", "https://example.com/private"))
#' }
#'
#' @seealso [allowed_by_robots_url()] to fetch and match in one step.
#' @export
robots_fetch <- function(url, timeout = 10, max_bytes = 524288L,
                         fetch_user_agent = NULL, safety_level = "strict",
                         fetch_allow_ranges = character(),
                         destination_robots = FALSE, capture = NULL,
                         redirect_limit = 5L, connect_timeout = NULL) {
  # --- Call-level input validation / shared fetch controls (PRD 6.6). --------
  # destination_robots first, in all three entry points (ROBO-ybhwztid).
  validate_destination_robots(destination_robots)
  given <- url
  url <- validate_url_type(url)
  settings <- checked_fetch_settings(
    timeout = timeout, max_bytes = max_bytes,
    fetch_user_agent = fetch_user_agent,
    safety_level = safety_level, fetch_allow_ranges = fetch_allow_ranges,
    redirect_limit = redirect_limit, connect_timeout = connect_timeout,
    limits_last = FALSE
  )

  if (!is.null(capture)) {
    capture_start(capture, settings, destination_robots, given)
  }
  # --- Per-element fetch-origin (PRD 6.3). A URL is fetch-eligible only when it
  # has a grouping key; otherwise it is input-invalid and never fetched.
  origin <- robots_origin_key(url)
  eligible <- !is.na(origin)
  fetched <- fetch_sources(origin, eligible, settings, capture)

  # --- Per-input map (one row per input URL, in input order). ---------------
  columns <- fetched$columns
  columns$error_stage[!eligible] <- "origin"
  columns$error_class[!eligible] <- "robots_invalid_url"
  columns$error_message[!eligible] <-
    "URL is missing, empty, malformed, or not HTTP(S)."
  map <- data.frame(
    input_id = seq_along(url), url = url, columns, stringsAsFactors = FALSE
  )

  # After the map, so an input the map cannot hold costs no further request.
  followed <- if (destination_robots) {
    destination_follow_ups(
      fetched$robots, fetched$results, settings, fetched$policy, capture
    )
  }
  out <- new_robots_fetches(map, fetched$robots, followed)
  if (!is.null(capture)) {
    capture_write(capture, capture_finish(capture, out))
  }
  out
}

# The fetch stage robots_fetch() and allowed_by_robots_url() share: every
# distinct origin of the eligible inputs, each acquired once
# (acquire_batch()). Returns `results`, acquire_robots()'s own, and `robots`,
# one row for each; `columns`, the source columns of each input; and the
# `policy` of the requests. An input
# without a source is `input_invalid` there, with NA errors: the caller knows
# why it is invalid.
fetch_sources <- function(origin, eligible, settings, capture = NULL) {
  batch <- acquire_batch(origin, eligible, settings, capture)
  robots <- robots_source_frame(
    batch$source_ids, "fetched", batch$robots_urls, batch$results, settings
  )
  columns <- lapply(robots[c(
    "source_id", "robots_url", "http_status", "fetch_outcome", "error_stage",
    "error_class", "error_message"
  )], `[`, batch$source_index)
  columns$fetch_outcome[is.na(batch$source_index)] <- "input_invalid"
  list(
    results = batch$results, robots = robots, columns = columns,
    policy = batch$policy
  )
}

# The destination robots.txt URL of an origin row whose fetch ended with a
# final response on another site (redirect_site_key(), as the
# `redirect_cross_site` diagnostic reads it) other than at that site's own
# /robots.txt; NA otherwise (ROBO-ybhwztid).
destination_robots_url <- function(robots_url, effective_url, http_status) {
  if (is.na(effective_url) || is.na(http_status)) {
    return(NA_character_)
  }
  from <- redirect_url_parts(robots_url)
  to <- redirect_url_parts(effective_url)
  if (is.null(from) || is.null(to) ||
        identical(redirect_site_key(from$host), redirect_site_key(to$host))) {
    return(NA_character_)
  }
  if (!is.na(robots_url_key(effective_url))) {
    return(NA_character_)
  }
  destination_origin(effective_url)
}

# robots_origin() of a URL, its host's trailing root dot dropped: a fully
# qualified name is the same host (as redirect_url_parts() and ssrfr read
# it), so `example.net.` keys as `example.net`.
destination_origin <- function(url) {
  sub(
    "^([a-z]+://[^/]*[^./])\\.((:[0-9]+)?/robots\\.txt)$", "\\1\\2",
    robots_origin(url)
  )
}

# The robots.txt URL a request URL stands for, normalized as
# destination_origin() does it (scheme and host case, IDN host, default
# port, root dot), when its path is /robots.txt, whatever its query or
# fragment; NA for any other path.
robots_url_key <- function(url) {
  parts <- redirect_url_parts(url)
  if (is.null(parts) || !identical(parts$path, "/robots.txt")) {
    return(NA_character_)
  }
  destination_origin(url)
}

# One read per distinct destination robots.txt URL, in first-occurrence
# order, through acquire_robots() and `policy`, the call's own. A URL the call
# already fetched as an origin reuses that result and makes no request
# (PRD 6.5: each robots URL exactly once per call); any other is read
# fresh, even when an origin's redirect chain passed through it. Destination
# rows are never followed up in turn. Returns the `destinations` frame and
# the `destination_map` link frame.
destination_follow_ups <- function(robots, results, settings, policy,
                                   capture = NULL) {
  wanted <- vapply(seq_len(nrow(robots)), function(i) {
    destination_robots_url(
      robots$robots_url[[i]], robots$effective_url[[i]],
      robots$http_status[[i]]
    )
  }, character(1L))
  distinct <- unique(wanted[!is.na(wanted)])
  ids <- sprintf("destination_%d", seq_along(distinct))
  read <- lapply(seq_along(distinct), function(i) {
    robots_url <- distinct[[i]]
    k <- match(robots_url, robots$robots_url)
    if (!is.na(k)) {
      if (!is.null(capture)) {
        capture_write(capture, {
          capture$links[[ids[[i]]]] <- robots$source_id[[k]]
        })
      }
      return(results[[k]])
    }
    acquire_robots(
      robots_url, settings, capture = capture, source_id = ids[[i]],
      policy = policy
    )
  })
  linked <- which(!is.na(wanted))
  list(
    destinations = robots_source_frame(
      ids, "redirect_destination", distinct, read, settings
    ),
    destination_map = data.frame(
      origin_source_id = robots$source_id[linked],
      destination_source_id = ids[match(wanted[linked], distinct)],
      stringsAsFactors = FALSE
    )
  )
}

# The `robots` source frame: one row per acquire_robots() result, with
# `source_ids` and `robots_urls` naming each row and `source_type` the
# role every row shares. The one column builder for every source frame,
# so `robots` and `destinations` cannot drift (ROBO-ybhwztid).
robots_source_frame <- function(source_ids, source_type, robots_urls,
                                results, settings) {
  n_src <- length(results)
  robots <- data.frame(
    source_id = source_ids,
    source_type = rep(source_type, n_src),
    robots_url = robots_urls,
    effective_url = vapply(results, function(r) r$effective_url,
                           character(1L)),
    http_status = vapply(results, function(r) r$http_status, integer(1L)),
    fetch_outcome = vapply(results, function(r) r$fetch_outcome, character(1L)),
    redirect_count = vapply(results, function(r) r$redirect_count, integer(1L)),
    body_size = vapply(results, function(r) r$body_size, integer(1L)),
    timeout = rep(settings[["timeout"]], n_src),
    max_bytes = rep(settings[["max_bytes"]], n_src),
    error_stage = vapply(results, function(r) r$error_stage, character(1L)),
    error_class = vapply(results, function(r) r$error_class, character(1L)),
    error_message = vapply(results, function(r) r$error_message, character(1L)),
    retry_after = vapply(results, function(r) r$retry_after, character(1L)),
    retry_after_seconds = vapply(
      results, function(r) r$retry_after_seconds, numeric(1L)
    ),
    content_type = vapply(results, function(r) r$content_type, character(1L)),
    content_flag = vapply(results, function(r) r$content_flag, character(1L)),
    # The final response's Content-Encoding, raw (ROBO-rozvglkd).
    content_encoding = vapply(
      results, function(r) r$content_encoding, character(1L)
    ),
    # The final response's cache fields, raw (ROBO-zleohwyz).
    cache_header_frame(results),
    body_truncated = vapply(
      results, function(r) r$body_truncated, logical(1L)
    ),
    # Why a redirect chain ended, and the guard's refusal code
    # (ROBO-bsloeclp; design/engine-profiles.md section 2).
    terminal_redirect_reason = vapply(
      results, function(r) r$terminal_redirect_reason, character(1L)
    ),
    safety_block_reason = vapply(
      results, function(r) r$safety_block_reason, character(1L)
    ),
    # The chain limits the fetch used.
    redirect_limit = rep(settings[["redirect_limit"]], n_src),
    connect_timeout = rep(settings[["connect_timeout"]], n_src),
    stringsAsFactors = FALSE
  )
  # The redirect hop log, as the v1 evidence keeps it (ROBO-cscdbael).
  robots$redirect_hops <- lapply(results, function(r) r$redirect_hops)
  # `body` is a list-of-raw column: each fetched body stored once per frame;
  # a `destinations` row reusing an origin's result holds a copy of its body.
  robots$body <- lapply(results, function(r) r$body)
  robots
}

#' Construct a `robots_fetches` object
#'
#' Internal low-level constructor. Assembles the two primary components into the
#' `robots_fetches` S3 object and stamps the package version as an attribute. No
#' validation of column shape is performed here; callers build conforming `map`
#' and `robots` frames.
#'
#' @param map A data frame with one row per input URL, in input order.
#' @param robots A data frame with one row per fetched source.
#' @param destinations `NULL`, or the list of `destinations` and
#'   `destination_map` frames an opted-in call adds (ROBO-ybhwztid).
#'
#' @return An S3 object of class `robots_fetches`.
#' @keywords internal
#' @noRd
new_robots_fetches <- function(map, robots, destinations = NULL) {
  structure(
    c(list(map = map, robots = robots), destinations),
    class = "robots_fetches",
    package_version = as.character(getNamespaceVersion("robotstxtr"))
  )
}

#' Print a `robots_fetches` object
#'
#' Prints a compact one-line header (input and source counts), a count of each
#' fetch outcome and a preview of up to ten input-map rows: row number, source,
#' status and outcome. URLs, error messages and body values are never shown.
#' Returns the object invisibly.
#'
#' @inheritParams print.robots_decisions
#' @param x A `robots_fetches` object.
#'
#' @return `x`, invisibly.
#' @examples
#' # A robots_fetches object comes from robots_fetch(). A refused origin needs
#' # no network, so this runs offline.
#' fetches <- robots_fetch("http://169.254.169.254/page")
#' print(fetches)
#' # The URLs are in the tables.
#' fetches$map$url
#' @seealso [robots_display] for what a display leaves out and how to see it.
#' @export
print.robots_fetches <- function(x, ...) {
  display_header(x)
  if (display_has_rows(x$map)) {
    cat("  outcomes: ", display_tally(x$map$fetch_outcome), "\n", sep = "")
    display_preview(
      x$map[c("input_id", "source_id", "http_status", "fetch_outcome")]
    )
    display_hint(x, "map", "robots")
  }
  invisible(x)
}
