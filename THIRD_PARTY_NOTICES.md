# Third-Party Notices and Acknowledgments

Project: robotstxtr
Copyright (c) 2026 Bart Turczynski
Contact: bartek+robotstxtr@turczynski.pl

## Vendored source

The faithful Google robots.txt matcher is bundled as vendored C++ source
compiled into the package:

- `src/robots.cc`, `src/robots.h`, `src/reporting_robots.cc`,
  `src/reporting_robots.h`.
  - Immediate source: https://gitlab.com/bart-turczynski/robotstxt-cpp
    @ commit `1cb8b047d81dfa0e9c1a1549b269fb5f196756c9` (private repository;
    the pinned commit is the durable identifier)
  - Upstream baseline: https://github.com/google/robotstxt
    @ commit `22b355ff855419e6a3ff8ff09c0ad7fdb17116f9`
  - License: Apache License 2.0. Each file carries Google LLC's copyright
    notice, kept from upstream or, for the two reporting files that upstream
    ships without a per-file header, added from its repository license.

The binding notice and the full Apache License 2.0 text ship with the package
at `inst/NOTICE` and `inst/APACHE-2.0-LICENSE`. See `inst/PROVENANCE` for the
vendored-file manifest and pinned commits.

## Unicode data

`R/invisible-class-ucd.R` holds 474 records made from `UnicodeData.txt` and
`DerivedCoreProperties.txt` of the Unicode Character Database, version 17.0.0.

- Copyright: Unicode, Inc.
- License: Unicode License V3; its text ships with the package in
  `inst/COPYRIGHTS`.
- Source: https://www.unicode.org/Public/17.0.0/ucd/

## Third-party R packages

- `rurl` (`Imports`): used to construct `robots.txt` fetch origins from URLs.
  - Homepage: https://gitlab.com/bart-turczynski/rurl
  - License: MIT
- `ssrfr` (`Imports`): used for the `robots.txt` HTTP fetches and their guard
  against server-side request forgery.
  - Homepage: https://gitlab.com/bart-turczynski/ssrfr
  - License: MIT
- `punycoder` (`Imports`): used to normalize host names in the origin key.
  - Homepage: https://gitlab.com/bart-turczynski/punycoder
  - License: MIT
- `cpp11` (`LinkingTo`): used for the R/C++ interface layer.
  - Homepage: https://cran.r-project.org/package=cpp11
  - License: MIT
