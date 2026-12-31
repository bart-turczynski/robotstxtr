# Are the validator's rows true?

Development scripts; no gate runs them. `design/validator-own-matchers.md` has the rule they check: a row speaks only for crawlers whose own reader confirms it.

| Script | What it does |
|---|---|
| `rows.R SEED N LIBRARY` | writes N random files, validates them, and puts every statement of the rows to `robots_evaluate_text_v1()` |
| `one.R LIBRARY FILE...` | the same for files of yours; `examples` holds files that random ones hit rarely |
| `faults.R LIBRARY R_FOLDER` | puts mistakes into a copy of the code, a row that is gone among them, and tells whether the first two notice |
| `differences.R LIBRARY LIST` | counts on saved robots.txt files how often a reader answers otherwise than Google's matcher, and how often no row tells why; `DROP=CODE` leaves the rows of one code out, to see what they add |

`files.R` writes the random files, and `says.R` takes a row's text apart. A row with new words needs a new pattern in `says.R`: without one it is not checked, and the count of its kind in the output is missing.

`LIBRARY` is a library with robotstxtr installed, and the package digest. `NEWR=R` puts the R code of the folder `R` over it, so a change to R code needs no install. Run it after a change to a row, on a server:

```sh
job compare dev/validator-rows -- 'Rscript rows.R 1 2000 "$after"'
```

Saved robots.txt files can be private. `differences.R` prints counts only; run it where the files are.
