#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/graph_deps.rb" "$o"
for m in AssocDeps AssocMany ManyDeps ManyGraph;do
  sed '/^def main /,$d' "$d/$m.lean" >"$o/$m.lean"
  (cd "$o";LEAN_PATH=. lean -o "$m.olean" "$m.lean")
done
LEAN_PATH="$o" lean --run "$d/GraphDeps.lean" "$o"
ruby "$d/many_filter.rb" "$o" graph
for i in 39 40 41;do rbs -I "$o/graph_rollback$i.rbs" validate;done
sha256sum "$o"/{graph_tests.json,graph_lost.json,graph_rollback41.rbs}
