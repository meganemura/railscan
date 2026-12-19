#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/owner_effects.rb" "$o"
ruby "$d/effect_recheck.rb" "$o"
sed '/^def main /,$d' "$d/ClosureFilter.lean" >"$o/ClosureFilter.lean"
(cd "$o"; lean -o ClosureFilter.olean ClosureFilter.lean)
lean --run "$d/OwnerEffects.lean" "$o"
for mode in mutating_page unknown_page; do
  rbs -I "$o/$mode.rbs" validate
done
