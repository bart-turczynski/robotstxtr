#!/bin/bash
# run.sh ENV HERE LIBRARY SET SEED BODIES OUT: one set of generated files, all voices, the comparison.
set -euo pipefail
e=$(cd "$1" && pwd) h=$(cd "$2" && pwd) lib=$3 set=$4 seed=$5 n=$6 out=$7
w=$PWD/$set$seed; mkdir -p "$w/answers"
"$e/tools/bin/python" "$h/gen.py" "$set" "$seed" "$n" "$w"
wc -l "$w"/*.tsv
time "$h/ask.sh" "$e" "$h" "$w" "$w/answers"
time R_LIBS=$lib:$e/rlib Rscript "$h/ours.R" "$w/bodies.tsv" "$w/cases.tsv" "$w/answers"
"$e/tools/bin/python" "$h/compare.py" "$w" "$w/answers" "$out/$set$seed.json"
