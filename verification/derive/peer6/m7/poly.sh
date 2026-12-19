#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/poly.rb" "$o"
sed '/^def main /,$d' "$d/Association.lean" >"$o/Association.lean"
(cd "$o"; lean -o Association.olean Association.lean)
LEAN_PATH="$o" lean --run "$d/Poly.lean" "$o"
ruby "$d/poly_read.rb" "$o"
rbs -I "$o/poly_all.rbs" validate
sha256sum "$o"/{poly.json,poly_all.rbs}
sed '/^def main /,$d' "$d/Poly.lean" >"$o/Poly.lean"
(cd "$o"; LEAN_PATH=. lean -o Poly.olean Poly.lean)
LEAN_PATH="$o" lean --run "$d/PolyCache.lean" "$o"
ruby "$d/poly_cache_read.rb" "$o"
rbs -I "$o/poly_cache.rbs" validate
sha256sum "$o"/{parents.json,poly_cache.rbs}
