# Threat model

## What this project does and where untrusted input enters

robotstxtr is an R package that answers "may this crawler fetch this URL?" from a
`robots.txt` document. Rules are matched by compiled C++17 matchers, a bundled snapshot of
Google's open-source matcher plus Bing and Yandex compatibility matchers, and, for the `rfc9309`
backend and reader only, by a matcher written in R. The package can also fetch `robots.txt` itself over HTTP(S). `rurl` builds the fetch
origins, and every request goes through the `ssrfr` package, which checks the target, resolves
the name once and connects only to an address it checked.

Untrusted input:

- **`robots.txt` bodies** passed as text or raw bytes to `allowed_by_robots_text()`,
  `robots_evaluate_text_v1()`, `robots_validate_text()`, `robots_validate_full()`,
  `robots_inspect_user_agents()`, `robots_ai_crawlers_v1()`, `robots_parse_text()` and
  `robots_compare_documents()` (which also reads local files the caller names). Assume any bytes: invalid UTF-8,
  CR/LF/CRLF mixes, very long lines, huge rule counts, BOMs, a `bytes`-encoded string.
- **Fetched responses** in `robots_fetch()`, `allowed_by_robots_url()`,
  `robots_evaluate_url_v1()`, `robots_validate_url()`, `robots_compare_fetches()` and
  `robots_compare_documents()`: status, header fields (`Location`, `Content-Encoding`,
  `Content-Type`, `Retry-After`), and the body. Fetched bodies reach the Bing and Yandex cores as raw
  bytes, embedded NULs included; `robots_body()` renders the stored bytes.
- **URLs** (the `url` argument of `allowed_by_robots_text()`, `robots_evaluate_text_v1()`,
  `allowed_by_robots_url()`, `robots_evaluate_url_v1()`, `robots_fetch()` and
  `robots_validate_url()`, and the URLs in the comparison functions' tables), parsed by `rurl`,
  by `ssrfr` (with `rurl` and libcurl), and lexically by the package's own C++ request-target
  extractors.
- **Product tokens** (`user_agent`, `robots_product_token`), passed into the matchers.

Trusted: the calling R code and its options (`timeout`, `connect_timeout`, `max_bytes`,
`redirect_limit`, `safety_level`, `fetch_user_agent`, `fetch_allow_ranges`, `matcher_backend`,
`robots_policy_ruleset`), the R session, and the package's
bundled data under `inst/` (conformance corpora, vendor manifests, provenance records).

## Components that matter most / least

Most important: native code that parses untrusted bytes.

- `src/robots.cc`, `src/robots.h`, `src/reporting_robots.cc`, `src/reporting_robots.h`: the
  Google matcher snapshot (fixed 16,664-byte line buffer, pattern matching, path escaping).
- `src/vendor/robotstxtbing/`: the Bing core (physical scanner, directive lexer, parser,
  selection, winner, matcher). Its ceilings are in `include/robotstxtbing/limits.h`.
- `src/vendor/robotstxtyandex/`: the Yandex core (line scanner, lexer, parser IR, crawler
  selector, access matcher).
- The package's own cpp11 glue: `src/matcher_binding.cpp`, `src/collector_binding.cpp`,
  `src/bing_binding.cpp`, `src/yandex_matcher_binding.cpp`, `src/yandex_target_binding.cpp`,
  `src/binding_bytes.h`
  (raw-to-string conversion, UTF-8 checks, `Rf_mkCharLenCE()` encoding marks, body-index
  bounds, byte-preserving request-target extraction, lifetimes of parsed policies).

Also important: `R/match-rfc9309-v1.R`, the `rfc9309` matcher, which parses the same untrusted
bytes, tokens and targets in R. A memory bug is out of its reach; wrong results and slow input
are not.

Also important: the fetch path in R.

- `R/acquire.R` is the only place a request is made. It builds one `ssrfr` policy per origin
  (`acquire_policy()`), prepares and fetches each hop through `ssrfr::ssrf_prepare_hop()` and
  `ssrfr::ssrf_fetch()` (with `robots_capture()` on, `ssrf_prepare_hop_diagnostic()` and
  `ssrf_fetch_private()`, under the same policy), and runs the redirect loop itself: which 3xx is followed, the loop
  check, an empty authority, and the caller's `redirect_limit` (five by default).
- `R/acquire-map.R` turns `ssrfr`'s refusals and failures into the package's outcomes. A code it
  does not know is an error, never a result.
- `R/fetch-policy.R` checks the arguments, `fetch_allow_ranges` included, and
  `R/fetch-settings.R` holds them as one value that must be complete before a hop is prepared.
- `R/robots_origin.R` builds the origin from a URL, `R/body-decode.R` handles NUL bytes before R
  strings, and `R/engine-contract-v1.R`, `R/match-bing-v1.R` and `R/match-yandex-v1.R` dispatch
  to the matchers.

What the guard does on `main`:

- `ssrfr` checks every hop, redirects included, from the start: scheme, credentials, port, the
  spelling of the host, and every address the name resolves to. One refused address refuses the
  whole answer. The connection is pinned to a checked address, so a name cannot be rebound
  between the check and the connection. No proxy is used.
- Every port from 1 to 65535 is allowed, on purpose.
- `safety_level = "strict"`, the default, also refuses an `https` to `http` redirect.
  `"crawler"` follows one, as public crawlers do, and reports an internal address as
  unreachable. It refuses the same addresses as `"strict"`.
- `fetch_allow_ranges`, empty by default, is the only setting that reopens an address. A range
  never reopens a cloud metadata endpoint or host name, and an entry equal to one endpoint is an
  error.
- No argument turns the guard off.

Vendored code is in scope: the Google, Bing and Yandex sources ship in the package and are
compiled into its shared object. They are copied verbatim from pinned upstream commits:
`inst/PROVENANCE` pins the four Google files (a standard-library-only replica of
google/robotstxt), and `inst/vendor/*/PROVENANCE` plus `MANIFEST.dcf` pin the Bing and
Yandex trees with per-file SHA-256, which `R/vendor-manifest-verify.R` and
`dev/verify-*-vendor.R` check, failing the gate on any changed byte. A fix to a vendored
file therefore lands in its upstream library first and is re-vendored under a new pin; it
is never edited in place here.

Out of scope: `dev/`, `data-raw/`, `scripts/`, `design/`, `vignettes/`, test helpers, and
the dependencies (`ssrfr`, `rurl`, `cpp11`, and `raddr` and `curl`/libcurl behind `ssrfr`)
unless robotstxtr uses them unsafely, for example with a policy that admits more than the
caller asked for, or by reading a refusal as a result. A fault in the guard itself belongs to
`ssrfr`; say so in the report, and rate it by what it lets robotstxtr reach.

## How to exercise it

The image has the checkout at `/src`, robotstxtr installed from it (C++ built with
`-g -O1 -fno-omit-frame-pointer` plus the default hardening flags), every Import and
Suggest installed, and `gdb` and `valgrind`. There is no network, but loopback works.
After patching any C/C++ file or header under `src/`, rebuild with
`R CMD INSTALL --preclean /src`: the image build and `test_local()`'s `load_all()` leave
object files in `/src/src`, and `src/Makevars` declares no header dependencies.

- Whole suite: `Rscript -e 'testthat::test_local("/src")'`; one area:
  `Rscript -e 'testthat::test_local("/src", filter = "ssrf")'`. Tests need no internet:
  fetches are scripted at the `ssrfr` boundary (`local_fake_ssrfr()` in
  `tests/testthat/helper-fake-ssrfr.R`) or served by a local `webfakes` server
  (`local_wire_server()` there, used by `test-fetch-wire.R`). The OSV and OSS Index audits
  (`test-osv.R`, `test-security.R`) do nothing unless `FLEET_AUDIT_FILTER` is set.
- Native code under a debugger: `R -d valgrind --vanilla -f repro.R`, and
  `R -d gdb --debugger-args='-batch -ex run -ex bt' -e 'source("repro.R")'` (batch mode
  runs to the crash and prints the backtrace; plain `R -d gdb` waits at a `(gdb)` prompt).
- Entry points from `Rscript -e`:

  ```r
  library(robotstxtr)
  f <- "/src/inst/yandex-corpus/bodies/ydx-05-ties-wildcards.txt"
  body <- rawToChar(readBin(f, "raw", file.size(f)))
  allowed_by_robots_text(body, "https://example.com/a?b", "Googlebot")
  robots_evaluate_text_v1(body, "https://example.com/a", robots_product_token = "bingbot",
    robots_policy_ruleset = "bing", matcher_backend = "bing")      # or "Yandex", "yandex"
  robots_validate_text(body)
  robots_fetch("http://[::ffff:7f00:1]/")$robots$safety_block_reason  # refused, no request
  ```

- Raw bytes, NULs included, straight into the Bing and Yandex cores:
  `robotstxtr:::bing_evaluate_batch(list(bytes), 1L, "bingbot", list(charToRaw("/x")))` and
  `robotstxtr:::yandex_evaluate_checked_batch(list(bytes), 1L, "Yandex", list(charToRaw("/x")))`.
- A real request needs a local server and `fetch_allow_ranges = "127.0.0.0/8"`; copy
  `local_wire_server()` from `tests/testthat/helper-fake-ssrfr.R`.
- Corpora worth reusing: `inst/bing-corpus/` and `inst/yandex-corpus/` (bodies plus
  `cases.json`), the RFC 9309 and per-engine cases in `tests/spec/`, the table of refused
  targets in `test-ssrf-guard.R`, the size and pattern limits in `test-adversarial-limits.R`.

## How you rate severity

- **Critical**: memory corruption in the Google, Bing or Yandex C++ or in the package glue,
  reachable from a `robots.txt` body, URL or product token given to an exported function or
  from a fetched response. An SSRF-guard bypass that reaches loopback (`127.0.0.0/8`, `::1`)
  or a cloud metadata endpoint (`ssrfr::ssrf_vocabulary("provider_endpoints")`, such as
  `169.254.169.254` and `fd00:ec2::254`, or a name such as `metadata.google.internal`) with
  the default `fetch_allow_ranges = character()`, on the first request or on any redirect hop.
- **High**: any other out-of-bounds read or write, use-after-free or uninitialized read
  reachable from untrusted input, even without a demonstrated exploit. A guard bypass to a
  private, link-local, shared (`100.64.0.0/10`), this-network or other blocked range,
  including a literal or IPv4-in-IPv6 spelling the guard misclassifies, and a name whose
  resolved address is not the one connected to (DNS rebinding). A URL that the guard reads as
  one host while libcurl connects to another. A redirect that escapes the scheme check or, under
  `safety_level = "strict"`, the HTTPS-to-HTTP refusal. A metadata endpoint reopened by a
  `fetch_allow_ranges` entry.
- **Medium**: denial of service from small untrusted input: a body or URL that makes a
  matcher take unbounded CPU or memory (the Bing core is meant to stop at
  `kMaxMatcherWorkUnits`; the Google and Yandex matchers have no work cap. The `rfc9309`
  matcher's work on a rule grows with path length times rule length, as Google's does, but it is
  R code and repeats a rule for up to 144 readings of the standard, each with and without letter
  case. Past `rfc9309_work_limit_v1()` of that work it tries no further readings. The
  first reading always runs in full, so a file of 500 KB made of `a*` against a path of 8,000
  octets can still take minutes; only refusing to answer would bound that. One more reading can
  start just below the limit, and the work outside rule matching is bounded by the 512 readings
  alone), a compressed
  response whose decoded size gets past `max_bytes`, a fetch that escapes `timeout` or
  `redirect_limit`, or a crash of the R process (segfault, `std::terminate`, an
  uncaught C++ exception), as opposed to a classed R error.
- **Low**: wrong results with no security consequence: an allow/disallow that diverges from
  RFC 9309 or from the upstream engine the backend replicates (robots.txt is advisory, not
  access control; report these, they matter for fidelity). Problems that need
  a range listed in `fetch_allow_ranges`, a hostile `fetch_user_agent`, `timeout`,
  `redirect_limit` or `max_bytes`, or a defect in an internal `robotstxtr:::` routine that needs malformed index or length arguments
  (an out-of-range `body_index`, mismatched list lengths). A hostile body or target fed to
  a native core through such a call, as in the Bing and Yandex examples above, rates as if
  it had been fetched.

## Anything to leave alone

- Classed R errors (`robotstxtr_error` subclasses from `robots_abort()`) on wrong argument
  types, lengths or values: documented call-level validation, not a crash.
- Ranges the caller lists in `fetch_allow_ranges`: an explicit, documented opt-in for trusted
  intranet hosts. A metadata endpoint or host name it reopens is still a bypass.
- Internal networks that no address range marks as internal: a public address that only the
  local network can reach, or a NAT64 prefix a deployment configured itself. Names that resolve
  to a refused address, `localhost` and `*.localhost`, and DNS rebinding are the guard's job and
  in scope.
- For the Google matcher and its parse collector a line ends at its first NUL byte
  (`R/body-decode.R`), as in Google's parser; `robots_body()` drops NUL bytes from its preview.
  `robots_validate_text()` flags each line carrying one as a `nul_byte` error.
- At its ceilings (`limits.h`) the Bing core returns a parse or evaluation status and no
  decision. Under the `yandex` ruleset a fetched body over 512,000 bytes is allow-all
  (`yandex_file_over_512000_bytes`, `design/engine-profiles.md`) and never parsed.
  Non-decisions (`capability_unavailable`, `input_invalid`, `fetch_unknown`,
  `invalid_request_target`) are the contract, not failures to decide.
- The Bing backend records `bingbot` and `adidxbot`, the Yandex backend `YandexBot`, `Yandex`
  and `YandexAdditionalBot`. Any other token of ASCII letters, `_` and `-` gets that core's
  generic group selection, and the Google backend applies Google semantics to it. The
  `robots_evaluate_*_v1()` functions give no decision for a token outside that grammar. The
  `allowed_by_robots_*()` functions pass any non-empty token to the Google matcher as given.
- HTTP-to-HTTPS redirect upgrades are allowed at both safety levels, and HTTPS-to-HTTP
  redirects under `safety_level = "crawler"`.
- Style or whitespace in vendored files, and outdated dependencies with no reachable path.

Patches: minimal R (base R and the existing imports, classed errors via `robots_abort()`, no new
dependency) or C++17 fixes in the package's style. For a vendored file, give the patch
against the file here and say it has to land upstream and be re-vendored. Add a `testthat`
regression test next to the existing tests for the area (for example `test-ssrf-guard.R`,
`test-binding-bing.R`, `test-binding-yandex.R`), with no
live network. When the fix is a conformance fix, add a `NEWS.md` entry under the development
version that cites the standard and clause (for example RFC 9309 §2.2.2).
