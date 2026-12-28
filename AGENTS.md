# Agent Instructions

robotstxtr: R package for engine-aware robots.txt evaluation, with Google's matcher and Bing and Yandex backends.

## Issues

- Tracker: [robotstxtr GitLab Issues](https://gitlab.com/bart-turczynski/robotstxtr/-/work_items), for this repository and its backend repositories.
- New issue: `confidential=true` from the start, verified; label `repo-robotstxtr` for this repository.
- Before a claim: parent checklist, dependencies, latest discussion; parked and maintainer gates respected.
- After verified completion: parent checklist ticked.
- Open issue: one status label, `status-todo` or `status-in-progress`.
- fp: read-only archive; issues open at the move carry their fp ID, closed ones stay in fp. These rules supersede fp workflow and trailers.
- Private issue content: kept out of commits, merge requests and labels.

## Rules

Gate: local
Verify: .fleet-ci/gate auto

- Git follows the house `agent-workflow` skill.
- `--no-verify`: owner only; an agent asks first.
- Tests run by hand: with `NOT_CRAN=true`. A plain `Rscript` with `test_file()` or `test_dir()` doesn't set it: many files are then skipped, and testthat deletes their files in `_snaps/`.
- Run output: `tmp/`, not `_scratch/` or the system temp folder.

For the gate, hooks and CI tiers, see design/ci.md.
For a red gate on an untouched tree, see design/ci.md.
For `NEWS.md` bullets, see CONTRIBUTING.md.
For `_scratch/` and what not to commit, see CONTRIBUTING.md.
