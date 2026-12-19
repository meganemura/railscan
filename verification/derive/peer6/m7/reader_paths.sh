#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/reader_paths.rb" verification/targets/lobsters "$o"
for file in "$o"/path-*.json; do
  lean --run "$d/LbReaders.lean" "$file" "$o/slots.json" "${file%.json}.rbs" normal closed
done
ruby "$d/reader_paths_read.rb" "$o"
lean --run "$d/PathSemantics.lean" "$o/path-none.json" "$o/slots.json" |tee "$o/semantic.log"
test "$(grep -c '^::' "$o/semantic.log")" = 10
