# Agent Instructions

## Private issue tracking

Use [robotstxtr GitLab Issues](https://gitlab.com/bart-turczynski/robotstxtr/-/issues)
for all work, holds and follow-ups across the three repositories. Check the
central tracker even when working in a backend checkout. Create issues with
`confidential=true` from the outset and verify confidentiality. Use
`repo-robotstxtr` for work in this repository. Keep private details out of
public changes, labels, merge requests and commit messages.

Read the parent checklist, explicit dependencies and latest discussion before
claiming work. Respect parked and maintainer gates. Use one status label
(`status-todo` or `status-in-progress`) for open work. Update the parent
checklist after verifying completion. Historical fp IDs are searchable in
the imported issues. Treat fp as a read-only archive. This supersedes older
fp workflow and trailer instructions.

Use committed docs for durable project knowledge. `_scratch/` is the notes layer: planning notes, drafts and findings worth consulting later, kept local. Run output (logs, gate and check output, build trees, worker copies, probe results) goes in `tmp/`, never in `_scratch/` and never in the system temp folder, which a crash or reboot can wipe. Anything an fp issue depends on goes into the issue, not a path under `_scratch/`.

Do not commit `_scratch/`, `tmp/`, `.fp/`, secrets, dependencies, build outputs, or local caches.

## Verification

Gate: local
Verify: .fleet-ci/gate auto

Git follows the house `agent-workflow` skill.

The merge gate is fleet-ci's local gate, run in the fleet image by the pre-push hook (install the hooks once per clone with `pre-commit install`, then `.fleet-ci/pre-push --install`); its settings are `.fleet-ci.yml`. Until it is installed, the pre-commit hook `fleet-ci-hook-installed` (`scripts/check-fleet-hook.sh`) refuses every push. A diff against `main` that the classifier calls docs-only (`design/**/*.md` and the like, plus `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md`; `_pkgdown.yml`, `design/engine-profiles.md`, `design/rfc9309-matcher.md` and `design/sitemap-url-crawler-readings.md` are excluded here) gets T0, spelling and `pkgdown::check_pkgdown()`; any other gets T1, the cheap gates, then, only when they all pass, one `R CMD check` and the case-folding locale leg. Branch pushes, merge requests and pushes to `main` create no pipeline, and an empty pipeline list is not a pass. CI runs fleet-ci's template: T2 on the weekly `deep-check` schedule, T3 on a `RELEASE=1` web pipeline and on the `v*` tag (seor ADR 0012; design/ci.md). The pages keep-list is `.fleet-ci.yml`'s `pages_keep`: a new top-level `.md` meant for the public site is not published until it is added there.

## NEWS.md

- A `NEWS.md` bullet is one terse line, for a change a package user acts on or notices: behavior, API, dependencies, R or system requirements, installation.
- Where a standard decides the change, cite its clause in a few words, such as "(RFC 9309 §2.2.2)"; the reasoning belongs in the issue.
- At most one issue or MR reference, at the end. No housekeeping bullets (CI, gates, lint, spelling, logos, badges, repository metadata such as `codemeta.json`, `CITATION.cff` and keywords, agent files) and no Internal section.
- The pre-push `news-terse` hook (`scripts/check-news.py`) enforces the one-line, word-limit, reference and Internal parts, and catches common housekeeping openings.

## Historical tracker snapshot

The committed tracker snapshot is historical. Never publish private GitLab
issue content or refresh it from the retired fp backlog. Git mirrors and
bundles do not back up GitLab issues.

The gate refuses a push to `main` that adds more than one first-parent merge, on any remote it gates. It does not gate the `backup` mirror: its URL is a local path, so the gate prints `gate: skipped, backup is a local mirror` and exits 0, and a mirror push carrying several merges, or branches from before the fleet-ci migration, needs no `--no-verify`. Under pre-commit's migration mode (`hooks/pre-push.legacy`) pre-commit's own pre-push hooks still run on that push; only the owner bypasses them, with `--no-verify`, and an agent asks before using it (a gate bypass is confirm-first).

## A red gate on an untouched tree

The gate runs in the image the fleet-ci pin names, with a private package
library per run, so this machine's R library cannot turn the gate itself
red. A dependency that moved on CRAN can: the gate resolves the dependencies
afresh on every run. The push can still be blocked from this machine: the
pre-push `check-toolchain` hook (`scripts/check-toolchain.R`) checks the
host library and toolchain (roxygen2 against `Config/roxygen2/version`,
installed packages built under a newer R, the local pandoc against
`.fleet-ci/toolchain`), so that a local `devtools::document()` or README
knit writes what the gate accepts (SEOR-tcytizic), and a failure there stops
the push even when the gate passed. Run `Rscript scripts/check-toolchain.R`
first when a push is refused on an untouched tree.

If the gate is red on a tree you have not touched, say so and keep the
evidence (`FLEET_GATE_KEEP=<dir>` keeps the container's output) rather than
assuming your change caused it.
