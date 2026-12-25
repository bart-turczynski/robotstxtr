#!/bin/sh
# A test file this push adds that holds non-ASCII text, or code that makes or
# re-encodes some (an escape, a byte from 0x80 up, Encoding(), enc2*(),
# iconv(), a locale setting), must be on .fleet-ci.yml's gate_locale_tests.
# A host gate: it needs history, and FLEET_GATE_BASE (empty: nothing to compare).
[ -n "$FLEET_GATE_BASE" ] || exit 0
new=$(git diff --diff-filter=A --no-renames --name-only "$FLEET_GATE_BASE" HEAD -- 'tests/testthat/test*.[Rr]') || exit 1
text=$(printf '[\200-\377]')
escape='\\[uU][{0-9A-Fa-f]|\\x[89A-Fa-f]|\\[23][0-7][0-7]|0x[89A-Fa-f][0-9A-Fa-f]([^0-9A-Fa-f]|$)'
code='Encoding\(|enc2|iconv\(|LC_CTYPE|l10n_info'
bad=0
for f in $new; do
  LC_ALL=C grep -qE "$text|$escape|$code" "$f"
  case $? in
    0) grep -qxF -- "  - $f" .fleet-ci.yml && continue
       echo "$f has non-ASCII text, or makes some: add it to gate_locale_tests in .fleet-ci.yml" >&2 ;;
    1) continue ;;
    *) echo "$f could not be read" >&2 ;;
  esac
  bad=1
done
exit $bad
