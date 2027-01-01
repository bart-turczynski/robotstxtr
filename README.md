
<!-- README.md is generated from README.Rmd. Please edit that file and run
     devtools::build_readme() to regenerate README.md. -->

# robotstxtr <img src="man/figures/logo.png" align="right" height="139" alt="hex logo, white on black" />

<!-- badges: start -->

[![CRAN
status](https://www.r-pkg.org/badges/version/robotstxtr)](https://CRAN.R-project.org/package=robotstxtr)
[![CRAN
downloads](https://cranlogs.r-pkg.org/badges/robotstxtr)](https://CRAN.R-project.org/package=robotstxtr)
[![CRAN
checks](https://badges.cranchecks.info/worst/robotstxtr.svg)](https://cran.r-project.org/web/checks/check_results_robotstxtr.html)
[![r-universe](https://bart-turczynski.r-universe.dev/robotstxtr/badges/version)](https://bart-turczynski.r-universe.dev/robotstxtr)
[![Pipeline](https://gitlab.com/bart-turczynski/robotstxtr/badges/main/pipeline.svg)](https://gitlab.com/bart-turczynski/robotstxtr/-/pipelines)
[![Coverage](https://gitlab.com/bart-turczynski/robotstxtr/badges/main/coverage.svg)](https://gitlab.com/bart-turczynski/robotstxtr/-/pipelines)
[![Docs](https://img.shields.io/website?url=https%3A%2F%2Fbart-turczynski.gitlab.io%2Frobotstxtr%2F&label=docs&logo=gitlab&logoColor=white&up_message=pkgdown&up_color=1f75cb)](https://bart-turczynski.gitlab.io/robotstxtr/)
[![Lifecycle:
experimental](https://img.shields.io/badge/lifecycle-experimental-orange.svg)](https://lifecycle.r-lib.org/articles/stages.html#experimental)
[![Project Status:
Active](https://www.repostatus.org/badges/latest/active.svg)](https://www.repostatus.org/#active)
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.23018995.svg)](https://doi.org/10.5281/zenodo.23018995)
[![OpenSSF Best
Practices](https://www.bestpractices.dev/projects/15192/badge)](https://www.bestpractices.dev/projects/15192)
[![License](https://img.shields.io/gitlab/license/bart-turczynski%2Frobotstxtr)](https://gitlab.com/bart-turczynski/robotstxtr/-/blob/main/LICENSE.md)
[![Dependencies](https://tinyverse.netlify.app/badge/robotstxtr)](https://CRAN.R-project.org/package=robotstxtr)
[![Last
commit](https://img.shields.io/gitlab/last-commit/bart-turczynski%2Frobotstxtr)](https://gitlab.com/bart-turczynski/robotstxtr/-/commits/main)
<!-- badges: end -->

Faithful `robots.txt` parsing and URL-allowed decisions for R, powered
by Google’s own matcher.

`robotstxtr` evaluates whether a URL may be crawled according to a
site’s `robots.txt` rules. It wraps a vendored, upstream-test-validated
snapshot of Google’s open-source C++ `robots.txt` parser and matcher. By
default, decisions are those of Google’s open-source matcher, including
the quirky parts (longest-match wins, `Allow`-beats-`Disallow` ties,
`*`/`$` wildcards, case-sensitive paths, percent-escape
canonicalization). Googlebot itself can differ.

The package can also fetch `robots.txt` for you under a deterministic,
conservative policy, through the `ssrfr` guard against server-side
request forgery, construct fetch origins with `rurl`, and return richly
typed, vectorized decisions with per-rule match metadata.

robotstxtr is an independent project. It is not affiliated with,
endorsed by or sponsored by Google, Microsoft, Yandex, OpenAI, Anthropic
or any other company whose crawlers or software it names.

## Installation

Install the released version from CRAN:

``` r
install.packages("robotstxtr")
```

To try a fix or a feature before its release, install the development
version from r-universe:

``` r
install.packages(
  "robotstxtr",
  repos = c("https://bart-turczynski.r-universe.dev", "https://cloud.r-project.org")
)
```

The development version also lives on GitLab. It can need a newer
version of a dependency, such as `ssrfr`, than CRAN has. `pak` and
`remotes` then install that one from GitLab too, with no extra
repository configuration:

``` r
# with pak
pak::pak("gitlab::bart-turczynski/robotstxtr")

# or with remotes
remotes::install_gitlab("bart-turczynski/robotstxtr")
```

Installing from source compiles the vendored C++ matcher and requires a
C++17 toolchain. Once dependencies have been obtained, installing,
testing, and checking the package does not make live network requests.

## Usage

Match one or more URLs against a `robots.txt` body you already have,
fully offline, with `allowed_by_robots_text()`:

``` r
library(robotstxtr)

robots <- "user-agent: *
disallow: /private
allow: /private/public
"

x <- allowed_by_robots_text(
  robots,
  c(
    "https://example.com/index.html",     # not disallowed  -> TRUE
    "https://example.com/private/report", # under /private  -> FALSE
    "https://example.com/private/public"  # re-allowed      -> TRUE
  ),
  "mybot"
)

x$results[c("url", "allowed", "decision_source")]
#>                                  url allowed decision_source
#> 1     https://example.com/index.html    TRUE   default_allow
#> 2 https://example.com/private/report   FALSE   rule_disallow
#> 3 https://example.com/private/public    TRUE      rule_allow
```

`allowed` is the `TRUE`/`FALSE`/`NA` answer; `decision_source` explains
why.

If you do not already have the `robots.txt` text,
`allowed_by_robots_url()` derives the governing origin, fetches it once
per origin, and matches:

``` r
allowed_by_robots_url("https://example.com/some/page", "mybot")
```

See the “Introduction to robotstxtr” vignette for the full walkthrough,
including match metadata, the fetch policy, and body inspection with
`robots_body()`.

## Validate a robots.txt document

Document validation is separate from URL allow/disallow evaluation.
Validate supplied text (or raw acquisition bytes) with
`robots_validate_text()`:

``` r
validation <- robots_validate_text(
  "user-agent: *\ndisallow: /private\nunknown-field: value\n"
)

validation$documents
validation$diagnostics
```

Use `robots_validate_url()` when the document must first be fetched. It
calls the same deterministic `robots_fetch()` path and validates each
distinct stored raw body once; acquisition limits and failures remain
explicit evidence.

The profile is deliberately named `google-parser-compatible`. It
describes the pinned parser plus conservative structural checks, not
universal crawler or RFC 9309 validity. Validation reports faults in the
file, and rules that a crawler reads in another way than they seem to
say: it does not answer whether a particular URL is allowed, infer
whether rules match the webmaster’s intent, or fetch and check remote
sitemap resources.

## What a file says, and what changed

`robots_parse_text()` lists the groups, rules, `Sitemap` lines and
`Crawl-delay` values of a file you hold, with line numbers, as Google,
Bing or Yandex reads it:

``` r
robots_parse_text(robots)$rules
robots_parse_text(robots, reader = "bing")$rules
```

`robots_ai_crawlers_v1()` (experimental) reports what the file says to
each name on a list of AI crawlers: whether it names the crawler, which
group applies, and whether the crawler may fetch the paths you give:

``` r
report <- robots_ai_crawlers_v1(robots, c("/", "/private/report"))
report$coverage[c("vendor", "token", "path", "named", "url_decision")]
```

`robots_compare_documents()` compares files: by their bytes, by their
rules, and by what each reader decides for a crawler.

``` r
changes <- robots_compare_documents(
  data.frame(
    document_id = c("before", "after"),
    order = 1:2,
    text = c(robots, "user-agent: *\ndisallow: /\n")
  ),
  tokens = "mybot",
  urls = "/private/public",
  derive_probes = FALSE
)
changes$rule_changes[c("to_reader", "change", "type")]
changes$decision_changes[c("to_reader", "from_url_decision", "to_url_decision")]
```

`robots_compare_fetches()` compares what a site answers to different
addresses and HTTP user agents.

## Engine-aware contract

Multi-engine integrations should use the versioned facade,
`robots_evaluate_text_v1()` and `robots_evaluate_url_v1()`, which
selects the engine policy and the matcher (Google, Yandex, Bing or RFC
9309) explicitly and returns explicit non-decisions instead of falling
back to Google. The “Engine-aware contract” vignette walks through it.

## Citation

If you use `robotstxtr` in your work, please cite it. Run
`citation("robotstxtr")` for the current citation, or see
[`CITATION.cff`](https://gitlab.com/bart-turczynski/robotstxtr/-/blob/main/CITATION.cff).

Each release is archived on Zenodo. Cite the concept DOI
[10.5281/zenodo.23018995](https://doi.org/10.5281/zenodo.23018995) to
refer to `robotstxtr` in general; it always resolves to the latest
release. Use the version-specific DOI shown on the [Zenodo
record](https://doi.org/10.5281/zenodo.23018995) for a particular
release.
