#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
mkdir -p "$o"
export LEAN_PATH="$PWD/$o"
for t in NormalUnion HashFetch; do lean -o "$o/$t.olean" "$d/$t.lean"; done
sed 's/^def main /def pfMain /' "$d/ParamFetch.lean" >"$o/ParamFetch.lean"
(cd "$o"; lean -o ParamFetch.olean ParamFetch.lean)
lean --run "$d/LoopCopies.lean"
