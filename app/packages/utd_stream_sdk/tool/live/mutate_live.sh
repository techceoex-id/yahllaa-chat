#!/bin/sh
# Mutation check of the live session tests. Each line of the mutants file is `name@path|sed` (path relative to lib/src/): it breaks ONE rule and the tests must FAIL.
# A mutant that survives, changes nothing, or does not compile (a test that failed to load is not a kill) makes the script exit 1. For the CI runner only.
# usage: sh tool/live/mutate_live.sh <mutants file> <test files...>
set -u
cd "$(dirname "$0")/../.."
list="$1"; shift
tests="$*"
log="${TMPDIR:-/tmp}/mutlive.log"
bad=0; total=0
restore() { [ -n "${cur:-}" ] && [ -f "$cur.orig" ] && cp "$cur.orig" "$cur" && rm -f "$cur.orig"; }
trap 'restore' EXIT
while IFS='|' read -r head expr; do
  [ -n "$head" ] || continue
  name="${head%%@*}"; rel="${head#*@}"
  cur="lib/src/$rel"
  total=$((total+1))
  cp "$cur" "$cur.orig"
  sed -i "$expr" "$cur"
  if cmp -s "$cur" "$cur.orig"; then echo "UNCHANGED   $name (the sed matched nothing)"; bad=$((bad+1)); restore; continue; fi
  # shellcheck disable=SC2086
  if timeout 300 flutter test $tests --concurrency=1 > "$log" 2>&1; then
    echo "SURVIVED    $name"; bad=$((bad+1))
  elif grep -q "Failed to load\|Compilation failed\|Error: " "$log"; then
    echo "BROKE-BUILD $name (not a real kill)"; bad=$((bad+1)); grep -m3 "Error" "$log"
  else
    echo "killed      $name"
  fi
  restore
done < "$list"
cur=
echo "$total mutants, $bad not killed"
[ "$bad" -eq 0 ]
