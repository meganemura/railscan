#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
bash "$d/hydrator_calls.sh" "$o"
sed 's/^def main /def hydratorMain /' "$d/HydratorCalls.lean" >"$o/HydratorCalls.lean"
(cd "$o"; lean -o HydratorCalls.olean HydratorCalls.lean)
lean --run "$d/ThreadSize.lean" "$o"
ruby "$d/thread_size.rb" "$o"
sha256sum "$o/thread_size.tsv"
