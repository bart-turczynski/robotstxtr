# robotstxtr's CI

robotstxtr runs fleet-ci's tiered CI (seor ADR 0012). `.gitlab-ci.yml`
includes fleet-ci's `templates/r-package.yml`, pinned by commit SHA (v1.4.0,
`13c7233d`), and sets package variables and two jobs of its own: `x-floor`,
in place of the template's `t2-floor` (`FLEET_FLOOR: "false"`; "Gaps
accepted", below), and `x-macos`, the macOS check ("macOS", below);
`.fleet-ci.yml` holds the local gate's settings, and
`.fleet-ci/` is fleet-ci's vendored gate (re-run fleet-ci's `bin/vendor`,
never edit it). The other job names below are the template's.

| Tier | Where | What runs |
| --- | --- | --- |
| hygiene hooks | pre-commit, at commit and at push | `.pre-commit-config.yaml`. At commit and again at push: the hygiene fixers (end of file, trailing whitespace, line endings; the vendored trees, the Yandex corpus and testthat snapshots excluded), the large-file, merge-conflict, YAML and case-conflict checks, and codespell. At push only: the toolchain, citation, BugReports and NEWS terseness checks, the `check-citation.py`, `check-bugreports.py` and `check-news.py` self-tests when those scripts change, and the `fleet-ci-hook-installed` check (refuses the push when fleet-ci's hook is not installed) |
| T0 | every push whose diff against `main` is docs-only (`design/**/*.md` and the like, minus `.fleet-ci.yml`'s `docs_exclude`: `_pkgdown.yml`, `design/engine-profiles.md`, `design/rfc9309-matcher.md`; plus its `docs_include`, top-level files `.Rbuildignore` keeps out of the package: `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`), locally, the pre-push hook | the gate's docs tier, `.fleet-ci/gate` in the fleet image (`fleet-r`): spelling and `pkgdown::check_pkgdown()` |
| T1 | every other push, locally, the pre-push hook | the gate's full tier: T0's checks, then the `NEWS.md` heading (`scripts/check-news-version.R`), `codemeta.json` against `DESCRIPTION` (`scripts/check-codemeta.R`), cpp11's register needs (`scripts/cpp-register-needs.R`), docs drift with a stale-cpp11-glue check (`scripts/check-docs-drift-glue.sh`), lintr, README drift (`scripts/check-readme-drift.sh`), the two vendored-tree fidelity checks (`dev/verify-yandex-vendor.R`, `dev/verify-bing-vendor.R`), the policy-anchor check (`scripts/check-policy-anchors.R`), the URL check; then, only when every one of those passed, one `R CMD check --as-cran` (incoming checks off) with the Turkish and Azeri locales built, then a second check under `LC_ALL=C` and `scripts/check-locale-legs.R` against it |
| T2 | the weekly `deep-check` schedule; every T3 run | `t2-check-release`, `t2-check-oldrel`, `t2-check-devel`, `x-floor` (R 4.1.3, in place of `t2-floor`), `t2-sanitizers` (R-hub's clang-asan container), `t2-locale` (the locales built, `R CMD check` under `LC_ALL=C`, then `scripts/check-locale-legs.R`), `t2-ascran`, `coverage` (fails below 95%), `osv-audit`, `security-audit`, `citation-version`; on the schedule only, `x-macos` (allowed to fail; the only job that runs the timing tier) |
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
gate's hook, and the pre-commit pre-push stage still runs (AGENTS.md).

The gate checks the pushed commit, exported from git, never the working
tree, so an uncommitted fix cannot pass it, and a live socket under
`_scratch/` cannot break `R CMD build` (the reason the former hook,
`dev/verify.sh`, checked a `git archive` export). It installs the
dependencies fresh in the container, into a private library per run, so a
dev build of rurl, pslr or punycoder that another session is installing on
this machine can no longer turn it red.

## The case-folding locale legs

`test-ascii-case-folding-tldlaxgq.R` runs two legs per locale in
`tests/testthat/fixtures/case-folding-locales.txt` (`tr_TR.UTF-8`,
`az_AZ.UTF-8`), and each skips where its locale is missing. A skip is a
pass to `R CMD check`, so two things prove the legs ran:

- the gate's skip policy: `.fleet-ci.yml` builds both locales (and
  `en_US.UTF-8`, which `R CMD check`'s syntax check needs under the `C` leg)
  before T1's check, and `allowed_skips` lists no locale reason (its four
  reasons are the vendored src tree, the corpus harness, the timing tier and
  the missing 8-bit locale), so a case-folding leg that skips fails T1;
- `scripts/check-locale-legs.R`, a `locale_assertions` entry: after the
  `LC_ALL=C` leg's check, in T1 and in `t2-locale`, it switches to each
  locale by its exact name, asserts it folds "I" to the dotless U+0131 (the
  former CI's early probe), and runs the test file against the package that
  leg's check installed, failing unless every leg ran, passed and asserted
  something.

## Runner

Every job but `x-macos` runs on robotstxtr's own project runner, a
self-hosted Docker runner on one Mac (`mac-docker`, seor
`design/adr/0003-fleet-ci-runs-on-self-hosted-runners.md`).
The template's jobs carry no `tags:`, and that runner also runs untagged
jobs, so the former `default: tags: [local-docker]` is gone. The tag existed
to keep jobs off GitLab's shared runners (SEOR-hhtzaknn). Shared runners are
disabled for robotstxtr (project setting `shared_runners_enabled` false, read
2026-10-30), so an untagged job has only the project runner to land on. A
scheduled or release pipeline started while the Mac sleeps waits, queued; it
has not passed. The images come from fleet-ci's private registry, pulled
with the job token (seor ADR 0013). `t2-sanitizers` runs R-hub's clang-asan
container, an amd64 image, under emulation on the arm64 runner, as the
former `sanitizers` job did.

## The slow test tier

Nine test files, the generated sweeps, the rewrite oracles and the fixture
sweeps, took 275 s of a 719 s local run on 2026-12-01; the T2 check legs,
five at once on `mac-docker`, take several times the local time, and the
suite ran past their one-hour limit on 2026-11-30 (ROBO-vtckabwd). Each of
those files calls `skip_slow_tier()` (`tests/testthat/helper-slow-tier.R`)
before its first test, so the whole file skips, its quick tests too. It
skips only when `ROBOTSTXTR_SLOW_TESTS` is exactly `false`; it does not
call `skip_on_cran()`, since covr sets no `NOT_CRAN` and `coverage` must
count the tier. A CRAN submission decides its own tier then.

- Off: `t2-check-release`, `t2-check-oldrel`, `t2-check-devel`,
  `t2-ascran`, `t2-sanitizers`, `t2-locale` and `x-floor`, in deep-check,
  `v*` tag and `RELEASE=1` pipelines alike (`.gitlab-ci.yml`).
- On: the local gate (its container never gets the variable), so no
  slow-tier skip reaches its `allowed_skips`; `coverage`, whose 95% floor
  counts the tier's lines; `x-macos`, on its own runner; and `t3-manual`.
- What is lost: the tier on R oldrel, R devel, the R 4.1 floor and under
  ASan. A regression only those files catch on another R version shows on
  macOS (R release) or not at all; one on release R shows at the next push's
  gate.

## The timing tier

No job but `x-macos` runs a wall-clock assertion (ROBO-akiaxfqp). The T1
gate runs the suite twice, in the main leg and the `LC_ALL=C` leg, on a
laptop the GitLab runner and other sessions often load (a load average of
28 on 2026-12-06): about fifty timing bounds per gate, and now and then one
lost, each loss a full T1 rerun (ROBO-ybazrhde, ROBO-twgjayea,
ROBO-pcixqizr, ROBO-wwdowbmn).

- **Counted, not timed.** A claim about operations ("one site-key call, not
  one per host") is a call count: `rurl_call_counts()`
  (`tests/testthat/helper-timing-guard.R`) counts the rurl calls a small
  input and a large one make, and they must match. These run everywhere,
  the gate included, and go red on the regression whatever the load. The
  Sitemap parse (ROBO-qjynmmzw), the Sitemap site keys (ROBO-xhoqzawz) and
  the WHATWG serialization of a repeated URL (ROBO-bnvdmdjr) are checked
  this way; the two Sitemap paths keep a timing guard in the tier too, for
  per-line work in robotstxtr's own code that no rurl count sees.
- **The rest is opt-in.** Every other test that reads the clock calls
  `skip_timing_tier()` before its first timing assertion, after the checks
  it can make without a clock, and so skips unless `ROBOTSTXTR_TIMING` is
  exactly `1`; `timing_best()` skips too. `test-timing-tier-akiaxfqp.R`
  fails on a test that reads the clock (directly or through a helper its
  file defines) unless a statement of its own body calls
  `skip_timing_tier()` before the first comparison on the clock or on a
  value timed earlier. The skip is in `.fleet-ci.yml`'s
  `allowed_skips`.
- **Where it runs.** `x-macos` sets `ROBOTSTXTR_TIMING: "1"`: its own runner,
  no other leg beside it, weekly on the `deep-check` schedule. The tier
  measured about 620 s of test time on this Mac on 2026-12-06 (803 s for 24 of
  its 25 files with it on, 184 s off, load average 4 to 6; the 25th holds
  one check of under a second). `x-macos` ran
  those tests before the tier existed, since it sets `NOT_CRAN=true`, so its
  hour is no tighter than it was; the `mac-docker` legs, whose one-hour
  limit ROBO-vtckabwd met, now skip them, and each local gate leg runs
  about ten minutes less. `x-macos` is allowed to fail, so a timing
  regression shows as a failed `x-macos` to read, not as a red pipeline.
- **On demand.** Before merging a change that could alter how a check
  scales, run the tier locally on a quiet machine:
  `ROBOTSTXTR_TIMING=1 Rscript -e 'devtools::test()'`, or one file with
  `devtools::test(filter = "...")`.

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
  `timeout: 1h` counts only once it runs), holding `pages` back meanwhile.
- **Never red.** It has `allow_failure: true`, since the laptop may sleep
  or the runner be offline. It sits in the `report` stage: it starts after
  the check-stage legs and runs alongside the report-stage jobs (`coverage`,
  `osv-audit`, `security-audit`) on `mac-docker`, and no later stage waits
  on it. When a blocking check-stage leg fails, `x-macos` is skipped. Read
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
  whose `~/.Renviron` sets API keys (the OSS Index ones would turn on
  `test-security.R`'s live audit) and whose `~/.Rprofile` and
  `~/.R/Makevars` would change R's output and the compiler flags. The
  script points `R_ENVIRON_USER`, `R_PROFILE_USER`, `R_MAKEVARS_USER`,
  `R_CHECK_ENVIRON` and `R_BUILD_ENVIRON` at empty files before R first
  starts, and still unsets `OSSINDEX_USER` and `OSSINDEX_TOKEN`.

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
  `en_US.UTF-8`. The local gate runs the same leg in T1.
- **The live OSS Index audit reaches every `NOT_CRAN=true` job, not only
  `security-audit`.** `OSSINDEX_USER` and `OSSINDEX_TOKEN` are project
  variables, which reach every job. With `NOT_CRAN=true`,
  `test-security.R`'s audit test passes its `skip_on_cran()`, finds the
  credentials and calls OSS Index (Sonatype Guide's compatibility endpoint,
  through `helper-guide.R`'s client since SEOR-xrxmvpnd) in
  `t2-check-release`, `t2-check-oldrel`, `t2-check-devel`, `t2-locale`,
  `t2-sanitizers` and `t3-manual`, and `test-osv.R` queries osv.dev in the
  same jobs. A Guide outage, an HTTP 429 or a new advisory turns all of them
  red, and on a `v*` tag that blocks `pages`. Scoping the credentials to the
  audit job is a fleet follow-up (seor SEOR-yrsmlrvp).
- **The audits lost their no-skip guard.** The former `osv-audit` and
  `security-audit` failed when `test_local()` ran no test or any test in
  their file skipped (`nrow(res) == 0L || any(res$skipped)`), since a
  skipped audit reports success having audited nothing (PUNY-rsxtbbln).
  fleet-ci's audit jobs run `test_local(..., stop_on_failure = TRUE)`
  alone. `security-audit` still fails on a missing precondition, through
  `OSSINDEX_AUDIT_REQUIRED=true`, but `test-osv.R` has no such flag, so
  `osv-audit` can pass green having audited nothing (a skip on an empty
  dependency closure, say). Restoring the guard in the template is a fleet
  follow-up (seor SEOR-hpodlopi).
- **T1 drops `test-security.R`'s offline tests.** `exclude_tests` drops the
  whole file, so its allow-list well-formedness tests no longer run before a
  push; they run in T2. Moving them into a file of their own changes
  `tests/`, so it is a follow-up.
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
  that snapshot in late 2026 (2026-10-28 or later), whose curl, which httr2 needs,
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
  that `origin_reading_split()` also reads the raw authority with
  `"rfc3986"` on purpose, to find a URL the two readings split. So
  `test-robots_origin-r5.R`'s bracketed IPv6 origins reach the padding code.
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
- **Comments in `tests/` and the dated release audits under `design/` still
  name the former hook** (`test-security.R`, `dev/verify.sh`); a CI migration
  does not edit `tests/`, and the audits record what ran at the time.
- **Pandoc** comes from the fleet image (`.fleet-ci/toolchain`, 3.10), which
  reproduces the committed `README.md`. `scripts/check-toolchain.R` checks a
  local pandoc against it, so a local README knit writes what the gate
  accepts.
