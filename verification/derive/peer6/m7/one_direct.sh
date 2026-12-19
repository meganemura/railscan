#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/many_graph.rb" "$o" --one
sed '/^def main /,$d' "$d/Association.lean" >"$o/Association.lean"
(cd "$o";lean -o Association.olean Association.lean)
LEAN_PATH="$o" lean --run "$d/OneDirect.lean" "$o"
ruby "$d/one_read.rb" "$o"
rbs -I "$o/singular.rbs" validate
sha256sum "$o"/{one.json,singular.rbs}
