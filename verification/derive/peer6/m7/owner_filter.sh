#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/owner_closure.rb" "$o"
lean --run "$d/OwnerClosure.lean" "$o/closure_inputs.json"
ruby "$d/owner_filter.rb" "$o"
for n in Bundle OwnerClosure; do
  sed '/^def main /,$d' "$d/$n.lean" >"$o/$n.lean"
  (cd "$o"; lean -o "$n.olean" "$n.lean")
done
lean --run "$d/ClosureFilter.lean" "$o"
rbs -I "$o/shadow_page.rbs" validate
