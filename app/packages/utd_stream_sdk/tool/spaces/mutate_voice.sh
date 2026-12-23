#!/bin/sh
# Mutation check of the rules of UTD Spaces (Dart). Each line of tool/spaces/voice_mutants.txt is `name|sed expression` (a mutant of lib/src/spaces/voice.dart) or
# `name@path|sed expression` (a mutant of that file, relative to lib/src/spaces/): it breaks ONE rule and the tests of that file must FAIL. A mutant that survives, that
# changes nothing, or that does not compile (a test that failed to load is not a kill) makes the script exit 1.
# The voice mutants are the Dart twins of tool/voice_mutants.txt of utd_city_unity (the C# port follows voice.dart line by line; the names are the same).
# MUTANTS_ONLY (an extended regex on the name) runs only the mutants whose name matches, for a check of one card (for example the windows ones).
# For the CI runner only (owner order 11-24: no tests on the laptop). It rewrites the source file and puts it back at the end.
set -u
cd "$(dirname "$0")/../.."
dir=lib/src/spaces
log="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/mut.log" # the job temp on a runner: /tmp is shared by every runner user of the host
bad=0; total=0
restore() { [ -n "${cur:-}" ] && [ -f "$cur.orig" ] && cp "$cur.orig" "$cur" && rm -f "$cur.orig"; }
trap 'restore' EXIT
V="test/spaces/voice_test.dart test/spaces/voice_robustness_test.dart test/spaces/voice_restart_test.dart test/spaces/voice_speaking_test.dart test/spaces/voice_gaps_test.dart test/spaces/buildings_client_test.dart test/spaces/spaces_voice_test.dart test/spaces/url_policy_test.dart"
C="test/spaces/spaces_client_test.dart test/spaces/url_policy_test.dart test/spaces/spaces_voice_test.dart test/spaces/client_test.dart test/spaces/buildings_client_test.dart test/spaces/windows_test.dart"
while IFS='|' read -r head expr; do
  [ -n "$head" ] || continue
  name="${head%%@*}"
  if [ -n "${MUTANTS_ONLY:-}" ] && ! echo "$name" | grep -Eq "$MUTANTS_ONLY"; then continue; fi
  case "$head" in *@*) rel="${head#*@}";; *) rel=voice.dart;; esac
  cur="$dir/$rel"
  case "$rel" in
    voice.dart) tests="$V";;
    client.dart) tests="$C";;
    url_policy.dart) tests="test/spaces/url_policy_test.dart test/spaces/spaces_client_test.dart";;
    voice/*) tests="test/spaces/voice";;
    wire.dart) tests="test/spaces/rooms_wire_test.dart test/spaces/buildings_wire_test.dart test/spaces/url_policy_test.dart test/spaces/fuzz_test.dart test/spaces/windows_test.dart";;
    world.dart) tests="test/spaces/world_test.dart test/spaces/windows_test.dart";;
    *) tests="test/spaces";;
  esac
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
done < tool/spaces/voice_mutants.txt
cur=
echo "$total mutants, $bad not killed"
[ "$bad" -eq 0 ]
