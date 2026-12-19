#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
build=$(mktemp -d)
trap 'rm -f "$build"/*.olean; rmdir "$build"' EXIT
export LEAN_PATH="$build"
for mod in SourceExits Body Terminal Clean More Translation EachExit Reach; do
  lean -DmaxHeartbeats=3000000 -o "$build/$mod.olean" "$mod.lean"
done
lean Reassigned.lean
ruby reassigned_test.rb
ruby reach_test.rb
