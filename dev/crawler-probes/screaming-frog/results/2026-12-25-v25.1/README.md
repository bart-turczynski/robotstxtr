Results of the session of 2026-12-25, version 25.1; read design/screaming-frog-probes.md first.

- `rules-googlebot/`, `rules-frog/`, `fetch-frog/`: the three complete runs. `server.jsonl` is what the server was
  asked for, the CSV files are the app's own exports, except
  `issues_overview_counts.csv`: the first five columns of its issues overview, without the explanations.
- `cut/`: the closed connection (`f-cut`). The run was stopped early, so it has no exports.
- `rules-*.tsv` and `fetch-frog.tsv`: the output of `report.py`. The `f-cut` row of the last one comes from `cut/`.
  `f-slow90` was never run.
