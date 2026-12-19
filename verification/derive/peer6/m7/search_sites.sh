#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/search_sites.rb" "$o"
for t in ReaderOwner ExtendedCuts; do
  sed '/^def main /,$d' "$d/$t.lean" >"$o/$t.lean"
  (cd "$o"; lean -o "$t.olean" "$t.lean")
done
lean --run "$d/SearchSites.lean" "$o"
