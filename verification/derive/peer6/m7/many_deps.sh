#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/many_deps.rb" "$o"
for m in AssocDeps AssocMany;do
  sed '/^def main /,$d' "$d/$m.lean" >"$o/$m.lean"
  (cd "$o";lean -o "$m.olean" "$m.lean")
done
LEAN_PATH="$o" lean --run "$d/ManyDeps.lean" "$o"
ruby "$d/many_filter.rb" "$o"
for i in 39 40 41;do rbs -I "$o/many_rollback$i.rbs" validate;done
sha256sum "$o"/{many_tests.json,many_lost.json,many_rollback41.rbs}
