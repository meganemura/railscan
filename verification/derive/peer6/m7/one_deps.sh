#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
for m in GraphDeps OneDirect;do
  sed '/^def main /,$d' "$d/$m.lean" >"$o/$m.lean"
  (cd "$o";LEAN_PATH=. lean -o "$m.olean" "$m.lean")
done
LEAN_PATH="$o" lean --run "$d/OneDeps.lean" "$o"
ruby "$d/many_filter.rb" "$o" single
sha256sum "$o"/{single_tests.json,single_lost.json}
