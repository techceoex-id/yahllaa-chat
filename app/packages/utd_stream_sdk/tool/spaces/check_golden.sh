#!/bin/sh
# Compares the kit's copies of the engine's shared vectors with the engine's own files: same names, same bytes.
#   internal/wire/testdata/golden.hex      (wire messages; compared as a set of lines, order ignored)
#   testdata/room-names.golden.json        (room-name grammar; compared exactly, order included)
# ENGINE_DIR is the city directory of the engine. It is required: no default.
set -eu
: "${ENGINE_DIR:?set ENGINE_DIR to the engine's city directory, e.g. ENGINE_DIR=E:/New projects/_wt/stream-dc-fix-1118/city}"
here=$(cd "$(dirname "$0")/../.." && pwd)
td="$here/test/spaces/data"
tmp="${TMPDIR:-.}"
status=0

# CRLF is ignored with tr -d '\015' (octal CR), never with a literal CR character; blank lines are ignored.
norm_sorted() { tr -d '\015' < "$1" | grep -v '^[[:space:]]*$' | sort; }
norm_exact() { tr -d '\015' < "$1" | grep -v '^[[:space:]]*$'; }

# check <label> <norm function> <mine> <theirs>
check() {
  label=$1; norm=$2; mine=$3; theirs=$4
  [ -f "$theirs" ] || { echo "no $label at $theirs" >&2; status=2; return; }
  [ -f "$mine" ] || { echo "no $label at $mine" >&2; status=2; return; }
  $norm "$mine" > "$tmp/.golden.mine.$$"
  $norm "$theirs" > "$tmp/.golden.theirs.$$"
  if cmp -s "$tmp/.golden.mine.$$" "$tmp/.golden.theirs.$$"; then
    echo "$label OK ($(wc -l < "$tmp/.golden.mine.$$" | tr -d ' ') lines)"
  else
    echo "$label DIFFERS from the engine's:" >&2
    diff "$tmp/.golden.mine.$$" "$tmp/.golden.theirs.$$" >&2 || true
    [ "$status" -eq 0 ] && status=1
  fi
  rm -f "$tmp/.golden.mine.$$" "$tmp/.golden.theirs.$$"
}

check golden.hex norm_sorted "$td/golden.hex" "$ENGINE_DIR/internal/wire/testdata/golden.hex"
check room-names.golden.json norm_exact "$td/room-names.golden.json" "$ENGINE_DIR/testdata/room-names.golden.json"

exit "$status"
