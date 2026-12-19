#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/many_graph.rb" "$o"
sed '/^def main /,$d' "$d/AssocMany.lean" >"$o/AssocMany.lean"
(cd "$o";lean -o AssocMany.olean AssocMany.lean)
LEAN_PATH="$o" lean --run "$d/ManyGraph.lean" "$o"
ruby "$d/many_graph_read.rb" "$o"
rbs -I "$o/graph.rbs" validate
sha256sum "$o"/{many_graph.json,many_columns.json,graph.rbs}
