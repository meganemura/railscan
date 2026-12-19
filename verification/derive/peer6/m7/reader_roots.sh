#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/reader_roots.rb" verification/targets/lobsters "$o"
lean --run "$d/ReaderRoots.lean" "$o"
ruby "$d/reader_roots_read.rb" "$o"
cmp "$o/roots20.rbs" "$o/isolated.rbs"
