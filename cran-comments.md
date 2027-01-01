This is an update of robotstxtr, from 0.3.1 to 0.4.0.

It needs 'ssrfr' 1.1.0, which has the same maintainer. I submit robotstxtr once
CRAN serves that version.

## R CMD check results

0 errors | 0 warnings | 1 note

* `checking CRAN incoming feasibility`:

      The BugReports field in DESCRIPTION has
        https://gitlab.com/bart-turczynski/robotstxtr/-/work_items
      which should likely be
        https://gitlab.com/bart-turczynski/robotstxtr/-/work_items/issues
      instead.

  The address is correct: it is the package's issue tracker, and it answers
  200. Uwe Ligges described this NOTE on 2026-10-23, for 'pslr' 1.2.2, as a bug
  in the check for GitLab.

## Test environments

RESULTS PENDING

TO FILL IN BEFORE SUBMISSION, not run yet:

* the check with ssrfr 1.1.0 as CRAN serves it, on Linux and macOS:
* win-builder, R-devel, R release and R-oldrelease:
* macOS builder:
* R-hub:

The tests fetch only from a server that they start on the same machine. On CRAN
a short set of them runs, one file at a time.

## Changes that can affect users

`NEWS.md` lists them all, the ones that can break code first. The main ones:

* The `ssrf_guard` argument is gone. Passing it is an error; the new
  `fetch_allow_ranges` lists the internal address ranges that a fetch may reach.
* 'ssrfr' replaces 'httr2' for every request, so fetches never use a proxy, and
  mocks made with 'httr2' no longer reach the package.
* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` refuse crawler names
  outside the grammar of RFC 9309, and tidy a URL's path before they match it.
* The validator has many new checks, so a file that was `valid` can now get
  `warning`.

'punycoder' is new in Imports.

## Bundled code

The copyright holders are the same as in 0.3.1, but for one addition: the
validator uses a small table made from the Unicode Character Database.
`inst/COPYRIGHTS` has its notice and license.

## Reverse dependencies

None on CRAN.
