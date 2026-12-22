# Offline reader coverage

Run from the root of a development checkout with pkgload and jsonlite.

```sh
Rscript --vanilla tools/reader-coverage.R
Rscript --vanilla -e 'Sys.setenv(MAKEFLAGS="-j1", TESTTHAT_CPUS="1")' -e 'testthat::test_local(filter="^(spec-reader-map|ai-reader-evidence)$")'
```

The report indexes the current source contract. It runs no crawler and prints
no probe hosts. It lists the compliance, group-boundaries, vendor corpus and
AI scorers separately because their inputs overlap. A count is the size of a
scope. Run the corresponding tests for a result.

The [pilot](families/group-boundaries.json) owns its three profile targets.
[reader-map.R](reader-map.R) joins those to the Yandex tester and the
versioned API targets checked against the public contract in the AI family.
Change a target only with a new profile
version. Neither vendor corpus establishes production behavior. For the
Bingbot example the comparison accepts controlled, repeated live evidence
for the same pinned request and token only as an independent surface.
Unsettled live evidence leaves a gap.

The [AI family](ai-readers/family.R) keeps each [exported ask](ai-readers/README.md)
by ID. Only a read or a confirmed refusal supplies a decision. A binding
inference and the package's handling of an unmeasured transform cannot supply
one. The other surfaces in the binding table do not inherit API evidence.
The renderer verifies imported file pins before using them. On R before 4.5
it uses local fixture checksums for drift detection.
