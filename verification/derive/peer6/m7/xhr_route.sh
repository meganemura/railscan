#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/xhr_route.rb" "$o"
lean --run "$d/AliasSnapshot.lean" "$o"
ruby "$d/xhr_read.rb" "$o"
sed '/^def main /,$d' "$d/AliasSnapshot.lean" >"$o/AliasSnapshot.lean"
(cd "$o"; lean -o AliasSnapshot.olean AliasSnapshot.lean)
lean --run "$d/XhrRoute.lean" "$o"
sha256sum "$o/routes_xhr.json"
ruby "$d/xhr_scan.rb" "$o"
sed '/^def main /,$d' "$d/XhrRoute.lean" >"$o/XhrRoute.lean"
(cd "$o"; lean -o XhrRoute.olean XhrRoute.lean)
lean --run "$d/XhrScan.lean" "$o"
sha256sum "$o/xhr_scan.json"
