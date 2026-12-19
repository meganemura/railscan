#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
sed '/^def main /,/^  IO.FS.writeFile/d' "$d/LbReaders.lean" >"$o/LbReaders.lean"
(cd "$o"; lean -o LbReaders.olean LbReaders.lean)
ruby "$d/handles.rb" "$o"
lean --run "$d/AllocationHandle.lean" "$o"
ruby "$d/handles.rb" "$o" check
