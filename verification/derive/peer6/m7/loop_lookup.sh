#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
mkdir -p "$o"
export LEAN_PATH="$PWD/$o"
lean -o "$o/NormalUnion.olean" "$d/NormalUnion.lean"
ruby "$d/loop_lookup.rb" "$o"
lean --run "$d/LoopLookup.lean" "$o"
ruby "$d/lookup_read.rb" "$o"
rbs -I "$o/lookup_parents.rbs" -I "$o/lookup.rbs" validate
sha256sum "$o"/lookup{.json,.rbs,_parents.rbs}
sed 's/^def main /def guardMain /' "$d/LoopLookup.lean" >"$o/LoopLookup.lean"
(cd "$o"; lean -o LoopLookup.olean LoopLookup.lean)
lean "$d/LoopCleanup.lean"
ruby "$d/loop_runtime.rb"
lean "$d/LookupDispatch.lean"
