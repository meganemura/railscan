#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
base=$1
out=$2
mkdir -p "$out"
ruby "$d/vote_cache.rb" verification/targets/lobsters "$base/actual.json" "$out/loops.json"
lean --run "$d/LobsterLoop.lean" "$out"
ruby "$d/loop_read.rb" "$base" "$out"
for f in clean nullable unknown; do rbs -I "$out/$f.rbs" validate; done
sha256sum "$out"/{loops.json,clean.rbs,nullable.rbs,unknown.rbs}
