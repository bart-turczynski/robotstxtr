# Generated files against other robots.txt parsers

`run.R` in the parent folder compares hand-written fixtures. The scripts here make thousands of small files from a seed and ask 13 other
parsers, Google's own parser and robotstxtr the same questions. They need x86-64 Linux with R and gcc, about 5 GB, and no secrets.

| Script | What it asks |
|---|---|
| `env.sh` | fetches the pinned tools and builds every voice in the current folder; `tools.lock`, `fetched.sha256`, `go.sum` and `Cargo.lock` hold the pins |
| `run.sh` | one generated set (`gen.py`), all voices (`ask.sh`, `voices/`), the package (`ours.R`), the verdict (`compare.py`) |
| `probes.py` | one small file for each kind of difference, with the expected answer and its source |
| `limits.py` | lines near Google's 16,663 bytes and files near 512,000 bytes |
| `batch.R` | one call for many rows against one call for each, for every reader; `robots_compare_documents()` against the evaluator |
| `parse.R` | `robots_parse_text()` against the parse inventory, for the `google`, `bing` and `yandex` readers |
| `fetch.py`, `fetch.R` | the same for fetched files: statuses, redirect chains, from a server on 127.0.0.1 |
| `urls.py`, `urls.R`, `urls_compare.py` | origin keys and the three URL readings against Node's `URL` and the text of RFC 3986 |
| `claims.py`, `claims.R` | what the validator says of a line, and the AI crawler report, judged by Google's parser |
| `break.py` | damages one answer at a time and checks that each judge notices; `BREAK=` does it in `batch.R` and `fetch.R` |

What counts as right:

- the `google` reader: Google's open-source parser, commit 22b355ff. The matched line and the inventory of lines count too.
- the `rfc9309` reader: `rfc.py`, written from the RFC. Where the RFC leaves a choice, it reads the file in other permitted ways too: an answer
  that the package calls `required` or `recommended` must hold in all of them.
- the other parsers are no judges. Where they differ from a `required` answer, the example is printed and read by hand.

A missing, reordered or odd answer stops a comparison. An error of a parser is counted, never taken for an answer.

```sh
mkdir env && (cd env && ../env.sh ..)
./run.sh env . "$R_LIBRARY" clean 1 600 .     # or odd
Rscript parse.R clean1/bodies.tsv ../../../tests/testthat
```
