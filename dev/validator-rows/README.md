# Are the validator's rows true?

Development scripts; no gate runs them. `design/validator-own-matchers.md` has the rule they check: a row speaks only for crawlers whose own reader confirms it.

| Script | What it does |
|---|---|
| `rows.R SEED N LIBRARY` | writes N random files, validates them, and puts every statement of the rows to `robots_evaluate_text_v1()` |
| `one.R LIBRARY FILE...` | the same for files of yours; `examples` holds files that random ones hit rarely |
| `spelling.R LIBRARY N [LIST]` | checks the two spelling warnings against the parsers on hand-written files, N random files and optional saved files, and plants two wrong claims |
| `faults.R LIBRARY R_FOLDER` | puts mistakes into a copy of the code, a row that is gone among them, and tells whether the first two notice |
| `differences.R LIBRARY LIST` | counts on saved robots.txt files how often a reader answers otherwise than Google's matcher, and how often no row tells why; `DROP=CODE` leaves the rows of one code out, to see what they add |

`files.R` writes the random files, and `says.R` takes a row's text apart. A row with new words needs a new pattern in `says.R`: without one it is not checked, and the count of its kind in the output is missing.

`LIBRARY` is a library with robotstxtr installed, and the package digest. `NEWR=R` puts the R code of the folder `R` over it, so a change to R code needs no install. Run it after a change to a row, on a server:

```sh
job compare dev/validator-rows -- 'Rscript rows.R 1 2000 "$after"'
```

Saved robots.txt files can be private. `differences.R` prints counts only; run it where the files are.

For spelling warnings the question is what each parser read on the line. A rule can be read without deciding any URL. The spelling check reads both lists of readers back from each message and checks them against the parsers on the original bytes. It checks the warning codes and lines against Google's parser flags. Use `LEGACY=1` for the earlier messages that name only Google's parser.

```sh
job compare dev/validator-rows -- 'Rscript spelling.R "$after" 10000 && LEGACY=1 Rscript spelling.R "$before" 10000'
```

For a local source tree with the compiled library in `src/`, use `Rscript dev/validator-rows/spelling.R . 0 LIST`. LIST gives one saved file per line, either the raw file or a corpus `robots.rds` record. Only counts are printed.
