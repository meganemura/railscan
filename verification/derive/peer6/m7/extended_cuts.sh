#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/extended_cuts.rb" "$o"
sed '/^def main /,$d' "$d/OwnerEffects.lean" >"$o/OwnerEffects.lean"
(cd "$o"; lean -o OwnerEffects.olean OwnerEffects.lean)
lean --run "$d/ExtendedCuts.lean" "$o"
for n in {0..34}; do
  rbs -I "$o/reduced$n.rbs" validate
done
