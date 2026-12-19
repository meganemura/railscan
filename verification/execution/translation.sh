#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
build=$(mktemp -d)
trap 'rm -f "$build"/*.olean; rmdir "$build"' EXIT
export LEAN_PATH="$build"
for mod in SourceExits Body Terminal Clean More Translation Prefix Cleanup SingleYield; do
  lean -DmaxHeartbeats=3000000 -o "$build/$mod.olean" "$mod.lean"
done
ruby translation_test.rb "$@"
ruby url_test.rb
ruby stream_test.rb
ruby cleanup_test.rb
