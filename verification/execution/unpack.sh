#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export LEAN_PATH=$(mktemp -d)
for mod in SourceExits Body Terminal; do
  lean -DmaxHeartbeats=3000000 -o "$LEAN_PATH/$mod.olean" "$mod.lean"
done
lean Unpack.lean
ruby unpack_test.rb
ruby compare.rb
i=0
for root in "$@"; do
  out="$LEAN_PATH/root$i"
  ruby lower.rb "$root" "$out" > "$out.log"
  ruby audit.rb "$root" "$out" | tail -1
  ruby symbolic.rb "$out/rows.json"
  i=$((i+1))
done
echo "$LEAN_PATH"
