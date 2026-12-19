#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
report=$(mktemp)
bash unpack.sh "$@" | tee "$report"
export LEAN_PATH=$(tail -1 "$report")
for mod in Clean More Reassigned; do
  lean -DmaxHeartbeats=3000000 -o "$LEAN_PATH/$mod.olean" "$mod.lean"
done
lean Rescue.lean
lean TupleSlots.lean
ruby rescue_test.rb
ruby tuple_test.rb
lean Keywords.lean
ruby keyword_test.rb
