# robotstxtr's CI

robotstxtr runs fleet-ci's tiered CI (rseo ADR 0012). `.gitlab-ci.yml`
includes fleet-ci's `templates/r-package.yml`, pinned by commit SHA (v1.6.0
plus the sanitizer cache, the short C run and the gate on a server, `949421cd`), and sets package variables and two jobs of its own: `x-floor`,
in place of the template's `t2-floor` (`FLEET_FLOOR: "false"`; "Gaps
accepted", below), and `x-macos`, the macOS check ("macOS", below);
`.fleet-ci.yml` holds the local gate's settings, and
`.fleet-ci/` is fleet-ci's vendored gate (re-run fleet-ci's `bin/vendor`,
never edit it). The other job names below are the template's.

| Tier | Where | What runs |
| --- | --- | --- |
| hygiene hooks | pre-commit, at commit and at push | `.pre-commit-config.yaml`. At commit and again at push: the hygiene fixers (end of file, trailing whitespace, line endings; the vendored trees, the Yandex corpus and testthat snapshots excluded), the large-file, merge-conflict, YAML and case-conflict checks, and codespell. At push only: the toolchain, citation, BugReports and NEWS terseness checks, the check that a test file named in `design/` exists (`check-design-tests.py`), the `check-citation.py`, `check-bugreports.py`, `check-news.py` and `check-design-tests.py` self-tests when those scripts change, and the `fleet-ci-hook-installed` check (refuses the push when fleet-ci's hook is not installed) |
| T0 | every push whose diff against `main` is docs-only (`design/**/*.md` and the like, minus `.fleet-ci.yml`'s `docs_exclude`: `_pkgdown.yml`, `design/engine-profiles.md`, `design/rfc9309-matcher.md`, `design/sitemap-url-crawler-readings.md`; plus its `docs_include`, top-level files `.Rbuildignore` keeps out of the package: `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`), locally, the pre-push hook | the gate's docs tier, `.fleet-ci/gate` in the fleet image (`fleet-r`): spelling and `pkgdown::check_pkgdown()` |
| T1 | every other push, locally, the pre-push hook | the gate's full tier: T0's checks, then the `NEWS.md` heading (`scripts/check-news-version.R`), `codemeta.json` against `DESCRIPTION` (`scripts/check-codemeta.R`), cpp11's register needs (`scripts/cpp-register-needs.R`), docs drift with a stale-cpp11-glue check (`scripts/check-docs-drift-glue.sh`), lintr, README drift (`scripts/check-readme-drift.sh`), the two vendored-tree fidelity checks (`dev/verify-yandex-vendor.R`, `dev/verify-bing-vendor.R`), the two `tools/ci` runners (`tools/ci/vendor-and-legal/run.R`, `tools/ci/corpus-verify/run.R`), the Guide client's offline tests (`tools/ci/security-audit/run.R guide`), the OSS Index allow-list's offline tests (`tools/ci/security-audit/run.R security-allowlist`), the policy-anchor check (`scripts/check-policy-anchors.R`), the check that each rurl call names its URL standard (`scripts/check-url-standard.R`), the check of the characters in `man/` that the PDF manual can set (`scripts/check-pdf-characters.R`), the URL check; on the host, the new-test-file check (`tools/check-new-locale-tests.sh`); then, only when every one of those in the container passed, one `R CMD check --as-cran` (incoming checks off) with the Turkish and Azeri locales built, then the test files `.fleet-ci.yml` names in `gate_locale_tests`, run again under `LC_ALL=C` against that check's installed copy, and `scripts/check-locale-legs.R` against it too ("The short C run", below) |
| T2 | the weekly `deep-check` schedule; every T3 run | `t2-check-release`, `t2-check-oldrel`, `t2-check-devel`, `x-floor` (R 4.1.3, in place of `t2-floor`), `t2-sanitizers` (R-hub's clang-asan container), `t2-locale` (the locales built, `R CMD check` under `LC_ALL=C`, then `scripts/check-locale-legs.R`), `t2-ascran`, `coverage` (fails below 95%), `osv-audit`, `security-audit`, `citation-version`; on the schedule only, `x-macos` (allowed to fail) |
| T3 | a `RELEASE=1` web pipeline on `main`; a `v*` tag | all of T2 plus `t3-manual` (the PDF manual); the tag, or `RELEASE=1` on a tag, adds `pages` |

Pushes to `main` or a branch, merge requests and API pipelines (`glab ci run`)
create no pipeline at all, and neither does a web pipeline without
`RELEASE=1` (or `PAGES=1` on a tag). An empty pipeline list is not a pass:
the merge gate is the local gate (T0 or T1), run before the branch leaves the
machine.

Before a CRAN submission, start T3 on `main` from **Build > Pipelines > Run
pipeline**, ref `main`, variable `RELEASE=1` (see
[release-deltas.md](release-deltas.md)). `PAGES=1` on a `v*` tag runs `pages`
alone.

## The hook, once per clone

```sh
pre-commit install
.fleet-ci/pre-push --install
```

`pre-commit install` writes both hook types (`default_install_hook_types`);
`.fleet-ci/pre-push --install` then replaces the pre-push one with
fleet-ci's, which runs the gate on each pushed ref's tip and then the
pre-commit pre-push stage. Two commands drop it: `pre-commit install -f`, and
`pre-commit install -f --hook-type pre-push`; re-run the install after
either. Without `-f`, `pre-commit install` (with or without
`--hook-type pre-push`) moves the hook to `hooks/pre-push.legacy`
(pre-commit's migration mode), which still runs the gate first; `-f
--hook-type pre-commit` leaves it alone. `.fleet-ci/gate auto` runs the gate
by hand on `HEAD`. A pass is stamped by tree, tier, classifier version, image
and (full tier) resolved dependency lock, and a stamped commit is skipped.

The gate refuses a push carrying more than one ref to `main`, and a push to
`main` that adds more than one first-parent merge. It skips a push to a local
mirror: when the push URL is local by git's rule (the `backup` remote's
path, or `file:///` with an empty host) it prints `gate: skipped, <remote> is
a local mirror` and exits 0, so a mirror push to `backup` needs no
`--no-verify`. Under pre-commit's migration mode the skip ends only the
gate's hook, and the pre-commit pre-push stage still runs; only the owner
bypasses it, with `--no-verify`, and an agent asks first.

The gate checks the pushed commit, exported from git, never the working
tree, so an uncommitted fix cannot pass it, and a live socket under
`_scratch/` cannot break `R CMD build` (the reason the former hook,
`dev/verify.sh`, checked a `git archive` export). It installs the
dependencies fresh in the container, into a private library per run, so a
dev build of rurl, pslr or punycoder that another session is installing on
this machine can no longer turn it red.

## The case-folding locale legs

`test-r-encoding-locale.R` runs two legs per locale in
`tests/testthat/fixtures/case-folding-locales.txt` (`tr_TR.UTF-8`,
`az_AZ.UTF-8`), and each skips where its locale is missing. A skip is a
pass to `R CMD check`, so two things prove the legs ran:

- the gate's skip policy: `.fleet-ci.yml` builds both locales (and
  `en_US.UTF-8`, which `R CMD check`'s syntax check needs under `t2-locale`'s
  `C` leg) before T1's check, and `allowed_skips` has one reason, the missing 8-bit
  locale, which no case-folding leg gives, so a leg that skips fails T1;
- `scripts/check-locale-legs.R`, a `locale_assertions` entry: after the
  `LC_ALL=C` run, in T1 and in `t2-locale`, it switches to each
  locale by its exact name, asserts it folds "I" to the dotless U+0131 (the
  former CI's early probe), and runs the test file against the installed
  package (in T1 the main check's copy, in `t2-locale` the leg's own),
  failing unless every leg ran, passed and asserted something.

## The short C run

A bug can show only where the session is not UTF-8. `t2-locale` runs the whole
suite under `LC_ALL=C` each week. T1 did too, until 2026-12-25; it now runs only
the files `.fleet-ci.yml` lists in `gate_locale_tests` under C, so a C-only bug
no listed file catches can show up to a week late (#109).

- **The list** is every test file about encodings or locales, by the pattern in
  `.fleet-ci.yml`, and three validator files that push raw non-ASCII rules
  through the matchers and into messages. The others wait for `t2-locale`.
- **The proof** is a test in `test-validator-advisories.R` for a bug only a C run
  caught: a raw byte in a witness line became `<c3>` text, and its rows were
  lost. Undoing the fix (ac6686c) turns the short run red, while the UTF-8 run
  stays green. Repeat that when a C-only bug gets past the list, and add the
  file that shows it.
- **A new test file** that holds non-ASCII text, or makes or re-encodes some,
  must be on the list: `tools/check-new-locale-tests.sh`, a host gate, refuses a
  push that adds one without listing it. It looks only at files the push adds.

## The dependency audits

The audits are `tools/ci/security-audit/test-osv.R` (osv.dev) and
`test-security.R` there (OSS Index, through Sonatype Guide), which the
2026-12-11 test cutover moved out of `tests/testthat/`. `tools/` is not in the
built package. fleet-ci's `osv-audit` and `security-audit` run
`testthat::test_local(filter = FLEET_AUDIT_FILTER)` on the source tree, with
the filter `osv` or `security`, and a consumer may not redefine them, so two
entry files carry the matching names: `tests/testthat/test-osv.R` and
`tests/testthat/test-security.R` source the relocated file, and for
`security` its two helpers and the offline `test-security-allowlist.R` first
(ROBO-tklasxaq).

The Guide client's own tests, `test-guide.R`, are offline. The T1 cheap gate
runs them as `Rscript tools/ci/security-audit/run.R guide`, which filters to
that file, so neither live audit loads. So are the OSS Index allow-list's,
`test-security-allowlist.R` (the rows' format, rules A to C, `reported_from`
and the live rows it keeps at curl 8.1.0, 8.2.0 and 8.3.0, the audited
closure): a second cheap gate runs them as `run.R security-allowlist`, so a
broken allow-list row fails T1; `security-audit` runs them again in T2 and
T3, so a server pipeline does too. `test-security.R` keeps only the
credentialed audit. The script takes only the exact stem of a test file
there, and fails when no expectation ran. The bare `run.R` runs all four files
and loads the two live audits, so no gate runs it.

Only those jobs set `FLEET_AUDIT_FILTER`. Without it an entry file defines no
test, records no skip and opens no file, so the check legs, `coverage` and the
local gate audit nothing. To run one audit by hand:
`FLEET_AUDIT_FILTER=osv Rscript -e 'testthat::test_local(filter = "osv")'`.

The template fails an audit that ran no test or skipped one, and
`security-audit` also sets `OSSINDEX_AUDIT_REQUIRED=true`, under which a
missing credential is an error.

## Runner

Every job but `x-macos` and `t2-sanitizers` runs on robotstxtr's own project runner, a
self-hosted Docker runner on one Mac (`mac-docker`, rseo
`design/adr/0003-fleet-ci-runs-on-self-hosted-runners.md`).
The template's jobs carry no `tags:`, and that runner also runs untagged
jobs, so the former `default: tags: [local-docker]` is gone. The tag existed
to keep jobs off GitLab's shared runners (SEOR-hhtzaknn). Shared runners are
disabled for robotstxtr (project setting `shared_runners_enabled` false, read
2026-10-30), so an untagged job has only the project runner to land on. A
scheduled or release pipeline started while the Mac sleeps waits, queued; it
has not passed. The images come from fleet-ci's private registry, pulled
with the job token (rseo ADR 0013).

**`t2-sanitizers` runs on the CI server** (tag `ci-server`; infra-ci README,
"The CI server"), since 2026-12-25. It runs R-hub's clang-asan container, an
amd64 image, which the Mac has to emulate: there the job was stopped at its
two-hour limit, and on that server it took 36 minutes and 5.1 GB. Every other
job stays on the Mac. To move it back, remove the `tags` line of the
`t2-sanitizers` block from `.gitlab-ci.yml`. That runner takes jobs from
protected branches and tags only.

**The jobs that run the suite have a limit of two hours,** set in
`.gitlab-ci.yml` on the template's `.fleet-r`, `x-floor` and `x-macos`. The
project's own limit is one hour. On 2026-12-28, five jobs
ran the whole suite side by side on the Mac: two were stopped at the hour, and
`coverage` ended a minute before it.

**`coverage` prints every failed test** at the end of its log, from a file
that `tests/testthat.R` writes when `ROBOTSTXTR_TEST_REPORT` names one. covr
itself shows only the last 1,000 or so characters of a failed run.

## Parallel tests

`Config/testthat/parallel: true` in `DESCRIPTION` makes testthat run the test
files in two processes, or in as many as the R option `Ncpus` or else
`TESTTHAT_CPUS` says. So a test file must not count on state, a port or a file
that another one left behind. To run one file at a time while debugging, set
`TESTTHAT_PARALLEL=false`.

testthat applies that line to every test folder in the repository. The runners
under `dev/` and `tools/ci/` that load the package from source turn it off
themselves: each parallel process would load it again, and without the traces
that `dev/test-audit/validator-tuples.R` sets.

Measured on 2026-12-28 on a CI server, with `NOT_CRAN=true`: 2,610 s with one
process, 1,172 s and 1,324 s with two, 684 s with four. The tests,
expectations and skips were the same each time. The longest file takes 218 s,
so no file is named in `Config/testthat/start-first`.

`t2-sanitizers` keeps one process (`TESTTHAT_PARALLEL: "false"` in
`.gitlab-ci.yml`): testthat gives its parallel processes little time to end and
then kills them, so a leak report can get lost, and their other reports have
text in front, which the job's exemption for dependencies does not match.

## What CRAN runs

The whole suite takes 36 to 49 minutes in one process, and CRAN's check has to
end in under ten. So with `NOT_CRAN` unset only a short set of files runs
(#166).

- **The set** is `cran_core` in `tests/testthat/test-cran-core.R`. Every other
  test file has `skip_on_cran()` as its first call, which skips the whole file.
  A test there fails when a file is in neither group, so a new file needs a
  choice: skip it, unless it is quick and shows what the set doesn't.
- **The choice**: the files were timed with `NOT_CRAN` unset, and those of a few
  seconds taken, less the ones that measure memory or growth. Three longer ones
  came in for a main feature each. What was then missing got one short test in
  `test-cran-core.R`: a fetch from a real local server, the AI crawler report,
  a body that is no text. A coverage run of the set alone checked the C++ code.
- **One process**: `tests/testthat.R` turns parallel tests off there.
- **The proof that the gate runs everything**: a skipped file says "On CRAN",
  `.fleet-ci.yml`'s `allowed_skips` doesn't have that reason, and the gate fails
  on any other. `.gitlab-ci.yml` sets `NOT_CRAN` for every CI job; `t2-ascran`
  unsets it, to check as CRAN does. A test in `test-cran-core.R` fails in any
  other CI job without it.

Measured on 2026-12-28 with `NOT_CRAN` unset, all files before and the set after:

| Where | Tests before | Tests now | Whole `R CMD check --as-cran` now |
| --- | --- | --- | --- |
| CI server, Linux x86-64 | 2,161 s (2,182 s of processor time) | 186 s (190 s); 245 s in the check, on a busy server | 6 min 45 s |
| Windows desktop | 28 min | 159 s | about 5 min |

The set runs 91% of the lines in the package's own C++ files, 99% of Google's
matcher, 86% of the Bing and 91% of the Yandex one, and 86% of the R code.

## The retired test tiers

As of 2026-12-12 there is one test suite, and every check and coverage job but
`t2-ascran` runs all of it. The 2026-12-11 test cutover (`4c723b1`) removed two opt-in tiers
with their files: the slow tier (`skip_slow_tier()`, off on the T2 check legs
through `ROBOTSTXTR_SLOW_TESTS`) and the wall-clock timing tier
(`skip_timing_tier()`, on in `x-macos` alone through `ROBOTSTXTR_TIMING`).
Nothing read the two variables after that, so `.gitlab-ci.yml` no longer sets
them (ROBO-vtckabwd).

Dropping the timing tests is a recorded decision
([test-refactor-spec.md](test-refactor-spec.md), "Retire outright at
cutover"). What is left is `test-adversarial-limits.R`'s time limits on
hostile inputs, which run wherever `NOT_CRAN` is set and stop a runaway, so no job catches a
check that merely becomes slower.

## macOS

`x-macos` runs one `R CMD check --as-cran` (incoming checks off, vignettes
built) on macOS arm64 with Apple clang, on `mac-shell`: a shell-executor
runner on the same Mac (tag `macos`, untagged jobs refused), so it uses no
image and runs the Mac's own CRAN R at `/usr/local/bin` (ROBO-sdltipng).

- **When.** The weekly `deep-check` schedule only (`.schedule-job` with
  `FLEET_JOB_SCHEDULE: deep-check`); start it by hand with the schedule's
  play button (Build > Pipeline schedules). It is not in `v*` tag or
  `RELEASE=1` pipelines. `mac-docker` is on the same Mac, so a sleeping Mac
  stalls those pipelines anyway; the risk is `mac-shell` alone offline,
  which would leave the job pending until GitLab's stuck-job timeout (its
  `timeout: 2h` counts only once it runs), holding `pages` back meanwhile.
- **Never red.** It has `allow_failure: true`, since the laptop may sleep
  or the runner be offline. It sits in the `report` stage: it starts after
  the check-stage legs and runs alongside the report-stage jobs (`coverage`,
  `osv-audit`, `security-audit`) on `mac-docker`, and no later stage waits
  on it. It also runs when a check-stage leg has failed (`when: always`). Read
  its result in each weekly pipeline: a failed, skipped or stuck `x-macos`
  is not a pass, and the pipeline's green says nothing about macOS.
  `resource_group: x-macos` keeps two runs from sharing its library.
- **Its own library.** R's framework library is writable on that Mac, so
  the job installs nothing there: every dependency, pak and rcmdcheck
  included, goes into `R_LIBS_USER`, a per-project library per R minor under
  `~/Library/Caches/gitlab-ci/robotstxtr-R-lib/` (`MACOS_R_LIB_ROOT`
  overrides the root), kept between runs; pak upgrades it to current CRAN
  each run (`upgrade = TRUE`), as the Linux legs' fresh installs track it.
  The template's `LC_ALL=C.UTF-8` is replaced by `en_US.UTF-8` in the
  script; the case-folding legs stay with `t2-locale`.
- **None of the maintainer's R files.** The job runs as the maintainer,
  whose `~/.Renviron` sets API keys (the OSS Index ones among them) and whose
  `~/.Rprofile` and `~/.R/Makevars` would change R's output and the compiler
  flags. The script points `R_ENVIRON_USER`, `R_PROFILE_USER`, `R_MAKEVARS_USER`,
  `R_CHECK_ENVIRON` and `R_BUILD_ENVIRON` at empty files before R first
  starts, and still unsets `OSSINDEX_USER` and `OSSINDEX_TOKEN`.
- **No keychain.** pak asks git for a gitlab.com login before it fetches the
  `gitlab::` Remotes, and the system gitconfig on that Mac answers from the
  login keychain, whose dialog held the 2026-12-14 run for 14 minutes
  (ROBO-iozremdz). The job's `variables:` set `GIT_CONFIG_NOSYSTEM=1` and
  `GIT_CONFIG_GLOBAL=/dev/null`, so git has no credential helper, and
  `GIT_TERMINAL_PROMPT=0`. As job variables they also cover the runner's own
  checkout, before the script. The Remotes are public; a private one would
  need a token passed to the job.

## Platforms CI cannot cover

Every job but `x-macos` is Linux. Windows and valgrind are checked once per
release, by win-builder and R-hub, not in CI, and R-hub's `macos` and
`macos-arm64` still gate the release beside the weekly `x-macos`
([release-deltas.md](release-deltas.md), release checklist step 6;
ROBO-mkuskipr). R-hub v2 dispatches workflows inside a GitHub repository, so
it cannot be ported to GitLab, and GitHub holds a read-only mirror that runs
no CI.

## Project settings CI depends on, which are not in this repository

These live in GitLab's project settings, so a clone does not carry them:

- **Pipeline schedule 4472810** (Build > Pipeline schedules), "Weekly deep
  check (fleet standard)", `0 22 * * 1` Europe/Warsaw on `main`, carrying
  `SCHEDULE_KIND=deep-check`. Required: it is T2's only unattended run, and
  every pipeline on `main` carries `coverage`, so the coverage badge reads
  it.
- **Pipeline schedule 4467473**, `SCHEDULE_KIND=dependency-audit`. The
  template starts no pipeline for it any more (the audits run in T2); its
  removal is owner-gated.
- **`OSSINDEX_USER` / `OSSINDEX_TOKEN`** (Settings > CI/CD > Variables;
  `OSSINDEX_TOKEN` masked). `security-audit` sets
  `OSSINDEX_AUDIT_REQUIRED=true`, so without them it fails rather than
  passing having audited nothing.
- **fleet-ci's job token allowlist** must admit robotstxtr, or every fleet
  image pull fails (fleet-ci README, "The registry is private").
- **Pages**: `pages` publishes pkgdown's destination (`docs/`, the default)
  with only the top-level `.md` files on `.fleet-ci.yml`'s `pages_keep`.

Never set `SCHEDULE_KIND` as a project or group variable: every schedule
would inherit it.

## Gaps accepted in the fleet-ci migration

- **`--as-cran` runs on R release only.** The former `full-check` ran
  `R CMD check --as-cran` with incoming checks on R release, oldrel and
  devel, and `floor-check` ran `--as-cran` too. Now only `t2-ascran`
  (release R) runs `--as-cran` with incoming on; `t2-check-release`,
  `t2-check-oldrel` and `t2-check-devel` run a plain `R CMD check`
  (`--no-manual`), and `x-floor` keeps `--as-cran` with incoming off. An
  `--as-cran`-only finding on oldrel or devel now surfaces at win-builder, or
  at CRAN.
- **The case-folding legs run on R release only.** The former `check` and
  the three `full-check` legs (release, oldrel, devel) each built
  `tr_TR.UTF-8` and `az_AZ.UTF-8` and ran `scripts/check-locale-legs.R`
  after the check. Now T1 and `t2-locale` build them and assert the legs, both
  on the release R; the T2 check legs build no locale, so the legs skip
  there, which does not fail them.
- **`t2-locale`'s leg runs under `LC_ALL=C`**, the template's default, which
  the former CI never ran; the former CI's checks ran in rocker's
  `en_US.UTF-8`. T1 runs a part of the suite under C ("The short C run",
  above).
- **The live audits do not run before a push.** Their offline tests do:
  `test-guide.R` and `test-security-allowlist.R` are T1 cheap gates (see "The
  dependency audits"); `security-audit` runs the allow-list tests again
  before its credentialed audit. Bare
  `Rscript tools/ci/security-audit/run.R` runs all four files by hand, the
  two live audits only with `NOT_CRAN=true`.
- **No server-side drift checks.** The former `gates` and `citation-version`
  jobs ran lint, README and docs drift, both vendored-tree fidelity checks,
  the NEWS heading, codemeta, spelling, `check-citation.py`,
  `check-bugreports.py` and `check-news.py` on every push to `main`, which
  caught a web edit or a `--no-verify` push. Those runs are gone; only the
  local gate and the pre-push hooks run them, and T2's `citation-version`
  runs `check-citation.py` alone.
- **No per-push CI check or coverage.** The former `check` (`--as-cran`
  with incoming on) and `coverage` ran on every push to `main`; now T1 runs
  the check before every push (incoming off), and `coverage` runs in T2 and
  T3.
- **No incoming check before a merge.** T1's check runs with
  `_R_CHECK_CRAN_INCOMING_=false`; the incoming feasibility and URL checks
  the former hook's and `check`'s `--as-cran` ran run in `t2-ascran` (T2 and
  T3), and `scripts/check-urls.R` still checks every declared URL in T1.
- **A NOTE fails nothing, as before.** The former hook and `check` failed on
  an ERROR or a WARNING only (`error_on = "warning"`, no NOTE list), so
  `.fleet-ci.yml` sets no `allowed_notes`: neither the gate nor the T2 check
  legs (`t2-check-release`, `-oldrel`, `-devel`, the only CI jobs that would
  apply the list) fail on a NOTE. Read `t2-ascran`'s NOTEs, the only leg with
  the incoming feasibility and URL checks, before a submission.
- **The floor leg is `x-floor`, not the template's `t2-floor`.**
  `t2-floor` cannot build curl at the floor. It installs every dependency,
  `Suggests` included, from one dated snapshot, and `rurl (>= 3.1.0)` puts
  that snapshot in late 2026 (2026-10-28 or later), whose curl, which ssrfr needs,
  wants libcurl >= 7.73; `rocker/r-ver:4.1.3` has focal's libcurl 7.68 and
  no headers, and the arm64 runner gets source packages only, so the
  template's job, which installs no system library, cannot build it. So
  `.gitlab-ci.yml` sets `FLEET_FLOOR: "false"` and carries the former
  `floor-check` as `x-floor` on `.t2-job` (sitemapr's and ssrfr's shape): it
  apt-installs the libcurl and OpenSSL headers, takes the third-party
  packages from the former 2025-07-15 snapshot (httr2 1.2.0, curl 6.4.0,
  which builds against libcurl 7.68), then punycoder, pslr and raddr from
  current CRAN, with rlang and vctrs, which raddr needs newer than the
  snapshot's, and testthat, which the tests need at >= 3.3.0
  (ROBO-obxdzade). It runs `--as-cran` with `_R_CHECK_CRAN_INCOMING_=false`
  and the template's guard (a `Status:` line in `00check.log`, exit status
  0, no ERROR or WARNING). A cold run of its script in `rocker/r-ver:4.1.3`
  (arm64) passed on 2026-10-30 with rurl 3.1.0: 4 NOTEs, no WARNING.
- **`x-floor` takes rurl from a pinned commit, not from CRAN (temporary).**
  rurl 3.1.0, the CRAN release, zero-pads IPv6 pieces under R < 4.2, which
  ssrfr's floor leg hit. The 2026-10-30 run above did not meet it, because
  `robots_origin()` then parsed without `url_standard`. Since ROBO-bbnrfsky
  every rurl parse in `R/` names its `url_standard`: `"whatwg"`, except
  that `origin_host_split()` also reads the raw authority with
  `"rfc3986"` on purpose, to find a URL the two readings split. So
  bracketed IPv6 origins reach the padding code. No test calls
  `robots_origin()` on a bracketed address directly. The indirect pin is
  `test-safety-policy.R` ("a listed range is fetched, and only that range"):
  it fetches `http://[fd00::1]/x` through `robots_fetch()`, which calls
  `robots_origin()`, and its fake router serves only the exact URL
  `http://[fd00::1]/robots.txt`, so a padded key fails it.
  rurl's main fixed it in c659973 ("serialize WHATWG IPv6 pieces without
  zero padding on R 4.1"), so `x-floor` installs rurl from `RURL_SHA`
  (36c88e5, a commit on that main holding c659973), fetched with curl's
  retries, as ssrfr's `x-floor` does. The other CI legs and the local gate
  run R >= 4.2 and keep CRAN's rurl. Once CRAN serves the fixed rurl, put
  rurl back in `x-floor`'s CRAN list and drop `RURL_SHA`. No run of the
  pinned job is recorded yet.
- **rurl comes from CRAN, not a git tag.** The former CI installed rurl from
  its `v3.0.1` git tag (`RURL_GIT`, ROBO-hzcnolhe) in every job; the template
  resolves `Imports: rurl (>= 3.1.0)` from Posit Package Manager like any
  dependency, so CI tests the rurl CRAN serves, as a user installs it.
  `x-floor` alone pins a commit for now (above).
- **No hand-started pipeline on a branch.** The former `workflow:` admitted
  a web pipeline on any ref, running the full gate there, with the deep-check
  and audit jobs offered as manual. The template admits a web pipeline only
  with `RELEASE=1` on `main` or a `v*` tag, or `PAGES=1` on a tag.
- **`pages` deploys from a `v*` tag only**, not on every push to `main`, so
  the site documents the release CRAN serves.
- **The per-push check left macOS.** The former hook ran `R CMD check` on
  the maintainer's macOS R and Apple clang; T1 runs it on Linux in the fleet
  image. macOS's compiler warnings now show weekly in `x-macos` ("macOS",
  above), which may not run, and at R-hub per release (step 6), while the
  case-folding legs, which macOS's libc cannot turn red, now run where they
  can.
- **Self-tests run when their script changes.** The former
  `citation-version` job ran the `check-citation.py`, `check-bugreports.py`
  and `check-news.py` self-tests on every push to `main`.
- **No runner tag.** The former CI's `default: tags: [local-docker]` is
  gone: the template sets no `tags`. That is safe while shared runners stay
  off (Runner, above); if they were ever enabled on the project, jobs could
  land on GitLab's SaaS runners instead.
- **The validators that read the old CI are retired**: `dev/check-ci-config.R`
  pinned the `.r-binaries` library-path line and the `.pkgdown-site`
  keep-list (the `pages` keep-list is `.fleet-ci.yml`'s `pages_keep`, which
  the template enforces, and no job keeps an R library cache), and
  `dev/verify.sh` and `dev/gates.R`, whose gates are now `.fleet-ci.yml`
  gates.
- **The dated release audits under `design/` still name the former hook**
  (`dev/verify.sh`): they record what ran at the time.
- **Pandoc** comes from the fleet image (`.fleet-ci/toolchain`, 3.10), which
  reproduces the committed `README.md`. `scripts/check-toolchain.R` checks a
  local pandoc against it, so a local README knit writes what the gate
  accepts.

## A red gate on an untouched tree

The gate runs in the image the fleet-ci pin names, with a private package
library per run, so this machine's R library cannot turn the gate itself
red. A dependency that moved on CRAN can: the gate resolves the dependencies
afresh on every run. The push can still be blocked from this machine: the
pre-push `check-toolchain` hook (`scripts/check-toolchain.R`) checks the
host library and toolchain (roxygen2 against `DESCRIPTION`'s
`Config/roxygen2/version` field, installed packages built under a newer R,
the local pandoc against `.fleet-ci/toolchain`), so that a local
`devtools::document()` or README knit writes what the gate accepts
(SEOR-tcytizic), and a failure there stops the push even when the gate
passed. Run `Rscript scripts/check-toolchain.R` first when a push is refused
on an untouched tree.

If the gate is red on a tree you have not touched, say so and keep the
evidence (`FLEET_GATE_KEEP=<dir>` keeps the container's output) rather than
assuming your change caused it.
