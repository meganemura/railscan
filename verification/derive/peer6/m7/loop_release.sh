#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
bash "$d/loop_lookup.sh" "$o"
export LEAN_PATH="$PWD/$o"
lean -o "$o/LoopCleanup.olean" "$d/LoopCleanup.lean"
ruby "$d/loop_release.rb" "$o"
lean --run "$d/LoopRelease.lean" "$o"
ruby "$d/loop_release.rb" "$o" read
for i in {0..6}; do
  rbs -I "$o/lookup_parents.rbs" -I "$o/live$i.rbs" validate
done
sha256sum "$o/claims.json"
