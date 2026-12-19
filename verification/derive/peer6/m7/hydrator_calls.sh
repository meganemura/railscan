#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
sed '/^def main /,$d' "$d/AliasSnapshot.lean" >"$o/AliasSnapshot.lean"
(cd "$o"; lean -o AliasSnapshot.olean AliasSnapshot.lean)
lean --run "$d/HydratorCalls.lean" "$o"
ruby "$d/hydrator_calls.rb" "$o"
for n in general plain; do rbs -I "$o/hydrator_$n.rbs" validate; done
sha256sum "$o"/hydrator_*.rbs
