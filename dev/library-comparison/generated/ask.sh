#!/bin/bash
# ask.sh ENV HERE CASES_DIR OUT_DIR: every voice but ours answers every case.
set -euo pipefail
e=$(cd "$1" && pwd) v=$(cd "$2" && pwd)/voices b=$3/bodies.tsv c=$3/cases.tsv o=$4 t=$e/tools/bin
mkdir -p "$o"
"$e/google-ref" match "$b" "$c" "$o/google.tsv"; "$e/google-ref" parse "$b" "$o/google-lines.tsv"
for l in stdlib protego robotspy; do PYTHONPATH=$e/py "$t/python" "$v/python.py" $l "$b" "$c" "$o/$l.tsv" & done
for l in temoto grobotstxt; do "$e/go-voice" $l "$b" "$c" "$o/$l.tsv" & done; wait
for l in texting_robots robotstxt robotxt; do "$e/rust-voice" $l "$b" "$c" "$o/$l.tsv" & done
NODE_PATH=$e/node/node_modules "$t/node" "$v/node.cjs" match "$b" "$c" "$o/robots-parser.tsv"
"$t/java" -Xmx1g -cp "$e/java:$e/java/*" Java "$b" "$c" "$o/crawler-commons.tsv" 2> "$o/java.log"
"$t/php" -n -d memory_limit=2G "$v/spatie.php" "$e/php/src" "$b" "$c" "$o/spatie.tsv"; wait
for l in robotstxt spiderbar; do R_LIBS=$e/rlib Rscript "$v/r.R" $l "$b" "$c" "$o/r-$l.tsv" & done; wait
